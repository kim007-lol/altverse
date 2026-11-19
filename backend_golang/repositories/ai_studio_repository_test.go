package repositories

import (
	"aureader/backend/models"
	"context"
	"database/sql/driver"
	"errors"
	"testing"
	"time"
)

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
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_series" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(1)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_episodes" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(12)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(7)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "ai_generation_logs" WHERE`, columns: []string{"id", "request_hash", "episode_id", "action"}, values: [][]driver.Value{{"existing", "original", int64(12), "chat"}}}, episodeSQLStep{pattern: "^ROLLBACK$"})
	_, _, err := NewAIStudioRepository(db).Reserve(context.Background(), &models.AIJob{AuthorID: 7, EpisodeID: 12, RequestID: "same", RequestHash: "different", Action: "chat"}, AIQuotaLimits{})
	if !errors.Is(err, ErrAIConflict) {
		t.Fatalf("request identity collision accepted: %v", err)
	}
}
