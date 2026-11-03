// Package googleauth memverifikasi Google ID token (OIDC) dan menjalankan bagian
// HTTP dari alur authorization-code hanya dengan stdlib: tidak ada SDK Google,
// jadi tidak ada dependensi baru di go.mod dan setiap jalur bisa diuji dengan
// httptest.Server.
//
// Paket ini sengaja tidak mengimpor config maupun helper. Semua nilai masuk lewat
// Config (client id, URL, *http.Client, jam) sehingga pemanggil — service atau
// controller — yang memutuskan bentuknya dan test boleh menukar semuanya tanpa
// menyentuh jaringan. Pola ini sama dengan pkg/midtrans.
//
// Status hari ini: owner belum punya kredensial Google. Config.Enabled() false
// berarti NewVerifier mengembalikan ErrNotConfigured; pemanggil memetakannya ke
// 503 (helper.ServiceUnavailable) seperti server key Midtrans. Tidak ada satu
// pun panggilan jaringan yang terjadi sebelum GOOGLE_CLIENT_ID diisi.
package googleauth

import (
	"context"
	"crypto"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math"
	"math/big"
	"net/http"
	"strings"
	"sync"
	"time"
)

// ProviderGoogle adalah nilai kolom `provider` di usr_social_accounts.
const ProviderGoogle = "google"

const (
	// DefaultJWKSURL menerbitkan kunci RSA yang menandatangani id_token Google.
	// Google merotasi kuncinya berkala, karena itu daftar kunci di-cache dengan
	// TTL dan bukan diambil sekali saat boot.
	DefaultJWKSURL = "https://www.googleapis.com/oauth2/v3/certs"

	// DefaultAuthorizationURL adalah tempat browser/dialihkan user untuk login.
	DefaultAuthorizationURL = "https://accounts.google.com/o/oauth2/v2/auth"

	// DefaultTokenURL menukar authorization code menjadi token.
	DefaultTokenURL = "https://oauth2.googleapis.com/token"

	defaultJWKSTTL = time.Hour

	// defaultJWKSMaxStale: bila pengambilan kunci gagal (Google sedang tidak
	// bisa dijangkau), kunci lama masih dipakai sampai umur ini. Tanpa itu satu
	// gangguan jaringan singkat mematikan seluruh login Google, padahal kunci
	// lama masih valid untuk token yang terbit sebelumnya.
	defaultJWKSMaxStale = 6 * time.Hour

	// defaultMinKidRefresh membatangi pengambilan ulang yang dipicu oleh kid yang
	// tidak dikenal. Tanpa batas, satu token berisi kid karangan sendiri bisa
	// membuat server membanjiri endpoint JWKS Google.
	defaultMinKidRefresh = 30 * time.Second

	// defaultClockSkew adalah toleransi jam antara kita dan Google.
	defaultClockSkew = 2 * time.Minute

	// defaultHTTPTimeout membatai pengambilan kunci/penukaran code.
	defaultHTTPTimeout = 10 * time.Second

	// maxJWKSBytes dan maxTokenBytes adalah plafon ukuran body respons. Body
	// respons Google kecil; plafon ini yang mencegah satu respons rusak
	// menghabiskan memori.
	maxJWKSBytes  = 1 << 20
	maxTokenBytes = 1 << 16
)

// DefaultIssuers menerima kedua bentuk issuer yang pernah diterbitkan Google
// (dengan dan tanpa scheme). Membandingkan persis, bukan prefix: issuer palsu
// "https://accounts.google.com.evil.test" harus gugur.
var DefaultIssuers = []string{"accounts.google.com", "https://accounts.google.com"}

// DefaultScopes: openid wajib (tanpa itu tidak ada id_token), email & profile
// memberi sub/email/name/picture yang dipakai service untuk membuat akun.
var DefaultScopes = []string{"openid", "email", "profile"}

