package shared

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"sync"
	"testing"

	"aureader/backend/config"
	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

// Test bentuk HTTP dari login Google. Keputusan akun dan kripto sudah diuji di
// paketnya masing-masing; di sini yang dipastikan adalah kontrak ke klien:
//   - /auth/google/config SELALU 200 dan menjawab enabled:false saat kredensial kosong,
//   - tiga endpoint alur menjawab 503 (bukan 404/500) saat fitur mati,
//   - balikan sukses identik dengan /auth/login,
//   - redirect callback menaruh token di FRAGMENT, bukan query string,
//   - tidak ada token/rahasia/teks internal yang ikut terkirim ke browser.

// Kompilasi: tiruan harus benar-benar memenuhi interface yang dipakai controller,
// supaya perubahan interface di service langsung tertangkap di sini.
var (
	_ services.GoogleAuthService = (*gacGoogleService)(nil)
	_ services.ActivityService   = (*gacActivity)(nil)
)

// ─── tiruan ──────────────────────────────────────────────────────────────────

type gacExchangeCall struct {
	code  string
	state string
}

type gacGoogleService struct {
	mu sync.Mutex

	enabled bool

	signInResult *services.GoogleLoginResult
	signInErr    error
	signInTokens []string

	linkStatusResult *services.GoogleLinkStatus
	linkStatusErr    error
	linkResult       *services.GoogleLinkStatus
	linkErr          error
	linkCalls        []struct {
		userID uint64
		token  string
	}

	beginURL, beginState string
	beginErr             error
	beginHints           []string

	completeResult *services.GoogleLoginResult
	completeErr    error
	completeCalls  []gacExchangeCall

	warmUpCalls     int
	warmUpAsyncCall int
	warmUpErr       error
}

func (s *gacGoogleService) Enabled() bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.enabled
}

func (s *gacGoogleService) SignInWithIDToken(_ context.Context, idToken string) (*services.GoogleLoginResult, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.signInTokens = append(s.signInTokens, idToken)
	return s.signInResult, s.signInErr
}

func (s *gacGoogleService) LinkStatus(_ context.Context, _ uint64) (*services.GoogleLinkStatus, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.linkStatusErr != nil {
		return nil, s.linkStatusErr
	}
	if s.linkStatusResult != nil {
		return s.linkStatusResult, nil
	}
	return &services.GoogleLinkStatus{Linked: false}, nil
}

func (s *gacGoogleService) LinkWithIDToken(_ context.Context, userID uint64, idToken string) (*services.GoogleLinkStatus, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.linkCalls = append(s.linkCalls, struct {
		userID uint64
		token  string
	}{userID: userID, token: idToken})
	return s.linkResult, s.linkErr
}

func (s *gacGoogleService) BeginAuthorization(loginHint string) (string, string, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.beginErr != nil {
		return "", "", s.beginErr
	}
	s.beginHints = append(s.beginHints, loginHint)
	return s.beginURL, s.beginState, nil
}

func (s *gacGoogleService) CompleteAuthorization(_ context.Context, code, state string) (*services.GoogleLoginResult, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.completeCalls = append(s.completeCalls, gacExchangeCall{code: code, state: state})
	return s.completeResult, s.completeErr
}

func (s *gacGoogleService) WarmUp(_ context.Context) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.warmUpCalls++
	return s.warmUpErr
}

func (s *gacGoogleService) WarmUpAsync() {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.warmUpAsyncCall++
}

func (s *gacGoogleService) seen() (tokens, hints []string, calls []gacExchangeCall, async int) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return append([]string(nil), s.signInTokens...), append([]string(nil), s.beginHints...),
		append([]gacExchangeCall(nil), s.completeCalls...), s.warmUpAsyncCall
}

// gacActivity mencatat efek gamifikasi tanpa XP/misi sungguhan.
type gacActivity struct {
	mu    sync.Mutex
	saved []gacRecord
}

type gacRecord struct {
	userID   uint64
	activity string
}

func (a *gacActivity) Record(userID uint64, activity string) {
	a.mu.Lock()
	defer a.mu.Unlock()
	a.saved = append(a.saved, gacRecord{userID: userID, activity: activity})
}

func (a *gacActivity) RefreshBadges(uint64)                {}
func (a *gacActivity) RecordSupport(_, _ uint64, _, _ int) {}
func (a *gacActivity) Close()                              {}

func (a *gacActivity) snapshot() []gacRecord {
	a.mu.Lock()
	defer a.mu.Unlock()
	return append([]gacRecord(nil), a.saved...)
}

// ─── alat bantu ──────────────────────────────────────────────────────────────

const (
	gacClientID     = "web-app.apps.googleusercontent.com"
	gacAndroidID    = "android-app.apps.googleusercontent.com"
	gacIOSID        = "ios-app.apps.googleusercontent.com"
	gacClientSecret = "secret-oauth-untuk-test"
)

func gacConfig(google bool) *config.Config {
	cfg := &config.Config{AppURL: "https://altverse.test"}
	if google {
		cfg.GoogleClientID = gacClientID
		cfg.GoogleAndroidClientID = gacAndroidID
		cfg.GoogleIOSClientID = gacIOSID
		cfg.GoogleClientSecret = gacClientSecret
	}
	return cfg
}

