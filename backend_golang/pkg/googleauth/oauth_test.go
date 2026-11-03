package googleauth

import (
	"context"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"sync"
	"testing"
	"time"
)

// ─── alat bantu uji alur OAuth ───────────────────────────────────────────────
//
// Semua HTTP-nya httptest.Server: tidak ada permintaan keluar, dan token/rahasia
// yang dipakai berupa penanda unik supaya bisa diperiksa "tidak ikut terbocor".

const (
	testClientID     = "web-client.apps.googleusercontent.com"
	testClientSecret = "RAHASIA-CLIENT-SECRET-JANGAN-BOCOR"
	testRedirectURI  = "https://altverse.test/api/v1/auth/google/callback"
)

// catatPermintaan menyimpan permintaan terakhir ke endpoint token.
type catatPermintaan struct {
	mu       sync.Mutex
	form     url.Values
	header   http.Header
	bodySeen string
	hits     int
}

func (c *catatPermintaan) tangkap(w http.ResponseWriter, r *http.Request, status int, payload string) {
	raw, _ := io.ReadAll(r.Body)

	// Body sudah dibaca di sini, jadi r.ParseForm() tidak akan melihat apa pun:
	// form diurai manual dari byte mentah yang memang diterima server.
	form, err := url.ParseQuery(string(raw))
	if err != nil {
		form = url.Values{}
	}

	c.mu.Lock()
	c.hits++
	c.bodySeen = string(raw)
	c.form = form
	c.header = r.Header.Clone()
	c.mu.Unlock()

	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_, _ = io.WriteString(w, payload)
}

func (c *catatPermintaan) snapshot() (url.Values, int, string) {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.form, c.hits, c.bodySeen
}

// endpointMati mengembalikan URL yang pasti menolak koneksi: server-nya sudah
// ditutup. Dipakai untuk menguji jalur "Google tidak dapat dijangkau" tanpa
// menunggu timeout nyata.
func endpointMati(t *testing.T) string {
	t.Helper()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusOK)
	}))
	url := srv.URL
	srv.Close()
	return url
}

// klienToken membuat OAuthClient yang menunjuk httptest.Server token.
func klienToken(t *testing.T, status int, payload string) (*OAuthClient, *catatPermintaan, *httptest.Server) {
	t.Helper()
	rec := &catatPermintaan{}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		rec.tangkap(w, r, status, payload)
	}))
	t.Cleanup(srv.Close)

	client, err := NewOAuthClient(OAuthConfig{
		ClientID:     testClientID,
		ClientSecret: testClientSecret,
		RedirectURI:  testRedirectURI,
		TokenURL:     srv.URL,
		HTTPClient:   srv.Client(),
	})
	if err != nil {
		t.Fatalf("NewOAuthClient: %v", err)
	}
	return client, rec, srv
}

// ─── konfigurasi ─────────────────────────────────────────────────────────────

