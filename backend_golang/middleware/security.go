package middleware

import (
	"net"
	"net/http"
	"strings"
	"sync"
	"time"

	"aureader/backend/helper"
	"aureader/backend/pkg/l10n"

	"github.com/gin-gonic/gin"
)

const (
	// DefaultJSONBodyLimit (2 MiB) prevents JSON bomb / memory exhaustion attacks
	// on standard API endpoints while remaining large enough for rich AU scripts.
	DefaultJSONBodyLimit int64 = 2 << 20
	// UploadBodyLimit (64 MiB) allows episode images and background audio uploads.
	// It must stay above the largest media ingest limit (stored audio cap x
	// media.IngestFactor = 48 MiB by default) plus multipart overhead, so the
	// guard never rejects a file the upload policy still accepts. JSON bodies
	// keep the much smaller DefaultJSONBodyLimit.
	UploadBodyLimit int64 = 64 << 20

	strikeWindow    = 2 * time.Minute
	maxStrikesInWin = 12
	banDuration     = 10 * time.Minute
)

type strikeEntry struct {
	count       int
	windowStart time.Time
	bannedUntil time.Time
}

var (
	penaltyMu  sync.Mutex
	penaltyBox = map[string]*strikeEntry{}
)

// ResetPenaltyBox clears the in-memory bot strike table (used on InitRateLimits / tests).
func ResetPenaltyBox() {
	penaltyMu.Lock()
	defer penaltyMu.Unlock()
	penaltyBox = map[string]*strikeEntry{}
}

// RecordStrike records a rate-limit or auth-abuse violation for an IP.
// If the IP exceeds maxStrikesInWin within strikeWindow, it is quarantined for banDuration.
func RecordStrike(ip string) {
	if ip == "" || ip == "127.0.0.1" || ip == "::1" || ip == "localhost" {
		return
	}
	if parsed := net.ParseIP(ip); parsed != nil && (parsed.IsLoopback() || parsed.IsPrivate()) {
		return
	}
	now := time.Now()
	penaltyMu.Lock()
	defer penaltyMu.Unlock()

	// Periodic lightweight cleanup to prevent unbounded map growth.
	if len(penaltyBox) > 4096 {
		for k, v := range penaltyBox {
			if now.After(v.bannedUntil) && now.Sub(v.windowStart) > strikeWindow {
				delete(penaltyBox, k)
			}
		}
	}

	entry, ok := penaltyBox[ip]
	if !ok || now.Sub(entry.windowStart) > strikeWindow {
		penaltyBox[ip] = &strikeEntry{
			count:       1,
			windowStart: now,
		}
		return
	}

	entry.count++
	if entry.count >= maxStrikesInWin {
		entry.bannedUntil = now.Add(banDuration)
	}
}

// IsQuarantined checks whether an IP is currently in the penalty box.
func IsQuarantined(ip string) (bool, int) {
	if ip == "" {
		return false, 0
	}
	now := time.Now()
	penaltyMu.Lock()
	defer penaltyMu.Unlock()

	entry, ok := penaltyBox[ip]
	if !ok {
		return false, 0
	}
	if now.Before(entry.bannedUntil) {
		rem := int(time.Until(entry.bannedUntil).Seconds())
		if rem < 1 {
			rem = 1
		}
		return true, rem
	}
	return false, 0
}

var blockedScannerSignatures = []string{
	"sqlmap",
	"nikto",
	"nuclei",
	"masscan",
	"zgrab",
	"acunetix",
	"nessus",
	"dirbuster",
	"gobuster",
	"havij",
}

// SecurityHeaders attaches strict OWASP HTTP response headers to every response.
func SecurityHeaders() gin.HandlerFunc {
	return func(c *gin.Context) {
		h := c.Writer.Header()
		h.Set("X-Content-Type-Options", "nosniff")
		h.Set("X-Frame-Options", "DENY")
		h.Set("Referrer-Policy", "strict-origin-when-cross-origin")
		h.Set("X-XSS-Protection", "0")
		h.Set("Permissions-Policy", "camera=(), microphone=(), geolocation=(), payment=()")
		c.Next()
	}
}

// SanitizeAndBotGuard blocks quarantined IPs, known vulnerability scanners,
// null-byte injection attempts, and oversized request bodies.
func SanitizeAndBotGuard() gin.HandlerFunc {
	return func(c *gin.Context) {
		ip := c.ClientIP()
		if banned, retrySecs := IsQuarantined(ip); banned {
			helper.TooManyRequests(c, retrySecs)
			c.Abort()
			return
		}

		// Block automated vulnerability scanner user agents.
		ua := strings.ToLower(c.GetHeader("User-Agent"))
		for _, sig := range blockedScannerSignatures {
			if strings.Contains(ua, sig) {
				RecordStrike(ip)
				msg := l10n.TranslateMessage(helper.RequestLocale(c), "Akses ditolak oleh sistem keamanan")
				c.AbortWithStatusJSON(http.StatusForbidden, gin.H{
					"success": false,
					"message": msg,
				})
				return
			}
		}

		// Reject null-byte injection in URL path or raw query string.
		if strings.Contains(c.Request.URL.Path, "\x00") ||
			strings.Contains(c.Request.URL.RawQuery, "\x00") ||
			strings.Contains(c.Request.URL.RawPath, "%00") ||
			strings.Contains(strings.ToLower(c.Request.URL.RawQuery), "%00") {
			RecordStrike(ip)
			helper.BadRequest(c, " Karakter tidak valid dalam permintaan", nil)
			c.Abort()
			return
		}

		// Cap request body size to prevent memory exhaustion / JSON bombs.
		if c.Request.Body != nil {
			ct := strings.ToLower(c.GetHeader("Content-Type"))
			limit := DefaultJSONBodyLimit
			if strings.HasPrefix(ct, "multipart/form-data") {
				limit = UploadBodyLimit
			}
			c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, limit)
		}

		c.Next()
	}
}

