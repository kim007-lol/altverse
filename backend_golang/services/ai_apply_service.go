package services

import (
	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/pkg/classic"
	"aureader/backend/pkg/modernau"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/repositories"
	"context"
	"encoding/json"
	"errors"
	"github.com/google/uuid"
	"strings"
	"time"
)

func (s *AIStudioService) compileOptions(ctx context.Context, snap *repositories.AICanvasSnapshot, current json.RawMessage, in AIStartInput, prefix string) (aiauthor.CompileOptions, error) {
	options := aiauthor.CompileOptions{InsertMode: in.InsertMode, AnchorSceneID: in.AnchorSceneID, AnchorChoiceIndex: in.AnchorChoiceIndex, IDPrefix: "ai_" + strings.ReplaceAll(prefix, "-", "")[:min(24, len(strings.ReplaceAll(prefix, "-", "")))], DefaultRatio: snap.Episode.ClassicAspectRatio, AllowedCast: map[string]bool{}, CastAliases: map[string]string{}, AllowedMedia: map[string]bool{}}
	for _, c := range snap.Cast {
		options.AllowedCast[c.CharKey] = true
		options.CastAliases[strings.ToLower(strings.TrimSpace(c.CharKey))] = c.CharKey
		if name := strings.ToLower(strings.TrimSpace(c.DisplayName)); name != "" {
			options.CastAliases[name] = c.CharKey
		}
		if c.Handle != nil {
			if h := strings.ToLower(strings.TrimPrefix(strings.TrimSpace(*c.Handle), "@")); h != "" {
				options.CastAliases[h] = c.CharKey
				options.CastAliases["@"+h] = c.CharKey
			}
		}
		if c.AvatarR2Key != nil {
			options.AllowedMedia[*c.AvatarR2Key] = true
		}
	}
	var doc map[string]any
	_ = json.Unmarshal(current, &doc)
	var addCharacters func(any)
	addCharacters = func(value any) {
		switch v := value.(type) {
		case map[string]any:
			for key, item := range v {
				if key == "id" || key == "key" || key == "char_key" {
					if id, ok := item.(string); ok {
						options.AllowedCast[id] = true
					}
				}
				if key == "owner" || key == "companion" {
					options.AllowedCast[key] = true
				}
				addCharacters(item)
			}
		case []any:
			for _, item := range v {
				addCharacters(item)
			}
		}
	}
	if phone, ok := doc["phone"].(map[string]any); ok {
		addCharacters(phone["characters"])
	}
	addMedia := func(ref string) {
		if strings.HasPrefix(ref, "https://") || strings.Contains(ref, "/") {
			if !strings.HasPrefix(ref, "data:") {
				options.AllowedMedia[ref] = true
			}
		}
	}
	for _, ref := range aiauthor.MediaReferences(doc) {
		addMedia(ref)
	}
	for _, p := range snap.Panels {
		var v any
		_ = json.Unmarshal(p.DocJSON, &v)
		for _, ref := range aiauthor.MediaReferences(v) {
			addMedia(ref)
		}
	}
	for _, p := range snap.Pages {
		addMedia(p.ImageURL)
	}
	var assets []models.ClassicSeriesAsset
	if snap.Series.AuType == "classic" {
		if err := s.repo.DB().WithContext(ctx).Where("series_id = ?", snap.Series.ID).Limit(200).Find(&assets).Error; err != nil {
			return options, err
		}
		for _, a := range assets {
			addMedia(a.R2Key)
		}
	}
	if s.storage != nil {
		for key := range options.AllowedMedia {
			if !strings.Contains(key, "://") {
				options.AllowedMedia[s.storage.PublicURL(key)] = true
			}
		}
	}
	return options, nil
}
func (s *AIStudioService) compile(ctx context.Context, snap *repositories.AICanvasSnapshot, proposal json.RawMessage, in AIStartInput, prefix string) ([]*classic.NormalizedPanel, json.RawMessage, error) {
	ex, current, err := s.native(ctx, snap)
	if err != nil {
		return nil, nil, err
	}
	opts, err := s.compileOptions(ctx, snap, current, in, prefix)
	if err != nil {
		return nil, nil, err
	}
	return compileAIProposal(snap, proposal, in, opts, ex, current)
}

