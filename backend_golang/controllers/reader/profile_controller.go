package reader

import (
	"encoding/json"
	"mime/multipart"
	"strings"

	"aureader/backend/controllers"
	"aureader/backend/dto"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type ProfileController struct {
	userSvc      services.UserService
	storage      *r2.Client // nil bila R2 tidak dikonfigurasi
	roleProfiles repositories.RoleProfileRepository
}

func NewProfileController(userSvc services.UserService, storage *r2.Client, roleProfiles repositories.RoleProfileRepository) *ProfileController {
	return &ProfileController{userSvc: userSvc, storage: storage, roleProfiles: roleProfiles}
}

// annotateProfiles mengisi penanda has_author_profile / has_reader_profile dari
// tabel profil per-peran. Klien memakai penanda ini untuk menampilkan label
// author dengan benar tanpa menebak dari pen_name.
func (h *ProfileController) annotateProfiles(user *models.User) {
	if user == nil || h.roleProfiles == nil {
		return
	}
	rows, err := h.roleProfiles.FindAll(user.ID)
	if err != nil {
		return
	}
	for _, p := range rows {
		switch p.Role {
		case models.RoleAuthor:
			user.HasAuthorProfile = true
		case models.RoleReader:
			user.HasReaderProfile = true
		}
	}
}

func (h *ProfileController) GetProfile(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	user, err := h.userSvc.GetProfile(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	h.annotateProfiles(user)
	helper.OK(c, "Profile fetched", user)
}

// UpdateProfile menerima JSON maupun multipart/form-data. Klien Flutter mengirim
// multipart (dengan file avatar) dari layar profil, dan JSON dari penyimpanan
// preferensi tema - keduanya harus jalan.
func (h *ProfileController) UpdateProfile(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))

	if isMultipart(c) {
		input, err := h.inputFromMultipart(c, userID)
		if err != nil {
			controllers.HandleErr(c, err)
			return
		}
		h.applyAndRespond(c, userID, input)
		return
	}

	var req dto.UpdateProfileRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if err := req.Validate(); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	h.applyAndRespond(c, userID, services.UpdateProfileInput{
		Role:               req.ProfileRole,
		Name:               req.Name,
		PenName:            req.PenName,
		Bio:                req.Bio,
		ThemePreference:    req.ThemePreference,
		LanguagePreference: req.LanguagePreference,
		Username:           req.Username,
		ThemeColor:         req.ThemeColor,
		SocialLinks:        req.EffectiveSocialLinks(),
	})
}

func (h *ProfileController) applyAndRespond(c *gin.Context, userID uint64, input services.UpdateProfileInput) {
	user, err := h.userSvc.UpdateProfile(userID, input)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	h.annotateProfiles(user)
	helper.OK(c, "Profile updated", user)
}

func isMultipart(c *gin.Context) bool {
	return strings.HasPrefix(c.GetHeader("Content-Type"), "multipart/form-data")
}

// inputFromMultipart memetakan nama field yang dipakai klien Flutter ke input
// service. Klien memakai beberapa alias (author_bio/bio, social_links/author_social_links).
func (h *ProfileController) inputFromMultipart(c *gin.Context, userID uint64) (services.UpdateProfileInput, error) {
	_ = userID
	var input services.UpdateProfileInput

	if v, ok := firstFormValue(c, "profile_role", "role"); ok {
		if v == models.RoleReader || v == models.RoleAuthor {
			input.Role = &v
		}
	}
	if v, ok := formValue(c, "name"); ok {
		input.Name = &v
	}
	if v, ok := formValue(c, "username"); ok {
		input.Username = &v
	}
	if v, ok := formValue(c, "pen_name"); ok {
		input.PenName = &v
	}
	if v, ok := firstFormValueAllowEmpty(c, "author_bio", "bio"); ok {
		input.Bio = &v
	}
	if v, ok := formValue(c, "theme_color"); ok {
		input.ThemeColor = &v
	}
	if v, ok := formValue(c, "theme_preference"); ok {
		if v != "dark" && v != "light" {
			return input, errInvalid("theme_preference harus dark atau light")
		}
		input.ThemePreference = &v
	}
	if v, ok := formValue(c, "language_preference"); ok {
		if v != "en" && v != "id" {
			return input, errInvalid("language_preference harus en atau id")
		}
		input.LanguagePreference = &v
	}
	if v, ok := firstFormValue(c, "social_links", "author_social_links"); ok {
		if !json.Valid([]byte(v)) {
			return input, errInvalid("social_links bukan JSON yang valid")
		}
		input.SocialLinks = &v
	}

	// Avatar opsional: kalau ada file, unggah ke R2 dan teruskan URL-nya ke
	// UpdateProfile agar tersimpan pada profil peran yang tepat.
	if fileHeader, err := c.FormFile("avatar"); err == nil && fileHeader != nil {
		url, err := h.storeUpload(c, fileHeader, "avatars")
		if err != nil {
			return input, err
		}
		input.AvatarURL = &url
	}

	// Banner opsional (mendukung remove_banner dan unggah file "banner").
	if v, ok := formValue(c, "remove_banner"); ok && (strings.EqualFold(v, "true") || v == "1") {
		input.RemoveBanner = true
	} else if fileHeader, err := c.FormFile("banner"); err == nil && fileHeader != nil {
		requestedRole := ""
		if input.Role != nil {
			requestedRole = *input.Role
		}
		if _, err := h.userSvc.CheckBannerEligibility(userID, requestedRole); err != nil {
			return input, err
		}
		url, err := h.storeUpload(c, fileHeader, "banners")
		if err != nil {
			return input, err
		}
		input.BannerURL = &url
	}

	return input, nil
}

