package services

import (
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"aureader/backend/models"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// ErrNoActiveSeason is returned when there is no active season to finalize.
var ErrNoActiveSeason = errors.New("no active season")

// SeasonRolloverHooks attaches post-commit side effects (realtime WS/push
// notification delivery and FYP homepage spotlight invalidation).
type SeasonRolloverHooks struct {
	Notifier  NotificationService
	OnRotated func()
}

// SeasonRolloverResult summarizes a completed season finalization and rotation.
type SeasonRolloverResult struct {
	FinishedSeasonID   uint64
	FinishedSeason     string
	NextSeasonID       uint64
	NextSeason         string
	NextSeasonEnd      string
	ReadersRewarded    int
	TotalCoinsAwarded  int
	AuthorsRewarded    int
	SupportersRewarded int
}

type tournamentBadgeSeed struct {
	Slug           string
	Name           string
	Description    string
	ConditionType  string
	ConditionValue int
	IconURL        string
}

var defaultTournamentBadges = []tournamentBadgeSeed{
	{Slug: "season-champion", Name: "Season Champion", Description: "Juara 1 Turnamen Musim Global", ConditionType: "tournament_rank", ConditionValue: 1, IconURL: "crown"},
	{Slug: "season-runner-up", Name: "Podium Perak", Description: "Peringkat 2 Turnamen Musim Global", ConditionType: "tournament_rank", ConditionValue: 2, IconURL: "award"},
	{Slug: "season-bronze", Name: "Podium Perunggu", Description: "Peringkat 3 Turnamen Musim Global", ConditionType: "tournament_rank", ConditionValue: 3, IconURL: "award"},
	{Slug: "top-10-global", Name: "Top 10 Global", Description: "Peringkat 4-10 Turnamen Musim Global", ConditionType: "tournament_rank", ConditionValue: 10, IconURL: "award"},
	{Slug: "author-of-the-season", Name: "Author of the Season", Description: "Kreator AU Terbaik #1 Musim Ini", ConditionType: "author_rank", ConditionValue: 1, IconURL: "sparkles"},
	{Slug: "elite-author", Name: "Elite Author", Description: "Kreator AU Peringkat #2 Musim Ini", ConditionType: "author_rank", ConditionValue: 2, IconURL: "sparkles"},
	{Slug: "rising-author", Name: "Podium Author", Description: "Kreator AU Peringkat #3 Musim Ini", ConditionType: "author_rank", ConditionValue: 3, IconURL: "sparkles"},
	{Slug: "top-author", Name: "Top 10 Author", Description: "Kreator AU Top 10 Musim Ini", ConditionType: "author_rank", ConditionValue: 10, IconURL: "award"},
	{Slug: "emperor-supporter", Name: "Emperor Supporter", Description: "Top Donatur Utama Musim Ini", ConditionType: "supporter_rank", ConditionValue: 1, IconURL: "gem"},
	{Slug: "royal-supporter", Name: "Royal Supporter", Description: "Top 3 Donatur Musim Ini", ConditionType: "supporter_rank", ConditionValue: 3, IconURL: "gem"},
	{Slug: "top-supporter", Name: "Top Supporter", Description: "Top 10 Donatur Musim Ini", ConditionType: "supporter_rank", ConditionValue: 10, IconURL: "gem"},
}

func rankPriority(rank int) int {
	switch rank {
	case 1:
		return 100
	case 2:
		return 90
	case 3:
		return 80
	default:
		return 50
	}
}

func ensureTournamentBadges(tx *gorm.DB) error {
	for _, b := range defaultTournamentBadges {
		if err := tx.Exec(`
			INSERT INTO gam_badges (name, slug, description, condition_type, condition_value, icon_url, created_at)
			VALUES (?, ?, ?, ?, ?, ?, NOW())
			ON CONFLICT (slug) DO UPDATE SET
				name = EXCLUDED.name,
				description = EXCLUDED.description,
				condition_type = EXCLUDED.condition_type,
				condition_value = EXCLUDED.condition_value,
				icon_url = EXCLUDED.icon_url
		`, b.Name, b.Slug, b.Description, b.ConditionType, b.ConditionValue, b.IconURL).Error; err != nil {
			return fmt.Errorf("seed tournament badge %s: %w", b.Slug, err)
		}
	}
	return nil
}

func recordSeasonPayout(
	tx *gorm.DB,
	seasonID uint64,
	category string,
	rank int,
	userID uint64,
	score int,
	coins int,
	proDays int,
	badgeSlug string,
	nameplateID string,
	expiresAt *time.Time,
	now time.Time,
) (bool, error) {
	res := tx.Exec(`
		INSERT INTO gam_season_reward_payouts
		(season_id, category, rank, user_id, score, coins_awarded, pro_days_awarded, badge_slug, nameplate_id, reward_expires_at, created_at)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT (season_id, category, user_id) DO NOTHING
	`, seasonID, category, rank, userID, score, coins, proDays, badgeSlug, nameplateID, expiresAt, now)
	if res.Error != nil {
		return false, fmt.Errorf("record payout (%s rank #%d user %d): %w", category, rank, userID, res.Error)
	}
	return res.RowsAffected > 0, nil
}

func grantTournamentBadge(tx *gorm.DB, userID uint64, badgeSlug string, shouldPin bool) error {
	if err := tx.Exec(`
		INSERT INTO gam_user_badges (user_id, badge_id, is_pinned)
		SELECT ?, id, false FROM gam_badges WHERE slug = ?
		ON CONFLICT (user_id, badge_id) DO NOTHING
	`, userID, badgeSlug).Error; err != nil {
		return fmt.Errorf("grant badge %s to user %d: %w", badgeSlug, userID, err)
	}
	if !shouldPin {
		return nil
	}
	if err := tx.Exec("UPDATE gam_user_badges SET is_pinned = false WHERE user_id = ?", userID).Error; err != nil {
		return fmt.Errorf("clear pinned badges for user %d: %w", userID, err)
	}
	if err := tx.Exec(`
		UPDATE gam_user_badges SET is_pinned = true
		WHERE user_id = ? AND badge_id = (SELECT id FROM gam_badges WHERE slug = ? LIMIT 1)
	`, userID, badgeSlug).Error; err != nil {
		return fmt.Errorf("pin badge %s for user %d: %w", badgeSlug, userID, err)
	}
	return nil
}

func grantTournamentNameplate(tx *gorm.DB, userID uint64, nameplateID string, shouldEquip bool) error {
	if nameplateID == "" || nameplateID == "default" {
		return nil
	}
	if shouldEquip {
		if err := tx.Exec("UPDATE usr_user_nameplates SET is_equipped = false WHERE user_id = ?", userID).Error; err != nil {
			return fmt.Errorf("unequip old nameplates for user %d: %w", userID, err)
		}
		if err := tx.Exec(`
			INSERT INTO usr_user_nameplates (user_id, nameplate_id, is_equipped)
			VALUES (?, ?, true)
			ON CONFLICT (user_id, nameplate_id) DO UPDATE SET is_equipped = true
		`, userID, nameplateID).Error; err != nil {
			return fmt.Errorf("equip nameplate %s for user %d: %w", nameplateID, userID, err)
		}
		if err := tx.Exec("UPDATE usr_users SET nameplate_id = ? WHERE id = ?", nameplateID, userID).Error; err != nil {
			return fmt.Errorf("set active nameplate %s for user %d: %w", nameplateID, userID, err)
		}
		return nil
	}
	if err := tx.Exec(`
		INSERT INTO usr_user_nameplates (user_id, nameplate_id, is_equipped)
		VALUES (?, ?, false)
		ON CONFLICT (user_id, nameplate_id) DO NOTHING
	`, userID, nameplateID).Error; err != nil {
		return fmt.Errorf("grant nameplate %s for user %d: %w", nameplateID, userID, err)
	}
	return nil
}

func insertRewardNotification(
	tx *gorm.DB,
	userID uint64,
	title string,
	body string,
	meta map[string]any,
	now time.Time,
) (*models.Notification, error) {
	raw, _ := json.Marshal(meta)
	n := &models.Notification{
		UserID:    userID,
		Type:      "badge_earned",
		Title:     title,
		Body:      body,
		Data:      raw,
		IsRead:    false,
		CreatedAt: now,
	}
	if err := tx.Create(n).Error; err != nil {
		return nil, fmt.Errorf("insert notification for user %d: %w", userID, err)
	}
	return n, nil
}

// FinalizeAndRotateSeason atomically locks the target season, distributes
// tournament rewards (Top 10 Readers, Top 10 Authors with Pro days for #1-#3
// and Top 10 Author badge for #4-#10, and Top 10 Supporters), closes the
// season, and opens the next 90-day season so all leaderboards restart fresh.
func FinalizeAndRotateSeason(db *gorm.DB, explicitSeasonID *uint64, now time.Time) (*SeasonRolloverResult, error) {
	return FinalizeAndRotateSeasonWithHooks(db, explicitSeasonID, now, SeasonRolloverHooks{})
}

// FinalizeAndRotateSeasonWithHooks executes FinalizeAndRotateSeason and
// dispatches realtime notifications + FYP invalidation after commit.
func FinalizeAndRotateSeasonWithHooks(
	db *gorm.DB,
	explicitSeasonID *uint64,
	now time.Time,
	hooks SeasonRolloverHooks,
) (*SeasonRolloverResult, error) {
	return finalizeAndRotateSeasonInternal(db, explicitSeasonID, now, false, hooks)
}

func finalizeAndRotateSeasonInternal(
	db *gorm.DB,
	explicitSeasonID *uint64,
	now time.Time,
	requireExpired bool,
	hooks SeasonRolloverHooks,
) (*SeasonRolloverResult, error) {
	result := &SeasonRolloverResult{}
	if now.IsZero() {
		now = time.Now()
	}

	var committedNotifications []*models.Notification

	err := db.Transaction(func(tx *gorm.DB) error {
		var season models.Season
		q := tx.Clauses(clause.Locking{Strength: "UPDATE"})
		if explicitSeasonID == nil {
			if err := q.Where("is_active = true").Order("id DESC").First(&season).Error; err != nil {
				if errors.Is(err, gorm.ErrRecordNotFound) {
					return ErrNoActiveSeason
				}
				return err
			}
		} else {
			if err := q.Where("id = ?", *explicitSeasonID).First(&season).Error; err != nil {
				if errors.Is(err, gorm.ErrRecordNotFound) {
					return ErrNoActiveSeason
				}
				return err
			}
			if !season.IsActive {
				return ErrNoActiveSeason
			}
		}

		if requireExpired {
			todayUTC := now.UTC().Truncate(24 * time.Hour)
			endDayUTC := season.EndDate.UTC().Truncate(24 * time.Hour)
			if !todayUTC.After(endDayUTC) {
				return ErrNoActiveSeason
			}
		}

		if err := ensureTournamentBadges(tx); err != nil {
			return err
		}

		// Track highest reward rank priority per user within this rollover so a
		// lower-tier multi-category reward never overwrites a higher-tier pin or nameplate.
		pinnedPriority := make(map[uint64]int)
		equippedPriority := make(map[uint64]int)

		// 1. TOP 10 READERS: Coins (100, 60, 40, 20) + Badge + Nameplate (only XP > 0)
		type rRow struct {
			UserID uint64 `gorm:"column:user_id"`
			XP     int    `gorm:"column:xp"`
		}
		var readerRows []rRow
		if err := tx.Raw(`
			SELECT sx.user_id, sx.xp FROM gam_season_xp sx
			JOIN usr_users u ON u.id = sx.user_id
			WHERE sx.season_id = ? AND sx.xp > 0 AND u.role = 'reader' AND u.deleted_at IS NULL
			ORDER BY sx.xp DESC, sx.user_id ASC LIMIT 10
		`, season.ID).Scan(&readerRows).Error; err != nil {
			return err
		}

		for idx, r := range readerRows {
			if r.XP <= 0 {
				continue
			}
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

			inserted, err := recordSeasonPayout(
				tx, season.ID, "top_reader", rank, r.UserID, r.XP,
				coins, 0, badgeSlug, nameplateID, nil, now,
			)
			if err != nil {
				return err
			}
			if !inserted {
				continue
			}

			if err := tx.Exec("UPDATE usr_users SET coins = coins + ? WHERE id = ?", coins, r.UserID).Error; err != nil {
				return fmt.Errorf("credit %d coins to reader %d: %w", coins, r.UserID, err)
			}

			refID := fmt.Sprintf("SEASON-%d-READER-R%d-U%d", season.ID, rank, r.UserID)
			desc := fmt.Sprintf("Hadiah Turnamen Musim (%s) - Peringkat #%d Reader", season.Name, rank)
			txRecord := models.Transaction{
				UserID:      r.UserID,
				Type:        "reward",
				Coins:       coins,
				ReferenceID: &refID,
				Description: &desc,
			}
			if err := tx.Create(&txRecord).Error; err != nil {
				return fmt.Errorf("create reward tx for reader %d: %w", r.UserID, err)
			}

			prio := rankPriority(rank)
			shouldPin := prio > pinnedPriority[r.UserID]
			if shouldPin {
				pinnedPriority[r.UserID] = prio
			}
			if err := grantTournamentBadge(tx, r.UserID, badgeSlug, shouldPin); err != nil {
				return err
			}

			shouldEquip := prio > equippedPriority[r.UserID]
			if shouldEquip {
				equippedPriority[r.UserID] = prio
			}
			if err := grantTournamentNameplate(tx, r.UserID, nameplateID, shouldEquip); err != nil {
				return err
			}

			notifBody := fmt.Sprintf("Kamu meraih peringkat #%d di %s dan memenangkan %d Koin turnamen serta Emblem dan Plat Nama eksklusif!", rank, season.Name, coins)
			n, err := insertRewardNotification(tx, r.UserID, "Selamat! Hadiah Turnamen Musim", notifBody, map[string]any{
				"category":   "top_reader",
				"season_id":  season.ID,
				"rank":       rank,
				"coins":      coins,
				"badge_slug": badgeSlug,
				"nameplate":  nameplateID,
				"action_url": "/wallet",
			}, now)
			if err != nil {
				return err
			}
			committedNotifications = append(committedNotifications, n)

			result.TotalCoinsAwarded += coins
			result.ReadersRewarded++
		}

		// 2. TOP 10 AUTHORS: #1=30d Pro + Featured Banner, #2=14d Pro + Featured Recommendation,
		// #3=7d Pro, #4-#10=Top 10 Author Badge only (0 Pro days).
		// Role != 'admin' so dual-role creators who temporarily switch to Reader Mode
		// never lose earned Top Creator season rewards.
		type aRow struct {
			AuthorID    uint64     `gorm:"column:author_id"`
			CoinsEarned int        `gorm:"column:coins_earned"`
			ProUntil    *time.Time `gorm:"column:author_pro_until"`
		}
		var authorRows []aRow
		if err := tx.Raw(`
			SELECT sae.author_id, SUM(sae.coins_earned) AS coins_earned, u.author_pro_until
			FROM gam_season_author_earnings sae
			JOIN usr_users u ON u.id = sae.author_id
			WHERE sae.season_id = ? AND u.role != 'admin' AND u.deleted_at IS NULL
			GROUP BY sae.author_id, u.author_pro_until
			HAVING SUM(sae.coins_earned) > 0
			ORDER BY coins_earned DESC, sae.author_id ASC LIMIT 10
		`, season.ID).Scan(&authorRows).Error; err != nil {
			return err
		}

		for idx, a := range authorRows {
			if a.CoinsEarned <= 0 {
				continue
			}
			rank := idx + 1
			proDays := 0
			badgeSlug := "top-author"
			nameplateID := "default"

			switch rank {
			case 1:
				proDays = 30
				badgeSlug = "author-of-the-season"
				nameplateID = "pro_author"
			case 2:
				proDays = 14
				badgeSlug = "elite-author"
				nameplateID = "pro_author"
			case 3:
				proDays = 7
				badgeSlug = "rising-author"
				nameplateID = "pro_author"
			}

			var rewardExpiresAt *time.Time
			var newPro time.Time
			if proDays > 0 {
				base := now
				if a.ProUntil != nil && a.ProUntil.After(base) {
					base = *a.ProUntil
				}
				newPro = base.AddDate(0, 0, proDays)
				exp := now.AddDate(0, 0, proDays)
				rewardExpiresAt = &exp
			}

			inserted, err := recordSeasonPayout(
				tx, season.ID, "top_author", rank, a.AuthorID, a.CoinsEarned,
				0, proDays, badgeSlug, nameplateID, rewardExpiresAt, now,
			)
			if err != nil {
				return err
			}
			if !inserted {
				continue
			}

			prio := rankPriority(rank)
			if proDays > 0 {
				if err := tx.Exec("UPDATE usr_users SET author_pro_until = ? WHERE id = ?", newPro, a.AuthorID).Error; err != nil {
					return fmt.Errorf("extend author_pro_until for author %d: %w", a.AuthorID, err)
				}
				shouldEquip := prio > equippedPriority[a.AuthorID]
				if shouldEquip {
					equippedPriority[a.AuthorID] = prio
				}
				if err := grantTournamentNameplate(tx, a.AuthorID, nameplateID, shouldEquip); err != nil {
					return err
				}
			}

			shouldPin := prio > pinnedPriority[a.AuthorID]
			if shouldPin {
				pinnedPriority[a.AuthorID] = prio
			}
			if err := grantTournamentBadge(tx, a.AuthorID, badgeSlug, shouldPin); err != nil {
				return err
			}

			var notifBody string
			actionURL := "/badges"
			if proDays > 0 {
				notifBody = fmt.Sprintf("Kamu meraih peringkat #%d Top Kreator di %s dan mendapatkan %d hari Author Pro gratis serta Emblem Unggulan!", rank, season.Name, proDays)
				actionURL = "/author/pro"
			} else {
				notifBody = fmt.Sprintf("Kamu meraih peringkat #%d Top 10 Kreator di %s dan mendapatkan Badge Top 10 Author!", rank, season.Name)
			}
			n, err := insertRewardNotification(tx, a.AuthorID, "Selamat! Penghargaan Kreator Musim", notifBody, map[string]any{
				"category":   "top_author",
				"season_id":  season.ID,
				"rank":       rank,
				"pro_days":   proDays,
				"badge_slug": badgeSlug,
				"action_url": actionURL,
			}, now)
			if err != nil {
				return err
			}
			committedNotifications = append(committedNotifications, n)

			result.AuthorsRewarded++
		}

		// 3. TOP 10 SUPPORTERS: Badges & Royal Nameplate (#1-#3), only coins_spent > 0
		type sRow struct {
			UserID     uint64 `gorm:"column:user_id"`
			CoinsSpent int    `gorm:"column:coins_spent"`
		}
		var supporterRows []sRow
		if err := tx.Raw(`
			SELECT ss.user_id, SUM(ss.coins_spent) as coins_spent
			FROM gam_season_supporters ss
			JOIN usr_users u ON u.id = ss.user_id
			WHERE ss.season_id = ? AND u.deleted_at IS NULL AND u.role != 'admin'
			GROUP BY ss.user_id
			HAVING SUM(ss.coins_spent) > 0
			ORDER BY coins_spent DESC, ss.user_id ASC LIMIT 10
		`, season.ID).Scan(&supporterRows).Error; err != nil {
			return err
		}

		for idx, s := range supporterRows {
			if s.CoinsSpent <= 0 {
				continue
			}
			rank := idx + 1
			badgeSlug := "top-supporter"
			badgeLabel := "Top Supporter"
			nameplateID := "default"
			var spotlightExp *time.Time

			if rank == 1 {
				badgeSlug = "emperor-supporter"
				badgeLabel = "Emperor Supporter"
				nameplateID = "royal_gem"
				exp := now.AddDate(0, 0, 30)
				spotlightExp = &exp
			} else if rank <= 3 {
				badgeSlug = "royal-supporter"
				badgeLabel = "Royal Supporter"
				nameplateID = "royal_gem"
			}

			inserted, err := recordSeasonPayout(
				tx, season.ID, "top_supporter", rank, s.UserID, s.CoinsSpent,
				0, 0, badgeSlug, nameplateID, spotlightExp, now,
			)
			if err != nil {
				return err
			}
			if !inserted {
				continue
			}

			prio := rankPriority(rank)
			shouldPin := prio > pinnedPriority[s.UserID]
			if shouldPin {
				pinnedPriority[s.UserID] = prio
			}
			if err := grantTournamentBadge(tx, s.UserID, badgeSlug, shouldPin); err != nil {
				return err
			}

			if nameplateID != "default" {
				shouldEquip := prio > equippedPriority[s.UserID]
				if shouldEquip {
					equippedPriority[s.UserID] = prio
				}
				if err := grantTournamentNameplate(tx, s.UserID, nameplateID, shouldEquip); err != nil {
					return err
				}
			}

			notifBody := fmt.Sprintf("Terima kasih telah mendukung author di %s! Kamu dianugerahi emblem resmi %s.", season.Name, badgeLabel)
			n, err := insertRewardNotification(tx, s.UserID, "Gelar Top Supporter Musim", notifBody, map[string]any{
				"category":   "top_supporter",
				"season_id":  season.ID,
				"rank":       rank,
				"coins":      s.CoinsSpent,
				"badge_slug": badgeSlug,
				"nameplate":  nameplateID,
				"action_url": "/badges",
			}, now)
			if err != nil {
				return err
			}
			committedNotifications = append(committedNotifications, n)

			result.SupportersRewarded++
		}

		// 4. Close current season & open next 90-day season
		if err := tx.Model(&models.Season{}).Where("id = ?", season.ID).Updates(map[string]any{
			"is_active": false,
			"end_date":  now,
		}).Error; err != nil {
			return err
		}

		nextSeason := models.Season{
			Name:      fmt.Sprintf("Season %d: Era Baru Turnamen", season.ID+1),
			StartDate: now,
			EndDate:   now.AddDate(0, 0, 90),
			IsActive:  true,
		}
		if err := tx.Create(&nextSeason).Error; err != nil {
			return err
		}

		result.FinishedSeasonID = season.ID
		result.FinishedSeason = season.Name
		result.NextSeasonID = nextSeason.ID
		result.NextSeason = nextSeason.Name
		result.NextSeasonEnd = nextSeason.EndDate.Format("2006-01-02")
		return nil
	})
	if err != nil {
		return nil, err
	}

	// Post-commit realtime notifications & homepage spotlight refresh
	if hooks.Notifier != nil {
		for _, n := range committedNotifications {
			PublishPersistedNotification(hooks.Notifier, n)
		}
	}
	if hooks.OnRotated != nil {
		hooks.OnRotated()
	}

	return result, nil
}

// EnsureActiveSeasonAndRolloverIfExpired ensures an active season exists and
// automatically finalizes & rotates to a fresh 90-day season once the active
// season's end_date has passed (end_date < today).
func EnsureActiveSeasonAndRolloverIfExpired(db *gorm.DB, now time.Time) (*SeasonRolloverResult, bool, error) {
	return EnsureActiveSeasonAndRolloverIfExpiredWithHooks(db, now, SeasonRolloverHooks{})
}

// EnsureActiveSeasonAndRolloverIfExpiredWithHooks runs automatic season
// initialization or expired-season rollover with post-commit notification & FYP hooks.
func EnsureActiveSeasonAndRolloverIfExpiredWithHooks(
	db *gorm.DB,
	now time.Time,
	hooks SeasonRolloverHooks,
) (*SeasonRolloverResult, bool, error) {
	if now.IsZero() {
		now = time.Now()
	}

	var active models.Season
	err := db.Where("is_active = true").Order("id DESC").First(&active).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		var maxID uint64
		db.Model(&models.Season{}).Select("COALESCE(MAX(id), 0)").Scan(&maxID)
		fresh := models.Season{
			Name:      fmt.Sprintf("Season %d: Era Baru Turnamen", maxID+1),
			StartDate: now,
			EndDate:   now.AddDate(0, 0, 90),
			IsActive:  true,
		}
		if createErr := db.Create(&fresh).Error; createErr != nil {
			return nil, false, createErr
		}
		return &SeasonRolloverResult{
			NextSeasonID:  fresh.ID,
			NextSeason:    fresh.Name,
			NextSeasonEnd: fresh.EndDate.Format("2006-01-02"),
		}, true, nil
	}
	if err != nil {
		return nil, false, err
	}

	todayUTC := now.UTC().Truncate(24 * time.Hour)
	endDayUTC := active.EndDate.UTC().Truncate(24 * time.Hour)
	if !todayUTC.After(endDayUTC) {
		return nil, false, nil
	}

	// Lock this exact season ID & re-verify expiry inside FOR UPDATE so concurrent
	// workers or admin clicks can never double-rotate Season N+1.
	seasonID := active.ID
	res, err := finalizeAndRotateSeasonInternal(db, &seasonID, now, true, hooks)
	if err != nil {
		if errors.Is(err, ErrNoActiveSeason) {
			return nil, false, nil
		}
		return nil, false, err
	}
	return res, true, nil
}
