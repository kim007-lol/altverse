package repositories

import (
	"errors"
	"strings"

	"aureader/backend/models"
	"aureader/backend/pkg/accountstate"
	"aureader/backend/pkg/platformsettings"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// Repo-level sentinel errors the service maps to HTTP responses.
var (
	ErrInsufficientCoins   = errors.New("insufficient coins")
	ErrAlreadyUnlocked     = errors.New("episode already unlocked")
	ErrEpisodeUnavailable  = errors.New("episode unavailable for purchase")
	ErrEpisodePriceChanged = errors.New("episode price changed")
)

type EpisodeUnlockRepository interface {
	IsUnlocked(userID, episodeID uint64) (bool, error)
	ListByUser(userID uint64, page, perPage int) ([]models.EpisodeUnlock, int64, error)
	// Unlock atomically debits the reader, credits the author their royalty,
	// records the unlock, and writes both ledger entries in one transaction.
	Unlock(userID, episodeID, seriesID, authorID uint64, priceCoins int) error
}

type episodeUnlockRepository struct{ db *gorm.DB }

func NewEpisodeUnlockRepository(db *gorm.DB) EpisodeUnlockRepository {
	return &episodeUnlockRepository{db: db}
}

func (r *episodeUnlockRepository) IsUnlocked(userID, episodeID uint64) (bool, error) {
	var count int64
	err := r.db.Model(&models.EpisodeUnlock{}).
		Where("user_id = ? AND episode_id = ?", userID, episodeID).Count(&count).Error
	return count > 0, err
}

func (r *episodeUnlockRepository) ListByUser(userID uint64, page, perPage int) ([]models.EpisodeUnlock, int64, error) {
	var unlocks []models.EpisodeUnlock
	var total int64
	q := r.db.Model(&models.EpisodeUnlock{}).Where("user_id = ?", userID).
		Where("EXISTS (SELECT 1 FROM cnt_episodes AS visible_episode WHERE visible_episode.id = trx_episode_unlocks.episode_id AND visible_episode.deleted_at IS NULL AND visible_episode.status = 'published' AND " + accountstate.EpisodeParentSQL("visible_episode") + ")")
	if err := q.Count(&total).Error; err != nil {
		return nil, 0, err
	}
	offset := (page - 1) * perPage
	// Tiebreaker `id DESC` dibutuhkan: beberapa unlock bisa punya created_at
	// identik (pembelian batch), tanpa itu urutan baris antar halaman bisa
	// berubah dan OFFSET/LIMIT kehilangan/duplikasi data.
	err := q.Preload("Episode").Preload("Episode.Series", func(db *gorm.DB) *gorm.DB {
		return db.Select("id", "title", "slug", "cover_url", "au_type")
	}).Order(ledgerNewestFirstOrder).Offset(offset).Limit(perPage).Find(&unlocks).Error
	return unlocks, total, err
}

func (r *episodeUnlockRepository) Unlock(userID, episodeID, seriesID, authorID uint64, priceCoins int) error {
	return r.db.Transaction(func(tx *gorm.DB) error {
		if userID == 0 || authorID == 0 {
			return ErrEpisodeUnavailable
		}
		// Account erasure/moderation locks the account before its content. Lock
		// both participants first, in a stable unique order, so a purchase cannot
		// deadlock with erasure or rely on a later royalty write to discover that
		// an account became unavailable.
		accountIDs := []uint64{userID}
		if authorID != userID {
			accountIDs = append(accountIDs, authorID)
			if accountIDs[0] > accountIDs[1] {
				accountIDs[0], accountIDs[1] = accountIDs[1], accountIDs[0]
			}
		}
		var activeAccounts []uint64
		if err := tx.Model(&models.User{}).Select("id").Where("id IN ?", accountIDs).
			Where(accountstate.ActiveSQL("usr_users")).Order("id ASC").
			Clauses(clause.Locking{Strength: "UPDATE"}).Find(&activeAccounts).Error; err != nil {
			return err
		}
		if len(activeAccounts) != len(accountIDs) {
			return ErrEpisodeUnavailable
		}
		// Within those account locks, keep the same series -> episode order as
		// editor writes to recheck publication and price before any coin movement.
		lock := clause.Locking{Strength: "SHARE"}
		var series models.Series
		if err := tx.Select("id").Clauses(lock).
			Where("id = ? AND author_id = ? AND status <> ? AND deleted_at IS NULL", seriesID, authorID, "draft").
			Where(accountstate.SeriesAuthorSQL("cnt_series")).
			First(&series).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrEpisodeUnavailable
			}
			return err
		}
		var episode models.Episode
		if err := tx.Select("id", "price_coins").Clauses(lock).
			Where("id = ? AND series_id = ? AND status = ? AND deleted_at IS NULL", episodeID, seriesID, "published").
			Where("(modern_source_type <> 'external_link' OR external_review_status = 'approved')").
			First(&episode).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrEpisodeUnavailable
			}
			return err
		}
		if priceCoins <= 0 || episode.PriceCoins != priceCoins {
			return ErrEpisodePriceChanged
		}

		// 1. Record the unlock first - the unique constraint fails fast on a
		//    double-purchase before any coins move.
		unlock := &models.EpisodeUnlock{UserID: userID, EpisodeID: episodeID, CoinsSpent: priceCoins}
		if err := tx.Create(unlock).Error; err != nil {
			if errors.Is(err, gorm.ErrDuplicatedKey) ||
				strings.Contains(err.Error(), "23505") ||
				strings.Contains(strings.ToLower(err.Error()), "duplicate") ||
				strings.Contains(strings.ToLower(err.Error()), "unique") {
				return ErrAlreadyUnlocked
			}
			return err
		}

		// 2. Debit the reader only if the balance covers the price (atomic guard).
		debit := tx.Model(&models.User{}).
			Where("id = ? AND coins >= ?", userID, priceCoins).
			UpdateColumn("coins", gorm.Expr("coins - ?", priceCoins))
		if debit.Error != nil {
			return debit.Error
		}
		if debit.RowsAffected == 0 {
			return ErrInsufficientCoins
		}

		// 3. Credit the author their royalty share. Persentase dibaca dari
		//    platform settings (fee platform = 100% - royalti).
		authorShare := priceCoins * platformsettings.RoyaltyPercent() / 100
		if authorShare > 0 {
			credited := tx.Model(&models.User{}).Where("id = ?", authorID).Where(accountstate.ActiveSQL("usr_users")).UpdateColumn("coins", gorm.Expr("coins + ?", authorShare))
			if credited.Error != nil {
				return credited.Error
			}
			if credited.RowsAffected != 1 {
				return ErrEpisodeUnavailable
			}
		}

		// 4. Write the ledger entries (reader purchase, author reward).
		readerDesc := "Unlock episode"
		authorDesc := "Episode sale royalty"
		entries := []models.Transaction{
			{UserID: userID, Type: "purchase", Coins: -priceCoins, Description: &readerDesc},
			{UserID: authorID, Type: "reward", Coins: authorShare, Description: &authorDesc},
		}
		return tx.Create(&entries).Error
	})
}
