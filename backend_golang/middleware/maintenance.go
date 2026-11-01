package middleware

import (
	"net/http"
	"strings"

	"aureader/backend/helper"
	"aureader/backend/pkg/platformsettings"

	"github.com/gin-gonic/gin"
)

// MaintenanceConfig mengatur gerbang maintenance. Enabled dipanggil per request
// sehingga perubahan dari admin panel langsung berlaku tanpa restart.
type MaintenanceConfig struct {
	Enabled func() bool
	// Allow memutuskan path yang tetap terbuka saat maintenance. Default:
	// DefaultMaintenanceAllow.
	Allow func(method, path string) bool
}

// Maintenance menolak trafik pembaca dengan 503 saat mode maintenance aktif.
// Panel admin, auth, webhook Midtrans, health check, dan WebSocket tetap
// terbuka: admin harus bisa mematikan mode ini, pembayaran yang sudah berjalan
// harus tetap bisa settle, dan monitor tidak ikut buta.
func Maintenance(cfg MaintenanceConfig) gin.HandlerFunc {
	enabled := cfg.Enabled
	if enabled == nil {
		enabled = func() bool { return platformsettings.Current().MaintenanceMode }
	}
	allow := cfg.Allow
	if allow == nil {
		allow = DefaultMaintenanceAllow
	}

	return func(c *gin.Context) {
		if c.Request.Method == http.MethodOptions || !enabled() ||
			allow(c.Request.Method, c.Request.URL.Path) {
			c.Next()
			return
		}
		helper.ServiceUnavailable(c, "Platform sedang dalam pemeliharaan. Coba lagi nanti.")
		c.Abort()
	}
}

// DefaultMaintenanceAllow adalah daftar path yang tetap dilayani saat
// maintenance. Prefix dicocokkan per segmen supaya "/healthz" tidak ikut lolos
// hanya karena berawalan "/health".
func DefaultMaintenanceAllow(method, path string) bool {
	if method == http.MethodOptions {
		return true
	}
	for _, prefix := range []string{
		"/health",
		"/ws",
		"/api/v1/admin",
		"/api/v1/auth",
		"/api/v1/webhooks",
	} {
		if pathMatchesPrefix(path, prefix) {
			return true
		}
	}
	return false
}

func pathMatchesPrefix(path, prefix string) bool {
	return path == prefix || strings.HasPrefix(path, prefix+"/")
}
