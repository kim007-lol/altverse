package googleauth

import (
	"context"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"math/big"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

// ─── alat bantu uji ──────────────────────────────────────────────────────────
//
// Kunci RSA dibuat DI test ini (throwaway 2048 bit) dan JWKS-nya disajikan
// httptest.Server. Tidak ada permintaan yang keluar ke Google, tapi token yang
// dipakai adalah JWT RS256 sungguhan - jadi verifier diuji lewat jalan yang sama
// dengan produksi, bukan lewat tiruan yang bisa menyembunyikan bug parsing.

// fakeClock membuat uji TTL/skew deterministik: jam dijalankan sendiri, tidak
// pakai time.Sleep untuk menunggu kedaluwarsa.
type fakeClock struct {
	mu sync.Mutex
	at time.Time
}

func newFakeClock(at time.Time) *fakeClock { return &fakeClock{at: at} }

func (c *fakeClock) Now() time.Time {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.at
}

func (c *fakeClock) Set(at time.Time) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.at = at
}

func (c *fakeClock) Advance(by time.Duration) { c.Set(c.Now().Add(by)) }

type testKey struct {
	kid  string
	priv *rsa.PrivateKey
}

func newTestKey(t *testing.T, kid string) *testKey {
	t.Helper()
	priv, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("membuat kunci test: %v", err)
	}
	return &testKey{kid: kid, priv: priv}
}

// jwk memetakan kunci ke bentuk JWKS (base64url big-endian, tanpa padding).
func (k *testKey) jwk(t *testing.T) map[string]any {
	t.Helper()
	return map[string]any{
		"kty": "RSA",
		"use": "sig",
		"alg": "RS256",
		"kid": k.kid,
		"n":   base64.RawURLEncoding.EncodeToString(k.priv.N.Bytes()),
		"e":   base64.RawURLEncoding.EncodeToString(big.NewInt(int64(k.priv.E)).Bytes()),
	}
}

func jwksBody(t *testing.T, keys ...map[string]any) string {
	t.Helper()
	encoded, err := json.Marshal(map[string]any{"keys": keys})
	if err != nil {
		t.Fatalf("marshal JWKS: %v", err)
	}
	return string(encoded)
}

func mustJSON(t *testing.T, value any) []byte {
	t.Helper()
	encoded, err := json.Marshal(value)
	if err != nil {
		t.Fatalf("marshal: %v", err)
	}
	return encoded
}

// tokenUntuk menyusun JWT: header + klaim + tanda tangan RS256 dengan priv key
// yang diberikan. header nil berarti header standar {alg:RS256, typ:JWT, kid}.
func tokenUntuk(t *testing.T, key *testKey, header map[string]any, claims map[string]any) string {
	t.Helper()
	if header == nil {
		header = map[string]any{"alg": "RS256", "typ": "JWT", "kid": key.kid}
	}
	input := base64.RawURLEncoding.EncodeToString(mustJSON(t, header)) + "." +
		base64.RawURLEncoding.EncodeToString(mustJSON(t, claims))
	sum := sha256.Sum256([]byte(input))
	signature, err := rsa.SignPKCS1v15(rand.Reader, key.priv, crypto.SHA256, sum[:])
	if err != nil {
		t.Fatalf("menandatangani token test: %v", err)
	}
	return input + "." + base64.RawURLEncoding.EncodeToString(signature)
}

func mintToken(t *testing.T, key *testKey, claims map[string]any) string {
	t.Helper()
	return tokenUntuk(t, key, nil, claims)
}

// claimsUntuk membuat klaim dasar yang sah pada jam now.
func claimsUntuk(now time.Time, audience any) map[string]any {
	return map[string]any{
		"iss":            "https://accounts.google.com",
		"aud":            audience,
		"sub":            "108579301234567890123",
		"email":          "pembaca@altverse.test",
		"email_verified": true,
		"name":           "Pembaca Altverse",
		"given_name":     "Pembaca",
		"picture":        "https://lh3.googleusercontent.com/a/avatar",
		"locale":         "id",
		"iat":            now.Unix(),
		"exp":            now.Add(30 * time.Minute).Unix(),
	}
}

// serverJWKS menyajikan dokumen kunci + menghitung berapa kali diambil.
type serverJWKS struct {
	*httptest.Server
	hits    atomic.Int64
	mu      sync.Mutex
	body    string
	latency time.Duration
	fail    bool
}

