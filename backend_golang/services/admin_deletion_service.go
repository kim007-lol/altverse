package services

import (
	"context"
	"encoding/json"
	"errors"
	"sort"
	"strings"
	"time"

	"aureader/backend/config"
	"aureader/backend/errorhandler"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/r2"
	"aureader/backend/pkg/r2gc"
	"aureader/backend/repositories"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// AdminDeleteResult reports counts from a completed admin hard-deletion.
type AdminDeleteResult struct {
	TargetID            uint64   `json:"target_id"`
	DeletedSeriesIDs    []uint64 `json:"deleted_series_ids,omitempty"`
	DeletedEpisodeCount int64    `json:"deleted_episode_count,omitempty"`
	ReleasedMediaKeys   int      `json:"released_media_keys"`
	DeletedR2Objects    int      `json:"deleted_r2_objects"`
}

// AdminDeleteOptions configures optional storage cleanup and cache invalidation hooks.
type AdminDeleteOptions struct {
	Storage              *r2.Client
	InvalidateMasterlist func(seriesID uint64)
}

// ParseAdminDeleteConfirmation requires an explicit HAPUS or DELETE keyword.
func ParseAdminDeleteConfirmation(confirmation string) bool {
	switch strings.ToUpper(strings.TrimSpace(confirmation)) {
	case "HAPUS", "DELETE":
		return true
	default:
		return false
	}
}

type adminMediaCollector struct {
	r2Keys        map[string]bool
	auDocRefs     map[string]bool
	aiPrivateRefs map[string]bool
	proofKeys     map[string]bool
}

func newAdminMediaCollector() *adminMediaCollector {
	return &adminMediaCollector{
		r2Keys:        make(map[string]bool),
		auDocRefs:     make(map[string]bool),
		aiPrivateRefs: make(map[string]bool),
		proofKeys:     make(map[string]bool),
	}
}

func (c *adminMediaCollector) addValues(vals []string, isAI bool) {
	for _, key := range extractMediaRefsFromInputs(vals, isAI) {
		if key == "" {
			continue
		}
		if isAI || strings.HasPrefix(key, "ai-private/") {
			c.aiPrivateRefs[key] = true
			continue
		}
		if strings.HasPrefix(key, "proofs/") {
			c.proofKeys[key] = true
			continue
		}
		c.r2Keys[key] = true
	}
}

func (c *adminMediaCollector) addAuDoc(raw *string) {
	if raw == nil || strings.TrimSpace(*raw) == "" {
		return
	}
	trimmed := strings.TrimSpace(*raw)
	if r2.IsR2Ref(trimmed) {
		c.auDocRefs[trimmed] = true
	}
	c.addValues([]string{trimmed}, false)
}

func (c *adminMediaCollector) addProof(raw *string) {
	if raw == nil || strings.TrimSpace(*raw) == "" {
		return
	}
	trimmed := strings.TrimSpace(*raw)
	if key := ownedProofMediaKey(trimmed); key != "" {
		c.proofKeys[key] = true
		return
	}
	c.addValues([]string{trimmed}, false)
}

func ownedProofMediaKey(raw string) string {
	trimmed := strings.TrimPrefix(strings.TrimSpace(raw), "r2://")
	trimmed = strings.TrimLeft(trimmed, "/")
	if strings.HasPrefix(trimmed, "proofs/") && isSafeRelativeKey(trimmed) {
		return trimmed
	}
	return ""
}

func isSafeRelativeKey(key string) bool {
	if key == "" || len(key) > 512 || strings.HasPrefix(key, "/") {
		return false
	}
	if strings.Contains(key, "..") || strings.ContainsAny(key, "\\?#\x00\r\n") {
		return false
	}
	for _, r := range key {
		if r < 0x20 || r == 0x7f || r == ' ' || r == '\t' {
			return false
		}
	}
	return true
}

func isOwnedStorageKey(key string) bool {
	if media.IsSafeMediaKey(key) {
		return true
	}
	if strings.HasPrefix(key, "au-modern/") && isSafeRelativeKey(key) {
		return true
	}
	return false
}

func extractStorageKey(raw string, storage *r2.Client) string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return ""
	}
	if storage != nil {
		if key, ok := storage.KeyFromRef(trimmed); ok && isSafeRelativeKey(key) {
			return key
		}
		if pub := strings.TrimSuffix(storage.PublicURL(""), "/"); pub != "" && strings.HasPrefix(trimmed, pub+"/") {
			candidate := strings.TrimPrefix(trimmed, pub+"/")
			if isOwnedStorageKey(candidate) {
				return candidate
			}
		}
	}
	if key, ok := r2.ExtractR2Key(trimmed); ok && isSafeRelativeKey(key) {
		return key
	}
	if key := ownedPageMediaKey(trimmed); key != "" {
		return key
	}
	if config.App != nil && config.App.R2PublicURL != "" {
		pub := strings.TrimSuffix(strings.TrimSpace(config.App.R2PublicURL), "/")
		if strings.HasPrefix(trimmed, pub+"/") {
			candidate := strings.TrimPrefix(trimmed, pub+"/")
			if isOwnedStorageKey(candidate) {
				return candidate
			}
		}
	}
	return ""
}

