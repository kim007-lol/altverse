package helper

import (
	"crypto/sha256"
	"errors"
	"fmt"
	"time"

	"aureader/backend/config"
	"github.com/golang-jwt/jwt/v5"
	"github.com/google/uuid"
)

const ExternalReadMinSeconds = 15

type ExternalReadClaims struct {
	UserID     uint64 `json:"uid"`
	SeriesID   uint64 `json:"sid"`
	EpisodeID  uint64 `json:"eid"`
	Revision   int64  `json:"rev"`
	SourceHash string `json:"source"`
	PeerHash   string `json:"peer"`
	Purpose    string `json:"purpose"`
	jwt.RegisteredClaims
}

func ExternalReadPeer(ip, userAgent string) string {
	return fmt.Sprintf("%x", sha256.Sum256([]byte(ip+"\x00"+userAgent)))
}
func externalSourceHash(source string) string {
	return fmt.Sprintf("%x", sha256.Sum256([]byte(source)))
}
func externalReadSigningKey() ([]byte, error) {
	if config.App == nil || len(config.App.JWTSecret) < 32 {
		return nil, errors.New("external read signing unavailable")
	}
	return []byte(config.App.JWTSecret), nil
}

// This token attests elapsed server time since an authorized reader entry. It
// cannot prove human attention or that a cross-origin story was actually read.
func GenerateExternalReadToken(userID, seriesID, episodeID uint64, revision int64, source, peer string, now time.Time) (string, error) {
	key, err := externalReadSigningKey()
	if err != nil {
		return "", err
	}
	claims := ExternalReadClaims{UserID: userID, SeriesID: seriesID, EpisodeID: episodeID, Revision: revision, SourceHash: externalSourceHash(source), PeerHash: peer, Purpose: "external_read", RegisteredClaims: jwt.RegisteredClaims{ID: uuid.NewString(), Issuer: "altverse-external-read", IssuedAt: jwt.NewNumericDate(now), NotBefore: jwt.NewNumericDate(now.Add(ExternalReadMinSeconds * time.Second)), ExpiresAt: jwt.NewNumericDate(now.Add(15 * time.Minute))}}
	return jwt.NewWithClaims(jwt.SigningMethodHS256, claims).SignedString(key)
}

func VerifyExternalReadToken(token string, userID, seriesID, episodeID uint64, revision int64, source, peer string, now time.Time) (*ExternalReadClaims, error) {
	if len(token) == 0 || len(token) > 4096 {
		return nil, errors.New("invalid external read token")
	}
	key, err := externalReadSigningKey()
	if err != nil {
		return nil, err
	}
	claims := &ExternalReadClaims{}
	parsed, err := jwt.ParseWithClaims(token, claims, func(t *jwt.Token) (any, error) { return key, nil }, jwt.WithValidMethods([]string{"HS256"}), jwt.WithIssuer("altverse-external-read"), jwt.WithExpirationRequired(), jwt.WithIssuedAt(), jwt.WithTimeFunc(func() time.Time { return now }))
	if err != nil {
		return nil, err
	}
	if !parsed.Valid || claims.Purpose != "external_read" || claims.UserID != userID || claims.SeriesID != seriesID || claims.EpisodeID != episodeID || claims.Revision != revision || claims.SourceHash != externalSourceHash(source) || claims.PeerHash != peer || claims.IssuedAt == nil || claims.NotBefore == nil || claims.ExpiresAt == nil || claims.NotBefore.Time.Sub(claims.IssuedAt.Time) < ExternalReadMinSeconds*time.Second {
		return nil, errors.New("external read scope mismatch")
	}
	return claims, nil
}
