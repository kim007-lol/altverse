package config

import (
	"strings"
	"testing"
)

func TestDBDsnCarriesProtectiveTimeouts(t *testing.T) {
	cfg := &Config{
		DBHost:                 "127.0.0.1",
		DBUser:                 "postgres",
		DBName:                 "au_reader",
		DBPort:                 "5432",
		DBSSLMode:              "disable",
		DBConnectTimeoutSecs:   5,
		DBStatementTimeoutSecs: 30,
		DBIdleTxTimeoutSecs:    60,
	}

	dsn := cfg.DBDsn()
	for _, want := range []string{
		"connect_timeout=5",
		"statement_timeout=30000", // Postgres menerima milidetik
		"idle_in_transaction_session_timeout=60000",
		"TimeZone=Asia/Jakarta",
	} {
		if !strings.Contains(dsn, want) {
			t.Errorf("DSN kehilangan %q:\n%s", want, dsn)
		}
	}
}

// 0 berarti "tanpa batas" dan parameternya tidak boleh muncul: nilai
// statement_timeout=0 yang dikirim eksplisit sama artinya dengan mematikan
// proteksi, sedangkan ketiadaan param membuat server memakai konfigurasi
// postgresql.conf (yang bisa saja menyetel batas sendiri).
func TestDBDsnOmitsDisabledTimeouts(t *testing.T) {
	cfg := &Config{DBHost: "h", DBUser: "u", DBName: "d", DBPort: "1", DBSSLMode: "disable"}

	dsn := cfg.DBDsn()
	for _, unwanted := range []string{"connect_timeout", "statement_timeout", "idle_in_transaction"} {
		if strings.Contains(dsn, unwanted) {
			t.Errorf("%q ikut terkirim padahal dimatikan:\n%s", unwanted, dsn)
		}
	}
}

func TestLoadReadsDatabaseTimeouts(t *testing.T) {
	// APP_ENV=development supaya jalur fail-closed JWT di Load() tidak mematikan
	// proses test. .env milik developer tidak menimpa variabel yang diset di sini.
	t.Setenv("APP_ENV", "development")
	t.Setenv("DB_CONNECT_TIMEOUT_SECS", "3")
	t.Setenv("DB_STATEMENT_TIMEOUT_SECS", "0")
	t.Setenv("DB_IDLE_TX_TIMEOUT_SECS", "90")

	cfg := Load()
	if cfg.DBConnectTimeoutSecs != 3 {
		t.Errorf("DBConnectTimeoutSecs = %d, ingin 3", cfg.DBConnectTimeoutSecs)
	}
	if cfg.DBStatementTimeoutSecs != 0 {
		t.Errorf("DBStatementTimeoutSecs = %d, ingin 0", cfg.DBStatementTimeoutSecs)
	}
	if cfg.DBIdleTxTimeoutSecs != 90 {
		t.Errorf("DBIdleTxTimeoutSecs = %d, ingin 90", cfg.DBIdleTxTimeoutSecs)
	}
	if strings.Contains(cfg.DBDsn(), "statement_timeout") {
		t.Errorf("statement_timeout yang dinolkan tetap masuk DSN:\n%s", cfg.DBDsn())
	}
}

// Link reset password tidak boleh menunjuk ke alamat lokal di production:
// email berisi token akan membuka localhost/LAN yang tidak bisa diakses
// pengguna publik, dan membocorkan topologi lokal.
func TestIsLocalOrigin(t *testing.T) {
	cases := []struct {
		name string
		raw  string
		want bool
	}{
		{"kosong dianggap lokal", "", true},
		{"url rusak dianggap lokal", "://rusak", true},
		{"tanpa host dianggap lokal", "https://", true},
		{"localhost", "http://localhost:3001", true},
		{"subdomain localhost", "http://app.localhost:3001", true},
		{"loopback ipv4", "http://127.0.0.1:8080", true},
		{"loopback ipv6", "http://[::1]:8080", true},
		{"lan 192.168", "http://192.168.18.18:8080", true},
		{"lan 10", "http://10.0.2.2:8080", true},
		{"lan 172.16", "http://172.16.0.5:8080", true},
		{"link local", "http://169.254.1.1:8080", true},
		{"unspecified", "http://0.0.0.0:8080", true},
		{"domain local", "http://altverse.local", true},
		{"hostname intranet tanpa titik", "http://serverku", true},
		{"skema bukan http", "ftp://altverse.web.id", true},
		{"domain publik https", "https://altverse.web.id", false},
		{"domain publik http", "http://altverse.web.id", false},
		{"subdomain publik", "https://api.altverse.web.id", false},
		{"ip publik", "https://8.8.8.8", false},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if got := IsLocalOrigin(tc.raw); got != tc.want {
				t.Errorf("IsLocalOrigin(%q) = %v, ingin %v", tc.raw, got, tc.want)
			}
		})
	}
}