func extractMediaRefsFromInputs(vals []string, isAI bool) []string {
	seen := make(map[string]bool)
	var out []string
	record := func(key string) {
		if key != "" && !seen[key] {
			seen[key] = true
			out = append(out, key)
		}
	}
	for _, raw := range vals {
		trimmed := strings.TrimSpace(raw)
		if trimmed == "" {
			continue
		}
		if isAI {
			if strings.HasPrefix(trimmed, "ai-private/") && isSafeRelativeKey(trimmed) {
				record(trimmed)
			}
			continue
		}
		if k := extractStorageKey(trimmed, nil); k != "" {
			record(k)
		}
		if strings.HasPrefix(trimmed, "{") || strings.HasPrefix(trimmed, "[") {
			var doc any
			if json.Unmarshal([]byte(trimmed), &doc) == nil {
				walkJSONStrings(doc, 0, func(s string) {
					if k := extractStorageKey(s, nil); k != "" {
						record(k)
					}
				})
			}
		}
	}
	sort.Strings(out)
	return out
}

func walkJSONStrings(v any, depth int, fn func(string)) {
	if depth > 16 || v == nil {
		return
	}
	switch x := v.(type) {
	case string:
		fn(x)
	case []any:
		for _, item := range x {
			walkJSONStrings(item, depth+1, fn)
		}
	case map[string]any:
		for _, item := range x {
			walkJSONStrings(item, depth+1, fn)
		}
	}
}

