package shared

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"net/http"
	"strings"
	"sync"
	"time"

	"aureader/backend/controllers"
	"aureader/backend/dto"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/pkg/l10n"
	"aureader/backend/repositories"
	"aureader/backend/services"
	"aureader/backend/ws"

	"github.com/gin-gonic/gin"
	"github.com/redis/go-redis/v9"
)

const (
	maxFailedLogins     = 8
	failedLoginWindow   = 15 * time.Minute
	failedRetryAfterSec = "900"
)

type loginAttemptBucket struct {
	count   int
	expires time.Time
}

var (
	localFailMu sync.Mutex
	localFails  = map[string]loginAttemptBucket{}
)

func loginFailKeys(ip, email string) []string {
	keys := []string{"auth:failed_login:ip:" + strings.TrimSpace(ip)}
	normEmail := strings.ToLower(strings.TrimSpace(email))
	if normEmail != "" {
		sum := sha256.Sum256([]byte(normEmail))
		keys = append(keys, "auth:failed_login:acct:"+hex.EncodeToString(sum[:12]))
	}
	return keys
}

func localFailGet(key string, now time.Time) int {
	localFailMu.Lock()
	defer localFailMu.Unlock()
	b, ok := localFails[key]
	if !ok || now.After(b.expires) {
		delete(localFails, key)
		return 0
	}
	return b.count
}

func localFailIncr(key string, now time.Time) int {
	localFailMu.Lock()
	defer localFailMu.Unlock()
	if len(localFails) > 4096 {
		for k, v := range localFails {
			if now.After(v.expires) {
				delete(localFails, k)
			}
		}
	}
	b, ok := localFails[key]
	if !ok || now.After(b.expires) {
		b = loginAttemptBucket{count: 0, expires: now.Add(failedLoginWindow)}
	}
	b.count++
	localFails[key] = b
	return b.count
}

func localFailReset(key string) {
	localFailMu.Lock()
	defer localFailMu.Unlock()
	delete(localFails, key)
}

type AuthController struct {
	authSvc     services.AuthService
	userRepo    repositories.UserRepository
	activitySvc services.ActivityService
	rdb         *redis.Client
}

func NewAuthController(
	authSvc services.AuthService,
	userRepo repositories.UserRepository,
	activitySvc services.ActivityService,
) *AuthController {
	return &AuthController{authSvc: authSvc, userRepo: userRepo, activitySvc: activitySvc}
}

func (h *AuthController) SetRedis(rdb *redis.Client) {
	h.rdb = rdb
}

func (h *AuthController) Register(c *gin.Context) {
	var req dto.RegisterRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	user, pair, err := h.authSvc.Register(services.RegisterInput{
		Name:         req.Name,
		Username:     req.Username,
		Email:        req.Email,
		Password:     req.Password,
		Role:         req.Role,
		PenName:      req.PenName,
		Bio:          req.Bio,
		TosAccepted:  req.TosAccepted,
		AgeConfirmed: req.AgeConfirmed,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	// Registrasi langsung memberi sesi login: catat misi login harian + XP.
	if h.activitySvc != nil {
		h.activitySvc.Record(user.ID, "login")
	}

	helper.Created(c, "Registration successful", gin.H{
		"user":          user,
		"access_token":  pair.AccessToken,
		"refresh_token": pair.RefreshToken,
	})
}

func (h *AuthController) Login(c *gin.Context) {
	var req dto.LoginRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	ip := c.ClientIP()
	keys := loginFailKeys(ip, req.Email)
	now := time.Now()
	if h.isLoginBlocked(c, keys, now) {
		c.Header("Retry-After", failedRetryAfterSec)
		c.JSON(http.StatusTooManyRequests, helper.Response{
			Success: false,
			Message: l10n.TranslateMessage(helper.RequestLocale(c), "Terlalu banyak percobaan masuk yang gagal. Silakan coba lagi dalam 15 menit."),
		})
		return
	}

	user, pair, err := h.authSvc.Login(services.LoginInput{
		Email:    req.Email,
		Password: req.Password,
	})
	if err != nil {
		h.recordFailedLogin(c, keys, now)
		controllers.HandleErr(c, err)
		return
	}

	h.clearFailedLogin(c, keys)

	if h.activitySvc != nil {
		h.activitySvc.Record(user.ID, "login")
	}

	helper.OK(c, "Login successful", gin.H{
		"user":          user,
		"access_token":  pair.AccessToken,
		"refresh_token": pair.RefreshToken,
	})
}

func (h *AuthController) Refresh(c *gin.Context) {
	var req dto.RefreshRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	pair, err := h.authSvc.RefreshTokens(req.RefreshToken)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	helper.OK(c, "Token refreshed", gin.H{
		"access_token":  pair.AccessToken,
		"refresh_token": pair.RefreshToken,
	})
}

func (h *AuthController) Logout(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))

	// Klien boleh mengirim refresh token untuk mencabut sesi ini saja.
	var req dto.RefreshRequest
	if err := c.ShouldBindJSON(&req); err == nil && req.RefreshToken != "" {
		if claims, parseErr := helper.ParseToken(req.RefreshToken); parseErr == nil &&
			claims.Type == helper.RefreshToken && uint64(claims.UserID) == userID {
			access := middleware.SessionClaims(c)
			if access == nil || access.ExpiresAt == nil || h.rdb == nil ||
				h.rdb.Set(c.Request.Context(), "blacklist:jti:"+access.ID, "revoked", time.Until(access.ExpiresAt.Time)).Err() != nil {
				// Redis failure must not make logout appear successful while
				// its access token can still be reused. Revoke this account's
				// sessions through the authoritative database instead.
				h.LogoutAll(c)
				return
			}
			if err := h.authSvc.Logout(claims.ID); err != nil {
				h.LogoutAll(c)
				return
			}
			middleware.NotifySessionRevoked(userID)
			helper.NoContent(c, "Logged out successfully")
			return
		}
	}

	// Access token JTI tidak pernah disimpan di usr_refresh_tokens (yang disimpan
	// hanya JTI refresh token), sehingga `Logout(accessJTI)` pada versi lama
	// tidak mencabut apa pun. Tanpa refresh token di body, cabut semua sesi user.
	h.LogoutAll(c)
}

