package repositories

import (
	"database/sql/driver"
	"errors"
	"testing"
)

func TestUnlockTransactionRechecksAvailabilityAndPriceBeforeCoinMovement(t *testing.T) {
	seriesCheck := episodeSQLStep{
		pattern: `^SELECT .* FROM "cnt_series" WHERE .*author_id = \$2 AND status <> \$3 AND deleted_at IS NULL .* FOR SHARE$`,
		columns: []string{"id"},
		values:  [][]driver.Value{{int64(5)}},
	}
	episodeCheck := episodeSQLStep{
		pattern: `^SELECT .*"price_coins".* FROM "cnt_episodes" WHERE .*series_id = \$2 AND status = \$3 AND deleted_at IS NULL\) AND \(\(modern_source_type <> 'external_link' OR external_review_status = 'approved'\)\) .* FOR SHARE$`,
		columns: []string{"id", "price_coins"},
		values:  [][]driver.Value{{int64(12), int64(20)}},
	}
	for _, tc := range []struct {
		name   string
		series bool
		found  bool
		want   error
	}{
		{"series no longer visible", false, false, ErrEpisodeUnavailable},
		{"episode no longer published", true, false, ErrEpisodeUnavailable},
		{"price changed since lookup", true, true, ErrEpisodePriceChanged},
	} {
		t.Run(tc.name, func(t *testing.T) {
			s, e := seriesCheck, episodeCheck
			steps := []episodeSQLStep{{pattern: "^BEGIN$"}}
			if !tc.series {
				s.values = nil
			}
			steps = append(steps, s)
			if tc.series {
				if !tc.found {
					e.values = nil
				}
				steps = append(steps, e)
			}
			steps = append(steps, episodeSQLStep{pattern: "^ROLLBACK$"})
			repo := NewEpisodeUnlockRepository(episodeTestDB(t, steps...))
			if err := repo.Unlock(7, 12, 5, 42, 15); !errors.Is(err, tc.want) {
				t.Fatalf("got %v, want %v", err, tc.want)
			}
		})
	}
}
