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
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

type RegisterInput struct {
	Name         string
	Username     string
	Email        string
	Password     string
	Role         string
	PenName      string
	Bio          string
	TosAccepted  bool
	AgeConfirmed bool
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
	GetGoogleLinkStatus(userID uint64) (*models.SocialAccount, error)
	LinkGoogle(userID uint64, input GoogleLoginInput) (*models.SocialAccount, error)
	RefreshTokens(refreshToken string) (*TokenPair, error)
	SwitchRole(userID uint64, role string, profile SwitchRoleProfile) (*models.User, *TokenPair, error)
	Logout(jti string) error
	LogoutAll(userID uint64) error
}

type authService struct {
	userRepo  repositories.UserRepository
	sessionDB *gorm.DB

	// roleProfiles menyimpan identitas tampilan per peran (reader/author
	// terpisah). Nil bila belum dirangkai: switch-role saat itu memakai jalur
	// lama (menulis kolom usr_users) supaya tetap berfungsi.
	roleProfiles repositories.RoleProfileRepository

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

// WithRoleProfiles mengaktifkan penyimpanan profil per-peran. Tanpa ini
// switch-role memakai jalur lama (kolom usr_users), yang membuat profil reader
// dan author saling menimpa.
func WithRoleProfiles(repo repositories.RoleProfileRepository) AuthOption {
	return func(s *authService) { s.roleProfiles = repo }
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

func WithSessionDB(db *gorm.DB) AuthOption {
	return func(s *authService) { s.sessionDB = db }
}

func (s *authService) Register(input RegisterInput) (*models.User, *TokenPair, error) {
	if !input.TosAccepted || !input.AgeConfirmed {
		return nil, nil, registrationConsentRequired()
	}
	email := strings.ToLower(strings.TrimSpace(input.Email))
	_, err := s.userRepo.FindByEmail(email)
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
		Name:               input.Name,
		Email:              email,
		Password:           hashed,
		Role:               role,
		LanguagePreference: "en",
	}
	passwordAuth := true
	user.PasswordAuth = &passwordAuth
	if input.TosAccepted {
		now := time.Now()
		user.TosAcceptedAt = &now
	}
	user.AgeConfirmed = input.AgeConfirmed
	rawUsername := strings.TrimSpace(input.Username)
	if rawUsername != "" {
		existingUser, err := s.userRepo.FindByUsername(rawUsername)
		if err == nil && existingUser != nil {
			return nil, nil, errorhandler.NewConflict("Username ini sudah dipakai. Silakan pilih username lain.")
		}
		if err != nil && !errors.Is(err, gorm.ErrRecordNotFound) {
			return nil, nil, errorhandler.NewInternalError("")
		}
		user.Username = &rawUsername
	}
	if input.PenName != "" {
		user.PenName = &input.PenName
	}
	if input.Bio != "" {
		user.Bio = &input.Bio
	}
	if err := s.userRepo.Create(user); err != nil {
		if isDuplicateEmailErr(err) {
			return nil, nil, errorhandler.NewConflict("Email ini sudah terdaftar. Coba masuk atau pakai email lain.")
		}
		return nil, nil, errorhandler.NewInternalError("failed to create user")
	}

	// Buat baris profil untuk peran awal. Tanpa ini akun yang mendaftar sebagai
	// penulis tidak punya profil author, sehingga tip dan fitur author
	// menolaknya walaupun role-nya 'author'.
	if s.roleProfiles != nil {
		values := map[string]any{"display_name": user.Name}
		if user.PenName != nil && *user.PenName != "" {
			values["pen_name"] = *user.PenName
		}
		if user.Bio != nil && *user.Bio != "" {
			values["bio"] = *user.Bio
		}
		if user.Username != nil && *user.Username != "" {
			values["username"] = *user.Username
		}
		if err := s.roleProfiles.Upsert(user.ID, role, values); err != nil {
			return nil, nil, errorhandler.NewInternalError("failed to create user profile")
		}
	}
	s.hydrateUserProfiles(user)

	// Issue a token pair so the client is logged in immediately after register.
	pair, err := s.issueTokenPair(user)
	if err != nil {
		return nil, nil, err
	}
	return user, pair, nil
}

func (s *authService) Login(input LoginInput) (*models.User, *TokenPair, error) {
	email := strings.ToLower(strings.TrimSpace(input.Email))
	user, err := s.userRepo.FindByEmail(email)
	if err != nil {
		return nil, nil, errorhandler.NewUnauthorized("Email atau kata sandi salah.")
	}

	if !helper.CheckPassword(user.Password, input.Password) {
		return nil, nil, errorhandler.NewUnauthorized("Email atau kata sandi salah.")
	}

	s.hydrateUserProfiles(user)

	pair, err := s.issueTokenPair(user)
	if err != nil {
		return nil, nil, err
	}
	return user, pair, nil
}

func (s *authService) hydrateUserProfiles(user *models.User) {
	if user == nil {
		return
	}
	if s.roleProfiles != nil {
		if user.Role == models.RoleReader || user.Role == models.RoleAuthor {
			if prof, err := s.roleProfiles.Find(user.ID, user.Role); err == nil && prof != nil {
				overlayRoleProfileOnUser(user, user.Role, prof)
			}
		}
		if rows, err := s.roleProfiles.FindAll(user.ID); err == nil {
			for _, p := range rows {
				switch p.Role {
				case models.RoleAuthor:
					user.HasAuthorProfile = true
				case models.RoleReader:
					user.HasReaderProfile = true
				}
			}
		}
	}
	populateUserBannerMeta(user)
}

// ─── Login Google ────────────────────────────────────────────────────────────

// GoogleLoginInput adalah identitas yang SUDAH diverifikasi pkg/googleauth:
// tanda tangan RS256 sah, email_verified true, exp/iat dalam toleransi jam, dan
// aud termasuk client id kita. Layanan ini tidak memverifikasi ulang - ia hanya
// memutuskan akun mana yang boleh memakai identitas itu.
type GoogleLoginInput struct {
	Provider       string // kosong dianggap "google"
	ProviderUserID string // claim `sub` Google: kunci tetap akun, bukan email
	Email          string
	Name           string
	AvatarURL      string
	EmailVerified  bool
	Signup         *bool
	TosAccepted    bool
	AgeConfirmed   bool
	VerifiedAt     int64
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
		Code:      403,
		ErrorCode: "email_requires_password",
		Message: "Email Google ini sudah dipakai akun dengan kata sandi. Silakan masuk dengan " +
			"kata sandi lebih dulu, lalu tautkan Google dari menu Profil.",
		Err: ErrEmailOwnedByCredential,
	}
}

