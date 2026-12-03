package services

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"sync"
	"testing"
	"time"

	"aureader/backend/config"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/models"
	"aureader/backend/pkg/googleauth"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

// Test keputusan akun login Google + perangkaiannya.
//
// Semua dependensi adalah tiruan DI SINI (repository, store tautan, verifier,
// klien OAuth, state store). Konsekuensinya yang bisa dipastikan:
//   - tidak ada DB dan tidak ada jaringan - verifikasi kripto pkg/googleauth itu
//     sendiri diuji di pkg/googleauth/googleauth_test.go dengan kunci RSA asli;
//   - yang diuji di sini adalah KEPUTUSAN (a)/(b)/(c) dan perambatan nilai config
//     (email, nama, avatar, nonce, redirect URI) ke tempat yang benar.

const (
	gaWebClientID     = "web-app.apps.googleusercontent.com"
	gaAndroidClientID = "android-app.apps.googleusercontent.com"
	gaIOSClientID     = "ios-app.apps.googleusercontent.com"
	gaClientSecret    = "secret-oauth-untuk-test"
	gaSub             = "108579301234567890123"
	gaEmail           = "pembaca@altverse.test"
)

// ─── config ──────────────────────────────────────────────────────────────────

// pasangConfig menempatkan config.App untuk test dan mengembalikannya saat selesai.
// helper.GenerateAccessToken membaca config.App, jadi tanpanya test akan panik.
func pasangConfig(t *testing.T, cfg *config.Config) {
	t.Helper()
	previous := config.App
	config.App = cfg
	t.Cleanup(func() { config.App = previous })
}

// configGoogle adalah config "kredensial sudah diisi". GoogleEnabled() true, jadi
// service sungguh merangkai verifier + klien OAuth (tanpa menyentuh jaringan).
func configGoogle() *config.Config {
	return &config.Config{
		AppURL:                "https://altverse.test",
		JWTSecret:             "kunci-jwt-untuk-test-yang-panjangnya-melebihi-32",
		JWTAccessExpMinutes:   15,
		JWTRefreshExpDays:     7,
		GoogleClientID:        gaWebClientID,
		GoogleAndroidClientID: gaAndroidClientID,
		GoogleIOSClientID:     gaIOSClientID,
		GoogleClientSecret:    gaClientSecret,
	}
}

// ─── tiruan ──────────────────────────────────────────────────────────────────

type gaUserRepo struct {
	repositories.UserRepository

	mu           sync.Mutex
	byID         map[uint64]*models.User
	emails       map[string]*models.User
	created      []*models.User
	refreshSaved []*models.RefreshToken

	createErr    error
	findByIDErr  error
	findEmailErr error
}

func newGAUserRepo() *gaUserRepo {
	return &gaUserRepo{byID: map[uint64]*models.User{}, emails: map[string]*models.User{}}
}

func (r *gaUserRepo) seed(u *models.User) *models.User {
	r.mu.Lock()
	defer r.mu.Unlock()
	if u.ID == 0 {
		u.ID = uint64(len(r.byID) + 1)
	}
	r.byID[u.ID] = u
	if u.Email != "" {
		r.emails[strings.ToLower(u.Email)] = u
	}
	return u
}

func (r *gaUserRepo) FindByID(id uint64) (*models.User, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.findByIDErr != nil {
		return nil, r.findByIDErr
	}
	if u, ok := r.byID[id]; ok {
		return u, nil
	}
	return nil, gorm.ErrRecordNotFound
}

func (r *gaUserRepo) FindByEmail(email string) (*models.User, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.findEmailErr != nil {
		return nil, r.findEmailErr
	}
	if u, ok := r.emails[strings.ToLower(strings.TrimSpace(email))]; ok {
		return u, nil
	}
	return nil, gorm.ErrRecordNotFound
}

func (r *gaUserRepo) Create(u *models.User) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.createErr != nil {
		return r.createErr
	}
	u.ID = uint64(len(r.byID) + 100)
	r.created = append(r.created, u)
	r.byID[u.ID] = u
	r.emails[strings.ToLower(u.Email)] = u
	return nil
}

func (r *gaUserRepo) CreateRefreshToken(token *models.RefreshToken) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.refreshSaved = append(r.refreshSaved, token)
	return nil
}

func (r *gaUserRepo) counts() (created int, refresh int) {
	r.mu.Lock()
	defer r.mu.Unlock()
	return len(r.created), len(r.refreshSaved)
}

func (r *gaUserRepo) allCreated() []*models.User {
	r.mu.Lock()
	defer r.mu.Unlock()
	out := make([]*models.User, len(r.created))
	copy(out, r.created)
	return out
}

func (r *gaUserRepo) mustGet(t *testing.T, id uint64) *models.User {
	t.Helper()
	r.mu.Lock()
	defer r.mu.Unlock()
	u, ok := r.byID[id]
	if !ok {
		t.Fatalf("user %d tidak ada di tiruan repository", id)
	}
	return u
}

// gaSocialStore meniru SocialAccountStore; findErr mengontrol hasil pencarian.
type gaSocialStore struct {
	mu      sync.Mutex
	bySub   map[string]*models.SocialAccount
	created []*models.SocialAccount

	findErr   error // gorm.ErrRecordNotFound = keadaan default "belum ada tautan"
	createErr error
}

func newGASocialStore() *gaSocialStore {
	return &gaSocialStore{bySub: map[string]*models.SocialAccount{}, findErr: gorm.ErrRecordNotFound}
}

func (s *gaSocialStore) seed(provider, sub string, userID uint64) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.bySub[provider+"|"+sub] = &models.SocialAccount{
		UserID: userID, Provider: provider, ProviderUserID: sub, Email: gaEmail,
	}
	s.findErr = nil
}

func (s *gaSocialStore) FindByProviderUserID(provider, providerUserID string) (*models.SocialAccount, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if account, ok := s.bySub[provider+"|"+providerUserID]; ok {
		return account, nil
	}
	if s.findErr != nil {
		return nil, s.findErr
	}
	return nil, gorm.ErrRecordNotFound
}

func (s *gaSocialStore) FindByUserID(provider string, userID uint64) (*models.SocialAccount, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for _, acc := range s.bySub {
		if acc.Provider == provider && acc.UserID == userID {
			return acc, nil
		}
	}
	if s.findErr != nil && !errors.Is(s.findErr, gorm.ErrRecordNotFound) {
		return nil, s.findErr
	}
	return nil, gorm.ErrRecordNotFound
}

func (s *gaSocialStore) Create(account *models.SocialAccount) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.createErr != nil {
		return s.createErr
	}
	account.ID = uint64(len(s.created) + 1)
	s.created = append(s.created, account)
	s.bySub[account.Provider+"|"+account.ProviderUserID] = account
	s.findErr = nil
	return nil
}

func (s *gaSocialStore) allCreated() []*models.SocialAccount {
	s.mu.Lock()
	defer s.mu.Unlock()
	out := make([]*models.SocialAccount, len(s.created))
	copy(out, s.created)
	return out
}

// gaVerifier mengembalikan identity/error yang sudah ditentukan lebih dulu dan
// mencatat apa yang benar-benar diminta pemanggil.
type gaVerifier struct {
	mu        sync.Mutex
	identity  *googleauth.Identity
	err       error
	tokens    []string
	nonces    []string
	optCounts []int
}

