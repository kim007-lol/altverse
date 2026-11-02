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
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type ProfileController struct {
	userSvc services.UserService
	storage *r2.Client // nil bila R2 tidak dikonfigurasi
}

func NewProfileController(userSvc services.UserService, storage *r2.Client) *ProfileController {
	return &ProfileController{userSvc: userSvc, storage: storage}
}

func (h *ProfileController) GetProfile(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	user, err := h.userSvc.GetProfile(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Profile fetched", user)
}

// UpdateProfile menerima JSON maupun multipart/form-data. Klien Flutter mengirim
// multipart (dengan file avatar) dari layar profil, dan JSON dari penyimpanan
// preferensi tema — keduanya harus jalan.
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
		Name:            req.Name,
		PenName:         req.PenName,
		Bio:             req.Bio,
		ThemePreference: req.ThemePreference,
		Username:        req.Username,
		ThemeColor:      req.ThemeColor,
		SocialLinks:     req.AuthorSocialLinks,
	})
}

func (h *ProfileController) applyAndRespond(c *gin.Context, userID uint64, input services.UpdateProfileInput) {
	user, err := h.userSvc.UpdateProfile(userID, input)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Profile updated", user)
}

func isMultipart(c *gin.Context) bool {
	return strings.HasPrefix(c.GetHeader("Content-Type"), "multipart/form-data")
}

// inputFromMultipart memetakan nama field yang dipakai klien Flutter ke input
// service. Klien memakai beberapa alias (author_bio/bio, author_social_links).
func (h *ProfileController) inputFromMultipart(c *gin.Context, userID uint64) (services.UpdateProfileInput, error) {
	var input services.UpdateProfileInput

	if v, ok := formValue(c, "name"); ok {
		input.Name = &v
	}
	if v, ok := formValue(c, "username"); ok {
		input.Username = &v
	}
	if v, ok := formValue(c, "pen_name"); ok {
		input.PenName = &v
	}
	if v, ok := firstFormValue(c, "author_bio", "bio"); ok {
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
	if v, ok := formValue(c, "author_social_links"); ok {
		if !json.Valid([]byte(v)) {
			return input, errInvalid("author_social_links bukan JSON yang valid")
		}
		input.SocialLinks = &v
	}

	// Avatar opsional: kalau ada file, unggah ke R2 dan simpan URL-nya.
	if fileHeader, err := c.FormFile("avatar"); err == nil && fileHeader != nil {
		url, err := h.storeUpload(c, fileHeader, "avatars")
		if err != nil {
			return input, err
		}
		if err := h.userSvc.UpdateAvatar(userID, url); err != nil {
			return input, err
		}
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

// UploadBanner: POST author/banner (multipart, file "banner").
func (h *ProfileController) UploadBanner(c *gin.Context) {
	if h.storage == nil {
		helper.ServiceUnavailable(c, "penyimpanan objek (R2) tidak dikonfigurasi")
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

	userID := uint64(middleware.GetUserID(c))
	if err := h.userSvc.SetBanner(userID, &url); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Banner uploaded", gin.H{"banner_url": url})
}

// DeleteBanner: DELETE author/banner.
func (h *ProfileController) DeleteBanner(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	if err := h.userSvc.SetBanner(userID, nil); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Banner deleted")
}

// Me is the auth/me alias — returns the authenticated user's profile.
func (h *ProfileController) Me(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	user, err := h.userSvc.GetProfile(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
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
