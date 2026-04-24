package services

import (
	"testing"
)

func TestResolveBadgeMetaAllSeededAndTournamentBadges(t *testing.T) {
	cases := []struct {
		slug       string
		condType   string
		condVal    int
		wantCat    string
		wantTier   string
		wantSeason bool
	}{
		{"first-read", BadgeCondReads, 1, "reader", "bronze", false},
		{"avid-reader", BadgeCondReads, 50, "reader", "silver", false},
		{"bookworm", BadgeCondReads, 200, "reader", "gold", false},
		{"social-butterfly", BadgeCondFollows, 10, "reader", "bronze", false},
		{"first-fan", BadgeCondFollowers, 1, "author", "bronze", false},
		{"popular-author", BadgeCondFollowers, 50, "author", "silver", false},
		{"rising-star", BadgeCondFollowers, 500, "author", "gold", false},
		{"patron", BadgeCondCoinsSpent, 100, "supporter", "silver", false},
		{"big-spender", BadgeCondCoinsSpent, 1000, "supporter", "gold", false},
		{"season-champion", "tournament_rank", 1, "reader", "legendary", true},
		{"season-runner-up", "tournament_rank", 2, "reader", "gold", true},
		{"season-bronze", "tournament_rank", 3, "reader", "silver", true},
		{"top-10-global", "tournament_rank", 10, "reader", "silver", true},
		{"author-of-the-season", "author_rank", 1, "author", "legendary", true},
		{"elite-author", "author_rank", 2, "author", "gold", true},
		{"rising-author", "author_rank", 3, "author", "silver", true},
		{"top-author", "author_rank", 10, "author", "silver", true},
		{"emperor-supporter", "supporter_rank", 1, "supporter", "legendary", true},
		{"royal-supporter", "supporter_rank", 3, "supporter", "gold", true},
		{"top-supporter", "supporter_rank", 10, "supporter", "silver", true},
		// Custom fallback
		{"custom-author-1000", BadgeCondFollowers, 1000, "author", "gold", false},
	}

	for _, tc := range cases {
		got := ResolveBadgeMeta(tc.slug, tc.condType, tc.condVal)
		if got.Category != tc.wantCat || got.Tier != tc.wantTier || got.IsSeasonal != tc.wantSeason {
			t.Errorf("ResolveBadgeMeta(%q) = %+v, want cat=%q tier=%q seasonal=%v",
				tc.slug, got, tc.wantCat, tc.wantTier, tc.wantSeason)
		}
		if got.TierOrder < 1 || got.TierOrder > 4 {
			t.Errorf("ResolveBadgeMeta(%q) invalid TierOrder=%d", tc.slug, got.TierOrder)
		}
	}
}

func TestComputeQualifiedAuthorTier(t *testing.T) {
	cases := []struct {
		name  string
		stats AuthorTierStats
		want  string
	}{
		{"new author", AuthorTierStats{}, "bronze"},
		{"enough followers but not episodes", AuthorTierStats{Followers: 150, PublishedEpisodes: 4}, "bronze"},
		{"silver threshold", AuthorTierStats{Followers: 100, PublishedEpisodes: 5}, "silver"},
		{"gold requires views", AuthorTierStats{Followers: 1200, PublishedEpisodes: 5, TotalViews: 49999}, "silver"},
		{"gold threshold", AuthorTierStats{Followers: 1000, PublishedEpisodes: 5, TotalViews: 50000}, "gold"},
		{"diamond threshold", AuthorTierStats{Followers: 5000, PublishedEpisodes: 10, TotalViews: 200000}, "diamond"},
		{"popular requires completed series", AuthorTierStats{Followers: 12000, TotalViews: 500000, CompletedSeries: 0}, "diamond"},
		{"popular threshold", AuthorTierStats{Followers: 10000, CompletedSeries: 1}, "popular"},
	}

	for _, tc := range cases {
		if got := ComputeQualifiedAuthorTier(tc.stats); got != tc.want {
			t.Errorf("%s: ComputeQualifiedAuthorTier(%+v) = %q, want %q", tc.name, tc.stats, got, tc.want)
		}
	}
}

func TestAuthorTierProgressionAndBenefits(t *testing.T) {
	if NextAuthorTier("bronze") != "silver" {
		t.Fatalf("expected silver after bronze")
	}
	if NextAuthorTier("silver") != "gold" {
		t.Fatalf("expected gold after silver")
	}
	if NextAuthorTier("gold") != "diamond" {
		t.Fatalf("expected diamond after gold")
	}
	if NextAuthorTier("diamond") != "popular" {
		t.Fatalf("expected popular after diamond")
	}
	if NextAuthorTier("popular") != "" {
		t.Fatalf("expected empty next tier for popular")
	}
	if len(AuthorTierBenefits("bronze")) != 0 {
		t.Fatalf("bronze should have 0 special benefits")
	}
	if len(AuthorTierBenefits("popular")) != 4 {
		t.Fatalf("popular should unlock all 4 benefits, got %v", AuthorTierBenefits("popular"))
	}
}
