package middleware

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"aureader/backend/config"
	"aureader/backend/helper"

	"github.com/gin-gonic/gin"
)

func TestSessionEpochEnforcedInRequiredAndOptionalAuth(t *testing.T) {
	previous := config.App
	config.App = &config.Config{JWTSecret: "runtime-session-test-fixture", JWTAccessExpMinutes: 10}
	t.Cleanup(func() { config.App = previous; SetUserStatusChecker(nil) })
	cutoff := time.Now().UTC().Truncate(time.Microsecond)
	old, err := helper.GenerateAccessToken(7, "reader")
	if err != nil {
		t.Fatal(err)
	}
	current, err := helper.GenerateSessionAccessToken(7, "reader", cutoff.UnixMicro(), 0)
	if err != nil {
		t.Fatal(err)
	}
	status := UserSessionStatus{Epoch: cutoff.UnixMicro()}
	var storageErr error
	SetUserStatusChecker(func(_ context.Context, id uint64) (UserSessionStatus, error) {
		if id != 7 {
			t.Fatalf("unexpected subject: %d", id)
		}
		return status, storageErr
	})
	router := gin.New()
	respond := func(c *gin.Context) {
		if GetUserID(c) == 0 {
			c.Status(http.StatusNoContent)
			return
		}
		c.Status(http.StatusOK)
	}
	router.GET("/private", Auth(), respond)
	router.GET("/optional", OptionalAuth(), respond)
	check := func(route, token string, want int) {
		t.Helper()
		r := httptest.NewRequest(http.MethodGet, route, nil)
		r.Header.Set("Authorization", "Bearer "+token)
		w := httptest.NewRecorder()
		router.ServeHTTP(w, r)
		if w.Code != want {
			t.Fatalf("%s status=%d want=%d", route, w.Code, want)
		}
	}
	check("/private", old, http.StatusUnauthorized)
	check("/optional", old, http.StatusNoContent)
	check("/private", current, http.StatusOK)
	check("/optional", current, http.StatusOK)
	status.Deleted = true
	check("/private", current, http.StatusUnauthorized)
	check("/optional", current, http.StatusNoContent)
	storageErr = errors.New("authoritative storage unavailable")
	check("/private", current, http.StatusServiceUnavailable)
	check("/optional", current, http.StatusNoContent)
}
