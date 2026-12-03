package repositories

import (
	"aureader/backend/models"
	"context"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
	"time"
)

// Completion and session CAS share one transaction: cancellation or a stale
// context can never leave a successful-looking session after a failed job.
func (r *AIStudioRepository) CompleteJob(ctx context.Context, job *models.AIJob, sessionRef, stage string, sourceID uint64, sourceHash string, contextGuards []AISourceGuard) error {
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		episode, expected := sourceID, sourceHash
		snap, err := loadAICanvas(tx, job.AuthorID, episode, true)
		if err != nil {
			return err
		}
		if snap.Series.ID != job.SeriesID || snap.Fingerprint() != expected {
			return ErrAIConflict
		}
		if err := checkAISourceGuards(tx, job.AuthorID, job.SeriesID, snap.Episode.EpisodeNumber, contextGuards); err != nil {
			return err
		}
		var current models.AIJob
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND author_id = ? AND status = ?", job.ID, job.AuthorID, "running").First(&current).Error; err != nil {
			return ErrAIConflict
		}
		if current.LeaseUntil == nil || current.LeaseUntil.Before(time.Now()) {
			return ErrAIConflict
		}
		if job.Action != "digest" {
			var memory models.AISeriesMemory
			if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("series_id = ? AND author_id = ? AND revision = ?", job.SeriesID, job.AuthorID, job.MemoryRevision).First(&memory).Error; err != nil {
				return ErrAIConflict
			}
			q := tx.Model(&models.AIEpisodeSession{}).Where("episode_id = ? AND author_id = ? AND revision = ?", job.EpisodeID, job.AuthorID, job.SessionRevision).Updates(map[string]any{"revision": job.SessionRevision + 1, "payload_ref": sessionRef, "stage": stage})
			if q.Error != nil {
				return q.Error
			}
			if q.RowsAffected != 1 {
				return ErrAIConflict
			}
		}
		return tx.Model(&models.AIJob{}).Where("id = ?", job.ID).Updates(map[string]any{"status": "succeeded", "result_ref": job.ResultRef, "input_tokens": job.InputTokens, "output_tokens": job.OutputTokens, "model": job.Model, "provider_request_id": job.ProviderRequestID, "lease_until": nil, "finished_at": time.Now().UTC()}).Error
	})
}
