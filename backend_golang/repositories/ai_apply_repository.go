package repositories

import (
	"aureader/backend/models"
	"aureader/backend/pkg/classic"
	"context"
	"errors"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
	"time"
)

type AIApplyChange struct {
	Record                          models.AIApply
	ExpectedCanvas                  string
	ExpectedSession, ExpectedMemory int64
	SessionRef                      string
	ModernRef                       *string
	Panels                          []*models.ClassicPanel
	TargetPanelUID                  string
	Validate                        func(*AICanvasSnapshot) error
	ContextGuards                   []AISourceGuard
}
type AIUndoSnapshot struct {
	ModernDraft *string               `json:"modern_draft"`
	Panels      []models.ClassicPanel `json:"panels"`
}

func (r *AIStudioRepository) Apply(ctx context.Context, change AIApplyChange) (*models.AIApply, error) {
	record := change.Record
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		snap, err := loadAICanvas(tx, record.AuthorID, record.EpisodeID, true)
		if err != nil {
			return err
		}
		if snap.Series.ID != record.SeriesID || snap.Episode.IsExternalLink() {
			return ErrAIConflict
		}
		var prior models.AIApply
		err = tx.Where("author_id = ? AND (request_id = ? OR (episode_id = ? AND proposal_id = ?))", record.AuthorID, record.RequestID, record.EpisodeID, record.ProposalID).First(&prior).Error
		if err == nil {
			if prior.ProposalID != record.ProposalID {
				return ErrAIConflict
			}
			record = prior
			return nil
		}
		if !errors.Is(err, gorm.ErrRecordNotFound) {
			return err
		}
		if snap.Fingerprint() != change.ExpectedCanvas {
			return ErrAIConflict
		}
		if err := checkAISourceGuards(tx, record.AuthorID, record.SeriesID, snap.Episode.EpisodeNumber, change.ContextGuards); err != nil {
			return err
		}
		var session models.AIEpisodeSession
		var memory models.AISeriesMemory
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("series_id = ? AND author_id = ? AND revision = ?", record.SeriesID, record.AuthorID, change.ExpectedMemory).First(&memory).Error; err != nil {
			return ErrAIConflict
		}
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("episode_id = ? AND author_id = ? AND revision = ?", record.EpisodeID, record.AuthorID, change.ExpectedSession).First(&session).Error; err != nil {
			return ErrAIConflict
		}
		if change.Validate != nil {
			// Lock and re-read the tier at the commit boundary. A concurrent
			// subscription downgrade must not authorize a stale Pro proposal.
			var user models.User
			if err := tx.Clauses(clause.Locking{Strength: "SHARE"}).Where("id = ? AND deleted_at IS NULL", record.AuthorID).First(&user).Error; err != nil {
				return err
			}
			snap.Series.Author = user
			if err := change.Validate(snap); err != nil {
				return err
			}
		}
		if snap.Series.AuType == "modern" {
			if change.ModernRef == nil || *change.ModernRef == "" {
				return ErrAIConflict
			}
			// Never touch modern_published, publication status, price or source mode.
			if err := tx.Model(&models.Episode{}).Where("id = ?", record.EpisodeID).Updates(map[string]any{"modern_draft": *change.ModernRef, "modern_revision": snap.Episode.ModernRevision + 1, "au_schema_version": 2}).Error; err != nil {
				return err
			}
		} else {
			if change.TargetPanelUID != "" {
				if len(change.Panels) != 1 {
					return ErrAIConflict
				}
				found := false
				for _, p := range snap.Panels {
					if p.PanelUID == change.TargetPanelUID {
						found = true
					}
				}
				if !found {
					return ErrAIConflict
				}
				p := change.Panels[0]
				if err := tx.Model(&models.ClassicPanel{}).Where("panel_uid = ? AND episode_id = ?", change.TargetPanelUID, record.EpisodeID).Updates(map[string]any{"mode": p.Mode, "skin": p.Skin, "source_kind": "studio", "doc_json": p.DocJSON, "doc_hash": p.DocHash, "cast_refs": p.CastRefs, "render_status": models.RenderStatusStale}).Error; err != nil {
					return err
				}
			} else {
				if len(snap.Panels)+len(change.Panels) > classic.Limits.MaxPanelsPerEpisode {
					return ErrClassicPanelLimit
				}
				maxPosition := 0
				for _, p := range snap.Panels {
					if p.Position > maxPosition {
						maxPosition = p.Position
					}
				}
				for i, p := range change.Panels {
					p.EpisodeID = record.EpisodeID
					p.Position = maxPosition + i + 1
					p.RenderStatus = models.RenderStatusPending
					if err := tx.Create(p).Error; err != nil {
						return err
					}
				}
			}
		}
		after, err := loadAICanvas(tx, record.AuthorID, record.EpisodeID, false)
		if err != nil {
			return err
		}
		record.AfterFingerprint = after.Fingerprint()
		if err := tx.Create(&record).Error; err != nil {
			return err
		}
		return tx.Model(&models.AIEpisodeSession{}).Where("episode_id = ? AND author_id = ? AND revision = ?", record.EpisodeID, record.AuthorID, change.ExpectedSession).Updates(map[string]any{"revision": change.ExpectedSession + 1, "stage": "applied", "payload_ref": change.SessionRef, "last_apply_id": record.ID}).Error
	})
	return &record, err
}
func (r *AIStudioRepository) ApplyRecord(ctx context.Context, author, episode uint64, id string) (*models.AIApply, error) {
	var out models.AIApply
	err := r.db.WithContext(ctx).Where("id = ? AND author_id = ? AND episode_id = ?", id, author, episode).First(&out).Error
	return &out, err
}
func (r *AIStudioRepository) FindApply(ctx context.Context, author, episode uint64, request, proposal string) (*models.AIApply, error) {
	var out models.AIApply
	err := r.db.WithContext(ctx).Where("author_id = ? AND episode_id = ? AND (request_id = ? OR proposal_id = ?)", author, episode, request, proposal).First(&out).Error
	return &out, err
}