func TestOAuthConfigEnabledAndDefaults(t *testing.T) {
	if (OAuthConfig{}).Enabled() {
		t.Error("OAuthConfig kosong tidak boleh Enabled")
	}
	// client id saja belum cukup: tanpa redirect_uri penukaran code mustahil.
	if (OAuthConfig{ClientID: testClientID}).Enabled() {
		t.Error("client id tanpa redirect_uri tidak boleh Enabled")
	}
	if (OAuthConfig{RedirectURI: testRedirectURI}).Enabled() {
		t.Error("redirect_uri tanpa client id tidak boleh Enabled")
	}
	if !(OAuthConfig{ClientID: " x ", RedirectURI: " y "}).Enabled() {
		t.Error("nilai berspasi seharusnya dianggap terisi")
	}

	cfg := OAuthConfig{}
	if got := cfg.authorizationURL(); got != DefaultAuthorizationURL {
		t.Errorf("authorizationURL = %q, ingin %q", got, DefaultAuthorizationURL)
	}
	if got := cfg.tokenURL(); got != DefaultTokenURL {
		t.Errorf("tokenURL = %q, ingin %q", got, DefaultTokenURL)
	}
	if got := strings.Join(cfg.scopes(), " "); got != "openid email profile" {
		t.Errorf("scopes default = %q", got)
	}
	if cfg.httpClient() == nil {
		t.Error("httpClient default tidak dibuat")
	}
	if cfg.nowTime().IsZero() {
		t.Error("nowTime default harus berisi jam")
	}

	// Nilai yang diisi menghormati trimming, dan scope kustom tidak ditimpa default.
	kustom := OAuthConfig{
		AuthorizationURL: " https://accounts.google.com/kustom ",
		TokenURL:         " https://oauth2.googleapis.test/kustom ",
		Scopes:           []string{"openid", " email ", "", "offline_access"},
	}
	if got := kustom.authorizationURL(); got != "https://accounts.google.com/kustom" {
		t.Errorf("authorizationURL kustom = %q", got)
	}
	if got := kustom.tokenURL(); got != "https://oauth2.googleapis.test/kustom" {
		t.Errorf("tokenURL kustom = %q", got)
	}
	if got := strings.Join(kustom.scopes(), " "); got != "openid email offline_access" {
		t.Errorf("scopes kustom = %q (spasi/kosong harus dibuang)", got)
	}
}

func TestNewOAuthClientRejectsUnconfigured(t *testing.T) {
	if _, err := NewOAuthClient(OAuthConfig{}); !errors.Is(err, ErrNotConfigured) {
		t.Fatalf("klien tanpa kredensial seharusnya ErrNotConfigured, dapat: %v", err)
	}

	var nilClient *OAuthClient
	if nilClient.Enabled() {
		t.Error("klien nil seharusnya tidak Enabled")
	}
	if nilClient.States() != nil {
		t.Error("States() klien nil harus nil")
	}
	if _, err := nilClient.AuthorizationURL(AuthorizationParams{}); !errors.Is(err, ErrNotConfigured) {
		t.Errorf("AuthorizationURL klien nil harus ErrNotConfigured, dapat: %v", err)
	}
	if _, err := nilClient.ExchangeCode(context.Background(), "code", ""); !errors.Is(err, ErrNotConfigured) {
		t.Errorf("ExchangeCode klien nil harus ErrNotConfigured, dapat: %v", err)
	}
}

// TestNewOAuthClientRequiresSecret mengunci aturan "client id + redirect saja
// belum cukup untuk alur web": tanpa client_secret penukaran code pasti ditolak
// Google (invalid_client), jadi klien harus menolak dibuat sejak awal. Enabled()
// sengaja tetap hanya memeriksa id + redirect karena ia juga dipakai memeriksa
// konfigurasi yang belum tentu menjalankan alur web.
func TestNewOAuthClientRequiresSecret(t *testing.T) {
	if _, err := NewOAuthClient(OAuthConfig{
		ClientID:    testClientID,
		RedirectURI: testRedirectURI,
	}); !errors.Is(err, ErrNotConfigured) {
		t.Fatalf("tanpa client_secret harus ErrNotConfigured, dapat: %v", err)
	}
	if _, err := NewOAuthClient(OAuthConfig{
		ClientID:     testClientID,
		ClientSecret: "   ",
		RedirectURI:  testRedirectURI,
	}); !errors.Is(err, ErrNotConfigured) {
		t.Fatalf("client_secret berisi spasi harus dianggap kosong, dapat: %v", err)
	}
}

// ─── URL authorize ───────────────────────────────────────────────────────────

