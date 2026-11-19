package services

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"path"
	"strings"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/classic"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
)

type ClassicCharacterInput struct {
	CharKey       string          `json:"char_key"`
	DisplayName   string          `json:"display_name"`
	FullName      *string         `json:"full_name"`
	Handle        *string         `json:"handle"`
	AvatarR2Key   *string         `json:"avatar_r2_key"`
	AvatarCrop    json.RawMessage `json:"avatar_crop"`
	AvatarColor   string          `json:"avatar_color"`
	RoleColor     *string         `json:"role_color"`
	RoleTag       *string         `json:"role_tag"`
	VerifiedTier  string          `json:"verified_tier"`
	IsProtagonist bool            `json:"is_protagonist"`
	SortOrder     int             `json:"sort_order"`
}

type ClassicPanelCreateInput struct {
	ClientUID  string          `json:"client_uid,omitempty"`
	Mode       string          `json:"mode"`
	Skin       string          `json:"skin"`
	SourceKind string          `json:"source_kind"`
	DocJSON    json.RawMessage `json:"doc_json"`
}

type ClassicEpisodeSettingsInput struct {
	AspectRatio string          `json:"classic_aspect_ratio"`
	Settings    json.RawMessage `json:"classic_settings"`
}

type ClassicEpisodeStudioPayload struct {
	EpisodeID          uint64                    `json:"episode_id"`
	SeriesID           uint64                    `json:"series_id"`
	ClassicAspectRatio string                    `json:"classic_aspect_ratio"`
	ClassicSettings    json.RawMessage           `json:"classic_settings"`
	Characters         []models.ClassicCharacter `json:"characters"`
	Panels             []models.ClassicPanel     `json:"panels"`
}

type ClassicStudioService interface {
	ListCharacters(ctx context.Context, seriesID, authorID uint64) ([]models.ClassicCharacter, error)
	UpsertCharacter(ctx context.Context, seriesID, authorID uint64, in ClassicCharacterInput) (*models.ClassicCharacter, error)
	UpdateCharacter(ctx context.Context, seriesID, authorID uint64, charKey string, in ClassicCharacterInput) ([]string, error)
	DeleteCharacter(ctx context.Context, seriesID, authorID uint64, charKey string) ([]string, error)

	GetEpisodeStudio(ctx context.Context, episodeID, authorID uint64) (*ClassicEpisodeStudioPayload, error)
	UpdateEpisodeSettings(ctx context.Context, episodeID, authorID uint64, in ClassicEpisodeSettingsInput) error

	ListPanels(ctx context.Context, episodeID, authorID uint64) ([]models.ClassicPanel, error)
	CreatePanel(ctx context.Context, episodeID, authorID uint64, in ClassicPanelCreateInput) (*models.ClassicPanel, error)
	UpdatePanel(ctx context.Context, authorID uint64, panelUID string, in ClassicPanelCreateInput) (*models.ClassicPanel, error)
	DuplicatePanel(ctx context.Context, authorID uint64, panelUID string) (*models.ClassicPanel, error)
	DeletePanel(ctx context.Context, authorID uint64, panelUID string) error
	ReorderPanels(ctx context.Context, episodeID, authorID uint64, panelUIDs []string) ([]models.ClassicPanel, error)

	RenderUploadPanel(ctx context.Context, authorID uint64, panelUID, docHash, filename, declaredMIME string, slideBytes []byte) (*models.ClassicPanel, error)
	ExportEpisodeZip(ctx context.Context, episodeID, authorID uint64, w io.Writer) (string, error)

	ListSeriesAssets(ctx context.Context, seriesID, authorID uint64, assetType string) ([]models.ClassicSeriesAsset, error)
	UploadSeriesAsset(ctx context.Context, seriesID, authorID uint64, assetType string, charKey *string, label, filename, declaredMIME string, data []byte) (*models.ClassicSeriesAsset, error)
	DeleteSeriesAsset(ctx context.Context, seriesID, authorID, assetID uint64) error
	UploadEpisodeSlides(ctx context.Context, episodeID, authorID uint64, items []UploadSlideInput) ([]models.ClassicPanel, error)
}

type UploadSlideInput struct {
	R2Key    string `json:"r2_key" binding:"required"`
	Width    int    `json:"width"`
	Height   int    `json:"height"`
	MimeType string `json:"mime_type"`
	Caption  string `json:"caption"`
	Effect   string `json:"effect"`
}

type classicStudioService struct {
	repo                  repositories.ClassicStudioRepository
	seriesRepo            repositories.SeriesRepository
	epRepo                repositories.EpisodeRepository
	mediaRepo             repositories.MediaObjectRepository
	storage               *r2.Client
	templateStorage       modernDocumentStore
	masterlistInvalidator func(seriesID uint64)
}

