package services

import (
	"errors"
	"strings"
	"testing"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/repositories"
)

type failingGenreSyncSeriesRepo struct {
	repositories.SeriesRepository
	series    models.Series
	synced    bool
	updateErr error
	syncErr   error
}

func (r *failingGenreSyncSeriesRepo) FindByID(uint64) (*models.Series, error) {
	copy := r.series
	return &copy, nil
}

func (r *failingGenreSyncSeriesRepo) Update(series *models.Series) error {
	if r.updateErr != nil {
		return r.updateErr
	}
	r.series = *series
	return nil
}

func (r *failingGenreSyncSeriesRepo) SyncGenres(_ uint64, genres []models.Genre) error {
	r.synced = true
	if r.syncErr != nil {
		return r.syncErr
	}
	r.series.Genres = genres
	return nil
}

func TestUpdateSeriesReportsGenreReplacementFailure(t *testing.T) {
	repo := &failingGenreSyncSeriesRepo{
		series:  models.Series{ID: 12, AuthorID: 7, Title: "Old"},
		syncErr: errors.New("join table unavailable"),
	}
	svc := NewSeriesService(repo)
	updated, err := svc.Update(12, 7, UpdateSeriesInput{
		GenreIDs: []uint64{2, 5},
	})
	if err == nil {
		t.Fatal("genre synchronization failure must not be reported as a successful update")
	}
	if updated != nil {
		t.Fatalf("updated series = %+v, want nil on failed category update", updated)
	}
	if !repo.synced {
		t.Fatal("expected series categories to be synchronized")
	}
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) {
		t.Fatalf("error type = %T, want *errorhandler.AppError", err)
	}
	if !strings.Contains(appErr.Message, "Kategori belum berhasil diperbarui") {
		t.Fatalf("error message = %q, want actionable category update message", appErr.Message)
	}
}

func TestUpdateSeriesCannotChangeStudioFormat(t *testing.T) {
	repo := &failingGenreSyncSeriesRepo{
		series: models.Series{ID: 12, AuthorID: 7, Title: "Modern", AuType: "modern"},
	}
	svc := NewSeriesService(repo)
	updated, err := svc.Update(12, 7, UpdateSeriesInput{AuType: ptrString("classic")})
	if err == nil || updated != nil {
		t.Fatalf("format switch should be rejected without saving: updated=%+v err=%v", updated, err)
	}
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) || appErr.Code != 422 || !strings.Contains(appErr.Message, "Buat karya baru") {
		t.Fatalf("expected actionable 422 format error, got %v", err)
	}
	if repo.series.AuType != "modern" {
		t.Fatalf("series format mutated to %q after rejection", repo.series.AuType)
	}
}

func TestUpdateSeriesKeepsExistingStudioFormat(t *testing.T) {
	repo := &failingGenreSyncSeriesRepo{
		series: models.Series{ID: 13, AuthorID: 8, Title: "Classic", AuType: "classic"},
	}
	svc := NewSeriesService(repo)
	updated, err := svc.Update(13, 8, UpdateSeriesInput{AuType: ptrString("classic")})
	if err != nil || updated == nil || updated.AuType != "classic" {
		t.Fatalf("sending the unchanged format should be a no-op success: updated=%+v err=%v", updated, err)
	}
}

func ptrString(value string) *string { return &value }