// Pure contract validation also runs inside the router. Source/storage reads
// happen before the provider request, so an outage cannot taint route health.
func compileAIProposal(snap *repositories.AICanvasSnapshot, proposal json.RawMessage, in AIStartInput, opts aiauthor.CompileOptions, ex aiauthor.Extraction, current json.RawMessage) ([]*classic.NormalizedPanel, json.RawMessage, error) {
	if in.InsertMode == "replace_empty" && !ex.Empty {
		return nil, nil, aiConflict()
	}
	if snap.Series.AuType == "classic" {
		if in.TargetID != "" {
			for _, p := range snap.Panels {
				if p.PanelUID == in.TargetID {
					n, err := aiauthor.CompileInlineClassic(classic.PanelInput{Mode: p.Mode, Skin: p.Skin, SourceKind: p.SourceKind, DocJSON: p.DocJSON}, proposal, opts)
					if err != nil {
						return nil, nil, err
					}
					return []*classic.NormalizedPanel{n}, nil, nil
				}
			}
			return nil, nil, aiConflict()
		}
		panels, err := aiauthor.CompileClassic(proposal, opts)
		if err == nil && len(panels)+len(snap.Panels) > 100 {
			err = repositories.ErrClassicPanelLimit
		}
		return panels, nil, err
	}
	var result *aiauthor.CompileResult
	var err error
	if in.TargetID != "" {
		result, err = aiauthor.CompileInlineModern(current, proposal, in.TargetID, opts)
	} else {
		result, err = aiauthor.CompileModern(current, proposal, opts)
	}
	if err != nil {
		return nil, nil, err
	}
	doc, err := modernau.NormalizeDocument(result.Document)
	if err != nil {
		return nil, nil, err
	}
	phone, script := string(doc["phone"]), string(doc["script"])
	if err := validateModernSeriesQuota(&snap.Series.Author, &phone); err != nil {
		return nil, nil, err
	}
	if err := validateModernQuota(&snap.Series, &script); err != nil {
		return nil, nil, err
	}
	return nil, result.Document, nil
}

// StoreAuDocument gives each attempt a unique immutable object. It is safe to
// remove that attempt only after a known rollback or a different committed
// idempotency winner. Generic database errors may hide a successful commit.
func aiUnusedModernApply(change repositories.AIApplyChange, record *models.AIApply, err error) bool {
	if change.ModernRef == nil || strings.TrimSpace(*change.ModernRef) == "" {
		return false
	}
	if errors.Is(err, repositories.ErrAIConflict) {
		return true
	}
	return err == nil && record != nil && record.ID != "" && change.Record.ID != "" && record.ID != change.Record.ID
}

func (s *AIStudioService) Apply(ctx context.Context, author, episode uint64, in AIApplyInput) (map[string]any, error) {
	if !platformsettings.Current().AIStudioEnabled {
		return nil, aiError(503, "feature_disabled", "Bantuan AI sedang dinonaktifkan sementara. Draf tetap aman.")
	}
	if !aiRequestID.MatchString(in.RequestID) || in.ProposalID == "" || in.ExpectedSessionRevision == nil || in.ExpectedMemoryRevision == nil {
		return nil, aiConflict()
	}
	snap, err := s.owned(ctx, author, episode)
	if err != nil {
		return nil, err
	}
	if previous, e := s.repo.FindApply(ctx, author, episode, in.RequestID, in.ProposalID); e == nil {
		if previous.ProposalID != in.ProposalID {
			return nil, aiConflict()
		}
		state, err := s.State(ctx, author, episode)
		return map[string]any{"applied": !previous.Undone, "undo_id": previous.ID, "state": state}, err
	}
	m, row, payload, _, err := s.session(ctx, author, snap.Series.ID, episode)
	if err != nil {
		return nil, err
	}
	ex, _, err := s.native(ctx, snap)
	if err != nil {
		return nil, err
	}
	proposal := payload.Proposal
	if snap.Episode.IsExternalLink() || proposal == nil || proposal.ID != in.ProposalID || row.Revision != *in.ExpectedSessionRevision || m.Revision != *in.ExpectedMemoryRevision || aiSourceFingerprint(snap, ex) != in.ExpectedCanvasFingerprint || payload.ProposalCanvas != in.ExpectedCanvasFingerprint || payload.ProposalMemory != m.Revision {
		return nil, aiConflict()
	}
	contextHash, contextGuards, err := s.contextSources(ctx, author, snap.Series.ID, snap.Episode.EpisodeNumber)
	if err != nil {
		return nil, err
	}
	if contextHash != payload.ProposalContext {
		return nil, aiError(409, "source_changed", "Episode sebelumnya berubah. Periksa konteks lalu buat proposal baru.")
	}
	job, err := s.repo.Job(ctx, author, episode, proposal.ID)
	if err != nil || job.Status != "succeeded" {
		return nil, aiConflict()
	}
	var input aiJobInput
	if err := s.getJSON(ctx, aiScope(author, snap.Series.ID, episode), job.InputRef, &input); err != nil {
		return nil, err
	}
	if !proposal.matchesPlacement(in, input.Command.TargetID) {
		return nil, aiConflict()
	}
	panels, doc, err := s.compile(ctx, snap, proposal.Content, input.Command, proposal.ID)
	if err != nil {
		return nil, aiError(422, "invalid_output", "Proposal tidak sesuai draf atau batas paket saat ini. Muat ulang dan buat proposal baru.")
	}
	beforeRef, err := s.putJSON(ctx, aiScope(author, snap.Series.ID, episode), repositories.AIUndoSnapshot{ModernDraft: snap.Episode.ModernDraft, Panels: snap.Panels})
	if err != nil {
		return nil, err
	}
	scope := aiScope(author, snap.Series.ID, episode)
	cleanup := func() { _ = s.private.Delete(context.Background(), scope, beforeRef) }
	change := repositories.AIApplyChange{Record: models.AIApply{ID: uuid.NewString(), AuthorID: author, SeriesID: snap.Series.ID, EpisodeID: episode, RequestID: in.RequestID, ProposalID: proposal.ID, BeforeRef: beforeRef}, ExpectedCanvas: snap.Fingerprint(), ExpectedSession: row.Revision, ExpectedMemory: m.Revision, TargetPanelUID: input.Command.TargetID}
	change.ContextGuards = contextGuards
	if snap.Series.AuType == "modern" {
		if s.storage == nil {
			cleanup()
			return nil, aiError(503, "provider_unconfigured", "Penyimpanan studio belum tersedia.")
		}
		ref, _, err := s.storage.StoreAuDocument(ctx, "au-modern/studio", "ai-episode", string(doc), platformsettings.Current().Media())
		if err != nil {
			cleanup()
			return nil, err
		}
		change.ModernRef = &ref
		change.Validate = func(current *repositories.AICanvasSnapshot) error {
			var d modernau.Document
			if json.Unmarshal(doc, &d) != nil {
				return aiauthor.ErrInvalidOutput
			}
			phone, script := string(d["phone"]), string(d["script"])
			if err := validateModernSeriesQuota(&current.Series.Author, &phone); err != nil {
				return err
			}
			return validateModernQuota(&current.Series, &script)
		}
	} else {
		for i, p := range panels {
			uid := uuid.NewString()
			client := "ai:" + proposal.ID + ":" + string(rune('a'+i))
			change.Panels = append(change.Panels, &models.ClassicPanel{PanelUID: uid, ClientUID: &client, SourceKind: "studio", Mode: p.Mode, Skin: p.Skin, SchemaVersion: p.SchemaVersion, DocJSON: p.DocJSON, DocHash: p.DocHash, CastRefs: models.ClassicStringArray(p.CastRefs)})
		}
	}
	payload.Proposal = nil
	payload.ProposalCanvas = ""
	payload.ProposalMemory = 0
	sessionRef, err := s.putJSON(ctx, scope, payload)
	if err != nil {
		cleanup()
		return nil, err
	}
	change.SessionRef = sessionRef
	record, err := s.repo.Apply(ctx, change)
	if s.storage != nil && aiUnusedModernApply(change, record, err) {
		cleanupCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		s.storage.DeleteAuDocument(cleanupCtx, *change.ModernRef)
		cancel()
	}
	if err != nil {
		// Preserve possibly committed snapshots; durable private GC checks live
		// pointers before deleting an orphan after its grace period.
		if errors.Is(err, repositories.ErrAIConflict) {
			return nil, aiConflict()
		}
		return nil, err
	}
	state, err := s.State(ctx, author, episode)
	return map[string]any{"applied": true, "undo_id": record.ID, "state": state}, err
}
func sameAIChoice(a, b *int) bool { return a == nil && b == nil || a != nil && b != nil && *a == *b }