var (
	// ErrNotConfigured dikembalikan saat client id belum diisi. Pemanggil
	// memetakannya ke 503, bukan memaksa fitur lain ikut mati.
	ErrNotConfigured = errors.New("google oauth belum dikonfigurasi")

	// ErrInvalidIDToken adalah induk semua penolakan token. Reason spesifik
	// menyusul setelah tanda titik dua, selalu berupa kalimat tetap.
	ErrInvalidIDToken = errors.New("id_token google ditolak")

	// ErrKeysUnavailable menandai kegagalan infrastruktur (endpoint JWKS mati /
	// respons tidak bisa dibaca), bukan token yang salah. Controller memetakannya
	// ke 503 supaya klien tahu ini layak dicoba ulang, bukan ditolak selamanya.
	ErrKeysUnavailable = errors.New("kunci penanda tangan google tidak dapat diambil")
)

// rejectf menolak sebuah token dengan alasan yang aman untuk dikirim ke log.
// Nilai klaim yang berasal dari token (sub, email, isi mentah) TIDAK boleh
// masuk ke sini — error semacam itu menyebar ke log server.
func rejectf(format string, args ...any) error {
	return fmt.Errorf("%w: %s", ErrInvalidIDToken, fmt.Sprintf(format, args...))
}

// ─── konfigurasi ─────────────────────────────────────────────────────────────

// Config adalah semua yang dibutuhkan verifier. Nilai kosong memakai default,
// kecuali Audience yang wajib diisi: tanpa client id, fitur memang mati.
type Config struct {
	// Audience = daftar client id yang sah sebagai claim `aud`. Untuk aplikasi
	// mobile ini berisi client id Android/iOS (dan web) sekaligus, karena token
	// yang diminta aplikasi tidak pernah berisi client id web.
	Audience []string

	// Issuers kosong berarti DefaultIssuers.
	Issuers []string

	// JWKSURL kosong berarti DefaultJWKSURL. Test mengisi URL httptest.Server
	// supaya tidak ada jaringan keluar.
	JWKSURL string

	// HTTPClient kosong berarti klien baru dengan timeout 10 detik.
	HTTPClient *http.Client

	// Now kosong berarti time.Now. Diinjeksikan agar uji skewed exp/iat bisa
	// berjalan dengan jam statis.
	Now func() time.Time

	// ClockSkew tolerasi jam; 0 berarti defaultClockSkew.
	ClockSkew time.Duration

	// JWKSTTL lama pakai daftar kunci yang sukses diambil; 0 = defaultJWKSTTL.
	JWKSTTL time.Duration

	// JWKSMaxStale batas umur kunci lama yang masih boleh dipakai bila
	// pengambilan ulang gagal; 0 = defaultJWKSMaxStale.
	JWKSMaxStale time.Duration
}

// Enabled true bila minimal satu client id terisi. Ikut dipakai pemanggil untuk
// memutuskan apakah fitur Google boleh ditawarkan sama sekali.
func (c Config) Enabled() bool { return len(c.audiences()) > 0 }

func (c Config) audiences() []string { return dedupeTrim(c.Audience) }

func (c Config) issuers() []string {
	if list := dedupeTrim(c.Issuers); len(list) > 0 {
		return list
	}
	return DefaultIssuers
}

func (c Config) jwksURL() string {
	if u := strings.TrimSpace(c.JWKSURL); u != "" {
		return u
	}
	return DefaultJWKSURL
}

func (c Config) clockSkew() time.Duration {
	if c.ClockSkew > 0 {
		return c.ClockSkew
	}
	return defaultClockSkew
}

func (c Config) jwksTTL() time.Duration {
	if c.JWKSTTL > 0 {
		return c.JWKSTTL
	}
	return defaultJWKSTTL
}

func (c Config) jwksMaxStale() time.Duration {
	if c.JWKSMaxStale > 0 {
		return c.JWKSMaxStale
	}
	return defaultJWKSMaxStale
}