// storeUpload memproses file multipart lewat pipeline media (sniff tipe dari
// byte, batas ukuran admin, kompresi) dan menyimpan hasilnya ke R2. URL
// publiknya dikembalikan untuk kolom avatar/banner.
func (h *ProfileController) storeUpload(c *gin.Context, fileHeader *multipart.FileHeader, prefix string) (string, error) {
	if h.storage == nil {
		return "", errUnavailable()
	}
	policy := platformsettings.Current().Media()

	data, err := helper.ReadPart(fileHeader, policy.IngestLimit(media.KindImage))
	if err != nil {
		return "", errInvalid(helper.MediaErrorMessage(err, policy))
	}
	url, _, _, err := h.storage.StoreProcessed(
		c.Request.Context(), prefix, fileHeader.Filename, fileHeader.Header.Get("Content-Type"), data, policy, media.KindImage)
	if err != nil {
		if helper.IsRejectedUpload(err) {
			return "", errInvalid(helper.MediaErrorMessage(err, policy))
		}
		return "", errUnavailable()
	}
	return url, nil
}

func resolveRequestedBannerRole(c *gin.Context) (string, error) {
	role := strings.ToLower(strings.TrimSpace(c.PostForm("profile_role")))
	if role == "" {
		role = strings.ToLower(strings.TrimSpace(c.Query("profile_role")))
	}
	if role == "" {
		role = strings.ToLower(strings.TrimSpace(c.PostForm("role")))
	}
	if role == "" && strings.Contains(c.FullPath(), "/author/banner") {
		role = models.RoleAuthor
	}
	if role != "" && role != models.RoleReader && role != models.RoleAuthor {
		return "", errInvalid("profile_role harus 'reader' atau 'author'")
	}
	return role, nil
}

// UploadBanner: POST user/profile/banner atau POST author/banner (multipart, file "banner").
func (h *ProfileController) UploadBanner(c *gin.Context) {
	if h.storage == nil {
		helper.ServiceUnavailable(c, "penyimpanan objek (R2) tidak dikonfigurasi")
		return
	}

	requestedRole, err := resolveRequestedBannerRole(c)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	userID := uint64(middleware.GetUserID(c))
	resolvedRole, err := h.userSvc.CheckBannerEligibility(userID, requestedRole)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	fileHeader, err := c.FormFile("banner")
	if err != nil || fileHeader == nil {
		helper.BadRequest(c, "file banner wajib diisi", nil)
		return
	}

	url, err := h.storeUpload(c, fileHeader, "banners")
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	if err := h.userSvc.SetBannerForRole(userID, resolvedRole, &url); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Banner uploaded", gin.H{
		"banner_url":   url,
		"profile_role": resolvedRole,
	})
}

// DeleteBanner: DELETE user/profile/banner atau DELETE author/banner.
func (h *ProfileController) DeleteBanner(c *gin.Context) {
	requestedRole, err := resolveRequestedBannerRole(c)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	if err := h.userSvc.SetBannerForRole(userID, requestedRole, nil); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Banner deleted")
}

// Me is the auth/me alias - returns the authenticated user's profile.
func (h *ProfileController) Me(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	user, err := h.userSvc.GetProfile(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	h.annotateProfiles(user)
	helper.OK(c, "User fetched", user)
}

func (h *ProfileController) GetWallet(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	coins, err := h.userSvc.GetCoins(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Wallet fetched", gin.H{"coins": coins})
}

// ── helper kecil ─────────────────────────────────────────────────────────────

func errInvalid(msg string) error { return errorhandler.NewValidation(msg) }

func errUnavailable() error {
	return errorhandler.NewServiceUnavailable("penyimpanan objek (R2) tidak dikonfigurasi")
}

func formValue(c *gin.Context, key string) (string, bool) {
	v, ok := c.GetPostForm(key)
	if !ok {
		return "", false
	}
	v = strings.TrimSpace(v)
	if v == "" {
		return "", false
	}
	return v, true
}

func firstFormValue(c *gin.Context, keys ...string) (string, bool) {
	for _, k := range keys {
		if v, ok := formValue(c, k); ok {
			return v, true
		}
	}
	return "", false
}

func firstFormValueAllowEmpty(c *gin.Context, keys ...string) (string, bool) {
	for _, k := range keys {
		if v, ok := c.GetPostForm(k); ok {
			return strings.TrimSpace(v), true
		}
	}
	return "", false
}