func (v *gaVerifier) VerifyIDToken(_ context.Context, idToken string, opts ...googleauth.VerifyOption) (*googleauth.Identity, error) {
	v.mu.Lock()
	defer v.mu.Unlock()
	v.tokens = append(v.tokens, idToken)
	v.optCounts = append(v.optCounts, len(opts))
	v.nonces = append(v.nonces, googleauth.VerifyOptionsNonce(opts...))
	if v.err != nil {
		return nil, v.err
	}
	if v.identity == nil {
		return nil, errors.New("identity tiruan tidak diisi")
	}
	// Salinan: pemanggil tidak boleh bisa mengubah "hasil" milik test lain.
	salin := *v.identity
	return &salin, nil
}

func (v *gaVerifier) calls() (tokens, nonces []string, optCounts []int) {
	v.mu.Lock()
	defer v.mu.Unlock()
	return append([]string(nil), v.tokens...), append([]string(nil), v.nonces...), append([]int(nil), v.optCounts...)
}

type gaExchangeCall struct {
	code        string
	redirectURI string
}

// gaOAuthFlow meniru OAuthFlow (URL authorize + penukaran code).
type gaOAuthFlow struct {
	mu       sync.Mutex
	params   []googleauth.AuthorizationParams
	urlErr   error
	tokens   *googleauth.TokenResponse
	exchange []gaExchangeCall
	exchErr  error
}

func (f *gaOAuthFlow) AuthorizationURL(p googleauth.AuthorizationParams) (string, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.urlErr != nil {
		return "", f.urlErr
	}
	f.params = append(f.params, p)
	return "https://accounts.google.com/o/oauth2/v2/auth?state=" + p.State + "&nonce=" + p.Nonce, nil
}

func (f *gaOAuthFlow) ExchangeCode(_ context.Context, code, redirectURI string) (*googleauth.TokenResponse, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.exchErr != nil {
		return nil, f.exchErr
	}
	f.exchange = append(f.exchange, gaExchangeCall{code: code, redirectURI: redirectURI})
	if f.tokens == nil {
		return nil, errors.New("token tiruan tidak diisi")
	}
	salin := *f.tokens
	return &salin, nil
}

func (f *gaOAuthFlow) snapshotParams() []googleauth.AuthorizationParams {
	f.mu.Lock()
	defer f.mu.Unlock()
	return append([]googleauth.AuthorizationParams(nil), f.params...)
}

func (f *gaOAuthFlow) snapshotExchange() []gaExchangeCall {
	f.mu.Lock()
	defer f.mu.Unlock()
	return append([]gaExchangeCall(nil), f.exchange...)
}

// gaStateStore meniru StateProvider dengan isi yang bisa diatur test.
type gaStateStore struct {
	mu      sync.Mutex
	issued  []googleauth.StateData
	states  map[string]googleauth.StateData
	consume map[string]bool
	usage   map[string]int
	err     error
	nextID  int
}

func newGAStateStore() *gaStateStore {
	return &gaStateStore{
		states:  map[string]googleauth.StateData{},
		consume: map[string]bool{},
		usage:   map[string]int{},
	}
}

func (s *gaStateStore) Issue(data googleauth.StateData) (string, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.err != nil {
		return "", s.err
	}
	s.nextID++
	key := "state-" + string(rune('a'+s.nextID))
	s.issued = append(s.issued, data)
	s.states[key] = data
	s.consume[key] = true
	return key, nil
}

func (s *gaStateStore) Consume(state string) (googleauth.StateData, bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.usage[state]++
	if !s.consume[state] {
		return googleauth.StateData{}, false
	}
	delete(s.consume, state) // sekali pakai, sama seperti StateStore asli
	return s.states[state], true
}

func (s *gaStateStore) snapshotIssued() []googleauth.StateData {
	s.mu.Lock()
	defer s.mu.Unlock()
	return append([]googleauth.StateData(nil), s.issued...)
}

func (s *gaStateStore) usesOf(state string) int {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.usage[state]
}

// ─── alat bantu ──────────────────────────────────────────────────────────────

func gaIdentity(email, sub, name, picture string) *googleauth.Identity {
	return &googleauth.Identity{
		Provider:       googleauth.ProviderGoogle,
		ProviderUserID: sub,
		Email:          email,
		EmailVerified:  true,
		Name:           name,
		Picture:        picture,
	}
}

// perakitAuthService merangkai authService dengan tiruan + hasher murah.
func perakitAuthService(repo *gaUserRepo, store SocialAccountStore) AuthService {
	return NewAuthService(repo,
		WithSocialAccountStore(store),
		WithPasswordHasher(func(plain string) (string, error) { return "hash:" + plain, nil }),
	)
}

func codeAppError(t *testing.T, err error) *errorhandler.AppError {
	t.Helper()
	if err == nil {
		t.Fatal("harap error, dapat nil")
	}
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) {
		t.Fatalf("error seharusnya *AppError, dapat %T: %v", err, err)
	}
	return appErr
}

// ─── LoginWithGoogle: kasus (a) tautan sudah ada ─────────────────────────────

func TestLoginWithGoogleExistingLinkIssuesSession(t *testing.T) {
	pasangConfig(t, configGoogle())

	repo := newGAUserRepo()
	owner := repo.seed(&models.User{Name: "Pemilik lama", Email: "lain@altverse.test", Role: "reader"})
	store := newGASocialStore()
	store.seed(googleauth.ProviderGoogle, gaSub, owner.ID)

	svc := perakitAuthService(repo, store)
	result, err := svc.LoginWithGoogle(GoogleLoginInput{
		Provider:       googleauth.ProviderGoogle,
		ProviderUserID: gaSub,
		Email:          "email-baru@altverse.test",
		Name:           "Nama Baru di Google",
		EmailVerified:  true,
	})
	if err != nil {
		t.Fatalf("kasus (a) gagal: %v", err)
	}
	if result.User.ID != owner.ID {
		t.Errorf("user = %d, ingin %d", result.User.ID, owner.ID)
	}
	if result.LinkedNewAccount {
		t.Error("LoginWithGoogle() melaporkan akun baru padahal tautan sudah ada")
	}
	if result.Pair == nil || result.Pair.AccessToken == "" || result.Pair.RefreshToken == "" {
		t.Errorf("token pair tidak lengkap: %+v", result.Pair)
	}

	// Email di id_token TIDAK boleh menimpa usr_users.email: kalau boleh, rotasi
	// email di sisi Google menggeser kunci akun credential kita.
	if result.User.Email != owner.Email {
		t.Errorf("email user berubah jadi %q, ingin tetap %q", result.User.Email, owner.Email)
	}
	if created, refresh := repo.counts(); created != 0 || refresh != 1 {
		t.Errorf("created=%d refresh=%d, ingin 0/1", created, refresh)
	}
	if links := store.allCreated(); len(links) != 0 {
		t.Errorf("tautan baru dibuat %d, ingin 0", len(links))
	}
}

