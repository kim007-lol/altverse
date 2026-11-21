package shared

import (
	"context"
	"errors"
	"net/http"
	"net/url"
	"strings"

	"aureader/backend/config"
	"aureader/backend/controllers"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

// GoogleAuthController menyajikan empat endpoint login Google.
//
// Aturan pentingnya: GET /auth/google/config SELALU membalas 200, termasuk saat
// kredensial belum ada. Endpoint itulah yang dipakai aplikasi untuk memutuskan
// tombol Google ditampilkan atau tidak - 503 di sana berarti aplikasi harus
// menebak, dan tebakannya bisa salah.
//
// Tiga endpoint alur Google (/auth/google, /auth/google/url,
// /auth/google/callback) justru membalas 503 saat fitur belum dikonfigurasi, sama
// seperti endpoint upload saat R2 kosong (controllers/author/upload_controller.go).
//
// Controller ini sengaja tipis: verifikasi token, penukaran code, dan keputusan
// akun semuanya milik services.GoogleAuthService. Di sini hanya bentuk HTTP.
type GoogleAuthController struct {
	cfg         *config.Config
	google      services.GoogleAuthService
	activitySvc services.ActivityService
}

// NewGoogleAuthController merangkai controller. googleSvc boleh nil (mis. rakitan
// test/admin) - setiap handler lalu membalas 503 kecuali /config.
func NewGoogleAuthController(
	cfg *config.Config,
	googleSvc services.GoogleAuthService,
	activitySvc services.ActivityService,
) *GoogleAuthController {
	return &GoogleAuthController{cfg: cfg, google: googleSvc, activitySvc: activitySvc}
}

// enabled memusatkan keputusan "fitur hidup". Config null (test) berarti mati.
func (h *GoogleAuthController) enabled() bool {
	if h.cfg == nil || !h.cfg.GoogleEnabled() {
		return false
	}
	return h.google != nil && h.google.Enabled()
}

// unavailable menjawab 503 dengan pesan yang sama untuk ketiga endpoint alur.
func (h *GoogleAuthController) unavailable(c *gin.Context) {
	helper.ServiceUnavailable(c, "Login Google belum dikonfigurasi di server.")
}

// Config: GET /auth/google/config - publik, tidak pernah 503.
//
// Body: {"enabled": bool, "web_enabled": bool, "oauth_enabled": bool,
// "client_id": string, "android_client_id": string, "ios_client_id": string}.
// Field tetap ada (kosong/false) saat fitur mati supaya bentuk respons tidak
// berubah-ubah.
//
// enabled = alur id_token hidup (SDK mobile dan GIS web): cukup client id +
// verifier, TIDAK butuh client secret. web_enabled menuntut client id WEB
// karena GIS hanya bisa initialize dengannya. oauth_enabled hanya untuk alur
// authorization-code lama (butuh secret + callback URL). Client id per platform
// dikirim karena aplikasi mobile butuh client id PLATFORM-nya sendiri untuk SDK
// Google, bukan client id web.
func (h *GoogleAuthController) Config(c *gin.Context) {
	response := gin.H{
		"enabled":           false,
		"web_enabled":       false,
		"oauth_enabled":     false,
		"client_id":         "",
		"android_client_id": "",
		"ios_client_id":     "",
	}
	if h.cfg != nil {
		enabled := h.enabled()
		webID := strings.TrimSpace(h.cfg.GoogleClientID)
		response["enabled"] = enabled
		response["web_enabled"] = enabled && webID != ""
		response["oauth_enabled"] = enabled && webID != "" &&
			strings.TrimSpace(h.cfg.GoogleClientSecret) != "" &&
			strings.TrimSpace(h.cfg.GoogleCallbackURL()) != ""
		response["client_id"] = h.cfg.GooglePublicClientID()
		response["android_client_id"] = h.cfg.GoogleAndroidClientID
		response["ios_client_id"] = h.cfg.GoogleIOSClientID
	}
	helper.OK(c, "Konfigurasi login Google", response)
}

// SignIn: POST /auth/google - id_token dari SDK Google aplikasi mobile.
//
// Balikan sama persis dengan /auth/login (user + access_token + refresh_token),
// sehingga penyimpanan sesi di klien tidak perlu dua jalur.
func (h *GoogleAuthController) SignIn(c *gin.Context) {
	if !h.enabled() {
		h.unavailable(c)
		return
	}

	var req struct {
		// IdToken, bukan IDToken: validator memakai nama field Go, dan
		// helper.toSnake mengubah "IDToken" menjadi "i_d_token". Nama ini
		// membuat key error binding konsisten dengan JSON body ("id_token").
		IdToken      string `json:"id_token" binding:"required"`
		Signup       *bool  `json:"signup"`
		TosAccepted  bool   `json:"tos_accepted"`
		AgeConfirmed bool   `json:"age_confirmed"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	// `required` hanya menolak string kosong, bukan spasi. Token berisi spasi
	// tidak mungkin lolos verifikasi Google, jadi ditolak di sini sebagai 422 -
	// tanpa memanggil verifier dan tanpa memicu efek gamifikasi.
	idToken := strings.TrimSpace(req.IdToken)
	if idToken == "" {
		helper.UnprocessableEntity(c, map[string][]string{"id_token": {"id_token Google wajib diisi."}})
		return
	}

	var result *services.GoogleLoginResult
	var err error
	if withConsent, ok := h.google.(interface {
		SignInWithConsent(context.Context, string, services.GoogleSignupConsent) (*services.GoogleLoginResult, error)
	}); ok {
		result, err = withConsent.SignInWithConsent(c.Request.Context(), idToken, services.GoogleSignupConsent{
			Signup: req.Signup, TosAccepted: req.TosAccepted, AgeConfirmed: req.AgeConfirmed,
		})
	} else {
		result, err = h.google.SignInWithIDToken(c.Request.Context(), idToken)
	}
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	h.respondSession(c, result)
}

// Status: GET /api/v1/auth/google/status (authed).
func (h *GoogleAuthController) Status(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	if userID == 0 {
		helper.Unauthorized(c, "Unauthorized")
		return
	}
	enabled := h.enabled()
	resp := gin.H{
		"enabled": enabled,
		"linked":  false,
		"email":   "",
	}
	if h.google != nil {
		status, err := h.google.LinkStatus(c.Request.Context(), userID)
		if err != nil {
			controllers.HandleErr(c, err)
			return
		}
		if status != nil {
			resp["linked"] = status.Linked
			resp["email"] = status.Email
		}
	}
	helper.OK(c, "Status tautan Google", resp)
}

// Link: POST /api/v1/auth/google/link (authed).
func (h *GoogleAuthController) Link(c *gin.Context) {
	if !h.enabled() {
		h.unavailable(c)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	if userID == 0 {
		helper.Unauthorized(c, "Unauthorized")
		return
	}

	var req struct {
		IdToken string `json:"id_token" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	idToken := strings.TrimSpace(req.IdToken)
	if idToken == "" {
		helper.UnprocessableEntity(c, map[string][]string{"id_token": {"id_token Google wajib diisi."}})
		return
	}

	status, err := h.google.LinkWithIDToken(c.Request.Context(), userID, idToken)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	email := ""
	if status != nil {
		email = status.Email
	}
	helper.OK(c, "Akun Google berhasil ditautkan.", gin.H{
		"linked": true,
		"email":  email,
	})
}

// AuthorizeURL: GET /auth/google/url - membangun URL consent + state anti-CSRF.
//
// state dikirim ke klien hanya untuk ikut dibawa ke Google; nilai aslinya
// tersimpan di server, jadi klien tidak bisa memilih state sendiri - itulah yang
// membuat CSRF-nya tidak bisa dipalsukan.
func (h *GoogleAuthController) AuthorizeURL(c *gin.Context) {
	if !h.enabled() {
		h.unavailable(c)
		return
	}

	hint := strings.TrimSpace(c.Query("login_hint"))
	authorizeURL, state, err := h.google.BeginAuthorization(hint)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "URL login Google", gin.H{
		"url":   authorizeURL,
		"state": state,
	})
}

// Callback: GET /auth/google/callback?code=&state= - titik balik dari Google.
//
// Hasilnya redirect, bukan JSON: yang memanggilnya browser. Token kita kirim
// lewat URL fragment (#access_token=…), bukan query string: fragment tidak pernah
// sampai ke server maupun access log, dan itu bentuk yang dipakai OIDC untuk
// alasan yang sama.
func (h *GoogleAuthController) Callback(c *gin.Context) {
	if !h.enabled() {
		h.unavailable(c)
		return
	}

	code := strings.TrimSpace(c.Query("code"))
	state := strings.TrimSpace(c.Query("state"))

	result, err := h.google.CompleteAuthorization(c.Request.Context(), code, state)
	if err != nil {
		h.redirectFailure(c, err)
		return
	}

	h.recordLogin(result)
	c.Redirect(http.StatusFound, sessionFragment(h.returnURL(), result))
}

// respondSession menyamakan balikan login Google dengan balikan /auth/login.
func (h *GoogleAuthController) respondSession(c *gin.Context, result *services.GoogleLoginResult) {
	if result == nil || result.User == nil || result.Pair == nil {
		helper.InternalError(c, "Sesi Google tidak dapat diterbitkan.")
		return
	}

	h.recordLogin(result)

	helper.OK(c, "Login Google berhasil", gin.H{
		"user":          result.User,
		"access_token":  result.Pair.AccessToken,
		"refresh_token": result.Pair.RefreshToken,
		"new_account":   result.LinkedNewAccount,
	})
}

// recordLogin memberi efek gamifikasi yang sama dengan login kata sandi: XP +
// progres misi harian "login". Antrean ActivityService sudah asynchronous, jadi
// panggilan ini tidak menahan respons dan tidak perlu goroutine sendiri.
func (h *GoogleAuthController) recordLogin(result *services.GoogleLoginResult) {
	if h.activitySvc == nil || result == nil || result.User == nil {
		return
	}
	h.activitySvc.Record(result.User.ID, "login")
}

// returnURL adalah tempat browser dilempar setelah callback.
func (h *GoogleAuthController) returnURL() string {
	if h.cfg == nil {
		return ""
	}
	return h.cfg.GoogleAppReturnURL()
}

// redirectFailure mengirim user balik dengan keterangan singkat. Hanya `error`
// yang dipakai aplikasi untuk memilih pesan.
func (h *GoogleAuthController) redirectFailure(c *gin.Context, err error) {
	code, message := failureHint(err)
	values := url.Values{}
	values.Set("error", code)
	values.Set("error_description", message)
	c.Redirect(http.StatusFound, fragmentTarget(h.returnURL(), values))
}

// sessionFragment menempelkan token pada URL tujuan sebagai fragment.
func sessionFragment(base string, result *services.GoogleLoginResult) string {
	values := url.Values{}
	values.Set("token_type", "Bearer")
	if result != nil && result.Pair != nil {
		values.Set("access_token", result.Pair.AccessToken)
		values.Set("refresh_token", result.Pair.RefreshToken)
	}
	if result != nil && result.LinkedNewAccount {
		values.Set("new_account", "1")
	}
	return fragmentTarget(base, values)
}

// fragmentTarget membangun "base#k=v&k=v". base kosong berarti "/" supaya header
// Location yang dikirim selalu valid.
func fragmentTarget(base string, values url.Values) string {
	if strings.TrimSpace(base) == "" {
		base = "/"
	}
	return base + "#" + values.Encode()
}

// failureHint memetakan error menjadi (kode, pesan) untuk fragment redirect.
// Kasus email-credential dikirim sebagai `email_requires_password` supaya
// aplikasi bisa menampilkan jalur yang benar (masuk kata sandi → tautkan) alih-alih
// pesan gagal umum. Pengecekannya sentinel, bukan pencocokan teks: pesan boleh
// diubah bahasanya, kode harus tetap cocok.
func failureHint(err error) (string, string) {
	message := messageOf(err)
	if errors.Is(err, services.ErrEmailOwnedByCredential) {
		return "email_requires_password", message
	}
	var appErr *errorhandler.AppError
	if errors.As(err, &appErr) {
		switch appErr.Code {
		case http.StatusForbidden:
			return "state_invalid", message
		case http.StatusUnauthorized:
			return "invalid_google_token", message
		case http.StatusServiceUnavailable:
			return "google_unavailable", message
		case http.StatusBadRequest:
			return "missing_code", message
		}
	}
	return "google_login_failed", message
}

// messageOf mengambil pesan AppError. Error tak dikenal diringkas menjadi pesan
// umum: teks internal tidak boleh keluar lewat URL maupun ke tangan user.
func messageOf(err error) string {
	if err == nil {
		return "Login Google gagal."
	}
	var appErr *errorhandler.AppError
	if errors.As(err, &appErr) && appErr.Message != "" {
		return appErr.Message
	}
	return "Login Google gagal."
}