func gacRequest(method, target, body string) (*gin.Context, *httptest.ResponseRecorder) {
	gin.SetMode(gin.TestMode)
	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)

	var reader io.Reader
	if body != "" {
		reader = strings.NewReader(body)
	}
	c.Request = httptest.NewRequest(method, target, reader)
	if body != "" {
		c.Request.Header.Set("Content-Type", "application/json")
	}
	return c, w
}

type gacEnvelope struct {
	Success bool           `json:"success"`
	Message string         `json:"message"`
	Data    map[string]any `json:"data"`
	Errors  map[string]any `json:"errors"`
}

func gacDecode(t *testing.T, w *httptest.ResponseRecorder) gacEnvelope {
	t.Helper()
	var env gacEnvelope
	if err := json.Unmarshal(w.Body.Bytes(), &env); err != nil {
		t.Fatalf("body bukan JSON: %s (%v)", w.Body.String(), err)
	}
	return env
}

func gacUser() *models.User {
	return &models.User{ID: 42, Name: "Pembaca Altverse", Email: "pembaca@altverse.test", Role: "reader"}
}

func gacResult(newAccount bool) *services.GoogleLoginResult {
	return &services.GoogleLoginResult{
		User:             gacUser(),
		Pair:             &services.TokenPair{AccessToken: "AKSES-DARI-GOOGLE", RefreshToken: "REFRESH-DARI-GOOGLE"},
		LinkedNewAccount: newAccount,
	}
}

// gacFragment mengurai fragment dari header Location; gagal = Location rusak.
func gacFragment(t *testing.T, w *httptest.ResponseRecorder) url.Values {
	t.Helper()
	target := w.Header().Get("Location")
	parsed, err := url.Parse(target)
	if err != nil {
		t.Fatalf("Location %q tidak bisa diurai: %v", target, err)
	}
	values, err := url.ParseQuery(parsed.Fragment)
	if err != nil {
		t.Fatalf("fragment %q tidak bisa diurai: %v", parsed.Fragment, err)
	}
	return values
}

// ─── GET /auth/google/config ─────────────────────────────────────────────────

// Endpoint ini satu-satunya yang TIDAK boleh 503: aplikasi membacanya untuk
// memutuskan tombol Google ditampilkan atau tidak.
func TestGoogleAuthConfigSelalu200SaatBelumDikonfigurasi(t *testing.T) {
	h := NewGoogleAuthController(gacConfig(false), &gacGoogleService{enabled: false}, &gacActivity{})

	c, w := gacRequest(http.MethodGet, "/api/v1/auth/google/config", "")
	h.Config(c)

	if w.Code != http.StatusOK {
		t.Fatalf("status = %d, ingin 200: %s", w.Code, w.Body.String())
	}
	env := gacDecode(t, w)
	if !env.Success {
		t.Errorf("success = %v, ingin true", env.Success)
	}
	if env.Data["enabled"] != false {
		t.Errorf("enabled = %v, ingin false", env.Data["enabled"])
	}
	// Bentuk respons tidak berubah: field tetap ada (kosong) supaya klien cukup
	// memeriksa `enabled`, bukan membedakan dua skema.
	for _, key := range []string{"client_id", "android_client_id", "ios_client_id"} {
		if got, ada := env.Data[key]; !ada || got != "" {
			t.Errorf("%s = %#v, ingin string kosong yang tetap ada", key, got)
		}
	}
}

// Config nil (rakitan test/admin) dan service nil juga harus 200, bukan panic.
func TestGoogleAuthConfigTahanNil(t *testing.T) {
	siap := &gacGoogleService{enabled: true}
	for name, h := range map[string]*GoogleAuthController{
		"config nil":   NewGoogleAuthController(nil, siap, nil),
		"service nil":  NewGoogleAuthController(gacConfig(true), nil, nil),
		"keduanya nil": NewGoogleAuthController(nil, nil, nil),
	} {
		c, w := gacRequest(http.MethodGet, "/api/v1/auth/google/config", "")
		h.Config(c)

		if w.Code != http.StatusOK {
			t.Errorf("%s: status = %d, ingin 200", name, w.Code)
			continue
		}
		if env := gacDecode(t, w); env.Data["enabled"] != false {
			t.Errorf("%s: enabled = %v, ingin false", name, env.Data["enabled"])
		}
	}
}

func TestGoogleAuthConfigMengirimClientIDPerPlatform(t *testing.T) {
	cfg := gacConfig(true)
	h := NewGoogleAuthController(cfg, &gacGoogleService{enabled: true}, &gacActivity{})

	c, w := gacRequest(http.MethodGet, "/api/v1/auth/google/config", "")
	h.Config(c)

	if w.Code != http.StatusOK {
		t.Fatalf("status = %d", w.Code)
	}
	env := gacDecode(t, w)
	if env.Data["enabled"] != true {
		t.Fatalf("enabled = %v, ingin true", env.Data["enabled"])
	}
	for key, want := range map[string]string{
		"client_id":         gacClientID,
		"android_client_id": gacAndroidID,
		"ios_client_id":     gacIOSID,
	} {
		if got := env.Data[key]; got != want {
			t.Errorf("%s = %v, ingin %q", key, got, want)
		}
	}
	// Client id memang publik, tapi client secret TIDAK: tidak boleh muncul.
	if strings.Contains(w.Body.String(), gacClientSecret) {
		t.Error("client secret bocor lewat /auth/google/config")
	}
}

