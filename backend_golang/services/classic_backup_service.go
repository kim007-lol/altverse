package services

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/classic"
	"aureader/backend/repositories"

	"github.com/google/uuid"
)

const (
	ClassicBackupVersion  = 1
	ClassicBackupMaxBytes = 5 * 1024 * 1024 // 5 MB
)

type ClassicBackupPanel struct {
	Mode       string          `json:"mode"`
	Skin       string          `json:"skin"`
	SourceKind string          `json:"source_kind"`
	DocJSON    json.RawMessage `json:"doc_json"`
}

type ClassicEpisodeBackup struct {
	BackupVersion      int                     `json:"backup_version"`
	ExportedAt         string                  `json:"exported_at"`
	SeriesTitle        string                  `json:"series_title"`
	EpisodeTitle       string                  `json:"episode_title"`
	EpisodeNumber      int                     `json:"episode_number"`
	ClassicAspectRatio string                  `json:"classic_aspect_ratio"`
	ClassicSettings    json.RawMessage         `json:"classic_settings"`
	Characters         []ClassicCharacterInput `json:"characters"`
	Panels             []ClassicBackupPanel    `json:"panels"`
}

type ClassicRestoreResult struct {
	RestoredPanelsCount     int                       `json:"restored_panels_count"`
	RestoredCharactersCount int                       `json:"restored_characters_count"`
	Mode                    string                    `json:"mode"`
	Panels                  []models.ClassicPanel     `json:"panels"`
	Characters              []models.ClassicCharacter `json:"characters"`
}

// ClassicBackupService exposes safe JSON export and atomic restore for AU Classic episodes.
type ClassicBackupService interface {
	ExportEpisodeBackup(ctx context.Context, episodeID, authorID uint64) (*ClassicEpisodeBackup, string, error)
	RestoreEpisodeBackup(ctx context.Context, episodeID, authorID uint64, rawPayload []byte, restoreMode string) (*ClassicRestoreResult, error)
}

func sanitizeBackupFilenamePart(raw string) string {
	clean := strings.Map(func(r rune) rune {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '-' || r == '_' {
			return r
		}
		return '-'
	}, strings.TrimSpace(raw))
	clean = strings.Trim(clean, "-")
	for strings.Contains(clean, "--") {
		clean = strings.ReplaceAll(clean, "--", "-")
	}
	return clean
}

func (s *classicStudioService) ExportEpisodeBackup(ctx context.Context, episodeID, authorID uint64) (*ClassicEpisodeBackup, string, error) {
	ep, series, err := s.verifyEpisodeOwner(episodeID, authorID)
	if err != nil {
		return nil, "", err
	}
	ratio, settings, err := s.repo.GetEpisodeClassicMeta(ctx, episodeID)
	if err != nil && !errors.Is(err, repositories.ErrClassicNotFound) {
		return nil, "", err
	}
	if ratio == "" {
		ratio = classic.DefaultAspectRatio
	}
	if len(settings) == 0 {
		settings = json.RawMessage("{}")
	}

	chars, err := s.repo.ListCharacters(ctx, ep.SeriesID)
	if err != nil {
		return nil, "", err
	}
	panels, err := s.repo.ListPanels(ctx, episodeID)
	if err != nil {
		return nil, "", err
	}

	outChars := make([]ClassicCharacterInput, len(chars))
	for i, c := range chars {
		outChars[i] = ClassicModelToInput(c)
	}

	outPanels := make([]ClassicBackupPanel, len(panels))
	for i, p := range panels {
		doc := copyRawJSON(p.DocJSON)
		if len(doc) == 0 {
			doc = json.RawMessage("{}")
		}
		outPanels[i] = ClassicBackupPanel{
			Mode:       p.Mode,
			Skin:       p.Skin,
			SourceKind: p.SourceKind,
			DocJSON:    doc,
		}
	}

	backup := &ClassicEpisodeBackup{
		BackupVersion:      ClassicBackupVersion,
		ExportedAt:         time.Now().UTC().Format(time.RFC3339),
		SeriesTitle:        series.Title,
		EpisodeTitle:       ep.Title,
		EpisodeNumber:      int(ep.EpisodeNumber),
		ClassicAspectRatio: ratio,
		ClassicSettings:    settings,
		Characters:         outChars,
		Panels:             outPanels,
	}

	safeEp := sanitizeBackupFilenamePart(ep.Title)
	if safeEp == "" {
		safeEp = fmt.Sprintf("episode-%d", episodeID)
	}
	filename := fmt.Sprintf("altverse-%s-backup.json", safeEp)
	return backup, filename, nil
}