func TestLoginWithGoogleExistingLinkButUserGone(t *testing.T) {
	pasangConfig(t, configGoogle())

	repo := newGAUserRepo()
	store := newGASocialStore()
	// Tautan menunjuk user yang sudah hilang (mis. dihapus admin lewat jalur lain).
	store.seed(googleauth.ProviderGoogle, gaSub, 999)

	svc := perakitAuthService(repo, store)
	_, err := svc.LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true, TosAccepted: true, AgeConfirmed: true})
	appErr := codeAppError(t, err)
	if appErr.Code != 401 {
		t.Errorf("status = %d, ingin 401", appErr.Code)
	}
	if _, refresh := repo.counts(); refresh != 0 {
		t.Error("token diterbitkan untuk user yang tidak ada")
	}
}

func TestLoginWithGoogleSuspendedUserRejected(t *testing.T) {
	pasangConfig(t, configGoogle())

	repo := newGAUserRepo()
	suspended := time.Now().Add(-time.Hour)
	victim := repo.seed(&models.User{Name: "Dibekukan", Email: gaEmail, Role: "reader", DeletedAt: &suspended})
	store := newGASocialStore()
	store.seed(googleauth.ProviderGoogle, gaSub, victim.ID)

	svc := perakitAuthService(repo, store)
	_, err := svc.LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true, TosAccepted: true, AgeConfirmed: true})
	if code := codeAppError(t, err).Code; code != 401 {
		t.Errorf("status = %d, ingin 401 untuk akun nonaktif", code)
	}
	if _, refresh := repo.counts(); refresh != 0 {
		t.Error("sesi diterbitkan untuk akun nonaktif")
	}
}

// ─── Kasus (b): akun reader baru ─────────────────────────────────────────────

func TestLoginWithGoogleCreatesReaderAccount(t *testing.T) {
	pasangConfig(t, configGoogle())

	repo := newGAUserRepo()
	store := newGASocialStore()
	svc := perakitAuthService(repo, store)

	result, err := svc.LoginWithGoogle(GoogleLoginInput{
		Provider:       "", // kosong → dianggap "google"
		ProviderUserID: " " + gaSub + " ",
		Email:          "  " + gaEmail + "  ",
		Name:           "  Pembaca Altverse  ",
		AvatarURL:      "https://lh3.googleusercontent.com/a/avatar",
		EmailVerified:  true,
		TosAccepted:    true,
		AgeConfirmed:   true,
	})
	if err != nil {
		t.Fatalf("kasus (b) gagal: %v", err)
	}
	if !result.LinkedNewAccount {
		t.Error("LinkedNewAccount false padahal akun baru saja dibuat")
	}

	created := repo.allCreated()
	if len(created) != 1 {
		t.Fatalf("user dibuat %d, ingin 1", len(created))
	}
	user := created[0]
	if user.Role != "reader" {
		t.Errorf("role = %q, ingin reader (login sosial tidak boleh menaikkan hak akses)", user.Role)
	}
	if user.Name != "Pembaca Altverse" {
		t.Errorf("name = %q", user.Name)
	}
	// Spasi di ujung dibuang sebelum masuk DB, supaya dua login tidak menghasilkan
	// "abc" dan "abc ".
	if user.Email != gaEmail {
		t.Errorf("email = %q, ingin %q", user.Email, gaEmail)
	}
	if user.AvatarURL == nil || *user.AvatarURL != "https://lh3.googleusercontent.com/a/avatar" {
		t.Errorf("avatar = %v", user.AvatarURL)
	}
	// usr_users.password NOT NULL: harus terisi.
	if user.Password == "" {
		t.Fatal("password kosong padahal kolomnya NOT NULL")
	}

	links := store.allCreated()
	if len(links) != 1 {
		t.Fatalf("tautan dibuat %d, ingin 1", len(links))
	}
	link := links[0]
	if link.Provider != googleauth.ProviderGoogle {
		t.Errorf("provider = %q, ingin %q", link.Provider, googleauth.ProviderGoogle)
	}
	if link.ProviderUserID != gaSub {
		t.Errorf("provider_user_id = %q, ingin sub tanpa spasi", link.ProviderUserID)
	}
	if link.UserID != user.ID {
		t.Errorf("tautan menunjuk user %d, baru dibuat %d", link.UserID, user.ID)
	}
	if link.Email != gaEmail {
		t.Errorf("email tautan = %q", link.Email)
	}
	if result.Pair == nil || result.Pair.AccessToken == "" {
		t.Error("sesi tidak diterbitkan untuk akun baru")
	}
}

func TestLoginWithGoogleDefaultNameWhenProfileIncomplete(t *testing.T) {
	pasangConfig(t, configGoogle())

	repo := newGAUserRepo()
	svc := perakitAuthService(repo, newGASocialStore())
	result, err := svc.LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true, TosAccepted: true, AgeConfirmed: true})
	if err != nil {
		t.Fatalf("login gagal: %v", err)
	}
	// usr_users.name NOT NULL, dan nama kosong dari Google bukan alasan menolak login.
	if result.User.Name != "Pembaca" {
		t.Errorf("name = %q, ingin default \"Pembaca\"", result.User.Name)
	}
	if result.User.AvatarURL != nil {
		t.Errorf("avatar = %q, ingin nil saat Google tidak mengirim picture", *result.User.AvatarURL)
	}
}

// TestLoginWithGooglePasswordIsUnusablePlainPassword adalah alasan kolom password
// diisi sama sekali: usr_users.password NOT NULL. Nilainya hash bcrypt dari 32 byte
// crypto/rand, sehingga tidak ada kata sandi dunia nyata yang bisa masuk akun ini.
func TestLoginWithGooglePasswordIsUnusablePlainPassword(t *testing.T) {
	pasangConfig(t, configGoogle())

	repo := newGAUserRepo()
	svc := NewAuthService(repo, WithSocialAccountStore(newGASocialStore())) // bcrypt asli (default hasher)

	result, err := svc.LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true, TosAccepted: true, AgeConfirmed: true})
	if err != nil {
		t.Fatalf("login gagal: %v", err)
	}
	user := repo.allCreated()[0]

	if !strings.HasPrefix(user.Password, "$2") || len(user.Password) < 60 {
		t.Errorf("password = %q, ingin hash bcrypt", user.Password)
	}
	// Password hasil hash random tidak boleh cocok dengan nilai apa pun yang
	// bisa ditebak orang luar.
	for _, tebakan := range []string{gaEmail, result.User.Name, "", "password123", "google", "12345678"} {
		if helper.CheckPassword(user.Password, tebakan) {
			t.Errorf("akun Google bisa masuk dengan kata sandi %q", tebakan)
		}
	}
	// Dan jalur login kata sandi biasa benar-benar menutup akun ini.
	if _, _, err := svc.Login(LoginInput{Email: gaEmail, Password: "password123"}); err == nil {
		t.Error("login kata sandi seharusnya mustahil untuk akun Google")
	}
}

// ─── Kasus (c): email sudah dipakai akun credential ──────────────────────────

