package repositories

import (
	"aureader/backend/models"
	"context"
	"database/sql/driver"
	"errors"
	"testing"
	"time"
)

func TestAIDigestCacheCloneCreatesResultWithoutUsageReservation(t *testing.T) {
	source := &AICanvasSnapshot{Series: models.Series{ID: 1, AuType: "modern"}, Episode: models.Episode{ID: 12, SeriesID: 1}, Cast: []models.ClassicCharacter{}}
	db := episodeTestDB(t,
		episodeSQLStep{pattern: "^BEGIN$"},
		episodeSQLStep{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(7)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_series" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(1)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_episodes" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(12)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(7)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_episodes" WHERE`, columns: []string{"id", "series_id"}, values: [][]driver.Value{{int64(12), int64(1)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_series" WHERE .*FOR UPDATE$`, columns: []string{"id", "au_type"}, values: [][]driver.Value{{int64(1), "modern"}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_episodes" WHERE .*FOR UPDATE$`, columns: []string{"id", "series_id"}, values: [][]driver.Value{{int64(12), int64(1)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(7)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "ai_generation_logs" WHERE`, columns: []string{"id"}},
		episodeSQLStep{pattern: `^SELECT .* FROM "ai_generation_logs" WHERE`, columns: []string{"id"}, values: [][]driver.Value{{"cached"}}},
		episodeSQLStep{pattern: `^INSERT INTO "ai_generation_logs"`},
		episodeSQLStep{pattern: "^COMMIT$"},
	)
	job, err := NewAIStudioRepository(db).ReuseDigest(context.Background(), &models.AIJob{ID: "clone", AuthorID: 7, SeriesID: 1, EpisodeID: 12, Action: "digest", DigestHash: "hash", Status: "succeeded", ResultRef: "private-copy"}, "cached", 12, source.Fingerprint())
	if err != nil || job.ID != "clone" || job.Status != "succeeded" || job.InputTokens != 0 || job.OutputTokens != 0 {
		t.Fatalf("digest clone=%+v err=%v", job, err)
	}
}

func TestAIContextMembershipGuardRejectsAddedOrReorderedEarlierEpisode(t *testing.T) {
	for _, ids := range [][][]driver.Value{{{int64(1)}, {int64(2)}}, {{int64(2)}}} {
		db := episodeTestDB(t, episodeSQLStep{pattern: `^SELECT "id" FROM "cnt_episodes"`, columns: []string{"id"}, values: ids})
		if err := checkAISourceGuards(db, 7, 1, 3, []AISourceGuard{{EpisodeID: 1}}); !errors.Is(err, ErrAIConflict) {
			t.Fatalf("changed earlier membership accepted: %v", err)
		}
	}
}

func TestAIReserveUsesLiveFreeOrProTier(t *testing.T) {
	for _, pro := range []bool{false, true} {
		var expiry driver.Value
		if pro {
			expiry = time.Now().Add(time.Hour)
		}
		steps := []episodeSQLStep{
			{pattern: "^BEGIN$"},
			{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(7)}}},
			{pattern: `^SELECT .* FROM "cnt_series" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(1)}}},
			{pattern: `^SELECT .* FROM "cnt_episodes" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(12)}}},
			{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id", "author_pro_until"}, values: [][]driver.Value{{int64(7), expiry}}},
			{pattern: `^SELECT .* FROM "ai_generation_logs" WHERE`, columns: []string{"id"}},
			{pattern: `^SELECT count\(\*\) FROM "ai_generation_logs" WHERE`, columns: []string{"count"}, values: [][]driver.Value{{int64(0)}}},
			{pattern: `^INSERT INTO "ai_usage_daily"`},
			{pattern: `^SELECT .* FROM "ai_usage_daily" WHERE`, columns: []string{"used"}, values: [][]driver.Value{{int64(25)}}},
		}
		if pro {
			steps = append(steps, episodeSQLStep{pattern: `^UPDATE "ai_usage_daily"`}, episodeSQLStep{pattern: `^INSERT INTO "ai_generation_logs"`}, episodeSQLStep{pattern: "^COMMIT$"})
		} else {
			steps = append(steps, episodeSQLStep{pattern: "^ROLLBACK$"})
		}
		db := episodeTestDB(t, steps...)
		_, created, err := NewAIStudioRepository(db).Reserve(context.Background(), &models.AIJob{ID: "new", AuthorID: 7, SeriesID: 1, EpisodeID: 12, RequestID: "new", Action: "chat", Bucket: "chat", QuotaDay: time.Now()}, AIQuotaLimits{ChatFree: 25, ChatPro: 250})
		if pro && (err != nil || !created) || !pro && (!errors.Is(err, ErrAIQuota) || created) {
			t.Fatalf("pro=%v created=%v err=%v", pro, created, err)
		}
	}
}