// enabled ikut menuntut service Enabled(): client id terisi tapi verifier gagal
// dibuat harus tetap menjawab "enabled:false", bukan menjanjikan tombol yang lalu
// gagal saat ditekan.
func TestGoogleAuthConfigIkutMenuntutServiceEnabled(t *testing.T) {
	h := NewGoogleAuthController(gacConfig(true), &gacGoogleService{enabled: false}, nil)
	c, w := gacRequest(http.MethodGet, "/api/v1/auth/google/config", "")
	h.Config(c)

	if env := gacDecode(t, w); env.Data["enabled"] != false {
		t.Errorf("enabled = %v, ingin false saat service belum siap", env.Data["enabled"])
	}
}

// ─── 503 saat fitur mati ─────────────────────────────────────────────────────

func TestGoogleAuthFlowEndpoints503SaatBelumDikonfigurasi(t *testing.T) {
	aktivitas := &gacActivity{}
	svc := &gacGoogleService{enabled: false}
	h := NewGoogleAuthController(gacConfig(false), svc, aktivitas)

	periksa := map[string]func(*gin.Context){
		"SignIn":       h.SignIn,
		"AuthorizeURL": h.AuthorizeURL,
		"Callback":     h.Callback,
	}
	for name, call := range periksa {
		c, w := gacRequest(http.MethodGet, "/api/v1/auth/google/callback?code=abc&state=xyz", "")
		call(c)
		if w.Code != http.StatusServiceUnavailable {
			t.Errorf("%s: status = %d, ingin 503: %s", name, w.Code, w.Body.String())
			continue
		}
		if env := gacDecode(t, w); env.Success {
			t.Errorf("%s: success = true untuk fitur mati", name)
		}
	}

	// Mati berarti mati: tidak ada panggilan ke service, tidak ada XP login.
	if tokens, hints, calls, async := svc.seen(); len(tokens)+len(hints)+len(calls)+async != 0 {
		t.Errorf("service tetap dipanggil walau fitur mati: %v %v %v %d", tokens, hints, calls, async)
	}
	if rec := aktivitas.snapshot(); len(rec) != 0 {
		t.Errorf("aktivitas tercatat: %v", rec)
	}
}

// SignIn dengan body pun ikut 503 SEBELUM body dibaca - fitur mati bukan alasan
// untuk memvalidasi input.
func TestGoogleAuthSignIn503SebelumValidasiBody(t *testing.T) {
	svc := &gacGoogleService{enabled: false}
	h := NewGoogleAuthController(gacConfig(false), svc, nil)

	c, w := gacRequest(http.MethodPost, "/api/v1/auth/google", `{}`)
	h.SignIn(c)

	if w.Code != http.StatusServiceUnavailable {
		t.Errorf("status = %d, ingin 503 (bukan 422)", w.Code)
	}
}

// Config belum pernah dimuat (cfg nil) → sama-sama 503, bukan panic.
func TestGoogleAuthFlowEndpoints503SaatConfigNil(t *testing.T) {
	h := NewGoogleAuthController(nil, &gacGoogleService{enabled: true}, nil)
	for name, call := range map[string]func(*gin.Context){
		"SignIn":       h.SignIn,
		"AuthorizeURL": h.AuthorizeURL,
		"Callback":     h.Callback,
	} {
		c, w := gacRequest(http.MethodGet, "/api/v1/auth/google/callback?code=c&state=s", "")
		call(c)
		if w.Code != http.StatusServiceUnavailable {
			t.Errorf("%s: status = %d, ingin 503", name, w.Code)
		}
	}
}

// ─── POST /auth/google ───────────────────────────────────────────────────────

func TestGoogleAuthSignInMengirimBentukSamaDenganLoginBiasa(t *testing.T) {
	const idToken = "eyJhbGciOiJSUzI1NiJ9.bentuk-token-dari-sdk"

	svc := &gacGoogleService{enabled: true, signInResult: gacResult(true)}
	aktivitas := &gacActivity{}
	h := NewGoogleAuthController(gacConfig(true), svc, aktivitas)

	c, w := gacRequest(http.MethodPost, "/api/v1/auth/google", `{"id_token":"`+idToken+`"}`)
	h.SignIn(c)

	if w.Code != http.StatusOK {
		t.Fatalf("status = %d, ingin 200: %s", w.Code, w.Body.String())
	}
	env := gacDecode(t, w)
	if !env.Success {
		t.Error("success = false")
	}
	if env.Data["access_token"] != "AKSES-DARI-GOOGLE" || env.Data["refresh_token"] != "REFRESH-DARI-GOOGLE" {
		t.Errorf("token pair tidak diteruskan: %v", env.Data)
	}
	if env.Data["new_account"] != true {
		t.Errorf("new_account = %v, ingin true", env.Data["new_account"])
	}
	user, ok := env.Data["user"].(map[string]any)
	if !ok {
		t.Fatalf("user tidak ada/berbentuk lain: %#v", env.Data["user"])
	}
	if user["id"] != float64(42) || user["email"] != "pembaca@altverse.test" || user["role"] != "reader" {
		t.Errorf("user = %v", user)
	}
	// Hash kata sandi tidak pernah keluar (models.User memakai json:"-").
	if strings.Contains(w.Body.String(), "password") {
		t.Error("field password muncul di respons login Google")
	}
	// id_token tidak boleh diecho: siapa pun yang membaca log/inspeksi klien tidak
	// boleh ikut memegang bukti identitas Google korban.
	if strings.Contains(w.Body.String(), idToken) {
		t.Error("id_token diecho kembali ke klien")
	}

	// Service menerima token apa adanya.
	if tokens, _, _, _ := svc.seen(); len(tokens) != 1 || tokens[0] != idToken {
		t.Errorf("token yang dikirim ke service = %q", tokens)
	}

	// Paritas gamifikasi: login Google mencatat aktivitas "login" seperti /auth/login.
	if rec := aktivitas.snapshot(); len(rec) != 1 || rec[0].userID != 42 || rec[0].activity != "login" {
		t.Errorf("aktivitas = %v, ingin satu Record(42, \"login\")", rec)
	}
}