func newServerJWKS(t *testing.T, body string) *serverJWKS {
	t.Helper()
	srv := &serverJWKS{body: body}
	srv.Server = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		srv.hits.Add(1)

		srv.mu.Lock()
		latency, fail, current := srv.latency, srv.fail, srv.body
		srv.mu.Unlock()

		if latency > 0 {
			time.Sleep(latency)
		}
		if fail {
			http.Error(w, `{"error":"sedang rusak"}`, http.StatusInternalServerError)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(current))
	}))
	t.Cleanup(srv.Close)
	return srv
}

func (s *serverJWKS) setBody(t *testing.T, body string) {
	t.Helper()
	s.mu.Lock()
	defer s.mu.Unlock()
	s.body = body
}

func (s *serverJWKS) setFail(fail bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.fail = fail
}

func (s *serverJWKS) setLatency(d time.Duration) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.latency = d
}

func (s *serverJWKS) hitsCount() int { return int(s.hits.Load()) }

// verifierUntuk merangkai verifier yang seluruhnya menunjuk httptest.Server.
func verifierUntuk(t *testing.T, srv *serverJWKS, audience []string, clock *fakeClock) *Verifier {
	t.Helper()
	v, err := NewVerifier(Config{
		Audience:   audience,
		JWKSURL:    srv.URL,
		HTTPClient: srv.Client(),
		Now:        clock.Now,
	})
	if err != nil {
		t.Fatalf("NewVerifier: %v", err)
	}
	return v
}

const testAudience = "web-client.apps.googleusercontent.com"

// ─── verifikasi id_token ─────────────────────────────────────────────────────

func TestVerifyIDTokenAcceptsValidToken(t *testing.T) {
	key := newTestKey(t, "kid-utama")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	claims := claimsUntuk(clock.Now(), testAudience)
	claims["hd"] = "altverse.test"

	v := verifierUntuk(t, srv, []string{testAudience}, clock)
	identity, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claims))
	if err != nil {
		t.Fatalf("token sah ditolak: %v", err)
	}
	if identity.Provider != ProviderGoogle {
		t.Errorf("provider = %q, ingin %q", identity.Provider, ProviderGoogle)
	}
	if identity.ProviderUserID != claims["sub"] {
		t.Errorf("sub = %q, ingin %q", identity.ProviderUserID, claims["sub"])
	}
	if identity.Email != claims["email"] || !identity.EmailVerified {
		t.Errorf("email = %q (verified=%v)", identity.Email, identity.EmailVerified)
	}
	if identity.Name != claims["name"] || identity.Picture != claims["picture"] {
		t.Errorf("profil = %q / %q", identity.Name, identity.Picture)
	}
	if identity.GivenName != "Pembaca" || identity.Locale != "id" {
		t.Errorf("given_name/locale = %q / %q", identity.GivenName, identity.Locale)
	}
	if identity.HostedDomain != "altverse.test" {
		t.Errorf("hd = %q, ingin altverse.test", identity.HostedDomain)
	}
	if identity.Audience != testAudience || identity.Issuer != "https://accounts.google.com" {
		t.Errorf("aud/iss = %q / %q", identity.Audience, identity.Issuer)
	}
	if got := identity.ExpiresAt.Sub(identity.IssuedAt); got != 30*time.Minute {
		t.Errorf("rentang iat→exp = %v, ingin 30 menit", got)
	}
}

// Kedua bentuk issuer diterima (Google memakai keduanya bergantung endpoint),
// tapi issuer lain harus gugur - termasuk yang hanya menambah awalan domain.
func TestVerifyIDTokenIssuerVariants(t *testing.T) {
	key := newTestKey(t, "kid-iss")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())

	for _, iss := range []string{"accounts.google.com", "https://accounts.google.com"} {
		claims := claimsUntuk(clock.Now(), testAudience)
		claims["iss"] = iss
		v := verifierUntuk(t, srv, []string{testAudience}, clock)
		if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claims)); err != nil {
			t.Errorf("issuer %q seharusnya diterima: %v", iss, err)
		}
	}

	for _, iss := range []string{
		"https://accounts.google.com.evil.test",
		"https://accounts.googleapis.com",
		"https://ACCOUNTS.GOOGLE.COM",
		"http://accounts.google.com",
		"",
	} {
		claims := claimsUntuk(clock.Now(), testAudience)
		claims["iss"] = iss
		v := verifierUntuk(t, srv, []string{testAudience}, clock)
		if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claims)); !errors.Is(err, ErrInvalidIDToken) {
			t.Errorf("issuer %q seharusnya ditolak, dapat: %v", iss, err)
		}
	}
}