func (s *classicStudioService) RestoreEpisodeBackup(
	ctx context.Context,
	episodeID, authorID uint64,
	rawPayload []byte,
	restoreMode string,
) (*ClassicRestoreResult, error) {
	ep, _, err := s.verifyEpisodeOwner(episodeID, authorID)
	if err != nil {
		return nil, err
	}

	// Guard 1: Payload size <= 5 MB
	trimmed := bytes.TrimSpace(rawPayload)
	if len(trimmed) == 0 {
		return nil, errorhandler.NewValidation("Payload backup JSON tidak boleh kosong.")
	}
	if len(trimmed) > ClassicBackupMaxBytes {
		return nil, errorhandler.NewValidation("Ukuran file backup melebihi batas maksimal 5 MB.")
	}

	// Guard 3: restoreMode defaults to "append"; only "append" or "replace" allowed.
	mode := strings.ToLower(strings.TrimSpace(restoreMode))
	if mode == "" {
		mode = "append"
	}
	if mode != "append" && mode != "replace" {
		return nil, errorhandler.NewValidation("Mode restore harus berupa append atau replace.")
	}

	// Guard 2: Valid JSON, backup_version == 1, len(panels) <= 100, len(characters) <= 40.
	var backup ClassicEpisodeBackup
	if err := json.Unmarshal(trimmed, &backup); err != nil {
		return nil, errorhandler.NewValidation("Format file backup JSON tidak valid.")
	}
	if backup.BackupVersion != ClassicBackupVersion {
		return nil, errorhandler.NewValidation("Versi backup tidak didukung. Hanya backup_version 1 yang diterima.")
	}
	if len(backup.Panels) > classic.Limits.MaxPanelsPerEpisode {
		return nil, errorhandler.NewValidation(fmt.Sprintf("Jumlah panel dalam backup melebihi batas maksimal %d panel.", classic.Limits.MaxPanelsPerEpisode))
	}
	if len(backup.Characters) > classic.Limits.MaxCharactersPerSeries {
		return nil, errorhandler.NewValidation(fmt.Sprintf("Jumlah karakter dalam backup melebihi batas maksimal %d karakter.", classic.Limits.MaxCharactersPerSeries))
	}

	// Validate optional aspect ratio & classic_settings before mutating any state.
	nextRatio := strings.TrimSpace(backup.ClassicAspectRatio)
	if nextRatio != "" {
		if _, ok := classic.ResolveAspectRatio(nextRatio); !ok {
			return nil, errorhandler.NewValidation("Rasio aspek dalam backup tidak valid. Pilihan: 4:5, 1:1, 3:4, 9:16.")
		}
	}
	if len(bytes.TrimSpace(backup.ClassicSettings)) > 0 {
		if err := validateClassicSettingsJSON(backup.ClassicSettings); err != nil {
			return nil, err
		}
	}

	// Guard 4: Validate EVERY character via normalizeCharInput BEFORE mutating state.
	normChars := make([]models.ClassicCharacter, 0, len(backup.Characters))
	seenCharKeys := make(map[string]bool, len(backup.Characters))
	for i, chIn := range backup.Characters {
		normCh, err := normalizeCharInput(chIn)
		if err != nil {
			return nil, errorhandler.NewValidation(fmt.Sprintf("Karakter backup #%d tidak valid: %s", i+1, err.Error()))
		}
		if seenCharKeys[normCh.CharKey] {
			continue
		}
		seenCharKeys[normCh.CharKey] = true
		normCh.SeriesID = ep.SeriesID
		normChars = append(normChars, *normCh)
	}

	// Guard 4 & 5: Validate EVERY panel via classic.ValidateAndNormalizePanel, strip old IDs/UIDs/R2 render keys, generate fresh UIDs.
	allowHideWM := s.isAuthorPro(authorID)
	offloader := s.mediaOffloader()
	normPanels := make([]models.ClassicPanel, 0, len(backup.Panels))
	for i, bp := range backup.Panels {
		norm, err := classic.ValidateAndNormalizePanel(ctx, classic.PanelInput{
			Mode:               bp.Mode,
			Skin:               bp.Skin,
			SourceKind:         bp.SourceKind,
			DocJSON:            bp.DocJSON,
			AllowHideWatermark: allowHideWM,
		}, offloader)
		if err != nil {
			return nil, errorhandler.NewValidation(fmt.Sprintf("Panel backup #%d ditolak: %s", i+1, err.Error()))
		}
		normPanels = append(normPanels, models.ClassicPanel{
			PanelUID:        uuid.NewString(),
			EpisodeID:       episodeID,
			SourceKind:      norm.SourceKind,
			Mode:            norm.Mode,
			Skin:            norm.Skin,
			SchemaVersion:   norm.SchemaVersion,
			DocJSON:         norm.DocJSON,
			DocHash:         norm.DocHash,
			RenderedDocHash: "",
			RenderR2Key:     nil,
			RenderStatus:    models.RenderStatusPending,
			CastRefs:        models.ClassicStringArray(norm.CastRefs),
			PageID:          nil,
		})
	}

	// Guard 6: Execute inside a single atomic DB transaction.
	repoRes, err := s.repo.RestorePanelsAtomic(ctx, ep.SeriesID, episodeID, repositories.ClassicRestoreSpec{
		Mode:        mode,
		AspectRatio: nextRatio,
		Settings:    backup.ClassicSettings,
		Characters:  normChars,
		Panels:      normPanels,
	})
	if err != nil {
		if errors.Is(err, repositories.ErrClassicPanelLimit) || errors.Is(err, repositories.ErrClassicCharacterLimit) {
			return nil, errorhandler.NewValidation(err.Error())
		}
		return nil, err
	}

	if s.mediaRepo != nil {
		for _, oldKey := range repoRes.OldR2Keys {
			if oldKey != "" {
				_, _, _ = s.mediaRepo.ReleaseRef(ctx, oldKey, 24*time.Hour)
			}
		}
	}
	s.invalidateMasterlist(ep.SeriesID)

	return &ClassicRestoreResult{
		RestoredPanelsCount:     len(normPanels),
		RestoredCharactersCount: len(normChars),
		Mode:                    mode,
		Panels:                  repoRes.Panels,
		Characters:              repoRes.Characters,
	}, nil
}