// URL consent harus membawa SEMUanya parameter alur code: satu yang hilang membuat
// Google menolak menukar code di akhir alur, dan kegagalan itu baru terlihat di
// produksi kalau tidak diuji di sini.
func TestAuthorizationURLContainsRequiredParams(t *testing.T) {
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	client, err := NewOAuthClient(OAuthConfig{
		ClientID:     testClientID,
		ClientSecret: testClientSecret,
		RedirectURI:  testRedirectURI,
		StateTTL:     time.Minute,
		Now:          clock.Now,
	})
	if err != nil {
		t.Fatalf("NewOAuthClient: %v", err)
	}

	const (
		stateValue = "state-yang-kita-pilih"
		nonceValue = "nonce-yang-kita-pilih"
	)
	target, err := client.AuthorizationURL(AuthorizationParams{
		State:     stateValue,
		Nonce:     nonceValue,
		LoginHint: "pembaca@altverse.test",
		Prompt:    "select_account",
	})
	if err != nil {
		t.Fatalf("AuthorizationURL: %v", err)
	}

	parsed, err := url.Parse(target)
	if err != nil {
		t.Fatalf("URL hasil tidak bisa diurai: %v", err)
	}
	if base := parsed.Scheme + "://" + parsed.Host + parsed.Path; base != DefaultAuthorizationURL {
		t.Errorf("endpoint authorize = %q, ingin %q", base, DefaultAuthorizationURL)
	}

	q := parsed.Query()
	wajib := map[string]string{
		"client_id":              testClientID,
		"redirect_uri":           testRedirectURI,
		"response_type":          "code",
		"scope":                  "openid email profile",
		"state":                  stateValue,
		"nonce":                  nonceValue,
		"access_type":            "offline",
		"include_granted_scopes": "true",
		"login_hint":             "pembaca@altverse.test",
		"prompt":                 "select_account",
	}
	for key, want := range wajib {
		if got := q.Get(key); got != want {
			t.Errorf("parameter %s = %q, ingin %q", key, got, want)
		}
	}

	// Rahasia klien TIDAK boleh masuk URL: query authorize dilihat browser,
	// extension, dan access log.
	if strings.Contains(target, testClientSecret) {
		t.Error("client secret bocor ke URL authorize")
	}

	// access_type=offline hanya berarti bila consent diminta ulang; tanpa prompt,
	// Google tidak mengirim refresh token pada consent kedua. Parameter keduanya
	// diuji terpisah supaya perubahan salah satunya ketahuan.
	bare := mustQuery(t, client, AuthorizationParams{State: "s2", Nonce: "n2"})
	if bare.Get("access_type") != "offline" {
		t.Errorf("access_type = %q, ingin offline", bare.Get("access_type"))
	}
	if bare.Get("prompt") != "" {
		t.Errorf("prompt tidak diminta tapi terkirim: %q", bare.Get("prompt"))
	}
	if bare.Get("login_hint") != "" {
		t.Errorf("login_hint tidak diminta tapi terkirim: %q", bare.Get("login_hint"))
	}
}

func mustQuery(t *testing.T, client *OAuthClient, p AuthorizationParams) url.Values {
	t.Helper()
	target, err := client.AuthorizationURL(p)
	if err != nil {
		t.Fatalf("AuthorizationURL: %v", err)
	}
	parsed, err := url.Parse(target)
	if err != nil {
		t.Fatalf("parse URL: %v", err)
	}
	return parsed.Query()
}

// Extra dipakai keadaan khusus (mis. hd untuk Workspace). Kunci kosong/nilai kosong
// dibuang supaya tidak ada parameter hampa yang membuat Google curiga.
func TestAuthorizationURLExtraParams(t *testing.T) {
	client, err := NewOAuthClient(OAuthConfig{
		ClientID: testClientID, ClientSecret: testClientSecret, RedirectURI: testRedirectURI,
	})
	if err != nil {
		t.Fatalf("NewOAuthClient: %v", err)
	}
	q := mustQuery(t, client, AuthorizationParams{
		State: "s", Nonce: "n",
		Extra: map[string]string{"hd": "altverse.test", "": "buang", "kosong": ""},
	})
	if q.Get("hd") != "altverse.test" {
		t.Errorf("hd = %q", q.Get("hd"))
	}
	if _, ada := q[""]; ada {
		t.Error("kunci kosong ikut terkirim")
	}
	if _, ada := q["kosong"]; ada {
		t.Error("nilai kosong ikut terkirim")
	}
}