// AdminDeleteUser permanently removes a non-admin user, all owned works, and user-scoped data.
func AdminDeleteUser(ctx context.Context, db *gorm.DB, actorID, targetUserID uint64, confirmation string, opts AdminDeleteOptions) (*AdminDeleteResult, error) {
	if targetUserID == 0 {
		return nil, errorhandler.NewValidation("ID akun tidak valid.")
	}
	if actorID != 0 && actorID == targetUserID {
		return nil, errorhandler.NewValidation("tidak bisa menghapus akun sendiri")
	}
	if !ParseAdminDeleteConfirmation(confirmation) {
		return nil, errorhandler.NewValidation("Ketik HAPUS atau DELETE untuk mengonfirmasi penghapusan permanen.")
	}
	if db == nil {
		return nil, errorhandler.NewServiceUnavailable("Layanan basis data tidak tersedia.")
	}

	collector := newAdminMediaCollector()
	res := &AdminDeleteResult{TargetID: targetUserID}

	err := db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var user struct {
			ID        uint64  `gorm:"column:id"`
			Role      string  `gorm:"column:role"`
			AvatarURL *string `gorm:"column:avatar_url"`
			BannerURL *string `gorm:"column:banner_url"`
		}
		if err := tx.Table("usr_users").
			Select("id, role, avatar_url, banner_url").
			Where("id = ?", targetUserID).
			Clauses(clause.Locking{Strength: "UPDATE"}).
			Take(&user).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return errorhandler.NewNotFound("user not found")
			}
			return err
		}
		if user.Role == models.RoleAdmin {
			return errorhandler.NewForbidden("Akun administrator tidak dapat dihapus.")
		}
		if err := RevokeAccountSessions(tx, targetUserID, true); err != nil {
			return err
		}

		if user.AvatarURL != nil {
			collector.addValues([]string{*user.AvatarURL}, false)
		}
		if user.BannerURL != nil {
			collector.addValues([]string{*user.BannerURL}, false)
		}

		var profileMedia []struct {
			AvatarURL *string `gorm:"column:avatar_url"`
			BannerURL *string `gorm:"column:banner_url"`
		}
		if err := tx.Table("usr_role_profiles").Select("avatar_url, banner_url").Where("user_id = ?", targetUserID).Scan(&profileMedia).Error; err != nil {
			return err
		}
		for _, pm := range profileMedia {
			if pm.AvatarURL != nil {
				collector.addValues([]string{*pm.AvatarURL}, false)
			}
			if pm.BannerURL != nil {
				collector.addValues([]string{*pm.BannerURL}, false)
			}
		}

		var proofURLs []*string
		if err := tx.Table("trx_top_ups").Select("payment_url").Where("user_id = ? AND payment_url IS NOT NULL", targetUserID).Pluck("payment_url", &proofURLs).Error; err != nil {
			return err
		}
		for _, pu := range proofURLs {
			collector.addProof(pu)
		}

		if err := collectAIMediaRefsTx(tx, "author_id = ?", targetUserID, collector, true); err != nil {
			return err
		}

		var seriesIDs []uint64
		if err := tx.Table("cnt_series").Select("id").Where("author_id = ?", targetUserID).
			Order("id ASC").Clauses(clause.Locking{Strength: "UPDATE"}).Pluck("id", &seriesIDs).Error; err != nil {
			return err
		}
		res.DeletedSeriesIDs = seriesIDs
		if len(seriesIDs) > 0 {
			epCount, err := deleteSeriesSubtreeTx(tx, seriesIDs, collector)
			if err != nil {
				return err
			}
			res.DeletedEpisodeCount = epCount
		}

		if err := deleteUserOwnedRowsTx(tx, targetUserID); err != nil {
			return err
		}
		del := tx.Exec("DELETE FROM usr_users WHERE id = ?", targetUserID)
		if del.Error != nil {
			return del.Error
		}
		if del.RowsAffected == 0 {
			return errorhandler.NewNotFound("user not found")
		}
		return nil
	})
	if err != nil {
		return nil, err
	}

	middleware.NotifySessionRevoked(targetUserID)
	for _, sID := range res.DeletedSeriesIDs {
		if opts.InvalidateMasterlist != nil {
			opts.InvalidateMasterlist(sID)
		}
	}
	res.ReleasedMediaKeys = len(collector.r2Keys) + len(collector.auDocRefs) + len(collector.aiPrivateRefs) + len(collector.proofKeys)
	res.DeletedR2Objects = cleanupDeletedMediaPostCommit(db, opts.Storage, collector)
	return res, nil
}

// AdminDeleteSeries permanently removes a single series, all child episodes/panels/comments, and unreferenced R2 objects.
func AdminDeleteSeries(ctx context.Context, db *gorm.DB, seriesID uint64, confirmation string, opts AdminDeleteOptions) (*AdminDeleteResult, error) {
	if seriesID == 0 {
		return nil, errorhandler.NewValidation("ID series tidak valid.")
	}
	if !ParseAdminDeleteConfirmation(confirmation) {
		return nil, errorhandler.NewValidation("Ketik HAPUS atau DELETE untuk mengonfirmasi penghapusan permanen.")
	}
	if db == nil {
		return nil, errorhandler.NewServiceUnavailable("Layanan basis data tidak tersedia.")
	}

	collector := newAdminMediaCollector()
	res := &AdminDeleteResult{
		TargetID:         seriesID,
		DeletedSeriesIDs: []uint64{seriesID},
	}

	err := db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		epCount, err := deleteSeriesSubtreeTx(tx, []uint64{seriesID}, collector)
		if err != nil {
			return err
		}
		res.DeletedEpisodeCount = epCount
		return nil
	})
	if err != nil {
		return nil, err
	}

	if opts.InvalidateMasterlist != nil {
		opts.InvalidateMasterlist(seriesID)
	}
	res.ReleasedMediaKeys = len(collector.r2Keys) + len(collector.auDocRefs) + len(collector.aiPrivateRefs)
	res.DeletedR2Objects = cleanupDeletedMediaPostCommit(db, opts.Storage, collector)
	return res, nil
}

