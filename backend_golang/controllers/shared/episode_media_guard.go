package shared

import (
	"context"
	"path"
	"strings"

	"aureader/backend/config"
	"aureader/backend/pkg/accountstate"
	"aureader/backend/services"

	"gorm.io/gorm"
)

type episodeMediaGuard func(context.Context, string, uint64, bool) (bool, error)

// WithEpisodeMediaGuard checks stored page and render references before any
// public proxy response. Direct bucket access is controlled independently.
func (h *ImageProxyController) WithEpisodeMediaGuard(db *gorm.DB, unlocks services.UnlockService) *ImageProxyController {
	h.episodeMediaGuard = func(ctx context.Context, key string, userID uint64, admin bool) (bool, error) {
		type candidate struct {
			EpisodeID                    uint64
			AuthorID                     uint64
			EpisodeStatus, SeriesStatus  string
			PriceCoins                   int
			Preview, Deleted, Restricted bool
		}
		var entries []candidate
		// A deduplicated key can belong to more than one episode. It is visible
		// when an actual reference grants access, including an explicit preview.
		refs := []string{key, "/images/" + key, "/api/images/" + key, "/api/v1/images/" + key, "r2://" + key}
		if config.App != nil && config.App.R2PublicURL != "" {
			refs = append(refs, strings.TrimRight(config.App.R2PublicURL, "/")+"/"+key)
		}
		err := db.WithContext(ctx).Raw(`
			SELECT e.id AS episode_id, s.author_id, e.status AS episode_status,
			       s.status AS series_status, e.price_coins,
		       (e.deleted_at IS NOT NULL OR s.deleted_at IS NOT NULL) AS deleted,
		       NOT (`+accountstate.SeriesAuthorSQL("s")+`) AS restricted,
			       COALESCE(bool_or(ref.preview), false) AS preview
			FROM (
			  SELECT p.episode_id, p.id = (SELECT q.id FROM cnt_pages q
			    WHERE q.episode_id = p.episode_id ORDER BY q.page_number, q.id LIMIT 1)
			    AND EXISTS (SELECT 1 FROM cnt_pages q WHERE q.episode_id = p.episode_id AND q.id <> p.id) AS preview
			  FROM cnt_pages p WHERE p.image_url IN ?
			  UNION ALL
			  SELECT cp.episode_id, false FROM classic_panels cp WHERE cp.render_r2_key = ?
			) ref JOIN cnt_episodes e ON e.id = ref.episode_id JOIN cnt_series s ON s.id = e.series_id
			GROUP BY e.id, s.id`, refs, key).Scan(&entries).Error
		if err != nil {
			return false, err
		}
		if len(entries) == 0 {
			// UploadMedia also stores public inspector photos and Modern app
			// assets under episodes/. A registered active upload is not a page.
			// Page/render references above always take priority over this case.
			var registered int64
			err := db.WithContext(ctx).Table("sys_media_objects").Where("r2_key = ? AND status = 'active'", key).Count(&registered).Error
			return registered > 0, err
		}
		for _, entry := range entries {
			if entry.Deleted {
				continue
			}
			if admin {
				return true, nil
			}
			if entry.Restricted {
				continue
			}
			if userID != 0 && entry.AuthorID == userID {
				return true, nil
			}
			if entry.EpisodeStatus != "published" || entry.SeriesStatus == "draft" {
				continue
			}
			if entry.PriceCoins == 0 || entry.Preview {
				return true, nil
			}
			if userID != 0 && unlocks != nil {
				access, err := unlocks.GetAccess(userID, entry.EpisodeID)
				if err != nil {
					return false, err
				}
				if access.HasAccess() {
					return true, nil
				}
			}
		}
		return false, nil
	}
	return h
}

func needsEpisodeMediaGuard(key string) bool {
	if !strings.HasPrefix(key, "episodes/") && !strings.HasPrefix(key, "classic/") {
		return false
	}
	switch strings.ToLower(path.Ext(key)) {
	case ".mp3", ".wav", ".ogg", ".m4a", ".aac", ".flac", ".opus":
		return false // Existing episode music uses public playback URLs.
	default:
		return true
	}
}