// Endpoint kustom yang sudah membawa query string tidak boleh dipakai dengan "?"
// kedua — kalau pemisahnya salah, seluruh parameter setelahnya dianggap satu nilai.
func TestAuthorizationURLKeepsExistingQueryString(t *testing.T) {
	client, err := NewOAuthClient(OAuthConfig{
		ClientID: testClientID, ClientSecret: testClientSecret, RedirectURI: testRedirectURI,
		AuthorizationURL: "https://accounts.google.com/o/oauth2/v2/auth?foo=bar",
	})
	if err != nil {
		t.Fatalf("NewOAuthClient: %v", err)
	}
	target, err := client.AuthorizationURL(AuthorizationParams{State: "s", Nonce: "n"})
	if err != nil {
		t.Fatalf("AuthorizationURL: %v", err)
	}
	if strings.Count(target, "?") != 1 {
		t.Errorf("URL punya dua pemisah query: %q", target)
	}
	q := func() url.Values {
		parsed, err := url.Parse(target)
		if err != nil {
			t.Fatalf("parse: %v", err)
		}
		return parsed.Query()
	}()
	if q.Get("foo") != "bar" || q.Get("state") != "s" {
		t.Errorf("query hilang/berubah: %q", q.Encode())
	}
}

// Tanpa state, klien menerbitkannya sendiri lewat StateStore DAN nonce yang sama
// harus tercatat untuk state itu; kalau tidak, callback tidak akan pernah bisa
// membuktikan id_token milik request ini.
func TestAuthorizationURLGeneratesStateAndNonce(t *testing.T) {
	client, err := NewOAuthClient(OAuthConfig{
		ClientID: testClientID, ClientSecret: testClientSecret, RedirectURI: testRedirectURI,
	})
	if err != nil {
		t.Fatalf("NewOAuthClient: %v", err)
	}

	q := mustQuery(t, client, AuthorizationParams{LoginHint: "  "})
	state := q.Get("state")
	nonce := q.Get("nonce")
	if state == "" || nonce == "" {
		t.Fatalf("state/nonce tidak diterbitkan: %q / %q", state, nonce)
	}
	if state == nonce {
		t.Error("state dan nonce mengembalikan nilai yang sama; keduanya harus acak terpisah")
	}
	if got := client.States().NonceOf(state); got != nonce {
		t.Errorf("nonce tercatat untuk state = %q, ingin %q", got, nonce)
	}
	if got := client.States().NonceOf("state-tak-dikenal"); got != "" {
		t.Errorf("state asing mengembalikan nonce %q, ingin kosong", got)
	}
	if client.States().Len() != 1 {
		t.Errorf("panjang state store = %d, ingin 1", client.States().Len())
	}

	// Nonce eksplisit dihormati (state tetap diterbitkan bila kosong).
	q = mustQuery(t, client, AuthorizationParams{Nonce: "nonce-manual"})
	if q.Get("nonce") != "nonce-manual" {
		t.Errorf("nonce manual = %q", q.Get("nonce"))
	}
	if q.Get("state") == "" {
		t.Error("state harus tetap diterbitkan walau nonce diisi manual")
	}
}

// ─── penukaran code ──────────────────────────────────────────────────────────

