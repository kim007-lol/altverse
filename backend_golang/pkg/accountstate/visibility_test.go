package accountstate

import (
	"strings"
	"testing"
)

func TestVisibilityPredicatesCheckAccountAndTimedBan(t *testing.T) {
	for _, condition := range []string{ActiveSQL("u"), SeriesAuthorSQL("s"), EpisodeParentSQL("ep")} {
		for _, field := range []string{"deleted_at IS NULL", "account_erased_at IS NULL", "banned_until IS NULL", "banned_until <= CURRENT_TIMESTAMP"} {
			if !strings.Contains(condition, field) {
				t.Fatalf("missing restriction predicate %s", field)
			}
		}
	}
	for _, alias := range []string{"s; DROP TABLE usr_users", "s.id", "", "s WHERE true"} {
		t.Run(alias, func(t *testing.T) {
			defer func() {
				if recover() == nil {
					t.Fatal("untrusted SQL alias accepted")
				}
			}()
			SeriesAuthorSQL(alias)
		})
	}
}
