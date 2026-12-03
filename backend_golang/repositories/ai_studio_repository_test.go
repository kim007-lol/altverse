package repositories

import (
	"aureader/backend/models"
	"context"
	"database/sql/driver"
	"errors"
	"gorm.io/gorm"
	"testing"
	"time"
)

func TestAIJobLookupByRequestIsOwnedReadOnlyAndDoesNotReserveQuota(t *testing.T) {
	for _, found := range []bool{true, false} {
		step := episodeSQLStep{pattern: `^SELECT ai_generation_logs\.\* FROM "ai_generation_logs" JOIN cnt_episodes .*JOIN cnt_series .*WHERE .*request_id = .*author_id = .*episode_id = .*deleted_at IS NULL`, columns: []string{"id", "author_id", "episode_id", "series_id", "status"}, check: func(args []driver.NamedValue) {
			if len(args) < 4 || args[0].Value != "lost-request" || args[1].Value != int64(7) || args[2].Value != int64(12) || args[3].Value != int64(7) {
				t.Errorf("unscoped lookup args: %v", args)
			}
		}}
		if found {
			step.values = [][]driver.Value{{"finished-job", int64(7), int64(12), int64(5), "succeeded"}}
		}
		repo := NewAIStudioRepository(episodeTestDB(t, step))
		lookup, ok := any(repo).(interface {
			JobByRequest(context.Context, uint64, uint64, string) (*models.AIJob, error)
		})
		if !ok {
			t.Fatal("missing read-only request recovery lookup")
		}
		job, err := lookup.JobByRequest(context.Background(), 7, 12, "lost-request")
		if found && (err != nil || job.ID != "finished-job") {
			t.Fatalf("lookup failed: %+v %v", job, err)
		}
		if !found && !errors.Is(err, gorm.ErrRecordNotFound) {
			t.Fatalf("foreign or missing job was not denied: %v", err)
		}
	}
}

func TestAIFingerprintDetectsManualSourceEditsButNotViews(t *testing.T) {
	s := &AICanvasSnapshot{Series: models.Series{ID: 1, AuType: "classic"}, Episode: models.Episode{ID: 2, SeriesID: 1}, Panels: []models.ClassicPanel{{ID: 3, Position: 1, DocHash: "old"}}}
	old := s.Fingerprint()
	s.Episode.TotalViews = 99
	if s.Fingerprint() != old {
		t.Fatal("reader engagement invalidated author source")
	}
	s.Panels[0].DocHash = "manual-edit"
	if s.Fingerprint() == old {
		t.Fatal("manual edit remained invisible to AI CAS")
	}
	s.Panels[0].DocHash = "old"
	s.Series.ID = 4
	if s.Fingerprint() == old {
		t.Fatal("fingerprint is not series scoped")
	}
}

func TestAIReserveIdempotentRetryDoesNotReserveAgain(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"},
		episodeSQLStep{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(7)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_series" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(1)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_episodes" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(12)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(7)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "ai_generation_logs" WHERE`, columns: []string{"id", "request_hash", "episode_id", "action"}, values: [][]driver.Value{{"existing", "same", int64(12), "chat"}}}, episodeSQLStep{pattern: "^COMMIT$"})
	job, created, err := NewAIStudioRepository(db).Reserve(context.Background(), &models.AIJob{AuthorID: 7, EpisodeID: 12, RequestID: "same", RequestHash: "same", Action: "chat"}, AIQuotaLimits{})
	if err != nil || created || job.ID != "existing" {
		t.Fatalf("retry=%+v created=%v err=%v", job, created, err)
	}
}

func TestAIReserveSerializesUserAndRejectsActiveJobBeforeUsage(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"},
		episodeSQLStep{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(7)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_series" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(1)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_episodes" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(12)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(7)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "ai_generation_logs" WHERE`, columns: []string{"id"}},
		episodeSQLStep{pattern: `^SELECT count\(\*\) FROM "ai_generation_logs" WHERE`, columns: []string{"count"}, values: [][]driver.Value{{int64(1)}}}, episodeSQLStep{pattern: "^ROLLBACK$"})
	_, created, err := NewAIStudioRepository(db).Reserve(context.Background(), &models.AIJob{AuthorID: 7, EpisodeID: 12, RequestID: "new", Action: "chat", QuotaDay: time.Now()}, AIQuotaLimits{ChatFree: 25})
	if !errors.Is(err, ErrAIActiveJob) || created {
		t.Fatalf("active job admission: %v", err)
	}
}

func TestAIReserveRejectsRequestIDReuseForDifferentOperation(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"},
		episodeSQLStep{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(7)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_series" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(1)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_episodes" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(12)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(7)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "ai_generation_logs" WHERE`, columns: []string{"id", "request_hash", "episode_id", "action"}, values: [][]driver.Value{{"existing", "original", int64(12), "chat"}}}, episodeSQLStep{pattern: "^ROLLBACK$"})
	_, _, err := NewAIStudioRepository(db).Reserve(context.Background(), &models.AIJob{AuthorID: 7, EpisodeID: 12, RequestID: "same", RequestHash: "different", Action: "chat"}, AIQuotaLimits{})
	if !errors.Is(err, ErrAIConflict) {
		t.Fatalf("request identity collision accepted: %v", err)
	}
}
