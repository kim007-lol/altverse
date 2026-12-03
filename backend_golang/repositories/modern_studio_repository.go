package repositories

import (
	"aureader/backend/models"
	"errors"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
	"time"
)

var ErrModernRevisionConflict = errors.New("modern studio revision conflict")
var ErrModernEpisodeQuota = errors.New("modern episode quota exceeded")

// ModernEpisodeRepository atomically swaps document pointers with optimistic
// concurrency. All large data stays in object storage.
type ModernEpisodeRepository interface {
	SaveModernDraft(id, seriesID, authorID uint64, expected int64, draft string, legacyPublished *string) error
	PublishModernDraft(id, seriesID, authorID uint64, expected int64) error
}

func (r *episodeRepository) modernLocked(tx *gorm.DB, id, seriesID, authorID uint64) (*models.Episode, error) {
	var owner models.Series
	if err := tx.Select("id").Where("id = ? AND author_id = ? AND deleted_at IS NULL", seriesID, authorID).Clauses(clause.Locking{Strength: "UPDATE"}).First(&owner).Error; err != nil {
		return nil, err
	}
	var ep models.Episode
	if err := tx.Where("id = ? AND series_id = ? AND deleted_at IS NULL", id, seriesID).Clauses(clause.Locking{Strength: "UPDATE"}).First(&ep).Error; err != nil {
		return nil, err
	}
	// Service preflight can race a mode switch while storage is being read or
	// written. Recheck the locked row before any native pointer is committed.
	if ep.IsExternalLink() {
		return nil, ErrModernRevisionConflict
	}
	return &ep, nil
}
func (r *episodeRepository) SaveModernDraft(id, seriesID, authorID uint64, expected int64, draft string, legacyPublished *string) error {
	return r.db.Transaction(func(tx *gorm.DB) error {
		ep, err := r.modernLocked(tx, id, seriesID, authorID)
		if err != nil {
			return err
		}
		if ep.ModernRevision != expected {
			return ErrModernRevisionConflict
		}
		fields := map[string]any{"modern_draft": draft, "modern_revision": expected + 1, "au_schema_version": 2}
		if ep.ModernPublished == nil && legacyPublished != nil {
			fields["modern_published"] = *legacyPublished
			fields["modern_published_revision"] = int64(0)
		}
		return tx.Model(&models.Episode{}).Where("id = ?", id).Updates(fields).Error
	})
}
func (r *episodeRepository) PublishModernDraft(id, seriesID, authorID uint64, expected int64) error {
	return r.db.Transaction(func(tx *gorm.DB) error {
		ep, err := r.modernLocked(tx, id, seriesID, authorID)
		if err != nil {
			return err
		}
		if ep.ModernRevision != expected || ep.ModernDraft == nil {
			return ErrModernRevisionConflict
		}
		fields := map[string]any{"modern_published": *ep.ModernDraft, "modern_published_revision": ep.ModernRevision, "status": "published"}
		if ep.PublishedAt == nil {
			fields["published_at"] = time.Now()
		}
		return tx.Model(&models.Episode{}).Where("id = ?", id).Updates(fields).Error
	})
}

// ModernCloneRepository inserts a complete clone under the same series lock
// used by numbered episode creation, so free quota and numbering are atomic.
type ModernCloneRepository interface {
	CreateModernClone(*models.Episode, uint64, uint64, int64, bool) error
}

// ModernEpisodeCreateRepository enforces the Free episode cap in the same
// transaction that creates the episode. The service may perform an earlier
// preflight for a fast error, but this locked write is the authoritative guard.
type ModernEpisodeCreateRepository interface {
	CreateModernEpisodeWithQuota(*models.Episode, *float64, bool) error
}

func (r *episodeRepository) CreateModernEpisodeWithQuota(ep *models.Episode, number *float64, free bool) error {
	return episodeWriteError(r.db.Transaction(func(tx *gorm.DB) error {
		if err := lockEpisodeSeries(tx, ep.SeriesID); err != nil {
			return err
		}
		if free {
			var count int64
			if err := tx.Model(&models.Episode{}).
				Where("series_id = ? AND deleted_at IS NULL", ep.SeriesID).
				Count(&count).Error; err != nil {
				return err
			}
			if count >= 3 {
				return ErrModernEpisodeQuota
			}
		}
		if number == nil {
			var maximum float64
			// Keep deleted episode numbers reserved, matching CreateWithNumber.
			if err := tx.Model(&models.Episode{}).
				Select("COALESCE(MAX(episode_number), 0)").
				Where("series_id = ?", ep.SeriesID).
				Scan(&maximum).Error; err != nil {
				return err
			}
			ep.EpisodeNumber = maximum + 1
		} else {
			ep.EpisodeNumber = *number
		}
		if err := tx.Omit(clause.Associations).Create(ep).Error; err != nil {
			return err
		}
		if len(ep.Pages) > 0 {
			for i := range ep.Pages {
				ep.Pages[i].EpisodeID = ep.ID
			}
			return tx.Create(&ep.Pages).Error
		}
		return nil
	}))
}

func (r *episodeRepository) CreateModernClone(ep *models.Episode, authorID, sourceID uint64, sourceRevision int64, free bool) error {
	return episodeWriteError(r.db.Transaction(func(tx *gorm.DB) error {
		source, err := r.modernLocked(tx, sourceID, ep.SeriesID, authorID)
		if err != nil {
			return err
		}
		if source.ModernRevision != sourceRevision {
			return ErrModernRevisionConflict
		}
		if free {
			var count int64
			if err := tx.Model(&models.Episode{}).Where("series_id = ? AND deleted_at IS NULL", ep.SeriesID).Count(&count).Error; err != nil {
				return err
			}
			if count >= 3 {
				return ErrModernEpisodeQuota
			}
		}
		var maximum float64
		if err := tx.Model(&models.Episode{}).Select("COALESCE(MAX(episode_number), 0)").Where("series_id = ?", ep.SeriesID).Scan(&maximum).Error; err != nil {
			return err
		}
		ep.EpisodeNumber = maximum + 1
		return tx.Omit(clause.Associations).Create(ep).Error
	}))
}
