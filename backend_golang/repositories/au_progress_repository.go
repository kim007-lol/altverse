package repositories

import (
	"errors"
	"time"

	"aureader/backend/models"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

var ErrAUProgressRevision = errors.New("reading progress belongs to a different published revision")

// SaveAUProgress rechecks publication under the editor's lock order before a
// restricted upsert. Concurrent first saves cannot create duplicate history,
// and an old reader cannot replace progress for a newer published document.
func SaveAUProgress(db *gorm.DB, row *models.ReadingHistory, seriesID uint64, mode string, revision int64, allowDraft bool) error {
	return db.Transaction(func(tx *gorm.DB) error {
		lock := clause.Locking{Strength: "SHARE"}
		var series models.Series
		q := tx.Select("id").Clauses(lock).Where("id = ? AND deleted_at IS NULL", seriesID)
		if !allowDraft {
			q = q.Where("status <> ?", "draft")
		}
		if err := q.First(&series).Error; err != nil {
			return err
		}
		var episode models.Episode
		q = tx.Select("id", "modern_published", "modern_published_revision").
			Clauses(lock).Where("id = ? AND series_id = ? AND deleted_at IS NULL", row.EpisodeID, seriesID)
		if !allowDraft {
			q = q.Where("status = ?", "published")
		}
		if err := q.First(&episode).Error; err != nil {
			return err
		}
		if episode.ModernPublished != nil && (mode != "modern" || revision != episode.ModernPublishedRevision) {
			return ErrAUProgressRevision
		}
		row.LastReadAt = time.Now()
		columns := []string{"au_state", "last_read_page", "last_read_at", "updated_at"}
		if row.ProgressPercentage > 0 {
			columns = append(columns, "progress_percentage")
		}
		return tx.Clauses(clause.OnConflict{
			Columns:   []clause.Column{{Name: "user_id"}, {Name: "episode_id"}},
			DoUpdates: clause.AssignmentColumns(columns),
		}).Create(row).Error
	})
}