// Token yang ditandatangani Google dengan client id aplikasi lain tetap asing:
// kunci sah tidak berarti token itu untuk kita.
func TestVerifyIDTokenRejectsUnknownAudience(t *testing.T) {
	key := newTestKey(t, "kid-aud")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())

	claims := claimsUntuk(clock.Now(), "aplikasi-orang.apps.googleusercontent.com")
	v := verifierUntuk(t, srv, []string{testAudience}, clock)
	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claims)); !errors.Is(err, ErrInvalidIDToken) {
		t.Fatalf("aud asing seharusnya ditolak, dapat: %v", err)
	}

	// Banyak client id terdaftar (web + android): keduanya diterima.
	multi := verifierUntuk(t, srv, []string{testAudience, "android-client.apps.googleusercontent.com"}, clock)
	android := claimsUntuk(clock.Now(), "android-client.apps.googleusercontent.com")
	if _, err := multi.VerifyIDToken(context.Background(), mintToken(t, key, android)); err != nil {
		t.Errorf("client id android yang terdaftar ditolak: %v", err)
	}
}

// Satu token boleh membawa banyak audience; cukup satu cocok - tapi `azp` wajib
// ada dan sah (OIDC core 3.1.3.7) supaya token multi-audience tidak bisa dipakai
// oleh klien yang tidak disebut di dalamnya.
func TestVerifyIDTokenAudienceArrayAndAzp(t *testing.T) {
	key := newTestKey(t, "kid-array")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	const mine = "android-client.apps.googleusercontent.com"

	v := verifierUntuk(t, srv, []string{mine}, clock)

	claims := claimsUntuk(clock.Now(), []string{"other.apps.googleusercontent.com", mine})
	claims["azp"] = mine
	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claims)); err != nil {
		t.Fatalf("multi-audience dengan azp sah ditolak: %v", err)
	}

	delete(claims, "azp")
	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claims)); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("multi-audience tanpa azp seharusnya ditolak, dapat: %v", err)
	}

	claims["azp"] = "bukan-kita.apps.googleusercontent.com"
	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claims)); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("azp asing seharusnya ditolak, dapat: %v", err)
	}

	// aud array yang seluruhnya asing tetap gugur.
	foreign := claimsUntuk(clock.Now(), []string{"a.example", "b.example"})
	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, foreign)); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("aud array asing seharusnya ditolak, dapat: %v", err)
	}
}

func TestVerifyIDTokenRejectsWrongKid(t *testing.T) {
	signer := newTestKey(t, "kid-penandatangan")
	served := newTestKey(t, "kid-di-server")
	srv := newServerJWKS(t, jwksBody(t, served.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())

	// Tanda tangan sah menurut kunci penandatangan, tapi kid-nya tidak ada di
	// dokumen kunci yang kita percayai → tidak ada kunci yang cocok → tolak.
	token := mintToken(t, signer, claimsUntuk(clock.Now(), testAudience))
	v := verifierUntuk(t, srv, []string{testAudience}, clock)

	if _, err := v.VerifyIDToken(context.Background(), token); !errors.Is(err, ErrInvalidIDToken) {
		t.Fatalf("kid asing seharusnya ditolak, dapat: %v", err)
	}
}

func TestVerifyIDTokenRejectsBadSignature(t *testing.T) {
	key := newTestKey(t, "kid-sig")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	v := verifierUntuk(t, srv, []string{testAudience}, clock)

	parts := strings.Split(mintToken(t, key, claimsUntuk(clock.Now(), testAudience)), ".")

	// Signature diganti bytes acak sepanjang kunci RSA.
	garbage := make([]byte, 256)
	if _, err := rand.Read(garbage); err != nil {
		t.Fatalf("rand: %v", err)
	}
	tamperedSignature := parts[0] + "." + parts[1] + "." + base64.RawURLEncoding.EncodeToString(garbage)
	if _, err := v.VerifyIDToken(context.Background(), tamperedSignature); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("signature acak seharusnya ditolak, dapat: %v", err)
	}

	// Signature dibuang seluruhnya.
	if _, err := v.VerifyIDToken(context.Background(), parts[0]+"."+parts[1]+"."); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("signature kosong seharusnya ditolak, dapat: %v", err)
	}

	// Klaim diedit (sub diganti) tanpa menandatangani ulang.
	edited := claimsUntuk(clock.Now(), testAudience)
	edited["sub"] = "999999999999999999999"
	editedPayload := base64.RawURLEncoding.EncodeToString(mustJSON(t, edited))
	if _, err := v.VerifyIDToken(context.Background(), parts[0]+"."+editedPayload+"."+parts[2]); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("klaim hasil edit seharusnya ditolak, dapat: %v", err)
	}
}

