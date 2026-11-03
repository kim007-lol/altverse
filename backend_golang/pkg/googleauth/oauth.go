package googleauth

import (
	"context"
	"crypto/rand"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"
)

// OAuthConfig adalah kredensial + endpoint alur authorization-code (login Google
// dari browser/admin web). Sama seperti pkg/midtrans: BaseURL dan *http.Client
// boleh ditukar supaya test tidak pernah keluar ke jaringan.
type OAuthConfig struct {
	// ClientID dan ClientSecret dipakai untuk menukar code. id_token yang kembali
	// dari endpoint token diverifikasi dengan Audience verifier yang sama.
	ClientID     string
	ClientSecret string
	// RedirectURI harus sama persis dengan yang terdaftar di Google Cloud Console
	// dan sama dengan yang dikirim saat membangun URL authorize.
	RedirectURI string
	// Scopes kosong berarti DefaultScopes.
	Scopes []string
	// StateTTL umur maksimum state yang belum dipakai; 0 = 5 menit.
	StateTTL time.Duration

	// AuthorizationURL kosong berarti DefaultAuthorizationURL.
	AuthorizationURL string
	// TokenURL kosong berarti DefaultTokenURL.
	TokenURL string
	// HTTPClient kosong berarti klien baru dengan timeout 10 detik.
	HTTPClient *http.Client
	// Now kosong berarti time.Now.
	Now func() time.Time
}

// Enabled true bila sepasang client id + redirect URI terisi. URL authorize tanpa
// redirect_uri tidak bisa dipakai menukar code, jadi keduanya memang wajib.
func (c OAuthConfig) Enabled() bool {
	return strings.TrimSpace(c.ClientID) != "" && strings.TrimSpace(c.RedirectURI) != ""
}

func (c OAuthConfig) authorizationURL() string {
	if u := strings.TrimSpace(c.AuthorizationURL); u != "" {
		return u
	}
	return DefaultAuthorizationURL
}

func (c OAuthConfig) tokenURL() string {
	if u := strings.TrimSpace(c.TokenURL); u != "" {
		return u
	}
	return DefaultTokenURL
}

func (c OAuthConfig) scopes() []string {
	if list := dedupeTrim(c.Scopes); len(list) > 0 {
		return list
	}
	return DefaultScopes
}

func (c OAuthConfig) httpClient() *http.Client {
	if c.HTTPClient != nil {
		return c.HTTPClient
	}
	return &http.Client{Timeout: defaultHTTPTimeout}
}

func (c OAuthConfig) clockNow() func() time.Time {
	if c.Now != nil {
		return c.Now
	}
	return time.Now
}

// nowTime membaca jam lewat injeksi Now (default time.Now).
func (c OAuthConfig) nowTime() time.Time { return c.clockNow()() }

// OAuthClient membangun URL authorize dan menukar authorization code.
type OAuthClient struct {
	cfg    OAuthConfig
	states *StateStore
}

// NewOAuthClient membuat klien; ErrNotConfigured bila kredensial belum lengkap.
// State store dibuat di sini agar URL authorize dan callback selalu memakai
// penyimpan state yang sama.
//
// ClientSecret ikut diwajibkan di sini walau Enabled() tidak memeriksanya:
// tanpa secret, URL authorize masih bisa dibangun tetapi penukaran code SELALU
// ditolak Google (invalid_client). Lebih jujur menutup alur web sejak awal
// (Endpoints menjawab 503) daripada menampilkan tombol yang pasti gagal di
// langkah terakhir.
func NewOAuthClient(cfg OAuthConfig) (*OAuthClient, error) {
	if !cfg.Enabled() || strings.TrimSpace(cfg.ClientSecret) == "" {
		return nil, ErrNotConfigured
	}
	return &OAuthClient{cfg: cfg, states: NewStateStore(cfg.StateTTL, cfg.clockNow())}, nil
}

// Enabled memisahkan "belum dikonfigurasi" dari kegagalan lain di pemanggil.
func (o *OAuthClient) Enabled() bool { return o != nil && o.cfg.Enabled() }

// States mengembalikan penyimpan state yang dipakai klien ini (dipakai controller
// untuk menerbitkan & memeriksa state callback).
func (o *OAuthClient) States() *StateStore {
	if o == nil {
		return nil
	}
	return o.states
}

// AuthorizationParams adalah isi yang boleh bervariasi per permintaan.
type AuthorizationParams struct {
	// State nonce anti-CSRF. Kosong berarti klien menerbitkan sendiri dari
	// StateStore dan mengembalikan nilainya bersama URL.
	State string
	// Nonce OIDC yang ditanam ke id_token hasil callback. Kosong berarti
	// diterbitkan bersama state.
	Nonce string
	// LoginHint email yang sudah diketik user; hanya mempercepat layar Google.
	LoginHint string
	// Prompt: "" (consent hanya bila perlu), "consent", atau "select_account".
	Prompt string
	// Extra pasangan kunci-nilai tambahan untuk keadaan khusus (mis. hd=domain).
	Extra map[string]string
}