func (p *AIProposal) matchesPlacement(in AIApplyInput, storedTargetID string) bool {
	sameMode := p.InsertMode == in.InsertMode
	if storedTargetID != "" && (p.InsertMode == "" || p.InsertMode == "append") && (in.InsertMode == "" || in.InsertMode == "append") {
		sameMode = true
	}
	return sameMode && p.AnchorSceneID == in.AnchorSceneID && sameAIChoice(p.AnchorChoiceIndex, in.AnchorChoiceIndex)
}
func (s *AIStudioService) Undo(ctx context.Context, author, episode uint64, in AIUndoInput) (map[string]any, error) {
	if !aiRequestID.MatchString(in.RequestID) || in.UndoID == "" || in.ExpectedCanvasFingerprint == "" {
		return nil, aiConflict()
	}
	snap, err := s.owned(ctx, author, episode)
	if err != nil {
		return nil, err
	}
	record, err := s.repo.ApplyRecord(ctx, author, episode, in.UndoID)
	if err != nil {
		return nil, aiConflict()
	}
	if record.Undone {
		state, err := s.State(ctx, author, episode)
		return map[string]any{"undone": true, "state": state}, err
	}
	ex, _, err := s.native(ctx, snap)
	if err != nil {
		return nil, err
	}
	if aiSourceFingerprint(snap, ex) != in.ExpectedCanvasFingerprint || snap.Fingerprint() != record.AfterFingerprint {
		return nil, aiConflict()
	}
	_, row, payload, _, err := s.session(ctx, author, snap.Series.ID, episode)
	if err != nil {
		return nil, err
	}
	if row.LastApplyID != record.ID {
		return nil, aiConflict()
	}
	var before repositories.AIUndoSnapshot
	if err := s.getJSON(ctx, aiScope(author, snap.Series.ID, episode), record.BeforeRef, &before); err != nil {
		return nil, err
	}
	payload.Proposal = nil
	payload.ProposalCanvas = ""
	payload.ProposalMemory = 0
	ref, err := s.putJSON(ctx, aiScope(author, snap.Series.ID, episode), payload)
	if err != nil {
		return nil, err
	}
	if err := s.repo.Undo(ctx, record, snap.Fingerprint(), before, ref, row.Revision); err != nil {
		return nil, aiConflict()
	}
	state, err := s.State(ctx, author, episode)
	return map[string]any{"undone": true, "state": state}, err
}