func TestLoginWithGoogleRefusesToHijackCredentialEmailByDefault(t *testing.T) {
	pasangConfig(t, configGoogle()) // GoogleLinkExistingEmail default false

	repo := newGAUserRepo()
	owner := repo.seed(&models.User{
		Name: "Pemilik Credential", Email: gaEmail, Role: "reader",
		Password: "hash-lama", Coins: 5000,
	})
	store := newGASocialStore()
	svc := perakitAuthService(repo, store)

	result, err := svc.LoginWithGoogle(GoogleLoginInput{
		Provider: googleauth.ProviderGoogle, ProviderUserID: "sub-orang-lain", Email: gaEmail,
		Name: "Penyerang", EmailVerified: true,
	})
	if result != nil {
		t.Error("sesi tetap dikembalikan padahal email sudah dimiliki akun lain")
	}
	appErr := codeAppError(t, err)
	if appErr.Code != 403 {
		t.Errorf("status = %d, ingin 403", appErr.Code)
	}
	if !errors.Is(err, ErrEmailOwnedByCredential) {
		t.Errorf("error tidak membungkus sentinel: %v", err)
	}
	// Pesan wajib memberi jalan keluar, bukan sekadar menolak.
	for _, kata := range []string{"kata sandi", "tautkan"} {
		if !strings.Contains(strings.ToLower(appErr.Message), kata) {
			t.Errorf("pesan %q tidak memuat %q", appErr.Message, kata)
		}
	}

	// Tidak ada efek samping sama sekali: tidak ditautkan, tidak dibuat, tidak ada sesi.
	if links := store.allCreated(); len(links) != 0 {
		t.Errorf("tautan dibuat %d, ingin 0", len(links))
	}
	if created, refresh := repo.counts(); created != 0 || refresh != 0 {
		t.Errorf("created=%d refresh=%d, ingin 0/0", created, refresh)
	}
	if p := repo.mustGet(t, owner.ID); p.Coins != 5000 || p.Name != "Pemilik Credential" {
		t.Error("akun credential berubah setelah penolakan")
	}
}

func TestLoginWithGoogleLinksCredentialEmailWhenFlagOn(t *testing.T) {
	cfg := configGoogle()
	cfg.GoogleLinkExistingEmail = true
	pasangConfig(t, cfg)

	repo := newGAUserRepo()
	owner := repo.seed(&models.User{Name: "Pemilik Credential", Email: gaEmail, Role: "reader", Password: "hash-lama"})
	store := newGASocialStore()
	svc := perakitAuthService(repo, store)

	result, err := svc.LoginWithGoogle(GoogleLoginInput{
		Provider: googleauth.ProviderGoogle, ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true,
	})
	if err != nil {
		t.Fatalf("saklar menyala tapi login ditolak: %v", err)
	}
	if result.User.ID != owner.ID {
		t.Errorf("sesi untuk user %d, ingin %d", result.User.ID, owner.ID)
	}
	if result.LinkedNewAccount {
		t.Error("akun yang sudah ada dilaporkan sebagai akun baru")
	}
	links := store.allCreated()
	if len(links) != 1 || links[0].UserID != owner.ID || links[0].ProviderUserID != gaSub {
		t.Errorf("tautan saklar menyala tidak benar: %+v", links)
	}
	if created, _ := repo.counts(); created != 0 {
		t.Error("user baru dibuat padahal email sudah ada")
	}
}

func TestLoginWithGoogleFlagOnStillRefusesSuspendedEmailOwner(t *testing.T) {
	cfg := configGoogle()
	cfg.GoogleLinkExistingEmail = true
	pasangConfig(t, cfg)

	repo := newGAUserRepo()
	suspended := time.Now().Add(-time.Hour)
	repo.seed(&models.User{Name: "Dibekukan", Email: gaEmail, Role: "reader", DeletedAt: &suspended})
	store := newGASocialStore()
	svc := perakitAuthService(repo, store)

	_, err := svc.LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true, TosAccepted: true, AgeConfirmed: true})
	if code := codeAppError(t, err).Code; code != 401 {
		t.Errorf("status = %d, ingin 401", code)
	}
	// Yang penting: tautan tidak terbentuk, jadi akun beku tidak perlahan punya
	// jalan masuk lewat Google.
	if links := store.allCreated(); len(links) != 0 {
		t.Errorf("tautan dibuat %d, ingin 0", len(links))
	}
}

// ─── Input & dependensi yang hilang ──────────────────────────────────────────

func TestLoginWithGoogleRequiresStore(t *testing.T) {
	pasangConfig(t, configGoogle())

	svc := NewAuthService(newGAUserRepo(), WithPasswordHasher(func(p string) (string, error) { return "hash:" + p, nil }))
	_, err := svc.LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true, TosAccepted: true, AgeConfirmed: true})
	if code := codeAppError(t, err).Code; code != 503 {
		t.Errorf("status = %d, ingin 503 saat store tautan belum dirangkai", code)
	}
}

func TestLoginWithGoogleRequiresSubAndEmail(t *testing.T) {
	pasangConfig(t, configGoogle())

	svc := perakitAuthService(newGAUserRepo(), newGASocialStore())
	for name, in := range map[string]GoogleLoginInput{
		"tanpa sub":   {ProviderUserID: "", Email: gaEmail, EmailVerified: true},
		"sub spasi":   {ProviderUserID: "   ", Email: gaEmail, EmailVerified: true},
		"tanpa email": {ProviderUserID: gaSub, Email: "", EmailVerified: true},
		"email spasi": {ProviderUserID: gaSub, Email: "  ", EmailVerified: true},
	} {
		if _, err := svc.LoginWithGoogle(in); codeAppError(t, err).Code != 401 {
			t.Errorf("%s: ingin 401", name)
		}
	}
}

func TestLoginWithGoogleRepositoryFailuresAreFiveHundred(t *testing.T) {
	pasangConfig(t, configGoogle())

	boom := errors.New("koneksi database putus")

	// Gagal memeriksa tautan.
	store := newGASocialStore()
	store.findErr = boom
	svc := perakitAuthService(newGAUserRepo(), store)
	if code := codeAppError(t, mustLogin(svc)).Code; code != 500 {
		t.Errorf("find tautan gagal: status salah")
	}

	// Gagal memeriksa email.
	repo := newGAUserRepo()
	repo.findEmailErr = boom
	svc = perakitAuthService(repo, newGASocialStore())
	if code := codeAppError(t, mustLogin(svc)).Code; code != 500 {
		t.Errorf("find email gagal: status salah")
	}

	// Gagal membuat user → tidak boleh ada tautan menggantung.
	repo = newGAUserRepo()
	repo.createErr = boom
	store = newGASocialStore()
	svc = perakitAuthService(repo, store)
	err := mustLogin(svc)
	if codeAppError(t, err).Code != 500 {
		t.Errorf("create user gagal: status salah")
	}
	if links := store.allCreated(); len(links) != 0 {
		t.Error("tautan dibuat walau user gagal dibuat")
	}

	// Gagal membuat tautan → tidak ada sesi, user memang sudah terbentuk.
	repo = newGAUserRepo()
	store = newGASocialStore()
	store.createErr = boom
	svc = perakitAuthService(repo, store)
	result, err := svc.LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true, TosAccepted: true, AgeConfirmed: true})
	if codeAppError(t, err).Code != 500 {
		t.Errorf("create tautan gagal: status salah")
	}
	if result != nil {
		t.Error("sesi tetap dikirim padahal tautan gagal dibuat")
	}
	if _, refresh := repo.counts(); refresh != 0 {
		t.Error("refresh token tersimpan walau login gagal")
	}
}

