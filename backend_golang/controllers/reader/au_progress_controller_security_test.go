package reader

import (
	"math"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"aureader/backend/models"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

type fakeProgressUnlockSvc struct {
	services.UnlockService
	access *services.AccessInfo
	err    error
}

func (f *fakeProgressUnlockSvc) GetAccess(userID, episodeID uint64) (*services.AccessInfo, error) {
	if f.err != nil {
		return nil, f.err
	}
	return f.access, nil
}

type fakeProgressEpisodeSvc struct {
	services.EpisodeService
	series *models.Series
	err    error
}

type progressCollisionEpisodeSvc struct {
	fakeProgressEpisodeSvc
}

func (*progressCollisionEpisodeSvc) GetBySeriesAndIdentifier(seriesID uint64, identifier string) (*models.Episode, error) {
	return &models.Episode{ID: 99, SeriesID: seriesID, EpisodeNumber: 12}, nil
}

func TestCanonicalProgressUsesExplicitEpisodeIDInsteadOfCollidingEpisodeNumber(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, tc := range []struct {
		query string
		want  uint64
	}{
		{"", 99},
		{"?by=id", 12},
	} {
		c, _ := gin.CreateTestContext(httptest.NewRecorder())
		c.Params = gin.Params{{Key: "id", Value: "5"}, {Key: "episodeId", Value: "12"}}
		c.Request = httptest.NewRequest("GET", "/series/5/episodes/12/au-progress"+tc.query, nil)
		ctrl := NewAuProgressController(nil, nil, &progressCollisionEpisodeSvc{})
		series, episode, err := ctrl.resolveTargets(c)
		if err != nil || series != 5 || episode != tc.want {
			t.Fatalf("query %q: series=%d episode=%d err=%v", tc.query, series, episode, err)
		}
	}
}

func (f *fakeProgressEpisodeSvc) GetSeriesByID(id uint64) (*models.Series, error) {
	if f.err != nil {
		return nil, f.err
	}
	return f.series, nil
}

func (f *fakeProgressEpisodeSvc) GetSeriesByIdentifier(identifier string) (*models.Series, error) {
	if f.err != nil {
		return nil, f.err
	}
	return f.series, nil
}

func (f *fakeProgressEpisodeSvc) GetBySeriesAndIdentifier(seriesID uint64, identifier string) (*models.Episode, error) {
	return nil, nil
}

func newDummyDBForProgressTest(t *testing.T) *gorm.DB {
	t.Helper()
	db, err := gorm.Open(postgres.New(postgres.Config{DSN: "host=127.0.0.1 port=1 user=test dbname=test sslmode=disable"}), &gorm.Config{
		DisableAutomaticPing:   true,
		SkipDefaultTransaction: true,
	})
	if err != nil {
		t.Fatal(err)
	}
	sqlDB, err := db.DB()
	if err == nil {
		t.Cleanup(func() { sqlDB.Close() })
	}
	return db
}

func TestAuProgressSaveAndGetEnforcesSeriesMatchPublishedAndPaywall(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db := newDummyDBForProgressTest(t)

	cases := []struct {
		name     string
		seriesID string
		access   *services.AccessInfo
		series   *models.Series
		wantCode int
	}{
		{
			name:     "locked premium episode returns 403",
			seriesID: "5",
			access:   &services.AccessInfo{SeriesID: 5, Status: "published", IsPremium: true, Unlocked: false, IsOwn: false},
			series:   &models.Series{ID: 5, Status: "ongoing"},
			wantCode: http.StatusForbidden,
		},
		{
			name:     "draft episode for non-owner returns 404",
			seriesID: "5",
			access:   &services.AccessInfo{SeriesID: 5, Status: "draft", IsPremium: false, IsOwn: false},
			series:   &models.Series{ID: 5, Status: "ongoing"},
			wantCode: http.StatusNotFound,
		},
		{
			name:     "mismatched series ID returns 404",
			seriesID: "999",
			access:   &services.AccessInfo{SeriesID: 5, Status: "published", IsPremium: false, Unlocked: true},
			series:   &models.Series{ID: 5, Status: "ongoing"},
			wantCode: http.StatusNotFound,
		},
		{
			name:     "draft parent series returns 404",
			seriesID: "5",
			access:   &services.AccessInfo{SeriesID: 5, Status: "published", IsPremium: false, IsOwn: false},
			series:   &models.Series{ID: 5, Status: "draft"},
			wantCode: http.StatusNotFound,
		},
	}

	for _, tc := range cases {
		t.Run(tc.name+" (GET)", func(t *testing.T) {
			ctrl := NewAuProgressController(db, &fakeProgressUnlockSvc{access: tc.access}, &fakeProgressEpisodeSvc{series: tc.series})
			rec := httptest.NewRecorder()
			c, _ := gin.CreateTestContext(rec)
			c.Set("user_id", uint(77))
			c.Params = gin.Params{{Key: "id", Value: tc.seriesID}, {Key: "episodeId", Value: "12"}}
			c.Request = httptest.NewRequest(http.MethodGet, "/api/v1/reader/series/"+tc.seriesID+"/episodes/12/au-progress", nil)
			ctrl.Get(c)
			if rec.Code != tc.wantCode {
				t.Fatalf("GET status = %d, want %d body=%s", rec.Code, tc.wantCode, rec.Body.String())
			}
		})

		t.Run(tc.name+" (Save)", func(t *testing.T) {
			ctrl := NewAuProgressController(db, &fakeProgressUnlockSvc{access: tc.access}, &fakeProgressEpisodeSvc{series: tc.series})
			rec := httptest.NewRecorder()
			c, _ := gin.CreateTestContext(rec)
			c.Set("user_id", uint(77))
			c.Params = gin.Params{{Key: "id", Value: tc.seriesID}, {Key: "episodeId", Value: "12"}}
			c.Request = httptest.NewRequest(http.MethodPut, "/api/v1/reader/series/"+tc.seriesID+"/episodes/12/au-progress", strings.NewReader(`{"mode":"modern","checkpoint_idx":1}`))
			c.Request.Header.Set("Content-Type", "application/json")
			ctrl.Save(c)
			if rec.Code != tc.wantCode {
				t.Fatalf("Save status = %d, want %d body=%s", rec.Code, tc.wantCode, rec.Body.String())
			}
		})
	}
}

func TestValidateAuProgressStateRejectsOutOfBoundsValues(t *testing.T) {
	badStates := []AuProgressState{
		{Mode: "modern", CheckpointIdx: -1},
		{Mode: "modern", SceneIdx: 99999},
		{Mode: "classic", LastReadBlock: -5},
		{Mode: "classic", ProgressPercent: 105},
		{Mode: "classic", ScrollOffset: math.NaN()},
		{Mode: "modern", ActiveApp: strings.Repeat("a", 80)},
	}
	for i, s := range badStates {
		if err := validateAuProgressState(&s); err == nil {
			t.Errorf("case %d: expected out-of-bounds error for %+v", i, s)
		}
	}

	ok := AuProgressState{Mode: "classic", LastReadBlock: 10, ScrollOffset: 240, ProgressPercent: 50}
	if err := validateAuProgressState(&ok); err != nil {
		t.Fatalf("expected valid state, got %v", err)
	}
}
