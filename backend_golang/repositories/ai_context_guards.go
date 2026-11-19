package repositories

import (
	"aureader/backend/models"
	"gorm.io/gorm"
)

type AISourceGuard struct {
	EpisodeID           uint64 `json:"episode_id"`
	DatabaseFingerprint string `json:"database_fingerprint"`
}

func checkAISourceGuards(tx *gorm.DB, author, series uint64, number float64, guards []AISourceGuard) error {
	if guards == nil {
		return nil
	}
	var ids []uint64
	if err := tx.Model(&models.Episode{}).Where("series_id = ? AND episode_number < ? AND deleted_at IS NULL", series, number).Order("episode_number ASC, id ASC").Limit(501).Pluck("id", &ids).Error; err != nil {
		return err
	}
	if len(ids) != len(guards) {
		return ErrAIConflict
	}
	for i, id := range ids {
		if id != guards[i].EpisodeID {
			return ErrAIConflict
		}
	}
	for _, guard := range guards {
		snap, err := loadAICanvas(tx, author, guard.EpisodeID, true)
		if err != nil {
			return err
		}
		if snap.Series.ID != series || snap.Fingerprint() != guard.DatabaseFingerprint {
			return ErrAIConflict
		}
	}
	return nil
}
