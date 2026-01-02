package repositories

import (
	"database/sql/driver"
	"errors"
	"fmt"
	"testing"
)

const unlockActiveAuthorGuard = `visible_author\.deleted_at IS NULL AND visible_author\.account_erased_at IS NULL AND \(visible_author\.banned_until IS NULL OR visible_author\.banned_until <= CURRENT_TIMESTAMP\)`

func unlockAccountLock(t *testing.T, ids ...uint64) episodeSQLStep {
	t.Helper()
	values := make([][]driver.Value, len(ids))
	for i, id := range ids {
		values[i] = []driver.Value{int64(id)}
	}
	return episodeSQLStep{
		pattern: `^SELECT "id" FROM "usr_users" WHERE id IN .*usr_users\.deleted_at IS NULL AND usr_users\.account_erased_at IS NULL AND \(usr_users\.banned_until IS NULL OR usr_users\.banned_until <= CURRENT_TIMESTAMP\).*ORDER BY id ASC FOR UPDATE$`,
		columns: []string{"id"}, values: values,
		check: func(args []driver.NamedValue) {
			if len(args) != len(ids) {
				t.Error("purchase did not lock the unique participant accounts")
				return
			}
			for i, id := range ids {
				if args[i].Value != int64(id) {
					t.Error("purchase account locks are not in ascending ID order")
				}
			}
		},
	}
}

func TestUnlockTransactionRechecksAvailabilityAndPriceBeforeCoinMovement(t *testing.T) {
	seriesCheck := episodeSQLStep{
		pattern: `^SELECT .* FROM "cnt_series" WHERE .*author_id = \$2 AND status <> \$3 AND deleted_at IS NULL.*EXISTS \(SELECT 1 FROM usr_users AS visible_author WHERE visible_author\.id = cnt_series\.author_id AND ` + unlockActiveAuthorGuard + `.* FOR SHARE$`,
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
			steps := []episodeSQLStep{{pattern: "^BEGIN$"}, unlockAccountLock(t, 7, 42)}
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

func TestUnlockAccountLocksAreSortedAndDeduplicateSelfPurchase(t *testing.T) {
	for _, author := range []uint64{3, 7, 42} {
		t.Run(fmt.Sprint(author), func(t *testing.T) {
			ids := []uint64{7, author}
			if author < 7 {
				ids = []uint64{author, 7}
			} else if author == 7 {
				ids = []uint64{7}
			}
			db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, unlockAccountLock(t, ids...),
				episodeSQLStep{pattern: `^SELECT .* FROM "cnt_series" WHERE .*FOR SHARE$`, columns: []string{"id"}},
				episodeSQLStep{pattern: "^ROLLBACK$"})
			if err := NewEpisodeUnlockRepository(db).Unlock(7, 12, 5, author, 15); !errors.Is(err, ErrEpisodeUnavailable) {
				t.Fatal("participant locks did not precede content lookup: ", err)
			}
		})
	}
}

func TestUnlockInactiveParticipantStopsBeforeContentOrCoinMovement(t *testing.T) {
	for _, active := range [][]driver.Value{nil, {int64(7)}, {int64(42)}} {
		lock := unlockAccountLock(t, 7, 42)
		lock.values = nil
		for _, id := range active {
			lock.values = append(lock.values, []driver.Value{id})
		}
		db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, lock, episodeSQLStep{pattern: "^ROLLBACK$"})
		if err := NewEpisodeUnlockRepository(db).Unlock(7, 12, 5, 42, 15); !errors.Is(err, ErrEpisodeUnavailable) {
			t.Fatal("unavailable participant reached content or payment writes: ", err)
		}
	}
}
