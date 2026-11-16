package shared

// Test bentuk HTTP endpoint lupa password. Logika keamanan sudah diuji di
// services; di sini yang dipastikan kontrak ke klien:
//   - /forgot-password SELALU pesan seragam (terdaftar / tidak) saat fitur hidup,
//   - 503 saat SMTP belum dikonfigurasi (mailer nil) atau controller belum dirangkai,
//   - 422 untuk bentuk input salah, 400 untuk token reset tak berlaku,
//   - /reset-password/validate selalu 200 dengan {valid: bool}.

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// ─── tiruan store (memenuhi interface yang dipakai service) ─────────────────

type prcUserStore struct {
	byEmail map[string]*models.User
	byID    map[uint64]*models.User
	revoked []uint64
}

func newPRCUserStore() *prcUserStore {
	return &prcUserStore{byEmail: map[string]*models.User{}, byID: map[uint64]*models.User{}}
}

func (s *prcUserStore) seed(u *models.User) {
	s.byEmail[strings.ToLower(u.Email)] = u
	s.byID[u.ID] = u
}

func (s *prcUserStore) FindByID(id uint64) (*models.User, error) {
	if u, ok := s.byID[id]; ok {
		return u, nil
	}
	return nil, gorm.ErrRecordNotFound
}

func (s *prcUserStore) FindByEmail(email string) (*models.User, error) {
	if u, ok := s.byEmail[strings.ToLower(email)]; ok {
		return u, nil
	}
	return nil, gorm.ErrRecordNotFound
}

func (s *prcUserStore) Update(u *models.User) error { s.byID[u.ID] = u; return nil }

func (s *prcUserStore) DeleteAllRefreshTokens(userID uint64) error {
	s.revoked = append(s.revoked, userID)
	return nil
}

type prcResetStore struct {
	rows   []*models.PasswordReset
	nextID uint64
}

func (s *prcResetStore) Create(r *models.PasswordReset) error {
	s.nextID++
	r.ID = s.nextID
	if r.CreatedAt.IsZero() {
		r.CreatedAt = time.Now()
	}
	s.rows = append(s.rows, r)
	return nil
}

func (s *prcResetStore) FindByTokenHash(hash string) (*models.PasswordReset, error) {
	for _, r := range s.rows {
		if r.TokenHash == hash {
			return r, nil
		}
	}
	return nil, gorm.ErrRecordNotFound
}

func (s *prcResetStore) LatestByUserID(userID uint64) (*models.PasswordReset, error) {
	var latest *models.PasswordReset
	for _, r := range s.rows {
		if r.UserID == userID && (latest == nil || r.ID > latest.ID) {
			latest = r
		}
	}
	if latest == nil {
		return nil, gorm.ErrRecordNotFound
	}
	return latest, nil
}

func (s *prcResetStore) MarkUsed(id uint64, usedAt time.Time) (bool, error) {
	for _, r := range s.rows {
		if r.ID == id {
			if r.UsedAt != nil {
				return false, nil
			}
			r.UsedAt = &usedAt
			return true, nil
		}
	}
	return false, nil
}

func (s *prcResetStore) InvalidatePending(userID uint64, usedAt time.Time) error {
	for _, r := range s.rows {
		if r.UserID == userID && r.UsedAt == nil {
			r.UsedAt = &usedAt
		}
	}
	return nil
}

type prcMailer struct {
	calls int
	err   error
}

func (m *prcMailer) Send(_ context.Context, _, _, _, _ string) error {
	if m.err != nil {
		return m.err
	}
	m.calls++
	return nil
}

// Kompilasi: tiruan harus memenuhi interface service/repository.
var (
	_ services.PasswordResetUserStore      = (*prcUserStore)(nil)
	_ repositories.PasswordResetRepository = (*prcResetStore)(nil)
	_ services.PasswordResetMailer         = (*prcMailer)(nil)
)

// ─── perakit ─────────────────────────────────────────────────────────────────

type prcRig struct {
	users  *prcUserStore
	resets *prcResetStore
	mailer *prcMailer
	ctrl   *PasswordResetController
}

func newPRCRig(withMailer bool) *prcRig {
	rig := &prcRig{users: newPRCUserStore(), resets: &prcResetStore{}, mailer: &prcMailer{}}
	rig.users.seed(&models.User{ID: 7, Email: "pembaca@altverse.test", Password: "hash:lama"})
	var m services.PasswordResetMailer
	if withMailer {
		m = rig.mailer
	}
	svc := services.NewPasswordResetService(rig.users, rig.resets, m, "https://altverse.web.id", 30*time.Minute,
		services.WithResetHasher(func(p string) (string, error) { return "hash:" + p, nil }))
	rig.ctrl = NewPasswordResetController(svc)
	return rig
}

func prcServe(ctrl *PasswordResetController, method, path, body string) *httptest.ResponseRecorder {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	r.POST("/auth/forgot-password", ctrl.ForgotPassword)
	r.POST("/auth/reset-password", ctrl.ResetPassword)
	r.GET("/auth/reset-password/validate", ctrl.ValidateResetToken)
	var req *http.Request
	if body == "" {
		req = httptest.NewRequest(method, path, nil)
	} else {
		req = httptest.NewRequest(method, path, strings.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
	}
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)
	return w
}

func prcJSON(t *testing.T, w *httptest.ResponseRecorder) map[string]any {
	t.Helper()
	var out map[string]any
	if err := json.Unmarshal(w.Body.Bytes(), &out); err != nil {
		t.Fatalf("respons bukan JSON: %v (%s)", err, w.Body.String())
	}
	return out
}

