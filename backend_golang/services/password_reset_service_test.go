package services

// Test layanan lupa password tanpa jaringan: store user/reset tiruan dan
// mailer pencatat. Yang dipastikan: respons seragam untuk email tak dikenal
// (anti-enumeration), token hanya disimpan sebagai hash SHA-256, cooldown
// kirim ulang, link sekali pakai + kedaluwarsa, dan pencabutan semua sesi
// setelah reset sukses.

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"strings"
	"testing"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

// ─── Fake store user (subset yang dipakai layanan reset) ────────────────────

type prUserStore struct {
	users            map[uint64]*models.User
	emails           map[string]uint64
	updateErr        error
	deleteRefreshErr error
	revoked          []uint64
}

func newPRUserStore() *prUserStore {
	return &prUserStore{users: map[uint64]*models.User{}, emails: map[string]uint64{}}
}

func (r *prUserStore) seed(u *models.User) *models.User {
	r.users[u.ID] = u
	r.emails[strings.ToLower(u.Email)] = u.ID
	return u
}

func (r *prUserStore) FindByID(id uint64) (*models.User, error) {
	u, ok := r.users[id]
	if !ok {
		return nil, gorm.ErrRecordNotFound
	}
	return u, nil
}

func (r *prUserStore) FindByEmail(email string) (*models.User, error) {
	id, ok := r.emails[strings.ToLower(email)]
	if !ok {
		return nil, gorm.ErrRecordNotFound
	}
	return r.users[id], nil
}

func (r *prUserStore) Update(u *models.User) error {
	if r.updateErr != nil {
		return r.updateErr
	}
	r.users[u.ID] = u
	return nil
}

func (r *prUserStore) DeleteAllRefreshTokens(userID uint64) error {
	if r.deleteRefreshErr != nil {
		return r.deleteRefreshErr
	}
	r.revoked = append(r.revoked, userID)
	return nil
}

// ─── Fake store reset ────────────────────────────────────────────────────────

type prResetStore struct {
	rows          []*models.PasswordReset
	nextID        uint64
	now           func() time.Time
	createErr     error
	findErr       error
	latestErr     error
	markUsedErr   error
	invalidateErr error
}

func (s *prResetStore) Create(reset *models.PasswordReset) error {
	if s.createErr != nil {
		return s.createErr
	}
	s.nextID++
	reset.ID = s.nextID
	if reset.CreatedAt.IsZero() {
		if s.now != nil {
			reset.CreatedAt = s.now()
		} else {
			reset.CreatedAt = time.Now()
		}
	}
	s.rows = append(s.rows, reset)
	return nil
}

func (s *prResetStore) FindByTokenHash(hash string) (*models.PasswordReset, error) {
	if s.findErr != nil {
		return nil, s.findErr
	}
	for _, row := range s.rows {
		if row.TokenHash == hash {
			return row, nil
		}
	}
	return nil, gorm.ErrRecordNotFound
}

func (s *prResetStore) LatestByUserID(userID uint64) (*models.PasswordReset, error) {
	if s.latestErr != nil {
		return nil, s.latestErr
	}
	var latest *models.PasswordReset
	for _, row := range s.rows {
		if row.UserID == userID {
			if latest == nil || row.CreatedAt.After(latest.CreatedAt) ||
				(row.CreatedAt.Equal(latest.CreatedAt) && row.ID > latest.ID) {
				latest = row
			}
		}
	}
	if latest == nil {
		return nil, gorm.ErrRecordNotFound
	}
	return latest, nil
}

func (s *prResetStore) MarkUsed(id uint64, usedAt time.Time) (bool, error) {
	if s.markUsedErr != nil {
		return false, s.markUsedErr
	}
	for _, row := range s.rows {
		if row.ID == id {
			if row.UsedAt != nil {
				return false, nil
			}
			row.UsedAt = &usedAt
			return true, nil
		}
	}
	return false, nil
}

func (s *prResetStore) InvalidatePending(userID uint64, usedAt time.Time) error {
	if s.invalidateErr != nil {
		return s.invalidateErr
	}
	for _, row := range s.rows {
		if row.UserID == userID && row.UsedAt == nil {
			row.UsedAt = &usedAt
		}
	}
	return nil
}

// ─── Fake mailer ─────────────────────────────────────────────────────────────

type prMailCall struct{ to, subject, text, html string }

type prMailer struct {
	calls []prMailCall
	err   error
}

func (m *prMailer) Send(_ context.Context, to, subject, text, html string) error {
	if m.err != nil {
		return m.err
	}
	m.calls = append(m.calls, prMailCall{to: to, subject: subject, text: text, html: html})
	return nil
}

// ─── Perakit ─────────────────────────────────────────────────────────────────

