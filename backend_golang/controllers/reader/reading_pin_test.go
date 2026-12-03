package reader

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/modernau"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

const lockedModernDocument = `{"phone":{"device":{"passcode":"0411","passcode_clue":"Kode favorit","wallpapers":["https://cdn.example.test/wallpaper.webp"]},"characters":[{"id":"ares","name":"Ares"}],"apps":{"mail":[{"id":"mail1","subject":"Rahasia"}]}},"script":{"flow":{"start":"scene1","scenes":[{"id":"scene1","type":"chat","messages":[{"text":"Isi cerita rahasia"}]}]}}}`

type passcodeModernEpisodeService struct {
	*fakeModernEpisodeSvc
	services.ModernStudioService
	document       modernau.Document
	publishedErr   error
	oldVerifyHook  func()
	oldVerifyCalls int
	getByIDCalls   int
}

func (s *passcodeModernEpisodeService) GetByID(id uint64) (*models.Episode, error) {
	s.getByIDCalls++
	return s.fakeModernEpisodeSvc.GetByID(id)
}

func (s *passcodeModernEpisodeService) PublishedModern(*models.Episode) (modernau.Document, error) {
	if s.publishedErr != nil {
		return nil, s.publishedErr
	}
	return s.document, nil
}

func (s *passcodeModernEpisodeService) VerifyEpisodePasscode(seriesID, episodeID uint64, passcode string) (bool, error) {
	s.oldVerifyCalls++
	if s.oldVerifyHook != nil {
		s.oldVerifyHook()
	}
	return seriesID == 1 && episodeID == 11 && passcode == "0411", nil
}

func (s *passcodeModernEpisodeService) VerifyPublishedModernPasscode(ep *models.Episode, passcode string) (modernau.Document, bool, error) {
	doc, err := s.PublishedModern(ep)
	if err != nil {
		return nil, false, err
	}
	valid := modernau.Passcode(string(doc["phone"])) == passcode
	if !valid {
		return nil, false, nil
	}
	return doc, true, nil
}

func newPasscodeReader(t *testing.T) (*ReadingController, *passcodeModernEpisodeService) {
	t.Helper()
	gin.SetMode(gin.TestMode)
	document, err := modernau.NormalizeDocument(json.RawMessage(lockedModernDocument))
	if err != nil {
		t.Fatalf("normalize published fixture: %v", err)
	}
	published := lockedModernDocument
	base := &fakeModernEpisodeSvc{
		series: &models.Series{ID: 1, Status: "published", AuType: "modern"},
		ep: &models.Episode{
			ID: 11, SeriesID: 1, EpisodeNumber: 1, Status: "published",
			ModernPublished: &published, ModernPublishedRevision: 3,
		},
		pages: []models.Page{{ID: 101, EpisodeID: 11, PageNumber: 1, ImageURL: "page-secret.webp"}},
	}
	service := &passcodeModernEpisodeService{fakeModernEpisodeSvc: base, document: document}
	return NewReadingController(service, nil, &visibilityUnlock{}, nil, nil), service
}

func decodeReaderData(t *testing.T, body []byte) map[string]any {
	t.Helper()
	var envelope struct {
		Data map[string]any `json:"data"`
	}
	if err := json.Unmarshal(body, &envelope); err != nil {
		t.Fatalf("decode response: %v (%s)", err, body)
	}
	return envelope.Data
}

