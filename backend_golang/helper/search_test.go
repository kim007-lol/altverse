package helper

import "testing"

func TestContainsILikeEscapesUserWildcards(t *testing.T) {
	if got := ContainsILike(`50%_\`); got != `%50\%\_\\%` {
		t.Fatalf("literal search pattern = %q", got)
	}
}
