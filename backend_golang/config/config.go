package config

import (
	"errors"
	"log"
	"net"
	"net/url"
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/joho/godotenv"
)

// Config holds all application configuration loaded from environment variables.
type Config struct {
	// App
	AppEnv                     string
	AppPort                    string
	AppURL                     string
	AIStudioAPIKey             string
	AIStudioModel              string
	AIStudioEndpoint           string
	AIStudioEncryptionKey      string
	AIStudioAllowLocalEndpoint bool
	AIStudioTimeoutSeconds     int

	// Database
	DBHost     string
	DBPort     string
	DBUser     string
	DBPassword string
	DBName     string
	DBSSLMode  string

	// Batas waktu koneksi database (detik). Ketiganya dikirim sebagai session
	// parameter saat koneksi dibuka, jadi berlaku untuk SEMUA query aplikasi
	// tanpa perlu menaruh context di tiap repository.
	//
	//   - DBConnectTimeoutSecs: lama maksimal membuka koneksi.
	//   - DBStatementTimeoutSecs: query selambat ini dibatalkan Postgres. Tanpa
	//     ini, satu aggregate admin yang salah tulis bisa memegang satu koneksi
	//     dari pool (maks 25) selamanya sampai seluruh API kehabisan koneksi.
	//     0 = tanpa batas; naikkan nilai ini sementara saat menjalankan migrasi
	//     indeks besar secara manual.
	//   - DBIdleTxTimeoutSecs: transaksi yang ditinggal (bug: membuka tx tanpa
	//     commit/rollback) ditutup sendiri oleh Postgres.
	DBStatementTimeoutSecs int
	DBIdleTxTimeoutSecs    int
	DBConnectTimeoutSecs   int

	// Redis
	RedisHost     string
	RedisPort     string
	RedisPassword string
	RedisDB       int

	// JWT
	JWTSecret           string
	JWTAccessExpMinutes int
	JWTRefreshExpDays   int

	// Cloudflare R2
	R2AccountID       string
	R2AccessKeyID     string
	R2SecretAccessKey string
	R2BucketName      string
	R2PublicURL       string
	R2Endpoint        string
	R2APIToken        string

	// Firebase Cloud Messaging (FCM v1)
	FirebaseProjectID       string
	FirebaseCredentialsFile string
	FirebaseCredentialsJSON string

	// Midtrans
	MidtransMerchantID string
	MidtransServerKey  string
	MidtransClientKey  string
	MidtransProduction bool

	// Google Sign-In / OAuth.
	//
	// SAMA seperti R2 & Midtrans: kosong berarti belum dikonfigurasi, dan fitur
	// menganggap dirinya mati. Bedanya, di sini "kosong" adalah keadaan TERPILIH
	// hari ini - kredensial Google Cloud belum dibuat owner. Interface-nya sudah
	// lengkap, jadi mengisi GOOGLE_CLIENT_ID (+ secret untuk alur web) adalah satu-
	// satunya yang dibutuhkan untuk menyalakan fitur; tidak ada kode yang berubah.
	//
	// Client id BUKAN rahasia (ia muncul di id_token sebagai `aud` dan di URL
	// authorize). Hanya GoogleClientSecret yang harus dirahasiakan.
	GoogleClientID        string // client id web / umum (alur authorization-code)
	GoogleAndroidClientID string // client id Android dari google-services.json
	GoogleIOSClientID     string // client id iOS
	GoogleClientSecret    string // rahasia OAuth web; kosong = alur code web mati
	// GoogleRedirectURI adalah callback yang harus didaftarkan persis sama di
	// Google Cloud Console; kosong diturunkan dari APP_URL (lihat GoogleCallbackURL).
	GoogleRedirectURI string
	// GoogleReturnURL adalah tempat browser dilempar setelah callback alur code
	// (halaman/deep link aplikasi yang menerima token). Kosong = APP_URL.
	GoogleReturnURL string
	// GoogleLinkExistingEmail menyalakan perilaku (c) yang secara sengaja DIMATIKAN
	// default: menautkan id_token Google ke akun credential yang sudah memakai email
	// itu. Baca komentarnya di services/google_auth_service.go sebelum menyalakan.
	GoogleLinkExistingEmail bool
	// GoogleClockSkewSecs toleransi jam verifikasi id_token; 0 memakai default
	// (2 menit) yang ditetapkan pkg/googleauth.
	GoogleClockSkewSecs int

	// SMTP untuk email transaksional (reset password). Kosong berarti fitur
	// email mati - idiom yang sama dengan R2/Google: endpoint terkait membalas
	// 503, bukan diam-diam gagal. Kompatibel dengan relay apa pun (Brevo,
	// Resend, SendGrid, SMTP hosting): host + port + kredensial opsional.
	SMTPHost     string
	SMTPPort     int
	SMTPUsername string
	SMTPPassword string
	SMTPFrom     string // alamat pengirim, mis. no-reply@domain
	SMTPFromName string // nama tampilan pengirim

	// WebAppURL adalah origin aplikasi web (Next.js) tempat link reset password
	// dibuka; kosong diturunkan dari APP_URL (lihat PasswordResetBaseURL).
	WebAppURL string
	// PasswordResetTTLMinutes umur link reset password; 0 memakai default 30.
	PasswordResetTTLMinutes int

	// Rate Limiting
	RateLimitRequests int
	RateLimitPeriod   string // "S" = second, "M" = minute, "H" = hour

	// Image proxy: LRU in-process untuk halaman komik yang sudah disajikan lewat
	// API. Nol = cache dimatikan (objek selalu diambil dari R2).
	ImageCacheMB int

	// CORS
	AllowedOrigins string
}

