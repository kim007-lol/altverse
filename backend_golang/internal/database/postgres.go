package database

import (
	"log"
	"os"
	"strconv"
	"time"

	"aureader/backend/config"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

var DB *gorm.DB

// Connect initialises a GORM connection pool to PostgreSQL with automatic
// startup retry and pool tuning for high-concurrency load balancing.
func Connect(cfg *config.Config) *gorm.DB {
	logLevel := logger.Silent
	if !cfg.IsProduction() {
		logLevel = logger.Warn
	}

	gormLogger := logger.New(
		log.New(log.Writer(), "\r\n", log.LstdFlags),
		logger.Config{
			SlowThreshold:             250 * time.Millisecond,
			LogLevel:                  logLevel,
			IgnoreRecordNotFoundError: true,
			Colorful:                  !cfg.IsProduction(),
		},
	)

	var (
		db  *gorm.DB
		err error
	)
	for attempt := 1; attempt <= 4; attempt++ {
		db, err = gorm.Open(postgres.New(postgres.Config{
			DSN:                  cfg.DBDsn(),
			PreferSimpleProtocol: true, // Wajib untuk kompatibilitas PgBouncer / Supabase Pooler ratusan ribu user
		}), &gorm.Config{
			Logger:                                   gormLogger,
			DisableForeignKeyConstraintWhenMigrating: true,
			TranslateError:                           true,
			PrepareStmt:                              false,
		})
		if err == nil {
			break
		}
		log.Printf("[DB] Percobaan koneksi ke-%d gagal: %v (mencoba ulang...)", attempt, err)
		time.Sleep(time.Duration(attempt) * 800 * time.Millisecond)
	}
	if err != nil {
		log.Fatalf("[DB] Failed to connect to PostgreSQL: %v", err)
	}

	sqlDB, err := db.DB()
	if err != nil {
		log.Fatalf("[DB] Failed to get underlying sql.DB: %v", err)
	}

	maxOpen := envInt("DB_MAX_OPEN_CONNS", 25)
	maxIdle := envInt("DB_MAX_IDLE_CONNS", 12)
	if maxIdle > maxOpen {
		maxIdle = maxOpen
	}

	sqlDB.SetMaxOpenConns(maxOpen)
	sqlDB.SetMaxIdleConns(maxIdle)
	sqlDB.SetConnMaxLifetime(5 * time.Minute)
	sqlDB.SetConnMaxIdleTime(90 * time.Second)

	if err := sqlDB.Ping(); err != nil {
		log.Fatalf("[DB] PostgreSQL ping failed: %v", err)
	}

	log.Printf("[DB] PostgreSQL connected — %s:%s/%s (maxOpen=%d maxIdle=%d)", cfg.DBHost, cfg.DBPort, cfg.DBName, maxOpen, maxIdle)

	DB = db
	return db
}

func envInt(key string, fallback int) int {
	if raw := os.Getenv(key); raw != "" {
		if v, err := strconv.Atoi(raw); err == nil && v > 0 {
			return v
		}
	}
	return fallback
}
