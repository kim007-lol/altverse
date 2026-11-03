package services

import (
	"crypto/rand"
	"encoding/base64"
	"errors"
	"strings"
	"time"

	"aureader/backend/config"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/models"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

type RegisterInput struct {
	Name     string
	Email    string
	Password string
	Role     string
	PenName  string
	Bio      string
}

type LoginInput struct {
	Email    string
	Password string
}

// SwitchRoleProfile berisi field profil opsional yang boleh ikut diperbarui
// saat user berpindah role (mis. mengisi pen name pertama kali jadi author).
type SwitchRoleProfile struct {
	Name      string
	PenName   string
	Bio       string
	AvatarURL string
}

type TokenPair struct {
	AccessToken  string
	RefreshToken string
}

type AuthService interface {
	Register(input RegisterInput) (*models.User, *TokenPair, error)
	Login(input LoginInput) (*models.User, *TokenPair, error)
	// LoginWithGoogle memutuskan akun mana yang berhak menerima sesi untuk
	// identitas Google yang SUDAH terbukti tanda tangannya. Lihat implementasinya
	// di bawah untuk aturan tautannya.
	LoginWithGoogle(input GoogleLoginInput) (*GoogleLoginResult, error)
	RefreshTokens(refreshToken string) (*TokenPair, error)
	SwitchRole(userID uint64, role string, profile SwitchRoleProfile) (*models.User, *TokenPair, error)
	Logout(jti string) error
	LogoutAll(userID uint64) error
}

type authService struct {
	userRepo repositories.UserRepository

	// social menyimpan tautan (provider, sub) → user. Nil bila jalur sosial belum
	// dirangkai di main; LoginWithGoogle saat itu gagal tertutup (503), bukan
	// membuat akun tanpa jejak tautan.
	social SocialAccountStore

	// hashPassword adalah bcrypt cost 12 milik aplikasi. Field, bukan panggilan
	// langsung, supaya test bisa memakai hasher murah; biaya sebenarnya tetap ada
	// di produksi karena default-nya helper.HashPassword.
	hashPassword func(plain string) (string, error)
}

// AuthOption menyuntik dependensi tambahan tanpa mengubah pemanggil lama:
// NewAuthService(userRepo) tetap valid, jadi menambah opsi tidak memecah kode
// yang sudah ada.
type AuthOption func(*authService)

// WithSocialAccountStore mengaktifkan keputusan tautan sosial untuk LoginWithGoogle.
func WithSocialAccountStore(store SocialAccountStore) AuthOption {
	return func(s *authService) { s.social = store }
}

// WithPasswordHasher menukar bcrypt cost 12 (test-only; jangan dipakai produksi).
func WithPasswordHasher(hasher func(string) (string, error)) AuthOption {
	return func(s *authService) {
		if hasher != nil {
			s.hashPassword = hasher
		}
	}
}

func NewAuthService(userRepo repositories.UserRepository, opts ...AuthOption) AuthService {
	s := &authService{userRepo: userRepo, hashPassword: helper.HashPassword}
	for _, apply := range opts {
		if apply != nil {
			apply(s)
		}
	}
	return s
}

func (s *authService) Register(input RegisterInput) (*models.User, *TokenPair, error) {
	_, err := s.userRepo.FindByEmail(input.Email)
	if err == nil {
		return nil, nil, errorhandler.NewConflict("Email ini sudah terdaftar. Coba masuk atau pakai email lain.")
	}
	if !errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil, errorhandler.NewInternalError("")
	}

	// Lewat field, bukan helper.HashPassword langsung: nilainya sama (bcrypt cost
	// 12), tapi test bisa memasang hasher murah tanpa mengubah perilaku produksi.
	hashed, err := s.hashPassword(input.Password)
	if err != nil {
		return nil, nil, errorhandler.NewInternalError("failed to hash password")
	}

	role := input.Role
	if role != "author" {
		role = "reader"
	}
	user := &models.User{
		Name:     input.Name,
		Email:    input.Email,
		Password: hashed,
		Role:     role,
	}
	if input.PenName != "" {
		user.PenName = &input.PenName
	}
	if input.Bio != "" {
		user.Bio = &input.Bio
	}
	if err := s.userRepo.Create(user); err != nil {
		return nil, nil, errorhandler.NewInternalError("failed to create user")
	}

	// Issue a token pair so the client is logged in immediately after register.
	pair, err := s.issueTokenPair(user)
	if err != nil {
		return nil, nil, err
	}
	return user, pair, nil
}