var App *Config

// Load reads environment variables and populates the Config struct.
// Call this once at application startup.
func Load() *Config {
	if err := godotenv.Load(); err != nil {
		log.Println("[CONFIG] No .env file found, reading from OS environment")
	}

	dbHost := getEnv("DB_HOST", "127.0.0.1")
	dbPort := getEnv("DB_PORT", "5432")
	dbUser := getEnv("DB_USER", "postgres")
	dbPassword := getEnv("DB_PASSWORD", "")
	dbName := getEnv("DB_NAME", "au_reader")
	dbSSLMode := getEnv("DB_SSLMODE", "disable")

	if rawDBURL := os.Getenv("DATABASE_URL"); rawDBURL != "" {
		if u, err := url.Parse(rawDBURL); err == nil {
			if h := u.Hostname(); h != "" {
				dbHost = h
			}
			if p := u.Port(); p != "" {
				dbPort = p
			}
			if u.User != nil {
				dbUser = u.User.Username()
				if pass, ok := u.User.Password(); ok {
					dbPassword = pass
				}
			}
			if trimmed := strings.TrimPrefix(u.Path, "/"); trimmed != "" {
				dbName = trimmed
			}
			if ssl := u.Query().Get("sslmode"); ssl != "" {
				dbSSLMode = ssl
			}
		}
	}

	redisHost := getEnv("REDIS_HOST", "127.0.0.1")
	redisPort := getEnv("REDIS_PORT", "6379")
	redisPassword := getEnv("REDIS_PASSWORD", "")
	if addr := os.Getenv("REDIS_ADDR"); addr != "" {
		if h, p, err := net.SplitHostPort(addr); err == nil {
			redisHost = h
			redisPort = p
		} else {
			redisHost = addr
		}
	}
	if rawRedis := os.Getenv("REDIS_URL"); rawRedis != "" {
		if u, err := url.Parse(rawRedis); err == nil {
			if h := u.Hostname(); h != "" {
				redisHost = h
			}
			if p := u.Port(); p != "" {
				redisPort = p
			}
			if u.User != nil {
				if pass, ok := u.User.Password(); ok {
					redisPassword = pass
				}
			}
		}
	}

	App = &Config{
		// App
		AppEnv:         getEnv("APP_ENV", "development"),
		AppPort:        getEnv("APP_PORT", "8080"),
		AppURL:         getEnv("APP_URL", "http://localhost:8080"),
		AIStudioAPIKey: getEnv("AI_STUDIO_API_KEY", ""), AIStudioModel: getEnv("AI_STUDIO_MODEL", ""),
		AIStudioEndpoint: getEnv("AI_STUDIO_ENDPOINT", ""), AIStudioEncryptionKey: getEnv("AI_STUDIO_ENCRYPTION_KEY", ""),
		AIStudioAllowLocalEndpoint: getEnvBool("AI_STUDIO_ALLOW_LOCAL_ENDPOINT", false), AIStudioTimeoutSeconds: getEnvInt("AI_STUDIO_TIMEOUT_SECONDS", 90),

		// Database
		DBHost:     dbHost,
		DBPort:     dbPort,
		DBUser:     dbUser,
		DBPassword: dbPassword,
		DBName:     dbName,
		DBSSLMode:  dbSSLMode,

		DBConnectTimeoutSecs:   getEnvInt("DB_CONNECT_TIMEOUT_SECS", 5),
		DBStatementTimeoutSecs: getEnvInt("DB_STATEMENT_TIMEOUT_SECS", 30),
		DBIdleTxTimeoutSecs:    getEnvInt("DB_IDLE_TX_TIMEOUT_SECS", 60),

		// Redis
		RedisHost:     redisHost,
		RedisPort:     redisPort,
		RedisPassword: redisPassword,
		RedisDB:       getEnvInt("REDIS_DB", 0),

		// JWT
		JWTSecret:           getEnv("JWT_SECRET", "change-this-super-secret-key"),
		JWTAccessExpMinutes: getEnvInt("JWT_ACCESS_EXP_MINUTES", 15),
		JWTRefreshExpDays:   getEnvInt("JWT_REFRESH_EXP_DAYS", 7),

		// Cloudflare R2
		R2AccountID:       getEnv("R2_ACCOUNT_ID", ""),
		R2AccessKeyID:     getEnv("R2_ACCESS_KEY_ID", ""),
		R2SecretAccessKey: getEnv("R2_SECRET_ACCESS_KEY", ""),
		R2BucketName:      getEnv("R2_BUCKET_NAME", "aureader"),
		R2PublicURL:       strings.TrimRight(getEnv("R2_PUBLIC_URL", getEnv("R2_PUBLIC_BASE_URL", "")), "/"),
		R2Endpoint:        strings.TrimRight(getEnv("R2_ENDPOINT", ""), "/"),
		R2APIToken:        getEnv("R2_API_TOKEN", ""),

		// Firebase Cloud Messaging (FCM v1)
		FirebaseProjectID:       getEnv("FIREBASE_PROJECT_ID", "altverse-b07f9"),
		FirebaseCredentialsFile: getEnv("FIREBASE_CREDENTIALS_FILE", "firebase-service-account.json"),
		FirebaseCredentialsJSON: getEnv("FIREBASE_CREDENTIALS_JSON", ""),

		// Midtrans
		MidtransMerchantID: getEnv("MIDTRANS_MERCHANT_ID", ""),
		MidtransServerKey:  getEnv("MIDTRANS_SERVER_KEY", ""),
		MidtransClientKey:  getEnv("MIDTRANS_CLIENT_KEY", ""),
		MidtransProduction: getEnvBool("MIDTRANS_IS_PRODUCTION", false),

		// Google Sign-In / OAuth - sengaja tidak punya default: kosong = mati.
		GoogleClientID:          getEnv("GOOGLE_CLIENT_ID", ""),
		GoogleAndroidClientID:   getEnv("GOOGLE_ANDROID_CLIENT_ID", ""),
		GoogleIOSClientID:       getEnv("GOOGLE_IOS_CLIENT_ID", ""),
		GoogleClientSecret:      getEnv("GOOGLE_CLIENT_SECRET", ""),
		GoogleRedirectURI:       getEnv("GOOGLE_REDIRECT_URI", ""),
		GoogleReturnURL:         getEnv("GOOGLE_RETURN_URL", ""),
		GoogleLinkExistingEmail: getEnvBool("GOOGLE_LINK_EXISTING_EMAIL", false),
		GoogleClockSkewSecs:     getEnvInt("GOOGLE_CLOCK_SKEW_SECS", 0),

		// SMTP / reset password
		SMTPHost:                getEnv("SMTP_HOST", ""),
		SMTPPort:                getEnvInt("SMTP_PORT", 587),
		SMTPUsername:            getEnv("SMTP_USERNAME", ""),
		SMTPPassword:            getEnv("SMTP_PASSWORD", ""),
		SMTPFrom:                getEnv("SMTP_FROM", ""),
		SMTPFromName:            getEnv("SMTP_FROM_NAME", "Altverse"),
		WebAppURL:               strings.TrimRight(getEnv("WEB_APP_URL", ""), "/"),
		PasswordResetTTLMinutes: getEnvInt("PASSWORD_RESET_TTL_MINUTES", 30),

		// Rate Limiting
		RateLimitRequests: getEnvInt("RATE_LIMIT_REQUESTS", 600),
		RateLimitPeriod:   getEnv("RATE_LIMIT_PERIOD", "M"),

		// Image proxy cache (MB in-process untuk halaman komik)
		ImageCacheMB: getEnvInt("IMAGE_CACHE_MB", 256),

		// CORS
		AllowedOrigins: getEnv("ALLOWED_ORIGINS", "*"),
	}

	if App.R2Endpoint == "" && App.R2AccountID != "" {
		App.R2Endpoint = "https://" + App.R2AccountID + ".r2.cloudflarestorage.com"
	}

	// Fail-closed di production: secret default bersifat publik (ada di repo)
	// sehingga siapa pun bisa menerbitkan JWT yang valid bila dipakai. Secret
	// dev yang sudah beredar juga ditolak supaya .env lokal tidak pernah bisa
	// dipakai menerbitkan sesi production.
	if App.IsProduction() {
		if err := productionJWTSecretError(App.JWTSecret); err != nil {
			log.Fatalf("[CONFIG] %v", err)
		}
		if err := productionAllowedOriginsError(App.AllowedOrigins); err != nil {
			log.Fatalf("[CONFIG] %v", err)
		}
	}

	return App
}