// Pemisah algoritma: hanya RS256 yang diterima. none/HS256 adalah celah klasik
// (token HS256 bisa dibuat siapa pun yang punya kunci publik kita).
func TestVerifyIDTokenRejectsAlgConfusion(t *testing.T) {
	key := newTestKey(t, "kid-alg")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	v := verifierUntuk(t, srv, []string{testAudience}, clock)

	for _, alg := range []string{"none", "HS256", "RS512", "", "HS512"} {
		header := map[string]any{"typ": "JWT", "kid": key.kid}
		if alg != "" {
			header["alg"] = alg
		}
		token := tokenUntuk(t, key, header, claimsUntuk(clock.Now(), testAudience))
		_, err := v.VerifyIDToken(context.Background(), token)
		if !errors.Is(err, ErrInvalidIDToken) {
			t.Errorf("alg=%q seharusnya ditolak, dapat: %v", alg, err)
			continue
		}
		if !strings.Contains(err.Error(), "algoritma") {
			t.Errorf("alg=%q ditolak dengan alasan lain: %v", alg, err)
		}
	}

	// typ yang bukan JWT ditolak; typ kosong ditoleransi (tidak selalu dikirim).
	badType := tokenUntuk(t, key, map[string]any{"alg": "RS256", "typ": "JWT+AT", "kid": key.kid},
		claimsUntuk(clock.Now(), testAudience))
	if _, err := v.VerifyIDToken(context.Background(), badType); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("typ asing seharusnya ditolak, dapat: %v", err)
	}
	noType := tokenUntuk(t, key, map[string]any{"alg": "RS256", "kid": key.kid},
		claimsUntuk(clock.Now(), testAudience))
	if _, err := v.VerifyIDToken(context.Background(), noType); err != nil {
		t.Errorf("typ kosong seharusnya diterima: %v", err)
	}

	// Header tanpa kid: tidak bisa memilih kunci secara eksplisit → tolak.
	noKid := tokenUntuk(t, key, map[string]any{"alg": "RS256", "typ": "JWT"},
		claimsUntuk(clock.Now(), testAudience))
	if _, err := v.VerifyIDToken(context.Background(), noKid); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("header tanpa kid seharusnya ditolak, dapat: %v", err)
	}
}

func TestVerifyIDTokenRejectsExpired(t *testing.T) {
	key := newTestKey(t, "kid-exp")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	v := verifierUntuk(t, srv, []string{testAudience}, clock)

	claims := claimsUntuk(clock.Now(), testAudience)
	claims["exp"] = clock.Now().Add(-30 * time.Minute).Unix()
	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claims)); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("token kedaluwarsa seharusnya ditolak, dapat: %v", err)
	}

	// Dalam tolerance clock skew (default 2 menit) jam yang sedikit berbeda masih
	// diterima: dua server tidak pernah punya detik yang sama persis.
	claims["exp"] = clock.Now().Add(-30 * time.Second).Unix()
	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claims)); err != nil {
		t.Errorf("exp sedikit mundur dalam skew seharusnya diterima: %v", err)
	}

	delete(claims, "exp")
	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claims)); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("token tanpa exp seharusnya ditolak, dapat: %v", err)
	}
}

func TestVerifyIDTokenRejectsFutureIat(t *testing.T) {
	key := newTestKey(t, "kid-iat")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	v := verifierUntuk(t, srv, []string{testAudience}, clock)

	claims := claimsUntuk(clock.Now(), testAudience)
	claims["iat"] = clock.Now().Add(2 * time.Hour).Unix()
	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claims)); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("iat jauh di masa depan seharusnya ditolak, dapat: %v", err)
	}

	delete(claims, "iat")
	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claims)); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("token tanpa iat seharusnya ditolak, dapat: %v", err)
	}

	// nbf di masa depan (lebih dari skew) ditolak; dalam skew diterima.
	withNbf := claimsUntuk(clock.Now(), testAudience)
	withNbf["nbf"] = clock.Now().Add(3 * time.Hour).Unix()
	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, withNbf)); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("nbf di masa depan seharusnya ditolak, dapat: %v", err)
	}
}

