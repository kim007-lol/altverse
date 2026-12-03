package gamification

import (
	"math"
	"strconv"
	"sync"
	"time"

	"aureader/backend/controllers"
	"aureader/backend/controllers/admin"
	"aureader/backend/dto"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/l10n"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type Controller struct {
	xpSvc          services.XPService
	missionSvc     services.MissionService
	badgeSvc       services.BadgeService
	leaderboardSvc services.LeaderboardService
	notifSvc       services.NotificationService
	db             *gorm.DB
}

func NewController(
	xpSvc services.XPService,
	missionSvc services.MissionService,
	badgeSvc services.BadgeService,
	leaderboardSvc services.LeaderboardService,
	db *gorm.DB,
) *Controller {
	return &Controller{
		xpSvc:          xpSvc,
		missionSvc:     missionSvc,
		badgeSvc:       badgeSvc,
		leaderboardSvc: leaderboardSvc,
		db:             db,
	}
}

// WithNotifier attaches a notification service for author tier-up events.
func (h *Controller) WithNotifier(notifSvc services.NotificationService) *Controller {
	h.notifSvc = notifSvc
	return h
}

func translateSeasonCopy(locale string, s *models.Season) *models.Season {
	if s == nil || locale == "" {
		return s
	}
	cp := *s
	cp.Name = l10n.TranslateMessage(locale, cp.Name)
	return &cp
}

// ── XP ───────────────────────────────────────────────────────────────────────

func (h *Controller) GetMyXP(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	xp, err := h.xpSvc.GetUserXP(userID)
	if err != nil {
		helper.OK(c, "XP fetched", gin.H{"total_xp": 0, "current_level": 1})
		return
	}
	helper.OK(c, "XP fetched", xp)
}

// DailyStatus mengembalikan progres level + cap XP harian per sumber untuk
// layar "XP & Gamification". Semua angka dibaca dari gam_daily_xp_logs dan cap
// yang sama dipakai AwardXP, jadi tidak ada aturan baru di sini.
func (h *Controller) DailyStatus(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))

	totalXP := 0
	if xp, err := h.xpSvc.GetUserXP(userID); err == nil && xp != nil {
		totalXP = xp.TotalXP
	}
	level, xpInLevel, xpNeeded := services.LevelProgress(totalXP)

	type sourceRow struct {
		Source   string `gorm:"column:source"`
		XPEarned int    `gorm:"column:xp_earned"`
	}
	rows := make([]sourceRow, 0)
	h.db.Table("gam_daily_xp_logs").
		Select("source, SUM(xp_earned) AS xp_earned").
		Where("user_id = ? AND log_date = CURRENT_DATE", userID).
		Group("source").Scan(&rows)

	earned := make(map[string]int, len(rows))
	for _, r := range rows {
		earned[r.Source] = r.XPEarned
	}
	progress, totalEarnedToday, totalMaxToday := services.DailySources(earned)
	locale := helper.RequestLocale(c)
	if locale != "" {
		for i := range progress {
			progress[i].Label = l10n.TranslateMessage(locale, progress[i].Label)
		}
	}

	helper.OK(c, "Daily status fetched", gin.H{
		"level":              level,
		"total_xp":           totalXP,
		"xp_in_level":        xpInLevel,
		"xp_needed":          xpNeeded,
		"daily_progress":     progress,
		"total_earned_today": totalEarnedToday,
		"total_max_today":    totalMaxToday,
	})
}

// ── Missions ─────────────────────────────────────────────────────────────────