func productionAllowedOriginsError(value string) error {
	for _, part := range strings.Split(value, ",") {
		origin := strings.TrimSpace(part)
		u, err := url.Parse(origin)
		if err != nil || u.Scheme != "https" || u.Hostname() == "" ||
			u.User != nil || u.Path != "" || strings.ContainsAny(origin, "*?#") {
			return errors.New("ALLOWED_ORIGINS production harus berisi daftar origin HTTPS tanpa wildcard atau path")
		}
	}
	return nil
}

// productionJWTSecretError menolak secret yang tidak layak untuk production:
// kosong, default repo, secret dev yang sudah diketahui, atau terlalu pendek.
// Dipisah dari Load() supaya bisa diuji tanpa mematikan proses test.
func productionJWTSecretError(secret string) error {
	switch secret {
	case "", "change-this-super-secret-key", "dGhpcy1pcy1hLWRldi1vbmx5LWp3dC1zZWNyZXQtY2hhbmdlLWluLXByb2Q=":
		return errors.New("JWT_SECRET production tidak aman: isi nilai acak minimal 32 karakter.")
	}
	if len(secret) < 32 {
		return errors.New("JWT_SECRET production tidak aman: isi nilai acak minimal 32 karakter.")
	}
	return nil
}

// IsProduction returns true if the app is running in production mode.
func (c *Config) IsProduction() bool {
	return c.AppEnv == "production"
}

