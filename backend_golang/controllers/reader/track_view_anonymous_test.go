package reader

import (
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/services"
	"bytes"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
)

type anonymousViewTracker struct {
	viewer  *uint64
	episode uint64
	ip      string
	calls   int
}

func (s *anonymousViewTracker) UpdateProgress(uint64, uint64, services.UpdateProgressInput) error {
	return nil
}
func (s *anonymousViewTracker) GetProgress(uint64, uint64) (*models.ReadingHistory, error) {
	return nil, nil
}
func (s *anonymousViewTracker) GetReadingHistory(uint64, int, int) ([]models.ReadingHistory, int64, error) {
	return nil, 0, nil
}
func (s *anonymousViewTracker) LogView(episode uint64, viewer *uint64, ip string) error {
	s.calls++
	s.episode = episode
	s.ip = ip
	if viewer != nil {
		copy := *viewer
		s.viewer = &copy
	}
	return nil
}

func TestTrackViewAcceptsAnonymousPublishedEpisodeAndKeepsIPIdentity(t *testing.T) {
	gin.SetMode(gin.TestMode)
	episodes := &fakeModernEpisodeSvc{series: &models.Series{ID: 4, AuthorID: 42, Status: "ongoing"}, ep: &models.Episode{ID: 9, SeriesID: 4, Status: "published"}}
	tracker := &anonymousViewTracker{}
	controller := NewReadingController(episodes, tracker, &visibilityUnlock{}, nil, nil)
	r := gin.New()
	_ = r.SetTrustedProxies(nil)
	r.POST("/track/view", middleware.OptionalAuth(), controller.TrackView)
	req := httptest.NewRequest(http.MethodPost, "/track/view", bytes.NewBufferString(`{"episode_id":9}`))
	req.RemoteAddr = "203.0.113.42:9876"
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)
	if w.Code != http.StatusOK || tracker.calls != 1 || tracker.episode != 9 || tracker.viewer != nil || tracker.ip != "203.0.113.42" {
		t.Fatalf("anonymous view rejected or misidentified: status=%d calls=%d episode=%d viewer=%v ip=%q", w.Code, tracker.calls, tracker.episode, tracker.viewer, tracker.ip)
	}
}
