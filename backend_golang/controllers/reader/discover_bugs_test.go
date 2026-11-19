package reader

import (
	"bytes"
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

type episodeListFakeSvc struct {
	services.EpisodeService
	items []models.Episode
}

func (f *episodeListFakeSvc) ListBySeries(seriesID uint64, onlyPublished bool, page, perPage int) ([]models.Episode, int64, error) {
	out := make([]models.Episode, len(f.items))
	copy(out, f.items)
	return out, int64(len(out)), nil
}

type seriesByIDFakeSvc struct {
	services.SeriesService
	series *models.Series
}

func (f *seriesByIDFakeSvc) GetByID(id uint64) (*models.Series, error) {
	return f.series, nil
}

func TestApplyEpisodeUnlockState(t *testing.T) {
	base := []models.Episode{
		{ID: 1, PriceCoins: 0},
		{ID: 2, PriceCoins: 10},
		{ID: 3, PriceCoins: 15},
	}

	// Reader with episode 2 unlocked
	readerEps := append([]models.Episode(nil), base...)
	applyEpisodeUnlockState(readerEps, 99, 42, func(ids []uint64) (map[uint64]bool, error) {
		return map[uint64]bool{2: true}, nil
	})
	if !readerEps[0].IsUnlocked || readerEps[0].IsLocked {
		t.Fatalf("free episode should be unlocked: %+v", readerEps[0])
	}
	if !readerEps[1].IsUnlocked || readerEps[1].IsLocked {
		t.Fatalf("purchased episode should be unlocked: %+v", readerEps[1])
	}
	if readerEps[2].IsUnlocked || !readerEps[2].IsLocked {
		t.Fatalf("unpurchased paid episode should be locked: %+v", readerEps[2])
	}

	// Series author unlocks all paid episodes automatically
	authorEps := append([]models.Episode(nil), base...)
	applyEpisodeUnlockState(authorEps, 42, 42, nil)
	for _, ep := range authorEps {
		if !ep.IsUnlocked || ep.IsLocked {
			t.Fatalf("author should see all episodes unlocked: %+v", ep)
		}
	}

	// Guest sees free unlocked, paid locked
	guestEps := append([]models.Episode(nil), base...)
	applyEpisodeUnlockState(guestEps, 0, 42, nil)
	if !guestEps[0].IsUnlocked || guestEps[1].IsUnlocked || guestEps[2].IsUnlocked {
		t.Fatalf("unexpected guest unlock state: %+v", guestEps)
	}
}

func TestDiscoverListEpisodesPopulatesUnlockStateForAuthorAndGuest(t *testing.T) {
	gin.SetMode(gin.TestMode)
	seriesSvc := &seriesByIDFakeSvc{
		series: &models.Series{ID: 1, AuthorID: 42, Status: "ongoing"},
	}
	epSvc := &episodeListFakeSvc{
		items: []models.Episode{
			{ID: 10, SeriesID: 1, PriceCoins: 0},
			{ID: 11, SeriesID: 1, PriceCoins: 20},
		},
	}
	ctrl := NewDiscoverController(seriesSvc, epSvc, nil, nil, nil, nil, nil)

	// Author request
	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Set("user_id", uint64(42))
	c.Params = gin.Params{{Key: "id", Value: "1"}}
	c.Request = httptest.NewRequest(http.MethodGet, "/reader/series/1/episodes", nil)
	ctrl.ListEpisodes(c)
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d (%s)", w.Code, w.Body.String())
	}
	if !bytes.Contains(w.Body.Bytes(), []byte(`"is_unlocked":true,"is_locked":false`)) {
		t.Fatalf("expected author unlock flags in response: %s", w.Body.String())
	}

	// Guest request: episode 11 must have is_locked:true
	w2 := httptest.NewRecorder()
	c2, _ := gin.CreateTestContext(w2)
	c2.Params = gin.Params{{Key: "id", Value: "1"}}
	c2.Request = httptest.NewRequest(http.MethodGet, "/reader/series/1/episodes", nil)
	ctrl.ListEpisodes(c2)
	if !bytes.Contains(w2.Body.Bytes(), []byte(`"is_unlocked":false,"is_locked":true`)) {
		t.Fatalf("expected guest locked flag on paid episode: %s", w2.Body.String())
	}
}