// AllowedOriginsList memecah ALLOWED_ORIGINS (dipisah koma) menjadi daftar.
// Versi lama memakai seluruh string sebagai satu origin, sehingga konfigurasi
// multi-origin ("https://a.com,https://b.com") tidak pernah cocok.
func (c *Config) AllowedOriginsList() []string {
	parts := strings.Split(c.AllowedOrigins, ",")
	origins := make([]string, 0, len(parts))
	for _, p := range parts {
		if trimmed := strings.TrimSpace(p); trimmed != "" {
			origins = append(origins, trimmed)
		}
	}
	if len(origins) == 0 {
		return []string{"*"}
	}
	return origins
}

// ─── Google Sign-In ──────────────────────────────────────────────────────────

// GoogleAudiences adalah daftar client id yang sah sebagai claim `aud` pada
// id_token. SDK native yang memakai serverClientId (Android/iOS Flutter)
// menghasilkan token dengan aud = client id WEB serverClientId-nya, bukan
// client id platform; ketiganya tetap diterima supaya konfigurasi apa pun
// (web saja, platform saja, atau campuran) lolos verifikasi yang sah.
func splitGoogleClientIDs(fields ...string) []string {
	seen := make(map[string]bool, len(fields))
	out := make([]string, 0, len(fields))
	for _, raw := range fields {
		for _, part := range strings.Split(raw, ",") {
			if id := strings.TrimSpace(part); id != "" && !seen[id] {
				seen[id] = true
				out = append(out, id)
			}
		}
	}
	return out
}

