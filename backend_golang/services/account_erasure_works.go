package services

import (
	"net/url"
	"strings"

	"aureader/backend/config"
	"aureader/backend/models"
	"aureader/backend/pkg/media"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// eraseOwnedWorksTx runs after the account lock, inside the erasure transaction.
// Work and episode IDs remain as tombstones for purchases, ledger entries and
// moderation audit. Their documents and media links no longer serve content.
func eraseOwnedWorksTx(tx *gorm.DB, authorID uint64) error {
	if authorID == 0 {
		return gorm.ErrRecordNotFound
	}
	var seriesIDs []uint64
	if err := tx.Model(&models.Series{}).Select("id").Where("author_id = ?", authorID).
		Order("id ASC").Clauses(clause.Locking{Strength: "UPDATE"}).Find(&seriesIDs).Error; err != nil {
		return err
	}
	if len(seriesIDs) == 0 {
		return nil
	}
	var episodeIDs []uint64
	if err := tx.Model(&models.Episode{}).Select("id").Where("series_id IN ?", seriesIDs).
		Order("id ASC").Clauses(clause.Locking{Strength: "UPDATE"}).Find(&episodeIDs).Error; err != nil {
		return err
	}
	legacyPageKeys, err := ownedLegacyPageKeys(tx, episodeIDs)
	if err != nil {
		return err
	}
	// Release only registry references that really belong to the account's
	// stored assets/panels/pages. The existing GC rechecks live references before any
	// physical deletion; shared or untracked objects are never deleted here.
	if err := tx.Exec(`WITH released AS (
		SELECT cp.render_r2_key AS r2_key, COUNT(*) AS refs
		FROM classic_panels cp JOIN cnt_episodes e ON e.id=cp.episode_id
		WHERE e.series_id IN ? AND cp.render_r2_key IS NOT NULL AND cp.render_r2_key <> '' GROUP BY cp.render_r2_key
		UNION ALL SELECT r2_key, COUNT(*) AS refs FROM classic_series_assets
		WHERE series_id IN ? AND r2_key <> '' GROUP BY r2_key
		UNION ALL SELECT r2_key, COUNT(*) AS refs FROM unnest(?::text[]) AS legacy_pages(r2_key) GROUP BY r2_key
	), totals AS (SELECT r2_key, SUM(refs)::int AS refs FROM released GROUP BY r2_key)
	UPDATE sys_media_objects m SET ref_count=GREATEST(m.ref_count-t.refs,0),
		status=CASE WHEN m.ref_count-t.refs <= 0 THEN 'pending_gc' ELSE 'active' END,
		grace_until=CASE WHEN m.ref_count-t.refs <= 0 THEN clock_timestamp()+interval '24 hours' ELSE NULL END,
		updated_at=clock_timestamp()
	FROM totals t WHERE m.r2_key=t.r2_key AND m.status <> 'deleted'`, seriesIDs, seriesIDs, legacyPageKeys).Error; err != nil {
		return err
	}
	if len(episodeIDs) > 0 {
		panelIDs := tx.Model(&models.ClassicPanel{}).Select("id").Where("episode_id IN ?", episodeIDs)
		if err := tx.Model(&models.ClassicRenderJob{}).Where("panel_id IN (?) AND status IN ?", panelIDs, []string{"pending", "queued", "running"}).
			Updates(map[string]any{"status": "cancelled", "last_error": nil}).Error; err != nil {
			return err
		}
		// Preserve stable panel IDs for retained comments and reports, without
		// retaining the erased author's text, cast or image pointers.
		if err := tx.Model(&models.ClassicPanel{}).Where("episode_id IN ?", episodeIDs).
			Updates(map[string]any{"doc_json": gorm.Expr("'{}'::jsonb"), "doc_hash": "", "rendered_doc_hash": "",
				"render_r2_key": nil, "render_checksum": nil, "render_width": 0, "render_height": 0,
				"render_status": models.RenderStatusFailed, "render_error": nil, "cast_refs": gorm.Expr("'{}'::text[]"), "page_id": nil}).Error; err != nil {
			return err
		}
		if err := tx.Where("episode_id IN ?", episodeIDs).Delete(&models.Page{}).Error; err != nil {
			return err
		}
		if err := tx.Model(&models.Episode{}).Where("id IN ?", episodeIDs).
			Updates(map[string]any{"deleted_at": gorm.Expr("COALESCE(deleted_at,clock_timestamp())"),
				"au_script": nil, "modern_draft": nil, "modern_published": nil, "classic_settings": nil,
				"external_url": nil, "external_url_normalized": nil, "external_embeddable": false,
				"external_review_reason": nil, "music_url": nil, "music_title": nil}).Error; err != nil {
			return err
		}
	}
	for _, record := range []any{&models.ClassicSeriesAsset{}, &models.ClassicCharacter{}} {
		if err := tx.Where("series_id IN ?", seriesIDs).Delete(record).Error; err != nil {
			return err
		}
	}
	if err := tx.Table("cnt_series_genres").Where("series_id IN ?", seriesIDs).Delete(nil).Error; err != nil {
		return err
	}
	return tx.Model(&models.Series{}).Where("id IN ? AND author_id = ?", seriesIDs, authorID).
		Updates(map[string]any{"deleted_at": gorm.Expr("COALESCE(deleted_at,clock_timestamp())"),
			"synopsis": nil, "source_url": nil, "cover_url": nil, "banner_url": nil,
			"phone_config": nil, "classic_templates": nil, "characters": nil, "au_published_slug": nil}).Error
}

// Reader pages backed by a render panel are projections of the same upload,
// not extra registry references. Page-only legacy uploads still own a reference.
func ownedLegacyPageKeys(tx *gorm.DB, episodeIDs []uint64) (models.ClassicStringArray, error) {
	keys := models.ClassicStringArray{}
	if len(episodeIDs) == 0 {
		return keys, nil
	}
	type mediaRef struct {
		EpisodeID uint64
		Key       string
	}
	var panels, pages []mediaRef
	if err := tx.Table("classic_panels").Select("episode_id, render_r2_key AS key").
		Where("episode_id IN ? AND render_r2_key IS NOT NULL AND render_r2_key <> ''", episodeIDs).Find(&panels).Error; err != nil {
		return nil, err
	}
	panelRefs := make(map[mediaRef]bool, len(panels))
	for _, panel := range panels {
		panelRefs[panel] = true
	}
	if err := tx.Table("cnt_pages").Select("episode_id, image_url AS key").Where("episode_id IN ?", episodeIDs).Find(&pages).Error; err != nil {
		return nil, err
	}
	for _, page := range pages {
		page.Key = ownedPageMediaKey(page.Key)
		if page.Key != "" && !panelRefs[page] {
			keys = append(keys, page.Key)
		}
	}
	return keys, nil
}

// Absolute URLs identify our storage only at configured origins/base paths.
// An arbitrary external URL must never become a local object deletion request.
func ownedPageMediaKey(raw string) string {
	if strings.HasPrefix(raw, "r2://") {
		key := strings.TrimPrefix(raw, "r2://")
		if media.IsSafeMediaKey(key) {
			return key
		}
		return ""
	}
	if media.IsSafeMediaKey(raw) {
		return raw
	}
	u, err := url.Parse(raw)
	if err != nil || u.User != nil || u.Fragment != "" {
		return ""
	}
	proxyPath := u.Path
	if u.IsAbs() || u.Host != "" {
		if config.App == nil || (u.Scheme != "https" && u.Scheme != "http") || u.Host == "" {
			return ""
		}
		proxyPath = ""
		for _, storage := range []struct {
			base string
			r2   bool
		}{{config.App.R2PublicURL, true}, {config.App.AppURL, false}} {
			base, err := url.Parse(storage.base)
			if err != nil || base.Host == "" || base.User != nil || !strings.EqualFold(u.Scheme, base.Scheme) || !strings.EqualFold(u.Host, base.Host) {
				continue
			}
			prefix := strings.TrimRight(base.Path, "/") + "/"
			key, matches := strings.CutPrefix(u.Path, prefix)
			if !matches {
				continue
			}
			if storage.r2 && media.IsSafeMediaKey(key) {
				return key
			}
			if !storage.r2 {
				proxyPath = "/" + key
			}
		}
	}
	for _, prefix := range []string{"/images/", "/api/images/", "/api/v1/images/"} {
		if key, ok := strings.CutPrefix(proxyPath, prefix); ok && media.IsSafeMediaKey(key) {
			return key
		}
	}
	return ""
}