// isDuplicateEmailErr detects Postgres unique violation (23505) on usr_users_email_key.
func isDuplicateEmailErr(err error) bool {
	if err == nil {
		return false
	}
	msg := strings.ToLower(err.Error())
	return strings.Contains(msg, "usr_users_email_key") ||
		(strings.Contains(msg, "23505") && strings.Contains(msg, "email"))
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
// berarti siapa pun yang bisa menghadirkan id_token dengan email itu masuk -
// TANPA KATA SANDI - ke akun credential yang sudah punya koin, riwayat baca, dan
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
	email := strings.ToLower(strings.TrimSpace(input.Email))
	if sub == "" || email == "" {
		return nil, errorhandler.NewUnauthorized("Identitas Google tidak lengkap.")
	}

	// (a) Tautan sudah ada: pemilik sub inilah yang login. Email di id_token
	//     sengaja TIDAK menimpa usr_users.email - kalau boleh, perubahan email di
	//     sisi Google otomatis menggeser kunci akun credential di sisi kita.
	if account, err := s.social.FindByProviderUserID(provider, sub); err == nil {
		return s.sessionForLinkedAccount(account, input.VerifiedAt)
	} else if !errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, errorhandler.NewInternalError("Gagal memeriksa tautan Google.")
	}

	// (b)/(c) Belum ada tautan - email menentukan cabangnya.
	existing, err := s.userRepo.FindByEmail(email)
	if err == nil && existing != nil {
		if !s.allowLinkExistingCredentialEmail() {
			return nil, newEmailOwnedByCredentialError()
		}
		// Saklar menyala: tautkan ke akun yang sudah ada. Ini satu-satunya jalur di
		// sini yang menulis tautan untuk user yang tidak kita buat sendiri.
		if existing.IsRestricted(time.Now()) {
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
		s.hydrateUserProfiles(existing)
		pair, pairErr := s.issueTokenPair(existing, input.VerifiedAt)
		if pairErr != nil {
			return nil, pairErr
		}
		return &GoogleLoginResult{User: existing, Pair: pair}, nil
	}
	if err != nil && !errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, errorhandler.NewInternalError("Gagal memeriksa email.")
	}
	if input.Signup != nil && !*input.Signup {
		return nil, &errorhandler.AppError{
			Code:      403,
			ErrorCode: "signup_required",
			Message:   "Akun Google ini belum terdaftar. Buat akun melalui halaman daftar.",
		}
	}
	// Consent is required for creation, including legacy callers that omit
	// signup. Existing linked accounts above may still sign in without accepting
	// registration terms again; omitting signup must not create a bypass.
	if !input.TosAccepted || !input.AgeConfirmed {
		return nil, registrationConsentRequired()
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
	// kata sandi yang sah - bukan menebak nilai acak ini.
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
		Name:               name,
		Email:              email,
		Password:           hashed,
		Role:               "reader",
		LanguagePreference: "en",
	}
	passwordAuth := false
	user.PasswordAuth = &passwordAuth
	if input.TosAccepted {
		now := time.Now()
		user.TosAcceptedAt = &now
	}
	user.AgeConfirmed = input.AgeConfirmed
	if avatar := strings.TrimSpace(input.AvatarURL); avatar != "" {
		user.AvatarURL = &avatar
	}
	account := &models.SocialAccount{
		Provider:       provider,
		ProviderUserID: sub,
		Email:          email,
	}
	if tx, ok := s.social.(SocialAccountTxStore); ok {
		// Jalur produksi: user + tautan lahir dalam satu transaksi, jadi tautan
		// yang gagal tidak meninggalkan akun yatim tanpa cara masuk.
		if txErr := tx.CreateUserWithSocialAccount(user, account); txErr != nil {
			// Balapan sub yang sama: request lain mungkin sudah memenangkan
			// tautan ini (unique index provider+sub). Masuk lewat tautan pemenang
			// alih-alih melaporkan kegagalan yang bisa dipulihkan sendiri.
			if linked, findErr := s.social.FindByProviderUserID(provider, sub); findErr == nil && linked != nil {
				return s.sessionForLinkedAccount(linked, input.VerifiedAt)
			}
			if isDuplicateEmailErr(txErr) {
				return nil, newEmailOwnedByCredentialError()
			}
			return nil, errorhandler.NewInternalError("Gagal membuat akun Google.")
		}
	} else {
		if createErr := s.userRepo.Create(user); createErr != nil {
			if isDuplicateEmailErr(createErr) {
				return nil, newEmailOwnedByCredentialError()
			}
			return nil, errorhandler.NewInternalError("Gagal membuat akun Google.")
		}
		account.UserID = user.ID
		if linkErr := s.social.Create(account); linkErr != nil {
			// Tautan gagal: sesi tidak diterbitkan. Tanpa tautan, login Google berikut
			// akan jatuh ke cabang (c) untuk email yang kini sudah terpakai - keadaan
			// itu harus ditangani admin, bukan dipaksakan di sini.
			return nil, errorhandler.NewInternalError("Gagal menautkan akun Google.")
		}
	}

	if s.roleProfiles != nil {
		values := map[string]any{"display_name": user.Name}
		if user.AvatarURL != nil && *user.AvatarURL != "" {
			values["avatar_url"] = *user.AvatarURL
		}
		if err := s.roleProfiles.Upsert(user.ID, models.RoleReader, values); err != nil {
			return nil, errorhandler.NewInternalError("Gagal menyiapkan profil pembaca Google.")
		}
	}
	user.HasReaderProfile = true
	s.hydrateUserProfiles(user)

	pair, pairErr := s.issueTokenPair(user, input.VerifiedAt)
	if pairErr != nil {
		return nil, pairErr
	}
	return &GoogleLoginResult{User: user, Pair: pair, LinkedNewAccount: true}, nil
}