// email_verified adalah satu-satunya bukti kepemilikan alamat email. false ATAU
// hilang sama-sama berarti "belum terbukti" → tolak.
func TestVerifyIDTokenRequiresEmailVerified(t *testing.T) {
	key := newTestKey(t, "kid-ev")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	v := verifierUntuk(t, srv, []string{testAudience}, clock)

	cases := map[string]func(map[string]any){
		"false":            func(c map[string]any) { c["email_verified"] = false },
		"hilang":           func(c map[string]any) { delete(c, "email_verified") },
		"string":           func(c map[string]any) { c["email_verified"] = "true" },
		"email kosong":     func(c map[string]any) { c["email"] = "   " },
		"email hilang":     func(c map[string]any) { delete(c, "email") },
		"sub kosong":       func(c map[string]any) { c["sub"] = "" },
		"sub hilang":       func(c map[string]any) { delete(c, "sub") },
		"aud hilang":       func(c map[string]any) { delete(c, "aud") },
		"aud array kosong": func(c map[string]any) { c["aud"] = []string{} },
	}
	for name, mutate := range cases {
		claims := claimsUntuk(clock.Now(), testAudience)
		mutate(claims)
		if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claims)); !errors.Is(err, ErrInvalidIDToken) {
			t.Errorf("%s: seharusnya ditolak, dapat: %v", name, err)
		}
	}
}

// Nonce mengikat id_token hasil alur code ke permintaan yang kita buat sendiri.
func TestVerifyIDTokenNonce(t *testing.T) {
	key := newTestKey(t, "kid-nonce")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	v := verifierUntuk(t, srv, []string{testAudience}, clock)

	claims := claimsUntuk(clock.Now(), testAudience)
	claims["nonce"] = "nonce-asli"
	token := mintToken(t, key, claims)

	if _, err := v.VerifyIDToken(context.Background(), token, WithNonce("nonce-asli")); err != nil {
		t.Errorf("nonce cocok ditolak: %v", err)
	}
	if _, err := v.VerifyIDToken(context.Background(), token, WithNonce("nonce-palsu")); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("nonce salah seharusnya ditolak, dapat: %v", err)
	}
	if _, err := v.VerifyIDToken(context.Background(), token); err != nil {
		t.Errorf("nonce tidak diminta berarti tidak diperiksa: %v", err)
	}

	delete(claims, "nonce")
	bare := mintToken(t, key, claims)
	if _, err := v.VerifyIDToken(context.Background(), bare, WithNonce("nonce-asli")); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("token tanpa nonce yang diminta seharusnya ditolak, dapat: %v", err)
	}
}

func TestVerifyIDTokenRejectsMalformedInput(t *testing.T) {
	key := newTestKey(t, "kid-raw")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	v := verifierUntuk(t, srv, []string{testAudience}, clock)

	for _, raw := range []string{"", "   ", "satu-dua", "a.b.c.d", "###", "a.b.c", "aaa.bbb.ccc"} {
		if _, err := v.VerifyIDToken(context.Background(), raw); !errors.Is(err, ErrInvalidIDToken) {
			t.Errorf("input %q seharusnya ditolak, dapat: %v", raw, err)
		}
	}

	// Payload bukan JSON.
	header := base64.RawURLEncoding.EncodeToString(mustJSON(t,
		map[string]any{"alg": "RS256", "typ": "JWT", "kid": key.kid}))
	notJSON := header + "." + base64.RawURLEncoding.EncodeToString([]byte("bukan json")) + "." +
		base64.RawURLEncoding.EncodeToString([]byte("buang"))
	if _, err := v.VerifyIDToken(context.Background(), notJSON); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("payload bukan JSON seharusnya ditolak, dapat: %v", err)
	}
}

