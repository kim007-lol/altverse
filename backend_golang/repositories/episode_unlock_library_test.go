package repositories

import (
	"database/sql/driver"
	"encoding/json"
	"testing"
)

func TestUnlockLibraryIncludesOnlyPublicSeriesMetadata(t *testing.T) {
	db := episodeTestDB(t,
		episodeSQLStep{
			pattern: `^SELECT count\(\*\) FROM "trx_episode_unlocks" WHERE user_id = \$1 AND \(EXISTS \(SELECT 1 FROM cnt_episodes AS visible_episode WHERE visible_episode\.id = trx_episode_unlocks\.episode_id AND visible_episode\.deleted_at IS NULL AND visible_episode\.status = 'published' AND .*visible_series\.id = visible_episode\.series_id AND visible_series\.deleted_at IS NULL.*visible_author\.id = visible_series\.author_id AND ` + unlockActiveAuthorGuard + `.*\)$`,
			columns: []string{"count"}, values: [][]driver.Value{{int64(2)}},
			check: func(args []driver.NamedValue) {
				if len(args) != 1 || args[0].Value != int64(7) {
					t.Error("unlock library query is not scoped to the reader")
				}
			},
		},
		episodeSQLStep{
			pattern: `^SELECT \* FROM "trx_episode_unlocks" WHERE user_id = \$1 AND \(EXISTS \(SELECT 1 FROM cnt_episodes AS visible_episode.*visible_episode\.deleted_at IS NULL AND visible_episode\.status = 'published'.*visible_series\.deleted_at IS NULL.*` + unlockActiveAuthorGuard + `.*ORDER BY created_at DESC, id DESC LIMIT \$2$`,
			columns: []string{"id", "user_id", "episode_id", "coins_spent"},
			values:  [][]driver.Value{{int64(31), int64(7), int64(12), int64(20)}, {int64(30), int64(7), int64(13), int64(15)}},
		},
		episodeSQLStep{
			pattern: `^SELECT \* FROM "cnt_episodes" WHERE "cnt_episodes"\."id" IN \(\$1,\$2\)$`,
			columns: []string{"id", "series_id", "title", "episode_number", "price_coins"},
			values:  [][]driver.Value{{int64(12), int64(5), "Awal", float64(1), int64(20)}, {int64(13), int64(5), "Lanjutan", float64(2), int64(15)}},
		},
		episodeSQLStep{
			// An exact projection also rejects SELECT *, author data and private
			// series JSON. No additional query is permitted by this SQL fixture.
			pattern: `^SELECT "id","title","slug","cover_url","au_type" FROM "cnt_series" WHERE "cnt_series"\."id" = \$1$`,
			columns: []string{"id", "title", "slug", "cover_url", "au_type"},
			values:  [][]driver.Value{{int64(5), "Cerita Pilihan", "cerita-pilihan", "covers/pilihan.webp", "modern"}},
		},
	)
	unlocks, total, err := NewEpisodeUnlockRepository(db).ListByUser(7, 1, 20)
	if err != nil || total != 2 || len(unlocks) != 2 {
		t.Fatalf("unlock library read failed: total=%d rows=%d error=%v", total, len(unlocks), err)
	}
	for _, unlock := range unlocks {
		series := unlock.Episode.Series
		if series.ID != 5 || series.Title != "Cerita Pilihan" || series.Slug != "cerita-pilihan" || series.CoverURL == nil || *series.CoverURL != "covers/pilihan.webp" || series.AuType != "modern" {
			t.Fatal("unlocked episode is missing public series metadata")
		}
		if series.Author.ID != 0 || series.AuthorID != 0 || series.Characters != nil || series.PhoneConfig != nil || series.ClassicTemplates != nil {
			t.Fatal("unlock library loaded unnecessary private series fields")
		}
	}
	if unlocks[0].Episode.Title != "Awal" || unlocks[0].CoinsSpent != 20 || !unlocks[0].Episode.IsPremium {
		t.Fatal("series preload changed existing episode or purchase metadata")
	}
	raw, err := json.Marshal(unlocks)
	if err != nil {
		t.Fatal(err)
	}
	var payload []struct {
		Episode struct {
			Series struct {
				ID       uint64  `json:"id"`
				Title    string  `json:"title"`
				Slug     string  `json:"slug"`
				CoverURL *string `json:"cover_url"`
				AuType   string  `json:"au_type"`
			} `json:"series"`
		} `json:"episode"`
	}
	if json.Unmarshal(raw, &payload) != nil || payload[0].Episode.Series.Title != "Cerita Pilihan" || payload[0].Episode.Series.CoverURL == nil {
		t.Fatal("public series metadata did not reach the reader response shape")
	}
}