func (c Config) httpNow() func() time.Time {
	if c.Now != nil {
		return c.Now
	}
	return time.Now
}

func (c Config) httpClient() *http.Client {
	if c.HTTPClient != nil {
		return c.HTTPClient
	}
	return &http.Client{Timeout: defaultHTTPTimeout}
}

func dedupeTrim(in []string) []string {
	out := make([]string, 0, len(in))
	seen := make(map[string]bool, len(in))
	for _, raw := range in {
		v := strings.TrimSpace(raw)
		if v == "" || seen[v] {
			continue
		}
		seen[v] = true
		out = append(out, v)
	}
	return out
}

// ─── identitas ───────────────────────────────────────────────────────────────

// Identity adalah klaim OIDC yang sudah terbukti tanda tangannya. Hanya kolom
// yang dibutuhkan aplikasi yang dipetakan; token mentah tidak disimpan di sini.
type Identity struct {
	Provider       string
	ProviderUserID string // claim `sub`: id unik akun Google, kunci tautan sosial
	Email          string
	EmailVerified  bool
	Name           string
	GivenName      string
	FamilyName     string
	Picture        string
	Locale         string
	HostedDomain   string // claim `hd` untuk akun Workspace
	Nonce          string

	Issuer    string
	Audience  string
	IssuedAt  time.Time
	ExpiresAt time.Time
}

// VerifyOption mengubah ketat checks per panggilan.
type VerifyOption func(*verifyOptions)

type verifyOptions struct {
	// Nonce adalah nilai yang kita kirim saat membangun URL authorize. Untuk
	// alur code, id_token dari Google memuatnya lagi dan kecocokannya membuktikan
	// token itu memang untuk request ini (pencegah penyisipan token lain).
	Nonce string
}

// WithNonce menuntut claim `nonce` sama persis dengan nilai yang diberikan.
func WithNonce(nonce string) VerifyOption {
	return func(o *verifyOptions) { o.Nonce = nonce }
}

// VerifyOptionsNonce membaca nonce yang diminta sekumpulan opsi. Fungsi ini hanya
// membaca (tidak mengubah verifier apa pun) dan ada supaya pemanggil — termasuk
// tiruan di test service — bisa membuktikan nonce yang diterbitkan saat membangun
// URL benar-benar ikut diteruskan saat verifikasi callback, tanpa mengulang
// logika verifier di paket lain.
func VerifyOptionsNonce(opts ...VerifyOption) string {
	var want verifyOptions
	for _, apply := range opts {
		if apply != nil {
			apply(&want)
		}
	}
	return want.Nonce
}

// ─── verifier ────────────────────────────────────────────────────────────────

// Verifier memverifikasi id_token Google: tanda tangan RS256 dengan kunci dari
// endpoint JWKS, lalu klaim issuer/audience/waktu/email_verified.
type Verifier struct {
	audience []string
	issuers  []string
	now      func() time.Time
	skew     time.Duration
	jwksURL  string
	client   *http.Client
	keys     *keyCache
}

// NewVerifier merangkai verifier dari cfg. ErrNotConfigured bila Audience kosong.
func NewVerifier(cfg Config) (*Verifier, error) {
	if !cfg.Enabled() {
		return nil, ErrNotConfigured
	}
	v := &Verifier{
		audience: cfg.audiences(),
		issuers:  cfg.issuers(),
		now:      cfg.httpNow(),
		skew:     cfg.clockSkew(),
		jwksURL:  cfg.jwksURL(),
		client:   cfg.httpClient(),
	}
	v.keys = newKeyCache(cfg, v.fetchKeys)
	return v, nil
}

// Enabled mengizinkan pemanggil memeriksa kelayakan tanpa memanggil jaringan.
func (v *Verifier) Enabled() bool { return v != nil && len(v.audience) > 0 }