// Verifier tanpa client id tidak dibuat - dan fitur dinyatakan mati, bukan error.
func TestNewVerifierRequiresAudience(t *testing.T) {
	if _, err := NewVerifier(Config{}); !errors.Is(err, ErrNotConfigured) {
		t.Fatalf("Config{} seharusnya ErrNotConfigured, dapat: %v", err)
	}
	if _, err := NewVerifier(Config{Audience: []string{"", "  "}}); !errors.Is(err, ErrNotConfigured) {
		t.Fatalf("audience kosong seharusnya ErrNotConfigured, dapat: %v", err)
	}
	if (Config{}).Enabled() {
		t.Error("Config tanpa audience tidak boleh Enabled")
	}
	if !(Config{Audience: []string{"x"}}).Enabled() {
		t.Error("Config ber-audience harus Enabled")
	}

	var nilVerifier *Verifier
	if nilVerifier.Enabled() {
		t.Error("verifier nil seharusnya tidak enabled")
	}
	if _, err := nilVerifier.VerifyIDToken(context.Background(), "apa pun"); !errors.Is(err, ErrNotConfigured) {
		t.Errorf("verifier nil harus ErrNotConfigured, dapat: %v", err)
	}
	if len(nilVerifier.Audience()) != 0 {
		t.Error("Audience() verifier nil harus kosong")
	}
	if err := nilVerifier.WarmUp(context.Background()); !errors.Is(err, ErrNotConfigured) {
		t.Errorf("WarmUp verifier nil harus ErrNotConfigured, dapat: %v", err)
	}
}

// Default URL dan issuer dipakai saat tidak diisi; pemisah tidak boleh salah.
func TestConfigDefaults(t *testing.T) {
	cfg := Config{}
	if got := cfg.jwksURL(); got != DefaultJWKSURL {
		t.Errorf("jwksURL = %q, ingin %q", got, DefaultJWKSURL)
	}
	if got := strings.Join(cfg.issuers(), ","); got != strings.Join(DefaultIssuers, ",") {
		t.Errorf("issuers = %q", got)
	}
	if cfg.clockSkew() != defaultClockSkew {
		t.Errorf("clockSkew = %v", cfg.clockSkew())
	}
	if cfg.jwksTTL() != defaultJWKSTTL || cfg.jwksMaxStale() != defaultJWKSMaxStale {
		t.Errorf("ttl/stale = %v / %v", cfg.jwksTTL(), cfg.jwksMaxStale())
	}
	if cfg.httpClient() == nil {
		t.Error("httpClient default tidak dibuat")
	}
	if cfg.httpNow() == nil {
		t.Error("httpNow default tidak dibuat")
	}

	// Duplikat dan spasi dibersihkan supaya GOOGLE_CLIENT_ID="a, a" tidak jadi dua entri.
	dup := Config{Audience: []string{" a ", "a", "b", "", "  "}}
	if got := dup.audiences(); len(got) != 2 || got[0] != "a" || got[1] != "b" {
		t.Errorf("audiences = %q", got)
	}
}

// ─── cache JWKS & single-flight ──────────────────────────────────────────────

func TestJWKSIsCachedAcrossVerifications(t *testing.T) {
	key := newTestKey(t, "kid-cache")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	v := verifierUntuk(t, srv, []string{testAudience}, clock)

	token := mintToken(t, key, claimsUntuk(clock.Now(), testAudience))
	for i := 0; i < 5; i++ {
		if _, err := v.VerifyIDToken(context.Background(), token); err != nil {
			t.Fatalf("verifikasi %d gagal: %v", i, err)
		}
	}
	if got := srv.hitsCount(); got != 1 {
		t.Fatalf("endpoint kunci diambil %d kali, ingin 1 (cache belum kedaluwarsa)", got)
	}

	// TTL lewat → satu pengambilan baru. Jam dimajukan, bukan ditidurkan.
	clock.Advance(defaultJWKSTTL + time.Second)
	fresh := mintToken(t, key, claimsUntuk(clock.Now(), testAudience))
	if _, err := v.VerifyIDToken(context.Background(), fresh); err != nil {
		t.Fatalf("verifikasi setelah TTL gagal: %v", err)
	}
	if got := srv.hitsCount(); got != 2 {
		t.Errorf("endpoint kunci diambil %d kali, ingin 2 setelah TTL", got)
	}

	// Sesaat setelahnya masih cached: tidak ada fetch ketiga.
	if _, err := v.VerifyIDToken(context.Background(), fresh); err != nil {
		t.Fatalf("verifikasi ketiga gagal: %v", err)
	}
	if got := srv.hitsCount(); got != 2 {
		t.Errorf("endpoint kunci diambil %d kali, ingin tetap 2", got)
	}
}

