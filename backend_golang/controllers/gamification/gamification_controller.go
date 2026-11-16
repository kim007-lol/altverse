package gamification

import (
	"strconv"
	"sync"

	"aureader/backend/controllers"
	"aureader/backend/controllers/admin"
	"aureader/backend/dto"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type Controller struct {
	xpSvc          services.XPService
	missionSvc     services.MissionService
	badgeSvc       services.BadgeService
	leaderboardSvc services.LeaderboardService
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

func (h *Controller) GetAllBadges(c *gin.Context) {
	badges, err := h.badgeSvc.GetAllBadges()
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Badges fetched", badges)
}

func (h *Controller) GetMyBadges(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	badges, err := h.badgeSvc.GetUserBadges(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "My badges fetched", badges)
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
	helper.OK(c, "Active season fetched", season)
}

// GetLeaderboardOverview returns the current user's leaderboard stats + active season.
// Includes my_xp, my_level, my_season_xp, my_season_spending, next_level_xp.
func (h *Controller) GetLeaderboardOverview(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	var (
		season           *models.Season
		userXP           *models.UserXP
		mySeasonXp       int
		mySeasonSpending int
		wg               sync.WaitGroup
	)
	wg.Add(3)
	go func() {
		defer wg.Done()
		season, _ = h.leaderboardSvc.GetActiveSeason()
		if season != nil {
			h.db.Table("gam_season_xp").
				Where("user_id = ? AND season_id = ?", userID, season.ID).
				Select("COALESCE(xp, 0)").Scan(&mySeasonXp)
		}
	}()
	go func() {
		defer wg.Done()
		userXP, _ = h.xpSvc.GetUserXP(userID)
	}()
	go func() {
		defer wg.Done()
		h.db.Table("gam_season_supporters").
			Where("user_id = ?", userID).
			Select("COALESCE(SUM(coins_spent), 0)").Scan(&mySeasonSpending)
	}()
	wg.Wait()

	// XP needed to reach next level: simple 100 * current_level formula.
	currentLevel := 1
	var totalXP int
	if userXP != nil {
		currentLevel = userXP.CurrentLevel
		totalXP = userXP.TotalXP
	}
	nextLevelXP := currentLevel * 100

	helper.OK(c, "Leaderboard overview fetched", gin.H{
		"season":             season,
		"my_level":           currentLevel,
		"my_xp":              gin.H{"total_xp": totalXP},
		"my_season_xp":       gin.H{"xp": mySeasonXp},
		"my_season_spending": gin.H{"total_spent": mySeasonSpending},
		"next_level_xp":      nextLevelXP,
	})
}

// GetTopSupporters returns all-time top supporters (total coins spent per user).
// Response shape matches Flutter: [{user_id, total_spent, user: {name, avatar_url}}]
func (h *Controller) GetTopSupporters(c *gin.Context) {
	page, perPage := controllers.PaginationParams(c)
	offset := (page - 1) * perPage

	type rawRow struct {
		UserID     uint64  `gorm:"column:user_id"`
		Name       string  `gorm:"column:name"`
		Username   *string `gorm:"column:username"`
		AvatarURL  *string `gorm:"column:avatar_url"`
		CoinsSpent int     `gorm:"column:coins_spent"`
	}

	var (
		rows   []rawRow
		total  int64
		season *models.Season
		wg     sync.WaitGroup
	)
	wg.Add(2)
	go func() {
		defer wg.Done()
		base := h.db.Table("gam_season_supporters ss").
			Select("ss.user_id, u.name, u.username, u.avatar_url, SUM(ss.coins_spent) AS coins_spent").
			Joins("JOIN usr_users u ON u.id = ss.user_id").
			Where("u.deleted_at IS NULL AND u.role != 'admin'").
			Group("ss.user_id, u.name, u.username, u.avatar_url")
		base.Session(&gorm.Session{}).Order("coins_spent DESC, ss.user_id ASC").Offset(offset).Limit(perPage).Scan(&rows)
		if len(rows) == 0 && page == 1 {
			h.db.Table("usr_users u").
				Select("u.id AS user_id, u.name, u.username, u.avatar_url, COALESCE(u.coins, 0) AS coins_spent").
				Where("u.deleted_at IS NULL AND u.role != 'admin'").
				Order("u.coins DESC, u.id ASC").Limit(perPage).Scan(&rows)
			total = int64(len(rows))
		} else if page == 1 && len(rows) < perPage {
			total = int64(len(rows))
		} else {
			base.Session(&gorm.Session{}).Count(&total)
		}
	}()
	go func() {
		defer wg.Done()
		season, _ = h.leaderboardSvc.GetActiveSeason()
	}()
	wg.Wait()

	data := make([]gin.H, 0, len(rows))
	for _, r := range rows {
		data = append(data, gin.H{
			"user_id":     r.UserID,
			"total_spent": r.CoinsSpent,
			"user": gin.H{
				"id":         r.UserID,
				"name":       r.Name,
				"username":   r.Username,
				"avatar_url": r.AvatarURL,
			},
		})
	}

	helper.OK(c, "Top supporters fetched", gin.H{
		"data":   data,
		"season": season,
		"meta": gin.H{
			"total":     total,
			"page":      page,
			"per_page":  perPage,
			"last_page": max64(1, (int(total)+perPage-1)/perPage),
		},
	})
}

// GetTopAuthors returns authors ranked by total coins earned.
// Response shape matches Flutter: [{user_id, total_earned, user: {pen_name, avatar_url, author_tier}}]
func (h *Controller) GetTopAuthors(c *gin.Context) {
	page, perPage := controllers.PaginationParams(c)
	offset := (page - 1) * perPage

	type rawRow struct {
		AuthorID    uint64  `gorm:"column:author_id"`
		Name        string  `gorm:"column:name"`
		Username    *string `gorm:"column:username"`
		PenName     *string `gorm:"column:pen_name"`
		AvatarURL   *string `gorm:"column:avatar_url"`
		AuthorTier  string  `gorm:"column:author_tier"`
		CoinsEarned int     `gorm:"column:coins_earned"`
	}

	var (
		rows   []rawRow
		total  int64
		season *models.Season
		wg     sync.WaitGroup
	)
	wg.Add(2)
	go func() {
		defer wg.Done()
		base := h.db.Table("gam_season_author_earnings ae").
			Select("ae.author_id, u.name, u.username, u.pen_name, u.avatar_url, u.author_tier, SUM(ae.coins_earned) AS coins_earned").
			Joins("JOIN usr_users u ON u.id = ae.author_id").
			Where("u.deleted_at IS NULL AND u.role != 'admin'").
			Group("ae.author_id, u.name, u.username, u.pen_name, u.avatar_url, u.author_tier")
		base.Session(&gorm.Session{}).Order("coins_earned DESC, ae.author_id ASC").Offset(offset).Limit(perPage).Scan(&rows)
		if len(rows) == 0 && page == 1 {
			h.db.Table("usr_users u").
				Select("u.id AS author_id, u.name, u.username, u.pen_name, u.avatar_url, u.author_tier, 0 AS coins_earned").
				Where("u.role = 'author' AND u.deleted_at IS NULL").
				Order("u.id ASC").Limit(perPage).Scan(&rows)
			total = int64(len(rows))
		} else if page == 1 && len(rows) < perPage {
			total = int64(len(rows))
		} else {
			base.Session(&gorm.Session{}).Count(&total)
		}
	}()
	go func() {
		defer wg.Done()
		season, _ = h.leaderboardSvc.GetActiveSeason()
	}()
	wg.Wait()

	data := make([]gin.H, 0, len(rows))
	for _, r := range rows {
		data = append(data, gin.H{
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
			},
		})
	}

	helper.OK(c, "Top authors fetched", gin.H{
		"data":   data,
		"season": season,
		"meta": gin.H{
			"total":     total,
			"page":      page,
			"per_page":  perPage,
			"last_page": max64(1, (int(total)+perPage-1)/perPage),
		},
	})
}

// GetSeasonRewards returns public tournament rewards catalog without emoji.
func (h *Controller) GetSeasonRewards(c *gin.Context) {
	helper.OK(c, "Season rewards catalog fetched", gin.H{
		"rewards": admin.DefaultSeasonRewardsCatalog(),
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

	allBadges := make([]gin.H, 0, len(rows))
	earned := make([]gin.H, 0)
	for _, r := range rows {
		unlocked := r.EarnedAt != nil
		item := gin.H{
			"id":              r.ID,
			"name":            r.Name,
			"slug":            r.Slug,
			"description":     r.Description,
			"icon_url":        r.IconURL,
			"condition_type":  r.ConditionType,
			"condition_value": r.ConditionValue,
			"is_pinned":       r.IsPinned,
			"pinned":          r.IsPinned,
			"unlocked":        unlocked,
			"earned_at":       r.EarnedAt,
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

// tierBenefits lists human-readable benefit keys per author tier.
var tierBenefits = map[string][]string{
	"bronze":  {},
	"silver":  {"banner_customization"},
	"gold":    {"banner_customization", "tipping"},
	"diamond": {"banner_customization", "tipping", "priority_search"},
	"popular": {"banner_customization", "tipping", "priority_search", "verified_badge"},
}

type tierReq struct {
	Followers       *int64 `json:"followers,omitempty"`
	Episodes        *int64 `json:"episodes,omitempty"`
	TotalViews      *int64 `json:"total_views,omitempty"`
	CompletedSeries *int64 `json:"completed_series,omitempty"`
}

// tierRequirements maps each tier to the minimum stats needed to reach it.
func tierRequirements() map[string]map[string]int64 {
	return map[string]map[string]int64{
		"silver":  {"followers": 100, "episodes": 5},
		"gold":    {"followers": 1000, "total_views": 50000},
		"diamond": {"followers": 5000, "total_views": 200000},
		"popular": {"followers": 10000, "completed_series": 1},
	}
}

// GetTierProgress returns the current user's author tier, benefits, and progress to next tier.
func (h *Controller) GetTierProgress(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))

	var row struct {
		AuthorTier      string `gorm:"column:author_tier"`
		FollowersCount  int64  `gorm:"column:followers_count"`
		EpisodesCount   int64  `gorm:"column:episodes_count"`
		TotalViews      int64  `gorm:"column:total_views"`
		CompletedSeries int64  `gorm:"column:completed_series"`
	}
	h.db.Raw(`
		SELECT
			COALESCE((SELECT author_tier FROM usr_users WHERE id = ?), 'bronze') AS author_tier,
			(SELECT COUNT(*) FROM soc_follows WHERE followed_id = ?) AS followers_count,
			(SELECT COUNT(e.id) FROM cnt_episodes e JOIN cnt_series s ON s.id = e.series_id WHERE s.author_id = ? AND e.status = 'published' AND e.deleted_at IS NULL AND s.deleted_at IS NULL) AS episodes_count,
			COALESCE((SELECT SUM(s.total_views) FROM cnt_series s WHERE s.author_id = ? AND s.deleted_at IS NULL), 0) AS total_views,
			(SELECT COUNT(*) FROM cnt_series s WHERE s.author_id = ? AND s.status = 'completed' AND s.deleted_at IS NULL) AS completed_series
	`, userID, userID, userID, userID, userID).Scan(&row)

	currentTier := row.AuthorTier
	if currentTier == "" {
		currentTier = "bronze"
	}

	stats := map[string]int64{
		"followers":        row.FollowersCount,
		"episodes":         row.EpisodesCount,
		"total_views":      row.TotalViews,
		"completed_series": row.CompletedSeries,
	}

	tierOrder := []string{"bronze", "silver", "gold", "diamond", "popular"}
	reqs := tierRequirements()

	// Build progress map - only for tiers above current.
	progress := gin.H{}
	currentIdx := 0
	for i, t := range tierOrder {
		if t == currentTier {
			currentIdx = i
			break
		}
	}
	for _, tier := range tierOrder[currentIdx+1:] {
		req, ok := reqs[tier]
		if !ok {
			continue
		}
		requirements := gin.H{}
		for stat, required := range req {
			current := stats[stat]
			requirements[stat] = gin.H{
				"current":  current,
				"required": required,
				"met":      current >= required,
			}
		}
		progress[tier] = gin.H{"requirements": requirements}
		break // show only next tier's progress
	}

	helper.OK(c, "Tier progress fetched", gin.H{
		"current_tier":     currentTier,
		"current_benefits": tierBenefits[currentTier],
		"all_benefits":     tierBenefits,
		"progress":         progress,
	})
}

func max64(a, b int) int {
	if a > b {
		return a
	}
	return b
}
