package middleware

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestMaintenanceBlocksReaderTrafficWhenEnabled(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	r.Use(Maintenance(MaintenanceConfig{Enabled: func() bool { return true }}))
	r.GET("/api/v1/series", func(c *gin.Context) {
		c.JSON(http.StatusOK, gin.H{"success": true})
	})

	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/api/v1/series", nil)
	r.ServeHTTP(w, req)

	if w.Code != http.StatusServiceUnavailable {
		t.Fatalf("status = %d, ingin 503", w.Code)
	}
	if body := w.Body.String(); !strings.Contains(body, `"success":false`) ||
		!strings.Contains(body, "pemeliharaan") {
		t.Errorf("body 503 tidak sesuai: %s", body)
	}
}

func TestMaintenanceAllowsOperationalPaths(t *testing.T) {
	gin.SetMode(gin.TestMode)

	allowed := []struct {
		method string
		path   string
	}{
		{http.MethodGet, "/health"},
		{http.MethodGet, "/ws"},
		{http.MethodGet, "/ws/stats"},
		{http.MethodPost, "/api/v1/auth/login"},
		{http.MethodPost, "/api/v1/webhooks/midtrans"},
		{http.MethodGet, "/api/v1/admin/settings"},
		{http.MethodPost, "/api/v1/admin/settings"},
		{http.MethodOptions, "/api/v1/series"},
	}

	r := gin.New()
	r.Use(Maintenance(MaintenanceConfig{Enabled: func() bool { return true }}))
	r.Any("/*path", func(c *gin.Context) {
		c.JSON(http.StatusOK, gin.H{"success": true})
	})

	for _, tc := range allowed {
		w := httptest.NewRecorder()
		req := httptest.NewRequest(tc.method, tc.path, nil)
		r.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Errorf("%s %s = %d, ingin 200 (path operasional harus tetap terbuka)", tc.method, tc.path, w.Code)
		}
	}
}

func TestMaintenanceDisabledPassesEverything(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	r.Use(Maintenance(MaintenanceConfig{Enabled: func() bool { return false }}))
	r.GET("/api/v1/series", func(c *gin.Context) {
		c.JSON(http.StatusOK, gin.H{"success": true})
	})

	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/api/v1/series", nil))
	if w.Code != http.StatusOK {
		t.Fatalf("status = %d, ingin 200 saat maintenance mati", w.Code)
	}
}

func TestDefaultMaintenanceAllowMatchesSegmentsOnly(t *testing.T) {
	cases := []struct {
		path string
		want bool
	}{
		{"/health", true},
		{"/healthz", false},
		{"/ws", true},
		{"/ws/stats", true},
		{"/wss", false},
		{"/api/v1/admin", true},
		{"/api/v1/admin/settings", true},
		{"/api/v1/administrator", false},
		{"/api/v1/auth/login", true},
		{"/api/v1/authentic", false},
		{"/api/v1/webhooks/midtrans", true},
		{"/api/v1/series", false},
	}
	for _, tc := range cases {
		if got := DefaultMaintenanceAllow(http.MethodGet, tc.path); got != tc.want {
			t.Errorf("DefaultMaintenanceAllow(%q) = %v, ingin %v", tc.path, got, tc.want)
		}
	}
}