func (s *classicStudioService) SetMasterlistInvalidator(fn func(seriesID uint64)) {
	s.masterlistInvalidator = fn
}

func (s *classicStudioService) invalidateMasterlist(seriesID uint64) {
	if s.masterlistInvalidator != nil && seriesID > 0 {
		s.masterlistInvalidator(seriesID)
	}
}

func NewClassicStudioService(
	repo repositories.ClassicStudioRepository,
	seriesRepo repositories.SeriesRepository,
	epRepo repositories.EpisodeRepository,
	mediaRepo repositories.MediaObjectRepository,
	storage *r2.Client,
) ClassicStudioService {
	return &classicStudioService{
		repo:            repo,
		seriesRepo:      seriesRepo,
		epRepo:          epRepo,
		mediaRepo:       mediaRepo,
		storage:         storage,
		templateStorage: storage,
	}
}

func (s *classicStudioService) verifySeriesOwner(seriesID, authorID uint64) (*models.Series, error) {
	if s.seriesRepo == nil {
		return nil, errorhandler.NewServiceUnavailable("layanan seri belum tersedia")
	}
	series, err := s.seriesRepo.FindByID(seriesID)
	if err != nil || series == nil {
		return nil, errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	if series.AuthorID != authorID {
		return nil, errorhandler.NewForbidden("")
	}
	if series.AuType != "classic" {
		return nil, errorhandler.NewValidation("Studio ini hanya tersedia untuk seri AU Classic. Buka AU Modern Studio untuk seri ini.")
	}
	return series, nil
}

func (s *classicStudioService) verifyEpisodeOwner(episodeID, authorID uint64) (*models.Episode, *models.Series, error) {
	if s.epRepo == nil {
		return nil, nil, errorhandler.NewServiceUnavailable("layanan episode belum tersedia")
	}
	ep, err := s.epRepo.FindByID(episodeID)
	if err != nil || ep == nil {
		return nil, nil, errorhandler.NewNotFound("Episode tidak ditemukan.")
	}
	series, err := s.verifySeriesOwner(ep.SeriesID, authorID)
	if err != nil {
		return nil, nil, err
	}
	return ep, series, nil
}

func (s *classicStudioService) mediaOffloader() classic.InlineMediaOffloader {
	if s.storage == nil {
		return nil
	}
	return func(ctx context.Context, filename, mimeType string, raw []byte) (string, error) {
		var reg r2.MediaDedupRegistry
		if s.mediaRepo != nil {
			reg = repositories.NewR2MediaDedupAdapter(s.mediaRepo)
		}
		_, key, _, _, err := s.storage.StoreProcessedDedup(ctx, "classic", filename, mimeType, raw, media.ClassicSlidePolicy(), reg, media.KindImage)
		return key, err
	}
}

func normalizeCharInput(in ClassicCharacterInput) (*models.ClassicCharacter, error) {
	key := classic.StripUnsafeControl(in.CharKey)
	name := classic.StripUnsafeControl(in.DisplayName)
	if key == "" || len(key) > 64 {
		return nil, errorhandler.NewValidation("char_key tidak valid (1-64 karakter).")
	}
	if name == "" || len([]rune(name)) > 120 {
		return nil, errorhandler.NewValidation("display_name wajib diisi (maksimal 120 karakter).")
	}
	if in.AvatarR2Key != nil && strings.TrimSpace(*in.AvatarR2Key) != "" {
		if err := media.ValidateSafeMediaRef(*in.AvatarR2Key); err != nil {
			return nil, errorhandler.NewValidation("Path avatar karakter tidak valid.")
		}
	}
	verified := strings.ToLower(strings.TrimSpace(in.VerifiedTier))
	switch verified {
	case "", "none", "blue", "gold", "grey":
		if verified == "" {
			verified = "none"
		}
	default:
		return nil, errorhandler.NewValidation("verified_tier harus none, blue, gold, atau grey.")
	}
	color := strings.TrimSpace(in.AvatarColor)
	if color == "" {
		color = "#38BDF8"
	}
	var fullName *string
	if in.FullName != nil {
		v := classic.StripUnsafeControl(*in.FullName)
		fullName = &v
	}
	var handle *string
	if in.Handle != nil {
		v := strings.TrimPrefix(classic.StripUnsafeControl(*in.Handle), "@")
		handle = &v
	}
	return &models.ClassicCharacter{
		CharKey:       key,
		DisplayName:   name,
		FullName:      fullName,
		Handle:        handle,
		AvatarR2Key:   in.AvatarR2Key,
		AvatarCrop:    in.AvatarCrop,
		AvatarColor:   color,
		RoleColor:     in.RoleColor,
		RoleTag:       in.RoleTag,
		VerifiedTier:  verified,
		IsProtagonist: in.IsProtagonist,
		SortOrder:     in.SortOrder,
	}, nil
}

func (s *classicStudioService) ListCharacters(ctx context.Context, seriesID, authorID uint64) ([]models.ClassicCharacter, error) {
	if _, err := s.verifySeriesOwner(seriesID, authorID); err != nil {
		return nil, err
	}
	return s.repo.ListCharacters(ctx, seriesID)
}

func (s *classicStudioService) UpsertCharacter(ctx context.Context, seriesID, authorID uint64, in ClassicCharacterInput) (*models.ClassicCharacter, error) {
	if _, err := s.verifySeriesOwner(seriesID, authorID); err != nil {
		return nil, err
	}
	char, err := normalizeCharInput(in)
	if err != nil {
		return nil, err
	}
	char.SeriesID = seriesID
	saved, _, err := s.repo.UpsertCharacter(ctx, char)
	if errors.Is(err, repositories.ErrClassicCharacterLimit) {
		return nil, errorhandler.NewValidation(err.Error())
	}
	if err == nil {
		s.invalidateMasterlist(seriesID)
	}
	return saved, err
}

func (s *classicStudioService) UpdateCharacter(ctx context.Context, seriesID, authorID uint64, charKey string, in ClassicCharacterInput) ([]string, error) {
	if _, err := s.verifySeriesOwner(seriesID, authorID); err != nil {
		return nil, err
	}
	in.CharKey = charKey
	char, err := normalizeCharInput(in)
	if err != nil {
		return nil, err
	}
	updates := map[string]interface{}{
		"display_name":   char.DisplayName,
		"full_name":      char.FullName,
		"handle":         char.Handle,
		"avatar_r2_key":  char.AvatarR2Key,
		"avatar_crop":    char.AvatarCrop,
		"avatar_color":   char.AvatarColor,
		"role_color":     char.RoleColor,
		"role_tag":       char.RoleTag,
		"verified_tier":  char.VerifiedTier,
		"is_protagonist": char.IsProtagonist,
		"sort_order":     char.SortOrder,
	}
	_, staleUIDs, err := s.repo.UpdateCharacterAndMarkStale(ctx, seriesID, charKey, updates)
	if errors.Is(err, repositories.ErrClassicNotFound) {
		return nil, errorhandler.NewNotFound("Karakter tidak ditemukan.")
	}
	if err == nil {
		s.invalidateMasterlist(seriesID)
	}
	return staleUIDs, err
}

func (s *classicStudioService) DeleteCharacter(ctx context.Context, seriesID, authorID uint64, charKey string) ([]string, error) {
	if _, err := s.verifySeriesOwner(seriesID, authorID); err != nil {
		return nil, err
	}
	staleUIDs, err := s.repo.DeleteCharacter(ctx, seriesID, charKey)
	if errors.Is(err, repositories.ErrClassicNotFound) {
		return nil, errorhandler.NewNotFound("Karakter tidak ditemukan.")
	}
	if err == nil {
		s.invalidateMasterlist(seriesID)
	}
	return staleUIDs, err
}

func (s *classicStudioService) GetEpisodeStudio(ctx context.Context, episodeID, authorID uint64) (*ClassicEpisodeStudioPayload, error) {
	ep, _, err := s.verifyEpisodeOwner(episodeID, authorID)
	if err != nil {
		return nil, err
	}
	ratio, settings, err := s.repo.GetEpisodeClassicMeta(ctx, episodeID)
	if err != nil && !errors.Is(err, repositories.ErrClassicNotFound) {
		return nil, err
	}
	chars, err := s.repo.ListCharacters(ctx, ep.SeriesID)
	if err != nil {
		return nil, err
	}
	panels, err := s.repo.ListPanels(ctx, episodeID)
	if err != nil {
		return nil, err
	}
	return &ClassicEpisodeStudioPayload{
		EpisodeID:          episodeID,
		SeriesID:           ep.SeriesID,
		ClassicAspectRatio: ratio,
		ClassicSettings:    settings,
		Characters:         chars,
		Panels:             panels,
	}, nil
}

func (s *classicStudioService) UpdateEpisodeSettings(ctx context.Context, episodeID, authorID uint64, in ClassicEpisodeSettingsInput) error {
	ep, _, err := s.verifyEpisodeOwner(episodeID, authorID)
	if err != nil {
		return err
	}
	curRatio, _, err := s.repo.GetEpisodeClassicMeta(ctx, episodeID)
	if err != nil && !errors.Is(err, repositories.ErrClassicNotFound) {
		return err
	}
	nextRatio := strings.TrimSpace(in.AspectRatio)
	if nextRatio != "" {
		if _, ok := classic.ResolveAspectRatio(nextRatio); !ok {
			return errorhandler.NewValidation("Rasio aspek classic tidak valid. Pilihan: 4:5, 1:1, 3:4, 9:16.")
		}
	}
	if len(in.Settings) > 0 {
		var settingsObj map[string]interface{}
		if err := json.Unmarshal(in.Settings, &settingsObj); err != nil {
			return errorhandler.NewValidation("classic_settings harus berupa objek JSON yang valid.")
		}
		if len(in.Settings) > 65536 {
			return errorhandler.NewValidation("classic_settings melebihi ukuran maksimal 64 KB.")
		}
		if rawTpls, has := settingsObj["panel_templates"]; has && rawTpls != nil {
			tplList, isArr := rawTpls.([]interface{})
			if !isArr {
				return errorhandler.NewValidation("panel_templates harus berupa daftar array.")
			}
			if len(tplList) > 12 {
				return errorhandler.NewValidation("Maksimal 12 template panel per seri.")
			}
			for _, item := range tplList {
				tplMap, ok := item.(map[string]interface{})
				if !ok {
					return errorhandler.NewValidation("Format template panel tidak valid.")
				}
				skin, _ := tplMap["skin"].(string)
				mode, _ := tplMap["mode"].(string)
				if classic.IsBannedSkin(skin) || classic.IsBannedSkin(mode) {
					return errorhandler.NewValidation("Template panel tidak boleh memakai skin terlarang.")
				}
			}
		}
	}
	markStale := nextRatio != "" && nextRatio != curRatio
	if err := s.repo.UpdateEpisodeClassicSettings(ctx, episodeID, nextRatio, in.Settings, markStale); err != nil {
		return err
	}
	s.invalidateMasterlist(ep.SeriesID)
	return nil
}

func (s *classicStudioService) ListPanels(ctx context.Context, episodeID, authorID uint64) ([]models.ClassicPanel, error) {
	if _, _, err := s.verifyEpisodeOwner(episodeID, authorID); err != nil {
		return nil, err
	}
	return s.repo.ListPanels(ctx, episodeID)
}

func (s *classicStudioService) CreatePanel(ctx context.Context, episodeID, authorID uint64, in ClassicPanelCreateInput) (*models.ClassicPanel, error) {
	clientUID := strings.TrimSpace(in.ClientUID)
	if len(clientUID) > 128 {
		return nil, errorhandler.NewValidation("Identitas panel terlalu panjang.")
	}
	for _, ch := range clientUID {
		if !(ch >= 'a' && ch <= 'z' || ch >= 'A' && ch <= 'Z' || ch >= '0' && ch <= '9' || ch == '-' || ch == '_' || ch == ':') {
			return nil, errorhandler.NewValidation("Identitas panel tidak valid.")
		}
	}
	ep, _, err := s.verifyEpisodeOwner(episodeID, authorID)
	if err != nil {
		return nil, err
	}
	norm, err := classic.ValidateAndNormalizePanel(ctx, classic.PanelInput{
		Mode:       in.Mode,
		Skin:       in.Skin,
		SourceKind: in.SourceKind,
		DocJSON:    in.DocJSON,
	}, s.mediaOffloader())
	if err != nil {
		return nil, errorhandler.NewValidation(err.Error())
	}
	created, err := s.repo.CreatePanel(ctx, &models.ClassicPanel{
		ClientUID:     emptyToNil(clientUID),
		EpisodeID:     episodeID,
		SourceKind:    norm.SourceKind,
		Mode:          norm.Mode,
		Skin:          norm.Skin,
		SchemaVersion: norm.SchemaVersion,
		DocJSON:       norm.DocJSON,
		DocHash:       norm.DocHash,
		CastRefs:      models.ClassicStringArray(norm.CastRefs),
		RenderStatus:  models.RenderStatusPending,
	})
	if errors.Is(err, repositories.ErrClassicPanelLimit) {
		return nil, errorhandler.NewValidation(err.Error())
	}
	if err == nil {
		s.invalidateMasterlist(ep.SeriesID)
	}
	return created, err
}

func (s *classicStudioService) UpdatePanel(ctx context.Context, authorID uint64, panelUID string, in ClassicPanelCreateInput) (*models.ClassicPanel, error) {
	panel, err := s.repo.GetPanelByUID(ctx, panelUID)
	if err != nil {
		if errors.Is(err, repositories.ErrClassicNotFound) {
			return nil, errorhandler.NewNotFound("Panel tidak ditemukan.")
		}
		return nil, err
	}
	ep, _, err := s.verifyEpisodeOwner(panel.EpisodeID, authorID)
	if err != nil {
		return nil, err
	}
	norm, err := classic.ValidateAndNormalizePanel(ctx, classic.PanelInput{
		Mode:       in.Mode,
		Skin:       in.Skin,
		SourceKind: in.SourceKind,
		DocJSON:    in.DocJSON,
	}, s.mediaOffloader())
	if err != nil {
		return nil, errorhandler.NewValidation(err.Error())
	}
	updated, err := s.repo.UpdatePanel(ctx, panelUID, panel.EpisodeID, &models.ClassicPanel{
		SourceKind:    norm.SourceKind,
		Mode:          norm.Mode,
		Skin:          norm.Skin,
		SchemaVersion: norm.SchemaVersion,
		DocJSON:       norm.DocJSON,
		DocHash:       norm.DocHash,
		CastRefs:      models.ClassicStringArray(norm.CastRefs),
	})
	if err == nil {
		s.invalidateMasterlist(ep.SeriesID)
	}
	return updated, err
}

func (s *classicStudioService) DuplicatePanel(ctx context.Context, authorID uint64, panelUID string) (*models.ClassicPanel, error) {
	panel, err := s.repo.GetPanelByUID(ctx, panelUID)
	if err != nil {
		if errors.Is(err, repositories.ErrClassicNotFound) {
			return nil, errorhandler.NewNotFound("Panel tidak ditemukan.")
		}
		return nil, err
	}
	ep, _, err := s.verifyEpisodeOwner(panel.EpisodeID, authorID)
	if err != nil {
		return nil, err
	}
	dup, err := s.repo.DuplicatePanel(ctx, panelUID, panel.EpisodeID)
	if errors.Is(err, repositories.ErrClassicPanelLimit) {
		return nil, errorhandler.NewValidation(err.Error())
	}
	if err == nil {
		s.invalidateMasterlist(ep.SeriesID)
	}
	return dup, err
}

func (s *classicStudioService) DeletePanel(ctx context.Context, authorID uint64, panelUID string) error {
	panel, err := s.repo.GetPanelByUID(ctx, panelUID)
	if err != nil {
		if errors.Is(err, repositories.ErrClassicNotFound) {
			return errorhandler.NewNotFound("Panel tidak ditemukan.")
		}
		return err
	}
	ep, _, err := s.verifyEpisodeOwner(panel.EpisodeID, authorID)
	if err != nil {
		return err
	}
	oldKey, err := s.repo.DeletePanel(ctx, panelUID, panel.EpisodeID)
	if err != nil {
		return err
	}
	if s.mediaRepo != nil && oldKey != "" {
		_, _, _ = s.mediaRepo.ReleaseRef(ctx, oldKey, 24*time.Hour)
	}
	s.invalidateMasterlist(ep.SeriesID)
	return nil
}

func (s *classicStudioService) ReorderPanels(ctx context.Context, episodeID, authorID uint64, panelUIDs []string) ([]models.ClassicPanel, error) {
	ep, _, err := s.verifyEpisodeOwner(episodeID, authorID)
	if err != nil {
		return nil, err
	}
	panels, err := s.repo.ReorderPanels(ctx, episodeID, panelUIDs)
	if errors.Is(err, repositories.ErrClassicInvalidReorder) {
		return nil, errorhandler.NewValidation(err.Error())
	}
	if err == nil {
		s.invalidateMasterlist(ep.SeriesID)
	}
	return panels, err
}

func (s *classicStudioService) RenderUploadPanel(
	ctx context.Context,
	authorID uint64,
	panelUID, docHash, filename, declaredMIME string,
	slideBytes []byte,
) (*models.ClassicPanel, error) {
	if s.storage == nil {
		return nil, errorhandler.NewServiceUnavailable("penyimpanan objek (R2) belum dikonfigurasi")
	}
	panel, err := s.repo.GetPanelByUID(ctx, panelUID)
	if err != nil {
		if errors.Is(err, repositories.ErrClassicNotFound) {
			return nil, errorhandler.NewNotFound("Panel tidak ditemukan.")
		}
		return nil, err
	}
	ep, _, err := s.verifyEpisodeOwner(panel.EpisodeID, authorID)
	if err != nil {
		return nil, err
	}
	if docHash == "" || (panel.DocHash != "" && docHash != panel.DocHash) {
		return nil, errorhandler.NewValidation("doc_hash panel tidak cocok atau kedaluwarsa. Simpan lalu render ulang panel ini.")
	}
	policy := media.ClassicSlidePolicy()
	if len(slideBytes) == 0 || len(slideBytes) > int(policy.MaxImageBytes) {
		return nil, errorhandler.NewValidation(fmt.Sprintf("ukuran slide wajib > 0 dan <= %d byte", policy.MaxImageBytes))
	}

	ratio, _, err := s.repo.GetEpisodeClassicMeta(ctx, panel.EpisodeID)
	if err != nil && !errors.Is(err, repositories.ErrClassicNotFound) {
		return nil, err
	}
	spec, _ := classic.ResolveAspectRatio(ratio)

	var reg r2.MediaDedupRegistry
	if s.mediaRepo != nil {
		reg = repositories.NewR2MediaDedupAdapter(s.mediaRepo)
	}
	_, key, rep, _, err := s.storage.StoreProcessedDedup(
		ctx, "classic", filename, declaredMIME, slideBytes, policy, reg, media.KindImage,
	)
	if err != nil {
		return nil, errorhandler.NewValidation(fmt.Sprintf("file slide ditolak: %v", err))
	}

	if rep.Width != spec.Width || rep.Height != spec.Height {
		if s.mediaRepo != nil {
			_, _, _ = s.mediaRepo.ReleaseRef(ctx, key, 24*time.Hour)
		} else {
			_ = s.storage.Delete(ctx, key)
		}
		return nil, errorhandler.NewValidation(
			fmt.Sprintf("dimensi slide harus %dx%d px (rasio %s), terdeteksi %dx%d px",
				spec.Width, spec.Height, ratio, rep.Width, rep.Height),
		)
	}

	sum := sha256.Sum256(slideBytes)
	checksum := hex.EncodeToString(sum[:])

	oldKey, updated, err := s.repo.CommitPanelRender(
		ctx, panel.EpisodeID, panelUID, docHash, key, checksum, rep.MIME, rep.Width, rep.Height,
	)
	if err != nil {
		if s.mediaRepo != nil {
			_, _, _ = s.mediaRepo.ReleaseRef(ctx, key, 24*time.Hour)
		}
		if errors.Is(err, repositories.ErrClassicHashMismatch) {
			return nil, errorhandler.NewValidation(err.Error())
		}
		return nil, err
	}
	if s.mediaRepo != nil && oldKey != "" && oldKey != key {
		_, _, _ = s.mediaRepo.ReleaseRef(ctx, oldKey, 24*time.Hour)
	}
	s.invalidateMasterlist(ep.SeriesID)
	return updated, nil
}

func (s *classicStudioService) ExportEpisodeZip(ctx context.Context, episodeID, authorID uint64, w io.Writer) (string, error) {
	if s.storage == nil {
		return "", errorhandler.NewServiceUnavailable("penyimpanan objek (R2) belum dikonfigurasi")
	}
	ep, _, err := s.verifyEpisodeOwner(episodeID, authorID)
	if err != nil {
		return "", err
	}
	panels, err := s.repo.ListPanels(ctx, episodeID)
	if err != nil {
		return "", err
	}
	if len(panels) == 0 {
		return "", errorhandler.NewValidation("Belum ada panel untuk diekspor.")
	}

	slides := make([]classic.ZipSlide, 0, len(panels))
	for _, p := range panels {
		if p.RenderStatus != models.RenderStatusRendered || p.RenderR2Key == nil || *p.RenderR2Key == "" {
			return "", errorhandler.NewValidation(fmt.Sprintf("Panel #%d belum selesai dirender.", p.Position))
		}
		r2Key := *p.RenderR2Key
		ext := path.Ext(r2Key)
		if ext == "" {
			ext = ".webp"
		}
		slides = append(slides, classic.ZipSlide{
			Position: p.Position,
			Ext:      ext,
			Open: func() (io.ReadCloser, error) {
				st, openErr := s.storage.Open(ctx, r2Key, 0, 0)
				if openErr != nil {
					return nil, openErr
				}
				return st.Body, nil
			},
		})
	}

	safeName := strings.Map(func(r rune) rune {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '-' || r == '_' {
			return r
		}
		return '-'
	}, strings.TrimSpace(ep.Title))
	if safeName == "" {
		safeName = fmt.Sprintf("episode-%d", episodeID)
	}
	filename := fmt.Sprintf("altverse-%s-slides.zip", safeName)
	return filename, classic.WriteEpisodeZipStream(w, slides)
}

func normalizeAssetType(raw string) (string, error) {
	t := strings.ToLower(strings.TrimSpace(raw))
	if t == "" {
		return "scene", nil
	}
	switch t {
	case "character", "scene", "prop", "sticker", "backdrop":
		return t, nil
	default:
		return "", errorhandler.NewValidation("asset_type tidak valid (character, scene, prop, sticker, backdrop).")
	}
}

func normalizePhotoEffectName(raw string) string {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case "flashback_sepia", "film_grain", "cold_blue":
		return strings.ToLower(strings.TrimSpace(raw))
	default:
		return "none"
	}
}

