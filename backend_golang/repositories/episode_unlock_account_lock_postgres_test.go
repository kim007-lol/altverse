package repositories

import (
	"context"
	"errors"
	"os"
	"regexp"
	"strings"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/platformsettings"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/stdlib"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

type unlockAccountsFixture struct {
	db, worker *gorm.DB
	workerPID  int
}

func ownedUnlockAccountsPostgres(t *testing.T, price int) unlockAccountsFixture {
	t.Helper()
	dsn := os.Getenv("ALTVERSE_ROUTING_QC_DSN")
	if dsn == "" {
		t.Skip("requires isolated loopback PostgreSQL unlock fixture")
	}
	const ownedDSN = "postgres://qc:local-qc-only@127.0.0.1:55442/altverse_qc?sslmode=disable"
	if dsn != ownedDSN {
		t.Fatal("refusing non-fixture unlock database")
	}
	schema := "qc_unlock_accounts_" + strings.ReplaceAll(uuid.NewString(), "-", "")
	if !regexp.MustCompile(`^qc_unlock_accounts_[a-f0-9]{32}$`).MatchString(schema) {
		t.Fatal("invalid owned unlock namespace")
	}
	open := func(searchPath, application string, maximum int) *gorm.DB {
		config, err := pgx.ParseConfig(dsn)
		if err != nil || config.Host != "127.0.0.1" || config.Port != 55442 || config.Database != "altverse_qc" {
			t.Fatal("unlock fixture connection rejected")
		}
		config.RuntimeParams = map[string]string{"search_path": searchPath, "application_name": application, "statement_timeout": "6000", "lock_timeout": "5000"}
		config.DefaultQueryExecMode = pgx.QueryExecModeSimpleProtocol
		config.ConnectTimeout = 3 * time.Second
		pool := stdlib.OpenDB(*config)
		pool.SetMaxOpenConns(maximum)
		pool.SetMaxIdleConns(maximum)
		db, err := gorm.Open(postgres.New(postgres.Config{Conn: pool}), &gorm.Config{Logger: logger.Default.LogMode(logger.Silent)})
		if err != nil {
			_ = pool.Close()
			t.Fatal("owned unlock database unavailable")
		}
		t.Cleanup(func() { _ = pool.Close() })
		return db
	}
	bootstrap := open("public", "qc_unlock_bootstrap", 2)
	if err := bootstrap.Exec("CREATE SCHEMA " + schema).Error; err != nil {
		t.Fatal("owned unlock namespace creation failed")
	}
	// Concurrency needs independently committed connections. Cleanup is limited
	// to this generated, validated namespace on the exact local fixture DSN.
	t.Cleanup(func() {
		if dsn != ownedDSN || !regexp.MustCompile(`^qc_unlock_accounts_[a-f0-9]{32}$`).MatchString(schema) {
			t.Error("owned unlock cleanup boundary rejected")
			return
		}
		ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer cancel()
		if err := bootstrap.WithContext(ctx).Exec("DROP SCHEMA " + schema + " CASCADE").Error; err != nil {
			t.Error("owned unlock namespace cleanup failed")
		}
	})
	db := open(schema, "qc_unlock_observer", 4)
	for _, statement := range []string{
		`CREATE TABLE usr_users (id bigint PRIMARY KEY, role text NOT NULL, coins integer NOT NULL,
		 deleted_at timestamptz, account_erased_at timestamptz, banned_until timestamptz, token_valid_after timestamptz, updated_at timestamptz DEFAULT now())`,
		`CREATE TABLE cnt_series (id bigint PRIMARY KEY, author_id bigint REFERENCES usr_users, status text NOT NULL, deleted_at timestamptz)`,
		`CREATE TABLE cnt_episodes (id bigint PRIMARY KEY, series_id bigint REFERENCES cnt_series, price_coins integer NOT NULL,
		 status text NOT NULL, modern_source_type text NOT NULL, external_review_status text NOT NULL, deleted_at timestamptz)`,
		`CREATE TABLE trx_episode_unlocks (id bigserial PRIMARY KEY, user_id bigint REFERENCES usr_users, episode_id bigint REFERENCES cnt_episodes,
		 coins_spent integer NOT NULL, created_at timestamptz NOT NULL DEFAULT now(), UNIQUE(user_id,episode_id))`,
		`CREATE TABLE trx_transactions (id bigserial PRIMARY KEY, user_id bigint REFERENCES usr_users, type text NOT NULL, coins integer NOT NULL,
		 amount_idr numeric NOT NULL DEFAULT 0, reference_id text, description text, created_at timestamptz NOT NULL DEFAULT now())`,
		`CREATE TABLE usr_refresh_tokens (id bigserial PRIMARY KEY, user_id bigint REFERENCES usr_users, token_id text, expires_at timestamptz)`,
		`INSERT INTO usr_users (id,role,coins) VALUES (1,'author',20),(9,'reader',100),(10,'author',30)`,
		`INSERT INTO cnt_series (id,author_id,status) VALUES (5,1,'ongoing'),(6,10,'ongoing')`,
		`INSERT INTO usr_refresh_tokens (user_id,token_id,expires_at) VALUES (1,'owned-author-refresh',now()+interval '1 day')`,
	} {
		if err := db.Exec(statement).Error; err != nil {
			t.Fatal("owned unlock schema setup failed: ", err)
		}
	}
	if err := db.Exec("INSERT INTO cnt_episodes (id,series_id,price_coins,status,modern_source_type,external_review_status) VALUES (12,5,?,'published','studio','approved')", price).Error; err != nil {
		t.Fatal(err)
	}
	worker := open(schema, "qc_unlock_worker", 1)
	var pid int
	if err := worker.Raw("SELECT pg_backend_pid()").Scan(&pid).Error; err != nil || pid <= 0 {
		t.Fatal("owned unlock worker PID unavailable")
	}
	return unlockAccountsFixture{db: db, worker: worker, workerPID: pid}
}

func waitForUnlockAccountBlock(t *testing.T, ctx context.Context, fixture unlockAccountsFixture) {
	t.Helper()
	tick := time.NewTicker(10 * time.Millisecond)
	defer tick.Stop()
	for {
		var waiting bool
		err := fixture.db.WithContext(ctx).Raw("SELECT EXISTS(SELECT 1 FROM pg_stat_activity WHERE pid=? AND application_name='qc_unlock_worker' AND wait_event_type='Lock')", fixture.workerPID).Scan(&waiting).Error
		if err != nil {
			t.Fatal("owned unlock wait state unavailable")
		}
		if waiting {
			return
		}
		select {
		case <-tick.C:
		case <-ctx.Done():
			t.Fatal("unlock did not reach the held author row")
		}
	}
}

func assertUnlockAccountBalances(t *testing.T, db *gorm.DB, buyer, author int) {
	t.Helper()
	var rows []struct {
		ID    uint64
		Coins int
	}
	if err := db.Table("usr_users").Select("id, coins").Order("id ASC").Find(&rows).Error; err != nil || len(rows) != 3 || rows[0].Coins != author || rows[1].Coins != buyer || rows[2].Coins != 30 {
		t.Fatalf("unlock changed an unexpected balance: %#v error=%v", rows, err)
	}
}

func TestEpisodeUnlockPostgresAccountFirstAvoidsErasureDeadlock(t *testing.T) {
	fixture := ownedUnlockAccountsPostgres(t, 5)
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	erasure := fixture.db.WithContext(ctx).Begin()
	if erasure.Error != nil {
		t.Fatal(erasure.Error)
	}
	defer erasure.Rollback()
	if err := erasure.Exec("SELECT id FROM usr_users WHERE id=1 FOR UPDATE").Error; err != nil {
		t.Fatal(err)
	}
	done := make(chan error, 1)
	completed := false
	go func() { done <- NewEpisodeUnlockRepository(fixture.worker.WithContext(ctx)).Unlock(9, 12, 5, 1, 5) }()
	defer func() {
		cancel()
		_ = erasure.Rollback()
		if !completed {
			select {
			case <-done:
			case <-time.After(2 * time.Second):
				t.Error("owned unlock worker did not stop after cleanup")
			}
		}
	}()
	waitForUnlockAccountBlock(t, ctx, fixture)
	// Old order held this series while waiting for the author, so erasure
	// could not acquire it. A timeout here fails before PostgreSQL deadlock retry.
	lockCtx, lockCancel := context.WithTimeout(ctx, 750*time.Millisecond)
	err := erasure.WithContext(lockCtx).Exec("SELECT id FROM cnt_series WHERE id=5 FOR UPDATE").Error
	lockCancel()
	if err != nil {
		t.Fatal("account erasure could not acquire series while Unlock waited for author: ", err)
	}
	if err := erasure.Exec("UPDATE usr_users SET deleted_at=clock_timestamp(),account_erased_at=clock_timestamp(),token_valid_after=clock_timestamp() WHERE id=1").Error; err != nil {
		t.Fatal(err)
	}
	if err := erasure.Exec("DELETE FROM usr_refresh_tokens WHERE user_id=1").Error; err != nil {
		t.Fatal(err)
	}
	if err := erasure.Exec("UPDATE cnt_series SET deleted_at=clock_timestamp() WHERE id=5").Error; err != nil {
		t.Fatal(err)
	}
	if err := erasure.Commit().Error; err != nil {
		t.Fatal("owned erasure did not commit: ", err)
	}
	select {
	case err := <-done:
		completed = true
		if !errors.Is(err, ErrEpisodeUnavailable) {
			t.Fatal("unlock did not reject the erased account before payment: ", err)
		}
	case <-ctx.Done():
		t.Fatal("unlock did not finish after erasure committed")
	}
	assertUnlockAccountBalances(t, fixture.db, 100, 20)
	for _, table := range []string{"trx_episode_unlocks", "trx_transactions"} {
		var count int64
		if err := fixture.db.Table(table).Count(&count).Error; err != nil || count != 0 {
			t.Fatal("erased-author purchase changed unlock or ledger rows")
		}
	}
}

func TestEpisodeUnlockPostgresTimedBanAtOneCoinCannotChargeBuyer(t *testing.T) {
	fixture := ownedUnlockAccountsPostgres(t, 1)
	if platformsettings.RoyaltyPercent() != 100 {
		t.Fatal("fixture expects the current 100 percent royalty contract")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	ban := fixture.db.WithContext(ctx).Begin()
	if ban.Error != nil {
		t.Fatal(ban.Error)
	}
	defer ban.Rollback()
	if err := ban.Exec("SELECT id FROM usr_users WHERE id=1 FOR UPDATE").Error; err != nil {
		t.Fatal(err)
	}
	done := make(chan error, 1)
	completed := false
	go func() { done <- NewEpisodeUnlockRepository(fixture.worker.WithContext(ctx)).Unlock(9, 12, 5, 1, 1) }()
	defer func() {
		cancel()
		_ = ban.Rollback()
		if !completed {
			select {
			case <-done:
			case <-time.After(2 * time.Second):
				t.Error("owned timed-ban unlock worker did not stop")
			}
		}
	}()
	waitForUnlockAccountBlock(t, ctx, fixture)
	if err := ban.Exec("UPDATE usr_users SET banned_until=clock_timestamp()+interval '1 hour',token_valid_after=clock_timestamp() WHERE id=1").Error; err != nil {
		t.Fatal(err)
	}
	if err := ban.Exec("DELETE FROM usr_refresh_tokens WHERE user_id=1").Error; err != nil {
		t.Fatal(err)
	}
	if err := ban.Commit().Error; err != nil {
		t.Fatal(err)
	}
	select {
	case err := <-done:
		completed = true
		if !errors.Is(err, ErrEpisodeUnavailable) {
			t.Fatal("one-coin unlock did not reject the timed ban: ", err)
		}
	case <-ctx.Done():
		t.Fatal("one-coin unlock did not finish after ban committed")
	}
	assertUnlockAccountBalances(t, fixture.db, 100, 20)
	var count int64
	if err := fixture.db.Table("trx_episode_unlocks").Count(&count).Error; err != nil || count != 0 {
		t.Fatal("timed-ban purchase persisted an unlock")
	}
	if err := fixture.db.Table("trx_transactions").Count(&count).Error; err != nil || count != 0 {
		t.Fatal("timed-ban purchase wrote ledger entries")
	}
}

func TestEpisodeUnlockPostgresAccountLocksPreserveSuccessfulPurchase(t *testing.T) {
	fixture := ownedUnlockAccountsPostgres(t, 5)
	repo := NewEpisodeUnlockRepository(fixture.worker)
	if err := repo.Unlock(9, 12, 5, 1, 5); err != nil {
		t.Fatal(err)
	}
	assertUnlockAccountBalances(t, fixture.db, 95, 25)
	if err := repo.Unlock(9, 12, 5, 1, 5); !errors.Is(err, ErrAlreadyUnlocked) {
		t.Fatal("second purchase was not rejected: ", err)
	}
	assertUnlockAccountBalances(t, fixture.db, 95, 25)
	var purchases, entries int64
	if err := fixture.db.Model(&models.EpisodeUnlock{}).Count(&purchases).Error; err != nil || purchases != 1 {
		t.Fatal("purchase idempotence changed")
	}
	if err := fixture.db.Model(&models.Transaction{}).Count(&entries).Error; err != nil || entries != 2 {
		t.Fatal("successful purchase did not retain the existing two-entry ledger")
	}
	var net int
	if err := fixture.db.Model(&models.Transaction{}).Select("COALESCE(SUM(coins),0)").Scan(&net).Error; err != nil || net != 0 {
		t.Fatal("100 percent royalty ledger does not balance")
	}
}

func TestEpisodeUnlockPostgresUnavailableBuyerCannotMoveCoins(t *testing.T) {
	fixture := ownedUnlockAccountsPostgres(t, 5)
	if err := fixture.db.Exec("UPDATE usr_users SET banned_until=clock_timestamp()+interval '1 hour' WHERE id=9").Error; err != nil {
		t.Fatal(err)
	}
	if err := NewEpisodeUnlockRepository(fixture.worker).Unlock(9, 12, 5, 1, 5); !errors.Is(err, ErrEpisodeUnavailable) {
		t.Fatal("restricted buyer was not rejected before purchase: ", err)
	}
	assertUnlockAccountBalances(t, fixture.db, 100, 20)
	for _, table := range []string{"trx_episode_unlocks", "trx_transactions"} {
		var count int64
		if err := fixture.db.Table(table).Count(&count).Error; err != nil || count != 0 {
			t.Fatal("restricted buyer persisted unlock or ledger rows")
		}
	}
}