// AuthorizationURL menyusun URL yang diarahkan ke Google. access_type=offline
// + prompt sesuai consent membuat Google mengembalikan refresh token pada
// penukaran code, sehingga sesi bisa diperpanjang tanpa meminta user login lagi.
func (o *OAuthClient) AuthorizationURL(p AuthorizationParams) (string, error) {
	if !o.Enabled() {
		return "", ErrNotConfigured
	}

	state := strings.TrimSpace(p.State)
	nonce := strings.TrimSpace(p.Nonce)
	if state == "" {
		generated, err := o.states.Issue(StateData{RedirectURI: o.cfg.RedirectURI})
		if err != nil {
			return "", err
		}
		state = generated
		// Nonce ikut tercatat untuk state yang sama supaya callback bisa
		// membuktikan id_token ini memang untuk request ini.
		if nonce == "" {
			nonce = o.states.NonceOf(state)
		}
	}

	query := url.Values{}
	query.Set("client_id", o.cfg.ClientID)
	query.Set("redirect_uri", o.cfg.RedirectURI)
	query.Set("response_type", "code")
	query.Set("scope", strings.Join(o.cfg.scopes(), " "))
	query.Set("state", state)
	// access_type=offline: konsisten dengan keinginan mendapat refresh token;
	// tanpa prompt=consent Google hanya mengirim refresh token pada consent pertama.
	query.Set("access_type", "offline")
	query.Set("include_granted_scopes", "true")
	if nonce != "" {
		query.Set("nonce", nonce)
	}
	if hint := strings.TrimSpace(p.LoginHint); hint != "" {
		query.Set("login_hint", hint)
	}
	if prompt := strings.TrimSpace(p.Prompt); prompt != "" {
		query.Set("prompt", prompt)
	}
	for key, value := range p.Extra {
		if strings.TrimSpace(key) == "" || value == "" {
			continue
		}
		query.Set(key, value)
	}

	base := o.cfg.authorizationURL()
	separator := "?"
	if strings.Contains(base, "?") {
		separator = "&"
	}
	return base + separator + query.Encode(), nil
}

// TokenResponse adalah isi respons endpoint penukaran code. Field disimpan di
// memori request saja: tidak pernah ditulis ke log maupun database.
type TokenResponse struct {
	AccessToken  string `json:"access_token"`
	TokenType    string `json:"token_type"`
	ExpiresIn    int64  `json:"expires_in"`
	RefreshToken string `json:"refresh_token"`
	IDToken      string `json:"id_token"`
	Scope        string `json:"scope"`

	// ExpiresAt dihitung dari Now + ExpiresIn (nol bila Google tidak mengirim
	// expires_in, mis. saat hanya refresh token yang dikembalikan).
	ExpiresAt time.Time `json:"-"`
}

// ExchangeCode menukar authorization code dengan token. redirectURI wajib identik
// dengan yang dipakai saat membangun URL authorize — Google menolak tukar bila
// berbeda, dan itu memang bagian dari proteksinya.
func (o *OAuthClient) ExchangeCode(ctx context.Context, code, redirectURI string) (*TokenResponse, error) {
	if !o.Enabled() {
		return nil, ErrNotConfigured
	}
	if strings.TrimSpace(code) == "" {
		return nil, errors.New("authorization code kosong")
	}
	target := strings.TrimSpace(redirectURI)
	if target == "" {
		target = o.cfg.RedirectURI
	}

	form := url.Values{}
	form.Set("code", code)
	form.Set("client_id", o.cfg.ClientID)
	form.Set("client_secret", o.cfg.ClientSecret)
	form.Set("redirect_uri", target)
	form.Set("grant_type", "authorization_code")

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, o.cfg.tokenURL(),
		strings.NewReader(form.Encode()))
	if err != nil {
		return nil, fmt.Errorf("membangun permintaan token google: %w", err)
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	req.Header.Set("Accept", "application/json")

	resp, err := o.cfg.httpClient().Do(req)
	if err != nil {
		return nil, errors.New("menukar code: endpoint token google tidak dapat dijangkau")
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(io.LimitReader(resp.Body, maxTokenBytes))
	if err != nil {
		return nil, errors.New("menukar code: respons endpoint token terputus")
	}

	var parsed TokenResponse
	_ = json.Unmarshal(body, &parsed)

	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		// Hanya field `error` Google yang ikut dibawa. Body mentah TIDAK pernah
		// masuk error karena respons OAuth bisa berisi token.
		detail := oauthErrorDetail(body)
		if detail == "" {
			detail = "tanpa keterangan"
		}
		return nil, fmt.Errorf("menukar code: google menolak permintaan (%s)", detail)
	}
	if parsed.IDToken == "" {
		return nil, errors.New("menukar code: google tidak mengembalikan id_token")
	}
	if parsed.ExpiresIn > 0 {
		parsed.ExpiresAt = o.cfg.nowTime().Add(time.Duration(parsed.ExpiresIn) * time.Second)
	}
	return &parsed, nil
}

// ─── state / nonce ───────────────────────────────────────────────────────────

