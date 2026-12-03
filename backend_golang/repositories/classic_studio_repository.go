package repositories

import (
	"context"
	"encoding/json"
	"errors"
	"sort"
	"sync"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/classic"

	"github.com/google/uuid"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

var (
	ErrClassicNotFound       = errors.New("classic resource not found")
	ErrClassicHashMismatch   = errors.New("doc_hash panel sudah berubah; render ulang versi terbaru sebelum upload")
	ErrClassicPanelLimit     = errors.New("maksimal 100 panel per episode")
	ErrClassicCharacterLimit = errors.New("maksimal 40 karakter per seri")
	ErrClassicAssetLimit     = errors.New("maksimal 200 aset per seri")
	ErrClassicInvalidReorder = errors.New("daftar urutan panel tidak cocok dengan seluruh panel di episode ini")
)

type UploadSlideCreateSpec struct {
	R2Key   string
	MIME    string
	Width   int
	Height  int
	DocJSON json.RawMessage
	DocHash string
}

type UnrenderedPanelInfo struct {
	PanelUID     string `json:"panel_uid"`
	Position     int    `json:"position"`
	RenderStatus string `json:"render_status"`
}

type ClassicRestoreSpec struct {
	Mode        string
	AspectRatio string
	Settings    json.RawMessage
	Characters  []models.ClassicCharacter
	Panels      []models.ClassicPanel
}

type ClassicRestoreRepoResult struct {
	Panels     []models.ClassicPanel
	Characters []models.ClassicCharacter
	OldR2Keys  []string
}

// ClassicPanelChecker provides EpisodeService publish-readiness checks without
// pulling the full studio repository into episode_service.go.
type ClassicPanelChecker interface {
	FindUnrenderedPanels(ctx context.Context, episodeID uint64) ([]UnrenderedPanelInfo, error)
}

type ClassicStudioRepository interface {
	ClassicPanelChecker

	ListCharacters(ctx context.Context, seriesID uint64) ([]models.ClassicCharacter, error)
	UpsertCharacter(ctx context.Context, char *models.ClassicCharacter) (*models.ClassicCharacter, []string, error)
	UpdateCharacterAndMarkStale(ctx context.Context, seriesID uint64, charKey string, updates map[string]interface{}) (*models.ClassicCharacter, []string, error)
	DeleteCharacter(ctx context.Context, seriesID uint64, charKey string) ([]string, error)

	GetEpisodeClassicMeta(ctx context.Context, episodeID uint64) (string, json.RawMessage, error)
	UpdateEpisodeClassicSettings(ctx context.Context, episodeID uint64, aspectRatio string, settingsJSON json.RawMessage, markStale bool) error

	ListPanels(ctx context.Context, episodeID uint64) ([]models.ClassicPanel, error)
	GetPanelByUID(ctx context.Context, panelUID string) (*models.ClassicPanel, error)
	CreatePanel(ctx context.Context, panel *models.ClassicPanel) (*models.ClassicPanel, error)
	UpdatePanel(ctx context.Context, panelUID string, episodeID uint64, panel *models.ClassicPanel) (*models.ClassicPanel, error)
	DuplicatePanel(ctx context.Context, panelUID string, episodeID uint64) (*models.ClassicPanel, error)
	DeletePanel(ctx context.Context, panelUID string, episodeID uint64) (oldR2Key string, err error)
	ReorderPanels(ctx context.Context, episodeID uint64, orderedUIDs []string) ([]models.ClassicPanel, error)
	MovePanelsToEpisode(ctx context.Context, srcEpisodeID, dstEpisodeID uint64, panelUIDs []string, prepend bool) ([]models.ClassicPanel, int, error)

	CommitPanelRender(ctx context.Context, episodeID uint64, panelUID, renderedDocHash, newR2Key, checksum, mime string, width, height int) (oldR2Key string, updated *models.ClassicPanel, err error)

	ListSeriesAssets(ctx context.Context, seriesID uint64, assetType string) ([]models.ClassicSeriesAsset, error)
	CreateSeriesAsset(ctx context.Context, asset *models.ClassicSeriesAsset) (*models.ClassicSeriesAsset, error)
	DeleteSeriesAsset(ctx context.Context, seriesID, assetID uint64) (r2Key string, err error)
	CreateUploadSlides(ctx context.Context, episodeID uint64, items []UploadSlideCreateSpec) ([]models.ClassicPanel, error)
	CountActiveMediaRefs(ctx context.Context, r2Key string) (int64, error)
	RestorePanelsAtomic(ctx context.Context, seriesID, episodeID uint64, spec ClassicRestoreSpec) (*ClassicRestoreRepoResult, error)
}

type gormClassicStudioRepository struct {
	db *gorm.DB
}

func NewClassicStudioRepository(db *gorm.DB) ClassicStudioRepository {
	return &gormClassicStudioRepository{db: db}
}

func (r *gormClassicStudioRepository) ListCharacters(ctx context.Context, seriesID uint64) ([]models.ClassicCharacter, error) {
	var chars []models.ClassicCharacter
	err := r.db.WithContext(ctx).
		Where("series_id = ?", seriesID).
		Order("sort_order ASC, id ASC").
		Find(&chars).Error
	return chars, err
}

func (r *gormClassicStudioRepository) UpsertCharacter(ctx context.Context, char *models.ClassicCharacter) (*models.ClassicCharacter, []string, error) {
	if char == nil || char.SeriesID == 0 || char.CharKey == "" {
		return nil, nil, ErrClassicNotFound
	}
	var out models.ClassicCharacter
	var staleUIDs []string
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := lockClassicSeriesTx(tx, char.SeriesID); err != nil {
			return err
		}
		var existing models.ClassicCharacter
		lookupErr := tx.Where("series_id = ? AND char_key = ?", char.SeriesID, char.CharKey).First(&existing).Error
		if lookupErr != nil && !errors.Is(lookupErr, gorm.ErrRecordNotFound) {
			return lookupErr
		}
		isUpdate := lookupErr == nil
		if !isUpdate {
			var count int64
			if err := tx.Model(&models.ClassicCharacter{}).Where("series_id = ?", char.SeriesID).Count(&count).Error; err != nil {
				return err
			}
			if count >= int64(classic.Limits.MaxCharactersPerSeries) {
				return ErrClassicCharacterLimit
			}
		}

		toSave := *char
		if err := tx.Clauses(clause.OnConflict{
			Columns: []clause.Column{{Name: "series_id"}, {Name: "char_key"}},
			DoUpdates: clause.Assignments(map[string]interface{}{
				"display_name":   char.DisplayName,
				"full_name":      char.FullName,
				"handle":         char.Handle,
				"avatar_r2_key":  char.AvatarR2Key,
				"avatar_crop":    char.AvatarCrop,
				"avatar_color":   char.AvatarColor,
				"role_color":     char.RoleColor,
				"role_tag":       char.RoleTag,
				"verified_tier":   char.VerifiedTier,
				"is_protagonist":  char.IsProtagonist,
				"gender":          char.Gender,
				"default_theme":   char.DefaultTheme,
				"contact_aliases": char.ContactAliases,
				"sort_order":      char.SortOrder,
				"updated_at":      time.Now().UTC(),
			}),
		}).Create(&toSave).Error; err != nil {
			return err
		}
		if err := tx.Where("series_id = ? AND char_key = ?", char.SeriesID, char.CharKey).First(&out).Error; err != nil {
			return err
		}
		if isUpdate {
			staleUIDs, lookupErr = markPanelsStaleByCharTx(tx, char.SeriesID, char.CharKey)
			return lookupErr
		}
		return nil
	})
	return &out, staleUIDs, err
}

func (r *gormClassicStudioRepository) UpdateCharacterAndMarkStale(ctx context.Context, seriesID uint64, charKey string, updates map[string]interface{}) (*models.ClassicCharacter, []string, error) {
	var out models.ClassicCharacter
	var staleUIDs []string
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := lockClassicSeriesTx(tx, seriesID); err != nil {
			return err
		}
		updates["updated_at"] = time.Now().UTC()
		res := tx.Model(&models.ClassicCharacter{}).
			Where("series_id = ? AND char_key = ?", seriesID, charKey).
			Updates(updates)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return ErrClassicNotFound
		}
		if err := tx.Where("series_id = ? AND char_key = ?", seriesID, charKey).First(&out).Error; err != nil {
			return err
		}
		var err error
		staleUIDs, err = markPanelsStaleByCharTx(tx, seriesID, charKey)
		return err
	})
	return &out, staleUIDs, err
}

