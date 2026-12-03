package middleware

import (
	"crypto/tls"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestAIProviderTransportOnlyAcceptsSecureOrLocalDevelopmentRequests(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, tc := range []struct {
		name, peer, forwarded string
		production, tls       bool
		want                  int
	}{
		{"plain remote rejected", "198.51.100.20:1234", "", true, false, 426},
		{"spoofed forwarding rejected", "198.51.100.20:1234", "https", true, false, 426},
		{"direct TLS accepted", "198.51.100.20:1234", "", true, true, 200},
		{"trusted TLS terminator accepted", "127.0.0.1:1234", "https", true, false, 200},
		{"trusted plaintext rejected in production", "127.0.0.1:1234", "http", true, false, 426},
		{"ambiguous forwarding rejected", "127.0.0.1:1234", "https,http", true, false, 426},
		{"local development accepted", "127.0.0.1:1234", "", false, false, 200},
		{"remote development plaintext rejected", "192.168.1.25:1234", "", false, false, 426},
	} {
		t.Run(tc.name, func(t *testing.T) {
			r := gin.New()
			r.POST("/api/v1/admin/ai/keys", AIProviderTransportSecurity(tc.production, []string{"127.0.0.1/32"}), func(c *gin.Context) { c.Status(200) })
			req := httptest.NewRequest(http.MethodPost, "/api/v1/admin/ai/keys", strings.NewReader(`{"api_key":"canary-secret"}`))
			req.RemoteAddr = tc.peer
			if tc.forwarded != "" {
				req.Header.Set("X-Forwarded-Proto", tc.forwarded)
			}
			if tc.tls {
				req.TLS = &tls.ConnectionState{}
			}
			w := httptest.NewRecorder()
			r.ServeHTTP(w, req)
			if w.Code != tc.want || strings.Contains(w.Body.String(), "canary-secret") {
				t.Fatal("unexpected transport result", w.Code, w.Body.String())
			}
			if !strings.Contains(w.Header().Get("Cache-Control"), "no-store") {
				t.Fatal("secret management responses must never be cached")
			}
		})
	}
}
