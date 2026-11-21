package services

// Layanan lupa password: permintaan link reset lewat email dan konfirmasi
// penggantian kata sandi.
//
// Keputusan keamanan utama:
//   - Respons RequestReset SERAGAM untuk email terdaftar maupun tidak, supaya
//     tidak bisa dipakai enumerasi akun. Kegagalan kirim email pun dibalas
//     seragam (dicatat di log server, tanpa token/secret).
//   - Token acak 32 byte (crypto/rand) dikirim lewat email, tetapi yang
//     disimpan di database HANYA SHA-256 hex-nya.
//   - Token sekali pakai + kedaluwarsa cepat; permintaan baru membatalkan
//     semua link pending sebelumnya; cooldown per user mencegah spam kirim.
//   - Konfirmasi sukses mengganti hash kata sandi DAN mencabut semua refresh
//     token user, sehingga sesi lama tidak bisa dipakai lagi.

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"log"
	"strings"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

// PasswordResetUserStore adalah subset repositories.UserRepository yang
// dipakai layanan ini; interface penuh tetap kompatibel.
type PasswordResetUserStore interface {
	FindByID(id uint64) (*models.User, error)
	FindByEmail(email string) (*models.User, error)
	Update(user *models.User) error
	DeleteAllRefreshTokens(userID uint64) error
}

// PasswordResetMailer dipenuhi *mailer.SMTPMailer; nil berarti fitur belum
// dikonfigurasi dan RequestReset menolak dengan 503 (fail-closed).
type PasswordResetMailer interface {
	Send(ctx context.Context, to, subject, textBody, htmlBody string) error
}

type PasswordResetService struct {
	users   PasswordResetUserStore
	resets  repositories.PasswordResetRepository
	mailer  PasswordResetMailer
	baseURL string
	ttl     time.Duration

	// Field yang bisa disuntik test; produksi memakai default aman.
	now          func() time.Time
	cooldown     time.Duration
	hashPassword func(plain string) (string, error)
}

type PasswordResetOption func(*PasswordResetService)

// WithResetClock mengganti sumber waktu (test-only).
func WithResetClock(now func() time.Time) PasswordResetOption {
	return func(s *PasswordResetService) {
		if now != nil {
			s.now = now
		}
	}
}

// WithResetCooldown mengganti jarak minimum antar kirim ulang (test-only).
func WithResetCooldown(d time.Duration) PasswordResetOption {
	return func(s *PasswordResetService) {
		if d > 0 {
			s.cooldown = d
		}
	}
}

// WithResetHasher menukar bcrypt cost 12 (test-only; jangan dipakai produksi).
func WithResetHasher(hasher func(string) (string, error)) PasswordResetOption {
	return func(s *PasswordResetService) {
		if hasher != nil {
			s.hashPassword = hasher
		}
	}
}

func NewPasswordResetService(
	users PasswordResetUserStore,
	resets repositories.PasswordResetRepository,
	mailer PasswordResetMailer,
	baseURL string,
	ttl time.Duration,
	opts ...PasswordResetOption,
) *PasswordResetService {
	if ttl <= 0 {
		ttl = 30 * time.Minute
	}
	s := &PasswordResetService{
		users:        users,
		resets:       resets,
		mailer:       mailer,
		baseURL:      strings.TrimRight(strings.TrimSpace(baseURL), "/"),
		ttl:          ttl,
		now:          time.Now,
		cooldown:     60 * time.Second,
		hashPassword: helper.HashPassword,
	}
	for _, apply := range opts {
		if apply != nil {
			apply(s)
		}
	}
	return s
}

const resetInvalidMessage = "Link reset tidak valid atau sudah kedaluwarsa. Minta link baru dari halaman login."

// RequestReset mengirim link reset bila email terdaftar. Selalu nil untuk
// email tak dikenal, cooldown aktif, maupun gagal kirim (respons seragam
// anti-enumeration); error hanya untuk kondisi server/fitur mati.
func (s *PasswordResetService) RequestReset(ctx context.Context, email string) error {
	if s.mailer == nil {
		return errorhandler.NewServiceUnavailable("Fitur reset password belum dikonfigurasi di server.")
	}
	email = strings.ToLower(strings.TrimSpace(email))
	if email == "" {
		return errorhandler.NewValidation("Email tidak boleh kosong.")
	}

	user, err := s.users.FindByEmail(email)
	if err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return nil
		}
		return errorhandler.NewInternalError("")
	}

	// Cooldown per user: permintaan terlalu cepat dibalas seragam tanpa
	// mengirim email kedua, supaya fitur ini tidak jadi mesin spam.
	latest, err := s.resets.LatestByUserID(user.ID)
	if err == nil && s.now().Sub(latest.CreatedAt) < s.cooldown {
		return nil
	}
	if err != nil && !errors.Is(err, gorm.ErrRecordNotFound) {
		return errorhandler.NewInternalError("")
	}

	now := s.now()
	if err := s.resets.InvalidatePending(user.ID, now); err != nil {
		return errorhandler.NewInternalError("")
	}

	token, err := newResetToken()
	if err != nil {
		return errorhandler.NewInternalError("")
	}
	row := &models.PasswordReset{
		UserID:    user.ID,
		TokenHash: hashResetToken(token),
		ExpiresAt: now.Add(s.ttl),
	}
	if err := s.resets.Create(row); err != nil {
		return errorhandler.NewInternalError("")
	}

	link := s.baseURL + "/reset-password?token=" + token
	textBody, htmlBody := resetEmailBodies(link, int(s.ttl.Minutes()))
	if err := s.mailer.Send(ctx, user.Email, "Reset password Altverse", textBody, htmlBody); err != nil {
		// Jangan bocorkan keberadaan email lewat respons; cukup log server.
		// Pesan error mailer dijamin tidak memuat kredensial SMTP.
		log.Printf("[PASSWORD-RESET] gagal mengirim email reset: %v", err)
	}
	return nil
}