func prHashToken(token string) string {
	sum := sha256.Sum256([]byte(token))
	return hex.EncodeToString(sum[:])
}

// tokenDariLink mengambil token mentah dari link reset di isi email.
func tokenDariLink(t *testing.T, body string) string {
	t.Helper()
	idx := strings.Index(body, "/reset-password?token=")
	if idx < 0 {
		t.Fatalf("link reset tidak ditemukan di isi email: %s", body)
	}
	rest := body[idx+len("/reset-password?token="):]
	end := strings.IndexAny(rest, "\" \r\n<")
	if end >= 0 {
		rest = rest[:end]
	}
	if rest == "" {
		t.Fatal("token di link kosong")
	}
	return rest
}

type prRig struct {
	users  *prUserStore
	resets *prResetStore
	mailer *prMailer
	svc    *PasswordResetService
	now    time.Time
}

func newPRRig(t *testing.T) *prRig {
	t.Helper()
	rig := &prRig{
		users:  newPRUserStore(),
		resets: &prResetStore{},
		mailer: &prMailer{},
		now:    time.Date(2026, 11, 12, 10, 0, 0, 0, time.UTC),
	}
	rig.resets.now = func() time.Time { return rig.now }
	rig.svc = NewPasswordResetService(
		rig.users, rig.resets, rig.mailer,
		"https://altverse.web.id", 30*time.Minute,
		WithResetClock(func() time.Time { return rig.now }),
		WithResetHasher(func(plain string) (string, error) { return "hash:" + plain, nil }),
	)
	return rig
}

func (rig *prRig) seedReader() *models.User {
	return rig.users.seed(&models.User{ID: 7, Email: "pembaca@altverse.test", Password: "hash:lama"})
}

func appCode(t *testing.T, err error) int {
	t.Helper()
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) {
		t.Fatalf("error bukan AppError: %v", err)
	}
	return appErr.Code
}

// ─── RequestReset ────────────────────────────────────────────────────────────

func TestRequestResetEmailTakDikenalTetapSeragam(t *testing.T) {
	rig := newPRRig(t)
	if err := rig.svc.RequestReset(context.Background(), "asing@altverse.test"); err != nil {
		t.Fatalf("email tak dikenal harus dibalas seragam (nil), dapat: %v", err)
	}
	if len(rig.mailer.calls) != 0 || len(rig.resets.rows) != 0 {
		t.Error("email tak dikenal tidak boleh memicu email atau baris reset")
	}
}

func TestRequestResetMengirimLinkDenganTokenTerhash(t *testing.T) {
	rig := newPRRig(t)
	user := rig.seedReader()
	if err := rig.svc.RequestReset(context.Background(), "Pembaca@Altverse.test"); err != nil {
		t.Fatalf("RequestReset gagal: %v", err)
	}
	if len(rig.mailer.calls) != 1 {
		t.Fatalf("harus tepat 1 email, dapat %d", len(rig.mailer.calls))
	}
	call := rig.mailer.calls[0]
	if call.to != user.Email {
		t.Errorf("email dikirim ke %q, ingin %q", call.to, user.Email)
	}
	if !strings.Contains(call.text, "https://altverse.web.id/reset-password?token=") {
		t.Errorf("teks tidak memuat link reset: %s", call.text)
	}
	if !strings.Contains(call.html, "https://altverse.web.id/reset-password?token=") {
		t.Errorf("html tidak memuat link reset: %s", call.html)
	}
	if !strings.Contains(call.text, "30 menit") {
		t.Errorf("teks tidak menyebut masa berlaku: %s", call.text)
	}
	token := tokenDariLink(t, call.text)
	if len(rig.resets.rows) != 1 {
		t.Fatalf("harus 1 baris reset, dapat %d", len(rig.resets.rows))
	}
	row := rig.resets.rows[0]
	if row.UserID != user.ID {
		t.Errorf("baris reset milik user %d, ingin %d", row.UserID, user.ID)
	}
	if row.TokenHash != prHashToken(token) {
		t.Error("token_hash bukan SHA-256 dari token di link")
	}
	if row.TokenHash == token || strings.Contains(row.TokenHash, token) {
		t.Error("token mentah tersimpan di database")
	}
	if want := rig.now.Add(30 * time.Minute); !row.ExpiresAt.Equal(want) {
		t.Errorf("expires_at = %v, ingin %v", row.ExpiresAt, want)
	}
	if row.UsedAt != nil {
		t.Error("baris baru seharusnya belum terpakai")
	}
	if !rig.svc.ValidateToken(token) {
		t.Error("token baru seharusnya valid")
	}
}

func TestRequestResetTanpaMailerMenolak503(t *testing.T) {
	rig := newPRRig(t)
	rig.seedReader()
	svc := NewPasswordResetService(rig.users, rig.resets, nil, "https://altverse.web.id", 30*time.Minute)
	err := svc.RequestReset(context.Background(), "pembaca@altverse.test")
	if err == nil || appCode(t, err) != 503 {
		t.Fatalf("tanpa SMTP harus 503, dapat: %v", err)
	}
}

