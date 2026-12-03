package repositories

import (
	"aureader/backend/models"
	"context"
	"errors"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
	"gorm.io/gorm"
)

// Reuse the guarded, unique loopback schema/independent-connection fixture.
// Its cleanup can only drop its own validated qc_unlock_accounts_<uuid> schema
// at 127.0.0.1:55442. The real additive AI migration supplies the actual FKs.
func ownedAIAccountLocksPostgres(t *testing.T) unlockAccountsFixture {
	t.Helper()
	fixture := ownedUnlockAccountsPostgres(t, 5)
	for _, statement := range []string{
		`ALTER TABLE usr_users ADD COLUMN author_pro_until timestamptz`,
		`ALTER TABLE cnt_series ADD COLUMN au_type text NOT NULL DEFAULT 'modern', ADD COLUMN title text NOT NULL DEFAULT 'Owned story'`,
		`ALTER TABLE cnt_episodes ADD COLUMN title text NOT NULL DEFAULT 'Owned episode', ADD COLUMN episode_number double precision NOT NULL DEFAULT 1,
		 ADD COLUMN modern_draft text, ADD COLUMN modern_published text, ADD COLUMN modern_revision integer NOT NULL DEFAULT 1,
		 ADD COLUMN au_schema_version integer NOT NULL DEFAULT 2, ADD COLUMN updated_at timestamptz DEFAULT now()`,
	} {
		if err := fixture.db.Exec(statement).Error; err != nil {
			t.Fatal("owned AI base schema setup failed: ", err)
		}
	}
	migration, err := os.ReadFile("../migrations/000030_create_ai_studio_series_memory.up.sql")
	if err != nil || fixture.db.Exec(string(migration)).Error != nil {
		t.Fatal("owned AI migration setup failed")
	}
	if _, _, err := NewAIStudioRepository(fixture.db).Rows(context.Background(), 1, 5, 12); err != nil {
		t.Fatal("owned AI rows setup failed: ", err)
	}
	return fixture
}

func ownedAIAccountChange(t *testing.T, db *gorm.DB) AIApplyChange {
	t.Helper()
	snap, err := NewAIStudioRepository(db).Canvas(context.Background(), 1, 12)
	if err != nil {
		t.Fatal(err)
	}
	ref := `{"format_version":2,"phone":{},"script":{"flow":{"scenes":[]}}}`
	return AIApplyChange{
		Record:         models.AIApply{ID: uuid.NewString(), AuthorID: 1, SeriesID: 5, EpisodeID: 12, RequestID: uuid.NewString(), ProposalID: uuid.NewString(), BeforeRef: "owned-private-snapshot"},
		ExpectedCanvas: snap.Fingerprint(), ExpectedSession: 1, ExpectedMemory: 1,
		SessionRef: "owned-private-session", ModernRef: &ref,
		Validate: func(current *AICanvasSnapshot) error { return nil },
	}
}

func TestAIAccountPostgresErasureDoesNotDeadlockReserveOrApply(t *testing.T) {
	for _, action := range []string{"reserve", "apply"} {
		t.Run(action, func(t *testing.T) {
			fixture := ownedAIAccountLocksPostgres(t)
			change := ownedAIAccountChange(t, fixture.db)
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
			go func() {
				repo := NewAIStudioRepository(fixture.worker)
				if action == "reserve" {
					_, _, err := repo.Reserve(ctx, &models.AIJob{ID: uuid.NewString(), AuthorID: 1, SeriesID: 5, EpisodeID: 12, RequestID: uuid.NewString(), Action: "chat", Bucket: "chat", Status: "queued", QuotaDay: time.Now()}, AIQuotaLimits{ChatFree: 25})
					done <- err
				} else {
					_, err := repo.Apply(ctx, change)
					done <- err
				}
			}()
			defer func() {
				cancel()
				_ = erasure.Rollback()
				if !completed {
					select {
					case <-done:
					case <-time.After(2 * time.Second):
						t.Error("owned AI worker did not stop after cleanup")
					}
				}
			}()
			waitForUnlockAccountBlock(t, ctx, fixture)
			// The old order already held Series while waiting for User. Account
			// erasure holds User first and therefore could not acquire Series.
			lockCtx, lockCancel := context.WithTimeout(ctx, 750*time.Millisecond)
			err := erasure.WithContext(lockCtx).Exec("SELECT id FROM cnt_series WHERE id=5 FOR UPDATE").Error
			lockCancel()
			if err != nil {
				t.Fatal("erasure cannot acquire Series while AI waits for User: ", err)
			}
			if err := erasure.Exec("UPDATE usr_users SET deleted_at=clock_timestamp(),account_erased_at=clock_timestamp() WHERE id=1").Error; err != nil {
				t.Fatal(err)
			}
			if err := erasure.Exec("UPDATE cnt_series SET deleted_at=clock_timestamp() WHERE id=5").Error; err != nil {
				t.Fatal(err)
			}
			if err := erasure.Commit().Error; err != nil {
				t.Fatal(err)
			}
			select {
			case err := <-done:
				completed = true
				if !errors.Is(err, gorm.ErrRecordNotFound) {
					t.Fatal("AI write did not reject erased ownership: ", err)
				}
			case <-ctx.Done():
				t.Fatal("AI did not finish after erasure committed")
			}
			for _, table := range []string{"ai_generation_logs", "ai_usage_daily", "ai_draft_applies"} {
				var count int64
				if err := fixture.db.Table(table).Count(&count).Error; err != nil || count != 0 {
					t.Fatal("erased-account AI write changed jobs, quota, or apply rows: ", table)
				}
			}
		})
	}
}

