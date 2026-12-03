package reader

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"aureader/backend/config"
	"aureader/backend/helper"
	"aureader/backend/models"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type externalEntryActivity struct {
	services.ActivityService
	readCalls int
}

func (s *externalEntryActivity) Record(_ uint64, activity string) {
	if activity == "read_episode" {
		s.readCalls++
	}
}

func externalEntryFixture() (*gin.Engine, *models.Episode, *lockSecurityUnlockService, *visibilityTracking, *externalEntryActivity) {
	gin.SetMode(gin.TestMode)
	source := "https://story.pages.dev/paid/?chapter=2#scene-3"
	normalized := "https://story.pages.dev/paid?chapter=2"
	music, title := "music/paid-secret.mp3", "Paid music secret"
	script := `{"secret":"stale-native-secret"}`
	phone := `{"passcode":"0411","private_note":"stale-phone-secret"}`
	characters := `[{"name":"stale-cast-secret"}]`
	ep := &models.Episode{
		ID: 100, SeriesID: 1, Title: "External story", Status: "published", PriceCoins: 10,
		ModernSourceType: "external_link", ExternalURL: &source, ExternalURLNormalized: &normalized,
		ExternalEmbeddable: true, ExternalReviewStatus: "approved", ExternalRevision: 3,
		MusicURL: &music, MusicTitle: &title, AuScript: &script,
		Pages:  []models.Page{{ID: 3, ImageURL: "stale-page-secret.webp"}},
		Series: models.Series{PhoneConfig: &phone, Characters: &characters},
	}
	epSvc := &fakeModernEpisodeSvc{
		ep:     ep,
		series: &models.Series{ID: 1, AuthorID: 42, Status: "ongoing", AuType: "modern", Slug: "external-story", PhoneConfig: &phone, Characters: &characters},
		pages:  []models.Page{{ID: 3, ImageURL: "stale-page-secret.webp"}, {ID: 4, ImageURL: "stale-page-2-secret.webp"}},
	}
	unlock := &lockSecurityUnlockService{unlockedMap: map[uint64]bool{}}
	tracking := &visibilityTracking{}
	activity := &externalEntryActivity{}
	ctrl := NewReadingController(epSvc, tracking, unlock, nil, activity)
	r := gin.New()
	r.Use(func(c *gin.Context) { c.Set("user_id", uint(7)); c.Set("role", "reader"); c.Next() })
	r.GET("/episodes/:id/read", ctrl.ReadEpisode)
	r.GET("/reader/series/:id/episodes/:episodeId", ctrl.ReadEpisodeNested)
	r.POST("/episodes/:id/progress", ctrl.UpdateProgress)
	r.POST("/reader/series/:id/episodes/:episodeId/progress", ctrl.UpdateProgress)
	r.POST("/track/read", ctrl.TrackRead)
	r.POST("/track/view", ctrl.TrackView)
	return r, ep, unlock, tracking, activity
}

func externalEntryRequest(r *gin.Engine, method, path, body string) *httptest.ResponseRecorder {
	req := httptest.NewRequest(method, path, strings.NewReader(body))
	req.RemoteAddr = "203.0.113.77:1234"
	req.Header.Set("User-Agent", "external-entry-regression")
	if body != "" {
		req.Header.Set("Content-Type", "application/json")
	}
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)
	return w
}

