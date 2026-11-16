package reader

import (
	"aureader/backend/models"
	"aureader/backend/repositories"
	"aureader/backend/services"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
)

type searchSortCaptureSeriesSvc struct {
	services.SeriesService
	lastFilter repositories.SeriesFilter
}

func (s *searchSortCaptureSeriesSvc) List(filter repositories.SeriesFilter) ([]models.Series, int64, error) {
	s.lastFilter = filter
	return []models.Series{}, 0, nil
}

func TestDiscoverSearchSupportsLatestSort(t *testing.T) {
	gin.SetMode(gin.TestMode)
	svc := &searchSortCaptureSeriesSvc{}
	ctrl := NewDiscoverController(svc, nil, nil, nil, nil, nil, nil)

	rec := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(rec)
	c.Request = httptest.NewRequest(http.MethodGet, "/reader/search?sort=latest", nil)

	ctrl.Search(c)

	if rec.Code != http.StatusOK {
		t.Fatalf("expected status 200, got %d (%s)", rec.Code, rec.Body.String())
	}
	if svc.lastFilter.OrderBy != "newest" {
		t.Fatalf("expected sort=latest to map OrderBy=\"newest\", got %q", svc.lastFilter.OrderBy)
	}
}

func TestBuildContinueReadingItemIncludesNavigationFields(t *testing.T) {
	cover := "covers/kopi.webp"
	entry := models.ReadingHistory{
		EpisodeID:          42,
		ProgressPercentage: 73.5,
		Episode: models.Episode{
			ID:            42,
			SeriesID:      9,
			EpisodeNumber: 5,
			Title:         "Babak Kelima",
			Series: models.Series{
				ID:       9,
				Slug:     "kopi-senja",
				Title:    "Kopi Senja",
				CoverURL: &cover,
			},
		},
	}

	item := buildContinueReadingItem(entry)
	if item["series_slug"] != "kopi-senja" {
		t.Fatalf("expected series_slug=kopi-senja, got %v", item["series_slug"])
	}
	if item["last_episode_id"] != uint64(42) {
		t.Fatalf("expected last_episode_id=42, got %v", item["last_episode_id"])
	}
	if item["progress_percentage"] != 73.5 {
		t.Fatalf("expected progress_percentage=73.5, got %v", item["progress_percentage"])
	}
	if item["last_episode"] != "Episode 5" {
		t.Fatalf("expected last_episode='Episode 5', got %v", item["last_episode"])
	}
}