func TestGoogleAuthSignInWajibkanIDToken(t *testing.T) {
	svc := &gacGoogleService{enabled: true, signInResult: gacResult(false)}
	aktivitas := &gacActivity{}
	h := NewGoogleAuthController(gacConfig(true), svc, aktivitas)

	for name, body := range map[string]string{
		"tanpa body":   ``,
		"objek kosong": `{}`,
		"null":         `{"id_token":null}`,
		"spasi saja":   `{"id_token":"   "}`,
		"bukan json":   `<html>`,
		"tipe salah":   `{"id_token":123}`,
	} {
		c, w := gacRequest(http.MethodPost, "/api/v1/auth/google", body)
		h.SignIn(c)
		if w.Code != http.StatusUnprocessableEntity {
			t.Errorf("%s: status = %d, ingin 422: %s", name, w.Code, w.Body.String())
		}
	}

	// Tidak ada satu pun yang boleh lolos ke service (dan tidak ada XP).
	if tokens, _, _, _ := svc.seen(); len(tokens) != 0 {
		t.Errorf("service dipanggil untuk input kosong: %v", tokens)
	}
	if rec := aktivitas.snapshot(); len(rec) != 0 {
		t.Errorf("aktivitas tercatat untuk login yang tidak sah: %v", rec)
	}
}

func TestGoogleAuthSignInMemetakanErrorService(t *testing.T) {
	// Kasus (c): 403 bersentinel → status dan pesan sampai ke klien apa adanya.
	credentialErr := &errorhandler.AppError{
		Code:    http.StatusForbidden,
		Message: "Email Google ini sudah dipakai akun dengan kata sandi.",
		Err:     services.ErrEmailOwnedByCredential,
	}

	for name, tc := range map[string]struct {
		err    error
		result *services.GoogleLoginResult
		want   int
	}{
		"email butuh kata sandi":  {err: credentialErr, want: http.StatusForbidden},
		"token ditolak":           {err: errorhandler.NewUnauthorized("Token Google tidak valid."), want: http.StatusUnauthorized},
		"kunci google mati":       {err: errorhandler.NewServiceUnavailable("Layanan Google sedang tidak dapat dijangkau."), want: http.StatusServiceUnavailable},
		"hasil kosong":            {want: http.StatusInternalServerError},
		"user hilang dari hasil":  {result: &services.GoogleLoginResult{Pair: &services.TokenPair{}}, want: http.StatusInternalServerError},
		"token hilang dari hasil": {result: &services.GoogleLoginResult{User: gacUser()}, want: http.StatusInternalServerError},
	} {
		svc := &gacGoogleService{enabled: true, signInResult: tc.result, signInErr: tc.err}
		aktivitas := &gacActivity{}
		h := NewGoogleAuthController(gacConfig(true), svc, aktivitas)

		c, w := gacRequest(http.MethodPost, "/api/v1/auth/google", `{"id_token":"token"}`)
		h.SignIn(c)

		if w.Code != tc.want {
			t.Errorf("%s: status = %d, ingin %d: %s", name, w.Code, tc.want, w.Body.String())
		}
		// Gagal = tidak ada XP login, apa pun sebabnya.
		if rec := aktivitas.snapshot(); len(rec) != 0 {
			t.Errorf("%s: aktivitas tercatat walau login gagal: %v", name, rec)
		}
	}

	// Pesan kegagalan tidak pernah membawa token Google.
	svc := &gacGoogleService{enabled: true, signInErr: errorhandler.NewUnauthorized("Token Google tidak valid.")}
	h := NewGoogleAuthController(gacConfig(true), svc, nil)
	c, w := gacRequest(http.MethodPost, "/api/v1/auth/google", `{"id_token":"TOKEN-JANGAN-DI-ECHO"}`)
	h.SignIn(c)
	if strings.Contains(w.Body.String(), "TOKEN-JANGAN-DI-ECHO") {
		t.Error("id_token muncul di body error")
	}
}

// ─── GET /auth/google/url ────────────────────────────────────────────────────

