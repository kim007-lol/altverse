package services

// Layanan Google Sign-In: mengubah id_token Google yang sudah terbukti tanda
// tangannya menjadi sesi AU Reader.
//
// Pembagian kerja sengaja tipis:
//
//	pkg/googleauth  → verifikasi kripto + HTTP OAuth (tanpa knowledge tentang DB)
//	googleAuthService (file ini) → perangkai: config → verifier → identity
//	authService.LoginWithGoogle (auth_service.go) → keputusan akun (tautan/baru/tolak)
//
// Pemisahan itu membuat keputusan akun bisa diuji dengan tiruan repository, tanpa
// DB dan tanpa jaringan.

import (
	"context"
	"errors"
	"log"
	"net/http"
	"strings"
	"time"

	"aureader/backend/config"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/models"
	"aureader/backend/pkg/googleauth"

	"gorm.io/gorm"
)

// ProviderGoogle dipakai sebagai nilai kolom `provider` di usr_social_accounts.
// Alias lokal supaya pemanggil di dalam service tidak perlu mengimpor paket lain.
const ProviderGoogle = googleauth.ProviderGoogle

// ─── penyimpanan tautan sosial ────────────────────────────────────────────────

// SocialAccountStore adalah akses data minimal yang dibutuhkan keputusan login
// sosial. Sengaja interface kecil dan letaknya di service (bukan paket
// repositories) karena satu-satunya pemakainya adalah jalur ini.
type SocialAccountStore interface {
	// FindByProviderUserID mengembalikan gorm.ErrRecordNotFound bila belum ada.
	FindByProviderUserID(provider, providerUserID string) (*models.SocialAccount, error)
	// FindByUserID mengembalikan gorm.ErrRecordNotFound bila user belum menautkan provider ini.
	FindByUserID(provider string, userID uint64) (*models.SocialAccount, error)
	Create(account *models.SocialAccount) error
}

// SocialAccountTxStore adalah kemampuan tambahan di atas SocialAccountStore:
// membuat user dan tautannya dalam SATU transaksi. Store produksi (GORM)
// mengimplementasikannya sehingga tautan yang gagal tidak meninggalkan akun
// yatim tanpa cara masuk. Tiruan test boleh tidak mengimplementasikannya;
// LoginWithGoogle lalu memakai jalur berurutan biasa.
type SocialAccountTxStore interface {
	CreateUserWithSocialAccount(user *models.User, account *models.SocialAccount) error
}

type socialAccountStore struct{ db *gorm.DB }

// NewSocialAccountStore merangkai penyimpanan di atas GORM.
func NewSocialAccountStore(db *gorm.DB) SocialAccountStore { return &socialAccountStore{db: db} }

func (s *socialAccountStore) FindByProviderUserID(provider, providerUserID string) (*models.SocialAccount, error) {
	var account models.SocialAccount
	err := s.db.Where("provider = ? AND provider_user_id = ?", provider, providerUserID).
		First(&account).Error
	if err != nil {
		return nil, err
	}
	return &account, nil
}

func (s *socialAccountStore) FindByUserID(provider string, userID uint64) (*models.SocialAccount, error) {
	var account models.SocialAccount
	err := s.db.Where("provider = ? AND user_id = ?", provider, userID).
		First(&account).Error
	if err != nil {
		return nil, err
	}
	return &account, nil
}

func (s *socialAccountStore) Create(account *models.SocialAccount) error {
	return s.db.Transaction(func(tx *gorm.DB) error {
		if _, err := lockSessionUser(tx, account.UserID); err != nil {
			return err
		}
		return tx.Create(account).Error
	})
}

// CreateUserWithSocialAccount membuat user lalu tautan dalam satu transaksi:
// kegagalan mana pun menggulung keduanya. Unique index (provider, provider_user_id)
// membuat request kedua yang balapan dengan sub sama gagal di sini, dan pemanggil
// (LoginWithGoogle) lalu masuk lewat tautan milik pemenang.
func (s *socialAccountStore) CreateUserWithSocialAccount(user *models.User, account *models.SocialAccount) error {
	return s.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(user).Error; err != nil {
			return err
		}
		account.UserID = user.ID
		return tx.Create(account).Error
	})
}

