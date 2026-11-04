package services

import (
	"context"
	"fmt"
	"strings"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
)

type CreateSeriesInput struct {
	Title       string
	Synopsis    *string
	Type        string
	AuType      string
	PhoneConfig *string
	Characters  *string
	CoverURL    *string
	GenreIDs    []uint64
	// GenreNames dipakai klien Flutter yang mengirim nama genre, bukan id.
	GenreNames []string
}

type UpdateSeriesInput struct {
	Title       *string
	Synopsis    *string
	CoverURL    *string
	BannerURL   *string
	Status      *string
	Type        *string
	AuType      *string
	PhoneConfig *string
	Characters  *string
	GenreIDs    []uint64
}

type SeriesService interface {
	SetStorage(storage *r2.Client)
	GetByID(id uint64) (*models.Series, error)
	GetBySlug(slug string) (*models.Series, error)
	List(filter repositories.SeriesFilter) ([]models.Series, int64, error)
	ListByAuthor(authorID uint64, page, perPage int) ([]models.Series, int64, error)
	Create(authorID uint64, input CreateSeriesInput) (*models.Series, error)
	Update(id, authorID uint64, input UpdateSeriesInput) (*models.Series, error)
	Delete(id, authorID uint64) error
	ListGenres() ([]models.Genre, error)
}

type seriesService struct {
	seriesRepo repositories.SeriesRepository
	storage    *r2.Client
}

func NewSeriesService(seriesRepo repositories.SeriesRepository) SeriesService {
	return &seriesService{seriesRepo: seriesRepo}
}

func (s *seriesService) SetStorage(storage *r2.Client) {
	s.storage = storage
}

func (s *seriesService) hydrateSeries(series *models.Series) *models.Series {
	if series == nil || s.storage == nil {
		return series
	}
	if series.PhoneConfig != nil && *series.PhoneConfig != "" {
		if resolved, err := s.storage.ResolveAuDocument(context.Background(), *series.PhoneConfig); err == nil && resolved != "" {
			series.PhoneConfig = &resolved
		}
	}
	if series.Characters != nil && *series.Characters != "" {
		if resolved, err := s.storage.ResolveAuDocument(context.Background(), *series.Characters); err == nil && resolved != "" {
			series.Characters = &resolved
		}
	}
	return series
}

func (s *seriesService) storeSeriesDocToR2(name string, raw *string, prevRef *string) (*string, error) {
	if raw == nil {
		return prevRef, nil
	}
	trimmed := strings.TrimSpace(*raw)
	if trimmed == "" {
		if prevRef != nil && s.storage != nil {
			s.storage.DeleteAuDocument(context.Background(), *prevRef)
		}
		empty := ""
		return &empty, nil
	}
	if s.storage == nil {
		return raw, nil
	}
	policy := platformsettings.Current().Media()
	ref, _, err := s.storage.StoreAuDocument(context.Background(), "au-modern/series", name, trimmed, policy)
	if err != nil {
		return nil, errorhandler.NewValidation(fmt.Sprintf("Gagal menyimpan konfigurasi AU ke Cloud R2: %v", err))
	}
	if prevRef != nil && *prevRef != ref {
		s.storage.DeleteAuDocument(context.Background(), *prevRef)
	}
	return &ref, nil
}