// Audience mengembalikan client id yang diterima (dipakai controller untuk log
// konfigurasi, bukan untuk token).
func (v *Verifier) Audience() []string {
	if v == nil {
		return nil
	}
	out := make([]string, len(v.audience))
	copy(out, v.audience)
	return out
}

// WarmUp mengisi cache kunci tanpa menunggu request pertama. Dipanggil dari
// boot lewat helper.SafeGo supaya login Google pertama tidak lebih lambat satu
// round-trip. Kegagalannya sengaja hanya dikembalikan, tidak menghentikan apa pun.
func (v *Verifier) WarmUp(ctx context.Context) error {
	if !v.Enabled() {
		return ErrNotConfigured
	}
	_, err := v.keys.keysFor(ctx, "")
	return err
}

// VerifyIDToken memverifikasi token dan mengembalikan identity. Error selalu
// berbentuk wrapped sentinel (ErrInvalidIDToken / ErrKeysUnavailable /
// ErrNotConfigured) sehingga pemanggil bisa membedaakan "tokenmu salah" (401)
// dari "Google tidak bisa dijangkau" (503).
func (v *Verifier) VerifyIDToken(ctx context.Context, idToken string, opts ...VerifyOption) (*Identity, error) {
	if !v.Enabled() {
		return nil, ErrNotConfigured
	}
	var want verifyOptions
	for _, apply := range opts {
		if apply != nil {
			apply(&want)
		}
	}

	raw := strings.TrimSpace(idToken)
	if raw == "" {
		return nil, rejectf("token kosong")
	}

	header, claims, signingInput, signature, err := parseCompactJWT(raw)
	if err != nil {
		return nil, err
	}

	// Algoritma dikunci ke RS256. Tanpa pemeriksaan ini token HS256 (yang bisa
	// dibuat siapa pun yang tahu kunci publik kita) atau "alg: none" akan lolos.
	if header.Alg != "RS256" {
		return nil, rejectf("algoritma penanda tangan tidak diterima")
	}
	if header.Typ != "" && !strings.EqualFold(header.Typ, "JWT") {
		return nil, rejectf("tipe token tidak diterima")
	}
	if header.Kid == "" {
		return nil, rejectf("header tanpa kid")
	}

	// Tanda tangan dibuktikan lebih dulu. Klaim dari token yang belum terbukti
	// isinya tidak boleh dipakai untuk membuat keputusan apa pun.
	pub, err := v.keys.publicKeyFor(ctx, header.Kid)
	if err != nil {
		return nil, err
	}
	if err := verifyRS256(pub, signingInput, signature); err != nil {
		return nil, err
	}

	// --- klaim ---
	if !containsExact(v.issuers, claims.Iss) {
		return nil, rejectf("issuer tidak dikenal")
	}
	audiences := claims.audienceList()
	if len(audiences) == 0 {
		return nil, rejectf("token tanpa audience")
	}
	matched := ""
	for _, aud := range audiences {
		if containsExact(v.audience, aud) {
			matched = aud
			break
		}
	}
	if matched == "" {
		return nil, rejectf("audience bukan client id kita")
	}
	// OIDC core 3.1.3.7: azp wajib dan harus sah bila token punya banyak audience.
	if len(audiences) > 1 {
		if claims.Azp == "" || !containsExact(v.audience, claims.Azp) {
			return nil, rejectf("azp tidak sah untuk multi-audience")
		}
	}

	now := v.now()
	if claims.Exp == nil {
		return nil, rejectf("token tanpa exp")
	}
	if now.After(claims.Exp.Add(v.skew)) {
		return nil, rejectf("token kedaluwarsa")
	}
	if claims.Iat == nil {
		return nil, rejectf("token tanpa iat")
	}
	if claims.Iat.After(now.Add(v.skew)) {
		return nil, rejectf("token diterbitkan di masa depan")
	}
	if claims.Nbf != nil && claims.Nbf.After(now.Add(v.skew)) {
		return nil, rejectf("token belum berlaku")
	}

	if strings.TrimSpace(claims.Sub) == "" {
		return nil, rejectf("token tanpa sub")
	}
	// email_verified harus benar-benar ada dan true. Google mengirim false untuk
	// akun yang alamat emailnya belum dikonfirmasi; menerima itu berarti akun
	// bisa diambil alih oleh siapa pun yang mendaftarkan email tersebut.
	if claims.EmailVerified == nil || !*claims.EmailVerified {
		return nil, rejectf("email belum terverifikasi")
	}
	if strings.TrimSpace(claims.Email) == "" {
		return nil, rejectf("token tanpa email")
	}
	if want.Nonce != "" {
		if claims.Nonce == "" || claims.Nonce != want.Nonce {
			return nil, rejectf("nonce tidak cocok")
		}
	}

	identity := &Identity{
		Provider:       ProviderGoogle,
		ProviderUserID: claims.Sub,
		Email:          strings.TrimSpace(claims.Email),
		EmailVerified:  true,
		Name:           claims.Name,
		GivenName:      claims.GivenName,
		FamilyName:     claims.FamilyName,
		Picture:        claims.Picture,
		Locale:         claims.Locale,
		HostedDomain:   claims.HostedDomain,
		Nonce:          claims.Nonce,
		Issuer:         claims.Iss,
		Audience:       matched,
	}
	if claims.Iat != nil {
		identity.IssuedAt = claims.Iat.Time
	}
	if claims.Exp != nil {
		identity.ExpiresAt = claims.Exp.Time
	}
	return identity, nil
}

