package middleware

import (
	"net"
	"net/http"
	"net/netip"
	"strings"

	"aureader/backend/helper"
	"aureader/backend/pkg/l10n"

	"github.com/gin-gonic/gin"
)

// AIProviderTransportSecurity trusts forwarded HTTPS only from configured
// reverse proxies. Untrusted clients cannot bypass TLS using a forged header.
// Plain HTTP is allowed solely from loopback in nonproduction QC/development.
func AIProviderTransportSecurity(production bool, trusted []string) gin.HandlerFunc {
	if len(trusted) == 0 {
		trusted = []string{"127.0.0.1/32", "::1/128"}
	}
	ranges := make([]netip.Prefix, 0, len(trusted))
	for _, raw := range trusted {
		raw = strings.TrimSpace(raw)
		prefix, err := netip.ParsePrefix(raw)
		if err != nil {
			addr, addrErr := netip.ParseAddr(raw)
			if addrErr != nil {
				continue
			}
			prefix = netip.PrefixFrom(addr, addr.BitLen())
		}
		ranges = append(ranges, prefix)
	}
	return func(c *gin.Context) {
		c.Header("Cache-Control", "no-store, private")
		c.Header("Pragma", "no-cache")
		peer, _, err := net.SplitHostPort(c.Request.RemoteAddr)
		if err != nil {
			peer = c.Request.RemoteAddr
		}
		addr, addrErr := netip.ParseAddr(peer)
		addr = addr.Unmap()
		secure := c.Request.TLS != nil
		if !secure && addrErr == nil && strings.EqualFold(strings.TrimSpace(c.GetHeader("X-Forwarded-Proto")), "https") {
			for _, prefix := range ranges {
				if prefix.Contains(addr) {
					secure = true
					break
				}
			}
		}
		if !secure && !production && addrErr == nil && addr.IsLoopback() {
			secure = true
		}
		if !secure {
			msg := l10n.TranslateMessage(helper.RequestLocale(c), "Pengelolaan penyedia AI memerlukan koneksi HTTPS yang aman.")
			c.AbortWithStatusJSON(http.StatusUpgradeRequired, gin.H{"success": false, "message": msg})
			return
		}
		c.Next()
	}
}