func (s *seriesService) GetByID(id uint64) (*models.Series, error) {
	series, err := s.seriesRepo.FindByID(id)
	if err != nil {
		return nil, errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	return s.hydrateSeries(series), nil
}

func (s *seriesService) GetBySlug(slug string) (*models.Series, error) {
	series, err := s.seriesRepo.FindBySlug(slug)
	if err != nil {
		return nil, errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	return s.hydrateSeries(series), nil
}

func (s *seriesService) List(filter repositories.SeriesFilter) ([]models.Series, int64, error) {
	list, total, err := s.seriesRepo.FindAll(filter)
	if err != nil {
		return nil, 0, err
	}
	for i := range list {
		s.hydrateSeries(&list[i])
	}
	return list, total, nil
}

func (s *seriesService) ListByAuthor(authorID uint64, page, perPage int) ([]models.Series, int64, error) {
	list, total, err := s.seriesRepo.FindByAuthorID(authorID, page, perPage)
	if err != nil {
		return nil, 0, err
	}
	for i := range list {
		s.hydrateSeries(&list[i])
	}
	return list, total, nil
}

func (s *seriesService) Create(authorID uint64, input CreateSeriesInput) (*models.Series, error) {
	seriesType := input.Type
	if seriesType == "" {
		seriesType = "manga"
	}

	auType := input.AuType
	if auType != "modern" {
		auType = "classic"
	}
	phoneRef, err := s.storeSeriesDocToR2(fmt.Sprintf("author-%d-phone", authorID), input.PhoneConfig, nil)
	if err != nil {
		return nil, err
	}
	charsRef, err := s.storeSeriesDocToR2(fmt.Sprintf("author-%d-chars", authorID), input.Characters, nil)
	if err != nil {
		return nil, err
	}
	series := &models.Series{
		AuthorID:    authorID,
		Title:       input.Title,
		Slug:        s.uniqueSlug(slugify(input.Title)),
		Synopsis:    input.Synopsis,
		CoverURL:    input.CoverURL,
		Type:        seriesType,
		AuType:      auType,
		PhoneConfig: phoneRef,
		Characters:  charsRef,
		Status:      "draft",
	}

	if err := s.seriesRepo.Create(series); err != nil {
		return nil, errorhandler.NewInternalError("failed to create series")
	}

	genres := s.resolveGenres(input)
	if len(genres) > 0 {
		_ = s.seriesRepo.SyncGenres(series.ID, genres)
	}

	created, err := s.seriesRepo.FindByID(series.ID)
	if err != nil {
		return nil, err
	}
	return s.hydrateSeries(created), nil
}

// resolveGenres menggabungkan genre yang dikirim sebagai id dan sebagai nama,
// lalu mewujudkan nama menjadi baris genre (find-or-create).
func (s *seriesService) resolveGenres(input CreateSeriesInput) []models.Genre {
	genres := make([]models.Genre, 0, len(input.GenreIDs)+len(input.GenreNames))
	seen := make(map[uint64]bool, len(input.GenreIDs))

	for _, id := range input.GenreIDs {
		if id == 0 || seen[id] {
			continue
		}
		seen[id] = true
		genres = append(genres, models.Genre{ID: id})
	}
	for _, name := range input.GenreNames {
		g, err := s.seriesRepo.FindOrCreateGenreByName(name)
		if err != nil || g == nil || seen[g.ID] {
			continue
		}
		seen[g.ID] = true
		genres = append(genres, models.Genre{ID: g.ID})
	}
	return genres
}

// uniqueSlug menghindari bentrok kolom slug yang unik.
func (s *seriesService) uniqueSlug(base string) string {
	if base == "" {
		base = "series"
	}
	for i := 1; i <= 200; i++ {
		slug := base
		if i > 1 {
			slug = fmt.Sprintf("%s-%d", base, i)
		}
		if _, err := s.seriesRepo.FindBySlug(slug); err != nil {
			return slug
		}
	}
	return fmt.Sprintf("%s-%d", base, time.Now().UnixNano())
}

func (s *seriesService) Update(id, authorID uint64, input UpdateSeriesInput) (*models.Series, error) {
	series, err := s.seriesRepo.FindByID(id)
	if err != nil {
		return nil, errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	if series.AuthorID != authorID {
		return nil, errorhandler.NewForbidden("")
	}

	if input.Title != nil {
		series.Title = *input.Title
		series.Slug = slugify(*input.Title)
	}
	if input.Synopsis != nil {
		series.Synopsis = input.Synopsis
	}
	if input.CoverURL != nil {
		series.CoverURL = input.CoverURL
	}
	if input.BannerURL != nil {
		series.BannerURL = input.BannerURL
	}
	if input.Status != nil {
		series.Status = *input.Status
	}
	if input.Type != nil {
		series.Type = *input.Type
	}
	if input.AuType != nil && (*input.AuType == "classic" || *input.AuType == "modern") {
		series.AuType = *input.AuType
	}
	if input.PhoneConfig != nil {
		phoneRef, err := s.storeSeriesDocToR2(fmt.Sprintf("series-%d-phone", id), input.PhoneConfig, series.PhoneConfig)
		if err != nil {
			return nil, err
		}
		series.PhoneConfig = phoneRef
	}
	if input.Characters != nil {
		charsRef, err := s.storeSeriesDocToR2(fmt.Sprintf("series-%d-chars", id), input.Characters, series.Characters)
		if err != nil {
			return nil, err
		}
		series.Characters = charsRef
	}

	if err := s.seriesRepo.Update(series); err != nil {
		return nil, errorhandler.NewInternalError("failed to update series")
	}

	if input.GenreIDs != nil {
		genres := make([]models.Genre, len(input.GenreIDs))
		for i, gid := range input.GenreIDs {
			genres[i] = models.Genre{ID: gid}
		}
		_ = s.seriesRepo.SyncGenres(series.ID, genres)
	}

	updated, err := s.seriesRepo.FindByID(series.ID)
	if err != nil {
		return nil, err
	}
	return s.hydrateSeries(updated), nil
}

func (s *seriesService) Delete(id, authorID uint64) error {
	series, err := s.seriesRepo.FindByID(id)
	if err != nil {
		return errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	if series.AuthorID != authorID {
		return errorhandler.NewForbidden("")
	}
	return s.seriesRepo.SoftDelete(id)
}

func (s *seriesService) ListGenres() ([]models.Genre, error) {
	return s.seriesRepo.FindAllGenres()
}

func slugify(s string) string {
	s = strings.ToLower(s)
	s = strings.ReplaceAll(s, " ", "-")
	var b strings.Builder
	for _, r := range s {
		if (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') || r == '-' {
			b.WriteRune(r)
		}
	}
	return strings.Trim(b.String(), "-")
}