func TestRequestResetCooldownDiamDiam(t *testing.T) {
	rig := newPRRig(t)
	rig.seedReader()
	if err := rig.svc.RequestReset(context.Background(), "pembaca@altverse.test"); err != nil {
		t.Fatal(err)
	}
	rig.now = rig.now.Add(10 * time.Second)
	if err := rig.svc.RequestReset(context.Background(), "pembaca@altverse.test"); err != nil {
		t.Fatalf("cooldown harus dibalas seragam (nil), dapat: %v", err)
	}
	if len(rig.mailer.calls) != 1 || len(rig.resets.rows) != 1 {
		t.Errorf("cooldown tidak boleh mengirim ulang: mail=%d rows=%d", len(rig.mailer.calls), len(rig.resets.rows))
	}
	rig.now = rig.now.Add(61 * time.Second)
	if err := rig.svc.RequestReset(context.Background(), "pembaca@altverse.test"); err != nil {
		t.Fatal(err)
	}
	if len(rig.mailer.calls) != 2 {
		t.Errorf("setelah cooldown lewat harus bisa kirim lagi, mail=%d", len(rig.mailer.calls))
	}
}

func TestRequestResetBaruMembatalkanLinkLama(t *testing.T) {
	rig := newPRRig(t)
	rig.seedReader()
	if err := rig.svc.RequestReset(context.Background(), "pembaca@altverse.test"); err != nil {
		t.Fatal(err)
	}
	tokenLama := tokenDariLink(t, rig.mailer.calls[0].text)
	rig.now = rig.now.Add(2 * time.Minute)
	if err := rig.svc.RequestReset(context.Background(), "pembaca@altverse.test"); err != nil {
		t.Fatal(err)
	}
	tokenBaru := tokenDariLink(t, rig.mailer.calls[1].text)
	if tokenLama == tokenBaru {
		t.Error("token baru harus berbeda dari token lama")
	}
	if rig.svc.ValidateToken(tokenLama) {
		t.Error("link lama harus tidak berlaku setelah permintaan baru")
	}
	if !rig.svc.ValidateToken(tokenBaru) {
		t.Error("link baru harus valid")
	}
	if rig.resets.rows[0].UsedAt == nil {
		t.Error("baris lama harus ditandai terpakai")
	}
}

func TestRequestResetGagalKirimTetapSeragam(t *testing.T) {
	rig := newPRRig(t)
	rig.seedReader()
	rig.mailer.err = errors.New("550 mailbox unavailable")
	if err := rig.svc.RequestReset(context.Background(), "pembaca@altverse.test"); err != nil {
		t.Fatalf("gagal kirim harus tetap dibalas seragam (nil), dapat: %v", err)
	}
}

// ─── ConfirmReset ────────────────────────────────────────────────────────────

func TestConfirmResetSuksesMenggantiPasswordDanMencabutSesi(t *testing.T) {
	rig := newPRRig(t)
	user := rig.seedReader()
	if err := rig.svc.RequestReset(context.Background(), user.Email); err != nil {
		t.Fatal(err)
	}
	token := tokenDariLink(t, rig.mailer.calls[0].text)
	if err := rig.svc.ConfirmReset(context.Background(), token, "password-baru-123"); err != nil {
		t.Fatalf("ConfirmReset gagal: %v", err)
	}
	if user.Password != "hash:password-baru-123" {
		t.Errorf("password tidak diperbarui: %q", user.Password)
	}
	if rig.resets.rows[0].UsedAt == nil {
		t.Error("token harus ditandai terpakai")
	}
	if rig.svc.ValidateToken(token) {
		t.Error("token terpakai tidak boleh valid lagi")
	}
	if len(rig.users.revoked) != 1 || rig.users.revoked[0] != user.ID {
		t.Errorf("semua refresh token user harus dicabut, dapat %v", rig.users.revoked)
	}
}

func TestConfirmResetPasswordPendek422(t *testing.T) {
	rig := newPRRig(t)
	user := rig.seedReader()
	if err := rig.svc.RequestReset(context.Background(), user.Email); err != nil {
		t.Fatal(err)
	}
	token := tokenDariLink(t, rig.mailer.calls[0].text)
	err := rig.svc.ConfirmReset(context.Background(), token, "pendek")
	if err == nil || appCode(t, err) != 422 {
		t.Fatalf("password pendek harus 422, dapat: %v", err)
	}
	if user.Password != "hash:lama" {
		t.Error("password berubah padahal validasi gagal")
	}
	if rig.resets.rows[0].UsedAt != nil {
		t.Error("token terpakai padahal reset gagal")
	}
}