// sessionForLinkedAccount menerbitkan sesi untuk pemilik tautan yang sudah ada.
// Dipakai cabang (a) dan jalur pemulihan balapan sub yang sama, sehingga aturan
// akun dinonaktifkan dan error repository berlaku identik di keduanya.
func (s *authService) sessionForLinkedAccount(account *models.SocialAccount, googleVerifiedAt ...int64) (*GoogleLoginResult, error) {
	user, userErr := s.userRepo.FindByID(account.UserID)
	if userErr != nil {
		if errors.Is(userErr, gorm.ErrRecordNotFound) {
			return nil, errorhandler.NewUnauthorized(
				"Akun untuk tautan Google ini tidak ditemukan. Silakan hubungi admin.")
		}
		return nil, errorhandler.NewInternalError("Gagal memuat akun Google.")
	}
	if user.IsRestricted(time.Now()) {
		return nil, errorhandler.NewUnauthorized("Akun ini sedang dinonaktifkan.")
	}
	s.hydrateUserProfiles(user)
	pair, pairErr := s.issueTokenPair(user, googleVerifiedAt...)
	if pairErr != nil {
		return nil, pairErr
	}
	return &GoogleLoginResult{User: user, Pair: pair}, nil
}

func (s *authService) GetGoogleLinkStatus(userID uint64) (*models.SocialAccount, error) {
	if s.social == nil || userID == 0 {
		return nil, nil
	}
	acc, err := s.social.FindByUserID(ProviderGoogle, userID)
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, errorhandler.NewInternalError("Gagal memeriksa tautan akun Google.")
	}
	return acc, nil
}

