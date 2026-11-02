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