// containsExact membandingkan persis (case-sensitive): nilai OIDC bersifat
// case-sensitive dan membiarkan perbandingan longgar membuka celah issuer/aud palsu.
func containsExact(list []string, want string) bool {
	for _, item := range list {
		if item == want {
			return true
		}
	}
	return false
}

// ─── parsing JWT ─────────────────────────────────────────────────────────────

type jwtHeader struct {
	Alg string `json:"alg"`
	Typ string `json:"typ"`
	Kid string `json:"kid"`
}

// jwtTime membaca klaim waktu JWT. JWT memakai NUMBER OF SECONDS (epoch), bukan
// RFC3339, jadi time.Time bawaan encoding/json tidak bisa dipakai: ia menolak
// angka. Bentuk RFC3339 juga diterima karena beberapa penerbit memakai string.
type jwtTime struct {
	time.Time
}

func (t *jwtTime) UnmarshalJSON(data []byte) error {
	trimmed := strings.TrimSpace(string(data))
	if trimmed == "" || trimmed == "null" {
		return nil
	}
	if trimmed[0] == '"' {
		var text string
		if err := json.Unmarshal(data, &text); err != nil {
			return errors.New("klaim waktu JWT bukan string yang sah")
		}
		parsed, err := time.Parse(time.RFC3339, text)
		if err != nil {
			return errors.New("klaim waktu JWT formatnya tidak dikenal")
		}
		t.Time = parsed.UTC()
		return nil
	}
	var seconds float64
	if err := json.Unmarshal(data, &seconds); err != nil {
		return errors.New("klaim waktu JWT bukan angka epoch")
	}
	// Pecahan detik dibulatkan ke bawah: tidak ada keputusan keamanan yang butuh
	// presisi di bawah satu detik, dan pembulatan ke atas hanya melonggarkan batas.
	t.Time = time.Unix(int64(math.Floor(seconds)), 0).UTC()
	return nil
}

type jwtClaims struct {
	Iss           string          `json:"iss"`
	Aud           json.RawMessage `json:"aud"`
	Sub           string          `json:"sub"`
	Azp           string          `json:"azp"`
	Email         string          `json:"email"`
	EmailVerified *bool           `json:"email_verified"`
	Name          string          `json:"name"`
	GivenName     string          `json:"given_name"`
	FamilyName    string          `json:"family_name"`
	Picture       string          `json:"picture"`
	Locale        string          `json:"locale"`
	HostedDomain  string          `json:"hd"`
	Nonce         string          `json:"nonce"`
	Iat           *jwtTime        `json:"iat"`
	Exp           *jwtTime        `json:"exp"`
	Nbf           *jwtTime        `json:"nbf"`
}