func TestModernPasscodeReadReturnsOnlyLockMetadataBeforeUnlock(t *testing.T) {
	ctrl, service := newPasscodeReader(t)
	service.ep.Pages = []models.Page{{ID: 999, ImageURL: "preloaded-secret.webp"}}
	r := gin.New()
	r.GET("/reader/series/:id/episodes/:episodeId", ctrl.ReadEpisodeNested)
	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/reader/series/1/episodes/11?checkpoint=0", nil))
	if w.Code != http.StatusOK {
		t.Fatalf("read status=%d body=%s", w.Code, w.Body.String())
	}
	data := decodeReaderData(t, w.Body.Bytes())
	if data["modern_passcode_required"] != true {
		t.Fatalf("expected passcode-required metadata, got %+v", data)
	}
	if data["revision"] != float64(3) || data["published_revision"] != float64(3) {
		t.Fatalf("lock response lost the published revision: %+v", data)
	}
	phone, ok := data["phone_config"].(map[string]any)
	if !ok || phone["has_passcode"] != true || phone["passcode_length"] != float64(4) {
		t.Fatalf("lock metadata missing from phone_config: %+v", data["phone_config"])
	}
	device, _ := phone["device"].(map[string]any)
	if device["has_passcode"] != true || device["passcode_length"] != float64(4) {
		t.Fatalf("device lock metadata missing: %+v", device)
	}
	if phone["passcode_clue"] != "Kode favorit" {
		t.Fatalf("expected lock clue to remain available: %+v", phone)
	}
	if phone["revision"] != float64(3) {
		t.Fatalf("phone lock metadata lost the published revision: %+v", phone)
	}
	if _, exists := phone["characters"]; exists {
		t.Fatalf("character data leaked in the lock screen config: %+v", phone["characters"])
	}
	if _, exists := phone["apps"]; exists {
		t.Fatalf("app story data leaked in the lock screen config: %+v", phone["apps"])
	}
	for _, key := range []string{"modern_document", "au_script", "characters", "pages", "preview_pages", "reader_document"} {
		if value, exists := data[key]; exists && value != nil {
			t.Errorf("protected content field %q leaked before PIN: %+v", key, value)
		}
	}
	if bytes.Contains(w.Body.Bytes(), []byte("Isi cerita rahasia")) || bytes.Contains(w.Body.Bytes(), []byte("page-secret.webp")) || bytes.Contains(w.Body.Bytes(), []byte("Rahasia")) || bytes.Contains(w.Body.Bytes(), []byte("Ares")) || bytes.Contains(w.Body.Bytes(), []byte(`"passcode":"0411"`)) {
		t.Fatalf("protected story, page, or PIN leaked: %s", w.Body.String())
	}
	if bytes.Contains(w.Body.Bytes(), []byte("preloaded-secret.webp")) {
		t.Fatalf("preloaded nested episode pages leaked through lock: %s", w.Body.String())
	}
}

func TestModernPasscodeVerificationUsesOneSnapshot(t *testing.T) {
	ctrl, service := newPasscodeReader(t)
	service.oldVerifyHook = func() {
		replacement := strings.ReplaceAll(lockedModernDocument, "0411", "9876")
		replacement = strings.ReplaceAll(replacement, "Isi cerita rahasia", "New revision secret")
		var err error
		service.document, err = modernau.NormalizeDocument(json.RawMessage(replacement))
		if err != nil {
			t.Fatal(err)
		}
		service.ep.ModernPublishedRevision = 4
	}
	r := gin.New()
	r.POST("/reader/series/:id/verify-passcode", ctrl.VerifyPasscode)
	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest(http.MethodPost, "/reader/series/1/verify-passcode", strings.NewReader(`{"passcode":"0411","episode_id":11}`)))
	if w.Code != http.StatusOK {
		t.Fatalf("verify status=%d body=%s", w.Code, w.Body.String())
	}
	data := decodeReaderData(t, w.Body.Bytes())
	if data["valid"] != true {
		t.Fatalf("correct snapshot PIN rejected: %+v", data)
	}
	if service.oldVerifyCalls != 0 || service.getByIDCalls != 1 {
		t.Fatalf("PIN verification re-fetched the snapshot: old verify=%d reads=%d", service.oldVerifyCalls, service.getByIDCalls)
	}
	if bytes.Contains(w.Body.Bytes(), []byte("New revision secret")) || !bytes.Contains(w.Body.Bytes(), []byte("Isi cerita rahasia")) {
		t.Fatalf("PIN unlocked a different published snapshot: %s", w.Body.String())
	}
}

func TestLegacyPasscodeVerificationDoesNotNormalizeReaderDocument(t *testing.T) {
	ctrl, service := newPasscodeReader(t)
	service.ep.ModernPublished = nil
	invalidLegacyScript := "not-json"
	service.ep.AuScript = &invalidLegacyScript
	r := gin.New()
	r.POST("/reader/series/:id/verify-passcode", ctrl.VerifyPasscode)
	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest(http.MethodPost, "/reader/series/1/verify-passcode", strings.NewReader(`{"passcode":"0411","episode_id":11}`)))
	if w.Code != http.StatusOK {
		t.Fatalf("legacy PIN status=%d body=%s", w.Code, w.Body.String())
	}
	data := decodeReaderData(t, w.Body.Bytes())
	if data["valid"] != true {
		t.Fatalf("correct legacy PIN rejected: %+v", data)
	}
	if _, exists := data["reader_document"]; exists {
		t.Fatalf("legacy PIN response changed its existing shape: %+v", data)
	}
}

