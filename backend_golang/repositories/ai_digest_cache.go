package repositories

import (
	"aureader/backend/models"
	"context"
	"errors"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

func (r *AIStudioRepository) DigestCache(ctx context.Context, author, series uint64, hash string) (*models.AIJob, error) {
	var out models.AIJob
	err := r.db.WithContext(ctx).Where("author_id = ? AND series_id = ? AND digest_hash = ? AND action = ? AND status = ? AND result_ref <> ?", author, series, hash, "digest", "succeeded", "").Order("created_at DESC, id DESC").First(&out).Error
	return &out, err
}

// ReuseDigest creates a route-local durable result without reserving quota or
// invoking the provider. Encrypted payloads are copied by the service because
// their cryptographic scope includes the route episode, not just the series.
func (r *AIStudioRepository) ReuseDigest(ctx context.Context, job *models.AIJob, cachedID string, sourceID uint64, sourceDBHash string) (*models.AIJob, error) {
	out := *job
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := lockAIOwnedIdentity(tx, job.AuthorID, job.SeriesID, job.EpisodeID); err != nil {
			return err
		}
		source, err := loadAICanvas(tx, job.AuthorID, sourceID, true)
		if err != nil || source.Series.ID != job.SeriesID || source.Fingerprint() != sourceDBHash {
			return ErrAIConflict
		}
		var user models.User
		if err := tx.Select("id").Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND deleted_at IS NULL", job.AuthorID).First(&user).Error; err != nil {
			return err
		}
		err = tx.Where("author_id = ? AND request_id = ?", job.AuthorID, job.RequestID).First(&out).Error
		if err == nil {
			if out.EpisodeID != job.EpisodeID || out.RequestHash != job.RequestHash || out.Action != "digest" {
				return ErrAIConflict
			}
			return nil
		}
		if !errors.Is(err, gorm.ErrRecordNotFound) {
			return err
		}
		var cached models.AIJob
		if err := tx.Select("id").Where("id = ? AND author_id = ? AND series_id = ? AND digest_hash = ? AND action = ? AND status = ?", cachedID, job.AuthorID, job.SeriesID, job.DigestHash, "digest", "succeeded").First(&cached).Error; err != nil {
			return ErrAIConflict
		}
		out = *job
		return tx.Create(&out).Error
	})
	return &out, err
}
