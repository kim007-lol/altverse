package middleware

import (
	"bytes"
	"io"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"testing"

	"aureader/backend/pkg/media"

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

// E-05: plafon body multipart harus berada di atas batas ingest media
// terbesar (audio 48 MiB pada default) plus overhead multipart, supaya file
// yang sah tidak ditolak diam-diam sebelum mencapai handler upload.
func TestUploadBodyLimitCoversMediaIngestLimits(t *testing.T) {
	p := media.DefaultPolicy()
	for _, k := range []media.Kind{media.KindImage, media.KindAudio} {
		if UploadBodyLimit <= p.IngestLimit(k) {
			t.Errorf("UploadBodyLimit %d <= ingest %s %d", UploadBodyLimit, k, p.IngestLimit(k))
		}
	}
}

// Body multipart 17 MiB (di atas plafon lama 16 MiB) harus lolos guard,
// sementara body JSON di atas 2 MiB tetap ditolak: kenaikan plafon upload
// tidak boleh melemahkan proteksi JSON bomb.
func TestSanitizeAndBotGuardBodyLimits(t *testing.T) {
	ResetPenaltyBox()
	gin.SetMode(gin.TestMode)
	r := gin.New()
	_ = r.SetTrustedProxies(nil)
	r.Use(SanitizeAndBotGuard())
	r.POST("/echo", func(c *gin.Context) {
		if _, err := io.ReadAll(c.Request.Body); err != nil {
			c.JSON(http.StatusRequestEntityTooLarge, gin.H{"error": err.Error()})
			return
		}
		c.String(http.StatusOK, "ok")
	})

	body := &bytes.Buffer{}
	w := multipart.NewWriter(body)
	part, err := w.CreateFormFile("file", "page-01.png")
	if err != nil {
		t.Fatalf("CreateFormFile: %v", err)
	}
	if _, err := part.Write(bytes.Repeat([]byte{0x01}, 17<<20)); err != nil {
		t.Fatalf("write part: %v", err)
	}
	if err := w.Close(); err != nil {
		t.Fatalf("close writer: %v", err)
	}
	req := httptest.NewRequest(http.MethodPost, "/echo", body)
	req.Header.Set("Content-Type", w.FormDataContentType())
	req.Header.Set("User-Agent", "Mozilla/5.0")
	req.RemoteAddr = "198.51.100.20:1234"
	rec := httptest.NewRecorder()
	r.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("multipart 17 MiB expected 200, got %d", rec.Code)
	}

	req2 := httptest.NewRequest(http.MethodPost, "/echo", bytes.NewReader(bytes.Repeat([]byte("a"), 3<<20)))
	req2.Header.Set("Content-Type", "application/json")
	req2.Header.Set("User-Agent", "Mozilla/5.0")
	req2.RemoteAddr = "198.51.100.21:1234"
	rec2 := httptest.NewRecorder()
	r.ServeHTTP(rec2, req2)
	if rec2.Code != http.StatusRequestEntityTooLarge {
		t.Fatalf("JSON 3 MiB expected 413, got %d", rec2.Code)
	}
	ResetPenaltyBox()
}

