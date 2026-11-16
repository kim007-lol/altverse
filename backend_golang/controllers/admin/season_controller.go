package admin

import (
	"fmt"
	"math"
	"time"

	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/models"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type SeasonController struct{ db *gorm.DB }

func NewSeasonController(db *gorm.DB) *SeasonController { return &SeasonController{db: db} }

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
		WHERE sx.season_id = ? AND u.deleted_at IS NULL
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
		// Top Authors
		{Category: "Top Author", Rank: "#1", Prize: "60 Hari Author Pro + Featured Homepage Banner + Author of the Season Badge + Pro Author Nameplate", CoinReward: 0, ProDays: 60, BadgeSlug: "author-of-the-season", BadgeName: "Author of the Season", NameplateID: "pro_author", Icon: "sparkles"},
		{Category: "Top Author", Rank: "#2 - #3", Prize: "30 Hari Author Pro + Slot Rekomendasi Unggulan + Elite Author Badge", CoinReward: 0, ProDays: 30, BadgeSlug: "elite-author", BadgeName: "Elite Author", NameplateID: "pro_author", Icon: "sparkles"},
		{Category: "Top Author", Rank: "#4 - #10", Prize: "14 Hari Author Pro + Top Author Badge", CoinReward: 0, ProDays: 14, BadgeSlug: "top-author", BadgeName: "Top Author", NameplateID: "pro_author", Icon: "sparkles"},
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
		       RANK() OVER (ORDER BY sx.xp DESC) AS rank
		FROM gam_season_xp sx
		JOIN usr_users u ON u.id = sx.user_id
		WHERE sx.season_id = ? AND u.deleted_at IS NULL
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
		SELECT sae.author_id, u.name, u.pen_name, u.avatar_url, sae.coins_earned,
		       RANK() OVER (ORDER BY sae.coins_earned DESC) AS rank
		FROM gam_season_author_earnings sae
		JOIN usr_users u ON u.id = sae.author_id
		WHERE sae.season_id = ? AND u.deleted_at IS NULL
		ORDER BY sae.coins_earned DESC, sae.author_id ASC LIMIT 10
	`, season.ID).Scan(&topAuthors)

	for i := range topAuthors {
		if topAuthors[i].Rank == 1 {
			topAuthors[i].Prize = "60 Hari Author Pro + Featured Banner + Author of Season Badge"
			topAuthors[i].ProDays = 60
		} else if topAuthors[i].Rank <= 3 {
			topAuthors[i].Prize = "30 Hari Author Pro + Rekomendasi Unggulan + Elite Author Badge"
			topAuthors[i].ProDays = 30
		} else {
			topAuthors[i].Prize = "14 Hari Author Pro + Top Author Badge"
			topAuthors[i].ProDays = 14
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
		       RANK() OVER (ORDER BY SUM(ss.coins_spent) DESC) AS rank
		FROM gam_season_supporters ss
		JOIN usr_users u ON u.id = ss.user_id
		WHERE ss.season_id = ? AND u.deleted_at IS NULL
		GROUP BY ss.user_id, u.name, u.username, u.avatar_url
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

	helper.OK(c, "Season summary fetched", gin.H{
		"season":         season,
		"days_remaining": daysRemaining,
		"top_readers":    topReaders,
		"top_authors":    topAuthors,
		"top_supporters": topSupporters,
		"rewards":        DefaultSeasonRewardsCatalog(),
	})
}

// FinalizeSeason menutup musim aktif, membagikan hadiah koin dan Author Pro ke para pemenang,
// mencatat ke ledger mutasi koin, dan memutar ke musim 90 hari berikutnya secara otomatis.
func (h *SeasonController) FinalizeSeason(c *gin.Context) {
	seasonID := c.Param("id")
	var season models.Season
	if seasonID == "" || seasonID == "active" {
		if err := h.db.Where("is_active = true").First(&season).Error; err != nil {
			helper.NotFound(c, "Tidak ada musim aktif untuk ditutup")
			return
		}
	} else {
		if err := h.db.Where("id = ?", seasonID).First(&season).Error; err != nil {
			helper.NotFound(c, "Musim tidak ditemukan")
			return
		}
	}

	var nextSeason models.Season
	totalCoinsAwarded := 0
	readersAwarded := 0
	authorsAwarded := 0
	supportersAwarded := 0

	err := h.db.Transaction(func(tx *gorm.DB) error {
		// 1. TOP READERS: Koin (100, 60, 40, 20), Badge Eksklusif & Nameplate
		type rRow struct {
			UserID uint64 `gorm:"column:user_id"`
			XP     int    `gorm:"column:xp"`
		}
		var readerRows []rRow
		if err := tx.Raw(`
			SELECT user_id, xp FROM gam_season_xp 
			WHERE season_id = ? ORDER BY xp DESC, user_id ASC LIMIT 10
		`, season.ID).Scan(&readerRows).Error; err != nil {
			return err
		}

		for idx, r := range readerRows {
			rank := idx + 1
			coins := 20
			badgeSlug := "top-10-global"
			nameplateID := "top_ten"

			switch rank {
			case 1:
				coins = 100
				badgeSlug = "season-champion"
				nameplateID = "gold_champion"
			case 2:
				coins = 60
				badgeSlug = "season-runner-up"
				nameplateID = "silver_podium"
			case 3:
				coins = 40
				badgeSlug = "season-bronze"
				nameplateID = "bronze_podium"
			}

			// Tambah koin user secara atomic
			if err := tx.Exec("UPDATE usr_users SET coins = coins + ?, nameplate_id = ? WHERE id = ?", coins, nameplateID, r.UserID).Error; err != nil {
				return err
			}

			// Catat mutasi koin resmi di trx_transactions
			desc := fmt.Sprintf("Hadiah Turnamen Musim (%s) - Peringkat #%d Reader", season.Name, rank)
			txRecord := models.Transaction{
				UserID:      r.UserID,
				Type:        "reward",
				Coins:       coins,
				Description: &desc,
			}
			if err := tx.Create(&txRecord).Error; err != nil {
				return err
			}

			// Berikan Rare Badge
			tx.Exec(`
				INSERT INTO gam_user_badges (user_id, badge_id, is_pinned)
				SELECT ?, id, true FROM gam_badges WHERE slug = ?
				ON CONFLICT DO NOTHING
			`, r.UserID, badgeSlug)

			// Berikan Nameplate
			tx.Exec(`
				INSERT INTO usr_user_nameplates (user_id, nameplate_id, is_equipped)
				VALUES (?, ?, true)
				ON CONFLICT (user_id, nameplate_id) DO UPDATE SET is_equipped = true
			`, r.UserID, nameplateID)

			// In-app notification
			notifBody := fmt.Sprintf("Kamu meraih peringkat #%d di %s dan memenangkan %d Koin turnamen serta Emblem dan Plat Nama eksklusif!", rank, season.Name, coins)
			tx.Exec(`
				INSERT INTO ntf_notifications (user_id, type, title, body, is_read, created_at)
				VALUES (?, 'badge_earned', 'Selamat! Hadiah Turnamen Musim', ?, false, NOW())
			`, r.UserID, notifBody)

			totalCoinsAwarded += coins
			readersAwarded++
		}

		// 2. TOP AUTHORS: Author Pro (60, 30, 14 hari) + Badge + Nameplate Pro
		type aRow struct {
			AuthorID    uint64     `gorm:"column:author_id"`
			CoinsEarned int        `gorm:"column:coins_earned"`
			ProUntil    *time.Time `gorm:"column:author_pro_until"`
		}
		var authorRows []aRow
		if err := tx.Raw(`
			SELECT sae.author_id, sae.coins_earned, u.author_pro_until
			FROM gam_season_author_earnings sae
			JOIN usr_users u ON u.id = sae.author_id
			WHERE sae.season_id = ?
			ORDER BY sae.coins_earned DESC, sae.author_id ASC LIMIT 10
		`, season.ID).Scan(&authorRows).Error; err != nil {
			return err
		}

		for idx, a := range authorRows {
			rank := idx + 1
			proDays := 14
			badgeSlug := "top-author"

			if rank == 1 {
				proDays = 60
				badgeSlug = "author-of-the-season"
			} else if rank <= 3 {
				proDays = 30
				badgeSlug = "elite-author"
			}

			base := time.Now()
			if a.ProUntil != nil && a.ProUntil.After(base) {
				base = *a.ProUntil
			}
			newPro := base.AddDate(0, 0, proDays)

			if err := tx.Exec("UPDATE usr_users SET author_pro_until = ?, nameplate_id = 'pro_author' WHERE id = ?", newPro, a.AuthorID).Error; err != nil {
				return err
			}

			tx.Exec(`
				INSERT INTO gam_user_badges (user_id, badge_id, is_pinned)
				SELECT ?, id, true FROM gam_badges WHERE slug = ?
				ON CONFLICT DO NOTHING
			`, a.AuthorID, badgeSlug)

			tx.Exec(`
				INSERT INTO usr_user_nameplates (user_id, nameplate_id, is_equipped)
				VALUES (?, 'pro_author', true)
				ON CONFLICT (user_id, nameplate_id) DO UPDATE SET is_equipped = true
			`, a.AuthorID)

			notifBody := fmt.Sprintf("Kamu meraih peringkat #%d Top Kreator di %s dan mendapatkan %d hari Author Pro gratis serta Emblem Unggulan!", rank, season.Name, proDays)
			tx.Exec(`
				INSERT INTO ntf_notifications (user_id, type, title, body, is_read, created_at)
				VALUES (?, 'badge_earned', 'Selamat! Penghargaan Kreator Musim', ?, false, NOW())
			`, a.AuthorID, notifBody)

			authorsAwarded++
		}

		// 3. TOP SUPPORTERS: Badge Kehormatan & Nameplate Kerajaan
		type sRow struct {
			UserID     uint64 `gorm:"column:user_id"`
			CoinsSpent int    `gorm:"column:coins_spent"`
		}
		var supporterRows []sRow
		if err := tx.Raw(`
			SELECT user_id, SUM(coins_spent) as coins_spent
			FROM gam_season_supporters
			WHERE season_id = ?
			GROUP BY user_id
			ORDER BY coins_spent DESC, user_id ASC LIMIT 10
		`, season.ID).Scan(&supporterRows).Error; err != nil {
			return err
		}

		for idx, s := range supporterRows {
			rank := idx + 1
			badgeSlug := "top-supporter"
			nameplateID := "default"

			if rank == 1 {
				badgeSlug = "emperor-supporter"
				nameplateID = "royal_gem"
			} else if rank <= 3 {
				badgeSlug = "royal-supporter"
				nameplateID = "royal_gem"
			}

			tx.Exec(`
				INSERT INTO gam_user_badges (user_id, badge_id, is_pinned)
				SELECT ?, id, true FROM gam_badges WHERE slug = ?
				ON CONFLICT DO NOTHING
			`, s.UserID, badgeSlug)

			if nameplateID != "default" {
				tx.Exec(`
					INSERT INTO usr_user_nameplates (user_id, nameplate_id, is_equipped)
					VALUES (?, ?, true)
					ON CONFLICT (user_id, nameplate_id) DO UPDATE SET is_equipped = true
				`, s.UserID, nameplateID)
				tx.Exec("UPDATE usr_users SET nameplate_id = ? WHERE id = ?", nameplateID, s.UserID)
			}

			notifBody := fmt.Sprintf("Terima kasih telah mendukung author di %s! Kamu dianugerahi emblem resmi %s.", season.Name, badgeSlug)
			tx.Exec(`
				INSERT INTO ntf_notifications (user_id, type, title, body, is_read, created_at)
				VALUES (?, 'badge_earned', 'Gelar Top Supporter Musim', ?, false, NOW())
			`, s.UserID, notifBody)

			supportersAwarded++
		}

		// 4. Tutup musim lama & buat musim baru berdurasi 90 hari
		if err := tx.Model(&models.Season{}).Where("id = ?", season.ID).Updates(map[string]any{
			"is_active": false,
			"end_date":  time.Now(),
		}).Error; err != nil {
			return err
		}

		now := time.Now()
		nextSeason = models.Season{
			Name:      fmt.Sprintf("Season %d: Era Baru Turnamen", season.ID+1),
			StartDate: now,
			EndDate:   now.AddDate(0, 0, 90),
			IsActive:  true,
		}
		if err := tx.Create(&nextSeason).Error; err != nil {
			return err
		}

		return nil
	})

	if err != nil {
		helper.InternalError(c, fmt.Sprintf("Gagal menutup musim: %v", err))
		return
	}

	helper.OK(c, "Musim berhasil ditutup dan hadiah turnamen didistribusikan", gin.H{
		"finished_season":     season.Name,
		"next_season":         nextSeason.Name,
		"next_season_end":     nextSeason.EndDate.Format("2006-01-02"),
		"readers_rewarded":    readersAwarded,
		"total_coins_awarded": totalCoinsAwarded,
		"authors_rewarded":    authorsAwarded,
		"supporters_rewarded": supportersAwarded,
	})
}
