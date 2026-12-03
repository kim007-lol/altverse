package ws

import (
	"context"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	"aureader/backend/config"
	"aureader/backend/helper"
	"aureader/backend/middleware"

	"github.com/coder/websocket"
	"github.com/gin-gonic/gin"
	"github.com/redis/go-redis/v9"
)

func TestWebSocketSessionTicketFixture(t *testing.T) {
	if os.Getenv("ALTVERSE_PLAYAUTH_QC_REDIS") != "1" {
		t.Skip("set ALTVERSE_PLAYAUTH_QC_REDIS=1 for local Redis on 56390")
	}
	redisClient := redis.NewClient(&redis.Options{Addr: "127.0.0.1:56390"})
	t.Cleanup(func() { _ = redisClient.Close() })
	before := config.App
	config.App = &config.Config{JWTSecret: "websocket-ticket-fixture", JWTAccessExpMinutes: 5}
	t.Cleanup(func() { config.App = before; middleware.SetUserStatusChecker(nil) })
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	revoked := make(chan struct{})
	middleware.SetUserStatusChecker(func(context.Context, uint64) (middleware.UserSessionStatus, error) {
		select {
		case <-revoked:
			return middleware.UserSessionStatus{Deleted: true}, nil
		default:
			return middleware.UserSessionStatus{}, nil
		}
	})
	hub := NewHub(redisClient, []string{"https://altverse.test"})
	router := gin.New()
	router.GET("/ws", hub.GinHandler())
	server := httptest.NewServer(router)
	defer server.Close()
	url := strings.Replace(server.URL, "http", "ws", 1) + "/ws"
	token, err := helper.GenerateAccessToken(8, "reader")
	if err != nil {
		t.Fatal(err)
	}
	claims, err := helper.ParseToken(token)
	if err != nil {
		t.Fatal(err)
	}
	issue := func() string {
		t.Helper()
		ticket, issueErr := IssueTicket(ctx, redisClient, claims)
		if issueErr != nil {
			t.Fatal(issueErr)
		}
		ttl, ttlErr := redisClient.TTL(ctx, ticketKey(ticket)).Result()
		if ttlErr != nil || ttl < 1 || ttl > TicketTTL {
			t.Fatalf("unexpected ticket expiry: %s %v", ttl, ttlErr)
		}
		return ticket
	}
	refused := func(query string) {
		t.Helper()
		conn, response, dialErr := websocket.Dial(ctx, url+query, nil)
		if dialErr == nil {
			_ = conn.CloseNow()
			t.Fatal("accepted invalid session")
		}
		if response == nil || response.StatusCode != 401 {
			t.Fatalf("unexpected handshake error: %v", dialErr)
		}
	}
	refused("?token=" + token)
	ticket := issue()
	conn, _, err := websocket.Dial(ctx, url+"?ticket="+ticket, nil)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.CloseNow()
	if _, _, err := conn.Read(ctx); err != nil {
		t.Fatal("connection did not receive initial frame")
	}
	refused("?ticket=" + ticket)
	stale := issue()
	close(revoked)
	hub.DisconnectUserSessions(8)
	if _, _, err := conn.Read(ctx); err == nil || ctx.Err() != nil {
		t.Fatalf("revoked session did not close promptly: %v", err)
	}
	refused("?ticket=" + stale)
}
