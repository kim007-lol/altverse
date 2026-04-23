package services

import (
	"fmt"
	"strings"

	"gorm.io/gorm"
)

// BadgeMeta describes deterministic categorization and tiering for a badge.
// Category values: "reader" | "author" | "supporter"
// Tier values: "bronze" | "silver" | "gold" | "legendary"
type BadgeMeta struct {
	Category   string
	Tier       string
	TierOrder  int
	IsSeasonal bool
}

var canonicalBadgeMeta = map[string]BadgeMeta{
	// Reader milestones
	"first-read":       {Category: "reader", Tier: "bronze", TierOrder: 1, IsSeasonal: false},
	"avid-reader":      {Category: "reader", Tier: "silver", TierOrder: 2, IsSeasonal: false},
	"bookworm":         {Category: "reader", Tier: "gold", TierOrder: 3, IsSeasonal: false},
	"social-butterfly": {Category: "reader", Tier: "bronze", TierOrder: 1, IsSeasonal: false},

	// Author milestones
	"first-fan":      {Category: "author", Tier: "bronze", TierOrder: 1, IsSeasonal: false},
	"popular-author": {Category: "author", Tier: "silver", TierOrder: 2, IsSeasonal: false},
	"rising-star":    {Category: "author", Tier: "gold", TierOrder: 3, IsSeasonal: false},

	// Supporter milestones
	"patron":      {Category: "supporter", Tier: "silver", TierOrder: 2, IsSeasonal: false},
	"big-spender": {Category: "supporter", Tier: "gold", TierOrder: 3, IsSeasonal: false},

	// Seasonal tournament: Readers
	"season-champion":  {Category: "reader", Tier: "legendary", TierOrder: 4, IsSeasonal: true},
	"season-runner-up": {Category: "reader", Tier: "gold", TierOrder: 3, IsSeasonal: true},
	"season-bronze":    {Category: "reader", Tier: "silver", TierOrder: 2, IsSeasonal: true},
	"top-10-global":    {Category: "reader", Tier: "silver", TierOrder: 2, IsSeasonal: true},

	// Seasonal tournament: Authors
	"author-of-the-season": {Category: "author", Tier: "legendary", TierOrder: 4, IsSeasonal: true},
	"elite-author":         {Category: "author", Tier: "gold", TierOrder: 3, IsSeasonal: true},
	"rising-author":        {Category: "author", Tier: "silver", TierOrder: 2, IsSeasonal: true},
	"top-author":           {Category: "author", Tier: "silver", TierOrder: 2, IsSeasonal: true},

	// Seasonal tournament: Supporters
	"emperor-supporter": {Category: "supporter", Tier: "legendary", TierOrder: 4, IsSeasonal: true},
	"royal-supporter":   {Category: "supporter", Tier: "gold", TierOrder: 3, IsSeasonal: true},
	"top-supporter":     {Category: "supporter", Tier: "silver", TierOrder: 2, IsSeasonal: true},
}

// ResolveBadgeMeta returns deterministic category, tier, order, and seasonal flag
// for both seeded badges and any admin-created badge.
func ResolveBadgeMeta(slug, conditionType string, conditionValue int) BadgeMeta {
	key := strings.ToLower(strings.TrimSpace(slug))
	if meta, ok := canonicalBadgeMeta[key]; ok {
		return meta
	}

	cond := strings.ToLower(strings.TrimSpace(conditionType))
	category := "reader"
	isSeasonal := false
	switch cond {
	case BadgeCondFollowers:
		category = "author"
	case "author_rank":
		category = "author"
		isSeasonal = true
	case BadgeCondCoinsSpent:
		category = "supporter"
	case "supporter_rank":
		category = "supporter"
		isSeasonal = true
	case "tournament_rank":
		category = "reader"
		isSeasonal = true
	}

	tier := "bronze"
	order := 1
	if isSeasonal {
		switch {
		case conditionValue <= 1:
			tier, order = "legendary", 4
		case conditionValue <= 3:
			tier, order = "gold", 3
		default:
			tier, order = "silver", 2
		}
	} else {
		switch cond {
		case BadgeCondReads:
			if conditionValue >= 200 {
				tier, order = "gold", 3
			} else if conditionValue >= 50 {
				tier, order = "silver", 2
			}
		case BadgeCondFollowers:
			if conditionValue >= 500 {
				tier, order = "gold", 3
			} else if conditionValue >= 50 {
				tier, order = "silver", 2
			}
		case BadgeCondCoinsSpent:
			if conditionValue >= 1000 {
				tier, order = "gold", 3
			} else if conditionValue >= 100 {
				tier, order = "silver", 2
			}
		case BadgeCondFollows:
			if conditionValue >= 50 {
				tier, order = "gold", 3
			} else if conditionValue >= 25 {
				tier, order = "silver", 2
			}
		}
	}

	return BadgeMeta{
		Category:   category,
		Tier:       tier,
		TierOrder:  order,
		IsSeasonal: isSeasonal,
	}
}

