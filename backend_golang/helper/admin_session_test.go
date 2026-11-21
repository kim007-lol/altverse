package helper

import (
	"aureader/backend/config"
	"github.com/golang-jwt/jwt/v5"
	"testing"
	"time"
)

func TestAdminSessionRequiresFreshLoginAfterEightHours(t *testing.T) {
	old := config.App
	config.App = &config.Config{JWTSecret: "session-test-secret", JWTAccessExpMinutes: 60, JWTRefreshExpDays: 7}
	t.Cleanup(func() { config.App = old })
	started := time.Now().Add(-7 * time.Hour).Unix()
	token, _, err := GenerateSessionRefreshToken(1, "admin", 0, 0, started)
	if err != nil {
		t.Fatal(err)
	}
	claims, err := ParseToken(token)
	if err != nil {
		t.Fatal(err)
	}
	if TokenSessionStart(claims) != started || claims.ExpiresAt.Unix() != started+int64(AdminSessionMaxAge/time.Second) {
		t.Fatalf("unexpected absolute deadline: %+v", claims)
	}
	rotated, _, err := GenerateSessionRefreshToken(1, "admin", 0, 0, TokenSessionStart(claims))
	if err != nil {
		t.Fatal(err)
	}
	next, err := ParseToken(rotated)
	if err != nil || next.ExpiresAt.Unix() != claims.ExpiresAt.Unix() {
		t.Fatal("rotation extended admin session")
	}
	for _, legacy := range []bool{false, true} {
		stale := &Claims{UserID: 1, Role: "admin", Type: RefreshToken, AuthenticatedAt: time.Now().Add(-9 * time.Hour).Unix(), RegisteredClaims: jwt.RegisteredClaims{IssuedAt: jwt.NewNumericDate(time.Now().Add(-9 * time.Hour)), ExpiresAt: jwt.NewNumericDate(time.Now().Add(time.Hour))}}
		if legacy {
			stale.AuthenticatedAt = 0
		}
		signed, err := jwt.NewWithClaims(jwt.SigningMethodHS256, stale).SignedString([]byte(config.App.JWTSecret))
		if err != nil {
			t.Fatal(err)
		}
		if _, err = ParseToken(signed); err == nil {
			t.Fatalf("stale admin session accepted legacy=%v", legacy)
		}
	}
	reader, _, err := GenerateSessionRefreshToken(2, "reader", 0, 0, time.Now().Add(-5*24*time.Hour).Unix())
	if err != nil {
		t.Fatal(err)
	}
	if _, err = ParseToken(reader); err != nil {
		t.Fatalf("reader session unexpectedly restricted: %v", err)
	}
}