// AdminDeleteEpisode permanently removes one episode and recalculates its parent series views.
func AdminDeleteEpisode(ctx context.Context, db *gorm.DB, episodeID uint64, confirmation string, opts AdminDeleteOptions) (*AdminDeleteResult, error) {
	if episodeID == 0 {
		return nil, errorhandler.NewValidation("ID episode tidak valid.")
	}
	if !ParseAdminDeleteConfirmation(confirmation) {
		return nil, errorhandler.NewValidation("Ketik HAPUS atau DELETE untuk mengonfirmasi penghapusan permanen.")
	}
	if db == nil {
		return nil, errorhandler.NewServiceUnavailable("Layanan basis data tidak tersedia.")
	}

	collector := newAdminMediaCollector()
	res := &AdminDeleteResult{TargetID: episodeID}
	var parentSeriesID uint64

	err := db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var ep struct {
			ID              uint64  `gorm:"column:id"`
			SeriesID        uint64  `gorm:"column:series_id"`
			MusicURL        *string `gorm:"column:music_url"`
			AuScript        *string `gorm:"column:au_script"`
			ModernDraft     *string `gorm:"column:modern_draft"`
			ModernPublished *string `gorm:"column:modern_published"`
		}
		if err := tx.Table("cnt_episodes").
			Select("id, series_id, music_url, au_script, modern_draft, modern_published").
			Where("id = ?", episodeID).
			Clauses(clause.Locking{Strength: "UPDATE"}).
			Take(&ep).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return errorhandler.NewNotFound("episode not found")
			}
			return err
		}
		parentSeriesID = ep.SeriesID
		if ep.MusicURL != nil {
			collector.addValues([]string{*ep.MusicURL}, false)
		}
		collector.addAuDoc(ep.AuScript)
		collector.addAuDoc(ep.ModernDraft)
		collector.addAuDoc(ep.ModernPublished)
		if err := collectAIMediaRefsTx(tx, "episode_id = ?", episodeID, collector, false); err != nil {
			return err
		}

		if err := deleteEpisodesSubtreeTx(tx, []uint64{episodeID}, collector); err != nil {
			return err
		}
		res.DeletedEpisodeCount = 1
		if parentSeriesID > 0 {
			res.DeletedSeriesIDs = []uint64{parentSeriesID}
			if err := tx.Exec(
				`UPDATE cnt_series SET total_views = COALESCE((SELECT SUM(total_views) FROM cnt_episodes WHERE series_id = ? AND deleted_at IS NULL), 0), updated_at = NOW() WHERE id = ?`,
				parentSeriesID, parentSeriesID,
			).Error; err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		return nil, err
	}

	if parentSeriesID > 0 && opts.InvalidateMasterlist != nil {
		opts.InvalidateMasterlist(parentSeriesID)
	}
	res.ReleasedMediaKeys = len(collector.r2Keys) + len(collector.auDocRefs) + len(collector.aiPrivateRefs)
	res.DeletedR2Objects = cleanupDeletedMediaPostCommit(db, opts.Storage, collector)
	return res, nil
}