// BadgeProgressForUser returns live progress counters for all evaluable milestone
// badge conditions in a single round-trip query.
func BadgeProgressForUser(db *gorm.DB, userID uint64) map[string]int64 {
	out := map[string]int64{
		BadgeCondReads:      0,
		BadgeCondFollows:    0,
		BadgeCondFollowers:  0,
		BadgeCondCoinsSpent: 0,
	}
	if db == nil || userID == 0 {
		return out
	}
	var row struct {
		EpisodesRead int64 `gorm:"column:episodes_read"`
		FollowsCount int64 `gorm:"column:follows_count"`
		FollowersCnt int64 `gorm:"column:followers_count"`
		CoinsSpent   int64 `gorm:"column:coins_spent"`
	}
	db.Raw(`
		SELECT
			(SELECT COUNT(*) FROM trc_reading_histories WHERE user_id = ?) AS episodes_read,
			(SELECT COUNT(*) FROM soc_follows WHERE follower_id = ?) AS follows_count,
			(SELECT COUNT(*) FROM soc_follows WHERE followed_id = ?) AS followers_count,
			COALESCE((SELECT SUM(ABS(coins)) FROM trx_transactions WHERE user_id = ? AND type = 'purchase'), 0) AS coins_spent
	`, userID, userID, userID, userID).Scan(&row)

	out[BadgeCondReads] = row.EpisodesRead
	out[BadgeCondFollows] = row.FollowsCount
	out[BadgeCondFollowers] = row.FollowersCnt
	out[BadgeCondCoinsSpent] = row.CoinsSpent
	return out
}

// ── Canonical Author Tiering Engine ──────────────────────────────────────────

// AuthorTierOrder defines the ascending progression of creator tiers.
var AuthorTierOrder = []string{"bronze", "silver", "gold", "diamond", "popular"}

// AuthorTierStats captures the live author metrics used for tier progression.
type AuthorTierStats struct {
	Followers         int64 `json:"followers"`
	PublishedEpisodes int64 `json:"published_episodes"`
	TotalViews        int64 `json:"total_views"`
	CompletedSeries   int64 `json:"completed_series"`
}

// AuthorTierRank maps a tier name to its ascending index (0..4).
func AuthorTierRank(tier string) int {
	switch strings.ToLower(strings.TrimSpace(tier)) {
	case "silver":
		return 1
	case "gold":
		return 2
	case "diamond":
		return 3
	case "popular":
		return 4
	default:
		return 0
	}
}

// NormalizeAuthorTier converts empty or unrecognized tier strings to "bronze".
func NormalizeAuthorTier(tier string) string {
	switch strings.ToLower(strings.TrimSpace(tier)) {
	case "bronze", "silver", "gold", "diamond", "popular":
		return strings.ToLower(strings.TrimSpace(tier))
	default:
		return "bronze"
	}
}

// ReaderBannerMinLevel is the minimum Reader level required to customize the
// Reader profile banner (Level 5 = Active Reader).
const ReaderBannerMinLevel = 5

// EffectiveReaderLevel resolves the highest level between stored level and
// XP-derived level so banner/progression checks never lag behind total XP.
func EffectiveReaderLevel(storedLevel, expPoints int) int {
	calc := CalculateLevel(expPoints)
	if storedLevel > calc {
		return storedLevel
	}
	return calc
}

// CanCustomizeReaderBanner reports whether a Reader meets the level threshold
// for uploading a custom Reader profile banner.
func CanCustomizeReaderBanner(level int) bool {
	return level >= ReaderBannerMinLevel
}

// CanCustomizeAuthorBanner reports whether an Author can upload a custom
// Author profile banner (Silver tier or higher, OR active Author Pro).
func CanCustomizeAuthorBanner(authorTier string, isAuthorPro bool) bool {
	if isAuthorPro {
		return true
	}
	return AuthorTierRank(authorTier) >= AuthorTierRank("silver")
}

// AuthorTierDisplayName returns the capitalized display name of a tier.
func AuthorTierDisplayName(tier string) string {
	switch NormalizeAuthorTier(tier) {
	case "silver":
		return "Silver"
	case "gold":
		return "Gold"
	case "diamond":
		return "Diamond"
	case "popular":
		return "Popular"
	default:
		return "Bronze"
	}
}

// NextAuthorTier returns the tier immediately above current, or "" if already Popular.
func NextAuthorTier(current string) string {
	idx := AuthorTierRank(current)
	if idx+1 >= len(AuthorTierOrder) {
		return ""
	}
	return AuthorTierOrder[idx+1]
}

// AuthorTierBenefits returns the unlocked benefit keys for a given author tier.
func AuthorTierBenefits(tier string) []string {
	switch NormalizeAuthorTier(tier) {
	case "silver":
		return []string{"banner_customization"}
	case "gold":
		return []string{"banner_customization", "tipping"}
	case "diamond":
		return []string{"banner_customization", "tipping", "priority_search"}
	case "popular":
		return []string{"banner_customization", "tipping", "priority_search", "verified_badge"}
	default:
		return []string{}
	}
}