func TestConfirmResetTokenAsing400(t *testing.T) {
	rig := newPRRig(t)
	rig.seedReader()
	err := rig.svc.ConfirmReset(context.Background(), "token-tidak-ada", "password-baru-123")
	if err == nil || appCode(t, err) != 400 {
		t.Fatalf("token asing harus 400, dapat: %v", err)
	}
}

func TestConfirmResetTokenKedaluwarsa400(t *testing.T) {
	rig := newPRRig(t)
	user := rig.seedReader()
	if err := rig.svc.RequestReset(context.Background(), user.Email); err != nil {
		t.Fatal(err)
	}
	token := tokenDariLink(t, rig.mailer.calls[0].text)
	rig.now = rig.now.Add(31 * time.Minute)
	err := rig.svc.ConfirmReset(context.Background(), token, "password-baru-123")
	if err == nil || appCode(t, err) != 400 {
		t.Fatalf("token kedaluwarsa harus 400, dapat: %v", err)
	}
	if user.Password != "hash:lama" {
		t.Error("password berubah padahal token kedaluwarsa")
	}
}

func TestConfirmResetTokenSekaliPakai(t *testing.T) {
	rig := newPRRig(t)
	user := rig.seedReader()
	if err := rig.svc.RequestReset(context.Background(), user.Email); err != nil {
		t.Fatal(err)
	}
	token := tokenDariLink(t, rig.mailer.calls[0].text)
	if err := rig.svc.ConfirmReset(context.Background(), token, "password-baru-123"); err != nil {
		t.Fatal(err)
	}
	err := rig.svc.ConfirmReset(context.Background(), token, "password-lain-456")
	if err == nil || appCode(t, err) != 400 {
		t.Fatalf("pemakaian kedua harus 400, dapat: %v", err)
	}
	if user.Password != "hash:password-baru-123" {
		t.Error("pemakaian kedua mengubah password")
	}
}

func TestConfirmResetUserTerhapus400(t *testing.T) {
	rig := newPRRig(t)
	user := rig.seedReader()
	if err := rig.svc.RequestReset(context.Background(), user.Email); err != nil {
		t.Fatal(err)
	}
	token := tokenDariLink(t, rig.mailer.calls[0].text)
	deleted := rig.now
	user.DeletedAt = &deleted
	err := rig.svc.ConfirmReset(context.Background(), token, "password-baru-123")
	if err == nil || appCode(t, err) != 400 {
		t.Fatalf("user terhapus harus 400, dapat: %v", err)
	}
}

func TestConfirmResetGagalCabutSesiTetapError(t *testing.T) {
	rig := newPRRig(t)
	user := rig.seedReader()
	if err := rig.svc.RequestReset(context.Background(), user.Email); err != nil {
		t.Fatal(err)
	}
	token := tokenDariLink(t, rig.mailer.calls[0].text)
	rig.users.deleteRefreshErr = errors.New("db down")
	err := rig.svc.ConfirmReset(context.Background(), token, "password-baru-123")
	if err == nil {
		t.Fatal("gagal mencabut sesi harus dilaporkan, bukan diam-diam sukses")
	}
}

// ─── ValidateToken ───────────────────────────────────────────────────────────

func TestValidateTokenBerbagaiKondisi(t *testing.T) {
	rig := newPRRig(t)
	user := rig.seedReader()
	if err := rig.svc.RequestReset(context.Background(), user.Email); err != nil {
		t.Fatal(err)
	}
	token := tokenDariLink(t, rig.mailer.calls[0].text)
	if !rig.svc.ValidateToken(token) {
		t.Error("token baru harus valid")
	}
	if rig.svc.ValidateToken("") || rig.svc.ValidateToken("   ") || rig.svc.ValidateToken("asing") {
		t.Error("token kosong/asing harus tidak valid")
	}
	rig.now = rig.now.Add(31 * time.Minute)
	if rig.svc.ValidateToken(token) {
		t.Error("token kedaluwarsa harus tidak valid")
	}
}

// Kontrak: layanan hanya bergantung pada subset UserRepository, sehingga
// repositories.UserRepository asli tetap kompatibel.
var _ PasswordResetUserStore = (repositories.UserRepository)(nil)

func TestRequestResetHandlesMixedCaseEmailLookup(t *testing.T) {
	rig := newPRRig(t)
	rig.seedReader()
	if err := rig.svc.RequestReset(context.Background(), "  PEMBACA@ALTVERSE.TEST "); err != nil {
		t.Fatalf("RequestReset with uppercase email failed: %v", err)
	}
	if len(rig.mailer.calls) != 1 {
		t.Fatalf("expected 1 reset email sent for mixed-case lookup, got %d", len(rig.mailer.calls))
	}
}