func TestModernPublishedReadFailureDoesNotFallThroughToSuccess(t *testing.T) {
	ctrl, service := newPasscodeReader(t)
	service.publishedErr = errorhandler.NewServiceUnavailable("Dokumen cerita belum tersedia.")
	r := gin.New()
	r.GET("/reader/series/:id/episodes/:episodeId", ctrl.ReadEpisodeNested)
	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/reader/series/1/episodes/11", nil))
	if w.Code != http.StatusServiceUnavailable {
		t.Fatalf("expected service failure status, got %d body=%s", w.Code, w.Body.String())
	}
	if bytes.Contains(w.Body.Bytes(), []byte(`"success":true`)) || bytes.Contains(w.Body.Bytes(), []byte("page-secret.webp")) {
		t.Fatalf("failed published-document read fell through to success or leaked pages: %s", w.Body.String())
	}
}

func TestModernPublishedReadRejectsMissingDocument(t *testing.T) {
	ctrl, service := newPasscodeReader(t)
	service.document = nil
	r := gin.New()
	r.GET("/reader/series/:id/episodes/:episodeId", ctrl.ReadEpisodeNested)
	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/reader/series/1/episodes/11", nil))
	if w.Code != http.StatusServiceUnavailable {
		t.Fatalf("missing published doc status=%d body=%s", w.Code, w.Body.String())
	}
	if bytes.Contains(w.Body.Bytes(), []byte(`"success":true`)) {
		t.Fatalf("missing published doc fell through to success: %s", w.Body.String())
	}
}

func TestModernPasscodeReadOmitsPreloadedPagesOnFlatRoute(t *testing.T) {
	ctrl, service := newPasscodeReader(t)
	service.ep.Pages = []models.Page{{ID: 999, ImageURL: "preloaded-secret.webp"}}
	r := gin.New()
	r.GET("/episodes/:id/read", ctrl.ReadEpisode)
	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/episodes/11/read", nil))
	if w.Code != http.StatusOK {
		t.Fatalf("read status=%d body=%s", w.Code, w.Body.String())
	}
	if bytes.Contains(w.Body.Bytes(), []byte("preloaded-secret.webp")) || bytes.Contains(w.Body.Bytes(), []byte("page-secret.webp")) {
		t.Fatalf("flat route leaked pages before PIN: %s", w.Body.String())
	}
	if len(service.ep.Pages) != 1 {
		t.Fatal("response sanitization mutated the episode snapshot")
	}
}

func TestModernPasscodeReadOmitsPreloadedSeriesCharacters(t *testing.T) {
	for _, path := range []string{"/episodes/11/read", "/reader/series/1/episodes/11"} {
		t.Run(path, func(t *testing.T) {
			ctrl, service := newPasscodeReader(t)
			characters := `[{"id":"spoiler","name":"Secret Character Twist"}]`
			service.ep.Series = models.Series{ID: 1, Characters: &characters}
			r := gin.New()
			r.GET("/episodes/:id/read", ctrl.ReadEpisode)
			r.GET("/reader/series/:id/episodes/:episodeId", ctrl.ReadEpisodeNested)
			w := httptest.NewRecorder()
			r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, path, nil))
			if w.Code != http.StatusOK {
				t.Fatalf("read status=%d body=%s", w.Code, w.Body.String())
			}
			if bytes.Contains(w.Body.Bytes(), []byte("Secret Character Twist")) || bytes.Contains(w.Body.Bytes(), []byte(`"characters"`)) {
				t.Fatalf("preloaded series character data leaked before PIN: %s", w.Body.String())
			}
			if service.ep.Series.Characters == nil {
				t.Fatal("response sanitization mutated the episode's series")
			}
		})
	}
}

