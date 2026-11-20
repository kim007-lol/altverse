package middleware

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"

	"aureader/backend/models"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// cappedBuffer menyimpan maksimal max byte tanpa pernah menggagalkan pembacaan
// body oleh handler. Buffer biasa yang dipotong akan merusak JSON binding.
type cappedBuffer struct {
	buf bytes.Buffer
	max int
}

func (b *cappedBuffer) Write(p []byte) (int, error) {
	if remaining := b.max - b.buf.Len(); remaining > 0 {
		if len(p) <= remaining {
			b.buf.Write(p)
		} else {
			b.buf.Write(p[:remaining])
		}
	}
	return len(p), nil
}

// teeReadCloser meneruskan isi body ke handler sambil menyalin sebagian ke
// buffer audit, dan tetap meneruskan Close ke body asli.
type teeReadCloser struct {
	io.Reader
	io.Closer
}

func captureAdminAuditBody(req *http.Request) *cappedBuffer {
	snippet := &cappedBuffer{max: 1024}
	// Secret-management routes never enter the audit buffer, including invalid
	// JSON and bodies larger than the snippet limit. Action/target/status remain
	// audited without copying a credential into memory owned by this middleware.
	if req.URL != nil && strings.HasPrefix(req.URL.Path+"/", "/api/v1/admin/ai/") {
		snippet.max = 0
		return snippet
	}
	if req.Body != nil {
		req.Body = &teeReadCloser{Reader: io.TeeReader(req.Body, snippet), Closer: req.Body}
	}
	return snippet
}

func adminAuditDetail(snippet *cappedBuffer) string {
	const omitted = `{"payload":"omitted"}`
	if snippet.max == 0 {
		return omitted
	}
	if snippet.buf.Len() == 0 {
		return ""
	}
	var value any
	if json.Unmarshal(snippet.buf.Bytes(), &value) != nil {
		return omitted
	}
	switch value.(type) {
	case map[string]any, []any:
	default:
		return omitted
	}
	redactAdminAuditValue(value)
	raw, err := json.Marshal(value)
	if err != nil {
		return omitted
	}
	return string(raw)
}

func redactAdminAuditValue(value any) {
	switch item := value.(type) {
	case map[string]any:
		for key, child := range item {
			normalized := strings.ToLower(strings.NewReplacer("_", "", "-", "", " ", "").Replace(key))
			switch normalized {
			case "apikey", "password", "token", "accesstoken", "refreshtoken", "secret", "clientsecret", "privatekey", "encryptionkey", "authorization", "cookie", "signingsecret":
				item[key] = "[redacted]"
			default:
				redactAdminAuditValue(child)
			}
		}
	case []any:
		for _, child := range item {
			redactAdminAuditValue(child)
		}
	}
}

// AdminAudit logs every non-GET admin action after the handler completes.
// It reads the authenticated user from the JWT (set by Auth middleware) and
// persists a row to adm_audit_logs. Failures are silent - audit must not
// break the actual request.
func AdminAudit(db *gorm.DB) gin.HandlerFunc {
	return func(c *gin.Context) {
		// Only log mutating operations.
		if c.Request.Method == http.MethodGet || c.Request.Method == http.MethodOptions {
			c.Next()
			return
		}

		// Salin body untuk audit tanpa memotong body yang dibaca handler.
		snippet := captureAdminAuditBody(c.Request)

		c.Next() // run the actual handler

		adminID := uint64(GetUserID(c))
		if adminID == 0 {
			return
		}
		bodySnippet := adminAuditDetail(snippet)

		// Derive a human-readable action from method + path.
		action := deriveAction(c.Request.Method, c.FullPath())
		targetType, targetID := extractTarget(c.FullPath(), c)
		if targetType == "topups" && targetID != "" {
			var orderCode string
			if err := db.Table("trx_top_ups").Select("midtrans_order_id").Where("id = ?", targetID).Scan(&orderCode).Error; err == nil && orderCode != "" {
				var obj map[string]any
				if jsonErr := json.Unmarshal([]byte(bodySnippet), &obj); jsonErr == nil && obj != nil {
					obj["order_id"] = orderCode
					if b, mErr := json.Marshal(obj); mErr == nil {
						bodySnippet = string(b)
					}
				} else if strings.TrimSpace(bodySnippet) == "" {
					bodySnippet = fmt.Sprintf(`{"order_id":%q}`, orderCode)
				} else {
					bodySnippet = fmt.Sprintf("%s | order_id=%s", bodySnippet, orderCode)
				}
			}
		}

		// Fetch admin name (best-effort).
		var adminName string
		db.Table("usr_users").Select("name").Where("id = ?", adminID).Scan(&adminName)

		log := models.AuditLog{
			AdminID:    adminID,
			AdminName:  adminName,
			Action:     action,
			TargetType: targetType,
			TargetID:   targetID,
			Detail:     bodySnippet,
			IPAddress:  c.ClientIP(),
			StatusCode: c.Writer.Status(),
		}
		// Fire-and-forget - do not block response.
		go db.Create(&log)
	}
}

// adminResource mengambil segmen setelah /api/v1/admin, mis. "users" atau
// "withdrawals". Path lengkapnya adalah api/v1/admin/<resource>/..., sehingga
// parts[2] selalu "admin" dan bukan nama resource.
func adminResource(parts []string) string {
	if len(parts) >= 4 && parts[0] == "api" && parts[1] == "v1" && parts[2] == "admin" {
		return parts[3]
	}
	if len(parts) >= 4 {
		return parts[3]
	}
	if len(parts) >= 3 {
		return parts[2]
	}
	return "resource"
}

func deriveAction(method, path string) string {
	parts := strings.Split(strings.Trim(path, "/"), "/")
	resource := adminResource(parts)
	// Aksi khusus yang lebih deskriptif daripada "create_*".
	if last := parts[len(parts)-1]; last != "" && last[0] != ':' {
		switch last {
		case "process", "approve", "reject", "ban", "unban", "publish", "claim":
			return last + "_" + resource
		}
	}
	switch method {
	case http.MethodPost:
		return fmt.Sprintf("create_%s", resource)
	case http.MethodPut, http.MethodPatch:
		return fmt.Sprintf("update_%s", resource)
	case http.MethodDelete:
		return fmt.Sprintf("delete_%s", resource)
	default:
		return fmt.Sprintf("%s_%s", strings.ToLower(method), resource)
	}
}

func extractTarget(fullPath string, c *gin.Context) (targetType, targetID string) {
	parts := strings.Split(strings.Trim(fullPath, "/"), "/")
	targetType = adminResource(parts)
	// Try common param names.
	for _, param := range []string{"id", "userId", "reportId", "seasonId"} {
		if v := c.Param(param); v != "" {
			targetID = strings.TrimPrefix(v, "/")
			return
		}
	}
	return
}