// ─── tiruan interface pkg/googleauth ─────────────────────────────────────────

// IdentityVerifier adalah permukaan verifier yang dipakai service. Interface, bukan
// *googleauth.Verifier, supaya keputusan akun bisa diuji tanpa kunci RSA.
type IdentityVerifier interface {
	VerifyIDToken(ctx context.Context, idToken string, opts ...googleauth.VerifyOption) (*googleauth.Identity, error)
}

// OAuthFlow adalah permukaan klien alur authorization-code.
type OAuthFlow interface {
	AuthorizationURL(params googleauth.AuthorizationParams) (string, error)
	ExchangeCode(ctx context.Context, code, redirectURI string) (*googleauth.TokenResponse, error)
}

// StateProvider menerbitkan dan memeriksa state anti-CSRF.
type StateProvider interface {
	Issue(data googleauth.StateData) (string, error)
	Consume(state string) (googleauth.StateData, bool)
}

// ─── layanan ─────────────────────────────────────────────────────────────────

// GoogleLoginResult membawa sesi hasil login sosial bersama flag yang dibutuhkan
// pemanggil untuk efek samping (mis. gamifikasi saat akun baru lahir).
type GoogleLoginResult struct {
	User *models.User
	Pair *TokenPair
	// LinkedNewAccount true bila akun AU Reader-nya baru dibuat pada request ini.
	LinkedNewAccount bool
}

// GoogleLinkStatus melaporkan apakah akun Altverse pengguna saat ini sudah tertaut ke Google.
type GoogleLinkStatus struct {
	Linked bool   `json:"linked"`
	Email  string `json:"email,omitempty"`
}

// GoogleAuthService merangkai verifikasi token Google dengan keputusan akun.
type GoogleAuthService interface {
	// Enabled memisahkan "belum dikonfigurasi" dari kegagalan lain. Controller
	// memakannya untuk menjawab 503, /config menjawab enabled:false.
	Enabled() bool

	// SignInWithIDToken adalah jalur aplikasi mobile: id_token dari SDK Google.
	SignInWithIDToken(ctx context.Context, idToken string) (*GoogleLoginResult, error)

	// LinkStatus mengembalikan status tautan akun Google untuk user yang sedang login.
	LinkStatus(ctx context.Context, userID uint64) (*GoogleLinkStatus, error)

	// LinkWithIDToken menautkan Google ID token terverifikasi ke akun user saat ini.
	LinkWithIDToken(ctx context.Context, userID uint64, idToken string) (*GoogleLinkStatus, error)

	// BeginAuthorization membangun URL consent Google + state anti-CSRF (alur web).
	BeginAuthorization(loginHint string) (authorizeURL string, state string, err error)

	// CompleteAuthorization menukar code callback, memverifikasi id_token-nya
	// (termasuk nonce yang diikat ke state), lalu login.
	CompleteAuthorization(ctx context.Context, code, state string) (*GoogleLoginResult, error)

	// WarmUp mengambil JWKS lebih awal sehingga login Google pertama tidak
	// diperlambat round-trip kunci. Dipanggil dari boot lewat helper.SafeGo.
	WarmUp(ctx context.Context) error

	// WarmUpAsync membungkus WarmUp di goroutine helper.SafeGo untuk pemanggil
	// yang tidak mau menunggu jaringan saat proses baru hidup.
	WarmUpAsync()
}

type googleAuthService struct {
	authSvc  AuthService
	verifier IdentityVerifier
	oauth    OAuthFlow
	states   StateProvider
	// redirect adalah redirect_uri yang dipakai saat membangun URL authorize.
	// Nilai yang sama WAJIB dikirim saat menukar code - Google menolak penukaran
	// bila keduanya berbeda - jadi ia tercatat bersama state.
	redirect string
	enabled  bool
}

// GoogleAuthOption dipakai test untuk menyuntik tiruan; produksi tidak membutuhkannya.
type GoogleAuthOption func(*googleAuthService)