// Lonjakan login bersamaan hanya boleh memicu SATU pengambilan JWKS.
func TestJWKSFetchIsSingleFlight(t *testing.T) {
	key := newTestKey(t, "kid-flight")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	srv.setLatency(80 * time.Millisecond)
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	v := verifierUntuk(t, srv, []string{testAudience}, clock)

	token := mintToken(t, key, claimsUntuk(clock.Now(), testAudience))

	const workers = 12
	var wg sync.WaitGroup
	results := make([]error, workers)
	start := make(chan struct{})
	for i := 0; i < workers; i++ {
		wg.Add(1)
		go func(index int) {
			defer wg.Done()
			<-start
			_, results[index] = v.VerifyIDToken(context.Background(), token)
		}(i)
	}
	close(start)
	wg.Wait()

	for i, err := range results {
		if err != nil {
			t.Fatalf("goroutine %d gagal: %v", i, err)
		}
	}
	if got := srv.hitsCount(); got != 1 {
		t.Errorf("endpoint kunci diambil %d kali, ingin 1 (single-flight)", got)
	}
}

// kid yang tidak dikenal memicu SATU pengambilan ulang - Google merotasi kunci,
// dan login tidak boleh mati sampai TTL lewat.
func TestUnknownKidTriggersOneRefresh(t *testing.T) {
	oldKey := newTestKey(t, "kid-lama")
	newKey := newTestKey(t, "kid-baru")
	srv := newServerJWKS(t, jwksBody(t, oldKey.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	v := verifierUntuk(t, srv, []string{testAudience}, clock)

	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, oldKey, claimsUntuk(clock.Now(), testAudience))); err != nil {
		t.Fatalf("verifikasi dengan kunci awal gagal: %v", err)
	}
	before := srv.hitsCount()

	// Rotasi kunci terjadi di sisi Google. Kid baru belum ada di cache kita, dan
	// pengambilan terakhir sudah cukup tua → diizinkan sekali.
	srv.setBody(t, jwksBody(t, newKey.jwk(t)))
	clock.Advance(defaultMinKidRefresh + time.Second)

	rotated := mintToken(t, newKey, claimsUntuk(clock.Now(), testAudience))
	if _, err := v.VerifyIDToken(context.Background(), rotated); err != nil {
		t.Fatalf("kid hasil rotasi seharusnya diterima: %v", err)
	}
	if got := srv.hitsCount(); got != before+1 {
		t.Fatalf("pengambilan ulang = %d, ingin tepat %d", got, before+1)
	}

	// Kid yang benar-benar asing: ditolak, dan TIDAK memicu pengambilan baru
	// (pembatas anti-banjir), karena age sekarang < minKidRefresh.
	alien := mintToken(t, newTestKey(t, "kid-asing"), claimsUntuk(clock.Now(), testAudience))
	if _, err := v.VerifyIDToken(context.Background(), alien); !errors.Is(err, ErrInvalidIDToken) {
		t.Errorf("kid asing seharusnya ditolak, dapat: %v", err)
	}
	if got := srv.hitsCount(); got != before+1 {
		t.Errorf("kid asing memicu %d pengambilan, ingin tetap %d", got, before+1)
	}
}

// Endpoint kunci mati tidak boleh mematikan login yang sudah jalan: kunci lama
// dipakai sampai JWKSMaxStale (stale-while-error).
func TestStaleKeysUsedWhenFetchFails(t *testing.T) {
	key := newTestKey(t, "kid-stale")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())

	v, err := NewVerifier(Config{
		Audience:     []string{testAudience},
		JWKSURL:      srv.URL,
		HTTPClient:   srv.Client(),
		Now:          clock.Now,
		JWKSTTL:      time.Minute,
		JWKSMaxStale: time.Hour,
	})
	if err != nil {
		t.Fatalf("NewVerifier: %v", err)
	}
	token := mintToken(t, key, claimsUntuk(clock.Now(), testAudience))
	if _, err := v.VerifyIDToken(context.Background(), token); err != nil {
		t.Fatalf("verifikasi awal gagal: %v", err)
	}

	srv.setFail(true)
	clock.Advance(2 * time.Minute)
	tokenBaru := mintToken(t, key, claimsUntuk(clock.Now(), testAudience))
	if _, err := v.VerifyIDToken(context.Background(), tokenBaru); err != nil {
		t.Errorf("kunci lama seharusnya masih dipakai saat fetch gagal: %v", err)
	}

	// Setelah JWKSMaxStale lewat, kegagalan tidak lagi boleh ditutupi.
	clock.Advance(2 * time.Hour)
	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claimsUntuk(clock.Now(), testAudience))); !errors.Is(err, ErrKeysUnavailable) {
		t.Errorf("kunci yang sudah terlalu tua seharusnya ErrKeysUnavailable, dapat: %v", err)
	}
}

