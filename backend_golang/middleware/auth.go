package middleware

import (
	"context"
	"errors"
	"strings"
	"time"

	"aureader/backend/helper"

	"github.com/gin-gonic/gin"
	"github.com/redis/go-redis/v9"
	"gorm.io/gorm"
)

var tokenBlacklistClient *redis.Client
var userStatusChecker func(context.Context, uint64) (UserSessionStatus, error)
var sessionDisconnectHook func(uint64)

// UserSessionStatus is the authoritative account state at the time a request
// authenticates. An epoch of zero also accepts tokens minted before migration.
type UserSessionStatus struct {
	Deleted bool
	Epoch   int64
}

func SetUserStatusChecker(fn func(context.Context, uint64) (UserSessionStatus, error)) {
	userStatusChecker = fn
}

func UserStatusFromDB(db *gorm.DB) func(context.Context, uint64) (UserSessionStatus, error) {
	return func(ctx context.Context, userID uint64) (UserSessionStatus, error) {
		var row struct {
			DeletedAt       *time.Time
			TokenValidAfter *time.Time
			BannedUntil     *time.Time
			AccountErasedAt *time.Time
		}
		err := db.WithContext(ctx).Table("usr_users").
			Select("deleted_at", "token_valid_after", "banned_until", "account_erased_at").Where("id = ?", userID).Take(&row).Error
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return UserSessionStatus{Deleted: true}, nil
		}
		blocked := row.DeletedAt != nil || row.AccountErasedAt != nil || (row.BannedUntil != nil && row.BannedUntil.After(time.Now()))
		return UserSessionStatus{Deleted: blocked, Epoch: SessionEpoch(row.TokenValidAfter)}, err
	}
}

func SessionEpoch(cutoff *time.Time) int64 {
	if cutoff == nil {
		return 0
	}
	return cutoff.UnixMicro()
}

func SetSessionDisconnectHook(fn func(uint64)) { sessionDisconnectHook = fn }

// NotifySessionRevoked runs after the database transaction commits.
func NotifySessionRevoked(userID uint64) {
	if sessionDisconnectHook != nil && userID > 0 {
		sessionDisconnectHook(userID)
	}
}

// SetTokenBlacklistRedis menghubungkan client Redis untuk pengecekan blacklist token JTI.
func SetTokenBlacklistRedis(rdb *redis.Client) {
	tokenBlacklistClient = rdb
}

func isTokenBlacklisted(ctx context.Context, jti string) (bool, error) {
	if tokenBlacklistClient == nil || jti == "" {
		return false, nil
	}
	val, err := tokenBlacklistClient.Get(ctx, "blacklist:jti:"+jti).Result()
	if errors.Is(err, redis.Nil) {
		return false, nil
	}
	return val != "", err
}

// ValidateSession is shared by HTTP and WebSocket tickets.
func ValidateSession(ctx context.Context, claims *helper.Claims) (bool, error) {
	if claims == nil || claims.UserID == 0 || claims.Type != helper.AccessToken ||
		claims.ID == "" || claims.ExpiresAt == nil || !claims.ExpiresAt.After(time.Now()) {
		return false, nil
	}
	if userStatusChecker != nil {
		status, err := userStatusChecker(ctx, uint64(claims.UserID))
		if err != nil {
			return false, err
		}
		if status.Deleted || status.Epoch != claims.SessionEpoch {
			return false, nil
		}
	}
	revoked, err := isTokenBlacklisted(ctx, claims.ID)
	return !revoked && err == nil, err
}

func SessionClaims(c *gin.Context) *helper.Claims {
	value, _ := c.Get("session_claims")
	claims, _ := value.(*helper.Claims)
	return claims
}

func setSessionClaims(c *gin.Context, claims *helper.Claims) {
	c.Set("user_id", claims.UserID)
	c.Set("user_role", claims.Role)
	c.Set("token_jti", claims.ID)
	c.Set("session_claims", claims)
}

// Auth validates the JWT Bearer token and injects user claims into the context.
func Auth() gin.HandlerFunc {
	return func(c *gin.Context) {
		authHeader := c.GetHeader("Authorization")
		if authHeader == "" || !strings.HasPrefix(authHeader, "Bearer ") {
			helper.Unauthorized(c, "Missing or invalid Authorization header")
			c.Abort()
			return
		}

		tokenStr := strings.TrimPrefix(authHeader, "Bearer ")
		claims, err := helper.ParseToken(tokenStr)
		// Refresh token tidak boleh dipakai sebagai access token: umurnya panjang
		// dan hanya untuk endpoint /auth/refresh.
		if err != nil || claims.Type != helper.AccessToken {
			helper.Unauthorized(c, "Invalid or expired token")
			c.Abort()
			return
		}

		valid, err := ValidateSession(c.Request.Context(), claims)
		if err != nil {
			helper.ServiceUnavailable(c, "Sesi belum dapat diperiksa. Silakan coba lagi.")
			c.Abort()
			return
		}
		if !valid {
			helper.Unauthorized(c, "Token telah dicabut (logged out)")
			c.Abort()
			return
		}

		setSessionClaims(c, claims)

		c.Next()
	}
}

// OptionalAuth parses the JWT Bearer token if present and valid, injecting user claims,
// or continues anonymously (user_id = 0) if no token is provided.
func OptionalAuth() gin.HandlerFunc {
	return func(c *gin.Context) {
		authHeader := c.GetHeader("Authorization")
		if strings.HasPrefix(authHeader, "Bearer ") {
			tokenStr := strings.TrimPrefix(authHeader, "Bearer ")
			if claims, err := helper.ParseToken(tokenStr); err == nil && claims.Type == helper.AccessToken {
				if valid, _ := ValidateSession(c.Request.Context(), claims); valid {
					setSessionClaims(c, claims)
				}
			}
		}
		c.Next()
	}
}

// GetUserID extracts the authenticated user ID from the Gin context.
func GetUserID(c *gin.Context) uint {
	id, _ := c.Get("user_id")
	if uid, ok := id.(uint); ok {
		return uid
	}
	return 0
}

// GetUserRole extracts the authenticated user role from the Gin context.
func GetUserRole(c *gin.Context) string {
	role, _ := c.Get("user_role")
	if r, ok := role.(string); ok {
		return r
	}
	return ""
}