func isSafeUploadSlideKey(p string) bool {
	if p == "" || len(p) > 512 {
		return false
	}
	if strings.Contains(p, "..") || strings.ContainsAny(p, "?#\\") {
		return false
	}
	if strings.Contains(p, "://") || strings.Contains(p, ":") {
		return false
	}
	if !strings.HasPrefix(p, "episodes/") && !strings.HasPrefix(p, "classic/") {
		return false
	}
	switch strings.ToLower(path.Ext(p)) {
	case ".jpg", ".jpeg", ".png", ".webp", ".gif", ".avif":
		return true
	default:
		return false
	}
}

func (s *classicStudioService) ListSeriesAssets(ctx context.Context, seriesID, authorID uint64, assetType string) ([]models.ClassicSeriesAsset, error) {
	if _, err := s.verifySeriesOwner(seriesID, authorID); err != nil {
		return nil, err
	}
	filter := ""
	if strings.TrimSpace(assetType) != "" {
		norm, err := normalizeAssetType(assetType)
		if err != nil {
			return nil, err
		}
		filter = norm
	}
	return s.repo.ListSeriesAssets(ctx, seriesID, filter)
}

func (s *classicStudioService) UploadSeriesAsset(
	ctx context.Context,
	seriesID, authorID uint64,
	assetType string,
	charKey *string,
	label, filename, declaredMIME string,
	data []byte,
) (*models.ClassicSeriesAsset, error) {
	if _, err := s.verifySeriesOwner(seriesID, authorID); err != nil {
		return nil, err
	}
	normType, err := normalizeAssetType(assetType)
	if err != nil {
		return nil, err
	}
	if s.storage == nil {
		return nil, errorhandler.NewServiceUnavailable("penyimpanan objek (R2) belum dikonfigurasi")
	}
	policy := media.ClassicSlidePolicy()
	if len(data) == 0 || len(data) > int(policy.MaxImageBytes) {
		return nil, errorhandler.NewValidation(fmt.Sprintf("ukuran aset gambar wajib > 0 dan <= %d byte", policy.MaxImageBytes))
	}
	var reg r2.MediaDedupRegistry
	if s.mediaRepo != nil {
		reg = repositories.NewR2MediaDedupAdapter(s.mediaRepo)
	}
	_, key, rep, _, err := s.storage.StoreProcessedDedup(ctx, "classic", filename, declaredMIME, data, policy, reg, media.KindImage)
	if err != nil {
		return nil, errorhandler.NewValidation(fmt.Sprintf("aset gambar ditolak: %v", err))
	}
	var cleanCharKey *string
	if charKey != nil {
		v := classic.StripUnsafeControl(*charKey)
		if v != "" && len(v) <= 64 {
			cleanCharKey = &v
		}
	}
	var cleanLabel *string
	if clean := classic.StripUnsafeControl(label); clean != "" {
		if runes := []rune(clean); len(runes) > 120 {
			clean = string(runes[:120])
		}
		cleanLabel = &clean
	}
	created, err := s.repo.CreateSeriesAsset(ctx, &models.ClassicSeriesAsset{
		SeriesID:  seriesID,
		CharKey:   cleanCharKey,
		AssetType: normType,
		Label:     cleanLabel,
		R2Key:     key,
		Width:     rep.Width,
		Height:    rep.Height,
	})
	if err != nil {
		if s.mediaRepo != nil {
			_, _, _ = s.mediaRepo.ReleaseRef(ctx, key, 24*time.Hour)
		}
		if errors.Is(err, repositories.ErrClassicAssetLimit) {
			return nil, errorhandler.NewValidation(err.Error())
		}
		return nil, err
	}
	return created, nil
}