func (s *authService) LinkGoogle(userID uint64, input GoogleLoginInput) (*models.SocialAccount, error) {
	if s.social == nil {
		return nil, errorhandler.NewServiceUnavailable(
			"Penyimpanan tautan akun sosial belum diaktifkan di server.")
	}
	if userID == 0 {
		return nil, errorhandler.NewUnauthorized("Sesi pengguna tidak valid.")
	}
	user, err := s.userRepo.FindByID(userID)
	if err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return nil, errorhandler.NewUnauthorized("Akun pengguna tidak ditemukan.")
		}
		return nil, errorhandler.NewInternalError("Gagal memuat akun pengguna.")
	}
	if user.IsRestricted(time.Now()) {
		return nil, errorhandler.NewUnauthorized("Akun ini sedang dinonaktifkan.")
	}
	if user.Role == "admin" {
		return nil, errorhandler.NewForbidden("Akun administrator tidak dapat ditautkan ke Google.")
	}

	provider := strings.TrimSpace(input.Provider)
	if provider == "" {
		provider = ProviderGoogle
	}
	sub := strings.TrimSpace(input.ProviderUserID)
	email := strings.ToLower(strings.TrimSpace(input.Email))
	if sub == "" || email == "" {
		return nil, errorhandler.NewUnauthorized("Identitas Google tidak lengkap.")
	}

	if existingSub, err := s.social.FindByProviderUserID(provider, sub); err == nil && existingSub != nil {
		if existingSub.UserID == userID {
			return existingSub, nil
		}
		return nil, errorhandler.NewConflict("Akun Google ini sudah tertaut ke akun Altverse lain.")
	} else if !errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, errorhandler.NewInternalError("Gagal memeriksa tautan akun Google.")
	}

	if existingUserLink, err := s.social.FindByUserID(provider, userID); err == nil && existingUserLink != nil {
		return nil, errorhandler.NewConflict("Akunmu sudah tertaut ke akun Google lain.")
	} else if !errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, errorhandler.NewInternalError("Gagal memeriksa tautan akun Google.")
	}

	account := &models.SocialAccount{
		UserID:         userID,
		Provider:       provider,
		ProviderUserID: sub,
		Email:          email,
	}
	if createErr := s.social.Create(account); createErr != nil {
		if winner, findErr := s.social.FindByProviderUserID(provider, sub); findErr == nil && winner != nil {
			if winner.UserID == userID {
				return winner, nil
			}
			return nil, errorhandler.NewConflict("Akun Google ini sudah tertaut ke akun Altverse lain.")
		}
		return nil, errorhandler.NewInternalError("Gagal menautkan akun Google.")
	}
	return account, nil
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
	if s.sessionDB != nil {
		return s.rotateRefreshToken(claims)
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
	if user.IsRestricted(time.Now()) || claims.UserID != uint(stored.UserID) || claims.SessionEpoch != middleware.SessionEpoch(user.TokenValidAfter) {
		_ = s.userRepo.DeleteRefreshToken(claims.ID)
		return nil, errorhandler.NewUnauthorized("user is suspended")
	}

	_ = s.userRepo.DeleteRefreshToken(claims.ID)

	return createTokenPair(user, claims.GoogleVerifiedAt, s.userRepo.CreateRefreshToken, helper.TokenSessionStart(claims))
}