// audienceList membaca `aud` yang boleh berupa string tunggal (bentuk Google)
// atau array (bentuk OIDC umum).
func (c jwtClaims) audienceList() []string {
	trimmed := strings.TrimSpace(string(c.Aud))
	if trimmed == "" || trimmed == "null" {
		return nil
	}
	if strings.HasPrefix(trimmed, "[") {
		var list []string
		if err := json.Unmarshal(c.Aud, &list); err == nil {
			return dedupeTrim(list)
		}
		return nil
	}
	var single string
	if err := json.Unmarshal(c.Aud, &single); err == nil {
		return dedupeTrim([]string{single})
	}
	return nil
}

// parseCompactJWT memecah "header.payload.signature" dan decoding base64url.
// signingInput dikembalikan sebagai byte persis seperti yang ditandatangani,
// jadi tidak ada rekonstruksi string yang bisa berbeda satu byte pun.
func parseCompactJWT(raw string) (jwtHeader, jwtClaims, []byte, []byte, error) {
	var header jwtHeader
	var claims jwtClaims

	parts := strings.Split(raw, ".")
	if len(parts) != 3 {
		return header, claims, nil, nil, rejectf("format JWT tidak lengkap")
	}
	headerBytes, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return header, claims, nil, nil, rejectf("header JWT tidak valid")
	}
	if err := json.Unmarshal(headerBytes, &header); err != nil {
		return header, claims, nil, nil, rejectf("header JWT bukan JSON")
	}
	payloadBytes, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return header, claims, nil, nil, rejectf("payload JWT tidak valid")
	}
	if err := json.Unmarshal(payloadBytes, &claims); err != nil {
		return header, claims, nil, nil, rejectf("payload JWT bukan JSON")
	}
	signature, err := base64.RawURLEncoding.DecodeString(parts[2])
	if err != nil {
		return header, claims, nil, nil, rejectf("signature JWT tidak valid")
	}
	signingInput := []byte(parts[0] + "." + parts[1])
	return header, claims, signingInput, signature, nil
}

func verifyRS256(pub *rsa.PublicKey, signingInput, signature []byte) error {
	sum := sha256.Sum256(signingInput)
	if err := rsa.VerifyPKCS1v15(pub, crypto.SHA256, sum[:], signature); err != nil {
		return rejectf("tanda tangan tidak cocok")
	}
	return nil
}

// ─── JWKS ────────────────────────────────────────────────────────────────────

type jwksDocument struct {
	Keys []jwkKey `json:"keys"`
}

type jwkKey struct {
	Kty string `json:"kty"`
	Kid string `json:"kid"`
	Alg string `json:"alg"`
	Use string `json:"use"`
	N   string `json:"n"`
	E   string `json:"e"`
}

// keyCache menyimpan kunci RSA by kid dengan TTL dan single-flight: request yang
// datang bersamaan saat cache kedaluwarsa hanya memicu SATU pengambilan JWKS,
// sisanya menunggu hasil yang sama. Tanpa guard itu, lonjakan login setelah
// restart proses menendang endpoint Google sebanyak jumlah goroutine.
type keyCache struct {
	loader     func(context.Context) (map[string]*rsa.PublicKey, error)
	ttl        time.Duration
	maxStale   time.Duration
	minRefresh time.Duration
	now        func() time.Time

	mu         sync.Mutex
	keys       map[string]*rsa.PublicKey
	loadedAt   time.Time
	everLoaded bool
	pending    *keyFetch
}