// ConfirmReset mengganti kata sandi pemilik token bila token masih berlaku.
// Klaim token (MarkUsed) dilakukan SEBELUM menulis hash baru, sehingga dua
// konfirmasi bersamaan tidak bisa dua-duanya sukses.
func (s *PasswordResetService) ConfirmReset(ctx context.Context, token, newPassword string) error {
	if len(newPassword) < 8 {
		return errorhandler.NewValidation("Password minimal 8 karakter.")
	}
	token = strings.TrimSpace(token)
	if token == "" {
		return errorhandler.NewBadRequest(resetInvalidMessage)
	}

	row, err := s.resets.FindByTokenHash(hashResetToken(token))
	if err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return errorhandler.NewBadRequest(resetInvalidMessage)
		}
		return errorhandler.NewInternalError("")
	}
	now := s.now()
	if row.UsedAt != nil || now.After(row.ExpiresAt) {
		return errorhandler.NewBadRequest(resetInvalidMessage)
	}

	user, err := s.users.FindByID(row.UserID)
	if err != nil || user.DeletedAt != nil {
		return errorhandler.NewBadRequest(resetInvalidMessage)
	}

	claimed, err := s.resets.MarkUsed(row.ID, now)
	if err != nil {
		return errorhandler.NewInternalError("")
	}
	if !claimed {
		return errorhandler.NewBadRequest(resetInvalidMessage)
	}

	hashed, err := s.hashPassword(newPassword)
	if err != nil {
		return errorhandler.NewInternalError("")
	}
	user.Password = hashed
	passwordAuth := true
	user.PasswordAuth = &passwordAuth
	if repo, ok := s.users.(interface {
		ResetAccountPassword(context.Context, uint64, string) error
	}); ok {
		if err := repo.ResetAccountPassword(ctx, user.ID, hashed); err != nil {
			return errorhandler.NewInternalError("")
		}
		middleware.NotifySessionRevoked(user.ID)
		return nil
	}
	if err := s.users.Update(user); err != nil {
		return errorhandler.NewInternalError("")
	}
	if err := s.users.DeleteAllRefreshTokens(user.ID); err != nil {
		// Password sudah diganti; laporkan kegagalan pencabutan sesi supaya
		// tidak terlihat sukses penuh padahal sesi lama masih hidup.
		return errorhandler.NewInternalError("Password berhasil diperbarui, tetapi sesi lama gagal dicabut. Silakan masuk dengan password baru kamu.")
	}
	return nil
}

// ValidateToken memberi tahu UI apakah link masih bisa dipakai. Tidak pernah
// error: token asing/kedaluwarsa/terpakai cukup dibalas false.
func (s *PasswordResetService) ValidateToken(token string) bool {
	token = strings.TrimSpace(token)
	if token == "" {
		return false
	}
	row, err := s.resets.FindByTokenHash(hashResetToken(token))
	if err != nil {
		return false
	}
	return row.UsedAt == nil && !s.now().After(row.ExpiresAt)
}

// newResetToken menghasilkan 32 byte acak kriptografis sebagai base64url
// (43 karakter, aman untuk query string tanpa escaping).
func newResetToken() (string, error) {
	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return base64.RawURLEncoding.EncodeToString(buf), nil
}

func hashResetToken(token string) string {
	sum := sha256.Sum256([]byte(token))
	return hex.EncodeToString(sum[:])
}

// resetEmailBodies menyusun isi email Bahasa Indonesia (tanpa emoji). Link
// ditulis utuh di teks polos dan sebagai tombol di HTML; masa berlaku dan
// catatan "abaikan bila tidak meminta" wajib ada di kedua versi.
func resetEmailBodies(link string, ttlMinutes int) (string, string) {
	text := fmt.Sprintf(`Halo,

Kami menerima permintaan reset password untuk akun Altverse kamu.

Buka link di bawah ini untuk membuat password baru:
%s

Link ini berlaku selama %d menit dan hanya bisa dipakai satu kali.

Jika kamu tidak merasa meminta reset password, abaikan email ini. Password kamu tidak akan berubah.

Salam,
Tim Altverse`, link, ttlMinutes)

	html := fmt.Sprintf(`<div style="font-family:Arial,Helvetica,sans-serif;max-width:480px;margin:0 auto;color:#1f2937;">
  <h2 style="font-size:20px;">Reset password Altverse</h2>
  <p>Halo,</p>
  <p>Kami menerima permintaan reset password untuk akun Altverse kamu.</p>
  <p style="margin:24px 0;">
    <a href="%s" style="display:inline-block;background:#111827;color:#ffffff;padding:12px 24px;border-radius:8px;text-decoration:none;font-weight:bold;">Buat password baru</a>
  </p>
  <p style="font-size:13px;color:#6b7280;">Atau salin link ini ke browser kamu:<br>%s</p>
  <p>Link ini berlaku selama %d menit dan hanya bisa dipakai satu kali.</p>
  <p>Jika kamu tidak merasa meminta reset password, abaikan email ini. Password kamu tidak akan berubah.</p>
  <p>Salam,<br>Tim Altverse</p>
</div>`, link, link, ttlMinutes)

	return text, html
}