func (h *Controller) GetMissions(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	missions, err := h.missionSvc.GetUserMissions(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	locale := helper.RequestLocale(c)
	if locale != "" {
		for i := range missions {
			missions[i].Title = l10n.TranslateMessage(locale, missions[i].Title)
			if missions[i].Description != nil && *missions[i].Description != "" {
				tr := l10n.TranslateMessage(locale, *missions[i].Description)
				missions[i].Description = &tr
			}
		}
	}
	helper.OK(c, "Missions fetched", missions)
}

func (h *Controller) ClaimMission(c *gin.Context) {
	var req dto.ClaimMissionRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	result, err := h.missionSvc.ClaimReward(userID, req.MissionID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Reward claimed", result)
}

// ClaimMissionByParam claims a mission whose id is in the URL path
// (POST /missions/:missionId/claim), matching the Flutter contract.
func (h *Controller) ClaimMissionByParam(c *gin.Context) {
	missionID, err := strconv.ParseUint(c.Param("missionId"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid mission id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	result, err := h.missionSvc.ClaimReward(userID, missionID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Reward claimed", result)
}

// ── Badges ───────────────────────────────────────────────────────────────────

func translateBadgeModel(locale string, b *models.Badge) {
	if locale == "" || b == nil {
		return
	}
	b.Name = l10n.TranslateMessage(locale, b.Name)
	if b.Description != nil && *b.Description != "" {
		tr := l10n.TranslateMessage(locale, *b.Description)
		b.Description = &tr
	}
}

func (h *Controller) GetAllBadges(c *gin.Context) {
	badges, err := h.badgeSvc.GetAllBadges()
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	locale := helper.RequestLocale(c)
	out := make([]gin.H, 0, len(badges))
	for i := range badges {
		translateBadgeModel(locale, &badges[i])
		meta := services.ResolveBadgeMeta(badges[i].Slug, badges[i].ConditionType, badges[i].ConditionValue)
		out = append(out, gin.H{
			"id":              badges[i].ID,
			"name":            badges[i].Name,
			"slug":            badges[i].Slug,
			"description":     badges[i].Description,
			"icon_url":        badges[i].IconURL,
			"condition_type":  badges[i].ConditionType,
			"condition_value": badges[i].ConditionValue,
			"category":        meta.Category,
			"tier":            meta.Tier,
			"tier_order":      meta.TierOrder,
			"is_seasonal":     meta.IsSeasonal,
		})
	}
	helper.OK(c, "Badges fetched", out)
}

func (h *Controller) GetMyBadges(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	badges, err := h.badgeSvc.GetUserBadges(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	locale := helper.RequestLocale(c)
	out := make([]gin.H, 0, len(badges))
	for i := range badges {
		translateBadgeModel(locale, &badges[i].Badge)
		meta := services.ResolveBadgeMeta(badges[i].Badge.Slug, badges[i].Badge.ConditionType, badges[i].Badge.ConditionValue)
		out = append(out, gin.H{
			"user_id":    badges[i].UserID,
			"badge_id":   badges[i].BadgeID,
			"is_pinned":  badges[i].IsPinned,
			"earned_at":  badges[i].EarnedAt,
			"category":   meta.Category,
			"tier":       meta.Tier,
			"tier_order": meta.TierOrder,
			"badge": gin.H{
				"id":              badges[i].Badge.ID,
				"name":            badges[i].Badge.Name,
				"slug":            badges[i].Badge.Slug,
				"description":     badges[i].Badge.Description,
				"icon_url":        badges[i].Badge.IconURL,
				"condition_type":  badges[i].Badge.ConditionType,
				"condition_value": badges[i].Badge.ConditionValue,
				"category":        meta.Category,
				"tier":            meta.Tier,
				"tier_order":      meta.TierOrder,
				"is_seasonal":     meta.IsSeasonal,
			},
		})
	}
	helper.OK(c, "My badges fetched", out)
}

// ── Leaderboard ───────────────────────────────────────────────────────────────

// Baris leaderboard memuat user orang lain hasil Preload("User"), jadi
// diproyeksikan lewat dto.NewLeaderboardEntries: tanpa ini email dan saldo coin
// setiap peserta peringkat terbaca oleh siapa pun yang membuka leaderboard.
func (h *Controller) GetCurrentLeaderboard(c *gin.Context) {
	page, perPage := controllers.PaginationParams(c)
	entries, total, err := h.leaderboardSvc.GetCurrentLeaderboard(page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Paginated(c, "Leaderboard fetched", dto.NewLeaderboardEntriesAt(entries, (page-1)*perPage), page, perPage, total)
}

func (h *Controller) GetSeasonLeaderboard(c *gin.Context) {
	seasonID, err := strconv.ParseUint(c.Param("season_id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid season id", nil)
		return
	}
	page, perPage := controllers.PaginationParams(c)
	entries, total, err := h.leaderboardSvc.GetLeaderboard(seasonID, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Paginated(c, "Leaderboard fetched", dto.NewLeaderboardEntriesAt(entries, (page-1)*perPage), page, perPage, total)
}

func (h *Controller) GetActiveSeason(c *gin.Context) {
	season, err := h.leaderboardSvc.GetActiveSeason()
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Active season fetched", translateSeasonCopy(helper.RequestLocale(c), season))
}

// GetLeaderboardOverview returns the current user's leaderboard stats + active season.
// Includes my_xp, my_level, my_rank, my_season_xp, my_season_spending,
// my_season_earning, next_level_xp, xp_in_level, xp_needed, and days_remaining.
func (h *Controller) GetLeaderboardOverview(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	var (
		season           *models.Season
		userXP           *models.UserXP
		mySeasonXp       int
		mySeasonSpending int
		mySeasonEarning  int
		myRank           *int
		mySupporterRank  *int
		myAuthorRank     *int
		wg               sync.WaitGroup
	)
	wg.Add(2)
	go func() {
		defer wg.Done()
		season, _ = h.leaderboardSvc.GetActiveSeason()
		if season != nil && userID > 0 {
			h.db.Table("gam_season_xp").
				Where("user_id = ? AND season_id = ?", userID, season.ID).
				Select("COALESCE(xp, 0)").Scan(&mySeasonXp)
			h.db.Table("gam_season_supporters").
				Where("user_id = ? AND season_id = ?", userID, season.ID).
				Select("COALESCE(SUM(coins_spent), 0)").Scan(&mySeasonSpending)
			h.db.Table("gam_season_author_earnings").
				Where("author_id = ? AND season_id = ?", userID, season.ID).
				Select("COALESCE(SUM(coins_earned), 0)").Scan(&mySeasonEarning)

			var role string
			h.db.Table("usr_users").Where("id = ?", userID).Select("role").Scan(&role)

			if mySeasonXp > 0 && role == "reader" {
				var ahead int64
				h.db.Table("gam_season_xp sx").
					Joins("JOIN usr_users u ON u.id = sx.user_id").
					Where("sx.season_id = ? AND sx.xp > 0 AND u.role = 'reader' AND u.deleted_at IS NULL AND (sx.xp > ? OR (sx.xp = ? AND sx.user_id < ?))",
						season.ID, mySeasonXp, mySeasonXp, userID).
					Count(&ahead)
				r := int(ahead) + 1
				myRank = &r
			}
			if mySeasonSpending > 0 && role != "admin" {
				var ahead int64
				h.db.Raw(`
					SELECT COUNT(*) FROM (
						SELECT ss.user_id, SUM(ss.coins_spent) AS spent
						FROM gam_season_supporters ss
						JOIN usr_users u ON u.id = ss.user_id
						WHERE ss.season_id = ? AND u.deleted_at IS NULL AND u.role != 'admin'
						GROUP BY ss.user_id
						HAVING SUM(ss.coins_spent) > ? OR (SUM(ss.coins_spent) = ? AND ss.user_id < ?)
					) t
				`, season.ID, mySeasonSpending, mySeasonSpending, userID).Scan(&ahead)
				r := int(ahead) + 1
				mySupporterRank = &r
			}
			if mySeasonEarning > 0 && role != "admin" {
				var ahead int64
				h.db.Raw(`
					SELECT COUNT(*) FROM (
						SELECT ae.author_id, SUM(ae.coins_earned) AS earned
						FROM gam_season_author_earnings ae
						JOIN usr_users u ON u.id = ae.author_id
						WHERE ae.season_id = ? AND u.deleted_at IS NULL AND u.role != 'admin'
						GROUP BY ae.author_id
						HAVING SUM(ae.coins_earned) > ? OR (SUM(ae.coins_earned) = ? AND ae.author_id < ?)
					) t
				`, season.ID, mySeasonEarning, mySeasonEarning, userID).Scan(&ahead)
				r := int(ahead) + 1
				myAuthorRank = &r
			}
		}
	}()
	go func() {
		defer wg.Done()
		if userID > 0 {
			userXP, _ = h.xpSvc.GetUserXP(userID)
		}
	}()
	wg.Wait()

	var totalXP int
	if userXP != nil {
		totalXP = userXP.TotalXP
	}
	currentLevel, xpInLevel, xpNeeded := services.LevelProgress(totalXP)
	nextLevelXP := totalXP - xpInLevel + xpNeeded
	if nextLevelXP <= 0 {
		nextLevelXP = 100
	}

	daysRemaining := 0
	if season != nil {
		daysRemaining = int(math.Max(0, math.Ceil(time.Until(season.EndDate).Hours()/24.0)))
	}

	helper.OK(c, "Leaderboard overview fetched", gin.H{
		"season":             translateSeasonCopy(helper.RequestLocale(c), season),
		"days_remaining":     daysRemaining,
		"my_rank":            myRank,
		"my_supporter_rank":  mySupporterRank,
		"my_author_rank":     myAuthorRank,
		"my_level":           currentLevel,
		"my_xp":              gin.H{"total_xp": totalXP},
		"xp_in_level":        xpInLevel,
		"xp_needed":          xpNeeded,
		"my_season_xp":       gin.H{"xp": mySeasonXp},
		"my_season_spending": gin.H{"total_spent": mySeasonSpending},
		"my_season_earning":  gin.H{"total_earned": mySeasonEarning},
		"next_level_xp":      nextLevelXP,
	})
}

// GetTopSupporters returns active-season top supporters (total coins spent per user).
// Resets automatically when a new season starts.
func (h *Controller) GetTopSupporters(c *gin.Context) {
	page, perPage := controllers.PaginationParams(c)
	offset := (page - 1) * perPage

	type rawRow struct {
		UserID         uint64     `gorm:"column:user_id"`
		Name           string     `gorm:"column:name"`
		Username       *string    `gorm:"column:username"`
		AvatarURL      *string    `gorm:"column:avatar_url"`
		Role           string     `gorm:"column:role"`
		NameplateID    string     `gorm:"column:nameplate_id"`
		AuthorProUntil *time.Time `gorm:"column:author_pro_until"`
		CoinsSpent     int        `gorm:"column:coins_spent"`
	}

	season, _ := h.leaderboardSvc.GetActiveSeason()
	var (
		rows  []rawRow
		total int64
	)
	if season != nil {
		base := h.db.Table("gam_season_supporters ss").
			Select("ss.user_id, u.name, u.username, u.avatar_url, u.role, u.nameplate_id, u.author_pro_until, SUM(ss.coins_spent) AS coins_spent").
			Joins("JOIN usr_users u ON u.id = ss.user_id").
			Where("ss.season_id = ? AND u.deleted_at IS NULL AND u.role != 'admin'", season.ID).
			Group("ss.user_id, u.name, u.username, u.avatar_url, u.role, u.nameplate_id, u.author_pro_until").
			Having("SUM(ss.coins_spent) > 0")
		base.Session(&gorm.Session{}).Order("coins_spent DESC, ss.user_id ASC").Offset(offset).Limit(perPage).Scan(&rows)
		if page == 1 && len(rows) < perPage {
			total = int64(len(rows))
		} else {
			h.db.Raw(`
				SELECT COUNT(*) FROM (
					SELECT ss.user_id FROM gam_season_supporters ss
					JOIN usr_users u ON u.id = ss.user_id
					WHERE ss.season_id = ? AND u.deleted_at IS NULL AND u.role != 'admin'
					GROUP BY ss.user_id HAVING SUM(ss.coins_spent) > 0
				) t
			`, season.ID).Scan(&total)
		}
	}

	now := time.Now()
	data := make([]gin.H, 0, len(rows))
	for idx, r := range rows {
		isPro := r.AuthorProUntil != nil && r.AuthorProUntil.After(now)
		plate := r.NameplateID
		if plate == "" || (plate == "pro_author" && !isPro) {
			plate = "default"
		}
		data = append(data, gin.H{
			"rank":        offset + idx + 1,
			"user_id":     r.UserID,
			"total_spent": r.CoinsSpent,
			"coins_spent": r.CoinsSpent,
			"user": gin.H{
				"id":            r.UserID,
				"name":          r.Name,
				"username":      r.Username,
				"avatar_url":    r.AvatarURL,
				"role":          r.Role,
				"nameplate_id":  plate,
				"is_author_pro": isPro,
			},
		})
	}

	helper.OK(c, "Top supporters fetched", gin.H{
		"data":   data,
		"season": translateSeasonCopy(helper.RequestLocale(c), season),
		"meta": gin.H{
			"total":     total,
			"page":      page,
			"per_page":  perPage,
			"last_page": max64(1, (int(total)+perPage-1)/perPage),
		},
	})
}

// GetTopAuthors returns the top 10 authors ranked by active-season coins earned.
// Uses usr_role_profiles(role='author') when available so dual-role creators
// keep their Author identity even while browsing in Reader Mode, and resets
// automatically when a new season starts.
func (h *Controller) GetTopAuthors(c *gin.Context) {
	const maxTopAuthors = 10
	page, perPage := 1, maxTopAuthors

	type rawRow struct {
		AuthorID       uint64     `gorm:"column:author_id"`
		Name           string     `gorm:"column:name"`
		Username       *string    `gorm:"column:username"`
		PenName        *string    `gorm:"column:pen_name"`
		AvatarURL      *string    `gorm:"column:avatar_url"`
		AuthorTier     string     `gorm:"column:author_tier"`
		AuthorProUntil *time.Time `gorm:"column:author_pro_until"`
		CoinsEarned    int        `gorm:"column:coins_earned"`
	}

	season, _ := h.leaderboardSvc.GetActiveSeason()
	var (
		rows  []rawRow
		total int64
	)
	if season != nil {
		base := h.db.Table("gam_season_author_earnings ae").
			Select(`ae.author_id,
				COALESCE(NULLIF(TRIM(rp.display_name), ''), u.name) AS name,
				COALESCE(NULLIF(TRIM(rp.username), ''), u.username) AS username,
				COALESCE(NULLIF(TRIM(rp.pen_name), ''), u.pen_name) AS pen_name,
				COALESCE(NULLIF(TRIM(rp.avatar_url), ''), u.avatar_url) AS avatar_url,
				u.author_tier,
				u.author_pro_until,
				SUM(ae.coins_earned) AS coins_earned`).
			Joins("JOIN usr_users u ON u.id = ae.author_id").
			Joins("LEFT JOIN usr_role_profiles rp ON rp.user_id = u.id AND rp.role = 'author'").
			Where("ae.season_id = ? AND u.deleted_at IS NULL AND u.role != 'admin'", season.ID).
			Group("ae.author_id, rp.display_name, rp.username, rp.pen_name, rp.avatar_url, u.name, u.username, u.pen_name, u.avatar_url, u.author_tier, u.author_pro_until").
			Having("SUM(ae.coins_earned) > 0")
		base.Session(&gorm.Session{}).Order("coins_earned DESC, ae.author_id ASC").Limit(maxTopAuthors).Scan(&rows)
		total = int64(len(rows))
	}

	now := time.Now()
	data := make([]gin.H, 0, len(rows))
	for idx, r := range rows {
		isPro := r.AuthorProUntil != nil && r.AuthorProUntil.After(now)
		plate := "default"
		var specialBadge any
		if isPro {
			plate = "pro_author"
			specialBadge = "verified_pro"
		}
		data = append(data, gin.H{
			"rank":         idx + 1,
			"user_id":      r.AuthorID,
			"total_earned": r.CoinsEarned,
			"user": gin.H{
				"id":                r.AuthorID,
				"name":              r.Name,
				"username":          r.Username,
				"pen_name":          r.PenName,
				"avatar_url":        r.AvatarURL,
				"author_avatar_url": r.AvatarURL,
				"author_tier":       r.AuthorTier,
				"role":              "author",
				"is_author_pro":     isPro,
				"nameplate_id":      plate,
				"special_badge":     specialBadge,
			},
		})
	}

	helper.OK(c, "Top authors fetched", gin.H{
		"data":   data,
		"season": translateSeasonCopy(helper.RequestLocale(c), season),
		"meta": gin.H{
			"total":     total,
			"page":      page,
			"per_page":  perPage,
			"last_page": 1,
		},
	})
}

// GetSeasonRewards returns public tournament rewards catalog without emoji.
func (h *Controller) GetSeasonRewards(c *gin.Context) {
	rewards := admin.DefaultSeasonRewardsCatalog()
	locale := helper.RequestLocale(c)
	if locale != "" {
		for i := range rewards {
			rewards[i].Category = l10n.TranslateMessage(locale, rewards[i].Category)
			rewards[i].Prize = l10n.TranslateMessage(locale, rewards[i].Prize)
			rewards[i].BadgeName = l10n.TranslateMessage(locale, rewards[i].BadgeName)
		}
	}
	helper.OK(c, "Season rewards catalog fetched", gin.H{
		"rewards": rewards,
	})
}

// ClaimAllMissions claims every completed-but-unclaimed mission for the user in one call.
// Returns {total_xp, total_coins, claimed_count} so Flutter can update the UI atomically.
func (h *Controller) ClaimAllMissions(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	missions, err := h.missionSvc.GetUserMissions(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	var totalXP, totalCoins, claimedCount int
	for _, m := range missions {
		if !m.CanClaim {
			continue
		}
		result, claimErr := h.missionSvc.ClaimReward(userID, m.ID)
		if claimErr != nil {
			continue
		}
		totalXP += result.XPReward
		totalCoins += result.CoinReward
		claimedCount++
	}

	helper.OK(c, "All missions claimed", gin.H{
		"total_xp":      totalXP,
		"total_coins":   totalCoins,
		"claimed_count": claimedCount,
	})
}

// GetWalletBadges returns all badges with earned_at for each (null if not earned).
// Response: {badges: [...all with earned_at nullable...], earned: [...earned only...]}
func (h *Controller) GetWalletBadges(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))

	type row struct {
		ID             uint64  `gorm:"column:id"`
		Name           string  `gorm:"column:name"`
		Slug           string  `gorm:"column:slug"`
		Description    *string `gorm:"column:description"`
		IconURL        *string `gorm:"column:icon_url"`
		ConditionType  string  `gorm:"column:condition_type"`
		ConditionValue int     `gorm:"column:condition_value"`
		IsPinned       bool    `gorm:"column:is_pinned"`
		EarnedAt       *string `gorm:"column:earned_at"`
	}
	rows := make([]row, 0)
	h.db.Raw(`
		SELECT b.id, b.name, b.slug, b.description, b.icon_url, b.condition_type, b.condition_value,
		       COALESCE(ub.is_pinned, false) AS is_pinned,
		       TO_CHAR(ub.earned_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') AS earned_at
		FROM gam_badges b
		LEFT JOIN gam_user_badges ub ON ub.badge_id = b.id AND ub.user_id = ?
		ORDER BY COALESCE(ub.is_pinned, false) DESC, (ub.earned_at IS NOT NULL) DESC, b.name ASC
	`, userID).Scan(&rows)

	locale := helper.RequestLocale(c)
	progressStats := services.BadgeProgressForUser(h.db, userID)
	allBadges := make([]gin.H, 0, len(rows))
	earned := make([]gin.H, 0)
	for _, r := range rows {
		unlocked := r.EarnedAt != nil
		name := r.Name
		desc := r.Description
		if locale != "" {
			name = l10n.TranslateMessage(locale, name)
			if desc != nil && *desc != "" {
				tr := l10n.TranslateMessage(locale, *desc)
				desc = &tr
			}
		}
		meta := services.ResolveBadgeMeta(r.Slug, r.ConditionType, r.ConditionValue)
		currentProgress := int64(0)
		if !meta.IsSeasonal {
			if val, ok := progressStats[r.ConditionType]; ok {
				currentProgress = val
			}
		}
		progressPct := 0
		if unlocked {
			progressPct = 100
			if !meta.IsSeasonal && int64(r.ConditionValue) > currentProgress {
				currentProgress = int64(r.ConditionValue)
			}
		} else if !meta.IsSeasonal && r.ConditionValue > 0 {
			pct := int(math.Floor(float64(currentProgress) / float64(r.ConditionValue) * 100))
			if pct > 99 {
				pct = 99
			}
			if pct < 0 {
				pct = 0
			}
			progressPct = pct
		}
		item := gin.H{
			"id":               r.ID,
			"name":             name,
			"slug":             r.Slug,
			"description":      desc,
			"icon_url":         r.IconURL,
			"condition_type":   r.ConditionType,
			"condition_value":  r.ConditionValue,
			"category":         meta.Category,
			"tier":             meta.Tier,
			"tier_order":       meta.TierOrder,
			"is_seasonal":      meta.IsSeasonal,
			"current_progress": currentProgress,
			"progress_percent": progressPct,
			"is_pinned":        r.IsPinned,
			"pinned":           r.IsPinned,
			"unlocked":         unlocked,
			"earned_at":        r.EarnedAt,
		}
		allBadges = append(allBadges, item)
		if unlocked {
			earned = append(earned, item)
		}
	}

	helper.OK(c, "Badges fetched", gin.H{"badges": allBadges, "earned": earned})
}

// PinBadge menandai satu badge sebagai badge utama user. Hanya satu badge yang
// boleh tersemat pada satu waktu - menyematkan badge lain menggantikannya,
// atau mengirim {"pinned": false} untuk melepas sematan badge saat ini.
func (h *Controller) PinBadge(c *gin.Context) {
	badgeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "ID badge tidak valid", nil)
		return
	}
	var req struct {
		Pinned *bool `json:"pinned"`
	}
	if c.Request != nil && c.Request.ContentLength > 0 {
		_ = c.ShouldBindJSON(&req)
	}
	wantPinned := req.Pinned == nil || *req.Pinned

	userID := uint64(middleware.GetUserID(c))

	var owned int64
	h.db.Table("gam_user_badges").
		Where("user_id = ? AND badge_id = ?", userID, badgeID).Count(&owned)
	if owned == 0 {
		helper.NotFound(c, "Badge belum kamu miliki")
		return
	}

	err = h.db.Transaction(func(tx *gorm.DB) error {
		if !wantPinned {
			return tx.Table("gam_user_badges").
				Where("user_id = ? AND badge_id = ?", userID, badgeID).
				Update("is_pinned", false).Error
		}
		if err := tx.Table("gam_user_badges").Where("user_id = ?", userID).
			Update("is_pinned", false).Error; err != nil {
			return err
		}
		return tx.Table("gam_user_badges").
			Where("user_id = ? AND badge_id = ?", userID, badgeID).
			Update("is_pinned", true).Error
	})
	if err != nil {
		helper.InternalError(c, "Badge gagal diperbarui. Coba lagi nanti.")
		return
	}
	msg := "Badge disematkan"
	if !wantPinned {
		msg = "Sematan badge dilepas"
	}
	helper.OK(c, msg, gin.H{"badge_id": badgeID, "is_pinned": wantPinned, "pinned": wantPinned})
}

// ── Tier Progress ────────────────────────────────────────────────────────────

// GetTierProgress returns the current user's author tier, benefits, and progress
// to the next tier. Evaluates and monotonically upgrades usr_users.author_tier
// if the author's live metrics already satisfy a higher tier.
func (h *Controller) GetTierProgress(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))

	currentTier, tierStats, _ := services.EvaluateAndSyncAuthorTier(h.db, userID, h.notifSvc)
	allBenefits := services.AllAuthorTierBenefits()
	nextTier := services.NextAuthorTier(currentTier)

	stats := map[string]int64{
		"followers":        tierStats.Followers,
		"episodes":         tierStats.PublishedEpisodes,
		"total_views":      tierStats.TotalViews,
		"completed_series": tierStats.CompletedSeries,
	}

	reqs := services.AuthorTierRequirements()
	progress := gin.H{}
	if nextTier != "" {
		if req, ok := reqs[nextTier]; ok {
			requirements := gin.H{}
			for stat, required := range req {
				current := stats[stat]
				requirements[stat] = gin.H{
					"current":  current,
					"required": required,
					"met":      current >= required,
				}
			}
			progress[nextTier] = gin.H{"requirements": requirements}
		}
	}

	helper.OK(c, "Tier progress fetched", gin.H{
		"current_tier":     currentTier,
		"next_tier":        nextTier,
		"current_benefits": allBenefits[currentTier],
		"all_benefits":     allBenefits,
		"progress":         progress,
		"stats":            tierStats,
	})
}

func max64(a, b int) int {
	if a > b {
		return a
	}
	return b
}
