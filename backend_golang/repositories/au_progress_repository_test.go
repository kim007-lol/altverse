package repositories

import (
	"database/sql/driver"
	"errors"
	"strings"
	"testing"

	"aureader/backend/models"
)

func TestAUProgressRejectsStaleOrWrongModeWithoutOverwritingHistory(t *testing.T) {
	for _, tc := range []struct {
		name, mode string
		revision   int64
	}{
		{"old reader", "modern", 4},
		{"future revision", "modern", 6},
		{"legacy client cannot replace canonical progress", "classic", 0},
	} {
		t.Run(tc.name, func(t *testing.T) {
			db := episodeTestDB(t,
				episodeSQLStep{pattern: "^BEGIN$"},
				episodeSQLStep{pattern: `^SELECT .* FROM "cnt_series" WHERE .*status <>.*FOR SHARE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(5)}}},
				episodeSQLStep{pattern: `^SELECT .* FROM "cnt_episodes" WHERE .*status =.*FOR SHARE$`, columns: []string{"id", "modern_published", "modern_published_revision"}, values: [][]driver.Value{{int64(12), "r2://published", int64(5)}}},
				episodeSQLStep{pattern: "^ROLLBACK$"},
			)
			raw := `{"mode":"modern","revision":4}`
			row := models.ReadingHistory{UserID: 7, EpisodeID: 12, AuState: &raw}
			if err := SaveAUProgress(db, &row, 5, tc.mode, tc.revision, false); !errors.Is(err, ErrAUProgressRevision) {
				t.Fatalf("want stale-progress error, got %v", err)
			}
		})
	}
}

func TestAUProgressUpsertUsesCurrentPublicationAndPreservesOtherHistoryFields(t *testing.T) {
	raw := `{"mode":"modern","revision":5,"flow_state":{"scene_id":"answer"}}`
	db := episodeTestDB(t,
		episodeSQLStep{pattern: "^BEGIN$"},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_series" WHERE .*status <>.*FOR SHARE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(5)}}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_episodes" WHERE .*status =.*FOR SHARE$`, columns: []string{"id", "modern_published", "modern_published_revision"}, values: [][]driver.Value{{int64(12), "r2://published", int64(5)}}},
		episodeSQLStep{pattern: `^INSERT INTO "trc_reading_histories" .*ON CONFLICT \("user_id","episode_id"\) DO UPDATE SET "au_state"="excluded"."au_state","last_read_page"="excluded"."last_read_page","last_read_at"="excluded"."last_read_at","updated_at"="excluded"."updated_at" RETURNING "last_read_at"$`, columns: []string{"last_read_at"}, check: func(args []driver.NamedValue) {
			var stored bool
			for _, arg := range args {
				if value, ok := arg.Value.(string); ok && strings.Contains(value, "answer") {
					stored = true
				}
			}
			if !stored {
				t.Error("canonical graph state was not written")
			}
		}},
		episodeSQLStep{pattern: "^COMMIT$"},
	)
	row := models.ReadingHistory{UserID: 7, EpisodeID: 12, AuState: &raw, LastReadPage: 1}
	if err := SaveAUProgress(db, &row, 5, "modern", 5, false); err != nil {
		t.Fatal(err)
	}
}
