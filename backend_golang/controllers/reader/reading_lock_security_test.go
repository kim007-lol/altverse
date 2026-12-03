package reader

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"

	"aureader/backend/models"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

func TestLegacyPasscodeHintIsProjectedWithoutResaving(t *testing.T) {
	for _, tc := range []struct{ raw, clue string }{
		{`{"passcode":"1234","passcode_hint":"Tanggal lahir"}`, "Tanggal lahir"},
		{`{"passcode":"1234","passcode_hint":"Alias","passcode_clue":"Utama"}`, "Utama"},
		{`{"device":{"passcode":"1234","passcode_hint":"Petunjuk perangkat"}}`, "Petunjuk perangkat"},
	} {
		got := sanitizePhoneConfig(tc.raw)
		if got["passcode_clue"] != tc.clue {
			t.Errorf("want clue %q, got %v", tc.clue, got["passcode_clue"])
		}
		encoded, err := json.Marshal(got)
		if err != nil {
			t.Fatal(err)
		}
		if bytes.Contains(encoded, []byte(`"passcode":`)) {
			t.Fatal("PIN must not appear in reader response")
		}
	}
}

type lockSecurityUnlockService struct {
	services.UnlockService
	unlockedMap map[uint64]bool // episodeID -> bool
}

func (s *lockSecurityUnlockService) GetAccess(userID, episodeID uint64) (*services.AccessInfo, error) {
	// Defaults to series 1, author 42
	isOwn := userID == 42
	isUnlocked := s.unlockedMap[episodeID]
	price := 10
	if episodeID == 999 {
		price = 0 // Free episode
	}
	return &services.AccessInfo{
		IsPremium: price > 0,
		IsOwn:     isOwn,
		Unlocked:  isUnlocked,
		Status:    "published",
		SeriesID:  1,
		CoinPrice: price,
	}, nil
}

type lockSecurityEpisodeService struct {
	services.EpisodeService
	pages     []models.Page
	legacyPIN bool
}

func (s *lockSecurityEpisodeService) GetByID(id uint64) (*models.Episode, error) {
	price := 10
	if id == 999 {
		price = 0
	}
	script := `{"checkpoints":[{"id":1,"secret":"cannot_leak"}]}`
	return &models.Episode{
		ID:         id,
		SeriesID:   1,
		Title:      "Episode Test",
		PriceCoins: price,
		Status:     "published",
		AuScript:   &script,
	}, nil
}

func (s *lockSecurityEpisodeService) GetBySeriesAndIdentifier(seriesID uint64, identifier string) (*models.Episode, error) {
	if id, err := strconv.ParseUint(identifier, 10, 64); err == nil {
		return s.GetByID(id)
	}
	return s.GetByID(1)
}

func (s *lockSecurityEpisodeService) GetSeriesByID(id uint64) (*models.Series, error) {
	cfg := `{"instagram_posts":[{"caption":"spoiler"}]}`
	if s.legacyPIN {
		cfg = `{"passcode":"1234","instagram_posts":[{"caption":"spoiler"}]}`
	}
	chars := `[{"name":"Ares"}]`
	return &models.Series{
		ID:          id,
		AuthorID:    42,
		Status:      "published",
		AuType:      "modern",
		PhoneConfig: &cfg,
		Characters:  &chars,
	}, nil
}

func (s *lockSecurityEpisodeService) VerifySeriesPasscode(_ uint64, pin string) (bool, error) {
	return s.legacyPIN && pin == "1234", nil
}

func TestLegacyPINHidesStoryUntilVerified(t *testing.T) {
	ctrl := NewReadingController(&lockSecurityEpisodeService{legacyPIN: true}, nil,
		&lockSecurityUnlockService{unlockedMap: map[uint64]bool{}}, nil, nil)
	r := gin.New()
	r.GET("/episodes/:id/read", ctrl.ReadEpisode)
	r.GET("/reader/series/:id/episodes/:episodeId", ctrl.ReadEpisodeNested)
	r.POST("/reader/series/:id/verify-passcode", ctrl.VerifyPasscode)
	for _, path := range []string{"/episodes/999/read", "/reader/series/1/episodes/999"} {
		w := httptest.NewRecorder()
		r.ServeHTTP(w, httptest.NewRequest("GET", path, nil))
		if w.Code != 200 || !strings.Contains(w.Body.String(), `"legacy_passcode_required":true`) ||
			strings.Contains(w.Body.String(), "cannot_leak") || strings.Contains(w.Body.String(), "spoiler") {
			t.Fatalf("unverified response = %d %s", w.Code, w.Body.String())
		}
	}
	for _, pin := range []string{"0000", "1234"} {
		w := httptest.NewRecorder()
		req := httptest.NewRequest("POST", "/reader/series/1/verify-passcode", strings.NewReader(`{"episode_id":999,"passcode":"`+pin+`"}`))
		req.Header.Set("Content-Type", "application/json")
		r.ServeHTTP(w, req)
		if w.Code != 200 || strings.Contains(w.Body.String(), "cannot_leak") != (pin == "1234") {
			t.Fatalf("verification response = %d %s", w.Code, w.Body.String())
		}
	}
}