func mustLogin(svc AuthService) error {
	_, err := svc.LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true, TosAccepted: true, AgeConfirmed: true})
	return err
}

func TestLoginWithGoogleFindByIDInfrastructureErrorIsFiveHundred(t *testing.T) {
	pasangConfig(t, configGoogle())

	repo := newGAUserRepo()
	store := newGASocialStore()
	store.seed(googleauth.ProviderGoogle, gaSub, 1)
	repo.findByIDErr = errors.New("timeout")

	svc := perakitAuthService(repo, store)
	if code := codeAppError(t, mustLogin(svc)).Code; code != 500 {
		t.Errorf("status = %d, ingin 500 (bukan 401: ini gangguan kita, bukan salah user)", code)
	}
}

// ─── GoogleAuthService: perangkaian config → verifier → keputusan akun ───────

func TestNewGoogleAuthServiceReportsDisabledWithoutCredentials(t *testing.T) {
	pasangConfig(t, &config.Config{
		AppURL: "https://altverse.test", JWTSecret: "kunci-jwt-test-yang-cukup-panjang-buat-test",
		JWTAccessExpMinutes: 15, JWTRefreshExpDays: 7,
	})

	repo := newGAUserRepo()
	svc := NewGoogleAuthService(config.App, perakitAuthService(repo, newGASocialStore()))

	if svc.Enabled() {
		t.Fatal("Enabled() true padahal tidak ada client id")
	}
	for name, call := range map[string]func() error{
		"SignInWithIDToken": func() error {
			_, err := svc.SignInWithIDToken(context.Background(), "token-apa-adanya")
			return err
		},
		"BeginAuthorization": func() error {
			_, _, err := svc.BeginAuthorization("")
			return err
		},
		"CompleteAuthorization": func() error {
			_, err := svc.CompleteAuthorization(context.Background(), "code", "state")
			return err
		},
	} {
		if code := codeAppError(t, call()).Code; code != 503 {
			t.Errorf("%s: status = %d, ingin 503", name, code)
		}
	}

	// Pra-pengambilan kunci tidak menyentuh apa pun saat fitur mati.
	if err := svc.WarmUp(context.Background()); !errors.Is(err, googleauth.ErrNotConfigured) {
		t.Errorf("WarmUp = %v, ingin ErrNotConfigured", err)
	}
	svc.WarmUpAsync() // tidak boleh panic / spawn goroutine jaringan

	// Config nil (mis. rakitan test) juga harus mati rapi, bukan panic.
	svcNil := NewGoogleAuthService(nil, perakitAuthService(repo, newGASocialStore()))
	if svcNil.Enabled() {
		t.Error("config nil seharusnya fitur mati")
	}
	if code := codeAppError(t, func() error {
		_, err := svcNil.SignInWithIDToken(context.Background(), "x")
		return err
	}()).Code; code != 503 {
		t.Error("config nil: SignInWithIDToken seharusnya 503")
	}
}

func TestNewGoogleAuthServiceEnabledWithClientIDOnly(t *testing.T) {
	cfg := configGoogle()
	cfg.GoogleClientSecret = "" // hanya login mobile yang bisa hidup
	pasangConfig(t, cfg)

	svc := NewGoogleAuthService(cfg, perakitAuthService(newGAUserRepo(), newGASocialStore()))
	if !svc.Enabled() {
		t.Fatal("client id terisi seharusnya fitur hidup (login mobile)")
	}
	// Alur web butuh secret: gagal tertutup dengan pesan yang menyebut sebabnya.
	_, _, err := svc.BeginAuthorization("")
	appErr := codeAppError(t, err)
	if appErr.Code != 503 {
		t.Errorf("status = %d, ingin 503 untuk alur web", appErr.Code)
	}
	if !strings.Contains(appErr.Message, "GOOGLE_CLIENT_SECRET") {
		t.Errorf("pesan %q tidak menyebut kunci env yang kurang", appErr.Message)
	}
	if _, err := svc.CompleteAuthorization(context.Background(), "code", "state"); codeAppError(t, err).Code != 503 {
		t.Error("CompleteAuthorization tanpa secret seharusnya 503")
	}

	// WarmUp hanya berarti untuk verifier asli; lewat jalur ini verifier nyata
	// dibuat dan menunjuk URL JWKS Google - jadi TIDAK dipanggil di test (tanpa
	// jaringan). Cukup pastikan tipe-assertion-nya benar:
	if _, ok := svc.(*googleAuthService).verifier.(*googleauth.Verifier); !ok {
		t.Error("verifier riil tidak terpasang padahal client id ada")
	}
}

func TestGoogleAuthServiceSignInMapsFieldsAndErrors(t *testing.T) {
	pasangConfig(t, configGoogle())

	repo := newGAUserRepo()
	store := newGASocialStore()
	verifier := &gaVerifier{identity: gaIdentity(gaEmail, gaSub, "Pembaca Altverse", "https://lh3.googleusercontent.com/a/avatar")}
	svc := NewGoogleAuthService(&config.Config{
		JWTSecret: config.App.JWTSecret, JWTAccessExpMinutes: 15, JWTRefreshExpDays: 7, GoogleClientID: gaWebClientID,
	}, perakitAuthService(repo, store), WithGoogleVerifier(verifier))

	result, err := svc.(*googleAuthService).SignInWithConsent(context.Background(), "id-token-dari-sdk", GoogleSignupConsent{TosAccepted: true, AgeConfirmed: true})
	if err != nil {
		t.Fatalf("signIn gagal: %v", err)
	}
	if result.User.Email != gaEmail || result.User.Name != "Pembaca Altverse" {
		t.Errorf("identity tidak diteruskan ke keputusan akun: %+v", result.User)
	}
	if result.User.AvatarURL == nil || *result.User.AvatarURL == "" {
		t.Error("picture dari Google tidak menjadi avatar_url")
	}
	if !result.LinkedNewAccount {
		t.Error("akun baru seharusnya ditandai")
	}

	tokens, nonces, optCounts := verifier.calls()
	if len(tokens) != 1 || tokens[0] != "id-token-dari-sdk" {
		t.Errorf("token yang diverifikasi = %q", tokens)
	}
	// Jalur mobile TIDAK memakai nonce: SDK Google yang memintanya, bukan kita.
	if optCounts[0] != 0 || nonces[0] != "" {
		t.Errorf("jalur mobile mengirim opsi nonce: %v / %q", optCounts, nonces)
	}

	// Pemetaan error verifier → status.
	cases := map[string]struct {
		verifierErr error
		want        int
	}{
		"token salah":         {fmt.Errorf("%w: tanda tangan tidak cocok", googleauth.ErrInvalidIDToken), 401},
		"kunci mati":          {fmt.Errorf("%w: endpoint tidak dapat dijangkau", googleauth.ErrKeysUnavailable), 503},
		"belum dikonfigurasi": {googleauth.ErrNotConfigured, 503},
		"error asing":         {errors.New("sesuatu yang aneh"), 401},
	}
	for name, tc := range cases {
		verifier := &gaVerifier{err: tc.verifierErr}
		svc := NewGoogleAuthService(config.App, perakitAuthService(repo, store), WithGoogleVerifier(verifier))
		_, err := svc.SignInWithIDToken(context.Background(), "x")
		if code := codeAppError(t, err).Code; code != tc.want {
			t.Errorf("%s: status = %d, ingin %d", name, code, tc.want)
		}
	}
}

