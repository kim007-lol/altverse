package services

import (
	"context"
	"errors"
	"strings"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/classic"
	"aureader/backend/pkg/media"
	"aureader/backend/repositories"
)

type UniverseInput struct {
	Name     string `json:"name"`
	Premise  string `json:"premise"`
	CoverURL string `json:"cover_url"`
}

type UniverseSummaryDTO struct {
	ID             uint64    `json:"id"`
	AuthorID       uint64    `json:"author_id"`
	Name           string    `json:"name"`
	Premise        string    `json:"premise"`
	CoverURL       string    `json:"cover_url"`
	SeriesCount    int64     `json:"series_count"`
	CharacterCount int64     `json:"character_count"`
	CreatedAt      time.Time `json:"created_at"`
	UpdatedAt      time.Time `json:"updated_at"`
}

type UniverseDetailDTO struct {
	UniverseSummaryDTO
	Series []models.Series `json:"series"`
}

type UniverseService interface {
	ListByAuthor(ctx context.Context, authorID uint64) ([]UniverseSummaryDTO, error)
	Create(ctx context.Context, authorID uint64, in UniverseInput) (*UniverseSummaryDTO, error)
	GetDetail(ctx context.Context, id, authorID uint64) (*UniverseDetailDTO, error)
	Update(ctx context.Context, id, authorID uint64, in UniverseInput) (*UniverseSummaryDTO, error)
	Delete(ctx context.Context, id, authorID uint64) error

	ListCharacters(ctx context.Context, universeID, authorID uint64) ([]models.UniverseCharacter, error)
	UpsertCharacter(ctx context.Context, universeID, authorID uint64, in ClassicCharacterInput) (*models.UniverseCharacter, error)
	DeleteCharacter(ctx context.Context, universeID, authorID uint64, charKey string) error
}

type universeService struct {
	repo repositories.UniverseRepository
}

func NewUniverseService(repo repositories.UniverseRepository) UniverseService {
	return &universeService{repo: repo}
}

func normalizeUniverseInput(in UniverseInput) (UniverseInput, error) {
	name := classic.StripUnsafeControl(in.Name)
	if name == "" || len([]rune(name)) > 160 {
		return UniverseInput{}, errorhandler.NewValidation("Nama universe wajib diisi (1-160 karakter).")
	}
	premise := classic.StripUnsafeControl(in.Premise)
	if len([]rune(premise)) > 2000 {
		return UniverseInput{}, errorhandler.NewValidation("Premis universe maksimal 2000 karakter.")
	}
	coverURL := strings.TrimSpace(in.CoverURL)
	if coverURL != "" {
		if err := media.ValidateSafeMediaRef(coverURL); err != nil {
			return UniverseInput{}, errorhandler.NewValidation("URL cover universe tidak valid atau tidak diizinkan.")
		}
	}
	return UniverseInput{
		Name:     name,
		Premise:  premise,
		CoverURL: coverURL,
	}, nil
}

func toUniverseSummary(u models.Universe, seriesCount, charCount int64) UniverseSummaryDTO {
	return UniverseSummaryDTO{
		ID:             u.ID,
		AuthorID:       u.AuthorID,
		Name:           u.Name,
		Premise:        u.Premise,
		CoverURL:       u.CoverURL,
		SeriesCount:    seriesCount,
		CharacterCount: charCount,
		CreatedAt:      u.CreatedAt,
		UpdatedAt:      u.UpdatedAt,
	}
}

func (s *universeService) verifyUniverseOwner(ctx context.Context, id, authorID uint64) (*models.Universe, error) {
	if s.repo == nil {
		return nil, errorhandler.NewServiceUnavailable("Layanan universe belum tersedia.")
	}
	u, err := s.repo.FindByID(ctx, id)
	if err != nil {
		if errors.Is(err, repositories.ErrUniverseNotFound) {
			return nil, errorhandler.NewNotFound("Universe tidak ditemukan.")
		}
		return nil, err
	}
	if u.AuthorID != authorID {
		return nil, errorhandler.NewForbidden("Universe ini bukan milik Anda.")
	}
	return u, nil
}

func (s *universeService) ListByAuthor(ctx context.Context, authorID uint64) ([]UniverseSummaryDTO, error) {
	if s.repo == nil {
		return nil, errorhandler.NewServiceUnavailable("Layanan universe belum tersedia.")
	}
	rows, err := s.repo.ListByAuthor(ctx, authorID)
	if err != nil {
		return nil, err
	}
	out := make([]UniverseSummaryDTO, len(rows))
	for i, row := range rows {
		out[i] = toUniverseSummary(row.Universe, row.SeriesCount, row.CharacterCount)
	}
	return out, nil
}

func (s *universeService) Create(ctx context.Context, authorID uint64, in UniverseInput) (*UniverseSummaryDTO, error) {
	if s.repo == nil {
		return nil, errorhandler.NewServiceUnavailable("Layanan universe belum tersedia.")
	}
	norm, err := normalizeUniverseInput(in)
	if err != nil {
		return nil, err
	}
	created, err := s.repo.Create(ctx, &models.Universe{
		AuthorID: authorID,
		Name:     norm.Name,
		Premise:  norm.Premise,
		CoverURL: norm.CoverURL,
	})
	if err != nil {
		return nil, errorhandler.NewInternalError("Gagal membuat universe.")
	}
	dto := toUniverseSummary(*created, 0, 0)
	return &dto, nil
}