func deleteSeriesSubtreeTx(tx *gorm.DB, seriesIDs []uint64, collector *adminMediaCollector) (int64, error) {
	type seriesRow struct {
		ID          uint64  `gorm:"column:id"`
		AuthorID    uint64  `gorm:"column:author_id"`
		Title       string  `gorm:"column:title"`
		CoverURL    *string `gorm:"column:cover_url"`
		BannerURL   *string `gorm:"column:banner_url"`
		PhoneConfig *string `gorm:"column:phone_config"`
		Characters  *string `gorm:"column:characters"`
	}
	var series []seriesRow
	if err := tx.Table("cnt_series").
		Select("id, author_id, title, cover_url, banner_url, phone_config, characters").
		Where("id IN ?", seriesIDs).
		Order("id ASC").
		Clauses(clause.Locking{Strength: "UPDATE"}).
		Scan(&series).Error; err != nil {
		return 0, err
	}
	if len(series) == 0 {
		return 0, errorhandler.NewNotFound("series not found")
	}
	for _, s := range series {
		if s.CoverURL != nil {
			collector.addValues([]string{*s.CoverURL}, false)
		}
		if s.BannerURL != nil {
			collector.addValues([]string{*s.BannerURL}, false)
		}
		collector.addAuDoc(s.PhoneConfig)
		collector.addAuDoc(s.Characters)
	}

	var episodeIDs []uint64
	type epMediaRow struct {
		ID              uint64  `gorm:"column:id"`
		MusicURL        *string `gorm:"column:music_url"`
		AuScript        *string `gorm:"column:au_script"`
		ModernDraft     *string `gorm:"column:modern_draft"`
		ModernPublished *string `gorm:"column:modern_published"`
	}
	var episodes []epMediaRow
	if err := tx.Table("cnt_episodes").
		Select("id, music_url, au_script, modern_draft, modern_published").
		Where("series_id IN ?", seriesIDs).
		Order("id ASC").
		Clauses(clause.Locking{Strength: "UPDATE"}).
		Scan(&episodes).Error; err != nil {
		return 0, err
	}
	for _, ep := range episodes {
		episodeIDs = append(episodeIDs, ep.ID)
		if ep.MusicURL != nil {
			collector.addValues([]string{*ep.MusicURL}, false)
		}
		collector.addAuDoc(ep.AuScript)
		collector.addAuDoc(ep.ModernDraft)
		collector.addAuDoc(ep.ModernPublished)
	}

	var charAvatars []*string
	if err := tx.Table("classic_characters").Select("avatar_r2_key").Where("series_id IN ? AND avatar_r2_key IS NOT NULL AND avatar_r2_key <> ''", seriesIDs).Pluck("avatar_r2_key", &charAvatars).Error; err != nil {
		return 0, err
	}
	for _, a := range charAvatars {
		if a != nil {
			collector.addValues([]string{*a}, false)
		}
	}

	var assetKeys []string
	if err := tx.Table("classic_series_assets").Select("r2_key").Where("series_id IN ? AND r2_key <> ''", seriesIDs).Pluck("r2_key", &assetKeys).Error; err != nil {
		return 0, err
	}
	collector.addValues(assetKeys, false)
	if err := collectAIMediaRefsTx(tx, "series_id IN ?", seriesIDs, collector, true); err != nil {
		return 0, err
	}

	if err := releaseSeriesAssetRefsTx(tx, seriesIDs); err != nil {
		return 0, err
	}
	if len(episodeIDs) > 0 {
		if err := deleteEpisodesSubtreeTx(tx, episodeIDs, collector); err != nil {
			return 0, err
		}
	}

	for _, stmt := range []string{
		"DELETE FROM ai_draft_applies WHERE series_id IN ?",
		"DELETE FROM ai_private_attachments WHERE series_id IN ?",
		"DELETE FROM ai_private_objects WHERE series_id IN ?",
		"DELETE FROM ai_generation_logs WHERE series_id IN ?",
		"DELETE FROM ai_episode_sessions WHERE series_id IN ?",
		"DELETE FROM ai_episode_memories WHERE series_id IN ?",
		"DELETE FROM ai_series_memories WHERE series_id IN ?",
		"DELETE FROM classic_characters WHERE series_id IN ?",
		"DELETE FROM classic_series_assets WHERE series_id IN ?",
		"DELETE FROM cnt_series_genres WHERE series_id IN ?",
		"DELETE FROM soc_bookmarks WHERE series_id IN ?",
		"DELETE FROM soc_series_likes WHERE series_id IN ?",
		"DELETE FROM soc_collection_series WHERE series_id IN ?",
		"DELETE FROM soc_reports WHERE target_type = 'series' AND target_id IN ?",
		"DELETE FROM cnt_series WHERE id IN ?",
	} {
		if err := tx.Exec(stmt, seriesIDs).Error; err != nil {
			return 0, err
		}
	}
	return int64(len(episodeIDs)), nil
}

