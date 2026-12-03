package admin

import (
	"errors"
	"fmt"
	"math"
	"strconv"
	"time"

	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/models"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type SeasonController struct {
	db        *gorm.DB
	notifSvc  services.NotificationService
	onRotated func()
}

func NewSeasonController(db *gorm.DB) *SeasonController { return &SeasonController{db: db} }

// WithHooks attaches realtime notification dispatch & FYP cache refresh on finalization.
func (h *SeasonController) WithHooks(notifSvc services.NotificationService, onRotated func()) *SeasonController {
	h.notifSvc = notifSvc
	h.onRotated = onRotated
	return h
}

// ListSeasons returns all seasons, newest first.
func (h *SeasonController) ListSeasons(c *gin.Context) {
	page, perPage := controllers.PaginationParams(c)
	var total int64
	h.db.Model(&models.Season{}).Count(&total)

	var seasons []models.Season
	// start_date bisa sama untuk dua musim, jadi id menjadi tiebreaker unik.
	h.db.Order("start_date DESC, id DESC").
		Offset((page - 1) * perPage).Limit(perPage).
		Find(&seasons)

	helper.Paginated(c, "Seasons fetched", seasons, page, perPage, total)
}

// CreateSeason starts a new season. Only one season may be active at a time.
// Body: {name, start_date (YYYY-MM-DD), end_date (YYYY-MM-DD)}
func (h *SeasonController) CreateSeason(c *gin.Context) {
	var req struct {
		Name      string `json:"name"       binding:"required"`
		StartDate string `json:"start_date" binding:"required"`
		EndDate   string `json:"end_date"   binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	start, err := time.Parse("2006-01-02", req.StartDate)
	if err != nil {
		helper.BadRequest(c, "invalid start_date format (YYYY-MM-DD)", nil)
		return
	}
	end, err2 := time.Parse("2006-01-02", req.EndDate)
	if err2 != nil || end.Before(start) {
		helper.BadRequest(c, "invalid end_date", nil)
		return
	}

	// Deactivate the current season and create the new one in a single
	// transaction: a failed insert must not leave the platform without an
	// active season.
	season := models.Season{
		Name:      req.Name,
		StartDate: start,
		EndDate:   end,
		IsActive:  true,
	}
	err = h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&models.Season{}).
			Where("is_active = true").
			Update("is_active", false).Error; err != nil {
			return err
		}
		return tx.Create(&season).Error
	})
	if err != nil {
		helper.InternalError(c, "Failed to create season")
		return
	}

	helper.Created(c, "Season created", season)
}

// EndSeason marks a season as inactive and records end timestamp.
func (h *SeasonController) EndSeason(c *gin.Context) {
	seasonID := c.Param("id")
	result := h.db.Model(&models.Season{}).
		Where("id = ? AND is_active = true", seasonID).
		Updates(map[string]any{
			"is_active": false,
			"end_date":  time.Now(),
		})

	if result.RowsAffected == 0 {
		helper.NotFound(c, "active season not found")
		return
	}
	helper.OK(c, "Season ended", gin.H{"season_id": seasonID})
}

// GetSeasonLeaderboard returns the top-XP leaderboard for a specific season.
func (h *SeasonController) GetSeasonLeaderboard(c *gin.Context) {
	seasonID := c.Param("id")

	type row struct {
		UserID    uint64  `gorm:"column:user_id"    json:"user_id"`
		Name      string  `gorm:"column:name"       json:"name"`
		AvatarURL *string `gorm:"column:avatar_url" json:"avatar_url"`
		XP        int     `gorm:"column:xp"         json:"xp"`
		Rank      int     `gorm:"column:rank"       json:"rank"`
	}

	var rows []row
	// ORDER BY ditutup dengan sx.user_id ASC agar urutan baris deterministik
	// saat ada pengguna dengan XP identik. RANK() window sengaja TIDAK diberi
	// tiebreaker: dua pengguna dengan XP sama memang harus berbagi peringkat.
	h.db.Raw(`
		SELECT sx.user_id, u.name, u.avatar_url, sx.xp,
		       RANK() OVER (ORDER BY sx.xp DESC) AS rank
		FROM gam_season_xp sx
		JOIN usr_users u ON u.id = sx.user_id
		WHERE sx.season_id = ? AND u.role = 'reader' AND u.deleted_at IS NULL
		ORDER BY sx.xp DESC, sx.user_id ASC LIMIT 50
	`, seasonID).Scan(&rows)

	helper.OK(c, "Season leaderboard fetched", gin.H{"data": rows})
}

// SeasonRewardItem mendefinisikan item katalog hadiah resmi turnamen musim.
type SeasonRewardItem struct {
	Category    string `json:"category"`
	Rank        string `json:"rank"`
	Prize       string `json:"prize"`
	CoinReward  int    `json:"coin_reward"`
	ProDays     int    `json:"pro_days"`
	BadgeSlug   string `json:"badge_slug"`
	BadgeName   string `json:"badge_name"`
	NameplateID string `json:"nameplate_id"`
	Icon        string `json:"icon"`
}

func DefaultSeasonRewardsCatalog() []SeasonRewardItem {
	return []SeasonRewardItem{
		// Top Readers XP
		{Category: "Top Reader XP", Rank: "#1", Prize: "100 Koin + Season Champion Rare Badge + Apex Gold Nameplate", CoinReward: 100, ProDays: 0, BadgeSlug: "season-champion", BadgeName: "Season Champion", NameplateID: "gold_champion", Icon: "crown"},
		{Category: "Top Reader XP", Rank: "#2", Prize: "60 Koin + Podium Perak Rare Badge + Silver Sheen Nameplate", CoinReward: 60, ProDays: 0, BadgeSlug: "season-runner-up", BadgeName: "Podium Perak", NameplateID: "silver_podium", Icon: "award"},
		{Category: "Top Reader XP", Rank: "#3", Prize: "40 Koin + Podium Perunggu Rare Badge + Bronze Sheen Nameplate", CoinReward: 40, ProDays: 0, BadgeSlug: "season-bronze", BadgeName: "Podium Perunggu", NameplateID: "bronze_podium", Icon: "award"},
		{Category: "Top Reader XP", Rank: "#4 - #10", Prize: "20 Koin + Top 10 Global Rare Badge + Top 10 Slate Nameplate", CoinReward: 20, ProDays: 0, BadgeSlug: "top-10-global", BadgeName: "Top 10 Global", NameplateID: "top_ten", Icon: "award"},
		// Top 10 Authors (#1-#3 Author Pro 30/14/7 hari, #4-#10 Badge Top 10 Author)
		{Category: "Top Author", Rank: "#1", Prize: "30 Hari Author Pro + Featured Homepage Banner + Author of the Season Badge + Pro Author Nameplate", CoinReward: 0, ProDays: 30, BadgeSlug: "author-of-the-season", BadgeName: "Author of the Season", NameplateID: "pro_author", Icon: "sparkles"},
		{Category: "Top Author", Rank: "#2", Prize: "14 Hari Author Pro + Slot Rekomendasi Unggulan + Elite Author Badge", CoinReward: 0, ProDays: 14, BadgeSlug: "elite-author", BadgeName: "Elite Author", NameplateID: "pro_author", Icon: "sparkles"},
		{Category: "Top Author", Rank: "#3", Prize: "7 Hari Author Pro + Podium Author Badge", CoinReward: 0, ProDays: 7, BadgeSlug: "rising-author", BadgeName: "Podium Author", NameplateID: "pro_author", Icon: "sparkles"},
		{Category: "Top Author", Rank: "#4 - #10", Prize: "Top 10 Author Badge", CoinReward: 0, ProDays: 0, BadgeSlug: "top-author", BadgeName: "Top 10 Author", NameplateID: "default", Icon: "award"},
		// Top Supporters
		{Category: "Top Supporter", Rank: "#1", Prize: "Emperor Supporter Rare Badge + Imperial Violet Nameplate + Pinned Supporter Spotlight", CoinReward: 0, ProDays: 0, BadgeSlug: "emperor-supporter", BadgeName: "Emperor Supporter", NameplateID: "royal_gem", Icon: "gem"},
		{Category: "Top Supporter", Rank: "#2 - #3", Prize: "Royal Supporter Rare Badge + Royal Diamond Nameplate", CoinReward: 0, ProDays: 0, BadgeSlug: "royal-supporter", BadgeName: "Royal Supporter", NameplateID: "royal_gem", Icon: "gem"},
		{Category: "Top Supporter", Rank: "#4 - #10", Prize: "Top Supporter Rare Badge", CoinReward: 0, ProDays: 0, BadgeSlug: "top-supporter", BadgeName: "Top Supporter", NameplateID: "default", Icon: "gem"},
	}
}

// GetSeasonRewards mengembalikan katalog resmi hadiah turnamen musim tanpa emoji.
func (h *SeasonController) GetSeasonRewards(c *gin.Context) {
	helper.OK(c, "Season rewards catalog fetched", gin.H{"rewards": DefaultSeasonRewardsCatalog()})
}

// GetSeasonSummary memberikan ringkasan status musim, sisa hari, klasemen sementara, dan simulasi hadiah.
func (h *SeasonController) GetSeasonSummary(c *gin.Context) {
	var season models.Season
	seasonParam := c.Param("id")
	if seasonParam == "" || seasonParam == "active" {
		if err := h.db.Where("is_active = true").First(&season).Error; err != nil {
			helper.NotFound(c, "Tidak ada musim aktif saat ini")
			return
		}
	} else {
		if err := h.db.Where("id = ?", seasonParam).First(&season).Error; err != nil {
			helper.NotFound(c, "Musim tidak ditemukan")
			return
		}
	}

	daysRemaining := int(math.Max(0, math.Ceil(time.Until(season.EndDate).Hours()/24.0)))

	type readerSummary struct {
		UserID    uint64  `gorm:"column:user_id" json:"user_id"`
		Name      string  `gorm:"column:name" json:"name"`
		Username  *string `gorm:"column:username" json:"username"`
		AvatarURL *string `gorm:"column:avatar_url" json:"avatar_url"`
		XP        int     `gorm:"column:xp" json:"xp"`
		Rank      int     `gorm:"column:rank" json:"rank"`
		Prize     string  `json:"prize"`
		CoinPrize int     `json:"coin_prize"`
	}

	var topReaders []readerSummary
	h.db.Raw(`
		SELECT sx.user_id, u.name, u.username, u.avatar_url, sx.xp,
		       ROW_NUMBER() OVER (ORDER BY sx.xp DESC, sx.user_id ASC) AS rank
		FROM gam_season_xp sx
		JOIN usr_users u ON u.id = sx.user_id
		WHERE sx.season_id = ? AND sx.xp > 0 AND u.role = 'reader' AND u.deleted_at IS NULL
		ORDER BY sx.xp DESC, sx.user_id ASC LIMIT 10
	`, season.ID).Scan(&topReaders)

	for i := range topReaders {
		switch topReaders[i].Rank {
		case 1:
			topReaders[i].Prize = "100 Koin + Champion Badge + Apex Gold Nameplate"
			topReaders[i].CoinPrize = 100
		case 2:
			topReaders[i].Prize = "60 Koin + Podium Perak + Silver Sheen Nameplate"
			topReaders[i].CoinPrize = 60
		case 3:
			topReaders[i].Prize = "40 Koin + Podium Perunggu + Bronze Sheen Nameplate"
			topReaders[i].CoinPrize = 40
		default:
			topReaders[i].Prize = "20 Koin + Top 10 Badge + Top 10 Nameplate"
			topReaders[i].CoinPrize = 20
		}
	}

	type authorSummary struct {
		AuthorID    uint64  `gorm:"column:author_id" json:"author_id"`
		Name        string  `gorm:"column:name" json:"name"`
		PenName     *string `gorm:"column:pen_name" json:"pen_name"`
		AvatarURL   *string `gorm:"column:avatar_url" json:"avatar_url"`
		CoinsEarned int     `gorm:"column:coins_earned" json:"coins_earned"`
		Rank        int     `gorm:"column:rank" json:"rank"`
		Prize       string  `json:"prize"`
		ProDays     int     `json:"pro_days"`
	}

	var topAuthors []authorSummary
	h.db.Raw(`
		SELECT sae.author_id,
		       COALESCE(NULLIF(TRIM(rp.display_name), ''), u.name) AS name,
		       COALESCE(NULLIF(TRIM(rp.pen_name), ''), u.pen_name) AS pen_name,
		       COALESCE(NULLIF(TRIM(rp.avatar_url), ''), u.avatar_url) AS avatar_url,
		       SUM(sae.coins_earned) AS coins_earned,
		       ROW_NUMBER() OVER (ORDER BY SUM(sae.coins_earned) DESC, sae.author_id ASC) AS rank
		FROM gam_season_author_earnings sae
		JOIN usr_users u ON u.id = sae.author_id
		LEFT JOIN usr_role_profiles rp ON rp.user_id = u.id AND rp.role = 'author'
		WHERE sae.season_id = ? AND u.role != 'admin' AND u.deleted_at IS NULL
		GROUP BY sae.author_id, rp.display_name, rp.pen_name, rp.avatar_url, u.name, u.pen_name, u.avatar_url
		HAVING SUM(sae.coins_earned) > 0
		ORDER BY coins_earned DESC, sae.author_id ASC LIMIT 10
	`, season.ID).Scan(&topAuthors)

	for i := range topAuthors {
		switch topAuthors[i].Rank {
		case 1:
			topAuthors[i].Prize = "30 Hari Author Pro + Featured Banner + Author of Season Badge"
			topAuthors[i].ProDays = 30
		case 2:
			topAuthors[i].Prize = "14 Hari Author Pro + Rekomendasi Unggulan + Elite Author Badge"
			topAuthors[i].ProDays = 14
		case 3:
			topAuthors[i].Prize = "7 Hari Author Pro + Podium Author Badge"
			topAuthors[i].ProDays = 7
		default:
			topAuthors[i].Prize = "Top 10 Author Badge"
			topAuthors[i].ProDays = 0
		}
	}

	type supporterSummary struct {
		UserID     uint64  `gorm:"column:user_id" json:"user_id"`
		Name       string  `gorm:"column:name" json:"name"`
		Username   *string `gorm:"column:username" json:"username"`
		AvatarURL  *string `gorm:"column:avatar_url" json:"avatar_url"`
		CoinsSpent int     `gorm:"column:coins_spent" json:"coins_spent"`
		Rank       int     `gorm:"column:rank" json:"rank"`
		Prize      string  `json:"prize"`
	}

	var topSupporters []supporterSummary
	h.db.Raw(`
		SELECT ss.user_id, u.name, u.username, u.avatar_url, SUM(ss.coins_spent) as coins_spent,
		       ROW_NUMBER() OVER (ORDER BY SUM(ss.coins_spent) DESC, ss.user_id ASC) AS rank
		FROM gam_season_supporters ss
		JOIN usr_users u ON u.id = ss.user_id
		WHERE ss.season_id = ? AND u.role != 'admin' AND u.deleted_at IS NULL
		GROUP BY ss.user_id, u.name, u.username, u.avatar_url
		HAVING SUM(ss.coins_spent) > 0
		ORDER BY coins_spent DESC, ss.user_id ASC LIMIT 10
	`, season.ID).Scan(&topSupporters)

	for i := range topSupporters {
		if topSupporters[i].Rank == 1 {
			topSupporters[i].Prize = "Emperor Supporter Badge + Imperial Violet Nameplate + Spotlight"
		} else if topSupporters[i].Rank <= 3 {
			topSupporters[i].Prize = "Royal Supporter Badge + Royal Diamond Nameplate"
		} else {
			topSupporters[i].Prize = "Top Supporter Badge"
		}
	}

	type payoutRow struct {
		Category        string     `gorm:"column:category" json:"category"`
		Rank            int        `gorm:"column:rank" json:"rank"`
		UserID          uint64     `gorm:"column:user_id" json:"user_id"`
		Score           int        `gorm:"column:score" json:"score"`
		CoinsAwarded    int        `gorm:"column:coins_awarded" json:"coins_awarded"`
		ProDaysAwarded  int        `gorm:"column:pro_days_awarded" json:"pro_days_awarded"`
		BadgeSlug       string     `gorm:"column:badge_slug" json:"badge_slug"`
		NameplateID     string     `gorm:"column:nameplate_id" json:"nameplate_id"`
		RewardExpiresAt *time.Time `gorm:"column:reward_expires_at" json:"reward_expires_at,omitempty"`
		CreatedAt       time.Time  `gorm:"column:created_at" json:"created_at"`
	}
	var payouts []payoutRow
	_ = h.db.Raw(`
		SELECT category, rank, user_id, score, coins_awarded, pro_days_awarded,
		       badge_slug, nameplate_id, reward_expires_at, created_at
		FROM gam_season_reward_payouts
		WHERE season_id = ?
		ORDER BY category ASC, rank ASC
	`, season.ID).Scan(&payouts).Error

	helper.OK(c, "Season summary fetched", gin.H{
		"season":         season,
		"days_remaining": daysRemaining,
		"top_readers":    topReaders,
		"top_authors":    topAuthors,
		"top_supporters": topSupporters,
		"rewards":        DefaultSeasonRewardsCatalog(),
		"payouts":        payouts,
	})
}

// FinalizeSeason menutup musim aktif, membagikan hadiah koin dan Author Pro ke para pemenang,
// mencatat ke ledger mutasi koin, dan memutar ke musim 90 hari berikutnya secara otomatis.
func (h *SeasonController) FinalizeSeason(c *gin.Context) {
	seasonIDParam := c.Param("id")
	var explicitID *uint64
	if seasonIDParam != "" && seasonIDParam != "active" {
		parsed, err := strconv.ParseUint(seasonIDParam, 10, 64)
		if err != nil {
			helper.BadRequest(c, "invalid season id", nil)
			return
		}
		explicitID = &parsed
	}

	res, err := services.FinalizeAndRotateSeasonWithHooks(h.db, explicitID, time.Now(), services.SeasonRolloverHooks{
		Notifier:  h.notifSvc,
		OnRotated: h.onRotated,
	})
	if err != nil {
		if errors.Is(err, services.ErrNoActiveSeason) {
			helper.NotFound(c, "Tidak ada musim aktif untuk ditutup")
			return
		}
		helper.InternalError(c, fmt.Sprintf("Gagal menutup musim: %v", err))
		return
	}

	helper.OK(c, "Musim berhasil ditutup dan hadiah turnamen didistribusikan", gin.H{
		"finished_season":     res.FinishedSeason,
		"next_season":         res.NextSeason,
		"next_season_end":     res.NextSeasonEnd,
		"readers_rewarded":    res.ReadersRewarded,
		"total_coins_awarded": res.TotalCoinsAwarded,
		"authors_rewarded":    res.AuthorsRewarded,
		"supporters_rewarded": res.SupportersRewarded,
	})
}
