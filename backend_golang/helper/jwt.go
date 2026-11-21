package helper

import (
	"errors"
	"fmt"
	"time"

	"aureader/backend/config"

	"github.com/golang-jwt/jwt/v5"
	"github.com/google/uuid"
)

// TokenType distinguishes access tokens from refresh tokens.
type TokenType string

const (
	AccessToken  TokenType = "access"
	RefreshToken TokenType = "refresh"
)

// Claims is the JWT payload for AU Reader tokens.
type Claims struct {
	UserID           uint      `json:"sub"`
	Role             string    `json:"role"`
	Type             TokenType `json:"type"`
	SessionEpoch     int64     `json:"session_epoch,omitempty"`
	GoogleVerifiedAt int64     `json:"google_verified_at,omitempty"`
	jwt.RegisteredClaims
}

// GenerateAccessToken creates a signed JWT access token (short-lived).
func GenerateAccessToken(userID uint, role string) (string, error) {
	return GenerateSessionAccessToken(userID, role, 0, 0)
}

func GenerateSessionAccessToken(userID uint, role string, epoch, googleVerifiedAt int64) (string, error) {
	signed, _, err := issueSessionToken(userID, role, AccessToken, epoch, googleVerifiedAt, time.Duration(config.App.JWTAccessExpMinutes)*time.Minute)
	return signed, err
}

func GenerateRefreshToken(userID uint, role string) (string, string, error) {
	return GenerateSessionRefreshToken(userID, role, 0, 0)
}

func GenerateSessionRefreshToken(userID uint, role string, epoch, googleVerifiedAt int64) (string, string, error) {
	return issueSessionToken(userID, role, RefreshToken, epoch, googleVerifiedAt, time.Duration(config.App.JWTRefreshExpDays)*24*time.Hour)
}

func issueSessionToken(userID uint, role string, kind TokenType, epoch, googleVerifiedAt int64, duration time.Duration) (string, string, error) {
	now := time.Now()
	jti := uuid.NewString()
	claims := &Claims{
		UserID:           userID,
		Role:             role,
		Type:             kind,
		SessionEpoch:     epoch,
		GoogleVerifiedAt: googleVerifiedAt,
		RegisteredClaims: jwt.RegisteredClaims{
			ID:        jti,
			Subject:   fmt.Sprintf("%d", userID),
			ExpiresAt: jwt.NewNumericDate(now.Add(duration)),
			IssuedAt:  jwt.NewNumericDate(now),
			Issuer:    "aureader",
		},
	}

	token := jwt.NewWithClaims(jwt.SigningMethodHS256, claims)
	signed, err := token.SignedString([]byte(config.App.JWTSecret))
	return signed, jti, err
}

// ParseToken validates a JWT string and returns its Claims.
func ParseToken(tokenString string) (*Claims, error) {
	token, err := jwt.ParseWithClaims(tokenString, &Claims{}, func(t *jwt.Token) (interface{}, error) {
		if _, ok := t.Method.(*jwt.SigningMethodHMAC); !ok {
			return nil, fmt.Errorf("unexpected signing method: %v", t.Header["alg"])
		}
		return []byte(config.App.JWTSecret), nil
	})
	if err != nil {
		return nil, err
	}

	claims, ok := token.Claims.(*Claims)
	if !ok || !token.Valid {
		return nil, errors.New("invalid token")
	}

	return claims, nil
}