func (s *authService) Logout(jti string) error {
	if s.sessionDB != nil {
		removed := s.sessionDB.Where("token_id = ?", jti).Delete(&models.RefreshToken{})
		if removed.Error != nil {
			return removed.Error
		}
		if removed.RowsAffected != 1 {
			// A rotation or a newer client may already have consumed this
			// refresh credential. Let the caller revoke all sessions rather
			// than silently leave a replacement refresh token active.
			return gorm.ErrRecordNotFound
		}
		return nil
	}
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
	if user.IsRestricted(time.Now()) {
		return nil, nil, errorhandler.NewUnauthorized("Akun ini sedang dinonaktifkan.")
	}
	if user.Role == "admin" {
		return nil, nil, errorhandler.NewForbidden("Akun administrator tidak diizinkan berganti peran.")
	}

	// Role pada usr_users menandai mode yang sedang aktif; ia dipakai claim JWT
	// dan gerbang endpoint author.
	//
	// Sumber kebenaran identitas tampilan adalah usr_role_profiles (profil
	// reader dan author terpisah). Kolom identitas di usr_users tetap
	// disinkronkan dengan profil peran yang baru aktif, karena banyak pembacaan
	// lama (kartu author pada seri, daftar author populer, papan peringkat)
	// masih membacanya. Tanpa sinkronisasi, mengisi pen_name saat switch tidak
	// akan pernah terlihat di UI.
	oldRole := user.Role
	if oldRole != models.RoleAuthor && oldRole != models.RoleReader {
		oldRole = models.RoleReader
	}
	user.Role = role

	if s.roleProfiles != nil {
		// Simpan snapshot profil peran sebelumnya bila belum ada baris di
		// usr_role_profiles, supaya data awal akun tidak hilang atau tertimpa.
		if prev, err := s.roleProfiles.Find(userID, oldRole); err == nil && prev == nil {
			_ = s.roleProfiles.Upsert(userID, oldRole, seedRoleProfileFromUser(user, oldRole))
		}

		// Tulis ke profil per-peran. Saat beralih ke author, pembuatan baris
		// profil author inilah yang menjadikan akun "penulis sejati", sehingga
		// tip dan fitur author tidak lagi bergantung pada nilai role.
		values := map[string]any{}
		if profile.Name != "" {
			values["display_name"] = profile.Name
		}
		if role == models.RoleAuthor && profile.PenName != "" {
			values["pen_name"] = profile.PenName
			// Pen name adalah nama tampilan penulis; kalau display_name belum
			// diisi, pakai pen name supaya daftar serial tidak kosong.
			if _, ok := values["display_name"]; !ok {
				values["display_name"] = profile.PenName
			}
		}
		if profile.Bio != "" {
			values["bio"] = profile.Bio
		}
		if profile.AvatarURL != "" {
			values["avatar_url"] = profile.AvatarURL
		}
		if err := s.roleProfiles.Upsert(userID, role, values); err != nil {
			return nil, nil, errorhandler.NewInternalError("failed to switch role")
		}

		// Sinkronkan kolom usr_users dengan profil peran yang baru aktif secara
		// terisolasi penuh (termasuk mengosongkan bio/avatar/banner/social_links
		// bila profil peran tujuan belum mengisinya, sementara pen_name author
		// tetap terjaga di usr_users untuk kartu seri).
		active, err := s.roleProfiles.Find(userID, role)
		if err != nil {
			return nil, nil, errorhandler.NewInternalError("failed to switch role")
		}
		if active != nil {
			overlayRoleProfileOnUser(user, role, active)
		}
	} else {
		// Jalur lama (tanpa tabel profil): tetap tulis kolom usr_users agar
		// perilaku tidak berubah pada pemanggil yang belum memakai opsi baru.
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
	}

	// Role ikut di claim JWT, dan update kolom role perlu selalu tersimpan.
	if err := s.updateRoleUser(user); err != nil {
		return nil, nil, errorhandler.NewInternalError("failed to switch role")
	}

	user.HasReaderProfile = true
	user.HasAuthorProfile = user.Role == models.RoleAuthor ||
		(user.PenName != nil && strings.TrimSpace(*user.PenName) != "")
	populateUserBannerMeta(user)

	pair, err := s.issueTokenPair(user)
	if err != nil {
		return nil, nil, err
	}
	return user, pair, nil
}

