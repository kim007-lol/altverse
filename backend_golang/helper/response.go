package helper

import (
	"errors"
	"fmt"
	"net/http"
	"strings"

	"aureader/backend/pkg/l10n"

	"github.com/gin-gonic/gin"
	"github.com/go-playground/validator/v10"
)

// RequestLocale returns the negotiated request locale ("en", "id", or "")
// stored in the Gin context by middleware.Locale() or parsed from Accept-Language.
func RequestLocale(c *gin.Context) string {
	if c == nil {
		return ""
	}
	if v, ok := c.Get(l10n.ContextKey); ok {
		if s, ok := v.(string); ok && s != "" {
			return s
		}
	}
	if c.Request != nil {
		return l10n.ParseAcceptLanguage(c.GetHeader("Accept-Language"))
	}
	return ""
}

// ─── Response structs ──────────────────────────────────────────────────────

// Response is the standard JSON envelope for all API responses.
type Response struct {
	Success bool        `json:"success"`
	Code    string      `json:"code,omitempty"`
	Message string      `json:"message"`
	Data    interface{} `json:"data,omitempty"`
	Errors  interface{} `json:"errors,omitempty"`
}

// PaginatedResponse wraps a paginated list with metadata.
type PaginatedResponse struct {
	Success bool        `json:"success"`
	Message string      `json:"message"`
	Data    interface{} `json:"data"`
	Meta    *PaginaMeta `json:"meta"`
}

// PaginaMeta holds pagination metadata.
type PaginaMeta struct {
	Page     int   `json:"page"`
	PerPage  int   `json:"per_page"`
	Total    int64 `json:"total"`
	LastPage int   `json:"last_page"`
}

// ─── Success helpers ────────────────────────────────────────────────────────

// OK sends a 200 response with data.
func OK(c *gin.Context, message string, data interface{}) {
	locale := RequestLocale(c)
	c.JSON(http.StatusOK, Response{
		Success: true,
		Message: l10n.TranslateMessage(locale, message),
		Data:    data,
	})
}

// Created sends a 201 response with data.
func Created(c *gin.Context, message string, data interface{}) {
	locale := RequestLocale(c)
	c.JSON(http.StatusCreated, Response{
		Success: true,
		Message: l10n.TranslateMessage(locale, message),
		Data:    data,
	})
}

// NoContent sends a 200 with a success message and no data.
func NoContent(c *gin.Context, message string) {
	locale := RequestLocale(c)
	c.JSON(http.StatusOK, Response{
		Success: true,
		Message: l10n.TranslateMessage(locale, message),
	})
}

// Paginated sends a 200 response with paginated data.
func Paginated(c *gin.Context, message string, data interface{}, page, perPage int, total int64) {
	lastPage := 1
	if perPage > 0 && total > 0 {
		lastPage = int((total + int64(perPage) - 1) / int64(perPage))
	}
	locale := RequestLocale(c)

	c.JSON(http.StatusOK, PaginatedResponse{
		Success: true,
		Message: l10n.TranslateMessage(locale, message),
		Data:    data,
		Meta: &PaginaMeta{
			Page:     page,
			PerPage:  perPage,
			Total:    total,
			LastPage: lastPage,
		},
	})
}

// ─── Error helpers ──────────────────────────────────────────────────────────

// BadRequest sends a 400 response.
func BadRequest(c *gin.Context, message string, errs interface{}) {
	locale := RequestLocale(c)
	c.JSON(http.StatusBadRequest, Response{
		Success: false,
		Message: l10n.TranslateMessage(locale, message),
		Errors:  l10n.TranslateErrors(locale, errs),
	})
}

// Unauthorized sends a 401 response.
func Unauthorized(c *gin.Context, message string) {
	if message == "" {
		message = "Unauthorized"
	}
	locale := RequestLocale(c)
	c.JSON(http.StatusUnauthorized, Response{
		Success: false,
		Message: l10n.TranslateMessage(locale, message),
	})
}

// Forbidden sends a 403 response.
func Forbidden(c *gin.Context, message string) {
	if message == "" {
		message = "Forbidden - you don't have permission"
	}
	locale := RequestLocale(c)
	c.JSON(http.StatusForbidden, Response{
		Success: false,
		Message: l10n.TranslateMessage(locale, message),
	})
}

// NotFound sends a 404 response.
func NotFound(c *gin.Context, message string) {
	if message == "" {
		message = "Resource not found"
	}
	locale := RequestLocale(c)
	c.JSON(http.StatusNotFound, Response{
		Success: false,
		Message: l10n.TranslateMessage(locale, message),
	})
}

// Conflict sends a 409 response.
func Conflict(c *gin.Context, message string) {
	locale := RequestLocale(c)
	c.JSON(http.StatusConflict, Response{
		Success: false,
		Message: l10n.TranslateMessage(locale, message),
	})
}

// UnprocessableEntity sends a 422 response with validation errors.
// Pesan puncak menggunakan ringkasan error pertama berbahasa Indonesia,
// dan objek errors dipertahankan untuk per-field binding di UI klien.
func UnprocessableEntity(c *gin.Context, errs interface{}) {
	norm := normalizeErrors(errs)
	msg := "Data yang dikirimkan tidak valid."
	for _, msgs := range norm {
		if len(msgs) > 0 && msgs[0] != "" {
			msg = msgs[0]
			break
		}
	}
	locale := RequestLocale(c)
	c.JSON(http.StatusUnprocessableEntity, Response{
		Success: false,
		Message: l10n.TranslateMessage(locale, msg),
		Errors:  l10n.TranslateErrors(locale, norm),
	})
}

