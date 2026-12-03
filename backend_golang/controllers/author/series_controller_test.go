package author

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"aureader/backend/models"
	"aureader/backend/services"
	"github.com/gin-gonic/gin"
)

type createSeriesCaptureService struct {
	services.SeriesService
	input   services.CreateSeriesInput
	created bool
}

func (s *createSeriesCaptureService) Create(_ uint64, input services.CreateSeriesInput) (*models.Series, error) {
	s.input = input
	s.created = true
	return &models.Series{ID: 12, Title: input.Title}, nil
}

func TestCreateSeriesJSONNormalizesAgeRating(t *testing.T) {
	gin.SetMode(gin.TestMode)
	svc := &createSeriesCaptureService{}
	r := gin.New()
	r.POST("/series", func(c *gin.Context) {
		c.Set("user_id", uint(7))
		c.Next()
	}, NewSeriesController(svc, nil).CreateSeries)

	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/series", strings.NewReader(`{"title":"Test AU","au_type":"modern","age_rating":"dewasa (17+)"}`))
	req.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(w, req)

	if w.Code != http.StatusCreated {
		t.Fatalf("status = %d, want %d; body=%s", w.Code, http.StatusCreated, w.Body.String())
	}
	if !svc.created {
		t.Fatal("series service was not called")
	}
	if svc.input.AgeRating != "17+" {
		t.Fatalf("age rating = %q, want canonical 17+", svc.input.AgeRating)
	}
}

func TestCreateSeriesJSONRejectsUnknownAgeRating(t *testing.T) {
	gin.SetMode(gin.TestMode)
	svc := &createSeriesCaptureService{}
	r := gin.New()
	r.POST("/series", func(c *gin.Context) {
		c.Set("user_id", uint(7))
		c.Next()
	}, NewSeriesController(svc, nil).CreateSeries)

	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/series", strings.NewReader(`{"title":"Test AU","age_rating":"unknown"}`))
	req.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(w, req)

	if w.Code != http.StatusUnprocessableEntity {
		t.Fatalf("status = %d, want %d; body=%s", w.Code, http.StatusUnprocessableEntity, w.Body.String())
	}
	if svc.created {
		t.Fatal("series service must not receive an unknown age rating")
	}
}