func (c *Config) GoogleAudiences() []string {
	return splitGoogleClientIDs(c.GoogleClientID, c.GoogleAndroidClientID, c.GoogleIOSClientID)
}

// GoogleEnabled true bila minimal satu client id terisi. Sama artinya dengan
// r2.Config.Enabled(): fitur dianggap mati, bukan error.
func (c *Config) GoogleEnabled() bool { return len(c.GoogleAudiences()) > 0 }

// GooglePublicClientID adalah client id yang dikirim ke aplikasi lewat
// GET /auth/google/config. Urutan pilihannya web → Android → iOS supaya aplikasi
// yang hanya mengonfigurasi satu client id tetap mendapat nilai yang benar.
func (c *Config) GooglePublicClientID() string {
	ids := c.GoogleAudiences()
	if len(ids) > 0 {
		return ids[0]
	}
	return ""
}

// GoogleCallbackURL adalah URL yang didaftarkan di Google Cloud Console sebagai
// redirect URI alur authorization-code. Kosong berarti diturunkan dari APP_URL,
// supaya satu nilai tidak perlu ditulis dua kali.
func (c *Config) GoogleCallbackURL() string {
	if uri := strings.TrimSpace(c.GoogleRedirectURI); uri != "" {
		return uri
	}
	base := strings.TrimRight(strings.TrimSpace(c.AppURL), "/")
	if base == "" {
		return ""
	}
	return base + "/api/v1/auth/google/callback"
}

// GoogleAppReturnURL adalah tempat browser dilempar setelah callback berhasil.
// Token dikirim sebagai URL fragment, jadi yang membacanya adalah halaman/deep
// link aplikasi - bukan access log server.
func (c *Config) GoogleAppReturnURL() string {
	// Slash penutup dibuang untuk kedua sumber: fragment token ditempel langsung
	// ("...callback#access_token=..."), jadi bentuk dengan dan tanpa slash tidak
	// boleh menghasilkan tujuan deep link yang berbeda.
	if target := strings.TrimSpace(c.GoogleReturnURL); target != "" {
		return strings.TrimRight(target, "/")
	}
	return strings.TrimRight(strings.TrimSpace(c.AppURL), "/")
}

// SmtpEnabled true bila host dan alamat pengirim terisi. Username/password
// opsional (relay lokal tanpa auth untuk dev), tapi produksi harus memakainya.
func (c *Config) SmtpEnabled() bool {
	return strings.TrimSpace(c.SMTPHost) != "" && strings.TrimSpace(c.SMTPFrom) != ""
}

// PasswordResetBaseURL adalah origin tempat halaman /reset-password berada.
// WEB_APP_URL menang karena aplikasi web biasanya berbeda origin dengan API;
// kosong diturunkan dari APP_URL supaya konfigurasi minimal tetap jalan.
func (c *Config) PasswordResetBaseURL() string {
	if u := strings.TrimRight(strings.TrimSpace(c.WebAppURL), "/"); u != "" {
		return u
	}
	return strings.TrimRight(strings.TrimSpace(c.AppURL), "/")
}

// PasswordResetTTL adalah umur link reset password. Nilai nol/negatif memakai
// default 30 menit: cukup untuk membuka email, tidak terlalu panjang untuk
// token yang bisa bocor lewat forward email.
func (c *Config) PasswordResetTTL() time.Duration {
	minutes := c.PasswordResetTTLMinutes
	if minutes <= 0 {
		minutes = 30
	}
	return time.Duration(minutes) * time.Minute
}