func (r *gormClassicStudioRepository) DeleteCharacter(ctx context.Context, seriesID uint64, charKey string) ([]string, error) {
	var staleUIDs []string
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := lockClassicSeriesTx(tx, seriesID); err != nil {
			return err
		}
		res := tx.Where("series_id = ? AND char_key = ?", seriesID, charKey).Delete(&models.ClassicCharacter{})
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return ErrClassicNotFound
		}
		var err error
		staleUIDs, err = markPanelsStaleByCharTx(tx, seriesID, charKey)
		return err
	})
	return staleUIDs, err
}

func markPanelsStaleByCharTx(tx *gorm.DB, seriesID uint64, charKey string) ([]string, error) {
	var uids []string
	err := tx.Raw(`
		UPDATE classic_panels p
		SET render_status = 'stale', updated_at = NOW()
		FROM cnt_episodes e
		WHERE p.episode_id = e.id
		  AND e.series_id = ?
		  AND e.deleted_at IS NULL
		  AND ? = ANY(p.cast_refs)
		RETURNING p.panel_uid
	`, seriesID, charKey).Scan(&uids).Error
	return uids, err
}

func (r *gormClassicStudioRepository) GetEpisodeClassicMeta(ctx context.Context, episodeID uint64) (string, json.RawMessage, error) {
	var row struct {
		ClassicAspectRatio string          `gorm:"column:classic_aspect_ratio"`
		ClassicSettings    json.RawMessage `gorm:"column:classic_settings"`
	}
	err := r.db.WithContext(ctx).Table("cnt_episodes").
		Select("classic_aspect_ratio, classic_settings").
		Where("id = ? AND deleted_at IS NULL", episodeID).
		Take(&row).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return classic.DefaultAspectRatio, json.RawMessage("{}"), ErrClassicNotFound
	}
	if row.ClassicAspectRatio == "" {
		row.ClassicAspectRatio = classic.DefaultAspectRatio
	}
	if len(row.ClassicSettings) == 0 {
		row.ClassicSettings = json.RawMessage("{}")
	}
	return row.ClassicAspectRatio, row.ClassicSettings, err
}

func (r *gormClassicStudioRepository) UpdateEpisodeClassicSettings(ctx context.Context, episodeID uint64, aspectRatio string, settingsJSON json.RawMessage, markStale bool) error {
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := prepareClassicEpisodeTx(tx, episodeID); err != nil {
			return err
		}
		updates := map[string]interface{}{
			"updated_at": time.Now().UTC(),
		}
		if aspectRatio != "" {
			updates["classic_aspect_ratio"] = aspectRatio
		}
		if len(settingsJSON) > 0 {
			updates["classic_settings"] = settingsJSON
		}
		res := tx.Table("cnt_episodes").Where("id = ? AND deleted_at IS NULL", episodeID).Updates(updates)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return ErrClassicNotFound
		}
		if markStale {
			return tx.Model(&models.ClassicPanel{}).
				Where("episode_id = ? AND render_status = ?", episodeID, models.RenderStatusRendered).
				Updates(map[string]interface{}{
					"render_status": models.RenderStatusStale,
					"updated_at":    time.Now().UTC(),
				}).Error
		}
		return nil
	})
}

func (r *gormClassicStudioRepository) ListPanels(ctx context.Context, episodeID uint64) ([]models.ClassicPanel, error) {
	var panels []models.ClassicPanel
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := prepareClassicEpisodeTx(tx, episodeID); err != nil {
			return err
		}
		return tx.Where("episode_id = ?", episodeID).Order("position ASC, id ASC").Find(&panels).Error
	})
	return panels, err
}

func (r *gormClassicStudioRepository) GetPanelByUID(ctx context.Context, panelUID string) (*models.ClassicPanel, error) {
	var panel models.ClassicPanel
	err := r.db.WithContext(ctx).Where("panel_uid = ?", panelUID).First(&panel).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, ErrClassicNotFound
	}
	if err != nil {
		return nil, err
	}
	return &panel, nil
}

func (r *gormClassicStudioRepository) CreatePanel(ctx context.Context, panel *models.ClassicPanel) (*models.ClassicPanel, error) {
	if panel == nil {
		return nil, ErrClassicNotFound
	}
	var out models.ClassicPanel
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := prepareClassicEpisodeTx(tx, panel.EpisodeID); err != nil {
			return err
		}
		if panel.ClientUID != nil && *panel.ClientUID != "" {
			err := tx.Where("episode_id = ? AND client_uid = ?", panel.EpisodeID, *panel.ClientUID).First(&out).Error
			if err == nil {
				return nil
			}
			if !errors.Is(err, gorm.ErrRecordNotFound) {
				return err
			}
		}
		var count int64
		if err := tx.Model(&models.ClassicPanel{}).Where("episode_id = ?", panel.EpisodeID).Count(&count).Error; err != nil {
			return err
		}
		if count >= int64(classic.Limits.MaxPanelsPerEpisode) {
			return ErrClassicPanelLimit
		}
		var maxPos int
		if err := tx.Model(&models.ClassicPanel{}).
			Select("COALESCE(MAX(position), 0)").
			Where("episode_id = ?", panel.EpisodeID).
			Scan(&maxPos).Error; err != nil {
			return err
		}
		toCreate := *panel
		if toCreate.PanelUID == "" {
			toCreate.PanelUID = uuid.NewString()
		}
		toCreate.Position = maxPos + 1
		if toCreate.RenderStatus == "" {
			toCreate.RenderStatus = models.RenderStatusPending
		}
		if err := tx.Create(&toCreate).Error; err != nil {
			return err
		}
		out = toCreate
		return nil
	})
	return &out, err
}

func (r *gormClassicStudioRepository) UpdatePanel(ctx context.Context, panelUID string, episodeID uint64, updates *models.ClassicPanel) (*models.ClassicPanel, error) {
	var out models.ClassicPanel
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := prepareClassicEpisodeTx(tx, episodeID); err != nil {
			return err
		}
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("panel_uid = ? AND episode_id = ?", panelUID, episodeID).
			First(&out).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrClassicNotFound
			}
			return err
		}

		nextStatus := out.RenderStatus
		if updates.DocHash != out.RenderedDocHash && out.RenderedDocHash != "" {
			nextStatus = models.RenderStatusStale
		} else if updates.DocHash != out.DocHash && out.RenderStatus == models.RenderStatusRendered {
			nextStatus = models.RenderStatusStale
		}

		cols := map[string]interface{}{
			"mode":           updates.Mode,
			"skin":           updates.Skin,
			"source_kind":    updates.SourceKind,
			"schema_version": updates.SchemaVersion,
			"doc_json":       updates.DocJSON,
			"doc_hash":       updates.DocHash,
			"cast_refs":      updates.CastRefs,
			"render_status":  nextStatus,
			"updated_at":     time.Now().UTC(),
		}
		if err := tx.Model(&models.ClassicPanel{}).Where("id = ?", out.ID).Updates(cols).Error; err != nil {
			return err
		}
		return tx.Where("id = ?", out.ID).First(&out).Error
	})
	return &out, err
}

func (r *gormClassicStudioRepository) DuplicatePanel(ctx context.Context, panelUID string, episodeID uint64) (*models.ClassicPanel, error) {
	var copyPanel models.ClassicPanel
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := prepareClassicEpisodeTx(tx, episodeID); err != nil {
			return err
		}
		var orig models.ClassicPanel
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("panel_uid = ? AND episode_id = ?", panelUID, episodeID).
			First(&orig).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrClassicNotFound
			}
			return err
		}
		var count int64
		if err := tx.Model(&models.ClassicPanel{}).Where("episode_id = ?", episodeID).Count(&count).Error; err != nil {
			return err
		}
		if count >= int64(classic.Limits.MaxPanelsPerEpisode) {
			return ErrClassicPanelLimit
		}

		const offset = 100000
		targetPos := orig.Position + 1
		if err := tx.Exec(`UPDATE classic_panels SET position = position + ? WHERE episode_id = ? AND position > ?`,
			offset, episodeID, orig.Position).Error; err != nil {
			return err
		}
		if err := tx.Exec(`UPDATE cnt_pages SET page_number = page_number + ? WHERE episode_id = ? AND page_number > ?`,
			offset, episodeID, orig.Position).Error; err != nil {
			return err
		}

		copyPanel = models.ClassicPanel{
			PanelUID:      uuid.NewString(),
			EpisodeID:     episodeID,
			Position:      targetPos,
			SourceKind:    orig.SourceKind,
			Mode:          orig.Mode,
			Skin:          orig.Skin,
			SchemaVersion: orig.SchemaVersion,
			DocJSON:       orig.DocJSON,
			DocHash:       orig.DocHash,
			RenderStatus:  models.RenderStatusPending,
			CastRefs:      orig.CastRefs,
		}
		if err := tx.Create(&copyPanel).Error; err != nil {
			return err
		}

		if err := tx.Exec(`UPDATE classic_panels SET position = position - ? + 1 WHERE episode_id = ? AND position > ?`,
			offset, episodeID, offset).Error; err != nil {
			return err
		}
		if err := tx.Exec(`UPDATE cnt_pages SET page_number = page_number - ? + 1 WHERE episode_id = ? AND page_number > ?`,
			offset, episodeID, offset).Error; err != nil {
			return err
		}
		return nil
	})
	return &copyPanel, err
}