func prodResetCfg() *Config {
	return &Config{
		AppEnv:       "production",
		AppURL:       "https://api.altverse.web.id",
		WebAppURL:    "https://altverse.web.id",
		SMTPHost:     "smtp-relay.brevo.com",
		SMTPFrom:     "mail@altverse.web.id",
		SMTPUsername: "login@smtp-brevo.com",
		SMTPPassword: "rahasia",
	}
}

func TestProductionResetBlockReason(t *testing.T) {
	t.Run("development membebaskan alamat lokal", func(t *testing.T) {
		cfg := prodResetCfg()
		cfg.AppEnv = "development"
		cfg.WebAppURL = "http://localhost:3001"
		cfg.SMTPUsername = ""
		cfg.SMTPPassword = ""
		if reason := cfg.ProductionResetBlockReason(); reason != "" {
			t.Errorf("development diblokir: %s", reason)
		}
	})
	t.Run("production aman lolos", func(t *testing.T) {
		if reason := prodResetCfg().ProductionResetBlockReason(); reason != "" {
			t.Errorf("konfigurasi production aman diblokir: %s", reason)
		}
	})
	t.Run("production menolak web app url localhost", func(t *testing.T) {
		cfg := prodResetCfg()
		cfg.WebAppURL = "http://localhost:3001"
		if cfg.ProductionResetBlockReason() == "" {
			t.Error("localhost lolos di production")
		}
	})
	t.Run("production menolak web app url lan", func(t *testing.T) {
		cfg := prodResetCfg()
		cfg.WebAppURL = "http://192.168.18.18:3001"
		if cfg.ProductionResetBlockReason() == "" {
			t.Error("IP LAN lolos di production")
		}
	})
	t.Run("production menolak base url default lokal", func(t *testing.T) {
		cfg := prodResetCfg()
		cfg.WebAppURL = ""
		cfg.AppURL = "http://localhost:8080"
		if cfg.ProductionResetBlockReason() == "" {
			t.Error("fallback APP_URL lokal lolos di production")
		}
	})
	t.Run("production menolak link http publik", func(t *testing.T) {
		cfg := prodResetCfg()
		cfg.WebAppURL = "http://altverse.web.id"
		if cfg.ProductionResetBlockReason() == "" {
			t.Error("token reset lewat http polos lolos di production")
		}
	})
	t.Run("production menolak smtp tanpa username", func(t *testing.T) {
		cfg := prodResetCfg()
		cfg.SMTPUsername = ""
		if cfg.ProductionResetBlockReason() == "" {
			t.Error("SMTP tanpa username lolos di production")
		}
	})
	t.Run("production menolak smtp tanpa password", func(t *testing.T) {
		cfg := prodResetCfg()
		cfg.SMTPPassword = ""
		if cfg.ProductionResetBlockReason() == "" {
			t.Error("SMTP tanpa password lolos di production")
		}
	})
}

// Secret dev yang sudah beredar tidak boleh bisa menerbitkan sesi production
// bila .env lokal tanpa sengaja terbawa ke server.
func TestProductionJWTSecretError(t *testing.T) {
	rejected := []string{
		"",
		"change-this-super-secret-key",
		"dGhpcy1pcy1hLWRldi1vbmx5LWp3dC1zZWNyZXQtY2hhbmdlLWluLXByb2Q=",
		"pendek",
	}
	for _, secret := range rejected {
		if productionJWTSecretError(secret) == nil {
			t.Errorf("secret %q diterima di production", secret)
		}
	}
	valid := "rahasia-acak-production-yang-cukup-panjang-123456"
	if err := productionJWTSecretError(valid); err != nil {
		t.Errorf("secret acak panjang ditolak: %v", err)
	}
}

func TestGoogleAudiencesSupportsCommaSeparatedAndDeduplicates(t *testing.T) {
	cfg := &Config{
		GoogleClientID:        "web-1.apps.googleusercontent.com, web-2.apps.googleusercontent.com ",
		GoogleAndroidClientID: "android-1.apps.googleusercontent.com,web-1.apps.googleusercontent.com",
		GoogleIOSClientID:     " ",
	}
	got := cfg.GoogleAudiences()
	want := []string{
		"web-1.apps.googleusercontent.com",
		"web-2.apps.googleusercontent.com",
		"android-1.apps.googleusercontent.com",
	}
	if len(got) != len(want) {
		t.Fatalf("GoogleAudiences() = %v, want %v", got, want)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Errorf("GoogleAudiences()[%d] = %q, want %q", i, got[i], want[i])
		}
	}
	if pub := cfg.GooglePublicClientID(); pub != "web-1.apps.googleusercontent.com" {
		t.Errorf("GooglePublicClientID() = %q, want web-1", pub)
	}
}