// AllAuthorTierBenefits returns a copy of all tier -> benefit keys mappings.
func AllAuthorTierBenefits() map[string][]string {
	return map[string][]string{
		"bronze":  AuthorTierBenefits("bronze"),
		"silver":  AuthorTierBenefits("silver"),
		"gold":    AuthorTierBenefits("gold"),
		"diamond": AuthorTierBenefits("diamond"),
		"popular": AuthorTierBenefits("popular"),
	}
}

// AuthorTierRequirements returns the minimum stats required to unlock each tier.
func AuthorTierRequirements() map[string]map[string]int64 {
	return map[string]map[string]int64{
		"silver":  {"followers": 100, "episodes": 5},
		"gold":    {"followers": 1000, "total_views": 50000},
		"diamond": {"followers": 5000, "total_views": 200000},
		"popular": {"followers": 10000, "completed_series": 1},
	}
}

// ComputeQualifiedAuthorTier determines the highest author tier satisfied by stats.
func ComputeQualifiedAuthorTier(stats AuthorTierStats) string {
	switch {
	case stats.Followers >= 10000 && stats.CompletedSeries >= 1:
		return "popular"
	case stats.Followers >= 5000 && stats.TotalViews >= 200000:
		return "diamond"
	case stats.Followers >= 1000 && stats.TotalViews >= 50000:
		return "gold"
	case stats.Followers >= 100 && stats.PublishedEpisodes >= 5:
		return "silver"
	default:
		return "bronze"
	}
}

// EvaluateAndSyncAuthorTier queries live author metrics, computes the qualified
// author tier, monotonically upgrades usr_users.author_tier if earned (never
// demoting admin-promoted tiers), and sends a notification on promotion.
func EvaluateAndSyncAuthorTier(db *gorm.DB, authorID uint64, notifSvc NotificationService) (string, AuthorTierStats, bool) {
	if db == nil || authorID == 0 {
		return "bronze", AuthorTierStats{}, false
	}

	var row struct {
		AuthorTier        string `gorm:"column:author_tier"`
		Followers         int64  `gorm:"column:followers"`
		PublishedEpisodes int64  `gorm:"column:published_episodes"`
		EpisodeViews      int64  `gorm:"column:episode_views"`
		SeriesViews       int64  `gorm:"column:series_views"`
		CompletedSeries   int64  `gorm:"column:completed_series"`
	}
	db.Raw(`
		SELECT
			COALESCE((SELECT author_tier FROM usr_users WHERE id = ?), 'bronze') AS author_tier,
			(SELECT COUNT(*) FROM soc_follows WHERE followed_id = ?) AS followers,
			(SELECT COUNT(e.id) FROM cnt_episodes e JOIN cnt_series s ON s.id = e.series_id WHERE s.author_id = ? AND e.status = 'published' AND e.deleted_at IS NULL AND s.deleted_at IS NULL) AS published_episodes,
			COALESCE((SELECT SUM(e.total_views) FROM cnt_episodes e JOIN cnt_series s ON s.id = e.series_id WHERE s.author_id = ? AND e.deleted_at IS NULL AND s.deleted_at IS NULL), 0) AS episode_views,
			COALESCE((SELECT SUM(s.total_views) FROM cnt_series s WHERE s.author_id = ? AND s.deleted_at IS NULL), 0) AS series_views,
			(SELECT COUNT(*) FROM cnt_series s WHERE s.author_id = ? AND s.status = 'completed' AND s.deleted_at IS NULL) AS completed_series
	`, authorID, authorID, authorID, authorID, authorID, authorID).Scan(&row)

	totalViews := row.EpisodeViews
	if row.SeriesViews > totalViews {
		totalViews = row.SeriesViews
	}
	stats := AuthorTierStats{
		Followers:         row.Followers,
		PublishedEpisodes: row.PublishedEpisodes,
		TotalViews:        totalViews,
		CompletedSeries:   row.CompletedSeries,
	}

	currentTier := NormalizeAuthorTier(row.AuthorTier)
	qualifiedTier := ComputeQualifiedAuthorTier(stats)
	if AuthorTierRank(qualifiedTier) <= AuthorTierRank(currentTier) {
		return currentTier, stats, false
	}

	if err := db.Table("usr_users").
		Where("id = ?", authorID).
		Update("author_tier", qualifiedTier).Error; err != nil {
		return currentTier, stats, false
	}

	if notifSvc != nil {
		_, _ = notifSvc.Create(CreateNotificationInput{
			UserID: authorID,
			Type:   "badge_earned",
			Title:  fmt.Sprintf("Tier Author naik ke %s!", AuthorTierDisplayName(qualifiedTier)),
			Body:   fmt.Sprintf("Selamat! Profil authormu naik dari %s ke %s dan membuka benefit baru.", AuthorTierDisplayName(currentTier), AuthorTierDisplayName(qualifiedTier)),
			Data: map[string]any{
				"previous_tier": currentTier,
				"author_tier":   qualifiedTier,
				"action_url":    "/author/analytics",
			},
		})
	}

	return qualifiedTier, stats, true
}
