package shared

import (
	"aureader/backend/controllers"
	"aureader/backend/dto"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type AuthController struct {
	authSvc     services.AuthService
	userRepo    repositories.UserRepository
	activitySvc services.ActivityService
}

func NewAuthController(
	authSvc services.AuthService,
	userRepo repositories.UserRepository,
	activitySvc services.ActivityService,
) *AuthController {
	return &AuthController{authSvc: authSvc, userRepo: userRepo, activitySvc: activitySvc}
}

func (h *AuthController) Register(c *gin.Context) {
	var req dto.RegisterRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	user, pair, err := h.authSvc.Register(services.RegisterInput{
		Name:     req.Name,
		Email:    req.Email,
		Password: req.Password,
		Role:     req.Role,
		PenName:  req.PenName,
		Bio:      req.Bio,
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

	user, pair, err := h.authSvc.Login(services.LoginInput{
		Email:    req.Email,
		Password: req.Password,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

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
			_ = h.authSvc.Logout(claims.ID)
			helper.NoContent(c, "Logged out successfully")
			return
		}
	}

	// Access token JTI tidak pernah disimpan di usr_refresh_tokens (yang disimpan
	// hanya JTI refresh token), sehingga `Logout(accessJTI)` pada versi lama
	// tidak mencabut apa pun. Tanpa refresh token di body, cabut semua sesi user.
	_ = h.authSvc.LogoutAll(userID)
	helper.NoContent(c, "Logged out successfully")
}

func (h *AuthController) LogoutAll(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	_ = h.authSvc.LogoutAll(userID)
	helper.NoContent(c, "All sessions terminated")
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
