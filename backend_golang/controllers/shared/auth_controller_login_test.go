package shared

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type stubLoginAuthService struct {
	failNext bool
}

func (s *stubLoginAuthService) Register(services.RegisterInput) (*models.User, *services.TokenPair, error) {
	return nil, nil, errorhandler.NewBadRequest("unused")
}

func (s *stubLoginAuthService) Login(input services.LoginInput) (*models.User, *services.TokenPair, error) {
	if s.failNext || input.Password != "correct-password" {
		return nil, nil, errorhandler.NewUnauthorized("Email atau kata sandi salah")
	}
	return &models.User{ID: 7, Email: input.Email, Role: "reader"}, &services.TokenPair{
		AccessToken:  "access-ok",
		RefreshToken: "refresh-ok",
	}, nil
}

func (s *stubLoginAuthService) LoginWithGoogle(services.GoogleLoginInput) (*services.GoogleLoginResult, error) {
	return nil, errorhandler.NewBadRequest("unused")
}

func (s *stubLoginAuthService) GetGoogleLinkStatus(uint64) (*models.SocialAccount, error) {
	return nil, nil
}

func (s *stubLoginAuthService) LinkGoogle(uint64, services.GoogleLoginInput) (*models.SocialAccount, error) {
	return nil, errorhandler.NewBadRequest("unused")
}

func (s *stubLoginAuthService) RefreshTokens(string) (*services.TokenPair, error) {
	return nil, errorhandler.NewBadRequest("unused")
}

func (s *stubLoginAuthService) SwitchRole(uint64, string, services.SwitchRoleProfile) (*models.User, *services.TokenPair, error) {
	return nil, nil, errorhandler.NewBadRequest("unused")
}

func (s *stubLoginAuthService) Logout(string) error { return nil }

func (s *stubLoginAuthService) LogoutAll(uint64) error { return nil }

func resetLocalLoginBuckets() {
	localFailMu.Lock()
	defer localFailMu.Unlock()
	localFails = map[string]loginAttemptBucket{}
}

func performTestLogin(r *gin.Engine, ip, email, password string) *httptest.ResponseRecorder {
	body, _ := json.Marshal(map[string]string{
		"email":    email,
		"password": password,
	})
	req := httptest.NewRequest(http.MethodPost, "/api/v1/auth/login", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	req.RemoteAddr = ip + ":12345"
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)
	return w
}

func TestLoginRateLimitsByIPAndEmail(t *testing.T) {
	gin.SetMode(gin.TestMode)
	resetLocalLoginBuckets()
	t.Cleanup(resetLocalLoginBuckets)

	ctrl := NewAuthController(&stubLoginAuthService{failNext: true}, nil, nil)
	r := gin.New()
	r.POST("/api/v1/auth/login", ctrl.Login)

	const targetEmail = "Victim@Example.COM"
	const firstIP = "203.0.113.10"

	for i := 0; i < maxFailedLogins; i++ {
		w := performTestLogin(r, firstIP, targetEmail, "wrong-password")
		if w.Code != http.StatusUnauthorized {
			t.Fatalf("attempt %d: expected 401, got %d (%s)", i+1, w.Code, w.Body.String())
		}
	}

	// Same IP & email must now be blocked with 429 + Retry-After: 900.
	wSame := performTestLogin(r, firstIP, targetEmail, "wrong-password")
	if wSame.Code != http.StatusTooManyRequests {
		t.Fatalf("blocked attempt (same ip+email): expected 429, got %d", wSame.Code)
	}
	if got := wSame.Header().Get("Retry-After"); got != failedRetryAfterSec {
		t.Fatalf("expected Retry-After=%s, got %q", failedRetryAfterSec, got)
	}

	// Rotating IP against the same account email must still be blocked.
	wRotatedIP := performTestLogin(r, "203.0.113.99", "victim@example.com", "wrong-password")
	if wRotatedIP.Code != http.StatusTooManyRequests {
		t.Fatalf("blocked attempt (rotated ip, same email): expected 429, got %d", wRotatedIP.Code)
	}

	// Same IP trying a different account email must also be blocked.
	wOtherEmail := performTestLogin(r, firstIP, "other@example.com", "wrong-password")
	if wOtherEmail.Code != http.StatusTooManyRequests {
		t.Fatalf("blocked attempt (same ip, other email): expected 429, got %d", wOtherEmail.Code)
	}
}

func TestLoginSuccessClearsFailedAttempts(t *testing.T) {
	gin.SetMode(gin.TestMode)
	resetLocalLoginBuckets()
	t.Cleanup(resetLocalLoginBuckets)

	ctrl := NewAuthController(&stubLoginAuthService{}, nil, nil)
	r := gin.New()
	r.POST("/api/v1/auth/login", ctrl.Login)

	const email = "reader@example.com"
	const ip = "198.51.100.20"

	for i := 0; i < 4; i++ {
		if w := performTestLogin(r, ip, email, "wrong-password"); w.Code != http.StatusUnauthorized {
			t.Fatalf("pre-failure %d: expected 401, got %d", i+1, w.Code)
		}
	}

	if w := performTestLogin(r, ip, email, "correct-password"); w.Code != http.StatusOK {
		t.Fatalf("expected 200 on valid password before lockout, got %d (%s)", w.Code, w.Body.String())
	}

	// Bucket was cleared, so up to maxFailedLogins failures are permitted again before 429.
	for i := 0; i < maxFailedLogins; i++ {
		if w := performTestLogin(r, ip, email, "wrong-password"); w.Code != http.StatusUnauthorized {
			t.Fatalf("post-reset failure %d: expected 401, got %d", i+1, w.Code)
		}
	}
	if w := performTestLogin(r, ip, email, "wrong-password"); w.Code != http.StatusTooManyRequests {
		t.Fatalf("expected 429 after fresh %d failures, got %d", maxFailedLogins, w.Code)
	}
}