func TestAIAccountPostgresOrderPreservesSuccessfulWritesAndForeignKeys(t *testing.T) {
	fixture := ownedAIAccountLocksPostgres(t)
	repo := NewAIStudioRepository(fixture.db)
	change := ownedAIAccountChange(t, fixture.db)
	record, err := repo.Apply(context.Background(), change)
	if err != nil || record.ID != change.Record.ID {
		t.Fatal("owned Apply failed with real account/series/episode FKs: ", err)
	}
	job := &models.AIJob{ID: uuid.NewString(), AuthorID: 1, SeriesID: 5, EpisodeID: 12, RequestID: uuid.NewString(), RequestHash: strings.Repeat("a", 64), Action: "chat", Bucket: "chat", Status: "queued", QuotaDay: time.Now()}
	if _, created, err := repo.Reserve(context.Background(), job, AIQuotaLimits{ChatFree: 25}); err != nil || !created {
		t.Fatal("owned Reserve failed with real FKs: ", err)
	}
	if _, created, err := repo.Reserve(context.Background(), job, AIQuotaLimits{ChatFree: 25}); err != nil || created {
		t.Fatal("idempotent Reserve changed after lock fix: ", err)
	}
	var used int
	if err := fixture.db.Table("ai_usage_daily").Select("used").Scan(&used).Error; err != nil || used != 1 {
		t.Fatal("AI reservation did not consume exactly one quota unit")
	}
}

func TestAIAccountPostgresStaleCASCannotRestoreErasedPrivateRefs(t *testing.T) {
	for _, operation := range []string{"memory", "session"} {
		t.Run(operation, func(t *testing.T) {
			fixture := ownedAIAccountLocksPostgres(t)
			repo := NewAIStudioRepository(fixture.db)
			// Model a request that already read revision1 before account erasure.
			session := &models.AIEpisodeSession{AuthorID: 1, SeriesID: 5, EpisodeID: 12, Revision: 1, PayloadRef: "stale-private-ref", Stage: "brainstorm"}
			err := fixture.db.Transaction(func(tx *gorm.DB) error {
				for _, statement := range []string{
					"SELECT id FROM usr_users WHERE id=1 FOR UPDATE",
					"UPDATE usr_users SET deleted_at=clock_timestamp(),account_erased_at=clock_timestamp() WHERE id=1",
					"UPDATE cnt_series SET deleted_at=clock_timestamp() WHERE id=5",
					"UPDATE ai_series_memories SET payload_ref='' WHERE author_id=1",
					"UPDATE ai_episode_sessions SET payload_ref='' WHERE author_id=1",
				} {
					if err := tx.Exec(statement).Error; err != nil {
						return err
					}
				}
				return nil
			})
			if err != nil {
				t.Fatal("owned erasure fixture failed: ", err)
			}
			if operation == "memory" {
				err = repo.SaveMemory(context.Background(), 1, 5, 1, "stale-private-ref")
			} else {
				err = repo.SaveSession(context.Background(), session, 1)
			}
			if err == nil {
				t.Error("preauthorized stale CAS restored a private ref after erasure")
			}
			for _, table := range []string{"ai_series_memories", "ai_episode_sessions"} {
				var refs []string
				if err := fixture.db.Table(table).Where("author_id=1").Pluck("payload_ref", &refs).Error; err != nil || len(refs) != 1 || refs[0] != "" {
					t.Error("erased private reference was resurrected: ", table)
				}
			}
		})
	}
}