func normalizeErrors(errs interface{}) map[string][]string {
	switch v := errs.(type) {
	case nil:
		return map[string][]string{"message": {"Validation failed"}}
	case map[string][]string:
		return v
	case gin.H:
		// gin.H adalah tipe terdefinisi, jadi harus dikonversi eksplisit sebelum
		// jatuh ke case map[string]interface{} di bawah.
		return normalizeErrors(map[string]interface{}(v))
	case map[string]string:
		out := make(map[string][]string, len(v))
		for field, msg := range v {
			out[field] = errorMessages(msg)
		}
		return out
	case map[string]interface{}:
		out := make(map[string][]string, len(v))
		for field, msg := range v {
			out[field] = errorMessages(msg)
		}
		return out
	case validator.ValidationErrors:
		out := make(map[string][]string, len(v))
		for _, fe := range v {
			field := toSnake(fe.Field())
			out[field] = append(out[field], validationMessage(fe))
		}
		return out
	case error:
		var ve validator.ValidationErrors
		if errors.As(v, &ve) {
			return normalizeErrors(ve)
		}
		errMsg := v.Error()
		if strings.Contains(errMsg, "unknown field") {
			return map[string][]string{"field": {"Field tidak dikenal atau tidak didukung"}}
		}
		if strings.Contains(errMsg, "invalid character") || strings.Contains(errMsg, "cannot unmarshal") || strings.Contains(errMsg, "unexpected EOF") {
			return map[string][]string{"format": {"Format data tidak valid"}}
		}
		return map[string][]string{"message": {errMsg}}
	case string:
		return map[string][]string{"message": {v}}
	default:
		return map[string][]string{"message": {fmt.Sprint(v)}}
	}
}

// errorMessages meratakan satu nilai errors - string, []string, atau list
// campuran - menjadi []string. Tanpa ini, map[string]interface{} jatuh ke
// branch default dan penulis melihat "map[image_path:...]" (sintaks Go) di UI.
func errorMessages(raw interface{}) []string {
	switch t := raw.(type) {
	case string:
		if t == "" {
			return []string{"nilai tidak valid"}
		}
		return []string{t}
	case []string:
		if len(t) > 0 {
			return t
		}
	case []interface{}:
		out := make([]string, 0, len(t))
		for _, item := range t {
			out = append(out, fmt.Sprint(item))
		}
		if len(out) > 0 {
			return out
		}
	}
	return []string{fmt.Sprint(raw)}
}

func validationMessage(fe validator.FieldError) string {
	field := toSnake(fe.Field())
	switch fe.Tag() {
	case "required":
		if field == "tos_accepted" {
			return "Setujui ketentuan layanan dan kebijakan privasi sebelum mendaftar."
		}
		if field == "age_confirmed" {
			return "Konfirmasi bahwa usia Anda memenuhi syarat sebelum mendaftar."
		}
		return field + " wajib diisi"
	case "email":
		return field + " harus berupa email yang valid"
	case "min":
		return field + " minimal " + fe.Param() + " karakter/nilai"
	case "max":
		return field + " maksimal " + fe.Param() + " karakter/nilai"
	case "oneof":
		return field + " harus salah satu dari: " + fe.Param()
	case "eqfield":
		return field + " tidak sama dengan " + toSnake(fe.Param())
	default:
		return field + " tidak valid (" + fe.Tag() + ")"
	}
}

// toSnake mengubah nama field Go (PenName) jadi nama JSON (pen_name).
func toSnake(s string) string {
	var b strings.Builder
	for i, r := range s {
		if r >= 'A' && r <= 'Z' {
			if i > 0 {
				b.WriteByte('_')
			}
			r += 'a' - 'A'
		}
		b.WriteRune(r)
	}
	return b.String()
}

// TooManyRequests sends a 429 response. Retry-After ikut dikirim di header dan
// body: tanpa angka itu klien hanya bisa menebak, dan percobaan ulang buta
// justru memperpanjang masa blokir reader di IP yang sama.
func TooManyRequests(c *gin.Context, retryAfterSeconds int) {
	if retryAfterSeconds <= 0 {
		retryAfterSeconds = 60
	}
	locale := RequestLocale(c)
	msg := fmt.Sprintf("Terlalu banyak permintaan. Tunggu %d detik lalu coba lagi.", retryAfterSeconds)
	c.Header("Retry-After", fmt.Sprintf("%d", retryAfterSeconds))
	c.JSON(http.StatusTooManyRequests, Response{
		Success: false,
		Message: l10n.TranslateMessage(locale, msg),
		Data:    map[string]int{"retry_after_seconds": retryAfterSeconds},
	})
}

// InternalError sends a 500 response.
func InternalError(c *gin.Context, message string) {
	if message == "" {
		message = "Internal server error"
	}
	locale := RequestLocale(c)
	c.JSON(http.StatusInternalServerError, Response{
		Success: false,
		Message: l10n.TranslateMessage(locale, message),
	})
}

// ServiceUnavailable sends a 503 response.
func ServiceUnavailable(c *gin.Context, message string) {
	locale := RequestLocale(c)
	c.JSON(http.StatusServiceUnavailable, Response{
		Success: false,
		Message: l10n.TranslateMessage(locale, message),
	})
}
