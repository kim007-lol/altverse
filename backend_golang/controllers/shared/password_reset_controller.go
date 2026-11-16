package shared

import (
	"strings"

	"aureader/backend/controllers"
	"aureader/backend/dto"
	"aureader/backend/helper"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

// PasswordResetController menyajikan tiga endpoint lupa password:
//
//	POST /auth/forgot-password        minta link reset lewat email
//	POST /auth/reset-password         tukar token dengan kata sandi baru
//	GET  /auth/reset-password/validate  cek apakah token masih berlaku
//
// Controller ini tipis: seluruh keputusan keamanan (token terhash, sekali
// pakai, cooldown, pencabutan sesi) milik services.PasswordResetService.
//
// Anti-enumeration: /forgot-password SELALU membalas pesan yang sama untuk
// email terdaftar maupun tidak, selama fitur hidup. Karena itu pesan sukses
// didefinisikan sekali di sini dan tidak boleh berbeda antar cabang.
type PasswordResetController struct {
	svc *services.PasswordResetService
}

func NewPasswordResetController(svc *services.PasswordResetService) *PasswordResetController {
	return &PasswordResetController{svc: svc}
}

// forgotUniformMessage adalah satu-satunya pesan sukses /forgot-password.
// Sengaja tidak menyebut "email ditemukan" supaya tidak membocorkan keberadaan
// akun. Klien (web & Flutter) menampilkan pesan ini apa adanya.
const forgotUniformMessage = "Jika email ini terdaftar, link reset password sudah dikirim. Cek inbox atau folder spam kamu."

// unavailable membalas 503 bila layanan belum dirangkai (mis. rakitan test).
// Dalam produksi layanan selalu ada; fitur mati karena SMTP kosong ditangani
// service lewat RequestReset yang mengembalikan 503.
func (h *PasswordResetController) unavailable(c *gin.Context) {
	helper.ServiceUnavailable(c, "Fitur reset password belum dikonfigurasi di server.")
}

// ForgotPassword: POST /auth/forgot-password - publik, rate-limit keranjang auth.
func (h *PasswordResetController) ForgotPassword(c *gin.Context) {
	if h.svc == nil {
		h.unavailable(c)
		return
	}
	var req dto.ForgotPasswordRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if err := h.svc.RequestReset(c.Request.Context(), req.Email); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, forgotUniformMessage, nil)
}

// ResetPassword: POST /auth/reset-password - publik, rate-limit keranjang auth.
func (h *PasswordResetController) ResetPassword(c *gin.Context) {
	if h.svc == nil {
		h.unavailable(c)
		return
	}
	var req dto.ResetPasswordRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if err := h.svc.ConfirmReset(c.Request.Context(), req.Token, req.Password); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Password berhasil diperbarui. Silakan masuk dengan password baru kamu.", nil)
}

// ValidateResetToken: GET /auth/reset-password/validate?token= - publik.
// Selalu 200 dengan {valid: bool}; token asing/kedaluwarsa cukup false, bukan
// error, supaya halaman reset bisa menampilkan status tanpa membocorkan detail.
func (h *PasswordResetController) ValidateResetToken(c *gin.Context) {
	if h.svc == nil {
		h.unavailable(c)
		return
	}
	token := strings.TrimSpace(c.Query("token"))
	helper.OK(c, "Status token reset", gin.H{"valid": h.svc.ValidateToken(token)})
}