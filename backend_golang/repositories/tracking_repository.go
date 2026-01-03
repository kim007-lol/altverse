package repositories

import (
	"aureader/backend/models"
	"aureader/backend/pkg/accountstate"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type TrackingRepository interface {
	UpsertReadingHistory(history *models.ReadingHistory) error
	FindReadingHistory(userID, episodeID uint64) (*models.ReadingHistory, error)
	FindReadingHistoriesByUser(userID uint64, page, perPage int) ([]models.ReadingHistory, int64, error)
	// CountReadEpisodes dipakai evaluator badge: yang dibutuhkan hanya jumlah
	// episode yang pernah dibaca, bukan barisnya (FindReadingHistoriesByUser
	// memakai Preload Episode+Series yang tidak pernah dibaca pemanggil itu).
	CountReadEpisodes(userID uint64) (int64, error)
	LogView(log *models.ViewLog) error
}

type trackingRepository struct{ db *gorm.DB }

// readingHistoryListOrder dipakai FindReadingHistoriesByUser (OFFSET/LIMIT).
// Primary key tabel ini (user_id, episode_id) dan user_id sudah dikunci WHERE,
// jadi episode_id adalah tiebreaker unik terakhir.
const readingHistoryListOrder = "last_read_at DESC, episode_id DESC"

func NewTrackingRepository(db *gorm.DB) TrackingRepository {
	return &trackingRepository{db: db}
}

func (r *trackingRepository) UpsertReadingHistory(history *models.ReadingHistory) error {
	return r.db.Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "user_id"}, {Name: "episode_id"}},
		DoUpdates: clause.AssignmentColumns([]string{"last_read_page", "progress_percentage", "last_read_at", "updated_at"}),
	}).Create(history).Error
}

func (r *trackingRepository) FindReadingHistory(userID, episodeID uint64) (*models.ReadingHistory, error) {
	var h models.ReadingHistory
	err := r.db.Where("user_id = ? AND episode_id = ?", userID, episodeID).First(&h).Error
	return &h, err
}

func (r *trackingRepository) FindReadingHistoriesByUser(userID uint64, page, perPage int) ([]models.ReadingHistory, int64, error) {
	if page < 1 {
		page = 1
	}
	if perPage < 1 {
		perPage = 20
	}
	var histories []models.ReadingHistory
	q := r.db.Model(&models.ReadingHistory{}).
		Joins("JOIN cnt_episodes ep ON ep.id = trc_reading_histories.episode_id AND ep.deleted_at IS NULL").
		Joins("JOIN cnt_series s ON s.id = ep.series_id AND s.deleted_at IS NULL").
		Where(accountstate.SeriesAuthorSQL("s")).
		Where("trc_reading_histories.user_id = ? AND s.status <> 'draft' AND (ep.status = 'published' OR s.author_id = ?)", userID, userID)
	offset := (page - 1) * perPage
	err := q.Session(&gorm.Session{}).
		Preload("Episode.Series").
		Order(readingHistoryListOrder).
		Offset(offset).
		Limit(perPage).
		Find(&histories).Error
	if err != nil {
		return nil, 0, err
	}
	if page == 1 && len(histories) < perPage {
		return histories, int64(len(histories)), nil
	}
	var total int64
	if err := q.Session(&gorm.Session{}).Count(&total).Error; err != nil {
		return histories, int64(len(histories)), nil
	}
	return histories, total, nil
}

// CountReadEpisodes hanya menghitung baris. Kunci utama tabel ini (user_id,
// episode_id) sudah menjamin satu baris per episode, jadi COUNT(*) sama dengan
// jumlah episode berbeda yang pernah dibaca tanpa Preload Episode+Series.
func (r *trackingRepository) CountReadEpisodes(userID uint64) (int64, error) {
	var total int64
	err := r.db.Model(&models.ReadingHistory{}).Where("user_id = ?", userID).Count(&total).Error
	return total, err
}

func (r *trackingRepository) LogView(log *models.ViewLog) error {
	return r.db.Create(log).Error
}