func (r *gormClassicStudioRepository) DeletePanel(ctx context.Context, panelUID string, episodeID uint64) (string, error) {
	var oldKey string
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := prepareClassicEpisodeTx(tx, episodeID); err != nil {
			return err
		}
		var p models.ClassicPanel
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("panel_uid = ? AND episode_id = ?", panelUID, episodeID).
			First(&p).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrClassicNotFound
			}
			return err
		}
		if p.RenderR2Key != nil {
			oldKey = *p.RenderR2Key
		}
		if p.PageID != nil {
			if err := tx.Table("cnt_pages").Where("id = ? AND episode_id = ?", *p.PageID, episodeID).Delete(nil).Error; err != nil {
				return err
			}
		}
		if err := tx.Delete(&models.ClassicPanel{}, p.ID).Error; err != nil {
			return err
		}
		const offset = 100000
		if err := tx.Exec(`UPDATE classic_panels SET position = position + ? WHERE episode_id = ? AND position > ?`,
			offset, episodeID, p.Position).Error; err != nil {
			return err
		}
		if err := tx.Exec(`UPDATE cnt_pages SET page_number = page_number + ? WHERE episode_id = ? AND page_number > ?`,
			offset, episodeID, p.Position).Error; err != nil {
			return err
		}
		if err := tx.Exec(`UPDATE classic_panels SET position = position - ? - 1 WHERE episode_id = ? AND position > ?`,
			offset, episodeID, offset).Error; err != nil {
			return err
		}
		return tx.Exec(`UPDATE cnt_pages SET page_number = page_number - ? - 1 WHERE episode_id = ? AND page_number > ?`,
			offset, episodeID, offset).Error
	})
	return oldKey, err
}

func (r *gormClassicStudioRepository) ReorderPanels(ctx context.Context, episodeID uint64, orderedUIDs []string) ([]models.ClassicPanel, error) {
	if len(orderedUIDs) == 0 || len(orderedUIDs) > classic.Limits.MaxPanelsPerEpisode {
		return nil, ErrClassicInvalidReorder
	}
	seen := make(map[string]bool, len(orderedUIDs))
	for _, uid := range orderedUIDs {
		if uid == "" || seen[uid] {
			return nil, ErrClassicInvalidReorder
		}
		seen[uid] = true
	}

	var out []models.ClassicPanel
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := prepareClassicEpisodeTx(tx, episodeID); err != nil {
			return err
		}
		var panels []models.ClassicPanel
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("episode_id = ?", episodeID).
			Order("position ASC, id ASC").
			Find(&panels).Error; err != nil {
			return err
		}
		if len(panels) != len(orderedUIDs) {
			return ErrClassicInvalidReorder
		}
		panelByUID := make(map[string]models.ClassicPanel, len(panels))
		for _, p := range panels {
			panelByUID[p.PanelUID] = p
		}
		for _, uid := range orderedUIDs {
			if _, ok := panelByUID[uid]; !ok {
				return ErrClassicInvalidReorder
			}
		}

		const offset = 100000
		if err := tx.Exec(`UPDATE classic_panels SET position = position + ? WHERE episode_id = ?`, offset, episodeID).Error; err != nil {
			return err
		}
		if err := tx.Exec(`UPDATE cnt_pages SET page_number = page_number + ? WHERE episode_id = ? AND panel_id IS NOT NULL`, offset, episodeID).Error; err != nil {
			return err
		}

		for idx, uid := range orderedUIDs {
			newPos := idx + 1
			p := panelByUID[uid]
			if err := tx.Model(&models.ClassicPanel{}).
				Where("id = ? AND episode_id = ?", p.ID, episodeID).
				Updates(map[string]interface{}{"position": newPos, "updated_at": time.Now().UTC()}).Error; err != nil {
				return err
			}
			if p.PageID != nil {
				if err := tx.Table("cnt_pages").
					Where("id = ? AND episode_id = ?", *p.PageID, episodeID).
					Update("page_number", newPos).Error; err != nil {
					return err
				}
			}
		}
		return tx.Where("episode_id = ?", episodeID).Order("position ASC, id ASC").Find(&out).Error
	})
	return out, err
}

func (r *gormClassicStudioRepository) MovePanelsToEpisode(ctx context.Context, srcEpisodeID, dstEpisodeID uint64, panelUIDs []string, prepend bool) ([]models.ClassicPanel, int, error) {
	if srcEpisodeID == 0 || dstEpisodeID == 0 || srcEpisodeID == dstEpisodeID || len(panelUIDs) == 0 {
		return nil, 0, ErrClassicInvalidReorder
	}
	wantSet := make(map[string]bool, len(panelUIDs))
	for _, uid := range panelUIDs {
		if uid == "" || wantSet[uid] {
			return nil, 0, ErrClassicInvalidReorder
		}
		wantSet[uid] = true
	}

	var remaining []models.ClassicPanel
	var movedCount int
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		// Lock episodes in ascending ID order to avoid deadlocks.
		firstID, secondID := srcEpisodeID, dstEpisodeID
		if firstID > secondID {
			firstID, secondID = secondID, firstID
		}
		if err := prepareClassicEpisodeTx(tx, firstID); err != nil {
			return err
		}
		if err := prepareClassicEpisodeTx(tx, secondID); err != nil {
			return err
		}

		var srcPanels []models.ClassicPanel
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("episode_id = ?", srcEpisodeID).
			Order("position ASC, id ASC").
			Find(&srcPanels).Error; err != nil {
			return err
		}
		var dstPanels []models.ClassicPanel
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("episode_id = ?", dstEpisodeID).
			Order("position ASC, id ASC").
			Find(&dstPanels).Error; err != nil {
			return err
		}

		var moving []models.ClassicPanel
		var kept []models.ClassicPanel
		for _, p := range srcPanels {
			if wantSet[p.PanelUID] {
				moving = append(moving, p)
			} else {
				kept = append(kept, p)
			}
		}
		if len(moving) == 0 {
			return ErrClassicNotFound
		}
		if len(dstPanels)+len(moving) > classic.Limits.MaxPanelsPerEpisode {
			return ErrClassicPanelLimit
		}

		const offset = 100000
		for _, epID := range []uint64{srcEpisodeID, dstEpisodeID} {
			if err := tx.Exec(`UPDATE classic_panels SET position = position + ? WHERE episode_id = ?`, offset, epID).Error; err != nil {
				return err
			}
			if err := tx.Exec(`UPDATE cnt_pages SET page_number = page_number + ? WHERE episode_id = ?`, offset, epID).Error; err != nil {
				return err
			}
		}

		var orderedDst []models.ClassicPanel
		if prepend {
			orderedDst = append(orderedDst, moving...)
			orderedDst = append(orderedDst, dstPanels...)
		} else {
			orderedDst = append(orderedDst, dstPanels...)
			orderedDst = append(orderedDst, moving...)
		}

		now := time.Now().UTC()
		for idx, p := range orderedDst {
			newPos := idx + 1
			if err := tx.Model(&models.ClassicPanel{}).
				Where("id = ?", p.ID).
				Updates(map[string]interface{}{
					"episode_id": dstEpisodeID,
					"position":   newPos,
					"updated_at": now,
				}).Error; err != nil {
				return err
			}
			if p.PageID != nil {
				if err := tx.Table("cnt_pages").
					Where("id = ?", *p.PageID).
					Updates(map[string]interface{}{
						"episode_id":  dstEpisodeID,
						"page_number": newPos,
					}).Error; err != nil {
					return err
				}
			}
		}

		for idx, p := range kept {
			newPos := idx + 1
			if err := tx.Model(&models.ClassicPanel{}).
				Where("id = ?", p.ID).
				Updates(map[string]interface{}{
					"position":   newPos,
					"updated_at": now,
				}).Error; err != nil {
				return err
			}
			if p.PageID != nil {
				if err := tx.Table("cnt_pages").
					Where("id = ?", *p.PageID).
					Update("page_number", newPos).Error; err != nil {
					return err
				}
			}
		}

		movedCount = len(moving)
		return tx.Where("episode_id = ?", srcEpisodeID).Order("position ASC, id ASC").Find(&remaining).Error
	})
	return remaining, movedCount, err
}

