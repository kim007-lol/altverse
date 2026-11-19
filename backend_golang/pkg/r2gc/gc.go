package r2gc

import (
	"context"
	"log"
	"strings"
	"time"

	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

// ObjectDeleter abstracts S3/R2 object removal so GC logic is unit-testable.
type ObjectDeleter interface {
	Delete(ctx context.Context, key string) error
}

// ActiveRefChecker performs a safety-net cross-table verification before any
// pending_gc object is permanently deleted from R2.
type ActiveRefChecker interface {
	IsKeyStillReferenced(ctx context.Context, r2Key string) (bool, error)
}

// ExpiredEpisodeSweeper unlinks media from soft-deleted episodes past retention
// and transitions their media objects into pending_gc.
type ExpiredEpisodeSweeper interface {
	SweepExpiredDeletedEpisodes(ctx context.Context, cutoff time.Time, grace time.Duration) (int, error)
}

// Stats summarizes the outcome of a single R2 garbage collection pass.
type Stats struct {
	Scanned     int
	Deleted     int
	Reactivated int
	SweptKeys   int
	Failed      int
	BytesFreed  int64
}

// GormInspector implements both ActiveRefChecker and ExpiredEpisodeSweeper against PostgreSQL.
type GormInspector struct {
	db   *gorm.DB
	repo repositories.MediaObjectRepository
}

// NewGormInspector constructs a PostgreSQL inspector for R2 GC safety checks and sweeps.
func NewGormInspector(db *gorm.DB, repo repositories.MediaObjectRepository) *GormInspector {
	if db == nil {
		return nil
	}
	return &GormInspector{db: db, repo: repo}
}

// IsKeyStillReferenced checks all active tables holding R2 object keys so a
// skewed ref_count can never cause premature deletion of a live image or audio.
func extractAuDocKey(raw string) string {
	if key, ok := r2.ExtractR2Key(raw); ok {
		return key
	}
	return ""
}

func jsonPointerLikePattern(key string) string {
	return `%"r2_key":"` + strings.TrimSpace(key) + `"%`
}

func (g *GormInspector) IsKeyStillReferenced(ctx context.Context, r2Key string) (bool, error) {
	if g == nil || g.db == nil || strings.TrimSpace(r2Key) == "" {
		return false, nil
	}
	key := strings.TrimSpace(r2Key)
	if strings.HasPrefix(key, "proofs/") {
		// Proofs are private evidence. Keep references from every transaction
		// status, including approved/rejected orders, and tolerate legacy URL
		// host changes while comparing the exact escaped object-key suffix.
		pattern := "%/" + strings.NewReplacer(`\`, `\\`, `%`, `\%`, `_`, `\_`).Replace(key)
		var count int64
		err := g.db.WithContext(ctx).Table("trx_top_ups").Where("payment_url = ? OR payment_url = ? OR payment_url LIKE ? ESCAPE '\\'", key, "r2://"+key, pattern).Count(&count).Error
		return count > 0, err
	}
	r2Prefixed := "r2://" + key
	jsonPat := jsonPointerLikePattern(key)
	var exists bool
	err := g.db.WithContext(ctx).Raw(`
		SELECT (
			EXISTS (
				SELECT 1 FROM cnt_pages p
				JOIN cnt_episodes e ON e.id = p.episode_id
				WHERE e.deleted_at IS NULL AND p.image_url = ?
			) OR EXISTS (
				SELECT 1 FROM classic_panels cp
				JOIN cnt_episodes e ON e.id = cp.episode_id
				WHERE e.deleted_at IS NULL AND cp.render_r2_key = ?
			) OR EXISTS (
				SELECT 1 FROM classic_characters c
				JOIN cnt_series s ON s.id = c.series_id
				WHERE s.deleted_at IS NULL AND c.avatar_r2_key = ?
			) OR EXISTS (
				SELECT 1 FROM classic_series_assets a
				JOIN cnt_series s ON s.id = a.series_id
				WHERE s.deleted_at IS NULL AND a.r2_key = ?
			) OR EXISTS (
				SELECT 1 FROM cnt_series s
				WHERE s.deleted_at IS NULL AND (
					s.cover_url = ? OR s.banner_url = ? OR
					s.phone_config = ? OR s.phone_config = ? OR s.phone_config LIKE ? OR
					s.characters = ? OR s.characters = ? OR s.characters LIKE ?
				)
			) OR EXISTS (
				SELECT 1 FROM cnt_episodes e
				WHERE e.deleted_at IS NULL AND (
					e.music_url = ? OR
					e.au_script = ? OR e.au_script = ? OR e.au_script LIKE ?
				)
			) OR EXISTS (
				SELECT 1 FROM usr_users u
				WHERE u.deleted_at IS NULL AND (u.avatar_url = ? OR u.banner_url = ?)
			) OR EXISTS (
				SELECT 1 FROM usr_role_profiles rp
				WHERE rp.avatar_url = ? OR rp.banner_url = ?
			)
		)
	`,
		key, key, key, key,
		key, key, key, r2Prefixed, jsonPat, key, r2Prefixed, jsonPat,
		key, key, r2Prefixed, jsonPat,
		key, key, key, key,
	).Scan(&exists).Error
	return exists, err
}

// SweepExpiredDeletedEpisodes clears media references on soft-deleted episodes
// older than cutoff (e.g., 7 days) once and releases their media ref_counts.
func (g *GormInspector) SweepExpiredDeletedEpisodes(ctx context.Context, cutoff time.Time, grace time.Duration) (int, error) {
	if g == nil || g.db == nil {
		return 0, nil
	}
	var epIDs []uint64
	if err := g.db.WithContext(ctx).
		Table("cnt_episodes").
		Select("id").
		Where("deleted_at IS NOT NULL AND deleted_at < ?", cutoff.UTC()).
		Order("id ASC").
		Limit(200).
		Scan(&epIDs).Error; err != nil {
		return 0, err
	}
	if len(epIDs) == 0 {
		return 0, nil
	}

	var releaseKeys []string
	err := g.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var pageKeys []string
		if e := tx.Table("cnt_pages").
			Where("episode_id IN ? AND image_url <> ''", epIDs).
			Pluck("image_url", &pageKeys).Error; e != nil {
			return e
		}
		var panelKeys []string
		if e := tx.Table("classic_panels").
			Where("episode_id IN ? AND render_r2_key IS NOT NULL AND render_r2_key <> ''", epIDs).
			Pluck("render_r2_key", &panelKeys).Error; e != nil {
			return e
		}
		var epMedia []struct {
			MusicURL *string `gorm:"column:music_url"`
			AuScript *string `gorm:"column:au_script"`
		}
		if e := tx.Table("cnt_episodes").
			Select("music_url, au_script").
			Where("id IN ? AND (music_url IS NOT NULL OR au_script IS NOT NULL)", epIDs).
			Scan(&epMedia).Error; e != nil {
			return e
		}

		releaseKeys = append(releaseKeys, pageKeys...)
		releaseKeys = append(releaseKeys, panelKeys...)
		for _, em := range epMedia {
			if em.MusicURL != nil && strings.TrimSpace(*em.MusicURL) != "" {
				releaseKeys = append(releaseKeys, strings.TrimSpace(*em.MusicURL))
			}
			if em.AuScript != nil {
				if key := extractAuDocKey(*em.AuScript); key != "" {
					releaseKeys = append(releaseKeys, key)
				}
			}
		}
		if len(releaseKeys) == 0 {
			return nil
		}

		if e := tx.Table("classic_panels").
			Where("episode_id IN ?", epIDs).
			Updates(map[string]interface{}{
				"page_id":       nil,
				"render_r2_key": nil,
			}).Error; e != nil {
			return e
		}
		if e := tx.Table("cnt_pages").Where("episode_id IN ?", epIDs).Delete(nil).Error; e != nil {
			return e
		}
		return tx.Table("cnt_episodes").
			Where("id IN ?", epIDs).
			Updates(map[string]interface{}{
				"music_url": nil,
				"au_script": nil,
			}).Error
	})
	if err != nil {
		return 0, err
	}

	if g.repo != nil {
		for _, key := range releaseKeys {
			clean := strings.TrimSpace(key)
			if clean == "" {
				continue
			}
			_, _, _ = g.repo.ReleaseRef(ctx, clean, grace)
		}
	}
	return len(releaseKeys), nil
}

// RunGCPass deletes due pending_gc objects after verifying zero active DB
// references and tracks reclaimed storage bytes.
func RunGCPass(
	ctx context.Context,
	repo repositories.MediaObjectRepository,
	deleter ObjectDeleter,
	checker ActiveRefChecker,
	sweeper ExpiredEpisodeSweeper,
	before time.Time,
	batchSize int,
	dryRun bool,
) (Stats, error) {
	var stats Stats
	if sweeper != nil && !dryRun {
		swept, sErr := sweeper.SweepExpiredDeletedEpisodes(ctx, before.Add(-7*24*time.Hour), 24*time.Hour)
		if sErr != nil {
			log.Printf("[r2gc] expired episode sweep warning: %v", sErr)
		} else {
			stats.SweptKeys = swept
		}
	}

	items, err := repo.ListDueGC(ctx, before, batchSize)
	if err != nil {
		return stats, err
	}
	stats.Scanned = len(items)
	for _, item := range items {
		if checker != nil {
			stillUsed, checkErr := checker.IsKeyStillReferenced(ctx, item.R2Key)
			if checkErr != nil {
				stats.Failed++
				log.Printf("[r2gc] ref check failed key=%s err=%v", item.R2Key, checkErr)
				continue
			}
			if stillUsed {
				if !dryRun {
					if incErr := repo.IncrementRefByKey(ctx, item.R2Key); incErr != nil {
						stats.Failed++
						log.Printf("[r2gc] reactivate failed key=%s err=%v", item.R2Key, incErr)
						continue
					}
					stats.Reactivated++
				}
				continue
			}
		}

		if dryRun {
			continue
		}
		if err := deleter.Delete(ctx, item.R2Key); err != nil {
			stats.Failed++
			log.Printf("[r2gc] delete failed key=%s err=%v", item.R2Key, err)
			continue
		}
		if err := repo.MarkDeleted(ctx, item.R2Key); err != nil {
			stats.Failed++
			log.Printf("[r2gc] mark deleted failed key=%s err=%v", item.R2Key, err)
			continue
		}
		stats.Deleted++
		if item.ByteSize > 0 {
			stats.BytesFreed += item.ByteSize
		}
	}
	return stats, nil
}