func (h *AuthController) LogoutAll(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	if err := h.authSvc.LogoutAll(userID); err != nil {
		helper.InternalError(c, "Sesi belum dapat diakhiri. Silakan coba lagi.")
		return
	}
	helper.NoContent(c, "All sessions terminated")
}

type accountDeletionService interface {
	AccountDeletionStatus(context.Context, *helper.Claims) (services.AccountDeletionStatus, error)
	DeleteAccount(context.Context, *helper.Claims, string, string) error
}

func (h *AuthController) AccountDeletionStatus(c *gin.Context) {
	svc, ok := h.authSvc.(accountDeletionService)
	if !ok {
		helper.ServiceUnavailable(c, "Pengaturan penghapusan akun belum tersedia.")
		return
	}
	status, err := svc.AccountDeletionStatus(c.Request.Context(), middleware.SessionClaims(c))
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	c.Header("Cache-Control", "no-store, private")
	helper.OK(c, "Konfirmasi penghapusan akun", status)
}

func (h *AuthController) DeleteAccount(c *gin.Context) {
	var req dto.DeleteAccountRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.BadRequest(c, "Periksa konfirmasi penghapusan akun.", nil)
		return
	}
	svc, ok := h.authSvc.(accountDeletionService)
	if !ok {
		helper.ServiceUnavailable(c, "Penghapusan akun belum tersedia.")
		return
	}
	if err := svc.DeleteAccount(c.Request.Context(), middleware.SessionClaims(c), req.Password, req.Confirmation); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	c.Header("Cache-Control", "no-store, private")
	helper.NoContent(c, "Akun telah dihapus.")
}

func (h *AuthController) IssueWebSocketTicket(c *gin.Context) {
	ticket, err := ws.IssueTicket(c.Request.Context(), h.rdb, middleware.SessionClaims(c))
	if err != nil {
		helper.ServiceUnavailable(c, "Notifikasi langsung belum dapat tersambung. Silakan coba lagi.")
		return
	}
	c.Header("Cache-Control", "no-store, private")
	helper.OK(c, "Tiket notifikasi siap.", gin.H{"ticket": ticket, "expires_in": int(ws.TicketTTL / time.Second)})
}

// SwitchRole changes the current user's role between 'reader' and 'author'.
// Body: {"role": "reader"|"author", "pen_name"?, "author_bio"?, "author_avatar_url"?, "name"?}
// Mengembalikan token pair baru karena role ada di dalam claim JWT.
func (h *AuthController) SwitchRole(c *gin.Context) {
	var req struct {
		Role      string `json:"role" binding:"required,oneof=reader author"`
		Name      string `json:"name"`
		PenName   string `json:"pen_name"`
		Bio       string `json:"author_bio"`
		AvatarURL string `json:"author_avatar_url"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.BadRequest(c, "role must be 'reader' or 'author'", nil)
		return
	}

	userID := uint64(middleware.GetUserID(c))
	user, pair, err := h.authSvc.SwitchRole(userID, req.Role, services.SwitchRoleProfile{
		Name:      req.Name,
		PenName:   req.PenName,
		Bio:       req.Bio,
		AvatarURL: req.AvatarURL,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	helper.OK(c, "Role switched", gin.H{
		"user":          user,
		"role":          user.Role,
		"access_token":  pair.AccessToken,
		"refresh_token": pair.RefreshToken,
	})
}

func (h *AuthController) isLoginBlocked(c *gin.Context, keys []string, now time.Time) bool {
	for _, k := range keys {
		if h.rdb != nil {
			if fails, err := h.rdb.Get(c.Request.Context(), k).Int(); err == nil && fails >= maxFailedLogins {
				return true
			}
		}
		if localFailGet(k, now) >= maxFailedLogins {
			return true
		}
	}
	return false
}

func (h *AuthController) recordFailedLogin(c *gin.Context, keys []string, now time.Time) {
	for _, k := range keys {
		localFailIncr(k, now)
		if h.rdb != nil {
			pipe := h.rdb.Pipeline()
			pipe.Incr(c.Request.Context(), k)
			pipe.Expire(c.Request.Context(), k, failedLoginWindow)
			_, _ = pipe.Exec(c.Request.Context())
		}
	}
}

func (h *AuthController) clearFailedLogin(c *gin.Context, keys []string) {
	for _, k := range keys {
		localFailReset(k)
		if h.rdb != nil {
			_ = h.rdb.Del(c.Request.Context(), k).Err()
		}
	}
}