func TestAIAccountPostgresGuardedCASPreservesSuccessAndStaleRejection(t *testing.T) {
	fixture := ownedAIAccountLocksPostgres(t)
	repo := NewAIStudioRepository(fixture.db)
	if err := repo.SaveMemory(context.Background(), 1, 5, 1, "current-memory"); err != nil {
		t.Fatal(err)
	}
	if err := repo.SaveMemory(context.Background(), 1, 5, 1, "stale-memory"); !errors.Is(err, ErrAIConflict) {
		t.Fatal("stale memory revision must still conflict: ", err)
	}
	session := &models.AIEpisodeSession{AuthorID: 1, SeriesID: 5, EpisodeID: 12, Revision: 1, PayloadRef: "current-session", Stage: "brainstorm"}
	if err := repo.SaveSession(context.Background(), session, 1); err != nil || session.Revision != 2 {
		t.Fatal("owned session save failed: ", err)
	}
	session.PayloadRef = "stale-session"
	if err := repo.SaveSession(context.Background(), session, 1); !errors.Is(err, ErrAIConflict) || session.Revision != 2 {
		t.Fatal("stale session revision must still conflict without advancing: ", err)
	}
	for table, want := range map[string]string{"ai_series_memories": "current-memory", "ai_episode_sessions": "current-session"} {
		var refs []string
		if err := fixture.db.Table(table).Where("author_id=1").Pluck("payload_ref", &refs).Error; err != nil || len(refs) != 1 || refs[0] != want {
			t.Fatal("stale CAS changed the committed private reference")
		}
	}
}

func TestAIAccountPostgresRestrictedOwnerCannotFinishPreauthorizedWrite(t *testing.T) {
	for _, restriction := range []string{"timed-ban", "erased-with-deleted-cleared"} {
		for _, operation := range []string{"reserve", "apply", "memory", "session"} {
			t.Run(restriction+"/"+operation, func(t *testing.T) {
				fixture := ownedAIAccountLocksPostgres(t)
				repo := NewAIStudioRepository(fixture.db)
				change := ownedAIAccountChange(t, fixture.db)
				// These requests already hold pre-restriction revisions/fingerprints.
				statement := "UPDATE usr_users SET banned_until=clock_timestamp()+interval '1 hour' WHERE id=1"
				if restriction == "erased-with-deleted-cleared" {
					statement = "UPDATE usr_users SET account_erased_at=clock_timestamp(),deleted_at=NULL,banned_until=NULL WHERE id=1"
				}
				if err := fixture.db.Exec(statement).Error; err != nil {
					t.Fatal(err)
				}
				var err error
				switch operation {
				case "reserve":
					_, _, err = repo.Reserve(context.Background(), &models.AIJob{ID: uuid.NewString(), AuthorID: 1, SeriesID: 5, EpisodeID: 12, RequestID: uuid.NewString(), Action: "chat", Bucket: "chat", Status: "queued", QuotaDay: time.Now()}, AIQuotaLimits{ChatFree: 25})
				case "apply":
					_, err = repo.Apply(context.Background(), change)
				case "memory":
					err = repo.SaveMemory(context.Background(), 1, 5, 1, "blocked-private-ref")
				case "session":
					err = repo.SaveSession(context.Background(), &models.AIEpisodeSession{AuthorID: 1, SeriesID: 5, EpisodeID: 12, PayloadRef: "blocked-private-ref", Stage: "brainstorm"}, 1)
				}
				if !errors.Is(err, gorm.ErrRecordNotFound) {
					t.Fatal("restricted owner completed an AI write: ", err)
				}
				for _, table := range []string{"ai_generation_logs", "ai_usage_daily", "ai_draft_applies"} {
					var count int64
					if err := fixture.db.Table(table).Count(&count).Error; err != nil || count != 0 {
						t.Fatal("restricted AI write changed jobs, quota, or applies")
					}
				}
				for _, table := range []string{"ai_series_memories", "ai_episode_sessions"} {
					var refs []string
					if err := fixture.db.Table(table).Where("author_id=1").Pluck("payload_ref", &refs).Error; err != nil || len(refs) != 1 || refs[0] != "" {
						t.Fatal("restricted owner restored a private reference")
					}
				}
			})
		}
	}
}