func TestExchangeCodeSendsFormAndParsesTokens(t *testing.T) {
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	rec := &catatPermintaan{}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		rec.tangkap(w, r, http.StatusOK, `{
			"access_token":"AKSES-123","token_type":"Bearer","expires_in":3600,
			"refresh_token":"REFRESH-456","id_token":"IDTOKEN-789","scope":"openid email"
		}`)
	}))
	defer srv.Close()

	client, err := NewOAuthClient(OAuthConfig{
		ClientID: testClientID, ClientSecret: testClientSecret, RedirectURI: testRedirectURI,
		TokenURL: srv.URL, HTTPClient: srv.Client(), Now: clock.Now,
	})
	if err != nil {
		t.Fatalf("NewOAuthClient: %v", err)
	}

	got, err := client.ExchangeCode(context.Background(), "KODE-AUTH-999", testRedirectURI)
	if err != nil {
		t.Fatalf("ExchangeCode gagal: %v", err)
	}
	if got.IDToken != "IDTOKEN-789" || got.AccessToken != "AKSES-123" || got.RefreshToken != "REFRESH-456" {
		t.Errorf("token tidak terpetakan dengan benar: %+v", got)
	}
	// ExpiresAt dihitung dari jam yang diinjeksikan, bukan time.Now, supaya bisa
	// dipastikan dan tidak bergantung pada mesin yang menjalankan test.
	if want := clock.Now().Add(time.Hour); !got.ExpiresAt.Equal(want) {
		t.Errorf("ExpiresAt = %v, ingin %v", got.ExpiresAt, want)
	}

	form, hits, body := rec.snapshot()
	if hits != 1 {
		t.Fatalf("endpoint token dipanggil %d kali, ingin 1", hits)
	}
	for key, want := range map[string]string{
		"code":       "KODE-AUTH-999",
		"client_id":  testClientID,
		"grant_type": "authorization_code",
	} {
		if got := form.Get(key); got != want {
			t.Errorf("form %s = %q, ingin %q", key, got, want)
		}
	}
	// redirect_uri harus identik dengan URL authorize; bila tidak, Google menolak.
	if form.Get("redirect_uri") != testRedirectURI {
		t.Errorf("form redirect_uri = %q", form.Get("redirect_uri"))
	}
	// Secret dikirim lewat form (bukan URL) — tetap harus ada, dan lewat POST.
	if form.Get("client_secret") != testClientSecret {
		t.Errorf("client_secret tidak ikut dikirim ke endpoint token")
	}
	if !strings.Contains(body, "client_secret=") {
		t.Error("body POST tidak memuat client_secret")
	}

	// RedirectURI kosong → jatuh ke nilai konfigurasi (bukan string kosong, yang
	// pasti ditolak Google).
	if _, err := client.ExchangeCode(context.Background(), "KODE-2", ""); err != nil {
		t.Fatalf("ExchangeCode tanpa redirect_uri eksplisit gagal: %v", err)
	}
	if form2, _, _ := rec.snapshot(); form2.Get("redirect_uri") != testRedirectURI {
		t.Errorf("fallback redirect_uri = %q", form2.Get("redirect_uri"))
	}
}

// Google membalas gagal dengan error_description yang bisa memuat potongan
// permintaan. Yang boleh keluar HANYA field `error`: error ini berakhir di log
// server, dan log tidak boleh berisi token/secret.
func TestExchangeCodeFailureLeaksNothingSecret(t *testing.T) {
	const idToken = "IDTOKEN-HARUS-TAK-KELUAR"
	payload := `{"error":"invalid_grant","error_description":"Token ` + idToken +
		` dan ` + testClientSecret + ` sudah dipakai"}`
	client, rec, _ := klienToken(t, http.StatusBadRequest, payload)

	_, err := client.ExchangeCode(context.Background(), "KODE-KEDALUWARSA", testRedirectURI)
	if err == nil {
		t.Fatal("respons 400 seharusnya error")
	}
	msg := err.Error()
	if !strings.Contains(msg, "invalid_grant") {
		t.Errorf("kode error Google hilang dari pesan: %q", msg)
	}
	for _, bocor := range []string{idToken, testClientSecret} {
		if strings.Contains(msg, bocor) {
			t.Errorf("rahasia %q bocor ke pesan error", bocor)
		}
	}
	// error_description juga tidak boleh terbawa lewat jalur lain (mis. field respons).
	if _, hits, _ := rec.snapshot(); hits != 1 {
		t.Errorf("endpoint token dipanggil %d kali, ingin 1", hits)
	}
}

