package services

import (
	"errors"
	"testing"

	"aureader/backend/models"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
)

type noHydrateSeriesRepo struct {
	repositories.SeriesRepository
	items []models.Series
}

func (f *noHydrateSeriesRepo) FindAll(filter repositories.SeriesFilter) ([]models.Series, int64, error) {
	out := make([]models.Series, len(f.items))
	copy(out, f.items)
	return out, int64(len(out)), nil
}

func (f *noHydrateSeriesRepo) FindByIDs(ids []uint64) ([]models.Series, error) {
	byID := make(map[uint64]models.Series, len(f.items))
	for _, item := range f.items {
		byID[item.ID] = item
	}
	out := make([]models.Series, 0, len(ids))
	for _, id := range ids {
		if s, ok := byID[id]; ok {
			out = append(out, s)
		}
	}
	return out, nil
}

type noHydrateEpisodeRepo struct {
	repositories.EpisodeRepository
	items []models.Episode
}

func (f *noHydrateEpisodeRepo) FindPublishedBySeriesID(seriesID uint64, page, perPage int) ([]models.Episode, int64, error) {
	out := make([]models.Episode, len(f.items))
	copy(out, f.items)
	return out, int64(len(out)), nil
}

func TestListSkipsPerRowR2HydrationAndSupportsBatchSummaries(t *testing.T) {
	storage, _, err := r2.StartDevStorage("", "https://cdn.example.test")
	if err != nil {
		t.Fatalf("StartDevStorage: %v", err)
	}

	// Store real JSON docs in R2 and check that list calls leave r2:// pointers
	// untouched instead of firing N R2 fetches on every feed query.
	phoneRef, _, err := storage.StoreAuDocument(t.Context(), "au-modern/series", "s1", `{"passcode":"1234"}`, media.DefaultPolicy())
	if err != nil {
		t.Fatalf("StoreAuDocument series: %v", err)
	}
	epRef, _, err := storage.StoreAuDocument(t.Context(), "au-modern/episodes", "ep1", `{"checkpoints":[]}`, media.DefaultPolicy())
	if err != nil {
		t.Fatalf("StoreAuDocument ep: %v", err)
	}

	seriesRepo := &noHydrateSeriesRepo{
		items: []models.Series{
			{ID: 10, Title: "S10", Status: "ongoing", PhoneConfig: &phoneRef},
			{ID: 20, Title: "S20", Status: "ongoing", PhoneConfig: &phoneRef},
		},
	}
	seriesSvc := NewSeriesService(seriesRepo)
	seriesSvc.SetStorage(storage)

	listed, _, err := seriesSvc.List(repositories.SeriesFilter{})
	if err != nil || len(listed) != 2 {
		t.Fatalf("SeriesService.List failed: %v", err)
	}
	if *listed[0].PhoneConfig != phoneRef {
		t.Fatalf("SeriesService.List should NOT hydrate R2 refs per row, got %q", *listed[0].PhoneConfig)
	}

	batchLister, ok := seriesSvc.(SeriesSummaryBatchLister)
	if !ok {
		t.Fatal("seriesService must implement SeriesSummaryBatchLister")
	}
	batch, err := batchLister.GetSummariesByIDs([]uint64{20, 10})
	if err != nil || len(batch) != 2 || batch[0].ID != 20 || batch[1].ID != 10 {
		t.Fatalf("GetSummariesByIDs order/count mismatch: got=%+v err=%v", batch, err)
	}
	if *batch[0].PhoneConfig != phoneRef {
		t.Fatalf("GetSummariesByIDs should skip R2 hydration, got %q", *batch[0].PhoneConfig)
	}

	epRepo := &noHydrateEpisodeRepo{
		items: []models.Episode{{ID: 1, SeriesID: 10, Title: "E1", Status: "published", AuScript: &epRef}},
	}
	epSvc := NewEpisodeService(epRepo, seriesRepo, nil, nil)
	epSvc.SetStorage(storage)
	pubEps, _, err := epSvc.ListBySeries(10, true, 1, 20)
	if err != nil || len(pubEps) != 1 {
		t.Fatalf("EpisodeService.ListBySeries failed: %v", err)
	}
	if *pubEps[0].AuScript != epRef {
		t.Fatalf("public EpisodeService.ListBySeries should skip R2 hydration, got %q", *pubEps[0].AuScript)
	}
}

type memSeriesRepo struct {
	repositories.SeriesRepository
	items map[uint64]*models.Series
	next  uint64
}

func (m *memSeriesRepo) Create(series *models.Series) error {
	m.next++
	series.ID = m.next
	cp := *series
	m.items[series.ID] = &cp
	return nil
}

func (m *memSeriesRepo) FindByID(id uint64) (*models.Series, error) {
	if s, ok := m.items[id]; ok {
		cp := *s
		return &cp, nil
	}
	return nil, errors.New("not found")
}

func (m *memSeriesRepo) FindBySlug(slug string) (*models.Series, error) {
	for _, s := range m.items {
		if s.Slug == slug {
			cp := *s
			return &cp, nil
		}
	}
	return nil, errors.New("not found")
}

func (m *memSeriesRepo) Update(series *models.Series) error {
	cp := *series
	m.items[series.ID] = &cp
	return nil
}

func TestSeriesSourceURLCreateUpdateAndClear(t *testing.T) {
	repo := &memSeriesRepo{items: map[uint64]*models.Series{}}
	svc := NewSeriesService(repo)

	rawWattpad := "www.wattpad.com/story/12345678-au-classic-referensi"
	created, err := svc.Create(77, CreateSeriesInput{
		Title:     "AU Classic Wattpad Series",
		AuType:    "classic",
		SourceURL: &rawWattpad,
	})
	if err != nil {
		t.Fatalf("Create series with SourceURL failed: %v", err)
	}
	wantURL := "https://www.wattpad.com/story/12345678-au-classic-referensi"
	if created.SourceURL == nil || *created.SourceURL != wantURL {
		t.Fatalf("created.SourceURL = %v, want %q", created.SourceURL, wantURL)
	}

	// Update with a new Wattpad URL
	updatedWattpad := "https://www.wattpad.com/story/99999999-edisi-revisi"
	updated, err := svc.Update(created.ID, 77, UpdateSeriesInput{
		SourceURL: &updatedWattpad,
	})
	if err != nil {
		t.Fatalf("Update series SourceURL failed: %v", err)
	}
	if updated.SourceURL == nil || *updated.SourceURL != updatedWattpad {
		t.Fatalf("updated.SourceURL = %v, want %q", updated.SourceURL, updatedWattpad)
	}

	// Reject dangerous scheme
	badScheme := "javascript:alert(1)"
	if _, err := svc.Update(created.ID, 77, UpdateSeriesInput{SourceURL: &badScheme}); err == nil {
		t.Fatal("expected error for javascript: source_url, got nil")
	}

	// Clear SourceURL by passing empty string
	empty := "   "
	cleared, err := svc.Update(created.ID, 77, UpdateSeriesInput{
		SourceURL: &empty,
	})
	if err != nil {
		t.Fatalf("Clear series SourceURL failed: %v", err)
	}
	if cleared.SourceURL != nil {
		t.Fatalf("expected cleared.SourceURL to be nil, got %q", *cleared.SourceURL)
	}
}