func (r *gormClassicStudioRepository) CommitPanelRender(
	ctx context.Context,
	episodeID uint64,
	panelUID, renderedDocHash, newR2Key, checksum, mime string,
	width, height int,
) (string, *models.ClassicPanel, error) {
	var oldKey string
	var updated models.ClassicPanel

	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := prepareClassicEpisodeTx(tx, episodeID); err != nil {
			return err
		}
		var p models.ClassicPanel
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("panel_uid = ? AND episode_id = ?", panelUID, episodeID).
			First(&p).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrClassicNotFound
			}
			return err
		}
		if p.DocHash != "" && renderedDocHash != "" && p.DocHash != renderedDocHash {
			return ErrClassicHashMismatch
		}
		if p.RenderR2Key != nil && *p.RenderR2Key != "" && *p.RenderR2Key != newR2Key {
			oldKey = *p.RenderR2Key
		}

		var pageID uint64
		if p.PageID != nil {
			res := tx.Table("cnt_pages").
				Where("id = ? AND episode_id = ?", *p.PageID, episodeID).
				Updates(map[string]interface{}{
					"page_number": p.Position,
					"image_url":   newR2Key,
					"panel_id":    p.ID,
					"panel_uid":   p.PanelUID,
					"width":       width,
					"height":      height,
					"mime_type":   mime,
				})
			if res.Error != nil {
				return res.Error
			}
			if res.RowsAffected > 0 {
				pageID = *p.PageID
			}
		}

		if pageID == 0 {
			type pageInsert struct {
				ID         uint64 `gorm:"column:id;primaryKey"`
				EpisodeID  uint64 `gorm:"column:episode_id"`
				PageNumber int    `gorm:"column:page_number"`
				ImageURL   string `gorm:"column:image_url"`
				PanelID    uint64 `gorm:"column:panel_id"`
				PanelUID   string `gorm:"column:panel_uid"`
				Width      int    `gorm:"column:width"`
				Height     int    `gorm:"column:height"`
				MimeType   string `gorm:"column:mime_type"`
			}
			row := pageInsert{
				EpisodeID:  episodeID,
				PageNumber: p.Position,
				ImageURL:   newR2Key,
				PanelID:    p.ID,
				PanelUID:   p.PanelUID,
				Width:      width,
				Height:     height,
				MimeType:   mime,
			}
			if err := tx.Table("cnt_pages").Create(&row).Error; err != nil {
				return err
			}
			pageID = row.ID
		}

		if err := tx.Model(&models.ClassicPanel{}).Where("id = ?", p.ID).Updates(map[string]interface{}{
			"rendered_doc_hash": renderedDocHash,
			"render_r2_key":     newR2Key,
			"render_checksum":   checksum,
			"render_width":      width,
			"render_height":     height,
			"render_status":     models.RenderStatusRendered,
			"render_error":      nil,
			"page_id":           pageID,
			"updated_at":        time.Now().UTC(),
		}).Error; err != nil {
			return err
		}
		return tx.Where("id = ?", p.ID).First(&updated).Error
	})
	return oldKey, &updated, err
}

func (r *gormClassicStudioRepository) FindUnrenderedPanels(ctx context.Context, episodeID uint64) ([]UnrenderedPanelInfo, error) {
	var out []UnrenderedPanelInfo
	err := r.db.WithContext(ctx).Table("classic_panels").
		Select("panel_uid, position, render_status").
		Where("episode_id = ? AND (render_status <> ? OR render_r2_key IS NULL OR render_r2_key = '' OR page_id IS NULL)", episodeID, models.RenderStatusRendered).
		Order("position ASC, id ASC").
		Scan(&out).Error
	return out, err
}

func (r *gormClassicStudioRepository) ListSeriesAssets(ctx context.Context, seriesID uint64, assetType string) ([]models.ClassicSeriesAsset, error) {
	var assets []models.ClassicSeriesAsset
	q := r.db.WithContext(ctx).Where("series_id = ?", seriesID)
	if assetType != "" {
		q = q.Where("asset_type = ?", assetType)
	}
	err := q.Order("id DESC").Find(&assets).Error
	return assets, err
}

func (r *gormClassicStudioRepository) CreateSeriesAsset(ctx context.Context, asset *models.ClassicSeriesAsset) (*models.ClassicSeriesAsset, error) {
	if asset == nil || asset.SeriesID == 0 || asset.R2Key == "" {
		return nil, ErrClassicNotFound
	}
	var out models.ClassicSeriesAsset
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var series models.Series
		if err := tx.Select("id", "author_id").Where("id = ? AND deleted_at IS NULL", asset.SeriesID).Take(&series).Error; err != nil {
			return err
		}
		if err := lockActiveSeriesAuthor(tx, series.AuthorID); err != nil {
			return err
		}
		if err := tx.Select("id").Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND deleted_at IS NULL", asset.SeriesID).Take(&series).Error; err != nil {
			return err
		}
		var count int64
		if err := tx.Model(&models.ClassicSeriesAsset{}).Where("series_id = ?", asset.SeriesID).Count(&count).Error; err != nil {
			return err
		}
		if count >= 200 {
			return ErrClassicAssetLimit
		}
		cp := *asset
		if err := tx.Create(&cp).Error; err != nil {
			return err
		}
		out = cp
		return nil
	})
	return &out, err
}

func (r *gormClassicStudioRepository) DeleteSeriesAsset(ctx context.Context, seriesID, assetID uint64) (string, error) {
	var key string
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var asset models.ClassicSeriesAsset
		if err := tx.Where("id = ? AND series_id = ?", assetID, seriesID).First(&asset).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrClassicNotFound
			}
			return err
		}
		key = asset.R2Key
		return tx.Where("id = ? AND series_id = ?", assetID, seriesID).Delete(&models.ClassicSeriesAsset{}).Error
	})
	return key, err
}

func (r *gormClassicStudioRepository) CreateUploadSlides(ctx context.Context, episodeID uint64, items []UploadSlideCreateSpec) ([]models.ClassicPanel, error) {
	created := make([]models.ClassicPanel, 0, len(items))
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := prepareClassicEpisodeTx(tx, episodeID); err != nil {
			return err
		}
		var existing int64
		if err := tx.Model(&models.ClassicPanel{}).Where("episode_id = ?", episodeID).Count(&existing).Error; err != nil {
			return err
		}
		if existing+int64(len(items)) > int64(classic.Limits.MaxPanelsPerEpisode) {
			return ErrClassicPanelLimit
		}
		var maxPos int
		if err := tx.Model(&models.ClassicPanel{}).
			Select("COALESCE(MAX(position), 0)").
			Where("episode_id = ?", episodeID).
			Scan(&maxPos).Error; err != nil {
			return err
		}

		for idx, item := range items {
			pos := maxPos + idx + 1
			uid := uuid.NewString()
			keyCopy := item.R2Key
			panel := models.ClassicPanel{
				PanelUID:        uid,
				EpisodeID:       episodeID,
				Position:        pos,
				SourceKind:      "upload",
				Mode:            "image",
				Skin:            "upload_image",
				SchemaVersion:   classic.CurrentFormatVersion,
				DocJSON:         item.DocJSON,
				DocHash:         item.DocHash,
				RenderedDocHash: item.DocHash,
				RenderR2Key:     &keyCopy,
				RenderWidth:     item.Width,
				RenderHeight:    item.Height,
				RenderStatus:    models.RenderStatusRendered,
				CastRefs:        models.ClassicStringArray{},
			}
			if err := tx.Create(&panel).Error; err != nil {
				return err
			}

			type pageInsert struct {
				ID         uint64 `gorm:"column:id;primaryKey"`
				EpisodeID  uint64 `gorm:"column:episode_id"`
				PageNumber int    `gorm:"column:page_number"`
				ImageURL   string `gorm:"column:image_url"`
				PanelID    uint64 `gorm:"column:panel_id"`
				PanelUID   string `gorm:"column:panel_uid"`
				Width      int    `gorm:"column:width"`
				Height     int    `gorm:"column:height"`
				MimeType   string `gorm:"column:mime_type"`
			}
			mime := item.MIME
			if mime == "" {
				mime = "image/webp"
			}
			pageRow := pageInsert{
				EpisodeID:  episodeID,
				PageNumber: pos,
				ImageURL:   item.R2Key,
				PanelID:    panel.ID,
				PanelUID:   uid,
				Width:      item.Width,
				Height:     item.Height,
				MimeType:   mime,
			}
			if err := tx.Table("cnt_pages").Create(&pageRow).Error; err != nil {
				return err
			}
			pid := pageRow.ID
			if err := tx.Model(&models.ClassicPanel{}).Where("id = ?", panel.ID).Update("page_id", pid).Error; err != nil {
				return err
			}
			panel.PageID = &pid
			created = append(created, panel)
		}
		return nil
	})
	return created, err
}