func TestGoogleAuthAuthorizeURLMengembalikanURLDanState(t *testing.T) {
	cfg := gacConfig(true)
	beginURL := "https://accounts.google.com/o/oauth2/v2/auth?client_id=x&state=state-abc&nonce=nonce-abc"
	svc := &gacGoogleService{enabled: true, beginURL: beginURL, beginState: "state-abc"}
	h := NewGoogleAuthController(cfg, svc, &gacActivity{})

	c, w := gacRequest(http.MethodGet, "/api/v1/auth/google/url?login_hint=pembaca%40altverse.test", "")
	h.AuthorizeURL(c)

	if w.Code != http.StatusOK {
		t.Fatalf("status = %d: %s", w.Code, w.Body.String())
	}
	env := gacDecode(t, w)
	if env.Data["url"] != beginURL {
		t.Errorf("url = %v", env.Data["url"])
	}
	if env.Data["state"] != "state-abc" {
		t.Errorf("state = %v, ingin state-abc", env.Data["state"])
	}
	if _, hints, _, _ := svc.seen(); len(hints) != 1 || hints[0] != "pembaca@altverse.test" {
		t.Errorf("login_hint = %q", hints)
	}

	// Query kosong → hint kosong diteruskan (bukan error, bukan nilai karangan).
	c2, w2 := gacRequest(http.MethodGet, "/api/v1/auth/google/url", "")
	h.AuthorizeURL(c2)
	if w2.Code != http.StatusOK {
		t.Errorf("tanpa login_hint: status = %d", w2.Code)
	}
	if _, hints, _, _ := svc.seen(); len(hints) != 2 || hints[1] != "" {
		t.Errorf("login_hint kosong diteruskan sebagai %q", hints)
	}

	// Spasi di sekitar hint dibuang sebelum masuk URL Google.
	c3, w3 := gacRequest(http.MethodGet, "/api/v1/auth/google/url?login_hint=%20a%40b.test%20", "")
	h.AuthorizeURL(c3)
	if w3.Code != http.StatusOK {
		t.Errorf("hint berspasi: status = %d", w3.Code)
	}
	if _, hints, _, _ := svc.seen(); len(hints) != 3 || hints[2] != "a@b.test" {
		t.Errorf("login_hint berspasi = %q, ingin [\"a@b.test\"]", hints)
	}

	// Error service dipetakan lewat HandleErr.
	svcErr := &gacGoogleService{enabled: true, beginErr: errorhandler.NewInternalError("Gagal menyiapkan URL login Google.")}
	hErr := NewGoogleAuthController(cfg, svcErr, nil)
	c4, w4 := gacRequest(http.MethodGet, "/api/v1/auth/google/url", "")
	hErr.AuthorizeURL(c4)
	if w4.Code != http.StatusInternalServerError {
		t.Errorf("status = %d, ingin 500", w4.Code)
	}
}

// ─── GET /auth/google/callback ───────────────────────────────────────────────

func TestGoogleAuthCallbackMengarahkanDenganTokenDiFragment(t *testing.T) {
	cfg := gacConfig(true)
	svc := &gacGoogleService{enabled: true, completeResult: gacResult(true)}
	aktivitas := &gacActivity{}
	h := NewGoogleAuthController(cfg, svc, aktivitas)

	c, w := gacRequest(http.MethodGet, "/api/v1/auth/google/callback?code=KODE-123&state=STATE-123", "")
	h.Callback(c)

	if w.Code != http.StatusFound {
		t.Fatalf("status = %d, ingin 302: %s", w.Code, w.Body.String())
	}
	location := w.Header().Get("Location")
	if location == "" {
		t.Fatal("header Location kosong")
	}

	parsed, err := url.Parse(location)
	if err != nil {
		t.Fatalf("Location tidak bisa diurai: %q", location)
	}
	// Token hanya di fragment: query string ikut tercatat di access log server dan
	// dikirim ulang ke host yang sama oleh browser.
	if parsed.RawQuery != "" {
		t.Errorf("query string terisi: %q", parsed.RawQuery)
	}
	fragment := gacFragment(t, w)
	if fragment.Get("access_token") != "AKSES-DARI-GOOGLE" {
		t.Errorf("access_token = %q", fragment.Get("access_token"))
	}
	if fragment.Get("refresh_token") != "REFRESH-DARI-GOOGLE" {
		t.Errorf("refresh_token = %q", fragment.Get("refresh_token"))
	}
	if fragment.Get("token_type") != "Bearer" {
		t.Errorf("token_type = %q", fragment.Get("token_type"))
	}
	if fragment.Get("new_account") != "1" {
		t.Errorf("new_account = %q, ingin 1", fragment.Get("new_account"))
	}
	if base := parsed.Scheme + "://" + parsed.Host + parsed.Path; base != cfg.GoogleAppReturnURL() {
		t.Errorf("tujuan redirect = %q, ingin %q", base, cfg.GoogleAppReturnURL())
	}

	// code & state diteruskan apa adanya ke service.
	if _, _, calls, _ := svc.seen(); len(calls) != 1 || calls[0].code != "KODE-123" || calls[0].state != "STATE-123" {
		t.Errorf("CompleteAuthorization dipanggil %+v", calls)
	}
	if rec := aktivitas.snapshot(); len(rec) != 1 || rec[0].activity != "login" {
		t.Errorf("aktivitas = %v", rec)
	}
}