func (s *authService) Login(input LoginInput) (*models.User, *TokenPair, error) {
	user, err := s.userRepo.FindByEmail(input.Email)
	if err != nil {
		return nil, nil, errorhandler.NewUnauthorized("Email atau kata sandi salah.")
	}

	if !helper.CheckPassword(user.Password, input.Password) {
		return nil, nil, errorhandler.NewUnauthorized("Email atau kata sandi salah.")
	}

	pair, err := s.issueTokenPair(user)
	if err != nil {
		return nil, nil, err
	}
	return user, pair, nil
}

// ─── Login Google ────────────────────────────────────────────────────────────

// GoogleLoginInput adalah identitas yang SUDAH diverifikasi pkg/googleauth:
// tanda tangan RS256 sah, email_verified true, exp/iat dalam toleransi jam, dan
// aud termasuk client id kita. Layanan ini tidak memverifikasi ulang — ia hanya
// memutuskan akun mana yang boleh memakai identitas itu.
type GoogleLoginInput struct {
	Provider       string // kosong dianggap "google"
	ProviderUserID string // claim `sub` Google: kunci tetap akun, bukan email
	Email          string
	Name           string
	AvatarURL      string
	EmailVerified  bool
}

// ErrEmailOwnedByCredential menandai kasus (c): email identitas Google sudah
// dipakai akun credential. Sentinel ini dipakai controller/test mengenali
// situasinya tanpa mencocokkan teks pesan.
var ErrEmailOwnedByCredential = errors.New("email sudah dipakai akun berkata sandi")

// ErrRandomSecretFailed menandai kegagalan crypto/rand; tanpa nilai acak, akun
// Google akan lahir dengan kata sandi yang bisa ditebak.
var ErrRandomSecretFailed = errors.New("gagal membuat kata sandi acak akun Google")

// newEmailOwnedByCredentialError menghasilkan 403 dengan pesan yang memberi tahu
// aplikasi jalan keluarnya: masuk dengan kata sandi lebih dulu, lalu tautkan.
func newEmailOwnedByCredentialError() error {
	return &errorhandler.AppError{
		Code: 403,
		Message: "Email Google ini sudah dipakai akun dengan kata sandi. Silakan masuk dengan " +
			"kata sandi lebih dulu, lalu tautkan Google dari menu Profil.",
		Err: ErrEmailOwnedByCredential,
	}
}