// ─── /forgot-password ────────────────────────────────────────────────────────

func TestForgotPasswordPesanSeragamTerdaftarDanTidak(t *testing.T) {
	rig := newPRCRig(true)
	wKnown := prcServe(rig.ctrl, "POST", "/auth/forgot-password", `{"email":"pembaca@altverse.test"}`)
	wUnknown := prcServe(rig.ctrl, "POST", "/auth/forgot-password", `{"email":"asing@altverse.test"}`)
	if wKnown.Code != 200 || wUnknown.Code != 200 {
		t.Fatalf("keduanya harus 200, dapat %d dan %d", wKnown.Code, wUnknown.Code)
	}
	jKnown, jUnknown := prcJSON(t, wKnown), prcJSON(t, wUnknown)
	if jKnown["message"] != jUnknown["message"] {
		t.Errorf("pesan harus seragam: %q vs %q", jKnown["message"], jUnknown["message"])
	}
	if jKnown["success"] != true {
		t.Error("success harus true")
	}
	if rig.mailer.calls != 1 {
		t.Errorf("hanya email terdaftar yang diproses, mail=%d", rig.mailer.calls)
	}
}

func TestForgotPasswordTanpaSMTP503(t *testing.T) {
	rig := newPRCRig(false)
	w := prcServe(rig.ctrl, "POST", "/auth/forgot-password", `{"email":"pembaca@altverse.test"}`)
	if w.Code != 503 {
		t.Fatalf("tanpa SMTP harus 503, dapat %d", w.Code)
	}
}

func TestForgotPasswordControllerNil503(t *testing.T) {
	ctrl := NewPasswordResetController(nil)
	w := prcServe(ctrl, "POST", "/auth/forgot-password", `{"email":"pembaca@altverse.test"}`)
	if w.Code != 503 {
		t.Fatalf("controller tanpa service harus 503, dapat %d", w.Code)
	}
}

func TestForgotPasswordEmailTidakValid422(t *testing.T) {
	rig := newPRCRig(true)
	w := prcServe(rig.ctrl, "POST", "/auth/forgot-password", `{"email":"bukan-email"}`)
	if w.Code != 422 {
		t.Fatalf("email tidak valid harus 422, dapat %d", w.Code)
	}
}

// ─── /reset-password ─────────────────────────────────────────────────────────

func TestResetPasswordTokenAsing400(t *testing.T) {
	rig := newPRCRig(true)
	w := prcServe(rig.ctrl, "POST", "/auth/reset-password", `{"token":"asing","password":"password-baru-123"}`)
	if w.Code != 400 {
		t.Fatalf("token asing harus 400, dapat %d", w.Code)
	}
}

func TestResetPasswordPasswordPendek422(t *testing.T) {
	rig := newPRCRig(true)
	w := prcServe(rig.ctrl, "POST", "/auth/reset-password", `{"token":"apa-saja","password":"pendek"}`)
	if w.Code != 422 {
		t.Fatalf("password pendek harus 422, dapat %d", w.Code)
	}
}

func TestResetPasswordSukses200(t *testing.T) {
	rig := newPRCRig(true)
	// Mailer perekam isi supaya token mentah bisa diambil dari link di email,
	// lalu dipakai untuk konfirmasi lewat endpoint HTTP.
	rec := &prcRecordingMailer{}
	svc := services.NewPasswordResetService(rig.users, rig.resets, rec, "https://altverse.web.id", 30*time.Minute,
		services.WithResetHasher(func(p string) (string, error) { return "hash:" + p, nil }))
	ctrl := NewPasswordResetController(svc)
	if err := svc.RequestReset(context.Background(), "pembaca@altverse.test"); err != nil {
		t.Fatal(err)
	}
	token := prcTokenFromLink(t, rec.lastText)
	w := prcServe(ctrl, "POST", "/auth/reset-password", `{"token":"`+token+`","password":"password-baru-123"}`)
	if w.Code != 200 {
		t.Fatalf("reset sukses harus 200, dapat %d (%s)", w.Code, w.Body.String())
	}
	if rig.users.byID[7].Password != "hash:password-baru-123" {
		t.Error("password tidak diperbarui")
	}
	if len(rig.users.revoked) != 1 {
		t.Error("sesi lama harus dicabut")
	}
}

type prcRecordingMailer struct {
	lastText string
}

func (m *prcRecordingMailer) Send(_ context.Context, _, _, text, _ string) error {
	m.lastText = text
	return nil
}

func prcTokenFromLink(t *testing.T, body string) string {
	t.Helper()
	idx := strings.Index(body, "/reset-password?token=")
	if idx < 0 {
		t.Fatalf("link tidak ditemukan: %s", body)
	}
	rest := body[idx+len("/reset-password?token="):]
	if end := strings.IndexAny(rest, "\" \r\n<"); end >= 0 {
		rest = rest[:end]
	}
	return rest
}

// ─── /reset-password/validate ────────────────────────────────────────────────

func TestValidateResetTokenSelalu200(t *testing.T) {
	rig := newPRCRig(true)
	w := prcServe(rig.ctrl, "GET", "/auth/reset-password/validate?token=asing", "")
	if w.Code != 200 {
		t.Fatalf("validate harus selalu 200, dapat %d", w.Code)
	}
	j := prcJSON(t, w)
	data, ok := j["data"].(map[string]any)
	if !ok || data["valid"] != false {
		t.Errorf("token asing harus valid:false, dapat %v", j["data"])
	}
}