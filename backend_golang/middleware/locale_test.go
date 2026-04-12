package middleware

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"aureader/backend/errorhandler"
	"aureader/backend/helper"

	"github.com/gin-gonic/gin"
)

func TestLocaleMiddlewareAndResponseTranslation(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	r.Use(Locale())
	r.GET("/test-error", func(c *gin.Context) {
		err := errorhandler.NewUnauthorized("Email atau kata sandi salah.")
		helper.Unauthorized(c, err.Message)
	})
	r.GET("/test-ok", func(c *gin.Context) {
		helper.OK(c, "Profile updated", gin.H{"ok": true})
	})

	// 1. Accept-Language: en -> translates Indonesian error to English
	wEn := httptest.NewRecorder()
	reqEn := httptest.NewRequest(http.MethodGet, "/test-error", nil)
	reqEn.Header.Set("Accept-Language", "en-US,en;q=0.9")
	r.ServeHTTP(wEn, reqEn)
	var respEn helper.Response
	if err := json.Unmarshal(wEn.Body.Bytes(), &respEn); err != nil {
		t.Fatalf("unmarshal en response: %v", err)
	}
	if respEn.Message != "Invalid email or password." {
		t.Fatalf("en message = %q, want %q", respEn.Message, "Invalid email or password.")
	}

	// 2. Accept-Language: id -> translates English success message to Indonesian
	wId := httptest.NewRecorder()
	reqId := httptest.NewRequest(http.MethodGet, "/test-ok", nil)
	reqId.Header.Set("Accept-Language", "id-ID,id;q=0.9")
	r.ServeHTTP(wId, reqId)
	var respId helper.Response
	if err := json.Unmarshal(wId.Body.Bytes(), &respId); err != nil {
		t.Fatalf("unmarshal id response: %v", err)
	}
	if respId.Message != "Profil berhasil diperbarui" {
		t.Fatalf("id message = %q, want %q", respId.Message, "Profil berhasil diperbarui")
	}

	// 3. No Accept-Language header -> preserves original strings untouched
	wRaw := httptest.NewRecorder()
	reqRaw := httptest.NewRequest(http.MethodGet, "/test-error", nil)
	r.ServeHTTP(wRaw, reqRaw)
	var respRaw helper.Response
	if err := json.Unmarshal(wRaw.Body.Bytes(), &respRaw); err != nil {
		t.Fatalf("unmarshal raw response: %v", err)
	}
	if respRaw.Message != "Email atau kata sandi salah." {
		t.Fatalf("raw message = %q, want %q", respRaw.Message, "Email atau kata sandi salah.")
	}
}