// LoginWithGoogle menerapkan tiga aturan, berurutan:
//
//	(a) (provider, sub) sudah bertaut → sesi untuk user pemilik tautan itu.
//	(b) belum ada tautan dan email belum dipakai → buat akun reader baru + tautan.
//	(c) belum ada tautan tapi email sudah dipakai akun credential → DITOLAK.
//
// Penolakan (c) bukan kebiasaan, tapi inti keamanannya: satu-satunya bukti yang
// kita punya bahwa pemegang token benar-benar memiliki alamat emailnya adalah
// klaim `email_verified` dari Google. Klaim itu bisa benar untuk alamat yang dulu
// dipakai orang lain (email dirotasi, akun Workspace dipindahkan, atau user yang
// mengisi alamat kantor tanpa pernah bisa membuka inbox-nya). Menautkan otomatis
// berarti siapa pun yang bisa menghadirkan id_token dengan email itu masuk —
// TANPA KATA SANDI — ke akun credential yang sudah punya koin, riwayat baca, dan
// mungkin peran author. Kerugiannya jelas lebih besar daripada kenyamanan satu
// tombol.
//
// Jalan keluar yang benar ada di sisi user, dan pesan error di atas mengatakannya:
// masuk dengan kata sandi (bukti kepemilikan yang sesungguhnya), lalu tautkan
// akun Google dari dalam sesi itu. Tautan semacam itu dibuat oleh pemilik akun,
// bukan oleh pihak ketiga yang kebetulan tahu alamat emailnya.
//
// GOOGLE_LINK_EXISTING_EMAIL (default false) membuka pintasan yang berisiko ini.
// Menyalakannya berarti menerima bahwa verifikasi email Google dianggap cukup
// untuk mengambil alih akun credential.
func (s *authService) LoginWithGoogle(input GoogleLoginInput) (*GoogleLoginResult, error) {
	if s.social == nil {
		return nil, errorhandler.NewServiceUnavailable(
			"Penyimpanan tautan akun sosial belum diaktifkan di server.")
	}
	provider := strings.TrimSpace(input.Provider)
	if provider == "" {
		provider = ProviderGoogle
	}
	sub := strings.TrimSpace(input.ProviderUserID)
	email := strings.TrimSpace(input.Email)
	if sub == "" || email == "" {
		return nil, errorhandler.NewUnauthorized("Identitas Google tidak lengkap.")
	}

	// (a) Tautan sudah ada: pemilik sub inilah yang login. Email di id_token
	//     sengaja TIDAK menimpa usr_users.email — kalau boleh, perubahan email di
	//     sisi Google otomatis menggeser kunci akun credential di sisi kita.
	if account, err := s.social.FindByProviderUserID(provider, sub); err == nil {
		user, userErr := s.userRepo.FindByID(account.UserID)
		if userErr != nil {
			if errors.Is(userErr, gorm.ErrRecordNotFound) {
				return nil, errorhandler.NewUnauthorized(
					"Akun untuk tautan Google ini tidak ditemukan. Silakan hubungi admin.")
			}
			return nil, errorhandler.NewInternalError("Gagal memuat akun Google.")
		}
		if user.DeletedAt != nil {
			return nil, errorhandler.NewUnauthorized("Akun ini sedang dinonaktifkan.")
		}
		pair, pairErr := s.issueTokenPair(user)
		if pairErr != nil {
			return nil, pairErr
		}
		return &GoogleLoginResult{User: user, Pair: pair}, nil
	} else if !errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, errorhandler.NewInternalError("Gagal memeriksa tautan Google.")
	}

	// (b)/(c) Belum ada tautan — email menentukan cabangnya.
	existing, err := s.userRepo.FindByEmail(email)
	if err == nil && existing != nil {
		if !s.allowLinkExistingCredentialEmail() {
			return nil, newEmailOwnedByCredentialError()
		}
		// Saklar menyala: tautkan ke akun yang sudah ada. Ini satu-satunya jalur di
		// sini yang menulis tautan untuk user yang tidak kita buat sendiri.
		if existing.DeletedAt != nil {
			return nil, errorhandler.NewUnauthorized("Akun ini sedang dinonaktifkan.")
		}
		if linkErr := s.social.Create(&models.SocialAccount{
			UserID:         existing.ID,
			Provider:       provider,
			ProviderUserID: sub,
			Email:          email,
		}); linkErr != nil {
			return nil, errorhandler.NewInternalError("Gagal menautkan Google ke akun ini.")
		}
		pair, pairErr := s.issueTokenPair(existing)
		if pairErr != nil {
			return nil, pairErr
		}
		return &GoogleLoginResult{User: existing, Pair: pair}, nil
	}
	if err != nil && !errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, errorhandler.NewInternalError("Gagal memeriksa email.")
	}

	// (b) Email bebas → akun reader baru.
	name := strings.TrimSpace(input.Name)
	if name == "" {
		// usr_users.name NOT NULL. Nama tampilan default dipakai supaya user yang
		// profil Google-nya tidak mengirim `name` tetap bisa login.
		name = "Pembaca"
	}

	// usr_users.password NOT NULL, tapi akun ini tidak boleh punya kata sandi yang
	// ada di dunia luar: hash dari 32 byte acak crypto/rand disimpan, sehingga
	// tidak ada tabel kebocoran maupun kata sandi default yang bisa dipakai masuk.
	// Login credential untuk akun ini secara struktural mustahil; hanya Google yang
	// bisa. Kalau nanti user ingin masuk dengan kata sandi, ia memakai fitur ganti
	// kata sandi yang sah — bukan menebak nilai acak ini.
	randomSecret, randErr := randomAccountSecret()
	if randErr != nil {
		return nil, errorhandler.NewInternalError("Gagal menyiapkan akun Google.")
	}
	hashed, hashErr := s.hashPassword(randomSecret)
	if hashErr != nil {
		return nil, errorhandler.NewInternalError("Gagal menyiapkan akun Google.")
	}
	// Nilai acak ini tidak dipakai lagi setelah di-hash: ia tidak pernah dikirim
	// ke response, disimpan di kolom, maupun dicetak.
	_ = randomSecret

	user := &models.User{
		Name:     name,
		Email:    email,
		Password: hashed,
		Role:     "reader",
	}
	if avatar := strings.TrimSpace(input.AvatarURL); avatar != "" {
		user.AvatarURL = &avatar
	}
	if createErr := s.userRepo.Create(user); createErr != nil {
		return nil, errorhandler.NewInternalError("Gagal membuat akun Google.")
	}

	if linkErr := s.social.Create(&models.SocialAccount{
		UserID:         user.ID,
		Provider:       provider,
		ProviderUserID: sub,
		Email:          email,
	}); linkErr != nil {
		// Tautan gagal: sesi tidak diterbitkan. Tanpa tautan, login Google berikut
		// akan jatuh ke cabang (c) untuk email yang kini sudah terpakai — keadaan
		// itu harus ditangani admin, bukan dipaksakan di sini.
		return nil, errorhandler.NewInternalError("Gagal menautkan akun Google.")
	}

	pair, pairErr := s.issueTokenPair(user)
	if pairErr != nil {
		return nil, pairErr
	}
	return &GoogleLoginResult{User: user, Pair: pair, LinkedNewAccount: true}, nil
}