// Body gagal yang bukan JSON (proxy/captive portal) tetap harus menghasilkan
// error terbaca, bukan panic atau pesan kosong.
func TestExchangeCodeFailureBodyBukanJSON(t *testing.T) {
	for name, payload := range map[string]string{
		"bukan json":       "<html>502 Bad Gateway</html>",
		"json tanpa error": `{"some":"thing"}`,
		"kosong":           "",
	} {
		client, _, _ := klienToken(t, http.StatusBadGateway, payload)
		_, err := client.ExchangeCode(context.Background(), "KODE", testRedirectURI)
		if err == nil {
			t.Errorf("%s: seharusnya error", name)
			continue
		}
		if strings.Contains(err.Error(), "<html>") || strings.Contains(err.Error(), "Bad Gateway") {
			t.Errorf("%s: body mentah ikut terbawa: %v", name, err)
		}
	}
}

// 200 tanpa id_token berarti tidak ada identitas yang bisa diverifikasi → tolak
// lebih dulu, jangan biarkan service menerima identity kosong.
func TestExchangeCodeRejectsResponseWithoutIDToken(t *testing.T) {
	client, _, _ := klienToken(t, http.StatusOK, `{"access_token":"AKSES","expires_in":3600}`)
	_, err := client.ExchangeCode(context.Background(), "KODE", testRedirectURI)
	if err == nil || !strings.Contains(err.Error(), "id_token") {
		t.Fatalf("respons tanpa id_token seharusnya ditolak, dapat: %v", err)
	}
}

func TestExchangeCodeRejectsEmptyCode(t *testing.T) {
	client, rec, _ := klienToken(t, http.StatusOK, `{"id_token":"X"}`)
	for _, code := range []string{"", "   "} {
		if _, err := client.ExchangeCode(context.Background(), code, testRedirectURI); err == nil {
			t.Errorf("code %q seharusnya ditolak", code)
		}
	}
	// Penolakan terjadi SEBELUM permintaan: endpoint token tidak boleh tersentuh,
	// karena code kosong pasti ditolak Google dan kita cuma membuang satu round-trip.
	if _, hits, _ := rec.snapshot(); hits != 0 {
		t.Errorf("endpoint token dipanggil %d kali untuk code kosong, ingin 0", hits)
	}
}

// Endpoint token tidak terjangkau (DNS/timeout) = kegagalan infrastruktur.
func TestExchangeCodeUnreachableEndpoint(t *testing.T) {
	client, err := NewOAuthClient(OAuthConfig{
		ClientID: testClientID, ClientSecret: testClientSecret, RedirectURI: testRedirectURI,
		TokenURL: endpointMati(t),
	})
	if err != nil {
		t.Fatalf("NewOAuthClient: %v", err)
	}

	_, err = client.ExchangeCode(context.Background(), "KODE", testRedirectURI)
	if err == nil {
		t.Fatal("endpoint mati seharusnya error")
	}
	if strings.Contains(err.Error(), "id_token") || strings.Contains(err.Error(), testClientSecret) {
		t.Errorf("pesan kegagalan infrastruktur membawa hal lain: %v", err)
	}
}

// Client yang mati di tengah jalan tidak boleh membuat permintaan menggantung.
func TestExchangeCodeHonoursContextCancellation(t *testing.T) {
	rek := &catatPermintaan{}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		time.Sleep(50 * time.Millisecond)
		rek.tangkap(w, r, http.StatusOK, `{"id_token":"X"}`)
	}))
	defer srv.Close()

	client, err := NewOAuthClient(OAuthConfig{
		ClientID: testClientID, ClientSecret: testClientSecret, RedirectURI: testRedirectURI,
		TokenURL: srv.URL, HTTPClient: srv.Client(),
	})
	if err != nil {
		t.Fatalf("NewOAuthClient: %v", err)
	}

	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := client.ExchangeCode(ctx, "KODE", testRedirectURI); err == nil {
		t.Fatal("context dibatalkan seharusnya error")
	}
	if _, hits, _ := rek.snapshot(); hits != 0 {
		t.Errorf("permintaan terkirim walau context dibatalkan (%d)", hits)
	}
}

