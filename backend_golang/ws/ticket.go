package ws

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"time"

	"aureader/backend/helper"

	"github.com/redis/go-redis/v9"
)

const TicketTTL = 30 * time.Second

var errTicketUnavailable = errors.New("WebSocket ticket unavailable")

func ticketKey(ticket string) string {
	digest := sha256.Sum256([]byte(ticket))
	return "ws:ticket:" + hex.EncodeToString(digest[:])
}

func IssueTicket(ctx context.Context, redisClient *redis.Client, claims *helper.Claims) (string, error) {
	if redisClient == nil || claims == nil {
		return "", errTicketUnavailable
	}
	secret := make([]byte, 32)
	if _, err := rand.Read(secret); err != nil {
		return "", err
	}
	ticket := base64.RawURLEncoding.EncodeToString(secret)
	payload, err := json.Marshal(claims)
	if err != nil {
		return "", err
	}
	inserted, err := redisClient.SetNX(ctx, ticketKey(ticket), payload, TicketTTL).Result()
	if err != nil || !inserted {
		return "", errTicketUnavailable
	}
	return ticket, nil
}

func consumeTicket(ctx context.Context, redisClient *redis.Client, ticket string) (*helper.Claims, error) {
	if redisClient == nil || len(ticket) != base64.RawURLEncoding.EncodedLen(32) {
		return nil, errTicketUnavailable
	}
	if data, err := base64.RawURLEncoding.Strict().DecodeString(ticket); err != nil || len(data) != 32 {
		return nil, errTicketUnavailable
	}
	payload, err := redisClient.GetDel(ctx, ticketKey(ticket)).Bytes()
	if err != nil {
		return nil, errTicketUnavailable
	}
	var claims helper.Claims
	if err := json.Unmarshal(payload, &claims); err != nil {
		return nil, errTicketUnavailable
	}
	return &claims, nil
}
