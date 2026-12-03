package admin

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"aureader/backend/services"
	"github.com/gin-gonic/gin"
)

type routingAdminSpy struct {
	AIRoutingAdminService
	calls int
}

func (s *routingAdminSpy) CreateKey(_ context.Context, id uint64, in services.AIRoutingKeyInput) (services.AIRoutingKeyView, error) {
	s.calls++
	return services.AIRoutingKeyView{ID: 9, ProviderID: id, Label: in.Label, MaskedKey: "••••1234", Status: "unknown"}, nil
}
func TestAIRoutingAdminCredentialEndpointRejectsOtherRolesAndNeverEchoesSecret(t *testing.T) {
	gin.SetMode(gin.TestMode)
	secret := "fake-private-provider-key-1234"
	for _, role := range []string{"", "reader", "author", "admin"} {
		spy := &routingAdminSpy{}
		handler := NewAIRoutingController(spy)
		router := gin.New()
		router.Use(func(c *gin.Context) { c.Set("user_role", role); c.Next() })
		router.POST("/providers/:id/keys", handler.CreateKey)
		w := httptest.NewRecorder()
		r := httptest.NewRequest(http.MethodPost, "/providers/5/keys", strings.NewReader(`{"label":"Primary","api_key":"`+secret+`","max_concurrent":2}`))
		r.Header.Set("Content-Type", "application/json")
		router.ServeHTTP(w, r)
		expected := http.StatusForbidden
		if role == "admin" {
			expected = http.StatusCreated
		}
		if w.Code != expected || strings.Contains(w.Body.String(), secret) || !strings.Contains(w.Header().Get("Cache-Control"), "no-store") {
			t.Fatalf("unsafe credential response: role=%s status=%d", role, w.Code)
		}
		if role != "admin" && spy.calls != 0 {
			t.Fatal("unauthorized role reached credential service")
		}
	}
}
func TestAIRoutingCredentialBindingCapsPayloadAndDoesNotEchoMalformedInput(t *testing.T) {
	gin.SetMode(gin.TestMode)
	secret := "fake-do-not-echo-key-1234"
	bodies := []string{`{"api_key":"` + secret + `",bad`, `{"api_key":"` + secret + `","unknown":"value"}`, `{"api_key":"` + strings.Repeat(secret, 1000) + `"}`, `{"api_key":"` + secret + `"} {"api_key":"other"}`}
	for _, body := range bodies {
		spy := &routingAdminSpy{}
		router := gin.New()
		router.Use(func(c *gin.Context) { c.Set("user_role", "admin"); c.Next() })
		router.POST("/providers/:id/keys", NewAIRoutingController(spy).CreateKey)
		w := httptest.NewRecorder()
		r := httptest.NewRequest(http.MethodPost, "/providers/5/keys", strings.NewReader(body))
		r.Header.Set("Content-Type", "application/json")
		router.ServeHTTP(w, r)
		if w.Code != http.StatusUnprocessableEntity || spy.calls != 0 || strings.Contains(w.Body.String(), secret) {
			t.Fatalf("malformed secret input leaked or reached service: %d", w.Code)
		}
	}
}