func deleteEpisodesSubtreeTx(tx *gorm.DB, episodeIDs []uint64, collector *adminMediaCollector) error {
	if len(episodeIDs) == 0 {
		return nil
	}
	var pageRows []struct {
		EpisodeID uint64 `gorm:"column:episode_id"`
		ImageURL  string `gorm:"column:image_url"`
	}
	if err := tx.Table("cnt_pages").Select("episode_id, image_url").Where("episode_id IN ?", episodeIDs).Scan(&pageRows).Error; err != nil {
		return err
	}
	for _, p := range pageRows {
		collector.addValues([]string{p.ImageURL}, false)
	}

	var panelRows []struct {
		ID          uint64  `gorm:"column:id"`
		EpisodeID   uint64  `gorm:"column:episode_id"`
		RenderR2Key *string `gorm:"column:render_r2_key"`
	}
	if err := tx.Table("classic_panels").Select("id, episode_id, render_r2_key").Where("episode_id IN ?", episodeIDs).Scan(&panelRows).Error; err != nil {
		return err
	}
	var panelIDs []uint64
	for _, pn := range panelRows {
		panelIDs = append(panelIDs, pn.ID)
		if pn.RenderR2Key != nil && strings.TrimSpace(*pn.RenderR2Key) != "" {
			collector.addValues([]string{*pn.RenderR2Key}, false)
		}
	}

	legacyPageKeys, err := ownedLegacyPageKeys(tx, episodeIDs)
	if err != nil {
		return err
	}
	if err := releaseEpisodeMediaRefsTx(tx, episodeIDs, legacyPageKeys); err != nil {
		return err
	}

	for _, stmt := range []string{
		"DELETE FROM ai_draft_applies WHERE episode_id IN ?",
		"DELETE FROM ai_private_attachments WHERE episode_id IN ?",
		"DELETE FROM ai_private_objects WHERE episode_id IN ?",
		"DELETE FROM ai_generation_logs WHERE episode_id IN ?",
		"DELETE FROM ai_episode_sessions WHERE episode_id IN ?",
		"DELETE FROM ai_episode_memories WHERE episode_id IN ?",
	} {
		if err := tx.Exec(stmt, episodeIDs).Error; err != nil {
			return err
		}
	}

	if err := tx.Exec("DELETE FROM cnt_pages WHERE episode_id IN ?", episodeIDs).Error; err != nil {
		return err
	}
	if len(panelIDs) > 0 {
		for _, stmt := range []string{
			"DELETE FROM classic_render_jobs WHERE panel_id IN ?",
			"DELETE FROM soc_reports WHERE target_type = 'panel_comment' AND target_id IN (SELECT id FROM classic_panel_comments WHERE panel_id IN ?)",
			"DELETE FROM classic_panel_comments WHERE panel_id IN ?",
			"DELETE FROM classic_panel_bookmarks WHERE panel_id IN ?",
		} {
			if err := tx.Exec(stmt, panelIDs).Error; err != nil {
				return err
			}
		}
	}

	for _, stmt := range []string{
		"DELETE FROM classic_panels WHERE episode_id IN ?",
		"DELETE FROM soc_reports WHERE target_type = 'comment' AND target_id IN (SELECT id FROM soc_comments WHERE episode_id IN ?)",
		"DELETE FROM soc_comment_likes WHERE comment_id IN (SELECT id FROM soc_comments WHERE episode_id IN ?)",
		"DELETE FROM soc_comments WHERE episode_id IN ?",
		"DELETE FROM soc_episode_likes WHERE episode_id IN ?",
		"DELETE FROM trc_reading_histories WHERE episode_id IN ?",
		"DELETE FROM trc_views_log WHERE episode_id IN ?",
		"DELETE FROM trx_episode_unlocks WHERE episode_id IN ?",
		"DELETE FROM soc_reports WHERE target_type = 'episode' AND target_id IN ?",
		"DELETE FROM cnt_episodes WHERE id IN ?",
	} {
		if err := tx.Exec(stmt, episodeIDs).Error; err != nil {
			return err
		}
	}
	return nil
}

