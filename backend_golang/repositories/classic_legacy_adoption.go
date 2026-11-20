package repositories

import (
	"aureader/backend/models"
	"aureader/backend/pkg/classic"
	"context"
	"encoding/json"
	"errors"
	"sort"

	"github.com/google/uuid"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

var errClassicPageLink = errors.New("tautan halaman Classic tidak konsisten; muat ulang studio sebelum melanjutkan")

// Native and AI mutations use the same parent-first lock order. The episode
// lock also serializes an empty canvas, where no panel row exists to lock yet.
func prepareClassicEpisodeTx(tx *gorm.DB, episodeID uint64) error {
	var ep models.Episode
	if err := tx.Select("id", "series_id").Where("id = ? AND deleted_at IS NULL", episodeID).First(&ep).Error; err != nil {
		return err
	}
	if err := lockClassicSeriesTx(tx, ep.SeriesID); err != nil {
		return err
	}
	if err := tx.Select("id", "series_id").Where("id = ? AND series_id = ? AND deleted_at IS NULL", episodeID, ep.SeriesID).Clauses(clause.Locking{Strength: "UPDATE"}).First(&ep).Error; err != nil {
		return err
	}
	return adoptClassicPagesLocked(tx, episodeID)
}

func lockClassicSeriesTx(tx *gorm.DB, seriesID uint64) error {
	var series models.Series
	return tx.Select("id").Where("id = ? AND deleted_at IS NULL", seriesID).Clauses(clause.Locking{Strength: "UPDATE"}).First(&series).Error
}

type classicAdoptionEntry struct {
	Panel models.ClassicPanel
	Page  *models.Page
	New   bool
}

// Merge by existing page order and panel position. On an overlapping legacy
// position, the existing reader page comes first; pending panels remain present.
// Existing page IDs/media and existing panel UIDs are never regenerated.
func classicAdoptionPlan(ctx context.Context, episodeID uint64, panels []models.ClassicPanel, pages []models.Page) ([]classicAdoptionEntry, bool, error) {
	byPage := map[uint64]int{}
	byID := map[uint64]int{}
	byUID := map[string]int{}
	for i, panel := range panels {
		byID[panel.ID], byUID[panel.PanelUID] = i, i
		if panel.PageID != nil {
			if _, exists := byPage[*panel.PageID]; exists {
				return nil, false, errClassicPageLink
			}
			byPage[*panel.PageID] = i
		}
	}
	entries := make([]classicAdoptionEntry, 0, len(panels)+len(pages))
	used := map[int]bool{}
	changed := false
	for i := range pages {
		page := &pages[i]
		index, found := byPage[page.ID]
		if !found && page.PanelID != nil {
			index, found = byID[*page.PanelID]
		}
		if !found && page.PanelUID != nil {
			index, found = byUID[*page.PanelUID]
		}
		entry := classicAdoptionEntry{Page: page, New: !found}
		if found {
			if used[index] || (panels[index].PageID != nil && *panels[index].PageID != page.ID) {
				return nil, false, errClassicPageLink
			}
			used[index] = true
			entry.Panel = panels[index]
			if entry.Panel.PageID == nil || page.PanelID == nil || *page.PanelID != entry.Panel.ID || page.PanelUID == nil || *page.PanelUID != entry.Panel.PanelUID || page.PageNumber != entry.Panel.Position {
				changed = true
			}
		} else {
			raw, _ := json.Marshal(map[string]any{"imageUrl": page.ImageURL, "caption": "", "effect": "none", "crop": map[string]float64{"x": 0, "y": 0, "zoom": 1}})
			norm, err := classic.ValidateAndNormalizePanel(ctx, classic.PanelInput{Mode: "image", Skin: "upload_image", SourceKind: "upload", DocJSON: raw}, nil)
			if err != nil {
				return nil, false, err
			}
			key, pageID := page.ImageURL, page.ID
			entry.Panel = models.ClassicPanel{EpisodeID: episodeID, PanelUID: uuid.NewString(), SourceKind: norm.SourceKind, Mode: norm.Mode, Skin: norm.Skin, SchemaVersion: norm.SchemaVersion, DocJSON: norm.DocJSON, DocHash: norm.DocHash, RenderedDocHash: norm.DocHash, RenderR2Key: &key, RenderWidth: page.Width, RenderHeight: page.Height, RenderStatus: models.RenderStatusRendered, CastRefs: models.ClassicStringArray{}, PageID: &pageID}
			changed = true
		}
		entries = append(entries, entry)
	}
	for i, panel := range panels {
		if !used[i] {
			entries = append(entries, classicAdoptionEntry{Panel: panel})
		}
	}
	sort.SliceStable(entries, func(i, j int) bool {
		left, right := entries[i].Panel.Position, entries[j].Panel.Position
		if entries[i].Page != nil {
			left = entries[i].Page.PageNumber
		}
		if entries[j].Page != nil {
			right = entries[j].Page.PageNumber
		}
		if left != right {
			return left < right
		}
		if (entries[i].Page == nil) != (entries[j].Page == nil) {
			return entries[i].Page != nil
		}
		return entries[i].Panel.ID < entries[j].Panel.ID
	})
	return entries, changed, nil
}

// Caller holds Series -> Episode UPDATE locks. Adoption updates only metadata:
// no object download/copy/delete, no new reader page, no media-ref increment.
func adoptClassicPagesLocked(tx *gorm.DB, episodeID uint64) error {
	var panels []models.ClassicPanel
	if err := tx.Where("episode_id = ?", episodeID).Order("position ASC, id ASC").Clauses(clause.Locking{Strength: "UPDATE"}).Find(&panels).Error; err != nil {
		return err
	}
	var pages []models.Page
	if err := tx.Where("episode_id = ?", episodeID).Order("page_number ASC, id ASC").Clauses(clause.Locking{Strength: "UPDATE"}).Find(&pages).Error; err != nil {
		return err
	}
	entries, changed, err := classicAdoptionPlan(tx.Statement.Context, episodeID, panels, pages)
	if err != nil || !changed {
		return err
	}
	maxPosition := 0
	for _, p := range panels {
		maxPosition = max(maxPosition, p.Position)
	}
	for _, p := range pages {
		maxPosition = max(maxPosition, p.PageNumber)
	}
	offset := maxPosition + len(entries) + 1
	if len(panels) > 0 {
		if err := tx.Exec("UPDATE classic_panels SET position = position + ? WHERE episode_id = ?", offset, episodeID).Error; err != nil {
			return err
		}
	}
	if len(pages) > 0 {
		if err := tx.Exec("UPDATE cnt_pages SET page_number = page_number + ? WHERE episode_id = ?", offset, episodeID).Error; err != nil {
			return err
		}
	}
	for i, entry := range entries {
		panel := entry.Panel
		panel.Position = i + 1
		if entry.New {
			if err := tx.Create(&panel).Error; err != nil {
				return err
			}
		} else {
			updates := map[string]any{"position": panel.Position}
			if entry.Page != nil {
				updates["page_id"] = entry.Page.ID
			}
			if err := tx.Model(&models.ClassicPanel{}).Where("id = ? AND episode_id = ?", panel.ID, episodeID).Updates(updates).Error; err != nil {
				return err
			}
		}
		if entry.Page != nil {
			if err := tx.Model(&models.Page{}).Where("id = ? AND episode_id = ?", entry.Page.ID, episodeID).Updates(map[string]any{"page_number": panel.Position, "panel_id": panel.ID, "panel_uid": panel.PanelUID}).Error; err != nil {
				return err
			}
		}
	}
	return nil
}