func (s *universeService) GetDetail(ctx context.Context, id, authorID uint64) (*UniverseDetailDTO, error) {
	u, err := s.verifyUniverseOwner(ctx, id, authorID)
	if err != nil {
		return nil, err
	}
	series, err := s.repo.ListSeriesByUniverse(ctx, u.ID, authorID)
	if err != nil {
		return nil, err
	}
	charCount, err := s.repo.CountCharacters(ctx, u.ID)
	if err != nil {
		return nil, err
	}
	return &UniverseDetailDTO{
		UniverseSummaryDTO: toUniverseSummary(*u, int64(len(series)), charCount),
		Series:             series,
	}, nil
}

func (s *universeService) Update(ctx context.Context, id, authorID uint64, in UniverseInput) (*UniverseSummaryDTO, error) {
	if _, err := s.verifyUniverseOwner(ctx, id, authorID); err != nil {
		return nil, err
	}
	norm, err := normalizeUniverseInput(in)
	if err != nil {
		return nil, err
	}
	updated, err := s.repo.Update(ctx, &models.Universe{
		ID:       id,
		AuthorID: authorID,
		Name:     norm.Name,
		Premise:  norm.Premise,
		CoverURL: norm.CoverURL,
	})
	if err != nil {
		if errors.Is(err, repositories.ErrUniverseNotFound) {
			return nil, errorhandler.NewNotFound("Universe tidak ditemukan.")
		}
		return nil, err
	}
	seriesCount, _ := s.repo.CountSeries(ctx, updated.ID)
	charCount, _ := s.repo.CountCharacters(ctx, updated.ID)
	dto := toUniverseSummary(*updated, seriesCount, charCount)
	return &dto, nil
}

func (s *universeService) Delete(ctx context.Context, id, authorID uint64) error {
	if _, err := s.verifyUniverseOwner(ctx, id, authorID); err != nil {
		return err
	}
	err := s.repo.SoftDeleteAndDetachSeries(ctx, id, authorID)
	if errors.Is(err, repositories.ErrUniverseNotFound) {
		return errorhandler.NewNotFound("Universe tidak ditemukan.")
	}
	return err
}

func (s *universeService) ListCharacters(ctx context.Context, universeID, authorID uint64) ([]models.UniverseCharacter, error) {
	if _, err := s.verifyUniverseOwner(ctx, universeID, authorID); err != nil {
		return nil, err
	}
	return s.repo.ListCharacters(ctx, universeID)
}

func (s *universeService) UpsertCharacter(ctx context.Context, universeID, authorID uint64, in ClassicCharacterInput) (*models.UniverseCharacter, error) {
	if _, err := s.verifyUniverseOwner(ctx, universeID, authorID); err != nil {
		return nil, err
	}
	if strings.TrimSpace(in.AvatarColor) == "" {
		in.AvatarColor = "#D97706"
	}
	norm, err := normalizeCharInput(in)
	if err != nil {
		return nil, err
	}
	var roleTag *string
	if norm.RoleTag != nil {
		rt := classic.StripUnsafeControl(*norm.RoleTag)
		if runes := []rune(rt); len(runes) > 60 {
			rt = string(runes[:60])
		}
		roleTag = &rt
	}
	uChar := &models.UniverseCharacter{
		UniverseID:     universeID,
		CharKey:        norm.CharKey,
		DisplayName:    norm.DisplayName,
		FullName:       norm.FullName,
		Handle:         norm.Handle,
		AvatarR2Key:    norm.AvatarR2Key,
		AvatarColor:    norm.AvatarColor,
		RoleTag:        roleTag,
		VerifiedTier:   norm.VerifiedTier,
		IsProtagonist:  norm.IsProtagonist,
		Gender:         norm.Gender,
		DefaultTheme:   norm.DefaultTheme,
		ContactAliases: norm.ContactAliases,
		SortOrder:      norm.SortOrder,
	}
	saved, err := s.repo.UpsertCharacter(ctx, uChar)
	if err != nil {
		if errors.Is(err, repositories.ErrUniverseCharacterLimit) {
			return nil, errorhandler.NewValidation(err.Error())
		}
		if errors.Is(err, repositories.ErrUniverseNotFound) {
			return nil, errorhandler.NewNotFound("Universe tidak ditemukan.")
		}
		return nil, err
	}
	return saved, nil
}

func (s *universeService) DeleteCharacter(ctx context.Context, universeID, authorID uint64, charKey string) error {
	if _, err := s.verifyUniverseOwner(ctx, universeID, authorID); err != nil {
		return err
	}
	key := classic.StripUnsafeControl(charKey)
	if key == "" || len(key) > 64 {
		return errorhandler.NewValidation("char_key tidak valid.")
	}
	err := s.repo.DeleteCharacter(ctx, universeID, key)
	if errors.Is(err, repositories.ErrUniverseNotFound) {
		return errorhandler.NewNotFound("Karakter universe tidak ditemukan.")
	}
	return err
}
