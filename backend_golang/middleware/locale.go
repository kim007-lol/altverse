package middleware

import (
	"aureader/backend/pkg/l10n"

	"github.com/gin-gonic/gin"
)

// Locale parses the Accept-Language header and stores "request_locale" ("en" or "id")
// in the Gin context when a supported locale is requested.
func Locale() gin.HandlerFunc {
	return func(c *gin.Context) {
		if lang := l10n.ParseAcceptLanguage(c.GetHeader("Accept-Language")); lang != "" {
			c.Set(l10n.ContextKey, lang)
		}
		c.Next()
	}
}
