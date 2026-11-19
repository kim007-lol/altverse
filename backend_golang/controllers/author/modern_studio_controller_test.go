package author

import (
	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/modernau"
	"aureader/backend/services"
	"encoding/json"
	"github.com/gin-gonic/gin"
	"net/http/httptest"
	"strings"
	"testing"
)

type modernEndpointService struct {
	services.EpisodeService
	called          bool
	author          uint64
	conflict        bool
	publishRevision *int64
}

func (s *modernEndpointService) GetModernStudio(id, author uint64) (*services.ModernStudioView, error) {
	s.author = author
	return &services.ModernStudioView{Document: modernau.Document{"phone": json.RawMessage(`{"device":{"passcode":"1234"}}`), "script": json.RawMessage("{}")}, Revision: 2}, nil
}
func (s *modernEndpointService) SaveModernStudio(id, author uint64, raw json.RawMessage, revision int64) (*services.ModernStudioView, error) {
	s.called = true
	s.author = author
	if s.conflict {
		return nil, errorhandler.NewConflict("stale")
	}
	return &services.ModernStudioView{Revision: revision + 1}, nil
}
func (*modernEndpointService) PublishedModern(*models.Episode) (modernau.Document, error) {
	return nil, nil
}
func (*modernEndpointService) VerifyEpisodePasscode(uint64, uint64, string) (bool, error) {
	return false, nil
}

func (s *modernEndpointService) Publish(id, author uint64) error {
	s.called, s.author = true, author
	return nil
}

func (s *modernEndpointService) PublishRevision(id, author uint64, revision int64) error {
	s.called, s.author, s.publishRevision = true, author, &revision
	return errorhandler.NewConflict("Draf sudah berubah di perangkat lain.")
}

func TestPublishAcceptsOptionalExactDraftRevision(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, tc := range []struct {
		body     string
		want     int
		call     bool
		revision bool
	}{
		{"", 200, true, false},
		{`{}`, 200, true, false},
		{`{"expected_revision":4}`, 409, true, true},
		{`{"expected_revision":"4"}`, 400, false, false},
		{`{"expected_revision":1.5}`, 400, false, false},
	} {
		svc := &modernEndpointService{}
		r := gin.New()
		r.POST("/episodes/:id/publish", func(c *gin.Context) { c.Set("user_id", uint(42)); c.Next() }, NewEpisodeController(svc).PublishEpisode)
		w := httptest.NewRecorder()
		req := httptest.NewRequest("POST", "/episodes/12/publish", strings.NewReader(tc.body))
		req.Header.Set("Content-Type", "application/json")
		r.ServeHTTP(w, req)
		if w.Code != tc.want || svc.called != tc.call || tc.call && svc.author != 42 ||
			(svc.publishRevision != nil) != tc.revision || tc.revision && *svc.publishRevision != 4 {
			t.Errorf("body %q: status %d, called %v, response %s", tc.body, w.Code, svc.called, w.Body.String())
		}
	}
}
func TestModernSaveRejectsMissingAndMalformedRevision(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, body := range []string{`{"document":{}}`, `{"document":{},"expected_revision":"0"}`, `{"document":{},"expected_revision":1.5}`, `{"document":{},"expected_revision":null}`} {
		svc := &modernEndpointService{}
		r := gin.New()
		r.PUT("/episodes/:id/modern-studio", NewEpisodeController(svc).SaveModernStudio)
		w := httptest.NewRecorder()
		req := httptest.NewRequest("PUT", "/episodes/12/modern-studio", strings.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		r.ServeHTTP(w, req)
		if w.Code != 422 || svc.called {
			t.Fatalf("bad revision reached service: %s ->%d", body, w.Code)
		}
	}
}
func TestModernSavePropagatesConflictAndAuthenticatedOwner(t *testing.T) {
	svc := &modernEndpointService{conflict: true}
	r := gin.New()
	r.PUT("/episodes/:id/modern-studio", func(c *gin.Context) { c.Set("user_id", uint(42)); c.Next() }, NewEpisodeController(svc).SaveModernStudio)
	w := httptest.NewRecorder()
	req := httptest.NewRequest("PUT", "/episodes/12/modern-studio", strings.NewReader(`{"document":{},"expected_revision":0}`))
	req.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(w, req)
	if w.Code != 409 || svc.author != 42 {
		t.Fatalf("conflict contract failed %d author%d", w.Code, svc.author)
	}
}
