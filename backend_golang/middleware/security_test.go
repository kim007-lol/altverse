package middleware

import (
	"bytes"
	"io"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestSecurityHeadersAndBotGuard(t *testing.T) {
	ResetPenaltyBox()
	gin.SetMode(gin.TestMode)
	r := gin.New()
	_ = r.SetTrustedProxies(nil)
	r.Use(SecurityHeaders(), SanitizeAndBotGuard())
	r.POST("/echo", func(c *gin.Context) {
		body, err := io.ReadAll(c.Request.Body)
		if err != nil {
			c.JSON(http.StatusRequestEntityTooLarge, gin.H{"error": err.Error()})
			return
		}
		c.String(http.StatusOK, string(body))
	})

	// 1. Normal request gets security headers
	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/echo", bytes.NewBufferString(`{"hello":"world"}`))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("User-Agent", "Mozilla/5.0")
	req.RemoteAddr = "198.51.100.10:1234"
	r.ServeHTTP(w, req)

	if w.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d", w.Code)
	}
	if w.Header().Get("X-Content-Type-Options") != "nosniff" {
		t.Errorf("missing X-Content-Type-Options: nosniff")
	}
	if w.Header().Get("X-Frame-Options") != "DENY" {
		t.Errorf("missing X-Frame-Options: DENY")
	}

	// 2. Scanner User-Agent is blocked with 403
	w2 := httptest.NewRecorder()
	req2 := httptest.NewRequest(http.MethodPost, "/echo", nil)
	req2.Header.Set("User-Agent", "sqlmap/1.7.2#stable")
	req2.RemoteAddr = "198.51.100.11:1234"
	r.ServeHTTP(w2, req2)
	if w2.Code != http.StatusForbidden {
		t.Fatalf("scanner UA expected 403, got %d", w2.Code)
	}

	// 3. Null byte injection in query is blocked with 400
	w3 := httptest.NewRecorder()
	req3 := httptest.NewRequest(http.MethodPost, "/echo?q=admin%00", nil)
	req3.Header.Set("User-Agent", "Mozilla/5.0")
	req3.RemoteAddr = "198.51.100.12:1234"
	r.ServeHTTP(w3, req3)
	if w3.Code != http.StatusBadRequest {
		t.Fatalf("null byte query expected 400, got %d", w3.Code)
	}

	// 4. Penalty Box quarantines repeat offenders
	badIP := "198.51.100.99"
	for i := 0; i < maxStrikesInWin; i++ {
		RecordStrike(badIP)
	}
	w4 := httptest.NewRecorder()
	req4 := httptest.NewRequest(http.MethodPost, "/echo", nil)
	req4.Header.Set("User-Agent", "Mozilla/5.0")
	req4.RemoteAddr = badIP + ":1234"
	r.ServeHTTP(w4, req4)
	if w4.Code != http.StatusTooManyRequests {
		t.Fatalf("quarantined IP expected 429, got %d", w4.Code)
	}
	ResetPenaltyBox()
}

