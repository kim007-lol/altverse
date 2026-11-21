package services

import (
	"aureader/backend/config"
	"aureader/backend/helper"
	"aureader/backend/models"
	"testing"
	"time"
)

func TestAdminTokenPairKeepsAbsoluteDeadlineInDatabaseAndAcrossRotation(t *testing.T) {
	previous := config.App
	config.App = &config.Config{JWTSecret: "admin-session-pair-test-secret", JWTAccessExpMinutes: 60, JWTRefreshExpDays: 7}
	t.Cleanup(func() { config.App = previous })
	started := time.Now().Add(-7 * time.Hour).Unix()
	var stored *models.RefreshToken
	pair, err := createTokenPair(&models.User{ID: 41, Role: "admin"}, 0, func(row *models.RefreshToken) error { copy := *row; stored = &copy; return nil }, started)
	if err != nil {
		t.Fatal("initial admin login failed", err)
	}
	access, err := helper.ParseToken(pair.AccessToken)
	if err != nil || access.AuthenticatedAt != started || access.ExpiresAt.Unix() != started+int64(helper.AdminSessionMaxAge/time.Second) {
		t.Fatalf("admin access deadline/auth time: %+v %v", access, err)
	}
	refresh, err := helper.ParseToken(pair.RefreshToken)
	if err != nil || refresh.AuthenticatedAt != started || refresh.ExpiresAt.Unix() != access.ExpiresAt.Unix() {
		t.Fatalf("admin refresh extended access deadline: %+v %v", refresh, err)
	}
	if stored == nil || stored.ExpiresAt.Unix() != refresh.ExpiresAt.Unix() {
		t.Fatalf("database refresh expiry does not match signed refresh: %+v", stored)
	}

	rotated, err := createTokenPair(&models.User{ID: 41, Role: "admin"}, 0, func(row *models.RefreshToken) error { copy := *row; stored = &copy; return nil }, helper.TokenSessionStart(refresh))
	if err != nil {
		t.Fatal("rotation before deadline failed", err)
	}
	rotatedClaims, err := helper.ParseToken(rotated.RefreshToken)
	if err != nil || rotatedClaims.ExpiresAt.Unix() != refresh.ExpiresAt.Unix() || stored.ExpiresAt.Unix() != refresh.ExpiresAt.Unix() {
		t.Fatal("refresh rotation extended the persisted admin deadline", err)
	}

	reader, err := createTokenPair(&models.User{ID: 42, Role: "reader"}, 0, func(row *models.RefreshToken) error { copy := *row; stored = &copy; return nil })
	if err != nil {
		t.Fatal("reader login failed", err)
	}
	readerClaims, err := helper.ParseToken(reader.RefreshToken)
	if err != nil || time.Until(readerClaims.ExpiresAt.Time) < 6*24*time.Hour {
		t.Fatal("normal reader refresh duration was shortened", err)
	}
}