// WithGoogleVerifier mengganti verifier id_token (test: tanpa kunci RSA).
func WithGoogleVerifier(v IdentityVerifier) GoogleAuthOption {
	return func(s *googleAuthService) { s.verifier = v; s.enabled = true }
}

// WithGoogleOAuth mengganti klien alur authorization-code.
func WithGoogleOAuth(o OAuthFlow, states StateProvider) GoogleAuthOption {
	return func(s *googleAuthService) { s.oauth = o; s.states = states }
}

// NewGoogleAuthService merangkai layanan dari config. Kredensial Google kosong ⇒
// Enabled() false dan tidak ada satu pun objek yang menyentuh jaringan dibuat.
func NewGoogleAuthService(cfg *config.Config, authSvc AuthService, opts ...GoogleAuthOption) GoogleAuthService {
	svc := &googleAuthService{authSvc: authSvc}
	if cfg != nil {
		svc.enabled = cfg.GoogleEnabled()
	}

	if svc.enabled {
		svc.redirect = cfg.GoogleCallbackURL()

		verifier, err := googleauth.NewVerifier(googleauth.Config{
			Audience:   cfg.GoogleAudiences(),
			ClockSkew:  time.Duration(cfg.GoogleClockSkewSecs) * time.Second,
			HTTPClient: &http.Client{Timeout: 15 * time.Second},
		})
		if err != nil {
			log.Printf("[GOOGLE-AUTH] verifier tidak dapat dibuat: %v", err)
		} else {
			svc.verifier = verifier
		}

		oauth, err := googleauth.NewOAuthClient(googleauth.OAuthConfig{
			ClientID:     cfg.GoogleClientID,
			ClientSecret: cfg.GoogleClientSecret,
			RedirectURI:  cfg.GoogleCallbackURL(),
			HTTPClient:   &http.Client{Timeout: 15 * time.Second},
		})
		if err != nil {
			// Alur web boleh mati sendiri sementara login mobile tetap hidup:
			// GOOGLE_CLIENT_SECRET memang tidak dibutuhkan oleh id_token mobile.
			log.Printf("[GOOGLE-AUTH] alur authorization-code nonaktif: %v", err)
		} else {
			svc.oauth = oauth
			svc.states = oauth.States()
		}
	}

	for _, apply := range opts {
		if apply != nil {
			apply(svc)
		}
	}
	return svc
}

func (s *googleAuthService) Enabled() bool { return s.enabled && s.verifier != nil }

// WarmUp menjalankan pra-pengambilan kunci. Aman dipanggil berulang: cache di
// pkg/googleauth menahan fetch kedua dan seterusnya.
func (s *googleAuthService) WarmUp(ctx context.Context) error {
	v, ok := s.verifier.(*googleauth.Verifier)
	if !ok || v == nil {
		return googleauth.ErrNotConfigured
	}
	return v.WarmUp(ctx)
}

// WarmUpAsync memulai pra-pengambilan kunci di goroutine terpisah lewat
// helper.SafeGo, jadi pemanggil (cmd/main.go) tidak menahan boot dan satu panic
// di dalamnya tidak menjatuhkan proses. Kegagalan hanya dicatat: login pertama
// tetap akan mencoba lagi lewat jalur request.
func (s *googleAuthService) WarmUpAsync() {
	if !s.Enabled() {
		return
	}
	helper.SafeGo("google-jwks-warmup", func() {
		ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
		defer cancel()
		if err := s.WarmUp(ctx); err != nil {
			log.Printf("[GOOGLE-AUTH] pra-pengambilan kunci gagal, login pertama akan mencoba lagi: %v", err)
		}
	})
}

// SignInWithIDToken memverifikasi lalu menyerahkannya ke keputusan akun.
func (s *googleAuthService) SignInWithIDToken(ctx context.Context, idToken string) (*GoogleLoginResult, error) {
	return s.SignInWithConsent(ctx, idToken, GoogleSignupConsent{})
}

type GoogleSignupConsent struct {
	Signup       *bool
	TosAccepted  bool
	AgeConfirmed bool
}