func (r *gormClassicStudioRepository) CountActiveMediaRefs(ctx context.Context, r2Key string) (int64, error) {
	if r.db == nil || r2Key == "" {
		return 0, nil
	}
	var total int64
	err := r.db.WithContext(ctx).Raw(`
		SELECT
			(SELECT COUNT(*) FROM classic_series_assets WHERE r2_key = ?) +
			(SELECT COUNT(*) FROM cnt_pages p JOIN cnt_episodes e ON e.id = p.episode_id WHERE e.deleted_at IS NULL AND p.image_url = ?) +
			(SELECT COUNT(*) FROM classic_panels cp JOIN cnt_episodes e ON e.id = cp.episode_id WHERE e.deleted_at IS NULL AND cp.render_r2_key = ?)
	`, r2Key, r2Key, r2Key).Scan(&total).Error
	return total, err
}

func (r *gormClassicStudioRepository) RestorePanelsAtomic(ctx context.Context, seriesID, episodeID uint64, spec ClassicRestoreSpec) (*ClassicRestoreRepoResult, error) {
	var result ClassicRestoreRepoResult
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := prepareClassicEpisodeTx(tx, episodeID); err != nil {
			return err
		}

		// 1. Non-destructive upsert of characters (never deletes existing series cast; enforces max 40).
		if len(spec.Characters) > 0 {
			var existingChars []models.ClassicCharacter
			if err := tx.Where("series_id = ?", seriesID).Find(&existingChars).Error; err != nil {
				return err
			}
			existingKeys := make(map[string]bool, len(existingChars))
			for _, ec := range existingChars {
				existingKeys[ec.CharKey] = true
			}
			newCount := 0
			for _, c := range spec.Characters {
				if !existingKeys[c.CharKey] {
					existingKeys[c.CharKey] = true
					newCount++
				}
			}
			if len(existingChars)+newCount > classic.Limits.MaxCharactersPerSeries {
				return ErrClassicCharacterLimit
			}
			now := time.Now().UTC()
			for _, char := range spec.Characters {
				toSave := char
				toSave.ID = 0
				toSave.SeriesID = seriesID
				if err := tx.Clauses(clause.OnConflict{
					Columns: []clause.Column{{Name: "series_id"}, {Name: "char_key"}},
					DoUpdates: clause.Assignments(map[string]interface{}{
						"display_name":    toSave.DisplayName,
						"full_name":       toSave.FullName,
						"handle":          toSave.Handle,
						"avatar_r2_key":   toSave.AvatarR2Key,
						"avatar_crop":     toSave.AvatarCrop,
						"avatar_color":    toSave.AvatarColor,
						"role_color":      toSave.RoleColor,
						"role_tag":        toSave.RoleTag,
						"verified_tier":   toSave.VerifiedTier,
						"is_protagonist":  toSave.IsProtagonist,
						"gender":          toSave.Gender,
						"default_theme":   toSave.DefaultTheme,
						"contact_aliases": toSave.ContactAliases,
						"sort_order":      toSave.SortOrder,
						"updated_at":      now,
					}),
				}).Create(&toSave).Error; err != nil {
					return err
				}
			}
		}

		// 2. Replace or Append panels atomically.
		startPos := 0
		if spec.Mode == "replace" {
			var oldPanels []models.ClassicPanel
			if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
				Where("episode_id = ?", episodeID).
				Find(&oldPanels).Error; err != nil {
				return err
			}
			for _, op := range oldPanels {
				if op.RenderR2Key != nil && *op.RenderR2Key != "" {
					result.OldR2Keys = append(result.OldR2Keys, *op.RenderR2Key)
				}
			}
			if err := tx.Table("cnt_pages").
				Where("episode_id = ? AND panel_id IS NOT NULL", episodeID).
				Delete(nil).Error; err != nil {
				return err
			}
			if err := tx.Where("episode_id = ?", episodeID).Delete(&models.ClassicPanel{}).Error; err != nil {
				return err
			}

			epUpdates := map[string]interface{}{"updated_at": time.Now().UTC()}
			if spec.AspectRatio != "" {
				epUpdates["classic_aspect_ratio"] = spec.AspectRatio
			}
			if len(spec.Settings) > 0 {
				epUpdates["classic_settings"] = spec.Settings
			}
			if len(epUpdates) > 1 {
				if err := tx.Table("cnt_episodes").Where("id = ? AND deleted_at IS NULL", episodeID).Updates(epUpdates).Error; err != nil {
					return err
				}
			}
		} else {
			var existingCount int64
			if err := tx.Model(&models.ClassicPanel{}).Where("episode_id = ?", episodeID).Count(&existingCount).Error; err != nil {
				return err
			}
			if existingCount+int64(len(spec.Panels)) > int64(classic.Limits.MaxPanelsPerEpisode) {
				return ErrClassicPanelLimit
			}
			if err := tx.Model(&models.ClassicPanel{}).
				Select("COALESCE(MAX(position), 0)").
				Where("episode_id = ?", episodeID).
				Scan(&startPos).Error; err != nil {
				return err
			}
		}

		for idx, p := range spec.Panels {
			toCreate := models.ClassicPanel{
				PanelUID:        p.PanelUID,
				EpisodeID:       episodeID,
				Position:        startPos + idx + 1,
				SourceKind:      p.SourceKind,
				Mode:            p.Mode,
				Skin:            p.Skin,
				SchemaVersion:   p.SchemaVersion,
				DocJSON:         p.DocJSON,
				DocHash:         p.DocHash,
				RenderedDocHash: "",
				RenderR2Key:     nil,
				RenderChecksum:  nil,
				RenderWidth:     0,
				RenderHeight:    0,
				RenderStatus:    models.RenderStatusPending,
				RenderError:     nil,
				CastRefs:        p.CastRefs,
				PageID:          nil,
			}
			if toCreate.PanelUID == "" {
				toCreate.PanelUID = uuid.NewString()
			}
			if err := tx.Create(&toCreate).Error; err != nil {
				return err
			}
		}

		if err := tx.Where("episode_id = ?", episodeID).Order("position ASC, id ASC").Find(&result.Panels).Error; err != nil {
			return err
		}
		if err := tx.Where("series_id = ?", seriesID).Order("sort_order ASC, id ASC").Find(&result.Characters).Error; err != nil {
			return err
		}
		return nil
	})
	if err != nil {
		return nil, err
	}
	return &result, nil
}

// ─── In-Memory Reference Store (for unit & E2E tests) ───────────────────────

type InMemoryClassicStudioRepository struct {
	mu              sync.Mutex
	charSeq         uint64
	assetSeq        uint64
	panelSeq        uint64
	pageSeq         uint64
	chars           map[uint64]map[string]*models.ClassicCharacter
	assets          map[uint64][]*models.ClassicSeriesAsset
	epRatio         map[uint64]string
	epSettings      map[uint64]json.RawMessage
	panelsByUID     map[string]*models.ClassicPanel
	pagesByID       map[uint64]*models.Page
	RestoreFailHook func() error
}