// Akun yang sudah lama punya tautan tidak ditandai sebagai akun baru.
func TestGoogleAuthCallbackTanpaFlagAkunBaru(t *testing.T) {
	svc := &gacGoogleService{enabled: true, completeResult: gacResult(false)}
	h := NewGoogleAuthController(gacConfig(true), svc, &gacActivity{})

	c, w := gacRequest(http.MethodGet, "/api/v1/auth/google/callback?code=c&state=s", "")
	h.Callback(c)

	if values := gacFragment(t, w); values.Has("new_account") {
		t.Errorf("new_account ikut terkirim: %q", values.Get("new_account"))
	}
}

// GOOGLE_RETURN_URL dipakai sebagai tujuan, termasuk deep link aplikasi.
func TestGoogleAuthCallbackMenghormatiReturnURLKustom(t *testing.T) {
	cfg := gacConfig(true)
	cfg.GoogleReturnURL = "https://app.altverse.test/auth/callback/"
	svc := &gacGoogleService{enabled: true, completeResult: gacResult(false)}
	h := NewGoogleAuthController(cfg, svc, nil)

	c, w := gacRequest(http.MethodGet, "/api/v1/auth/google/callback?code=c&state=s", "")
	h.Callback(c)

	target := w.Header().Get("Location")
	if !strings.HasPrefix(target, "https://app.altverse.test/auth/callback#") {
		t.Errorf("Location = %q, ingin awalan return URL (slash penutup dibuang)", target)
	}
}

// Setiap kegagalan punya kode stabil yang dibaca aplikasi untuk memilih pesan.
func TestGoogleAuthCallbackMemetakanKegagalanKeKodeFragment(t *testing.T) {
	cases := []struct {
		name string
		err  error
		want string
	}{
		{
			name: "email butuh kata sandi",
			err: &errorhandler.AppError{
				Code:    http.StatusForbidden,
				Message: "Email Google ini sudah dipakai akun dengan kata sandi.",
				Err:     services.ErrEmailOwnedByCredential,
			},
			want: "email_requires_password",
		},
		{"state ditolak", errorhandler.NewForbidden("Permintaan login Google tidak dikenali."), "state_invalid"},
		{"token ditolak", errorhandler.NewUnauthorized("Token Google tidak valid."), "invalid_google_token"},
		{"google mati", errorhandler.NewServiceUnavailable("Layanan Google sedang tidak dapat dijangkau."), "google_unavailable"},
		{"code hilang", errorhandler.NewBadRequest("Kode autorisasi Google tidak diterima."), "missing_code"},
		{"kesalahan tak dikenal", errors.New("driver: koneksi database putus"), "google_login_failed"},
		{"error terbungkus", fmt.Errorf("sisi dalam: %w", errors.New("rahasia internal")), "google_login_failed"},
	}

	for _, tc := range cases {
		svc := &gacGoogleService{enabled: true, completeErr: tc.err}
		aktivitas := &gacActivity{}
		h := NewGoogleAuthController(gacConfig(true), svc, aktivitas)

		c, w := gacRequest(http.MethodGet, "/api/v1/auth/google/callback?code=&state=", "")
		h.Callback(c)

		if w.Code != http.StatusFound {
			t.Errorf("%s: status = %d, ingin 302 (kegagalan pun dibawa lewat redirect)", tc.name, w.Code)
			continue
		}
		fragment := gacFragment(t, w)
		if got := fragment.Get("error"); got != tc.want {
			t.Errorf("%s: error = %q, ingin %q", tc.name, got, tc.want)
		}
		if fragment.Get("error_description") == "" {
			t.Errorf("%s: error_description kosong", tc.name)
		}
		// Teks error yang bukan AppError tidak boleh ikut dibawa ke URL.
		location := w.Header().Get("Location")
		for _, bocor := range []string{"database", "rahasia internal"} {
			if strings.Contains(location, bocor) {
				t.Errorf("%s: teks internal %q bocor ke redirect: %q", tc.name, bocor, location)
			}
		}
		if rec := aktivitas.snapshot(); len(rec) != 0 {
			t.Errorf("%s: XP login tercatat walau gagal: %v", tc.name, rec)
		}
	}
}

// Hasil cacat (pair tanpa user) tidak boleh menerbitkan redirect yang berpura-pura
// sukses: tetap diarahkan, tapi tanpa access_token dan tanpa XP.
func TestGoogleAuthCallbackHasilCacatTetapTerukur(t *testing.T) {
	svc := &gacGoogleService{enabled: true, completeResult: &services.GoogleLoginResult{}}
	aktivitas := &gacActivity{}
	h := NewGoogleAuthController(gacConfig(true), svc, aktivitas)

	c, w := gacRequest(http.MethodGet, "/api/v1/auth/google/callback?code=c&state=s", "")
	h.Callback(c)

	if w.Code != http.StatusFound {
		t.Fatalf("status = %d, ingin 302", w.Code)
	}
	if got := gacFragment(t, w).Get("access_token"); got != "" {
		t.Errorf("access_token = %q, ingin kosong", got)
	}
	if rec := aktivitas.snapshot(); len(rec) != 0 {
		t.Errorf("aktivitas tercatat untuk hasil cacat: %v", rec)
	}
}