func (s *classicStudioService) DeleteSeriesAsset(ctx context.Context, seriesID, authorID, assetID uint64) error {
	if _, err := s.verifySeriesOwner(seriesID, authorID); err != nil {
		return err
	}
	key, err := s.repo.DeleteSeriesAsset(ctx, seriesID, assetID)
	if err != nil {
		if errors.Is(err, repositories.ErrClassicNotFound) {
			return errorhandler.NewNotFound("Aset seri tidak ditemukan.")
		}
		return err
	}
	if s.mediaRepo != nil && key != "" {
		_, _, _ = s.mediaRepo.ReleaseRef(ctx, key, 24*time.Hour)
	}
	return nil
}

func clampSlideEdge(v, fallback int) int {
	if v <= 0 {
		return fallback
	}
	if v > 4096 {
		return 4096
	}
	return v
}

func (s *classicStudioService) UploadEpisodeSlides(ctx context.Context, episodeID, authorID uint64, items []UploadSlideInput) ([]models.ClassicPanel, error) {
	ep, _, err := s.verifyEpisodeOwner(episodeID, authorID)
	if err != nil {
		return nil, err
	}
	if len(items) == 0 || len(items) > 20 {
		return nil, errorhandler.NewValidation("Jumlah slide per permintaan wajib 1 sampai 20.")
	}
	specs := make([]repositories.UploadSlideCreateSpec, 0, len(items))
	incrementKeys := make([]string, 0, len(items))
	attachedInBatch := make(map[string]bool, len(items))

	for _, it := range items {
		key := strings.TrimSpace(it.R2Key)
		if !isSafeUploadSlideKey(key) {
			return nil, errorhandler.NewValidation("r2_key slide tidak valid atau di luar prefix yang diizinkan.")
		}
		if s.storage != nil {
			if _, err := s.storage.Head(ctx, key); err != nil {
				return nil, errorhandler.NewValidation("File gambar slide belum tersimpan penuh di R2.")
			}
		}

		// Inspect real dimensions & MIME from media registry or R2 header bytes instead of trusting client fields blindly.
		w := clampSlideEdge(it.Width, 0)
		h := clampSlideEdge(it.Height, 0)
		mime := strings.TrimSpace(it.MimeType)

		if s.mediaRepo != nil {
			if obj, fErr := s.mediaRepo.FindByKey(ctx, key); fErr == nil && obj != nil {
				if obj.Width > 0 && obj.Height > 0 {
					w = clampSlideEdge(obj.Width, 0)
					h = clampSlideEdge(obj.Height, 0)
				}
				if strings.TrimSpace(obj.MIME) != "" {
					mime = strings.TrimSpace(obj.MIME)
				}
			}
		}
		if (w <= 0 || h <= 0 || mime == "") && s.storage != nil {
			if st, oErr := s.storage.Open(ctx, key, 0, 65536); oErr == nil && st != nil {
				headBytes, rErr := io.ReadAll(io.LimitReader(st.Body, 65536))
				_ = st.Body.Close()
				if rErr == nil && len(headBytes) > 0 {
					sniffedMIME, dw, dh, dErr := media.SniffImageDimensions(path.Base(key), mime, headBytes)
					if dErr != nil {
						return nil, errorhandler.NewValidation("Objek R2 slide bukan gambar yang valid.")
					}
					if sniffedMIME != "" {
						mime = sniffedMIME
					}
					if dw > 0 && dh > 0 {
						w = clampSlideEdge(dw, 0)
						h = clampSlideEdge(dh, 0)
					}
				}
			}
		}
		if w <= 0 {
			w = 1080
		}
		if h <= 0 {
			h = 1350
		}

		caption := classic.StripUnsafeControl(it.Caption)
		if runes := []rune(caption); len(runes) > classic.Limits.MaxTextLen {
			caption = string(runes[:classic.Limits.MaxTextLen])
		}
		docPayload := map[string]interface{}{
			"imageUrl": key,
			"caption":  caption,
			"effect":   normalizePhotoEffectName(it.Effect),
			"crop":     map[string]float64{"x": 0, "y": 0, "zoom": 1},
		}
		rawDoc, _ := json.Marshal(docPayload)
		norm, err := classic.ValidateAndNormalizePanel(ctx, classic.PanelInput{
			Mode:       "image",
			Skin:       "upload_image",
			SourceKind: "upload",
			DocJSON:    rawDoc,
		}, s.mediaOffloader())
		if err != nil {
			return nil, errorhandler.NewValidation(err.Error())
		}

		existingRefs, _ := s.repo.CountActiveMediaRefs(ctx, key)
		if existingRefs > 0 || attachedInBatch[key] {
			incrementKeys = append(incrementKeys, key)
		}
		attachedInBatch[key] = true

		specs = append(specs, repositories.UploadSlideCreateSpec{
			R2Key:   key,
			MIME:    mime,
			Width:   w,
			Height:  h,
			DocJSON: norm.DocJSON,
			DocHash: norm.DocHash,
		})
	}
	panels, err := s.repo.CreateUploadSlides(ctx, episodeID, specs)
	if errors.Is(err, repositories.ErrClassicPanelLimit) {
		return nil, errorhandler.NewValidation(err.Error())
	}
	if err != nil {
		return nil, err
	}
	if s.mediaRepo != nil {
		for _, k := range incrementKeys {
			_ = s.mediaRepo.IncrementRefByKey(ctx, k)
		}
	}
	s.invalidateMasterlist(ep.SeriesID)
	return panels, nil
}