func TestModernPasscodeVerificationRechecksSnapshotReadability(t *testing.T) {
	for _, tc := range []struct {
		name   string
		mutate func(*passcodeModernEpisodeService)
		status int
	}{
		{"series mismatch", func(s *passcodeModernEpisodeService) { s.ep.SeriesID = 2 }, http.StatusNotFound},
		{"episode mismatch", func(s *passcodeModernEpisodeService) { s.ep.ID = 12 }, http.StatusNotFound},
		{"draft snapshot", func(s *passcodeModernEpisodeService) { s.ep.Status = "draft" }, http.StatusNotFound},
		{"new premium price", func(s *passcodeModernEpisodeService) { s.ep.PriceCoins = 10 }, http.StatusForbidden},
		{"wrong format", func(s *passcodeModernEpisodeService) { s.series.AuType = "classic" }, http.StatusNotFound},
		{"storage failure", func(s *passcodeModernEpisodeService) {
			s.publishedErr = errorhandler.NewServiceUnavailable("Dokumen cerita belum tersedia.")
		}, http.StatusServiceUnavailable},
	} {
		t.Run(tc.name, func(t *testing.T) {
			ctrl, service := newPasscodeReader(t)
			tc.mutate(service)
			r := gin.New()
			r.POST("/reader/series/:id/verify-passcode", ctrl.VerifyPasscode)
			w := httptest.NewRecorder()
			r.ServeHTTP(w, httptest.NewRequest(http.MethodPost, "/reader/series/1/verify-passcode", strings.NewReader(`{"passcode":"0411","episode_id":11}`)))
			if w.Code != tc.status {
				t.Fatalf("status=%d want=%d body=%s", w.Code, tc.status, w.Body.String())
			}
			if bytes.Contains(w.Body.Bytes(), []byte(`"success":true`)) || bytes.Contains(w.Body.Bytes(), []byte(`"reader_document"`)) {
				t.Fatalf("unreadable snapshot was returned: %s", w.Body.String())
			}
		})
	}
}

func TestModernPasscodeVerificationReturnsSafeCompleteReaderDocument(t *testing.T) {
	ctrl, _ := newPasscodeReader(t)
	r := gin.New()
	r.POST("/reader/series/:id/verify-passcode", ctrl.VerifyPasscode)

	wrong := httptest.NewRecorder()
	r.ServeHTTP(wrong, httptest.NewRequest(http.MethodPost, "/reader/series/1/verify-passcode", strings.NewReader(`{"passcode":"9999","episode_id":11}`)))
	if wrong.Code != http.StatusOK {
		t.Fatalf("wrong PIN status=%d body=%s", wrong.Code, wrong.Body.String())
	}
	wrongData := decodeReaderData(t, wrong.Body.Bytes())
	if wrongData["valid"] != false {
		t.Fatalf("expected wrong PIN to be rejected: %+v", wrongData)
	}
	if _, exists := wrongData["reader_document"]; exists {
		t.Fatalf("wrong PIN must not return the reader document: %+v", wrongData)
	}

	correct := httptest.NewRecorder()
	r.ServeHTTP(correct, httptest.NewRequest(http.MethodPost, "/reader/series/1/verify-passcode", strings.NewReader(`{"passcode":"0411","episode_id":11}`)))
	if correct.Code != http.StatusOK {
		t.Fatalf("correct PIN status=%d body=%s", correct.Code, correct.Body.String())
	}
	data := decodeReaderData(t, correct.Body.Bytes())
	if data["valid"] != true {
		t.Fatalf("expected correct PIN to be accepted: %+v", data)
	}
	document, ok := data["reader_document"].(map[string]any)
	if !ok {
		t.Fatalf("reader_document missing after correct PIN: %+v", data)
	}
	phone, _ := document["phone"].(map[string]any)
	if phone["has_passcode"] != true || phone["passcode_length"] != float64(4) {
		t.Fatalf("reader document did not preserve lock status: %+v", phone)
	}
	characters, _ := phone["characters"].(map[string]any)
	people, _ := characters["people"].([]any)
	apps, _ := phone["apps"].(map[string]any)
	mail, _ := apps["mail"].([]any)
	script, _ := document["script"].(map[string]any)
	flow, _ := script["flow"].(map[string]any)
	scenes, _ := flow["scenes"].([]any)
	if len(people) != 1 || len(mail) != 1 || len(scenes) != 1 {
		t.Fatalf("reader document is incomplete: phone=%+v script=%+v", phone, script)
	}
	if bytes.Contains(correct.Body.Bytes(), []byte(`"passcode":"0411"`)) {
		t.Fatalf("PIN leaked in successful response: %s", correct.Body.String())
	}
}