func NewInMemoryClassicStudioRepository() *InMemoryClassicStudioRepository {
	return &InMemoryClassicStudioRepository{
		chars:       make(map[uint64]map[string]*models.ClassicCharacter),
		assets:      make(map[uint64][]*models.ClassicSeriesAsset),
		epRatio:     make(map[uint64]string),
		epSettings:  make(map[uint64]json.RawMessage),
		panelsByUID: make(map[string]*models.ClassicPanel),
		pagesByID:   make(map[uint64]*models.Page),
	}
}

func (m *InMemoryClassicStudioRepository) ListCharacters(_ context.Context, seriesID uint64) ([]models.ClassicCharacter, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	out := make([]models.ClassicCharacter, 0)
	for _, c := range m.chars[seriesID] {
		out = append(out, *c)
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].SortOrder != out[j].SortOrder {
			return out[i].SortOrder < out[j].SortOrder
		}
		return out[i].ID < out[j].ID
	})
	return out, nil
}

func (m *InMemoryClassicStudioRepository) UpsertCharacter(_ context.Context, char *models.ClassicCharacter) (*models.ClassicCharacter, []string, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.chars[char.SeriesID] == nil {
		m.chars[char.SeriesID] = make(map[string]*models.ClassicCharacter)
	}
	_, exists := m.chars[char.SeriesID][char.CharKey]
	if !exists && len(m.chars[char.SeriesID]) >= classic.Limits.MaxCharactersPerSeries {
		return nil, nil, ErrClassicCharacterLimit
	}
	cp := *char
	if !exists {
		m.charSeq++
		cp.ID = m.charSeq
	} else {
		cp.ID = m.chars[char.SeriesID][char.CharKey].ID
	}
	m.chars[char.SeriesID][char.CharKey] = &cp
	var stale []string
	if exists {
		stale = m.markStaleLocked(char.CharKey)
	}
	out := cp
	return &out, stale, nil
}

func (m *InMemoryClassicStudioRepository) UpdateCharacterAndMarkStale(_ context.Context, seriesID uint64, charKey string, updates map[string]interface{}) (*models.ClassicCharacter, []string, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	c, ok := m.chars[seriesID][charKey]
	if !ok {
		return nil, nil, ErrClassicNotFound
	}
	if v, ok := updates["display_name"].(string); ok {
		c.DisplayName = v
	}
	if v, ok := updates["handle"].(*string); ok {
		c.Handle = v
	}
	if v, ok := updates["avatar_r2_key"].(*string); ok {
		c.AvatarR2Key = v
	}
	if v, ok := updates["gender"].(string); ok {
		c.Gender = v
	}
	if v, ok := updates["default_theme"].(string); ok {
		c.DefaultTheme = v
	}
	if v, ok := updates["contact_aliases"].(json.RawMessage); ok {
		c.ContactAliases = v
	}
	stale := m.markStaleLocked(charKey)
	out := *c
	return &out, stale, nil
}

func (m *InMemoryClassicStudioRepository) DeleteCharacter(_ context.Context, seriesID uint64, charKey string) ([]string, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, ok := m.chars[seriesID][charKey]; !ok {
		return nil, ErrClassicNotFound
	}
	delete(m.chars[seriesID], charKey)
	return m.markStaleLocked(charKey), nil
}

func (m *InMemoryClassicStudioRepository) markStaleLocked(charKey string) []string {
	var stale []string
	for _, p := range m.panelsByUID {
		for _, ref := range p.CastRefs {
			if ref == charKey {
				p.RenderStatus = models.RenderStatusStale
				stale = append(stale, p.PanelUID)
				break
			}
		}
	}
	sort.Strings(stale)
	return stale
}

func (m *InMemoryClassicStudioRepository) GetEpisodeClassicMeta(_ context.Context, episodeID uint64) (string, json.RawMessage, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	ratio := m.epRatio[episodeID]
	if ratio == "" {
		ratio = classic.DefaultAspectRatio
	}
	settings := m.epSettings[episodeID]
	if len(settings) == 0 {
		settings = json.RawMessage("{}")
	}
	return ratio, settings, nil
}

func (m *InMemoryClassicStudioRepository) UpdateEpisodeClassicSettings(_ context.Context, episodeID uint64, aspectRatio string, settingsJSON json.RawMessage, markStale bool) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if aspectRatio != "" {
		m.epRatio[episodeID] = aspectRatio
	}
	if len(settingsJSON) > 0 {
		m.epSettings[episodeID] = settingsJSON
	}
	if markStale {
		for _, p := range m.panelsByUID {
			if p.EpisodeID == episodeID && p.RenderStatus == models.RenderStatusRendered {
				p.RenderStatus = models.RenderStatusStale
			}
		}
	}
	return nil
}

func (m *InMemoryClassicStudioRepository) ListPanels(_ context.Context, episodeID uint64) ([]models.ClassicPanel, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.listPanelsLocked(episodeID), nil
}

func (m *InMemoryClassicStudioRepository) listPanelsLocked(episodeID uint64) []models.ClassicPanel {
	out := make([]models.ClassicPanel, 0)
	for _, p := range m.panelsByUID {
		if p.EpisodeID == episodeID {
			out = append(out, *p)
		}
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].Position != out[j].Position {
			return out[i].Position < out[j].Position
		}
		return out[i].ID < out[j].ID
	})
	return out
}

func (m *InMemoryClassicStudioRepository) GetPanelByUID(_ context.Context, panelUID string) (*models.ClassicPanel, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	p, ok := m.panelsByUID[panelUID]
	if !ok {
		return nil, ErrClassicNotFound
	}
	cp := *p
	return &cp, nil
}

func (m *InMemoryClassicStudioRepository) CreatePanel(_ context.Context, panel *models.ClassicPanel) (*models.ClassicPanel, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if panel == nil {
		return nil, ErrClassicNotFound
	}
	if panel.ClientUID != nil && *panel.ClientUID != "" {
		for _, existing := range m.panelsByUID {
			if existing.EpisodeID == panel.EpisodeID && existing.ClientUID != nil && *existing.ClientUID == *panel.ClientUID {
				copy := *existing
				return &copy, nil
			}
		}
	}
	existing := m.listPanelsLocked(panel.EpisodeID)
	if len(existing) >= classic.Limits.MaxPanelsPerEpisode {
		return nil, ErrClassicPanelLimit
	}
	m.panelSeq++
	cp := *panel
	cp.ID = m.panelSeq
	if cp.PanelUID == "" {
		cp.PanelUID = uuid.NewString()
	}
	cp.Position = len(existing) + 1
	if cp.RenderStatus == "" {
		cp.RenderStatus = models.RenderStatusPending
	}
	m.panelsByUID[cp.PanelUID] = &cp
	out := cp
	return &out, nil
}

func (m *InMemoryClassicStudioRepository) UpdatePanel(_ context.Context, panelUID string, episodeID uint64, updates *models.ClassicPanel) (*models.ClassicPanel, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	cur, ok := m.panelsByUID[panelUID]
	if !ok || cur.EpisodeID != episodeID {
		return nil, ErrClassicNotFound
	}
	if updates.DocHash != cur.RenderedDocHash && cur.RenderedDocHash != "" {
		cur.RenderStatus = models.RenderStatusStale
	}
	cur.Mode = updates.Mode
	cur.Skin = updates.Skin
	cur.SourceKind = updates.SourceKind
	cur.SchemaVersion = updates.SchemaVersion
	cur.DocJSON = updates.DocJSON
	cur.DocHash = updates.DocHash
	cur.CastRefs = updates.CastRefs
	out := *cur
	return &out, nil
}

func (m *InMemoryClassicStudioRepository) DuplicatePanel(_ context.Context, panelUID string, episodeID uint64) (*models.ClassicPanel, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	orig, ok := m.panelsByUID[panelUID]
	if !ok || orig.EpisodeID != episodeID {
		return nil, ErrClassicNotFound
	}
	existing := m.listPanelsLocked(episodeID)
	if len(existing) >= classic.Limits.MaxPanelsPerEpisode {
		return nil, ErrClassicPanelLimit
	}
	for _, p := range m.panelsByUID {
		if p.EpisodeID == episodeID && p.Position > orig.Position {
			p.Position++
			if p.PageID != nil && m.pagesByID[*p.PageID] != nil {
				m.pagesByID[*p.PageID].PageNumber = p.Position
			}
		}
	}
	m.panelSeq++
	cp := *orig
	cp.ID = m.panelSeq
	cp.PanelUID = uuid.NewString()
	cp.Position = orig.Position + 1
	cp.PageID = nil
	cp.RenderR2Key = nil
	cp.RenderedDocHash = ""
	cp.RenderStatus = models.RenderStatusPending
	m.panelsByUID[cp.PanelUID] = &cp
	out := cp
	return &out, nil
}