// AppURL kosong → Location tetap valid (fallback "/"), bukan fragment telanjang
// yang ditolak browser.
func TestGoogleAuthCallbackFallbackSaatAppURLKosong(t *testing.T) {
	svc := &gacGoogleService{enabled: true, completeResult: gacResult(false)}
	// Fitur harus tetap hidup (client id ada) supaya yang diuji benar-benar
	// fallback tujuan redirect, bukan gerbang enabled().
	cfg := gacConfig(true)
	cfg.AppURL = ""
	cfg.GoogleReturnURL = ""
	h := NewGoogleAuthController(cfg, svc, &gacActivity{})

	c, w := gacRequest(http.MethodGet, "/api/v1/auth/google/callback?code=c&state=s", "")
	h.Callback(c)

	if w.Code != http.StatusFound {
		t.Fatalf("status = %d", w.Code)
	}
	if target := w.Header().Get("Location"); !strings.HasPrefix(target, "/#") {
		t.Errorf("Location = %q, ingin diawali \"/#\"", target)
	}
}

// ─── potongan kecil: rakitan & pemetaan pesan ────────────────────────────────

func TestNewGoogleAuthControllerMenyimpanDependensi(t *testing.T) {
	cfg := gacConfig(true)
	svc := &gacGoogleService{enabled: true}
	aktivitas := &gacActivity{}
	h := NewGoogleAuthController(cfg, svc, aktivitas)

	if h.cfg != cfg || h.google != svc || h.activitySvc != aktivitas {
		t.Fatal("controller tidak merangkai dependensinya")
	}
	// enabled() menuntut config lengkap DAN service siap.
	if !h.enabled() {
		t.Error("enabled() false padahal config lengkap dan service siap")
	}
	if NewGoogleAuthController(cfg, nil, nil).enabled() {
		t.Error("enabled() true tanpa service")
	}
	if NewGoogleAuthController(&config.Config{}, svc, aktivitas).enabled() {
		t.Error("enabled() true tanpa client id")
	}
}

// Kode error di fragment adalah kontrak ke aplikasi: satu berubah tanpa pasangan
// di sisi klien berarti pesan yang tampil salah.
func TestFailureHintMenutupSemuaKodeYangDijanjikan(t *testing.T) {
	untuk := map[string]error{
		"email_requires_password": &errorhandler.AppError{Code: 403, Message: "x", Err: services.ErrEmailOwnedByCredential},
		"state_invalid":           errorhandler.NewForbidden("x"),
		"invalid_google_token":    errorhandler.NewUnauthorized("x"),
		"google_unavailable":      errorhandler.NewServiceUnavailable("x"),
		"missing_code":            errorhandler.NewBadRequest("x"),
		"google_login_failed":     errors.New("x"),
	}
	for want, err := range untuk {
		if got, _ := failureHint(err); got != want {
			t.Errorf("failureHint(%v) = %q, ingin %q", err, got, want)
		}
	}

	// AppError 403 BIASA (tanpa sentinel) tetap state_invalid.
	if got, _ := failureHint(&errorhandler.AppError{Code: 403, Message: "x"}); got != "state_invalid" {
		t.Errorf("403 tanpa sentinel = %q, ingin state_invalid", got)
	}

	// messageOf: nil → pesan umum; AppError → pesannya; error asing → pesan umum.
	if msg := messageOf(nil); msg == "" {
		t.Error("messageOf(nil) kosong")
	}
	if msg := messageOf(errors.New("rahasia internal")); msg != "Login Google gagal." {
		t.Errorf("messageOf(error asing) = %q, ingin pesan umum", msg)
	}
	if msg := messageOf(&errorhandler.AppError{Code: 400}); msg == "" {
		t.Error("messageOf(AppError tanpa Message) kosong")
	}
	const pesan = "Kode autorisasi Google tidak diterima."
	if msg := messageOf(errorhandler.NewBadRequest(pesan)); msg != pesan {
		t.Errorf("messageOf(AppError) = %q, ingin %q", msg, pesan)
	}
}

// ─── capability config: id_token vs alur code ────────────────────────────────