// ─── StateStore ──────────────────────────────────────────────────────────────

func TestStateStoreIssueConsumeIsSingleUse(t *testing.T) {
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	store := NewStateStore(time.Minute, clock.Now)

	state, err := store.Issue(StateData{RedirectURI: testRedirectURI, Nonce: "nonce-rakitan"})
	if err != nil {
		t.Fatalf("Issue: %v", err)
	}
	if state == "" {
		t.Fatal("state kosong")
	}
	if store.Len() != 1 {
		t.Fatalf("panjang store = %d, ingin 1", store.Len())
	}

	data, ok := store.Consume(state)
	if !ok {
		t.Fatal("state yang baru diterbitkan tidak dikenali")
	}
	if data.RedirectURI != testRedirectURI || data.Nonce != "nonce-rakitan" {
		t.Errorf("data state = %+v", data)
	}

	// Sekali pakai: replay (Back lalu Refresh, atau satu bots yang menyimpan URL)
	// harus ditolak.
	if _, ok := store.Consume(state); ok {
		t.Error("state dipakai dua kali")
	}
	if store.Len() != 0 {
		t.Errorf("state tidak dibuang setelah dipakai (len=%d)", store.Len())
	}

	// Nilai yang tidak pernah diterbitkan, dan nilai kosong.
	if _, ok := store.Consume("state-karangan"); ok {
		t.Error("state karangan diterima")
	}
	for _, kosong := range []string{"", "   "} {
		if _, ok := store.Consume(kosong); ok {
			t.Errorf("state %q seharusnya ditolak", kosong)
		}
	}
	var nilStore *StateStore
	if _, ok := nilStore.Consume("x"); ok {
		t.Error("Consume pada store nil seharusnya false")
	}
	if nilStore.NonceOf("x") != "" || nilStore.Len() != 0 {
		t.Error("NonceOf/Len pada store nil harus kosong/0")
	}
}

func TestStateStoreExpiresAndPurges(t *testing.T) {
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	store := NewStateStore(time.Minute, clock.Now)

	stateSatu, err := store.Issue(StateData{Nonce: "n"})
	if err != nil {
		t.Fatalf("Issue: %v", err)
	}
	if store.NonceOf(stateSatu) != "n" {
		t.Fatalf("nonce tidak tercatat: %q", store.NonceOf(stateSatu))
	}

	// Kedaluwarsa: Consume mengembalikan false, dan Issue berikutnya membersihkan.
	clock.Advance(2 * time.Minute)
	if _, ok := store.Consume(stateSatu); ok {
		t.Error("state kedaluwarsa masih diterima")
	}
	if _, err := store.Issue(StateData{}); err != nil {
		t.Fatalf("Issue kedua: %v", err)
	}
	if store.Len() != 1 {
		t.Errorf("entri kedaluwarsa tidak dibersihkan (len=%d)", store.Len())
	}

	// Issue tanpa nonce mengisikan nonce sendiri (dan tidak sama dengan state).
	stateDua, err := store.Issue(StateData{})
	if err != nil {
		t.Fatalf("Issue ketiga: %v", err)
	}
	if nonce := store.NonceOf(stateDua); nonce == "" || nonce == stateDua {
		t.Errorf("nonce otomatis tidak benar: %q", nonce)
	}

	// ttl <= 0 berarti default 5 menit, bukan "langsung mati".
	clock2 := newFakeClock(time.Unix(1760000000, 0).UTC())
	pasifik := NewStateStore(0, clock2.Now)
	s3, err := pasifik.Issue(StateData{})
	if err != nil {
		t.Fatalf("Issue store default: %v", err)
	}
	clock2.Advance(4 * time.Minute)
	if _, ok := pasifik.Consume(s3); !ok {
		t.Error("store ttl default (5 menit) sudah menolak state berusia 4 menit")
	}

	// Jam nil → time.Now, jadi store produksi tetap hidup.
	bawaan := NewStateStore(time.Minute, nil)
	if _, err := bawaan.Issue(StateData{}); err != nil {
		t.Errorf("Issue dengan jam default: %v", err)
	}
}