func (m *InMemoryClassicStudioRepository) DeletePanel(_ context.Context, panelUID string, episodeID uint64) (string, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	p, ok := m.panelsByUID[panelUID]
	if !ok || p.EpisodeID != episodeID {
		return "", ErrClassicNotFound
	}
	var oldKey string
	if p.RenderR2Key != nil {
		oldKey = *p.RenderR2Key
	}
	if p.PageID != nil {
		delete(m.pagesByID, *p.PageID)
	}
	pos := p.Position
	delete(m.panelsByUID, panelUID)
	for _, rem := range m.panelsByUID {
		if rem.EpisodeID == episodeID && rem.Position > pos {
			rem.Position--
			if rem.PageID != nil && m.pagesByID[*rem.PageID] != nil {
				m.pagesByID[*rem.PageID].PageNumber = rem.Position
			}
		}
	}
	return oldKey, nil
}

func (m *InMemoryClassicStudioRepository) ReorderPanels(_ context.Context, episodeID uint64, orderedUIDs []string) ([]models.ClassicPanel, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	existing := m.listPanelsLocked(episodeID)
	if len(existing) != len(orderedUIDs) {
		return nil, ErrClassicInvalidReorder
	}
	seen := make(map[string]bool, len(orderedUIDs))
	for _, uid := range orderedUIDs {
		p, ok := m.panelsByUID[uid]
		if !ok || p.EpisodeID != episodeID || seen[uid] {
			return nil, ErrClassicInvalidReorder
		}
		seen[uid] = true
	}
	for idx, uid := range orderedUIDs {
		p := m.panelsByUID[uid]
		p.Position = idx + 1
		if p.PageID != nil && m.pagesByID[*p.PageID] != nil {
			m.pagesByID[*p.PageID].PageNumber = p.Position
		}
	}
	return m.listPanelsLocked(episodeID), nil
}

func (m *InMemoryClassicStudioRepository) CommitPanelRender(
	_ context.Context,
	episodeID uint64,
	panelUID, renderedDocHash, newR2Key, checksum, mime string,
	width, height int,
) (string, *models.ClassicPanel, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	p, ok := m.panelsByUID[panelUID]
	if !ok || p.EpisodeID != episodeID {
		return "", nil, ErrClassicNotFound
	}
	if p.DocHash != "" && renderedDocHash != "" && p.DocHash != renderedDocHash {
		return "", nil, ErrClassicHashMismatch
	}
	var oldKey string
	if p.RenderR2Key != nil && *p.RenderR2Key != "" && *p.RenderR2Key != newR2Key {
		oldKey = *p.RenderR2Key
	}
	if p.PageID == nil {
		m.pageSeq++
		pid := m.pageSeq
		p.PageID = &pid
	}
	uidCopy := p.PanelUID
	pidCopy := p.ID
	mimeCopy := mime
	m.pagesByID[*p.PageID] = &models.Page{
		ID:         *p.PageID,
		EpisodeID:  episodeID,
		PageNumber: p.Position,
		ImageURL:   newR2Key,
		PanelID:    &pidCopy,
		PanelUID:   &uidCopy,
		Width:      width,
		Height:     height,
		MimeType:   &mimeCopy,
	}
	keyCopy := newR2Key
	csCopy := checksum
	p.RenderedDocHash = renderedDocHash
	p.RenderR2Key = &keyCopy
	p.RenderChecksum = &csCopy
	p.RenderWidth = width
	p.RenderHeight = height
	p.RenderStatus = models.RenderStatusRendered
	p.RenderError = nil
	out := *p
	return oldKey, &out, nil
}

func (m *InMemoryClassicStudioRepository) FindUnrenderedPanels(_ context.Context, episodeID uint64) ([]UnrenderedPanelInfo, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	panels := m.listPanelsLocked(episodeID)
	var out []UnrenderedPanelInfo
	for _, p := range panels {
		if p.RenderStatus != models.RenderStatusRendered || p.RenderR2Key == nil || *p.RenderR2Key == "" || p.PageID == nil {
			out = append(out, UnrenderedPanelInfo{
				PanelUID:     p.PanelUID,
				Position:     p.Position,
				RenderStatus: p.RenderStatus,
			})
		}
	}
	return out, nil
}

// SnapshotPages exposes synchronized cnt_pages rows sorted by page_number for tests.
func (m *InMemoryClassicStudioRepository) SnapshotPages(episodeID uint64) []models.Page {
	m.mu.Lock()
	defer m.mu.Unlock()
	var out []models.Page
	for _, pg := range m.pagesByID {
		if pg.EpisodeID == episodeID {
			out = append(out, *pg)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].PageNumber < out[j].PageNumber })
	return out
}

func (m *InMemoryClassicStudioRepository) ListSeriesAssets(_ context.Context, seriesID uint64, assetType string) ([]models.ClassicSeriesAsset, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	var out []models.ClassicSeriesAsset
	for _, a := range m.assets[seriesID] {
		if assetType != "" && a.AssetType != assetType {
			continue
		}
		out = append(out, *a)
	}
	return out, nil
}

func (m *InMemoryClassicStudioRepository) CreateSeriesAsset(_ context.Context, asset *models.ClassicSeriesAsset) (*models.ClassicSeriesAsset, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if asset == nil || asset.SeriesID == 0 || asset.R2Key == "" {
		return nil, ErrClassicNotFound
	}
	if len(m.assets[asset.SeriesID]) >= 200 {
		return nil, ErrClassicAssetLimit
	}
	m.assetSeq++
	cp := *asset
	cp.ID = m.assetSeq
	m.assets[asset.SeriesID] = append(m.assets[asset.SeriesID], &cp)
	out := cp
	return &out, nil
}

func (m *InMemoryClassicStudioRepository) DeleteSeriesAsset(_ context.Context, seriesID, assetID uint64) (string, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	list := m.assets[seriesID]
	for idx, a := range list {
		if a.ID == assetID {
			key := a.R2Key
			m.assets[seriesID] = append(list[:idx], list[idx+1:]...)
			return key, nil
		}
	}
	return "", ErrClassicNotFound
}

func (m *InMemoryClassicStudioRepository) CreateUploadSlides(_ context.Context, episodeID uint64, items []UploadSlideCreateSpec) ([]models.ClassicPanel, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	existing := m.listPanelsLocked(episodeID)
	if len(existing)+len(items) > classic.Limits.MaxPanelsPerEpisode {
		return nil, ErrClassicPanelLimit
	}
	maxPos := len(existing)
	created := make([]models.ClassicPanel, 0, len(items))
	for idx, item := range items {
		m.panelSeq++
		m.pageSeq++
		pos := maxPos + idx + 1
		uid := uuid.NewString()
		keyCopy := item.R2Key
		pid := m.pageSeq
		mimeCopy := item.MIME
		if mimeCopy == "" {
			mimeCopy = "image/webp"
		}
		panel := models.ClassicPanel{
			ID:              m.panelSeq,
			PanelUID:        uid,
			EpisodeID:       episodeID,
			Position:        pos,
			SourceKind:      "upload",
			Mode:            "image",
			Skin:            "upload_image",
			SchemaVersion:   classic.CurrentFormatVersion,
			DocJSON:         item.DocJSON,
			DocHash:         item.DocHash,
			RenderedDocHash: item.DocHash,
			RenderR2Key:     &keyCopy,
			RenderWidth:     item.Width,
			RenderHeight:    item.Height,
			RenderStatus:    models.RenderStatusRendered,
			PageID:          &pid,
			CastRefs:        models.ClassicStringArray{},
		}
		m.panelsByUID[uid] = &panel
		panelIDCopy := panel.ID
		m.pagesByID[pid] = &models.Page{
			ID:         pid,
			EpisodeID:  episodeID,
			PageNumber: pos,
			ImageURL:   item.R2Key,
			PanelID:    &panelIDCopy,
			PanelUID:   &uid,
			Width:      item.Width,
			Height:     item.Height,
			MimeType:   &mimeCopy,
		}
		created = append(created, panel)
	}
	return created, nil
}