// Kalau kunci belum pernah berhasil diambil dan endpoint mati, ini 503
// (ErrKeysUnavailable), bukan 401: klien boleh mencoba lagi.
func TestKeysUnavailableWhenNeverLoaded(t *testing.T) {
	srv := newServerJWKS(t, "{}")
	srv.setFail(true)

	v, err := NewVerifier(Config{
		Audience:   []string{testAudience},
		JWKSURL:    srv.URL,
		HTTPClient: srv.Client(),
	})
	if err != nil {
		t.Fatalf("NewVerifier: %v", err)
	}
	key := newTestKey(t, "kid-unavailable")
	_, err = v.VerifyIDToken(context.Background(), mintToken(t, key, claimsUntuk(time.Now(), testAudience)))
	if !errors.Is(err, ErrKeysUnavailable) {
		t.Fatalf("ingin ErrKeysUnavailable, dapat: %v", err)
	}
	if errors.Is(err, ErrInvalidIDToken) {
		t.Error("kegagalan infrastruktur tidak boleh dianggap token salah")
	}
}

// Respons yang bukan JWKS / tanpa kunci RSA harus terukur, bukan panic.
func TestJWKSResponseGarbageIsRejected(t *testing.T) {
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	key := newTestKey(t, "kid-garbage")

	for name, body := range map[string]string{
		"bukan json":    "<html>login dulu</html>",
		"tanpa keys":    `{"keys":[]}`,
		"key ec":        `{"keys":[{"kty":"EC","kid":"ec-1","crv":"P-256"}]}`,
		"n tidak valid": `{"keys":[{"kty":"RSA","kid":"rusak","n":"!!!","e":"AQAB"}]}`,
	} {
		srv := newServerJWKS(t, body)
		v := verifierUntuk(t, srv, []string{testAudience}, clock)
		_, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claimsUntuk(clock.Now(), testAudience)))
		if !errors.Is(err, ErrKeysUnavailable) {
			t.Errorf("%s: ingin ErrKeysUnavailable, dapat: %v", name, err)
		}
	}
}

// WarmUp mengisi cache sebelum request pertama datang.
func TestWarmUpFillsCache(t *testing.T) {
	key := newTestKey(t, "kid-warm")
	srv := newServerJWKS(t, jwksBody(t, key.jwk(t)))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	v := verifierUntuk(t, srv, []string{testAudience}, clock)

	if err := v.WarmUp(context.Background()); err != nil {
		t.Fatalf("WarmUp gagal: %v", err)
	}
	if got := srv.hitsCount(); got != 1 {
		t.Fatalf("WarmUp mengambil kunci %d kali, ingin 1", got)
	}

	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claimsUntuk(clock.Now(), testAudience))); err != nil {
		t.Fatalf("verifikasi setelah WarmUp gagal: %v", err)
	}
	if got := srv.hitsCount(); got != 1 {
		t.Errorf("verifikasi mengambil ulang kunci (%d kali), ingin tetap 1", got)
	}
}

// Batas ukuran dokumen: respons raksasa tidak boleh dihabiskan ke memori.
func TestJWKSBodySizeLimited(t *testing.T) {
	srv := newServerJWKS(t, strings.Repeat("a", 3_000_000))
	clock := newFakeClock(time.Unix(1760000000, 0).UTC())
	key := newTestKey(t, "kid-besar")
	v := verifierUntuk(t, srv, []string{testAudience}, clock)

	if _, err := v.VerifyIDToken(context.Background(), mintToken(t, key, claimsUntuk(clock.Now(), testAudience))); !errors.Is(err, ErrKeysUnavailable) {
		t.Errorf("respons raksasa seharusnya ErrKeysUnavailable, dapat: %v", err)
	}
}