func deleteUserOwnedRowsTx(tx *gorm.DB, userID uint64) error {
	for _, stmt := range []string{
		"DELETE FROM ai_draft_applies WHERE author_id = ?",
		"DELETE FROM ai_private_attachments WHERE author_id = ?",
		"DELETE FROM ai_private_objects WHERE author_id = ?",
		"DELETE FROM ai_generation_logs WHERE author_id = ?",
		"DELETE FROM ai_episode_sessions WHERE author_id = ?",
		"DELETE FROM ai_episode_memories WHERE author_id = ?",
		"DELETE FROM ai_series_memories WHERE author_id = ?",
		"DELETE FROM ai_usage_daily WHERE author_id = ?",
		"DELETE FROM trx_episode_unlocks WHERE user_id = ?",
		"DELETE FROM trx_transactions WHERE user_id = ?",
		"DELETE FROM trx_top_ups WHERE user_id = ?",
		"DELETE FROM trx_withdrawals WHERE user_id = ?",
		"DELETE FROM gam_user_xp WHERE user_id = ?",
		"DELETE FROM gam_daily_xp_logs WHERE user_id = ?",
		"DELETE FROM gam_user_badges WHERE user_id = ?",
		"DELETE FROM gam_user_missions WHERE user_id = ?",
		"DELETE FROM gam_season_xp WHERE user_id = ?",
		"DELETE FROM gam_season_author_earnings WHERE author_id = ?",
		"DELETE FROM ntf_notifications WHERE user_id = ?",
		"DELETE FROM ntf_preferences WHERE user_id = ?",
		"DELETE FROM ntf_device_tokens WHERE user_id = ?",
		"DELETE FROM trc_reading_histories WHERE user_id = ?",
		"DELETE FROM trc_views_log WHERE user_id = ?",
		"DELETE FROM soc_bookmarks WHERE user_id = ?",
		"DELETE FROM soc_series_likes WHERE user_id = ?",
		"DELETE FROM soc_episode_likes WHERE user_id = ?",
		"DELETE FROM soc_collection_series WHERE collection_id IN (SELECT id FROM soc_collections WHERE user_id = ?)",
		"DELETE FROM soc_collections WHERE user_id = ?",
		"DELETE FROM classic_panel_bookmarks WHERE user_id = ?",
	} {
		if err := tx.Exec(stmt, userID).Error; err != nil {
			return err
		}
	}

	if err := tx.Exec("DELETE FROM gam_season_supporters WHERE user_id = ? OR author_id = ?", userID, userID).Error; err != nil {
		return err
	}
	if err := tx.Exec("DELETE FROM soc_follows WHERE follower_id = ? OR followed_id = ?", userID, userID).Error; err != nil {
		return err
	}
	if err := tx.Exec("DELETE FROM soc_comment_likes WHERE user_id = ? OR comment_id IN (SELECT id FROM soc_comments WHERE user_id = ? OR parent_id IN (SELECT id FROM soc_comments WHERE user_id = ?))", userID, userID, userID).Error; err != nil {
		return err
	}
	if err := tx.Exec(
		`DELETE FROM soc_reports WHERE reporter_id = ?
		   OR (target_type = 'user' AND target_id = ?)
		   OR (target_type = 'comment' AND target_id IN (SELECT id FROM soc_comments WHERE user_id = ?))
		   OR (target_type = 'panel_comment' AND target_id IN (SELECT id FROM classic_panel_comments WHERE user_id = ?))`,
		userID, userID, userID, userID,
	).Error; err != nil {
		return err
	}
	if err := tx.Exec("DELETE FROM classic_panel_comments WHERE user_id = ? OR parent_id IN (SELECT id FROM classic_panel_comments WHERE user_id = ?)", userID, userID).Error; err != nil {
		return err
	}
	if err := tx.Exec("DELETE FROM soc_comments WHERE user_id = ? OR parent_id IN (SELECT id FROM soc_comments WHERE user_id = ?)", userID, userID).Error; err != nil {
		return err
	}
	for _, stmt := range []string{
		"DELETE FROM usr_role_profiles WHERE user_id = ?",
		"DELETE FROM usr_social_accounts WHERE user_id = ?",
		"DELETE FROM usr_password_resets WHERE user_id = ?",
		"DELETE FROM usr_refresh_tokens WHERE user_id = ?",
	} {
		if err := tx.Exec(stmt, userID).Error; err != nil {
			return err
		}
	}
	return nil
}

func collectAIMediaRefsTx(tx *gorm.DB, where string, arg any, collector *adminMediaCollector, includeSeriesMemory bool) error {
	var refs []string
	collect := func(table, col string) error {
		var rows []string
		if err := tx.Table(table).Where(where+" AND "+col+" <> ''", arg).Pluck(col, &rows).Error; err != nil {
			return err
		}
		refs = append(refs, rows...)
		return nil
	}
	if includeSeriesMemory {
		if err := collect("ai_series_memories", "payload_ref"); err != nil {
			return err
		}
	}
	for _, pair := range [][2]string{
		{"ai_episode_memories", "payload_ref"},
		{"ai_episode_sessions", "payload_ref"},
		{"ai_generation_logs", "input_ref"},
		{"ai_generation_logs", "result_ref"},
		{"ai_private_attachments", "payload_ref"},
		{"ai_private_objects", "payload_ref"},
		{"ai_draft_applies", "before_ref"},
	} {
		if err := collect(pair[0], pair[1]); err != nil {
			return err
		}
	}
	collector.addValues(refs, true)
	return nil
}

func releaseEpisodeMediaRefsTx(tx *gorm.DB, episodeIDs []uint64, legacyPageKeys models.ClassicStringArray) error {
	return tx.Exec(`WITH released AS (
		SELECT cp.render_r2_key AS r2_key, COUNT(*) AS refs
		FROM classic_panels cp
		WHERE cp.episode_id IN ? AND cp.render_r2_key IS NOT NULL AND cp.render_r2_key <> ''
		GROUP BY cp.render_r2_key
		UNION ALL SELECT r2_key, COUNT(*) AS refs FROM unnest(?::text[]) AS legacy_pages(r2_key) GROUP BY r2_key
	), totals AS (SELECT r2_key, SUM(refs)::int AS refs FROM released GROUP BY r2_key)
	UPDATE sys_media_objects m SET ref_count=GREATEST(m.ref_count-t.refs,0),
		status=CASE WHEN m.ref_count-t.refs <= 0 THEN 'pending_gc' ELSE 'active' END,
		grace_until=CASE WHEN m.ref_count-t.refs <= 0 THEN clock_timestamp()+interval '24 hours' ELSE NULL END,
		updated_at=clock_timestamp()
	FROM totals t WHERE m.r2_key=t.r2_key AND m.status <> 'deleted'`, episodeIDs, legacyPageKeys).Error
}