// IsLocalOrigin melaporkan apakah rawURL menunjuk ke alamat lokal: loopback,
// IP privat/LAN, link-local, hostname tanpa titik (intranet), atau akhiran
// .local/.localhost. URL kosong, rusak, tanpa host, atau berskema selain
// http/https dianggap lokal (fail-closed). Dipakai untuk menolak link reset
// password yang menunjuk ke mesin developer di production.
func IsLocalOrigin(rawURL string) bool {
	u, err := url.Parse(strings.TrimSpace(rawURL))
	if err != nil || u.Host == "" {
		return true
	}
	if u.Scheme != "http" && u.Scheme != "https" {
		return true
	}
	host := strings.ToLower(u.Hostname())
	if host == "" {
		return true
	}
	if host == "localhost" || strings.HasSuffix(host, ".localhost") || strings.HasSuffix(host, ".local") {
		return true
	}
	if ip := net.ParseIP(host); ip != nil {
		return ip.IsLoopback() || ip.IsPrivate() || ip.IsLinkLocalUnicast() || ip.IsUnspecified()
	}
	// Hostname tanpa titik (mis. "http://serverku") hanya bisa resolusi di
	// jaringan lokal; domain publik selalu punya titik.
	return !strings.Contains(host, ".")
}

// ProductionResetBlockReason mengembalikan alasan fitur reset password harus
// dimatikan di production; string kosong berarti aman. Di development selalu
// kosong supaya uji lokal dengan localhost/relay tanpa auth tetap jalan.
//
// Dua aturan production:
//  1. Link reset harus membuka origin publik lewat https. Token di URL tidak
//     boleh dikirim lewat http polos, dan tidak boleh menunjuk ke localhost/LAN
//     (data lokal bocor ke email pengguna publik).
//  2. Relay SMTP wajib ber-autentikasi; tanpa username/password fitur mati.
func (c *Config) ProductionResetBlockReason() string {
	if !c.IsProduction() {
		return ""
	}
	base := c.PasswordResetBaseURL()
	if IsLocalOrigin(base) {
		return "WEB_APP_URL/APP_URL masih alamat lokal; isi WEB_APP_URL dengan origin web produksi (https) agar link reset tidak menunjuk ke localhost/LAN."
	}
	if u, err := url.Parse(base); err != nil || u.Scheme != "https" {
		return "Link reset production wajib https; WEB_APP_URL saat ini bukan https."
	}
	if strings.TrimSpace(c.SMTPUsername) == "" || strings.TrimSpace(c.SMTPPassword) == "" {
		return "SMTP_USERNAME/SMTP_PASSWORD kosong; production wajib memakai relay SMTP ber-autentikasi."
	}
	return ""
}

// DBDsn builds the PostgreSQL DSN string for GORM.
//
// Parameter waktu di bawah dikirim sebagai session parameter saat koneksi
// dibuka, jadi tiap koneksi baru di pool membawanya - tidak ada query yang
// lolos hanya karena pemanggilnya lupa WithContext.
func (c *Config) DBDsn() string {
	dsn := "host=" + c.DBHost +
		" user=" + c.DBUser +
		" password=" + c.DBPassword +
		" dbname=" + c.DBName +
		" port=" + c.DBPort +
		" sslmode=" + c.DBSSLMode +
		" TimeZone=Asia/Jakarta"

	if c.DBConnectTimeoutSecs > 0 {
		dsn += " connect_timeout=" + strconv.Itoa(c.DBConnectTimeoutSecs)
	}
	if c.DBStatementTimeoutSecs > 0 {
		dsn += " statement_timeout=" + strconv.Itoa(c.DBStatementTimeoutSecs*1000)
	}
	if c.DBIdleTxTimeoutSecs > 0 {
		dsn += " idle_in_transaction_session_timeout=" + strconv.Itoa(c.DBIdleTxTimeoutSecs*1000)
	}
	return dsn
}

// ─── helpers ───────────────────────────────────────────────────────────────

func getEnv(key, fallback string) string {
	if val := os.Getenv(key); val != "" {
		return val
	}
	return fallback
}

func getEnvInt(key string, fallback int) int {
	if val := os.Getenv(key); val != "" {
		if i, err := strconv.Atoi(val); err == nil {
			return i
		}
	}
	return fallback
}

func getEnvBool(key string, fallback bool) bool {
	if val := os.Getenv(key); val != "" {
		b, err := strconv.ParseBool(val)
		if err == nil {
			return b
		}
	}
	return fallback
}