func (s *googleAuthService) SignInWithConsent(ctx context.Context, idToken string, consent GoogleSignupConsent) (*GoogleLoginResult, error) {
	if !s.Enabled() {
		return nil, errorhandler.NewServiceUnavailable(msgGoogleDisabled)
	}

	identity, err := s.verifier.VerifyIDToken(ctx, idToken)
	if err != nil {
		return nil, mapGoogleVerifyError(err)
	}
	return s.signIn(ctx, identity, consent)
}

func (s *googleAuthService) LinkStatus(_ context.Context, userID uint64) (*GoogleLinkStatus, error) {
	if userID == 0 || s.authSvc == nil {
		return &GoogleLinkStatus{Linked: false}, nil
	}
	acc, err := s.authSvc.GetGoogleLinkStatus(userID)
	if err != nil {
		return nil, err
	}
	if acc == nil {
		return &GoogleLinkStatus{Linked: false}, nil
	}
	return &GoogleLinkStatus{Linked: true, Email: acc.Email}, nil
}

func (s *googleAuthService) LinkWithIDToken(ctx context.Context, userID uint64, idToken string) (*GoogleLinkStatus, error) {
	if !s.Enabled() {
		return nil, errorhandler.NewServiceUnavailable(msgGoogleDisabled)
	}
	if s.authSvc == nil {
		return nil, errorhandler.NewServiceUnavailable("Layanan autentikasi belum siap.")
	}
	identity, err := s.verifier.VerifyIDToken(ctx, idToken)
	if err != nil {
		return nil, mapGoogleVerifyError(err)
	}
	if identity == nil {
		return nil, errorhandler.NewUnauthorized("Token Google tidak valid.")
	}
	acc, err := s.authSvc.LinkGoogle(userID, GoogleLoginInput{
		Provider:       ProviderGoogle,
		ProviderUserID: identity.ProviderUserID,
		Email:          identity.Email,
		Name:           identity.Name,
		AvatarURL:      identity.Picture,
		EmailVerified:  identity.EmailVerified,
	})
	if err != nil {
		return nil, err
	}
	email := identity.Email
	if acc != nil && strings.TrimSpace(acc.Email) != "" {
		email = acc.Email
	}
	return &GoogleLinkStatus{Linked: true, Email: email}, nil
}

// BeginAuthorization untuk alur web. State dan nonce anti-CSRF/anti-replay
// diterbitkan bersamaan dan dicatat bersama-sama di dalam StateStore.
//
// Nonce sengaja dibuat di sini, bukan dibiarkan StateStore mengisi sendiri:
// nilainya harus ikut masuk ke URL authorize supaya Google menanamnya di
// id_token hasil callback. Kalau tidak, CompleteAuthorization menuntut nonce
// yang tidak pernah diminta dan verifikasinya selalu gagal ("nonce tidak cocok")
// - bug yang baru terlihat di alur web sungguhan, bukan di unit test.
func (s *googleAuthService) BeginAuthorization(loginHint string) (string, string, error) {
	if !s.Enabled() {
		return "", "", errorhandler.NewServiceUnavailable(msgGoogleDisabled)
	}
	if s.oauth == nil || s.states == nil {
		return "", "", errorhandler.NewServiceUnavailable(msgGoogleFlowDisabled)
	}

	nonce, err := googleauth.RandomValue()
	if err != nil {
		// crypto/rand gagal: lebih baik menolak login daripada memakai nonce yang
		// bisa ditebak.
		return "", "", errorhandler.NewInternalError("Gagal menyiapkan nonce login Google.")
	}

	state, err := s.states.Issue(googleauth.StateData{RedirectURI: s.redirect, Nonce: nonce})
	if err != nil {
		return "", "", errorhandler.NewInternalError("Gagal menyiapkan state login Google.")
	}
	authorizeURL, err := s.oauth.AuthorizationURL(googleauth.AuthorizationParams{
		State:     state,
		Nonce:     nonce,
		LoginHint: loginHint,
	})
	if err != nil {
		return "", "", errorhandler.NewInternalError("Gagal menyiapkan URL login Google.")
	}
	return authorizeURL, state, nil
}