func TestGoogleAuthServiceNilIdentityGuard(t *testing.T) {
	pasangConfig(t, configGoogle())

	// signIn() adalah satu-satunya tempat identity bertemu keputusan akun: nil
	// harus jadi 401, bukan panic.
	svc := NewGoogleAuthService(config.App, perakitAuthService(newGAUserRepo(), newGASocialStore()),
		WithGoogleVerifier(&gaVerifier{}))
	servis := svc.(*googleAuthService)
	_, err := servis.signIn(context.Background(), nil)
	if code := codeAppError(t, err).Code; code != 401 {
		t.Errorf("status = %d, ingin 401", code)
	}
}

// BeginAuthorization harus menerbitkan nonce DAN mengirimnya ke URL authorize.
// Kalau nonce hanya tercatat di state store, CompleteAuthorization menuntut nonce
// yang tidak pernah diminta Google dan seluruh alur web mati - dengan pesan error
// yang terlihat seperti "token tidak valid", bukan seperti konfigurasi yang salah.
func TestGoogleAuthServiceBeginAuthorizationPlumbsStateNonceAndRedirect(t *testing.T) {
	pasangConfig(t, configGoogle())

	states := newGAStateStore()
	flow := &gaOAuthFlow{}
	svc := NewGoogleAuthService(configGoogle(), perakitAuthService(newGAUserRepo(), newGASocialStore()),
		WithGoogleVerifier(&gaVerifier{}), WithGoogleOAuth(flow, states))

	url, state, err := svc.BeginAuthorization("pembaca@altverse.test")
	if err != nil {
		t.Fatalf("BeginAuthorization: %v", err)
	}
	if url == "" || state == "" {
		t.Fatalf("url/state kosong: %q / %q", url, state)
	}

	issued := states.snapshotIssued()
	if len(issued) != 1 {
		t.Fatalf("state diterbitkan %d kali, ingin 1", len(issued))
	}
	if issued[0].Nonce == "" {
		t.Fatal("nonce tidak diterbitkan bersama state")
	}
	// redirect_uri tercatat: penukaran code memakai nilai yang sama persis.
	if issued[0].RedirectURI != configGoogle().GoogleCallbackURL() {
		t.Errorf("redirect_uri = %q, ingin %q", issued[0].RedirectURI, configGoogle().GoogleCallbackURL())
	}

	params := flow.snapshotParams()
	if len(params) != 1 {
		t.Fatalf("AuthorizationURL dipanggil %d kali", len(params))
	}
	if params[0].State != state {
		t.Errorf("state di URL = %q, ingin %q", params[0].State, state)
	}
	if params[0].Nonce != issued[0].Nonce {
		t.Errorf("nonce di URL = %q, ingin %q (nonce tidak diteruskan → alur web pasti gagal)",
			params[0].Nonce, issued[0].Nonce)
	}
	if params[0].LoginHint != "pembaca@altverse.test" {
		t.Errorf("login_hint = %q", params[0].LoginHint)
	}

	// Saklar alur: tanpa GOOGLE_CLIENT_SECRET klien OAuth tidak dibuat (penukaran
	// code pasti ditolak Google), jadi BeginAuthorization harus 503 dengan pesan
	// khusus alur - bukan membangun URL yang ujungnya gagal.
	tanpaSecret := configGoogle()
	tanpaSecret.GoogleClientSecret = ""
	svcTanpaAlur := NewGoogleAuthService(tanpaSecret, perakitAuthService(newGAUserRepo(), newGASocialStore()),
		WithGoogleVerifier(&gaVerifier{}))
	if code := codeAppError(t, func() error { _, _, err := svcTanpaAlur.BeginAuthorization(""); return err }()).Code; code != 503 {
		t.Error("BeginAuthorization tanpa alur oauth seharusnya 503")
	}

	// Kegagalan state/URL juga tertangkap sebagai 500, bukan lolos diam-diam.
	svcErr := NewGoogleAuthService(configGoogle(), perakitAuthService(newGAUserRepo(), newGASocialStore()),
		WithGoogleVerifier(&gaVerifier{}), WithGoogleOAuth(&gaOAuthFlow{urlErr: errors.New("rusak")}, newGAStateStore()))
	if _, _, err := svcErr.BeginAuthorization(""); codeAppError(t, err).Code != 500 {
		t.Error("AuthorizationURL gagal seharusnya 500")
	}
	svcErrState := NewGoogleAuthService(configGoogle(), perakitAuthService(newGAUserRepo(), newGASocialStore()),
		WithGoogleVerifier(&gaVerifier{}), WithGoogleOAuth(&gaOAuthFlow{}, &gaStateStore{err: errors.New("penuh")}))
	if _, _, err := svcErrState.BeginAuthorization(""); codeAppError(t, err).Code != 500 {
		t.Error("Issue state gagal seharusnya 500")
	}
}

// CompleteAuthorization: state sekali pakai, nonce tercatat diteruskan ke verifier,
// dan redirect URI hasil state yang dipakai menukar code.
func TestGoogleAuthServiceCompleteAuthorizationUsesRecordedNonce(t *testing.T) {
	pasangConfig(t, configGoogle())

	const recordedNonce = "nonce-yang-tersimpan-bersama-state"
	const boundRedirect = "https://altverse.test/api/v1/auth/google/callback"

	states := newGAStateStore()
	stateKey, err := states.Issue(googleauth.StateData{RedirectURI: boundRedirect, Nonce: recordedNonce})
	if err != nil {
		t.Fatalf("Issue: %v", err)
	}
	flow := &gaOAuthFlow{tokens: &googleauth.TokenResponse{IDToken: "id-token-hasil-callback"}}
	verifier := &gaVerifier{identity: gaIdentity(gaEmail, gaSub, "Pembaca", "")}
	repo, store := newGAUserRepo(), newGASocialStore()
	owner := repo.seed(&models.User{Name: "Pembaca", Email: gaEmail, Role: "reader"})
	store.seed(googleauth.ProviderGoogle, gaSub, owner.ID)
	svc := NewGoogleAuthService(configGoogle(), perakitAuthService(repo, store),
		WithGoogleVerifier(verifier), WithGoogleOAuth(flow, states))

	result, err := svc.CompleteAuthorization(context.Background(), "KODE-CALLBACK", stateKey)
	if err != nil {
		t.Fatalf("CompleteAuthorization: %v", err)
	}
	if result.User.Email != gaEmail {
		t.Errorf("sesi untuk email %q", result.User.Email)
	}

	// redirect_uri yang dipakai tukar = yang tercatat saat state diterbitkan.
	calls := flow.snapshotExchange()
	if len(calls) != 1 || calls[0].code != "KODE-CALLBACK" || calls[0].redirectURI != boundRedirect {
		t.Errorf("ExchangeCode dipanggil %+v", calls)
	}
	// nonce yang tersimpan benar-benar dituntut ke verifier.
	_, nonces, optCounts := verifier.calls()
	if optCounts[0] != 1 || nonces[0] != recordedNonce {
		t.Errorf("nonce ke verifier = %q (jumlah opsi %d), ingin %q/1", nonces[0], optCounts[0], recordedNonce)
	}

	// Replay state: ditolak 403 dan tidak menukar code kedua kali.
	_, err = svc.CompleteAuthorization(context.Background(), "KODE-CALLBACK", stateKey)
	if code := codeAppError(t, err).Code; code != 403 {
		t.Errorf("replay state: status = %d, ingin 403", code)
	}
	if len(flow.snapshotExchange()) != 1 {
		t.Error("code ditukar lagi walau state sudah tidak dikenali")
	}

	// Code kosong → 400, dan state TIDAK dikonsumsi sebelum code ada.
	states2 := newGAStateStore()
	key2, _ := states2.Issue(googleauth.StateData{Nonce: "n"})
	svc2 := NewGoogleAuthService(configGoogle(), perakitAuthService(newGAUserRepo(), newGASocialStore()),
		WithGoogleVerifier(verifier), WithGoogleOAuth(flow, states2))
	if code := codeAppError(t, func() error {
		_, err := svc2.CompleteAuthorization(context.Background(), "  ", key2)
		return err
	}()).Code; code != 400 {
		t.Error("code kosong seharusnya 400")
	}
	if _, ok := states2.Consume(key2); !ok {
		t.Error("state dikonsumsi padahal permintaan ditolak lebih dulu")
	}
}

