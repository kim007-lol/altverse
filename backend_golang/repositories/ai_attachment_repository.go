package repositories

import (
	"aureader/backend/models"
	"context"
	"errors"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
	"time"
)

var ErrAIAttachmentExpired = errors.New("AI attachment expired")

// Reserve an opaque attachment slot before the object is written. The owned
// user row serializes limits across processes, including concurrent uploads.
func (r *AIStudioRepository) ReserveAttachment(ctx context.Context, a *models.AIAttachment) error {
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := lockAIOwnedIdentity(tx, a.AuthorID, a.SeriesID, a.EpisodeID); err != nil {
			return err
		}
		var user models.User
		if err := tx.Select("id").Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND deleted_at IS NULL", a.AuthorID).First(&user).Error; err != nil {
			return err
		}
		if a.RequestID != "" {
			var existing models.AIAttachment
			err := tx.Where("author_id = ? AND request_id = ?", a.AuthorID, a.RequestID).First(&existing).Error
			if err == nil {
				if existing.SeriesID != a.SeriesID || existing.EpisodeID != a.EpisodeID || existing.ContentHash != a.ContentHash {
					return ErrAIConflict
				}
				if !existing.ExpiresAt.After(time.Now()) {
					return ErrAIAttachmentExpired
				}
				*a = existing
				return nil
			}
			if !errors.Is(err, gorm.ErrRecordNotFound) {
				return err
			}
		}
		var total, episode int64
		if err := tx.Model(&models.AIAttachment{}).Where("author_id = ? AND expires_at > ?", a.AuthorID, time.Now().UTC()).Count(&total).Error; err != nil {
			return err
		}
		if err := tx.Model(&models.AIAttachment{}).Where("author_id = ? AND episode_id = ? AND expires_at > ?", a.AuthorID, a.EpisodeID, time.Now().UTC()).Count(&episode).Error; err != nil {
			return err
		}
		if total >= 20 || episode >= 5 {
			return ErrAIQuota
		}
		return tx.Create(a).Error
	})
}
func (r *AIStudioRepository) AttachPrivateImage(ctx context.Context, a *models.AIAttachment) error {
	q := r.db.WithContext(ctx).Model(&models.AIAttachment{}).Where("id = ? AND author_id = ? AND series_id = ? AND payload_ref = ? AND expires_at > ?", a.ID, a.AuthorID, a.SeriesID, "", time.Now().UTC()).Update("payload_ref", a.PayloadRef)
	if q.Error != nil {
		return q.Error
	}
	if q.RowsAffected != 1 {
		return ErrAIConflict
	}
	return nil
}
func (r *AIStudioRepository) DiscardAttachment(ctx context.Context, id string, author uint64) error {
	return r.db.WithContext(ctx).Where("id = ? AND author_id = ?", id, author).Delete(&models.AIAttachment{}).Error
}