// Plafon entri: satu bots yang menghujani /auth/google/url tidak boleh membuat
// memori tumbuh tanpa batas. Batasnya dikecilkan lewat field in-package.
func TestStateStoreSizeCapped(t *testing.T) {
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	store := NewStateStore(time.Hour, clock.Now)
	store.max = 3

	for i := 0; i < 3; i++ {
		if _, err := store.Issue(StateData{}); err != nil {
			t.Fatalf("Issue %d: %v", i, err)
		}
	}
	if store.Len() != 3 {
		t.Fatalf("len = %d, ingin 3", store.Len())
	}
	if _, err := store.Issue(StateData{}); err != nil {
		t.Fatalf("Issue ke-4: %v", err)
	}
	if got := store.Len(); got != 1 {
		t.Errorf("setelah melewati plafon len = %d, ingin 1 (store dikosongkan ulang)", got)
	}
}

// Store dipakai dari banyak goroutine request sekaligus.
func TestStateStoreConcurrentUse(t *testing.T) {
	store := NewStateStore(time.Minute, nil)

	var wg sync.WaitGroup
	for i := 0; i < 16; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			state, err := store.Issue(StateData{})
			if err != nil {
				t.Errorf("Issue: %v", err)
				return
			}
			if _, ok := store.Consume(state); !ok {
				t.Errorf("state sendiri tidak dikenali")
			}
		}()
	}
	wg.Wait()

	if got := store.Len(); got != 0 {
		t.Errorf("sisa state di store = %d, ingin 0", got)
	}
}

// ─── nilai acak & penguraian error ───────────────────────────────────────────

// State/nonce berasal dari crypto/rand: panjang, charset URL-safe, dan tidak
// pernah berulang.
func TestRandomValueShapeAndUniqueness(t *testing.T) {
	seen := map[string]bool{}
	for i := 0; i < 64; i++ {
		v, err := RandomValue()
		if err != nil {
			t.Fatalf("RandomValue: %v", err)
		}
		if len(v) != 43 { // 32 byte base64url tanpa padding
			t.Fatalf("panjang = %d, ingin 43 (%q)", len(v), v)
		}
		if strings.ContainsAny(v, "+/=") {
			t.Errorf("nilai %q tidak base64url murni", v)
		}
		if seen[v] {
			t.Fatalf("RandomValue menghasilkan nilai berulang: %q", v)
		}
		seen[v] = true
	}
}

func TestOAuthErrorDetailOnlyReadsErrorField(t *testing.T) {
	cases := map[string]struct {
		body string
		want string
	}{
		"baku":              {`{"error":"invalid_grant","error_description":"rahasia"}`, "invalid_grant"},
		"berspasi":          {`{"error":"  access_denied  "}`, "access_denied"},
		"tanpa error":       {`{"error_description":"cuma deskripsi"}`, ""},
		"bukan json":        {`bukan json`, ""},
		"kosong":            {``, ""},
		"tipe salah":        {`{"error":123}`, ""},
		"array bukan objek": {`[]`, ""},
	}
	for name, tc := range cases {
		if got := oauthErrorDetail([]byte(tc.body)); got != tc.want {
			t.Errorf("%s: oauthErrorDetail = %q, ingin %q", name, got, tc.want)
		}
	}
}