// CompleteAuthorization menukar code dari callback. State dikonsumsi SEKALI:
// replay code yang sama (mis. user menekan Back lalu Refresh) ditolak, dan itu
// memang harganya - user tinggal mulai ulang login.
func (s *googleAuthService) CompleteAuthorization(ctx context.Context, code, state string) (*GoogleLoginResult, error) {
	if !s.Enabled() {
		return nil, errorhandler.NewServiceUnavailable(msgGoogleDisabled)
	}
	if s.oauth == nil || s.states == nil {
		return nil, errorhandler.NewServiceUnavailable(msgGoogleFlowDisabled)
	}
	// Spasi saja diperlakukan seperti kosong: controller sudah memangkas query,
	// tapi pemanggil lain (test, admin) tidak boleh membuat state ikut terpakai
	// oleh permintaan yang pasti ditolak.
	code = strings.TrimSpace(code)
	if code == "" {
		return nil, errorhandler.NewBadRequest("Kode autorisasi Google tidak diterima.")
	}

	data, ok := s.states.Consume(state)
	if !ok {
		return nil, errorhandler.NewForbidden("Permintaan login Google tidak dikenali atau sudah dipakai. Mulai login lagi.")
	}

	tokens, err := s.oauth.ExchangeCode(ctx, code, data.RedirectURI)
	if err != nil {
		// Error dari pkg/googleauth sudah dibersihkan dari token; jangan pernah
		// mencetak tokens.IDToken / AccessToken di jalur mana pun.
		return nil, mapGoogleVerifyError(err)
	}

	identity, err := s.verifier.VerifyIDToken(ctx, tokens.IDToken, googleauth.WithNonce(data.Nonce))
	if err != nil {
		return nil, mapGoogleVerifyError(err)
	}
	return s.signIn(ctx, identity)
}

// signIn adalah satu-satunya tempat identity bertemu keputusan akun.
func (s *googleAuthService) signIn(_ context.Context, identity *googleauth.Identity, acceptance ...GoogleSignupConsent) (*GoogleLoginResult, error) {
	if identity == nil {
		return nil, errorhandler.NewUnauthorized("Token Google tidak valid.")
	}
	consent := GoogleSignupConsent{}
	if len(acceptance) > 0 {
		consent = acceptance[0]
	}
	return s.authSvc.LoginWithGoogle(GoogleLoginInput{
		Provider:       ProviderGoogle,
		ProviderUserID: identity.ProviderUserID,
		Email:          identity.Email,
		Name:           identity.Name,
		AvatarURL:      identity.Picture,
		EmailVerified:  identity.EmailVerified,
		Signup:         consent.Signup,
		TosAccepted:    consent.TosAccepted,
		AgeConfirmed:   consent.AgeConfirmed,
		VerifiedAt:     identity.IssuedAt.Unix(),
	})
}

// mapGoogleVerifyError memetakan error pkg/googleauth ke status yang benar:
// token salah = 401, infrastruktur Google tidak terjangkau = 503, fitur mati = 503.
// Pesan yang sampai ke klien tidak pernah memuat isi token.
func mapGoogleVerifyError(err error) error {
	switch {
	case err == nil:
		return nil
	case errors.Is(err, googleauth.ErrNotConfigured):
		return errorhandler.NewServiceUnavailable(msgGoogleDisabled)
	case errors.Is(err, googleauth.ErrKeysUnavailable):
		return errorhandler.NewServiceUnavailable("Layanan Google sedang tidak dapat dijangkau. Coba lagi sebentar.")
	case errors.Is(err, googleauth.ErrInvalidIDToken):
		return errorhandler.NewUnauthorized("Token Google tidak valid.")
	default:
		return errorhandler.NewUnauthorized("Token Google tidak valid.")
	}
}

const (
	msgGoogleDisabled     = "Login Google belum dikonfigurasi."
	msgGoogleFlowDisabled = "Alur login Google di web belum dikonfigurasi (GOOGLE_CLIENT_SECRET)."
)