func TestExternalReaderEntryPaywallAndQualifiedToken(t *testing.T) {
	previous := config.App
	config.App = &config.Config{JWTSecret: strings.Repeat("external-key", 4)}
	t.Cleanup(func() { config.App = previous })
	r, ep, unlock, tracking, activity := externalEntryFixture()
	for _, path := range []string{"/episodes/100/read", "/reader/series/1/episodes/100"} {
		t.Run(path, func(t *testing.T) {
			unlock.unlockedMap[100] = false
			locked := externalEntryRequest(r, http.MethodGet, path, "")
			if locked.Code != http.StatusOK {
				t.Fatalf("locked status=%d: %s", locked.Code, locked.Body.String())
			}
			var body struct {
				Data map[string]any `json:"data"`
			}
			if err := json.Unmarshal(locked.Body.Bytes(), &body); err != nil {
				t.Fatal(err)
			}
			if body.Data["locked"] != true || body.Data["modern_source_type"] != "external_link" {
				t.Fatalf("missing external paywall metadata: %s", locked.Body.String())
			}
			for _, secret := range []string{"story.pages.dev", "paid-secret", "Paid music secret", "stale-native-secret", "stale-phone-secret", "stale-cast-secret", "stale-page-secret"} {
				if bytes.Contains(locked.Body.Bytes(), []byte(secret)) {
					t.Fatalf("paywall leaked %q: %s", secret, locked.Body.String())
				}
			}
			for _, field := range []string{"external_url", "external_domain", "external_read_token", "music_path", "music_title", "au_script", "phone_config", "characters"} {
				if body.Data[field] != nil {
					t.Fatalf("locked field %s=%v", field, body.Data[field])
				}
			}

			unlock.unlockedMap[100] = true
			opened := externalEntryRequest(r, http.MethodGet, path+"?checkpoint=99", "")
			if opened.Code != http.StatusOK {
				t.Fatalf("unlocked status=%d: %s", opened.Code, opened.Body.String())
			}
			if err := json.Unmarshal(opened.Body.Bytes(), &body); err != nil {
				t.Fatal(err)
			}
			if body.Data["locked"] != false || body.Data["external_url"] != *ep.ExternalURL || body.Data["external_domain"] != "story.pages.dev" || body.Data["external_embeddable"] != true || body.Data["external_trust_tier"] != "trusted" {
				t.Fatalf("unlocked contract mismatch: %s", opened.Body.String())
			}
			if body.Data["music_path"] != *ep.MusicURL || body.Data["music_title"] != *ep.MusicTitle {
				t.Fatalf("authorized BGM missing: %s", opened.Body.String())
			}
			for _, field := range []string{"au_script", "phone_config", "characters", "modern_passcode_required"} {
				if body.Data[field] != nil {
					t.Fatalf("external source inherited native field %s=%v", field, body.Data[field])
				}
			}
			for _, secret := range []string{"stale-native-secret", "stale-phone-secret", "stale-cast-secret", "stale-page-secret"} {
				if bytes.Contains(opened.Body.Bytes(), []byte(secret)) {
					t.Fatalf("external reader leaked stale native content %q", secret)
				}
			}
			token, ok := body.Data["external_read_token"].(string)
			if !ok || token == "" || body.Data["external_read_min_seconds"] != float64(helper.ExternalReadMinSeconds) {
				t.Fatalf("qualified read capability missing: %s", opened.Body.String())
			}
			if _, err := helper.VerifyExternalReadToken(token, 7, 1, 100, 3, *ep.ExternalURLNormalized, helper.ExternalReadPeer("203.0.113.77", "external-entry-regression"), time.Now().Add(16*time.Second)); err != nil {
				t.Fatalf("reader token not scoped to authorized source: %v", err)
			}
		})
	}
	if tracking.viewCalls != 0 || tracking.progressCalls != 0 || activity.readCalls != 0 {
		t.Fatalf("entry granted unqualified activity: views=%d progress=%d reads=%d", tracking.viewCalls, tracking.progressCalls, activity.readCalls)
	}
}

func TestExternalReaderHidesUnapprovedSourceEvenAfterUnlock(t *testing.T) {
	r, ep, unlock, tracking, activity := externalEntryFixture()
	unlock.unlockedMap[100] = true
	for _, status := range []string{"pending_review", "rejected"} {
		ep.ExternalReviewStatus = status
		for _, path := range []string{"/episodes/100/read", "/reader/series/1/episodes/100"} {
			w := externalEntryRequest(r, http.MethodGet, path, "")
			if w.Code != http.StatusNotFound || strings.Contains(w.Body.String(), "story.pages.dev") {
				t.Fatalf("status=%s path=%s response=%d %s", status, path, w.Code, w.Body.String())
			}
		}
	}
	if tracking.viewCalls != 0 || activity.readCalls != 0 {
		t.Fatal("unapproved external episode counted as read")
	}
}

func TestExternalReaderFailsClosedWithoutReadSigningKey(t *testing.T) {
	previous := config.App
	config.App = nil
	t.Cleanup(func() { config.App = previous })
	r, _, unlock, _, _ := externalEntryFixture()
	unlock.unlockedMap[100] = true
	for _, path := range []string{"/episodes/100/read", "/reader/series/1/episodes/100"} {
		w := externalEntryRequest(r, http.MethodGet, path, "")
		if w.Code != http.StatusServiceUnavailable || strings.Contains(w.Body.String(), "story.pages.dev") || strings.Contains(w.Body.String(), "paid-secret") {
			t.Fatalf("unsigned entry response=%d %s", w.Code, w.Body.String())
		}
	}
}

func TestExternalReaderLegacyTrackingCannotAwardProgress(t *testing.T) {
	r, _, unlock, tracking, activity := externalEntryFixture()
	unlock.unlockedMap[100] = true
	for _, tc := range []struct {
		path, body string
		status     int
	}{
		{"/episodes/100/progress", `{"last_read_page":1,"progress_percentage":10}`, http.StatusForbidden},
		{"/reader/series/1/episodes/100/progress", `{"last_read_page":1,"progress_percentage":10}`, http.StatusForbidden},
		{"/track/read", `{"episode_id":100,"last_page":99,"progress":100,"dwell_ms":999999,"slides_viewed":99,"qualified":true}`, http.StatusOK},
		{"/track/view", `{"episode_id":100}`, http.StatusOK},
	} {
		w := externalEntryRequest(r, http.MethodPost, tc.path, tc.body)
		if w.Code != tc.status {
			t.Fatalf("%s response=%d %s", tc.path, w.Code, w.Body.String())
		}
	}
	if tracking.viewCalls != 0 || tracking.progressCalls != 0 || activity.readCalls != 0 {
		t.Fatalf("legacy tracking bypassed dwell proof: views=%d progress=%d reads=%d", tracking.viewCalls, tracking.progressCalls, activity.readCalls)
	}
}
