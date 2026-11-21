package repositories

import (
	"aureader/backend/models"
	"context"
	"errors"
	"os"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/stdlib"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

// Each opt-in test creates an additive owned schema in loopback altverse_qc.
// No application environment, external DB, cleanup DELETE, or DROP is used.
func ownedAIQuotaPostgres(t *testing.T) *gorm.DB {
	t.Helper()
	dsn := os.Getenv("ALTVERSE_ROUTING_QC_DSN")
	if dsn == "" {
		t.Skip("opt-in PostgreSQL AI quota fixture requires ALTVERSE_ROUTING_QC_DSN")
	}
	cfg, err := routingPostgresConfig(dsn)
	if err != nil {
		t.Fatal("AI quota fixture requires loopback altverse_qc")
	}
	conn := stdlib.OpenDB(*cfg)
	schema := "qc_aiquota_" + strings.ReplaceAll(uuid.NewString(), "-", "")
	if _, err = conn.ExecContext(context.Background(), "CREATE SCHEMA "+schema); err != nil {
		t.Fatal("cannot create owned AI quota schema")
	}
	_ = conn.Close()
	cfg.RuntimeParams["search_path"] = schema
	conn = stdlib.OpenDB(*cfg)
	conn.SetMaxOpenConns(12)
	t.Cleanup(func() { _ = conn.Close() })
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: conn}), &gorm.Config{Logger: logger.Default.LogMode(logger.Silent)})
	if err != nil {
		t.Fatal(err)
	}
	if err = db.AutoMigrate(&models.AIJob{}, &models.AIQuotaDay{}); err != nil {
		t.Fatal(err)
	}
	for _, sql := range []string{
		`CREATE TABLE cnt_series (id BIGINT PRIMARY KEY,author_id BIGINT NOT NULL,deleted_at TIMESTAMPTZ)`,
		`CREATE TABLE cnt_episodes (id BIGINT PRIMARY KEY,series_id BIGINT NOT NULL,deleted_at TIMESTAMPTZ)`,
		`CREATE TABLE usr_users (id BIGINT PRIMARY KEY,deleted_at TIMESTAMPTZ,author_pro_until TIMESTAMPTZ)`,
		`INSERT INTO usr_users(id) VALUES(7)`, `INSERT INTO cnt_series(id,author_id) VALUES(5,7)`, `INSERT INTO cnt_episodes(id,series_id) VALUES(12,5)`,
	} {
		if err = db.Exec(sql).Error; err != nil {
			t.Fatal(err)
		}
	}
	return db
}

func TestAIQuotaPostgresConcurrentFailureRefundIsExactlyOnce(t *testing.T) {
	db := ownedAIQuotaPostgres(t)
	repo := NewAIStudioRepository(db)
	ctx := context.Background()
	day := time.Date(2026, 11, 21, 0, 0, 0, 0, time.UTC)
	quota := models.AIQuotaDay{AuthorID: 7, Day: day, Bucket: "digest", Used: 2}
	job := models.AIJob{ID: uuid.NewString(), AuthorID: 7, SeriesID: 5, EpisodeID: 12, RequestID: "reserved", QuotaDay: day, Bucket: "digest", Action: "digest", Status: "running"}
	if err := db.Create(&quota).Error; err != nil {
		t.Fatal(err)
	}
	if err := db.Create(&job).Error; err != nil {
		t.Fatal(err)
	}
	var wins atomic.Int32
	var wg sync.WaitGroup
	for range 12 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			copy := job
			copy.Status = "failed"
			err := repo.Finish(ctx, &copy)
			if err == nil {
				wins.Add(1)
			} else if !errors.Is(err, ErrAIConflict) {
				t.Errorf("concurrent finish: %v", err)
			}
		}()
	}
	wg.Wait()
	used, err := repo.Quota(ctx, 7, day)
	if err != nil || wins.Load() != 1 || used["digest"] != 1 {
		t.Fatalf("refund race wins=%d quota=%v err=%v", wins.Load(), used, err)
	}
	var stored models.AIJob
	if err = db.First(&stored, "id = ?", job.ID).Error; err != nil || stored.Status != "failed" {
		t.Fatalf("terminal state missing: %+v %v", stored, err)
	}
	// A successful later request consumes one unit; repeating that request ID
	// is read-only and cannot replenish or reserve quota a second time.
	next := models.AIJob{ID: uuid.NewString(), AuthorID: 7, SeriesID: 5, EpisodeID: 12, RequestID: "after-refund", RequestHash: strings.Repeat("a", 64), QuotaDay: day, Bucket: "digest", Action: "digest", Status: "queued"}
	limits := AIQuotaLimits{DigestFree: 2, DigestPro: 2}
	if _, created, err := repo.Reserve(ctx, &next, limits); err != nil || !created {
		t.Fatalf("refunded slot not reusable: %v", err)
	}
	if _, created, err := repo.Reserve(ctx, &next, limits); err != nil || created {
		t.Fatalf("idempotent retry charged again: %v", err)
	}
	used, err = repo.Quota(ctx, 7, day)
	if err != nil || used["digest"] != 2 {
		t.Fatalf("later reservation quota=%v err=%v", used, err)
	}
}

func TestAIQuotaPostgresExpiredLeaseRefundsButSuccessKeepsQuota(t *testing.T) {
	db := ownedAIQuotaPostgres(t)
	repo := NewAIStudioRepository(db)
	ctx := context.Background()
	day := time.Now().UTC().Truncate(24 * time.Hour)
	if err := db.Create(&models.AIQuotaDay{AuthorID: 7, Day: day, Bucket: "chat", Used: 2}).Error; err != nil {
		t.Fatal(err)
	}
	expired := time.Now().Add(-time.Minute)
	job := models.AIJob{ID: uuid.NewString(), AuthorID: 7, SeriesID: 5, EpisodeID: 12, RequestID: "expired", QuotaDay: day, Bucket: "chat", Action: "chat", Status: "running", LeaseUntil: &expired}
	if err := db.Create(&job).Error; err != nil {
		t.Fatal(err)
	}
	if _, err := repo.Claim(ctx, time.Now()); !errors.Is(err, gorm.ErrRecordNotFound) {
		t.Fatalf("empty queue: %v", err)
	}
	if _, err := repo.Claim(ctx, time.Now()); !errors.Is(err, gorm.ErrRecordNotFound) {
		t.Fatal(err)
	}
	used, err := repo.Quota(ctx, 7, day)
	if err != nil || used["chat"] != 1 {
		t.Fatalf("expired lease refunded incorrectly: %v %v", used, err)
	}
	job.ID, job.RequestID, job.Status = uuid.NewString(), "succeeded", "running"
	if err := db.Create(&job).Error; err != nil {
		t.Fatal(err)
	}
	job.Status = "succeeded"
	if err := repo.Finish(ctx, &job); err != nil {
		t.Fatal(err)
	}
	used, err = repo.Quota(ctx, 7, day)
	if err != nil || used["chat"] != 1 {
		t.Fatalf("success unexpectedly refunded: %v %v", used, err)
	}
}