// StateData adalah yang terikat pada satu state. RedirectURI dicatat agar
// penukaran code memakai nilai yang sama persis dengan URL authorize, dan Nonce
// dipakai membuktikan id_token hasil callback memang milik request ini.
type StateData struct {
	RedirectURI string
	Nonce       string
	CreatedAt   time.Time
}

// StateStore menyimpan state yang pernah diterbitkan di memori proses.
//
// Kelemahan yang diterima sadar: penyimpanan in-process berarti state yang
// diterbitkan instance A tidak dikenal oleh instance B, jadi load balancer harus
// memakai sticky session — atau simpanan state bersama (Redis) ditambahkan begitu
// jumlah instance lebih dari satu. State di cookie saja bukan alternatif yang
// aman: tanpa pemeriksaan sisi server, cookie itu bisa dikirim balik oleh korban.
type StateStore struct {
	ttl  time.Duration
	max  int
	now  func() time.Time
	mu   sync.Mutex
	data map[string]StateData
}

// defaultMaxState membatangi ukuran map; setiap entri kecil, tapi tanpa batas
// satu bots yang menghujani /auth/google/url bisa membuat memori tumbuh.
const defaultMaxState = 4096

// NewStateStore membuat penyimpan state. ttl 0 berarti 5 menit, cukup lama untuk
// satu alih layar ke Google dan kembali.
func NewStateStore(ttl time.Duration, now func() time.Time) *StateStore {
	if ttl <= 0 {
		ttl = 5 * time.Minute
	}
	if now == nil {
		now = time.Now
	}
	return &StateStore{ttl: ttl, max: defaultMaxState, now: now, data: map[string]StateData{}}
}

// Issue menerbitkan state acak dan mencatatnya. Mengembalikan error hanya bila
// crypto/rand gagal — bukan sesuatu yang boleh dilanjutkan secara diam-diam.
func (s *StateStore) Issue(data StateData) (string, error) {
	value, err := RandomValue()
	if err != nil {
		return "", err
	}
	if data.Nonce == "" {
		if nonce, nonceErr := RandomValue(); nonceErr == nil {
			data.Nonce = nonce
		}
	}
	data.CreatedAt = s.now()

	s.mu.Lock()
	defer s.mu.Unlock()
	s.purgeLocked()
	// Tabel masih penuh setelah pembersihan: buang isinya lalu mulai lagi. State
	// yang ikut terbuang hanya membuat satu login harus diulang — jauh lebih baik
	// daripada memori tumbuh tanpa batas karena satu bots.
	if len(s.data) >= s.max {
		s.data = map[string]StateData{}
	}
	s.data[value] = data
	return value, nil
}

// Consume mengambil lalu MENGHAPUS state. Sekali pakai: state kedua dengan nilai
// sama (replay/bookmark) otomatis ditolak.
func (s *StateStore) Consume(state string) (StateData, bool) {
	if s == nil {
		return StateData{}, false
	}
	key := strings.TrimSpace(state)
	if key == "" {
		return StateData{}, false
	}

	s.mu.Lock()
	defer s.mu.Unlock()
	data, ok := s.data[key]
	if ok {
		delete(s.data, key)
		if s.now().Sub(data.CreatedAt) > s.ttl {
			return StateData{}, false
		}
	}
	return data, ok
}

// NonceOf mengembalikan nonce yang tercatat untuk sebuah state (kosong bila
// state tidak dikenal). Dipakai segera setelah Issue, saat membangun URL.
func (s *StateStore) NonceOf(state string) string {
	if s == nil {
		return ""
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.data[state].Nonce
}

// Len dipakai test dan untuk memantau kebocoran state.
func (s *StateStore) Len() int {
	if s == nil {
		return 0
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	return len(s.data)
}

// purgeLocked membuang entri kedaluwarsa. Dipanggil tiap Issue, jadi tidak perlu
// goroutine pembersih khusus — dan tidak ada pekerjaan di luar request path yang
// harus dijaga helper.SafeGo.
func (s *StateStore) purgeLocked() {
	cutoff := s.now().Add(-s.ttl)
	for key, data := range s.data {
		if data.CreatedAt.Before(cutoff) {
			delete(s.data, key)
		}
	}
}

// RandomValue mengembalikan nonce 32 byte base64url (tanpa padding) dari
// crypto/rand. Nilai ini bukan UUID: UUID bisa ditebak strukturnya, nonce tidak.
func RandomValue() (string, error) {
	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		return "", fmt.Errorf("menghasilkan nilai acak: %w", err)
	}
	return base64.RawURLEncoding.EncodeToString(buf), nil
}

// oauthErrorDetail hanya membaca field `error` (mis. "invalid_grant") dari
// respons gagal endpoint token. `error_description` dan body mentah sengaja
// diabaikan: teks Google bisa membawa potongan permintaan, dan error ini bisa
// berakhir di log server.
func oauthErrorDetail(body []byte) string {
	var payload struct {
		Error string `json:"error"`
	}
	if err := json.Unmarshal(body, &payload); err != nil {
		return ""
	}
	return strings.TrimSpace(payload.Error)
}