func (m *InMemoryClassicStudioRepository) CountActiveMediaRefs(_ context.Context, r2Key string) (int64, error) {
	if r2Key == "" {
		return 0, nil
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	var total int64
	for _, list := range m.assets {
		for _, a := range list {
			if a.R2Key == r2Key {
				total++
			}
		}
	}
	for _, p := range m.pagesByID {
		if p.ImageURL == r2Key {
			total++
		}
	}
	for _, cp := range m.panelsByUID {
		if cp.RenderR2Key != nil && *cp.RenderR2Key == r2Key {
			total++
		}
	}
	return total, nil
}

func (m *InMemoryClassicStudioRepository) MovePanelsToEpisode(_ context.Context, srcEpisodeID, dstEpisodeID uint64, panelUIDs []string, prepend bool) ([]models.ClassicPanel, int, error) {
	if srcEpisodeID == 0 || dstEpisodeID == 0 || srcEpisodeID == dstEpisodeID || len(panelUIDs) == 0 {
		return nil, 0, ErrClassicInvalidReorder
	}
	wantSet := make(map[string]bool, len(panelUIDs))
	for _, uid := range panelUIDs {
		if uid == "" || wantSet[uid] {
			return nil, 0, ErrClassicInvalidReorder
		}
		wantSet[uid] = true
	}

	m.mu.Lock()
	defer m.mu.Unlock()
	var srcPanels, dstPanels []*models.ClassicPanel
	for _, p := range m.panelsByUID {
		if p.EpisodeID == srcEpisodeID {
			srcPanels = append(srcPanels, p)
		} else if p.EpisodeID == dstEpisodeID {
			dstPanels = append(dstPanels, p)
		}
	}
	sort.Slice(srcPanels, func(i, j int) bool { return srcPanels[i].Position < srcPanels[j].Position })
	sort.Slice(dstPanels, func(i, j int) bool { return dstPanels[i].Position < dstPanels[j].Position })

	var moving, kept []*models.ClassicPanel
	for _, p := range srcPanels {
		if wantSet[p.PanelUID] {
			moving = append(moving, p)
		} else {
			kept = append(kept, p)
		}
	}
	if len(moving) == 0 {
		return nil, 0, ErrClassicNotFound
	}
	if len(dstPanels)+len(moving) > classic.Limits.MaxPanelsPerEpisode {
		return nil, 0, ErrClassicPanelLimit
	}

	var orderedDst []*models.ClassicPanel
	if prepend {
		orderedDst = append(orderedDst, moving...)
		orderedDst = append(orderedDst, dstPanels...)
	} else {
		orderedDst = append(orderedDst, dstPanels...)
		orderedDst = append(orderedDst, moving...)
	}
	for idx, p := range orderedDst {
		p.EpisodeID = dstEpisodeID
		p.Position = idx + 1
		if p.PageID != nil {
			if pg, ok := m.pagesByID[*p.PageID]; ok {
				pg.EpisodeID = dstEpisodeID
				pg.PageNumber = idx + 1
			}
		}
	}
	remaining := make([]models.ClassicPanel, 0, len(kept))
	for idx, p := range kept {
		p.Position = idx + 1
		if p.PageID != nil {
			if pg, ok := m.pagesByID[*p.PageID]; ok {
				pg.PageNumber = idx + 1
			}
		}
		remaining = append(remaining, *p)
	}
	return remaining, len(moving), nil
}

func (m *InMemoryClassicStudioRepository) RestorePanelsAtomic(_ context.Context, seriesID, episodeID uint64, spec ClassicRestoreSpec) (*ClassicRestoreRepoResult, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	// Snapshot full state for atomic rollback on any error.
	snapCharSeq := m.charSeq
	snapPanelSeq := m.panelSeq
	snapChars := make(map[string]*models.ClassicCharacter, len(m.chars[seriesID]))
	for k, v := range m.chars[seriesID] {
		cp := *v
		snapChars[k] = &cp
	}
	snapPanels := make(map[string]*models.ClassicPanel, len(m.panelsByUID))
	for k, v := range m.panelsByUID {
		cp := *v
		snapPanels[k] = &cp
	}
	snapPages := make(map[uint64]*models.Page, len(m.pagesByID))
	for k, v := range m.pagesByID {
		cp := *v
		snapPages[k] = &cp
	}
	snapRatio, hadRatio := m.epRatio[episodeID]
	snapSettings, hadSettings := m.epSettings[episodeID]

	rollback := func(err error) (*ClassicRestoreRepoResult, error) {
		m.charSeq = snapCharSeq
		m.panelSeq = snapPanelSeq
		m.chars[seriesID] = snapChars
		m.panelsByUID = snapPanels
		m.pagesByID = snapPages
		if hadRatio {
			m.epRatio[episodeID] = snapRatio
		} else {
			delete(m.epRatio, episodeID)
		}
		if hadSettings {
			m.epSettings[episodeID] = snapSettings
		} else {
			delete(m.epSettings, episodeID)
		}
		return nil, err
	}

	if m.chars[seriesID] == nil {
		m.chars[seriesID] = make(map[string]*models.ClassicCharacter)
	}
	for _, c := range spec.Characters {
		existing, exists := m.chars[seriesID][c.CharKey]
		if !exists && len(m.chars[seriesID]) >= classic.Limits.MaxCharactersPerSeries {
			return rollback(ErrClassicCharacterLimit)
		}
		cp := c
		cp.SeriesID = seriesID
		if !exists {
			m.charSeq++
			cp.ID = m.charSeq
		} else {
			cp.ID = existing.ID
		}
		m.chars[seriesID][cp.CharKey] = &cp
	}

	var oldR2Keys []string
	startPos := 0
	if spec.Mode == "replace" {
		for uid, p := range m.panelsByUID {
			if p.EpisodeID == episodeID {
				if p.RenderR2Key != nil && *p.RenderR2Key != "" {
					oldR2Keys = append(oldR2Keys, *p.RenderR2Key)
				}
				if p.PageID != nil {
					delete(m.pagesByID, *p.PageID)
				}
				delete(m.panelsByUID, uid)
			}
		}
		if spec.AspectRatio != "" {
			m.epRatio[episodeID] = spec.AspectRatio
		}
		if len(spec.Settings) > 0 {
			m.epSettings[episodeID] = spec.Settings
		}
	} else {
		existing := m.listPanelsLocked(episodeID)
		if len(existing)+len(spec.Panels) > classic.Limits.MaxPanelsPerEpisode {
			return rollback(ErrClassicPanelLimit)
		}
		for _, p := range existing {
			if p.Position > startPos {
				startPos = p.Position
			}
		}
	}

	for idx, p := range spec.Panels {
		m.panelSeq++
		uid := p.PanelUID
		if uid == "" {
			uid = uuid.NewString()
		}
		cp := models.ClassicPanel{
			ID:              m.panelSeq,
			PanelUID:        uid,
			EpisodeID:       episodeID,
			Position:        startPos + idx + 1,
			SourceKind:      p.SourceKind,
			Mode:            p.Mode,
			Skin:            p.Skin,
			SchemaVersion:   p.SchemaVersion,
			DocJSON:         p.DocJSON,
			DocHash:         p.DocHash,
			RenderedDocHash: "",
			RenderR2Key:     nil,
			RenderChecksum:  nil,
			RenderWidth:     0,
			RenderHeight:    0,
			RenderStatus:    models.RenderStatusPending,
			RenderError:     nil,
			CastRefs:        p.CastRefs,
			PageID:          nil,
		}
		m.panelsByUID[uid] = &cp
	}

	if m.RestoreFailHook != nil {
		if err := m.RestoreFailHook(); err != nil {
			return rollback(err)
		}
	}

	charsOut := make([]models.ClassicCharacter, 0, len(m.chars[seriesID]))
	for _, c := range m.chars[seriesID] {
		charsOut = append(charsOut, *c)
	}
	sort.Slice(charsOut, func(i, j int) bool {
		if charsOut[i].SortOrder != charsOut[j].SortOrder {
			return charsOut[i].SortOrder < charsOut[j].SortOrder
		}
		return charsOut[i].ID < charsOut[j].ID
	})

	return &ClassicRestoreRepoResult{
		Panels:     m.listPanelsLocked(episodeID),
		Characters: charsOut,
		OldR2Keys:  oldR2Keys,
	}, nil
}