// keyFetch adalah satu pengambilan yang sedang berjalan. Hasilnya ditulis sebelum
// done ditutup, jadi pembaca setelah <-done selalu melihat nilai final.
type keyFetch struct {
	done chan struct{}
	keys map[string]*rsa.PublicKey
	err  error
}

func newKeyCache(cfg Config, loader func(context.Context) (map[string]*rsa.PublicKey, error)) *keyCache {
	return &keyCache{
		loader:     loader,
		ttl:        cfg.jwksTTL(),
		maxStale:   cfg.jwksMaxStale(),
		minRefresh: defaultMinKidRefresh,
		now:        cfg.httpNow(),
	}
}

// publicKeyFor mengambil kunci untuk kid. Kid yang tidak dikenal memicu satu
// pengambilan ulang (Google bisa saja sudah merotasi kunci) selama fetch terakhir
// sudah cukup tua; kalau tetap tidak ketemu, tokennya ditolak.
func (c *keyCache) publicKeyFor(ctx context.Context, kid string) (*rsa.PublicKey, error) {
	keys, err := c.keysFor(ctx, kid)
	if err != nil {
		return nil, err
	}
	pub, ok := keys[kid]
	if !ok || pub == nil {
		return nil, rejectf("kid tidak ada di daftar kunci google")
	}
	return pub, nil
}

// keysFor mengembalikan daftar kunci yang masih berlaku. wantKid kosong berarti
// "cukup daftar yang sudah di-cache selama belum kedaluwarsa".
func (c *keyCache) keysFor(ctx context.Context, wantKid string) (map[string]*rsa.PublicKey, error) {
	c.mu.Lock()
	age := c.now().Sub(c.loadedAt)
	known := wantKid != "" && c.hasLocked(wantKid)

	// 1) Cache masih berlaku dan cukup untuk permintaan ini.
	if c.everLoaded && age <= c.ttl && (wantKid == "" || known) {
		keys := c.keys
		c.mu.Unlock()
		return keys, nil
	}

	// 2) Kid tidak dikenal, tapi daftar kunci baru saja diambil: jangan ulangi
	//    pengambilannya. Hasilnya tetap kunci yang sama dan token itu memang salah.
	if wantKid != "" && !known && c.everLoaded && age < c.minRefresh {
		keys := c.keys
		c.mu.Unlock()
		return keys, nil
	}

	// 3) Sudah ada pengambilan yang berjalan: tunggu hasil yang sama (single-flight).
	if call := c.pending; call != nil {
		c.mu.Unlock()
		select {
		case <-call.done:
			return call.keys, call.err
		case <-ctx.Done():
			return nil, fmt.Errorf("%w: permintaan dibatalkan saat mengambil kunci", ErrKeysUnavailable)
		}
	}

	// 4) Kita yang mengambil. Context dilepas dari pembatalan request pemanggil:
	//    kalau tidak, satu klien yang menutup koneksi bisa membuat semua pemanggil
	//    lain ikut gagal.
	call := &keyFetch{done: make(chan struct{})}
	c.pending = call
	c.mu.Unlock()

	loadCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), defaultHTTPTimeout)
	keys, err := c.loader(loadCtx)
	cancel()

	c.mu.Lock()
	if err == nil {
		c.keys = keys
		c.everLoaded = true
		c.loadedAt = c.now()
	} else if c.everLoaded && c.now().Sub(c.loadedAt) <= c.maxStale {
		// stale-while-error: kunci lama lebih berguna daripada menolak semua login
		// Google hanya karena endpoint kunci sedang tidak bisa dijangkau.
		keys, err = c.keys, nil
	}
	call.keys, call.err = keys, err
	c.pending = nil
	c.mu.Unlock()
	close(call.done)

	return call.keys, call.err
}

func (c *keyCache) hasLocked(kid string) bool {
	if !c.everLoaded {
		return false
	}
	pub, ok := c.keys[kid]
	return ok && pub != nil
}