func releaseSeriesAssetRefsTx(tx *gorm.DB, seriesIDs []uint64) error {
	return tx.Exec(`WITH released AS (
		SELECT r2_key, COUNT(*)::int AS refs FROM classic_series_assets
		WHERE series_id IN ? AND r2_key <> '' GROUP BY r2_key
	)
	UPDATE sys_media_objects m SET ref_count=GREATEST(m.ref_count-t.refs,0),
		status=CASE WHEN m.ref_count-t.refs <= 0 THEN 'pending_gc' ELSE 'active' END,
		grace_until=CASE WHEN m.ref_count-t.refs <= 0 THEN clock_timestamp()+interval '24 hours' ELSE NULL END,
		updated_at=clock_timestamp()
	FROM released t WHERE m.r2_key=t.r2_key AND m.status <> 'deleted'`, seriesIDs).Error
}

func cleanupDeletedMediaPostCommit(db *gorm.DB, storage *r2.Client, collector *adminMediaCollector) int {
	if storage == nil {
		return 0
	}
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	inspector := r2gc.NewGormInspector(db, repositories.NewMediaObjectRepository(db))
	deletedCount := 0

	// Resolve AU JSON documents stored on R2 once so inline R2 media inside them can also be cleaned,
	// then delete the AU document only if nothing else references its R2 key.
	for ref := range collector.auDocRefs {
		if resolved, err := storage.ResolveAuDocument(ctx, ref); err == nil && resolved != "" {
			collector.addValues([]string{resolved}, false)
		}
		key, ok := storage.KeyFromRef(ref)
		if !ok || key == "" {
			continue
		}
		delete(collector.r2Keys, key)
		if inspector != nil {
			if used, err := inspector.IsKeyStillReferenced(ctx, key); err != nil || used {
				continue
			}
		}
		storage.DeleteAuDocument(ctx, ref)
		deletedCount++
	}

	deleteKeyIfUnused := func(key string, checkRefs bool) {
		if key == "" {
			return
		}
		if checkRefs && inspector != nil {
			used, err := inspector.IsKeyStillReferenced(ctx, key)
			if err != nil || used {
				return
			}
			var snapshotHit bool
			if err := db.WithContext(ctx).Raw(
				`SELECT EXISTS (SELECT 1 FROM cnt_episodes WHERE deleted_at IS NULL AND (modern_draft::text LIKE ? OR modern_published::text LIKE ?))`,
				"%"+key+"%", "%"+key+"%",
			).Scan(&snapshotHit).Error; err == nil && snapshotHit {
				return
			}
		}
		if err := storage.Delete(ctx, key); err == nil {
			deletedCount++
			_ = db.WithContext(ctx).Exec(
				"UPDATE sys_media_objects SET status = 'deleted', updated_at = NOW() WHERE r2_key = ? AND status <> 'deleted'",
				key,
			).Error
		}
	}

	sortedKeys := make([]string, 0, len(collector.r2Keys))
	for k := range collector.r2Keys {
		sortedKeys = append(sortedKeys, k)
	}
	sort.Strings(sortedKeys)
	for _, key := range sortedKeys {
		deleteKeyIfUnused(key, true)
	}

	sortedProofs := make([]string, 0, len(collector.proofKeys))
	for k := range collector.proofKeys {
		sortedProofs = append(sortedProofs, k)
	}
	sort.Strings(sortedProofs)
	for _, key := range sortedProofs {
		deleteKeyIfUnused(key, true)
	}

	sortedAI := make([]string, 0, len(collector.aiPrivateRefs))
	for k := range collector.aiPrivateRefs {
		sortedAI = append(sortedAI, k)
	}
	sort.Strings(sortedAI)
	for _, key := range sortedAI {
		if err := storage.Delete(ctx, key); err == nil {
			deletedCount++
		}
	}
	return deletedCount
}
