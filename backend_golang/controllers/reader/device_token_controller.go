package reader

import (
	"strings"
	"time"
	"unicode/utf8"

	"aureader/backend/controllers"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/repositories"

	"github.com/gin-gonic/gin"
)

// DeviceTokenController mengelola perangkat push milik user yang sedang login.
//
// Token perangkat adalah credential: ia tidak pernah ditulis ke log, tidak
// pernah muncul di pesan error, dan tidak pernah dikirim balik utuh ke klien
// (lihat maskDeviceToken). Aturan ini bukan kehati-hatian teoretis - token FCM
// yang bocor cukup untuk mengirim notifikasi phishing ke HP pemilik akun.
type DeviceTokenController struct {
	repo repositories.DeviceTokenRepository
}

func NewDeviceTokenController(repo repositories.DeviceTokenRepository) *DeviceTokenController {
	return &DeviceTokenController{repo: repo}
}

// registerDeviceTokenRequest adalah body POST notifications/device-token.
// Validasi dilakukan manual (bukan tag binding) supaya pesan error ber-key
// field dan bernilai dalam Bahasa Indonesia, sama seperti layar preferensi.
type registerDeviceTokenRequest struct {
	Token      string `json:"token"`
	Platform   string `json:"platform"`
	DeviceName string `json:"device_name"`
}

type unregisterDeviceTokenRequest struct {
	Token string `json:"token"`
}

// deviceTokenView adalah bentuk yang boleh keluar dari API.
type deviceTokenView struct {
	ID uint64 `json:"id"`
	// SELALU ter-mask (lihat maskDeviceToken) - field ini tidak pernah berisi
	// credential utuh, di endpoint mana pun.
	Token      string    `json:"token"`
	Platform   string    `json:"platform"`
	DeviceName *string   `json:"device_name"`
	LastSeenAt time.Time `json:"last_seen_at"`
	CreatedAt  time.Time `json:"created_at"`
}

const (
	// Jumlah karakter depan/belakang yang ditampilkan. Prefix 6 + 4 karakter
	// terakhir cukup untuk mengenali "HP kerja vs HP pribadi" dari daftar,
	// dan terlalu kecil untuk dipakai ulang oleh orang yang mengintip layar.
	maskPrefixLen = 6
	maskSuffixLen = 4
	maskDots      = "…"
)

// maskDeviceToken memperlihatkan prefix + 4 karakter terakhir. Token yang lebih
// pendek dari prefix+suffix di-mask penuh dengan panjang yang dipertahankan
// (satu titik per karakter): tidak ada nilai guna menampilkan sebagian dari
// string pendek, dan kebocoran parsial tetap kebocoran.
func maskDeviceToken(token string) string {
	if utf8.RuneCountInString(token) <= maskPrefixLen+maskSuffixLen {
		return strings.Repeat(maskDots, utf8.RuneCountInString(token))
	}
	r := []rune(token)
	return string(r[:maskPrefixLen]) + maskDots + string(r[len(r)-maskSuffixLen:])
}

func newDeviceTokenView(t models.DeviceToken) deviceTokenView {
	return deviceTokenView{
		ID:         t.ID,
		Token:      maskDeviceToken(t.Token),
		Platform:   t.Platform,
		DeviceName: t.DeviceName,
		LastSeenAt: t.LastSeenAt,
		CreatedAt:  t.CreatedAt,
	}
}

// Register mendaftar (atau memperbarui) perangkat push pemanggil.
// Body: {token, platform: "android"|"ios"|"web", device_name?}
//
// Panggilan ini idempoten dan aman diulang setiap aplikasi dibuka: baris dengan
// (user_id, token) yang sama diperbarui, termasuk last_seen_at.
func (h *DeviceTokenController) Register(c *gin.Context) {
	var req registerDeviceTokenRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	userID := uint64(middleware.GetUserID(c))
	token, ok := normalizeDeviceToken(req.Token)
	if !ok {
		// Pesan tidak pernah menyertakan nilai token.
		helper.UnprocessableEntity(c, gin.H{"token": "Token perangkat tidak valid."})
		return
	}

	platform := strings.ToLower(strings.TrimSpace(req.Platform))
	if !models.IsValidDevicePlatform(platform) {
		helper.UnprocessableEntity(c, gin.H{"platform": "Platform harus salah satu dari: android, ios, web."})
		return
	}

	t := &models.DeviceToken{
		UserID:     userID,
		Token:      token,
		Platform:   platform,
		LastSeenAt: time.Now(),
	}
	if name := strings.TrimSpace(req.DeviceName); name != "" {
		if utf8.RuneCountInString(name) > models.MaxDeviceNameLength {
			helper.UnprocessableEntity(c, gin.H{"device_name": "Nama perangkat terlalu panjang."})
			return
		}
		t.DeviceName = &name
	}

	if err := h.repo.Upsert(t); err != nil {
		controllers.HandleErr(c, errorhandler.NewInternalError("Gagal mendaftarkan perangkat."))
		return
	}
	helper.Created(c, "Perangkat terdaftar", newDeviceTokenView(*t))
}

// Unregister menghapus satu perangkat milik pemanggil (logout / "keluar dari
// notifikasi di perangkat ini"). Body: {token}
func (h *DeviceTokenController) Unregister(c *gin.Context) {
	var req unregisterDeviceTokenRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	userID := uint64(middleware.GetUserID(c))
	token, ok := normalizeDeviceToken(req.Token)
	if !ok {
		helper.UnprocessableEntity(c, gin.H{"token": "Token perangkat tidak valid."})
		return
	}

	// DeleteByToken selalu dibatasi ke user pemanggil, jadi token milik akun
	// lain tidak bisa dihapus meski nilainya ditebak.
	deleted, err := h.repo.DeleteByToken(userID, token)
	if err != nil {
		controllers.HandleErr(c, errorhandler.NewInternalError("Gagal menghapus perangkat."))
		return
	}
	if deleted == 0 {
		controllers.HandleErr(c, errorhandler.NewNotFound("Perangkat tidak ditemukan."))
		return
	}
	helper.NoContent(c, "Perangkat dihapus dari daftar push")
}

// List mengembalikan perangkat milik pemanggil dengan token ter-mask.
func (h *DeviceTokenController) List(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	items, err := h.repo.ListByUser(userID)
	if err != nil {
		controllers.HandleErr(c, errorhandler.NewInternalError("Gagal mengambil daftar perangkat."))
		return
	}

	views := make([]deviceTokenView, 0, len(items))
	for _, t := range items {
		views = append(views, newDeviceTokenView(t))
	}
	helper.OK(c, "Devices fetched", gin.H{"data": views, "total": len(views)})
}

// normalizeDeviceToken memotong spasi dan memeriksa batas ukuran. Panjang
// diukur dalam byte: kolomnya TEXT dan batasnya anti penyalahgunaan (token
// 4096+ byte tidak pernah nyata), bukan kesesuaian jumlah karakter.
func normalizeDeviceToken(raw string) (string, bool) {
	token := strings.TrimSpace(raw)
	if token == "" || len(token) > models.MaxDeviceTokenLength {
		return "", false
	}
	return token, true
}