func (s *lockSecurityEpisodeService) GetSeriesByIdentifier(identifier string) (*models.Series, error) {
	return s.GetSeriesByID(1)
}

func (s *lockSecurityEpisodeService) GetPages(episodeID uint64) ([]models.Page, error) {
	return s.pages, nil
}

type lockSecuritySocialService struct {
	services.SocialService
}

func (s *lockSecuritySocialService) IsEpisodeLiked(userID, episodeID uint64) (bool, error) {
	return false, nil
}

func (s *lockSecuritySocialService) CountEpisodeLikes(episodeID uint64) (int64, error) {
	return 0, nil
}

func (s *lockSecuritySocialService) GetComments(episodeID uint64, page, perPage int, viewerID uint64) ([]models.Comment, int64, error) {
	return nil, 0, nil
}

func TestLockedEpisodePaywallIntegrityAndAntiBypass(t *testing.T) {
	gin.SetMode(gin.TestMode)

	sixPages := make([]models.Page, 6)
	for i := range sixPages {
		sixPages[i] = models.Page{ID: uint64(i + 1), PageNumber: i + 1, ImageURL: "https://cdn.example.test/page.jpg"}
	}

	epSvc := &lockSecurityEpisodeService{pages: sixPages}
	unlockSvc := &lockSecurityUnlockService{unlockedMap: map[uint64]bool{}}
	socSvc := &lockSecuritySocialService{}
	ctrl := NewReadingController(epSvc, nil, unlockSvc, socSvc, nil)

	r := gin.New()
	r.Use(func(c *gin.Context) {
		// Normal reader (user 7, not owner)
		c.Set("user_id", uint(7))
		c.Set("role", "reader")
		c.Next()
	})
	r.GET("/reader/series/:id/episodes/:episodeId", ctrl.ReadEpisodeNested)
	r.GET("/episodes/:id/read", ctrl.ReadEpisode)

	t.Run("Premium episode without unlock is locked and leaks no content", func(t *testing.T) {
		for _, path := range []string{"/reader/series/1/episodes/100", "/episodes/100/read"} {
			w := httptest.NewRecorder()
			req := httptest.NewRequest("GET", path, nil)
			r.ServeHTTP(w, req)

			if w.Code != http.StatusOK {
				t.Fatalf("%s returned status %d", path, w.Code)
			}

			var body struct {
				Success bool                   `json:"success"`
				Data    map[string]interface{} `json:"data"`
			}
			if err := json.Unmarshal(w.Body.Bytes(), &body); err != nil {
				t.Fatalf("failed to decode response: %v", err)
			}

			data := body.Data
			if locked, ok := data["locked"].(bool); !ok || !locked {
				t.Fatalf("expected locked == true, got %v", data["locked"])
			}

			// Security check: 'pages' MUST NOT be present
			if pages, ok := data["pages"]; ok && pages != nil {
				t.Fatalf("SECURITY BREACH: full pages leaked on locked episode: %v", pages)
			}

			// Security check: 'au_script' MUST NOT be present
			if script, ok := data["au_script"]; ok && script != nil {
				t.Fatalf("SECURITY BREACH: au_script leaked on locked episode: %v", script)
			}

			// Security check: 'phone_config' and 'characters' MUST NOT leak on locked episode
			if pc, ok := data["phone_config"]; ok && pc != nil {
				t.Fatalf("SECURITY BREACH: phone_config leaked on locked episode: %v", pc)
			}
			if chars, ok := data["characters"]; ok && chars != nil {
				t.Fatalf("SECURITY BREACH: characters leaked on locked episode: %v", chars)
			}

			// Preview pages must be present and capped at 3
			previewPages, ok := data["preview_pages"].([]interface{})
			if !ok {
				t.Fatalf("expected preview_pages on locked episode")
			}
			if len(previewPages) > 3 {
				t.Fatalf("expected at most 3 preview pages, got %d", len(previewPages))
			}
		}
	})

	t.Run("Query parameters like ?checkpoint cannot bypass lock and leak au_script", func(t *testing.T) {
		w := httptest.NewRecorder()
		req := httptest.NewRequest("GET", "/reader/series/1/episodes/100?checkpoint=0", nil)
		r.ServeHTTP(w, req)

		var body struct {
			Data map[string]interface{} `json:"data"`
		}
		_ = json.Unmarshal(w.Body.Bytes(), &body)
		if script, ok := body.Data["au_script"]; ok && script != nil {
			t.Fatalf("SECURITY BREACH: au_script bypassed via ?checkpoint parameter: %v", script)
		}
	})

	t.Run("Free episode (PriceCoins == 0) delivers full content", func(t *testing.T) {
		w := httptest.NewRecorder()
		req := httptest.NewRequest("GET", "/reader/series/1/episodes/999", nil)
		r.ServeHTTP(w, req)

		var body struct {
			Data map[string]interface{} `json:"data"`
		}
		_ = json.Unmarshal(w.Body.Bytes(), &body)

		if locked, ok := body.Data["locked"].(bool); !ok || locked {
			t.Fatalf("expected locked == false for free episode, got %v", body.Data["locked"])
		}

		if _, ok := body.Data["au_script"]; !ok {
			t.Fatalf("expected au_script for free episode")
		}
	})

	t.Run("Once episode is unlocked, full pages and au_script are delivered", func(t *testing.T) {
		unlockSvc.unlockedMap[100] = true

		w := httptest.NewRecorder()
		req := httptest.NewRequest("GET", "/reader/series/1/episodes/100", nil)
		r.ServeHTTP(w, req)

		var body struct {
			Data map[string]interface{} `json:"data"`
		}
		_ = json.Unmarshal(w.Body.Bytes(), &body)

		if locked, ok := body.Data["locked"].(bool); !ok || locked {
			t.Fatalf("expected locked == false after unlock, got %v", body.Data["locked"])
		}

		if _, ok := body.Data["au_script"]; !ok {
			t.Fatalf("expected au_script for unlocked episode")
		}
	})

	t.Run("Author reading their own episode is never locked", func(t *testing.T) {
		unlockSvc.unlockedMap[100] = false // not unlocked by purchase

		authorEngine := gin.New()
		authorEngine.Use(func(c *gin.Context) {
			c.Set("user_id", uint(42)) // Author ID
			c.Set("role", "author")
			c.Next()
		})
		authorEngine.GET("/reader/series/:id/episodes/:episodeId", ctrl.ReadEpisodeNested)

		w := httptest.NewRecorder()
		req := httptest.NewRequest("GET", "/reader/series/1/episodes/100", nil)
		authorEngine.ServeHTTP(w, req)

		var body struct {
			Data map[string]interface{} `json:"data"`
		}
		_ = json.Unmarshal(w.Body.Bytes(), &body)

		if locked, ok := body.Data["locked"].(bool); !ok || locked {
			t.Fatalf("expected locked == false for author, got %v", body.Data["locked"])
		}
		if own, ok := body.Data["is_own_episode"].(bool); !ok || !own {
			t.Fatalf("expected is_own_episode == true for author")
		}
	})
}

func TestLockedEpisodeProgressTrackingBlocked(t *testing.T) {
	gin.SetMode(gin.TestMode)

	epSvc := &lockSecurityEpisodeService{}
	unlockSvc := &lockSecurityUnlockService{unlockedMap: map[uint64]bool{}}
	ctrl := NewReadingController(epSvc, nil, unlockSvc, nil, nil)

	r := gin.New()
	r.Use(func(c *gin.Context) {
		c.Set("user_id", uint(7))
		c.Set("role", "reader")
		c.Next()
	})
	r.POST("/reader/series/:id/episodes/:episodeId/progress", ctrl.UpdateProgress)

	payload := []byte(`{"last_read_page":5,"progress_percentage":80}`)
	w := httptest.NewRecorder()
	req := httptest.NewRequest("POST", "/reader/series/1/episodes/100/progress", bytes.NewReader(payload))
	req.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(w, req)

	// Must be blocked with 403 Forbidden
	if w.Code != http.StatusForbidden {
		t.Fatalf("expected status 403 Forbidden when tracking progress on locked episode, got %d (body: %s)", w.Code, w.Body.String())
	}
}
