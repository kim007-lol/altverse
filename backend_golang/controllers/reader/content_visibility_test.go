package reader

import (
	"bytes"
	"net/http"
	"net/http/httptest"
	"testing"

	"aureader/backend/models"
	"aureader/backend/repositories"
	"aureader/backend/services"
	"github.com/gin-gonic/gin"
)

type visibilitySeriesService struct {
	services.SeriesService
	filter repositories.SeriesFilter
}

func (s *visibilitySeriesService) List(f repositories.SeriesFilter) ([]models.Series, int64, error) {
	s.filter = f
	return []models.Series{}, 0, nil
}
func (s *visibilitySeriesService) GetByID(id uint64) (*models.Series, error) {
	return &models.Series{ID: id, AuthorID: 42, Status: "draft"}, nil
}

type visibilityEpisodeService struct {
	services.EpisodeService
	listed bool
}

func (s *visibilityEpisodeService) ListBySeries(id uint64, published bool, page, perPage int) ([]models.Episode, int64, error) {
	s.listed = true
	return []models.Episode{}, 0, nil
}
func TestPublicSeriesListAlwaysFiltersDrafts(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, query := range []string{"", "?status=draft", "?status=anything", "?status=ongoing"} {
		t.Run(query, func(t *testing.T) {
			svc := &visibilitySeriesService{}
			ctrl := NewDiscoverController(svc, nil, nil, nil, nil, nil, nil)
			r := gin.New()
			r.GET("/series", ctrl.ListSeries)
			w := httptest.NewRecorder()
			r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/series"+query, nil))
			want := repositories.SeriesVisibleStatus
			if query == "?status=ongoing" {
				want = "ongoing"
			}
			if w.Code != 200 || svc.filter.Status != want {
				t.Fatalf("status=%d filter=%q want=%q", w.Code, svc.filter.Status, want)
			}
		})
	}
}
func TestPublishedEpisodeOfDraftSeriesIsNotPublic(t *testing.T) {
	gin.SetMode(gin.TestMode)
	epSvc := &fakeModernEpisodeSvc{series: &models.Series{ID: 1, AuthorID: 42, Status: "draft"}, ep: &models.Episode{ID: 2, SeriesID: 1, Status: "published"}}
	ctrl := NewReadingController(epSvc, nil, &visibilityUnlock{}, nil, nil)
	for _, path := range []string{"/episodes/2/read", "/series/1/episodes/2"} {
		r := gin.New()
		r.GET("/episodes/:id/read", ctrl.ReadEpisode)
		r.GET("/series/:id/episodes/:episodeId", ctrl.ReadEpisodeNested)
		w := httptest.NewRecorder()
		func() {
			defer func() {
				if p := recover(); p != nil {
					t.Errorf("private content reached downstream dependencies: %v", p)
				}
			}()
			r.ServeHTTP(w, httptest.NewRequest("GET", path, nil))
		}()
		if w.Code != 404 {
			t.Fatalf("draft parent status=%d", w.Code)
		}
	}
}

type visibilityUnlock struct{ services.UnlockService }

func (*visibilityUnlock) GetAccess(userID, episodeID uint64) (*services.AccessInfo, error) {
	return &services.AccessInfo{Status: "published", SeriesID: 1}, nil
}

func TestPublicEpisodesHideDraftParent(t *testing.T) {
	svc := &visibilitySeriesService{}
	eps := &visibilityEpisodeService{}
	ctrl := NewDiscoverController(svc, eps, nil, nil, nil, nil, nil)
	r := gin.New()
	r.GET("/series/:id/episodes", ctrl.ListEpisodes)
	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/series/1/episodes", nil))
	if w.Code != 404 || eps.listed {
		t.Fatalf("status=%d listed=%v", w.Code, eps.listed)
	}
}

type visibilityTracking struct {
	services.TrackingService
	progressCalls int
	viewCalls     int
}

func (s *visibilityTracking) UpdateProgress(userID, episodeID uint64, input services.UpdateProgressInput) error {
	s.progressCalls++
	return nil
}

func (s *visibilityTracking) LogView(episodeID uint64, userID *uint64, ipAddress string) error {
	s.viewCalls++
	return nil
}

func TestReadingActivityRespectsParentVisibility(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, parentStatus := range []string{"draft", "ongoing"} {
		for _, tc := range []struct {
			name, method, path, body, kind string
		}{
			{"progress", http.MethodPost, "/episodes/2/progress", `{"last_read_page":1,"progress_percentage":10}`, "progress"},
			{"nested progress", http.MethodPost, "/series/1/episodes/2/progress", `{"last_read_page":1,"progress_percentage":10}`, "progress"},
			{"track read", http.MethodPost, "/track/read", `{"episode_id":2,"last_page":1,"progress":10}`, "progress"},
			{"track view", http.MethodPost, "/track/view", `{"episode_id":2}`, "view"},
		} {
			t.Run(parentStatus+"/"+tc.name, func(t *testing.T) {
				epSvc := &fakeModernEpisodeSvc{
					series: &models.Series{ID: 1, AuthorID: 42, Status: parentStatus},
					ep:     &models.Episode{ID: 2, SeriesID: 1, Status: "published"},
				}
				tracking := &visibilityTracking{}
				ctrl := NewReadingController(epSvc, tracking, &visibilityUnlock{}, nil, nil)
				r := gin.New()
				r.Use(func(c *gin.Context) { c.Set("user_id", uint(7)); c.Next() })
				r.POST("/episodes/:id/progress", ctrl.UpdateProgress)
				r.POST("/series/:id/episodes/:episodeId/progress", ctrl.UpdateProgress)
				r.POST("/track/read", ctrl.TrackRead)
				r.POST("/track/view", ctrl.TrackView)
				req := httptest.NewRequest(tc.method, tc.path, bytes.NewReader([]byte(tc.body)))
				req.Header.Set("Content-Type", "application/json")
				w := httptest.NewRecorder()
				r.ServeHTTP(w, req)

				wantStatus := http.StatusOK
				wantProgress, wantViews := 0, 0
				if parentStatus == "ongoing" {
					if tc.kind == "progress" {
						wantProgress = 1
					} else {
						wantViews = 1
					}
				} else if tc.kind == "progress" && tc.name != "track read" {
					wantStatus = http.StatusNotFound
				}
				if w.Code != wantStatus || tracking.progressCalls != wantProgress || tracking.viewCalls != wantViews {
					t.Fatalf("status=%d progress=%d views=%d; want status=%d progress=%d views=%d",
						w.Code, tracking.progressCalls, tracking.viewCalls, wantStatus, wantProgress, wantViews)
				}
			})
		}
	}
}