func TestGoogleAuthServiceCompleteAuthorizationMapsExchangeErrors(t *testing.T) {
	pasangConfig(t, configGoogle())

	for name, tc := range map[string]struct {
		exchErr error
		want    int
	}{
		"google menolak":      {fmt.Errorf("menukar code: google menolak permintaan (%s)", "invalid_grant"), 401},
		"kunci mati":          {fmt.Errorf("%w: endpoint kunci tidak dapat dijangkau", googleauth.ErrKeysUnavailable), 503},
		"belum dikonfigurasi": {googleauth.ErrNotConfigured, 503},
	} {
		states := newGAStateStore()
		key, _ := states.Issue(googleauth.StateData{Nonce: "n"})
		svc := NewGoogleAuthService(configGoogle(), perakitAuthService(newGAUserRepo(), newGASocialStore()),
			WithGoogleVerifier(&gaVerifier{identity: gaIdentity(gaEmail, gaSub, "Pembaca", "")}),
			WithGoogleOAuth(&gaOAuthFlow{exchErr: tc.exchErr}, states))
		_, err := svc.CompleteAuthorization(context.Background(), "KODE", key)
		if code := codeAppError(t, err).Code; code != tc.want {
			t.Errorf("%s: status = %d, ingin %d", name, code, tc.want)
		}
	}
}

func TestGoogleAuthServiceDisabledWhenVerifierMissing(t *testing.T) {
	pasangConfig(t, configGoogle())

	// Enabled() menuntut DUA-duanya: saklar config dan verifier terpasang. Kasus
	// verifier hilang memang bisa terjadi (NewVerifier gagal saat rakit), jadi
	// gabungan ini diuji langsung, bukan lewat constructor.
	tanpaVerifier := &googleAuthService{enabled: true}
	if tanpaVerifier.Enabled() {
		t.Error("Enabled() true tanpa verifier")
	}
	// Opsi nil harus aman (dipakai pemanggil yang menyuntik bersyarat).
	svcNilOpts := NewGoogleAuthService(nil, perakitAuthService(newGAUserRepo(), newGASocialStore()), nil)
	if svcNilOpts.Enabled() {
		t.Error("config nil + opsi nil seharusnya tidak menyalakan fitur")
	}
	// WarmUp lewat verifier tiruan: bukan *googleauth.Verifier → tidak ada jaringan.
	warm := NewGoogleAuthService(configGoogle(), perakitAuthService(newGAUserRepo(), newGASocialStore()),
		WithGoogleVerifier(&gaVerifier{}))
	if err := warm.WarmUp(context.Background()); !errors.Is(err, googleauth.ErrNotConfigured) {
		t.Errorf("WarmUp verifier tiruan = %v", err)
	}
}

// ─── pembuatan akun + tautan atomik ──────────────────────────────────────────

// gaTxSocialStore meniru store produksi yang membuat user + tautan dalam satu
// transaksi. txErr mensimulasikan kegagalan transaksi (mis. unique index
// provider+sub kalah balapan): TIDAK ada user yang bertahan, persis seperti
// ROLLBACK. raceWinner mensimulasikan request lain yang transaksinya baru
// COMMIT setelah pemeriksaan awal kita: user + tautannya muncul bersamaan
// saat transaksi kita gagal, bukan sebelumnya.
type gaTxSocialStore struct {
	*gaSocialStore
	repo       *gaUserRepo
	txErr      error
	raceWinner *models.User
	txAttempts int
}

func newGATxSocialStore(repo *gaUserRepo) *gaTxSocialStore {
	return &gaTxSocialStore{gaSocialStore: newGASocialStore(), repo: repo}
}

func (s *gaTxSocialStore) CreateUserWithSocialAccount(user *models.User, account *models.SocialAccount) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.txAttempts++
	if s.txErr != nil {
		if s.raceWinner != nil {
			winner := s.repo.seed(s.raceWinner)
			s.bySub[account.Provider+"|"+account.ProviderUserID] = &models.SocialAccount{
				UserID:         winner.ID,
				Provider:       account.Provider,
				ProviderUserID: account.ProviderUserID,
				Email:          account.Email,
			}
			s.findErr = nil
		}
		return s.txErr
	}
	if err := s.repo.Create(user); err != nil {
		return err
	}
	account.UserID = user.ID
	account.ID = uint64(len(s.created) + 1)
	s.created = append(s.created, account)
	s.bySub[account.Provider+"|"+account.ProviderUserID] = account
	s.findErr = nil
	return nil
}

func TestLoginWithGoogleAtomicCreatePersistsUserAndLink(t *testing.T) {
	pasangConfig(t, configGoogle())

	repo := newGAUserRepo()
	store := newGATxSocialStore(repo)
	svc := perakitAuthService(repo, store)

	result, err := svc.LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, Name: "Pembaca", EmailVerified: true, TosAccepted: true, AgeConfirmed: true})
	if err != nil {
		t.Fatalf("kasus (b) lewat transaksi gagal: %v", err)
	}
	if !result.LinkedNewAccount {
		t.Error("LinkedNewAccount false padahal akun baru dibuat")
	}
	if store.txAttempts != 1 {
		t.Errorf("transaksi dipanggil %d kali, ingin 1", store.txAttempts)
	}
	created := repo.allCreated()
	links := store.allCreated()
	if len(created) != 1 || len(links) != 1 {
		t.Fatalf("user=%d tautan=%d, ingin 1 dan 1", len(created), len(links))
	}
	if links[0].UserID != created[0].ID {
		t.Errorf("tautan menunjuk user %d, ingin %d", links[0].UserID, created[0].ID)
	}
	if result.Pair == nil || result.Pair.AccessToken == "" {
		t.Error("sesi tidak diterbitkan")
	}
}

