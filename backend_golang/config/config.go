package config

import (
	"log"
	"os"
	"strconv"
	"strings"

	"github.com/joho/godotenv"
)

// Config holds all application configuration loaded from environment variables.
type Config struct {
	// App
	AppEnv  string
	AppPort string
	AppURL  string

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
	// hari ini — kredensial Google Cloud belum dibuat owner. Interface-nya sudah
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

	App = &Config{
		// App
		AppEnv:  getEnv("APP_ENV", "development"),
		AppPort: getEnv("APP_PORT", "8080"),
		AppURL:  getEnv("APP_URL", "http://localhost:8080"),

		// Database
		DBHost:     getEnv("DB_HOST", "127.0.0.1"),
		DBPort:     getEnv("DB_PORT", "5432"),
		DBUser:     getEnv("DB_USER", "postgres"),
		DBPassword: getEnv("DB_PASSWORD", ""),
		DBName:     getEnv("DB_NAME", "au_reader"),
		DBSSLMode:  getEnv("DB_SSLMODE", "disable"),

		DBConnectTimeoutSecs:   getEnvInt("DB_CONNECT_TIMEOUT_SECS", 5),
		DBStatementTimeoutSecs: getEnvInt("DB_STATEMENT_TIMEOUT_SECS", 30),
		DBIdleTxTimeoutSecs:    getEnvInt("DB_IDLE_TX_TIMEOUT_SECS", 60),

		// Redis
		RedisHost:     getEnv("REDIS_HOST", "127.0.0.1"),
		RedisPort:     getEnv("REDIS_PORT", "6379"),
		RedisPassword: getEnv("REDIS_PASSWORD", ""),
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
		R2PublicURL:       strings.TrimRight(getEnv("R2_PUBLIC_URL", ""), "/"),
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

		// Google Sign-In / OAuth — sengaja tidak punya default: kosong = mati.
		GoogleClientID:          getEnv("GOOGLE_CLIENT_ID", ""),
		GoogleAndroidClientID:   getEnv("GOOGLE_ANDROID_CLIENT_ID", ""),
		GoogleIOSClientID:       getEnv("GOOGLE_IOS_CLIENT_ID", ""),
		GoogleClientSecret:      getEnv("GOOGLE_CLIENT_SECRET", ""),
		GoogleRedirectURI:       getEnv("GOOGLE_REDIRECT_URI", ""),
		GoogleReturnURL:         getEnv("GOOGLE_RETURN_URL", ""),
		GoogleLinkExistingEmail: getEnvBool("GOOGLE_LINK_EXISTING_EMAIL", false),
		GoogleClockSkewSecs:     getEnvInt("GOOGLE_CLOCK_SKEW_SECS", 0),

		// Rate Limiting
		RateLimitRequests: getEnvInt("RATE_LIMIT_REQUESTS", 60),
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
	// sehingga siapa pun bisa menerbitkan JWT yang valid bila dipakai.
	if App.IsProduction() {
		if App.JWTSecret == "" || App.JWTSecret == "change-this-super-secret-key" || len(App.JWTSecret) < 32 {
			log.Fatalf("[CONFIG] JWT_SECRET production tidak aman: isi nilai acak minimal 32 karakter.")
		}
	}

	return App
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
// id_token. Aplikasi mobile mengirim token yang audience-nya client id PLATFORM
// (Android/iOS), bukan client id web — karena itu ketiganya diterima dan
// pemilihannya cukup diisi lewat GOOGLE_*_CLIENT_ID.
func (c *Config) GoogleAudiences() []string {
	seen := make(map[string]bool, 3)
	out := make([]string, 0, 3)
	for _, id := range []string{c.GoogleClientID, c.GoogleAndroidClientID, c.GoogleIOSClientID} {
		if id = strings.TrimSpace(id); id != "" && !seen[id] {
			seen[id] = true
			out = append(out, id)
		}
	}
	return out
}

// GoogleEnabled true bila minimal satu client id terisi. Sama artinya dengan
// r2.Config.Enabled(): fitur dianggap mati, bukan error.
func (c *Config) GoogleEnabled() bool { return len(c.GoogleAudiences()) > 0 }

// GooglePublicClientID adalah client id yang dikirim ke aplikasi lewat
// GET /auth/google/config. Urutan pilihannya web → Android → iOS supaya aplikasi
// yang hanya mengonfigurasi satu client id tetap mendapat nilai yang benar.
func (c *Config) GooglePublicClientID() string {
	for _, id := range []string{c.GoogleClientID, c.GoogleAndroidClientID, c.GoogleIOSClientID} {
		if id = strings.TrimSpace(id); id != "" {
			return id
		}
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
// link aplikasi — bukan access log server.
func (c *Config) GoogleAppReturnURL() string {
	// Slash penutup dibuang untuk kedua sumber: fragment token ditempel langsung
	// ("...callback#access_token=..."), jadi bentuk dengan dan tanpa slash tidak
	// boleh menghasilkan tujuan deep link yang berbeda.
	if target := strings.TrimSpace(c.GoogleReturnURL); target != "" {
		return strings.TrimRight(target, "/")
	}
	return strings.TrimRight(strings.TrimSpace(c.AppURL), "/")
}

// DBDsn builds the PostgreSQL DSN string for GORM.
//
// Parameter waktu di bawah dikirim sebagai session parameter saat koneksi
// dibuka, jadi tiap koneksi baru di pool membawanya — tidak ada query yang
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