func (r *AIStudioRepository) Undo(ctx context.Context, record *models.AIApply, expected string, before AIUndoSnapshot, sessionRef string, expectedSession int64) error {
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		snap, err := loadAICanvas(tx, record.AuthorID, record.EpisodeID, true)
		if err != nil {
			return err
		}
		var current models.AIApply
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND author_id = ? AND episode_id = ?", record.ID, record.AuthorID, record.EpisodeID).First(&current).Error; err != nil {
			return err
		}
		if current.Undone {
			return nil
		}
		var session models.AIEpisodeSession
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("episode_id = ? AND author_id = ? AND revision = ? AND last_apply_id = ?", record.EpisodeID, record.AuthorID, expectedSession, record.ID).First(&session).Error; err != nil {
			return ErrAIConflict
		}
		if snap.Fingerprint() != expected || expected != current.AfterFingerprint || snap.Episode.IsExternalLink() {
			return ErrAIConflict
		}
		if snap.Series.AuType == "modern" {
			if err := tx.Model(&models.Episode{}).Where("id = ?", record.EpisodeID).Updates(map[string]any{"modern_draft": before.ModernDraft, "modern_revision": snap.Episode.ModernRevision + 1}).Error; err != nil {
				return err
			}
		} else {
			originals := map[uint64]models.ClassicPanel{}
			for _, p := range before.Panels {
				originals[p.ID] = p
			}
			for _, p := range snap.Panels {
				old, exists := originals[p.ID]
				if !exists {
					// Apply only appends unrendered panels. A later render changes the
					// fingerprint and prevents undo, so reader pages are never deleted here.
					if p.PageID != nil || p.RenderR2Key != nil {
						return ErrAIConflict
					}
					if err := tx.Where("id = ? AND episode_id = ?", p.ID, record.EpisodeID).Delete(&models.ClassicPanel{}).Error; err != nil {
						return err
					}
				} else if err := tx.Model(&models.ClassicPanel{}).Where("id = ? AND episode_id = ?", p.ID, record.EpisodeID).Updates(map[string]any{"source_kind": old.SourceKind, "mode": old.Mode, "skin": old.Skin, "doc_json": old.DocJSON, "doc_hash": old.DocHash, "cast_refs": old.CastRefs, "render_status": old.RenderStatus}).Error; err != nil {
					return err
				}
			}
		}
		if err := tx.Model(&models.AIApply{}).Where("id = ?", current.ID).Update("undone", true).Error; err != nil {
			return err
		}
		q := tx.Model(&models.AIEpisodeSession{}).Where("episode_id = ? AND author_id = ? AND revision = ? AND last_apply_id = ?", record.EpisodeID, record.AuthorID, expectedSession, record.ID).Updates(map[string]any{"payload_ref": sessionRef, "last_apply_id": "", "stage": "blueprint_ready", "revision": gorm.Expr("revision + 1"), "updated_at": time.Now().UTC()})
		if q.Error != nil {
			return q.Error
		}
		if q.RowsAffected != 1 {
			return ErrAIConflict
		}
		return nil
	})
}