func (s *authService) LogoutAll(userID uint64) error {
	if s.sessionDB != nil {
		err := s.sessionDB.Transaction(func(tx *gorm.DB) error {
			return RevokeAccountSessions(tx, userID, false)
		})
		if err == nil {
			middleware.NotifySessionRevoked(userID)
		}
		return err
	}
	return s.userRepo.DeleteAllRefreshTokens(userID)
}

func (s *authService) issueTokenPair(user *models.User, googleProof ...int64) (*TokenPair, error) {
	verifiedAt := int64(0)
	if len(googleProof) > 0 {
		verifiedAt = googleProof[0]
	}
	if s.sessionDB != nil {
		var pair *TokenPair
		err := s.sessionDB.Transaction(func(tx *gorm.DB) error {
			current, err := lockSessionUser(tx, user.ID)
			if err != nil {
				return err
			}
			if current.Password != user.Password ||
				middleware.SessionEpoch(current.TokenValidAfter) != middleware.SessionEpoch(user.TokenValidAfter) {
				return errorhandler.NewUnauthorized("Sesi berubah. Silakan masuk lagi.")
			}
			pair, err = createTokenPair(current, verifiedAt, func(row *models.RefreshToken) error { return tx.Create(row).Error })
			return err
		})
		return pair, safeSessionDBError(err)
	}
	return createTokenPair(user, verifiedAt, s.userRepo.CreateRefreshToken)
}

func createTokenPair(user *models.User, verifiedAt int64, store func(*models.RefreshToken) error, authTime ...int64) (*TokenPair, error) {
	if user == nil || user.IsRestricted(time.Now()) {
		return nil, errorhandler.NewUnauthorized("Akun ini sedang dinonaktifkan.")
	}
	epoch := middleware.SessionEpoch(user.TokenValidAfter)
	accessToken, err := helper.GenerateSessionAccessToken(uint(user.ID), user.Role, epoch, verifiedAt, authTime...)
	if err != nil {
		return nil, errorhandler.NewInternalError("failed to generate access token")
	}

	refreshTokenStr, jti, err := helper.GenerateSessionRefreshToken(uint(user.ID), user.Role, epoch, verifiedAt, authTime...)
	if err != nil {
		return nil, errorhandler.NewInternalError("failed to generate refresh token")
	}

	expiry := time.Now().Add(time.Duration(config.App.JWTRefreshExpDays) * 24 * time.Hour)
	if user.Role == "admin" {
		claims, parseErr := helper.ParseToken(refreshTokenStr)
		if parseErr != nil {
			return nil, parseErr
		}
		expiry = claims.ExpiresAt.Time
	}
	if err := store(&models.RefreshToken{
		UserID:    user.ID,
		TokenID:   jti,
		ExpiresAt: expiry,
	}); err != nil {
		return nil, errorhandler.NewInternalError("failed to store refresh token")
	}

	return &TokenPair{AccessToken: accessToken, RefreshToken: refreshTokenStr}, nil
}

func registrationConsentRequired() error {
	return &errorhandler.AppError{Code: 422, ErrorCode: "registration_consent_required",
		Message: "Setujui ketentuan layanan dan kebijakan privasi, serta konfirmasi usia sebelum mendaftar."}
}