// Login mobile (SDK native) dan web GIS memakai id_token dan TIDAK membutuhkan
// GOOGLE_CLIENT_SECRET. Secret hanya untuk alur authorization-code lama. Maka
// `enabled` tidak boleh ikut mati saat secret kosong.
func TestGoogleAuthConfigTanpaSecretTetapEnabledUntukIDToken(t *testing.T) {
	cfg := gacConfig(true)
	cfg.GoogleClientSecret = ""
	h := NewGoogleAuthController(cfg, &gacGoogleService{enabled: true}, &gacActivity{})

	c, w := gacRequest(http.MethodGet, "/auth/google/config", "")
	h.Config(c)
	if w.Code != http.StatusOK {
		t.Fatalf("status = %d, ingin 200", w.Code)
	}
	env := gacDecode(t, w)
	if env.Data["enabled"] != true {
		t.Errorf("enabled = %v, ingin true tanpa secret (alur id_token tidak butuh secret)", env.Data["enabled"])
	}
	if env.Data["web_enabled"] != true {
		t.Errorf("web_enabled = %v, ingin true (client id web terisi)", env.Data["web_enabled"])
	}
	if env.Data["oauth_enabled"] != false {
		t.Errorf("oauth_enabled = %v, ingin false tanpa secret", env.Data["oauth_enabled"])
	}

	// Dan jalur SignIn benar-benar hidup tanpa secret.
	svc := &gacGoogleService{enabled: true, signInResult: gacResult(true)}
	h2 := NewGoogleAuthController(cfg, svc, &gacActivity{})
	c2, w2 := gacRequest(http.MethodPost, "/auth/google", `{"id_token":"token-google-tiruan"}`)
	h2.SignIn(c2)
	if w2.Code != http.StatusOK {
		t.Fatalf("SignIn tanpa secret: status = %d, ingin 200 (body: %s)", w2.Code, w2.Body.String())
	}
}

// GIS web hanya bisa initialize dengan client id WEB. Bila hanya client id
// Android/iOS yang terisi, mobile boleh hidup tapi web harus mati.
func TestGoogleAuthConfigWebEnabledMenuntutClientIDWeb(t *testing.T) {
	cfg := &config.Config{AppURL: "https://altverse.test", GoogleAndroidClientID: gacAndroidID}
	h := NewGoogleAuthController(cfg, &gacGoogleService{enabled: true}, &gacActivity{})

	c, w := gacRequest(http.MethodGet, "/auth/google/config", "")
	h.Config(c)
	env := gacDecode(t, w)
	if env.Data["enabled"] != true {
		t.Errorf("enabled = %v, ingin true untuk mobile", env.Data["enabled"])
	}
	if env.Data["web_enabled"] != false {
		t.Errorf("web_enabled = %v, ingin false tanpa client id web", env.Data["web_enabled"])
	}
	if env.Data["oauth_enabled"] != false {
		t.Errorf("oauth_enabled = %v, ingin false", env.Data["oauth_enabled"])
	}
	if env.Data["android_client_id"] != gacAndroidID {
		t.Errorf("android_client_id = %v, ingin %q", env.Data["android_client_id"], gacAndroidID)
	}
}

// oauth_enabled hanya untuk alur code lama: butuh client id web + secret +
// callback URL. Bila salah satu kosong, nilainya false.
func TestGoogleAuthConfigOAuthEnabledMenuntutSecretDanCallback(t *testing.T) {
	penuh := gacConfig(true)
	h := NewGoogleAuthController(penuh, &gacGoogleService{enabled: true}, &gacActivity{})
	c, w := gacRequest(http.MethodGet, "/auth/google/config", "")
	h.Config(c)
	if env := gacDecode(t, w); env.Data["oauth_enabled"] != true {
		t.Errorf("oauth_enabled = %v, ingin true saat lengkap", env.Data["oauth_enabled"])
	}

	tanpaCallback := gacConfig(true)
	tanpaCallback.AppURL = ""
	tanpaCallback.GoogleRedirectURI = ""
	h2 := NewGoogleAuthController(tanpaCallback, &gacGoogleService{enabled: true}, &gacActivity{})
	c2, w2 := gacRequest(http.MethodGet, "/auth/google/config", "")
	h2.Config(c2)
	if env := gacDecode(t, w2); env.Data["oauth_enabled"] != false {
		t.Errorf("oauth_enabled = %v, ingin false tanpa callback URL", env.Data["oauth_enabled"])
	}
}

func TestGoogleAuthStatusAndLinkEndpoints(t *testing.T) {
	svc := &gacGoogleService{
		enabled:          true,
		linkStatusResult: &services.GoogleLinkStatus{Linked: true, Email: "pembaca@gmail.com"},
		linkResult:       &services.GoogleLinkStatus{Linked: true, Email: "pembaca@gmail.com"},
	}
	h := NewGoogleAuthController(gacConfig(true), svc, nil)

	cStatus, wStatus := gacRequest(http.MethodGet, "/api/v1/auth/google/status", "")
	cStatus.Set("user_id", uint(42))
	h.Status(cStatus)
	if wStatus.Code != http.StatusOK {
		t.Fatalf("status = %d, ingin 200 (%s)", wStatus.Code, wStatus.Body.String())
	}
	envStatus := gacDecode(t, wStatus)
	if envStatus.Data["linked"] != true || envStatus.Data["email"] != "pembaca@gmail.com" {
		t.Fatalf("status payload = %+v", envStatus.Data)
	}

	cLink, wLink := gacRequest(http.MethodPost, "/api/v1/auth/google/link", `{"id_token":"google-link-token"}`)
	cLink.Set("user_id", uint(42))
	h.Link(cLink)
	if wLink.Code != http.StatusOK {
		t.Fatalf("link = %d, ingin 200 (%s)", wLink.Code, wLink.Body.String())
	}
	if len(svc.linkCalls) != 1 || svc.linkCalls[0].userID != 42 || svc.linkCalls[0].token != "google-link-token" {
		t.Fatalf("linkCalls = %+v", svc.linkCalls)
	}
}