// allowLinkExistingCredentialEmail membaca saklar kasus (c). Config belum tentu
// dimuat (test memakai config.App parsial), jadi nilai nol dianggap mati.
func (s *authService) allowLinkExistingCredentialEmail() bool {
	return config.App != nil && config.App.GoogleLinkExistingEmail
}

// randomAccountSecret membuat 32 byte acak dan menampilkannya sebagai string
// base64url. Panjangnya di bawah plafon 72 byte bcrypt, jadi seluruh entropy
// benar-benar masuk ke hash.
func randomAccountSecret() (string, error) {
	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		return "", ErrRandomSecretFailed
	}
	return base64.RawURLEncoding.EncodeToString(buf), nil
}

func (s *authService) RefreshTokens(refreshTokenStr string) (*TokenPair, error) {
	claims, err := helper.ParseToken(refreshTokenStr)
	if err != nil {
		return nil, errorhandler.NewUnauthorized("invalid refresh token")
	}
	if claims.Type != helper.RefreshToken {
		return nil, errorhandler.NewUnauthorized("invalid token type")
	}

	stored, err := s.userRepo.FindRefreshToken(claims.ID)
	if err != nil {
		return nil, errorhandler.NewUnauthorized("refresh token not found or already used")
	}
	if time.Now().After(stored.ExpiresAt) {
		_ = s.userRepo.DeleteRefreshToken(claims.ID)
		return nil, errorhandler.NewUnauthorized("refresh token expired")
	}

	user, err := s.userRepo.FindByID(stored.UserID)
	if err != nil {
		return nil, errorhandler.NewUnauthorized("user not found")
	}
	// Akun yang di-ban tidak boleh memperpanjang sesi.
	if user.DeletedAt != nil {
		_ = s.userRepo.DeleteRefreshToken(claims.ID)
		return nil, errorhandler.NewUnauthorized("user is suspended")
	}

	_ = s.userRepo.DeleteRefreshToken(claims.ID)

	return s.issueTokenPair(user)
}

func (s *authService) Logout(jti string) error {
	return s.userRepo.DeleteRefreshToken(jti)
}

// SwitchRole mengubah role user lalu menerbitkan token pair baru. Tanpa token
// baru, claim `role` di access token lama tetap yang lama sehingga middleware
// AuthorOnly() terus menolak (403) meski role di DB sudah author.
func (s *authService) SwitchRole(userID uint64, role string, profile SwitchRoleProfile) (*models.User, *TokenPair, error) {
	user, err := s.userRepo.FindByID(userID)
	if err != nil {
		return nil, nil, errorhandler.NewNotFound("user not found")
	}
	if user.Role == "admin" {
		return nil, nil, errorhandler.NewForbidden("Akun admin tidak bisa berganti peran.")
	}

	user.Role = role
	if profile.Name != "" {
		user.Name = profile.Name
	}
	if profile.PenName != "" {
		user.PenName = &profile.PenName
	}
	if profile.Bio != "" {
		user.Bio = &profile.Bio
	}
	if profile.AvatarURL != "" {
		user.AvatarURL = &profile.AvatarURL
	}
	if err := s.userRepo.Update(user); err != nil {
		return nil, nil, errorhandler.NewInternalError("failed to switch role")
	}

	pair, err := s.issueTokenPair(user)
	if err != nil {
		return nil, nil, err
	}
	return user, pair, nil
}

func (s *authService) LogoutAll(userID uint64) error {
	return s.userRepo.DeleteAllRefreshTokens(userID)
}

func (s *authService) issueTokenPair(user *models.User) (*TokenPair, error) {
	accessToken, err := helper.GenerateAccessToken(uint(user.ID), user.Role)
	if err != nil {
		return nil, errorhandler.NewInternalError("failed to generate access token")
	}

	refreshTokenStr, jti, err := helper.GenerateRefreshToken(uint(user.ID), user.Role)
	if err != nil {
		return nil, errorhandler.NewInternalError("failed to generate refresh token")
	}

	expiry := time.Now().Add(time.Duration(config.App.JWTRefreshExpDays) * 24 * time.Hour)
	if err := s.userRepo.CreateRefreshToken(&models.RefreshToken{
		UserID:    user.ID,
		TokenID:   jti,
		ExpiresAt: expiry,
	}); err != nil {
		return nil, errorhandler.NewInternalError("failed to store refresh token")
	}

	return &TokenPair{AccessToken: accessToken, RefreshToken: refreshTokenStr}, nil
}
