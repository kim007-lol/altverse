package author

import (
	"net/http"
	"net/http/httptest"
	"testing"

	"aureader/backend/models"
	"aureader/backend/services"
	"github.com/gin-gonic/gin"
)

type ownershipEpisodeService struct {
	services.EpisodeService
	listed bool
}

func (s *ownershipEpisodeService) GetSeriesByID(id uint64) (*models.Series, error) {
	return &models.Series{ID: id, AuthorID: 42}, nil
}
func (s *ownershipEpisodeService) ListBySeries(id uint64, published bool, page, perPage int) ([]models.Episode, int64, error) {
	s.listed = true
	return []models.Episode{}, 0, nil
}

type ownershipSeriesService struct{ services.SeriesService }

func (*ownershipSeriesService) GetByID(id uint64) (*models.Series, error) {
	return &models.Series{ID: id, AuthorID: 42, AuType: "modern"}, nil
}
func TestOwnedSeriesDetail(t *testing.T) {
	ctrl := NewSeriesController(&ownershipSeriesService{}, nil)
	detail, ok := interface{}(ctrl).(interface{ GetSeries(*gin.Context) })
	if !ok {
		t.Fatal("missing owned series detail endpoint")
	}
	for _, id := range []uint{42, 99} {
		r := gin.New()
		r.GET("/series/:id", func(c *gin.Context) { c.Set("user_id", id) }, detail.GetSeries)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, httptest.NewRequest("GET", "/series/7", nil))
		want := 200
		if id != 42 {
			want = 403
		}
		if w.Code != want {
			t.Fatalf("user=%d status=%d", id, w.Code)
		}
	}
}

func TestListEpisodesRequiresSeriesOwner(t *testing.T) {
	gin.SetMode(gin.TestMode)
	svc := &ownershipEpisodeService{}
	r := gin.New()
	r.GET("/series/:id/episodes", func(c *gin.Context) { c.Set("user_id", uint(99)); c.Next() }, NewEpisodeController(svc).ListEpisodes)
	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/series/1/episodes", nil))
	if w.Code != http.StatusForbidden || svc.listed {
		t.Fatalf("non-owner list: status=%d listed=%v", w.Code, svc.listed)
	}
}