// fetchKeys mengambil dan mengurai JWKS Google menjadi map kid → *rsa.PublicKey.
func (v *Verifier) fetchKeys(ctx context.Context) (map[string]*rsa.PublicKey, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, v.jwksURL, nil)
	if err != nil {
		return nil, fmt.Errorf("%w: bentuk permintaan JWKS salah", ErrKeysUnavailable)
	}
	req.Header.Set("Accept", "application/json")

	resp, err := v.client.Do(req)
	if err != nil {
		return nil, fmt.Errorf("%w: endpoint kunci tidak dapat dijangkau", ErrKeysUnavailable)
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(io.LimitReader(resp.Body, maxJWKSBytes))
	if err != nil {
		return nil, fmt.Errorf("%w: membaca respons endpoint kunci terputus", ErrKeysUnavailable)
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return nil, fmt.Errorf("%w: endpoint kunci membalas status %d", ErrKeysUnavailable, resp.StatusCode)
	}

	var doc jwksDocument
	if err := json.Unmarshal(body, &doc); err != nil {
		return nil, fmt.Errorf("%w: respons endpoint kunci bukan JWKS yang valid", ErrKeysUnavailable)
	}

	keys := make(map[string]*rsa.PublicKey, len(doc.Keys))
	for _, k := range doc.Keys {
		// Hanya kunci RSA yang dipakai menandatangani id_token (RS256). Kunci EC
		// yang kebetulan muncul di dokumen dilewati, bukan bikin panic.
		if !strings.EqualFold(k.Kty, "RSA") || strings.TrimSpace(k.Kid) == "" {
			continue
		}
		if k.Use != "" && !strings.EqualFold(k.Use, "sig") {
			continue
		}
		if k.Alg != "" && !strings.EqualFold(k.Alg, "RS256") {
			continue
		}
		pub, err := rsaPublicKeyFromJWK(k)
		if err != nil {
			// Satu kunci yang tidak bisa diurai tidak boleh membatalkan yang lain.
			continue
		}
		keys[k.Kid] = pub
	}
	if len(keys) == 0 {
		return nil, fmt.Errorf("%w: dokumen kunci tidak berisi kunci RSA", ErrKeysUnavailable)
	}
	return keys, nil
}

func rsaPublicKeyFromJWK(k jwkKey) (*rsa.PublicKey, error) {
	nBytes, err := decodeBase64URLBigInt(k.N)
	if err != nil {
		return nil, fmt.Errorf("modulus JWKS: %w", err)
	}
	eBytes, err := decodeBase64URLBigInt(k.E)
	if err != nil {
		return nil, fmt.Errorf("eksponen JWKS: %w", err)
	}
	if !eBytes.IsUint64() {
		return nil, errors.New("eksponen JWKS terlalu besar")
	}
	e := eBytes.Uint64()
	if e < 2 || e > 1<<31-1 {
		return nil, errors.New("eksponen JWKS di luar batas wajar")
	}
	if nBytes.Sign() <= 0 || nBytes.BitLen() < 2048 {
		// Kunci < 2048 bit tidak diterima untuk penandatanganan OIDC.
		return nil, errors.New("modulus JWKS terlalu pendek")
	}
	return &rsa.PublicKey{N: nBytes, E: int(e)}, nil
}

// decodeBase64URLBigInt mengurai big-endian base64url. Google mengirim tanpa
// padding, tapi bentuk beraama padding juga diterima supaya klien yang mengisi
// JWKS sendiri tidak ditolak.
func decodeBase64URLBigInt(value string) (*big.Int, error) {
	raw, err := base64.RawURLEncoding.DecodeString(strings.TrimRight(value, "="))
	if err != nil {
		raw, err = base64.URLEncoding.DecodeString(value)
		if err != nil {
			return nil, err
		}
	}
	if len(raw) == 0 {
		return nil, errors.New("nilai base64url kosong")
	}
	return new(big.Int).SetBytes(raw), nil
}