func TestLoginWithGoogleAtomicCreateRollsBackOnLinkFailure(t *testing.T) {
	pasangConfig(t, configGoogle())

	repo := newGAUserRepo()
	store := newGATxSocialStore(repo)
	store.txErr = errors.New("duplicate key uq_social_accounts_provider_sub")
	svc := perakitAuthService(repo, store)

	result, err := svc.LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true, TosAccepted: true, AgeConfirmed: true})
	if codeAppError(t, err).Code != 500 {
		t.Errorf("status = %d, ingin 500", codeAppError(t, err).Code)
	}
	if result != nil {
		t.Error("sesi diterbitkan padahal transaksi gagal")
	}
	// Inti perbaikan: tidak ada akun yatim tanpa tautan (dan tanpa cara masuk).
	if created, _ := repo.counts(); created != 0 {
		t.Errorf("user bertahan %d setelah rollback, ingin 0", created)
	}
	if links := store.allCreated(); len(links) != 0 {
		t.Errorf("tautan bertahan %d setelah rollback, ingin 0", len(links))
	}
	if _, refresh := repo.counts(); refresh != 0 {
		t.Error("refresh token tersimpan walau login gagal")
	}
}

func TestLoginWithGoogleConcurrentSameSubUsesWinnerLink(t *testing.T) {
	pasangConfig(t, configGoogle())

	repo := newGAUserRepo()
	store := newGATxSocialStore(repo)
	store.txErr = errors.New("duplicate key uq_social_accounts_provider_sub")
	store.raceWinner = &models.User{ID: 55, Name: "Pemenang", Email: gaEmail, Password: "hash:x", Role: "reader"}
	svc := perakitAuthService(repo, store)

	result, err := svc.LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true, TosAccepted: true, AgeConfirmed: true})
	if err != nil {
		t.Fatalf("balapan sub sama seharusnya masuk lewat tautan pemenang: %v", err)
	}
	if result.User.ID != 55 {
		t.Errorf("sesi untuk user %d, ingin pemenang 55", result.User.ID)
	}
	if result.LinkedNewAccount {
		t.Error("LinkedNewAccount true padahal akun sudah dibuat request lain")
	}
	if created, _ := repo.counts(); created != 0 {
		t.Errorf("user baru dibuat %d, ingin 0 (rollback kalah balapan)", created)
	}
}

func TestLoginWithGoogleConcurrentSameSubSuspendedWinnerRejected(t *testing.T) {
	pasangConfig(t, configGoogle())

	now := time.Now()
	repo := newGAUserRepo()
	store := newGATxSocialStore(repo)
	store.txErr = errors.New("duplicate key uq_social_accounts_provider_sub")
	store.raceWinner = &models.User{ID: 56, Name: "Dinonaktifkan", Email: gaEmail, Password: "hash:x", Role: "reader", DeletedAt: &now}
	svc := perakitAuthService(repo, store)

	_, err := svc.LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true, TosAccepted: true, AgeConfirmed: true})
	if codeAppError(t, err).Code != 401 {
		t.Errorf("status = %d, ingin 401 untuk pemenang yang dinonaktifkan", codeAppError(t, err).Code)
	}
}

func TestEmailOwnedByCredentialCarriesErrorCode(t *testing.T) {
	err := newEmailOwnedByCredentialError()
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) {
		t.Fatalf("harap AppError, dapat %T", err)
	}
	if appErr.ErrorCode != "email_requires_password" {
		t.Fatalf("ErrorCode = %q, ingin email_requires_password", appErr.ErrorCode)
	}
}

func TestLinkGoogleAndStatusLifecycle(t *testing.T) {
	pasangConfig(t, configGoogle())

	repo := newGAUserRepo()
	owner := repo.seed(&models.User{Name: "Pemilik Sandi", Email: "owner@altverse.test", Role: "reader"})
	other := repo.seed(&models.User{Name: "Orang Lain", Email: "other@altverse.test", Role: "reader"})
	store := newGASocialStore()
	svc := perakitAuthService(repo, store)

	if st, err := svc.GetGoogleLinkStatus(owner.ID); err != nil || st != nil {
		t.Fatalf("awal harusnya belum tertaut (st=%v, err=%v)", st, err)
	}

	acc, err := svc.LinkGoogle(owner.ID, GoogleLoginInput{
		Provider: ProviderGoogle, ProviderUserID: "sub-link-1", Email: "g-owner@gmail.com",
	})
	if err != nil || acc == nil || acc.UserID != owner.ID {
		t.Fatalf("link pertama gagal: acc=%v err=%v", acc, err)
	}

	if st, err := svc.GetGoogleLinkStatus(owner.ID); err != nil || st == nil || st.Email != "g-owner@gmail.com" {
		t.Fatalf("status sesudah link salah: st=%v err=%v", st, err)
	}

	// Idempotent untuk pemilik & sub sama
	accAgain, err := svc.LinkGoogle(owner.ID, GoogleLoginInput{
		Provider: ProviderGoogle, ProviderUserID: "sub-link-1", Email: "g-owner@gmail.com",
	})
	if err != nil || accAgain == nil {
		t.Fatalf("link idempoten harus sukses: err=%v", err)
	}

	// Konflik jika sub dipakai user lain
	_, err = svc.LinkGoogle(other.ID, GoogleLoginInput{
		Provider: ProviderGoogle, ProviderUserID: "sub-link-1", Email: "g-owner@gmail.com",
	})
	if code := codeAppError(t, err).Code; code != 409 {
		t.Fatalf("konflik sub user lain harus 409, dapat %d", code)
	}

	// Konflik jika owner coba menautkan sub kedua yang berbeda
	_, err = svc.LinkGoogle(owner.ID, GoogleLoginInput{
		Provider: ProviderGoogle, ProviderUserID: "sub-link-2", Email: "g-owner2@gmail.com",
	})
	if code := codeAppError(t, err).Code; code != 409 {
		t.Fatalf("konflik sub kedua pada user sama harus 409, dapat %d", code)
	}
}

func TestLoginWithGoogleNormalizesEmailAndMarksSignupRequired(t *testing.T) {
	pasangConfig(t, configGoogle())
	repo := newGAUserRepo()
	store := newGASocialStore()
	svc := NewAuthService(repo, WithSocialAccountStore(store))

	// Unregistered Google account on explicit Login returns 403 signup_required.
	signupFalse := false
	_, err := svc.LoginWithGoogle(GoogleLoginInput{
		ProviderUserID: "sub-unregistered",
		Email:          "Reader@Example.COM",
		EmailVerified:  true,
		Signup:         &signupFalse,
	})
	if appErr := codeAppError(t, err); appErr.Code != 403 || appErr.ErrorCode != "signup_required" {
		t.Fatalf("expected 403 signup_required, got code=%d errorCode=%q", appErr.Code, appErr.ErrorCode)
	}

	// Register via password normalizes stored email to lowercase and allows mixed-case Login.
	user, _, err := svc.Register(RegisterInput{
		Name:         "Case User",
		Email:        " MixedCase@Altverse.Test ",
		Password:     "password123",
		TosAccepted:  true,
		AgeConfirmed: true,
	})
	if err != nil {
		t.Fatalf("Register failed: %v", err)
	}
	if user.Email != "mixedcase@altverse.test" {
		t.Fatalf("stored Email = %q, want lowercase", user.Email)
	}
	if _, _, err := svc.Login(LoginInput{Email: "MIXEDCASE@altverse.test", Password: "password123"}); err != nil {
		t.Fatalf("case-insensitive Login failed: %v", err)
	}
}
