package reader

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"aureader/backend/models"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type fakeModernEpisodeSvc struct {
	services.EpisodeService
	series *models.Series
	ep     *models.Episode
}

func (f *fakeModernEpisodeSvc) GetByID(id uint64) (*models.Episode, error) {
	return f.ep, nil
}

func (f *fakeModernEpisodeSvc) GetSeriesByID(id uint64) (*models.Series, error) {
	return f.series, nil
}

func (f *fakeModernEpisodeSvc) GetPages(episodeID uint64) ([]models.Page, error) {
	return nil, nil
}

func (f *fakeModernEpisodeSvc) VerifySeriesPasscode(seriesID uint64, pin string) (bool, error) {
	return pin == "0411", nil
}

func TestSanitizePhoneConfigAndSliceCheckpoint(t *testing.T) {
	rawCfg := `{"wallpaper_url":"https://img/w.png","passcode":"0412","passcode_clue":"Tanggal jadian"}`
	sanitized := sanitizePhoneConfig(rawCfg)
	if _, leaked := sanitized["passcode"]; leaked {
		t.Fatalf("expected passcode to be stripped from public phone_config")
	}
	if sanitized["has_passcode"] != true || sanitized["passcode_length"] != 4 {
		t.Fatalf("unexpected sanitized phone_config metadata: %+v", sanitized)
	}

	rawScript := `{"checkpoints":[{"id":1,"title":"Pagi","scenes":[{"type":"chat"}]},{"id":2,"title":"Malam","scenes":[{"type":"call"}]}]}`
	sliced, ok := sliceScriptByCheckpoint(rawScript, 0).(map[string]interface{})
	if !ok || len(sliced["checkpoints"].([]interface{})) != 1 {
		t.Fatalf("expected checkpoint=0 to slice out checkpoint 2, got: %+v", sliced)
	}
}

func TestVerifyPasscodeEndpointE2E(t *testing.T) {
	gin.SetMode(gin.TestMode)
	ctrl := NewReadingController(&fakeModernEpisodeSvc{}, nil, nil, nil, nil)
	r := gin.New()
	r.POST("/api/v1/reader/series/:id/verify-passcode", ctrl.VerifyPasscode)

	// 1. Wrong PIN -> valid: false
	wrongBody, _ := json.Marshal(map[string]string{"passcode": "9999"})
	req1 := httptest.NewRequest(http.MethodPost, "/api/v1/reader/series/1/verify-passcode", bytes.NewReader(wrongBody))
	req1.Header.Set("Content-Type", "application/json")
	w1 := httptest.NewRecorder()
	r.ServeHTTP(w1, req1)
	if w1.Code != http.StatusOK {
		t.Fatalf("expected status 200 on wrong PIN check, got %d", w1.Code)
	}
	var resp1 struct {
		Data map[string]bool `json:"data"`
	}
	_ = json.Unmarshal(w1.Body.Bytes(), &resp1)
	if resp1.Data["valid"] {
		t.Fatalf("expected valid=false for wrong PIN 9999")
	}

	// 2. Right PIN -> valid: true
	rightBody, _ := json.Marshal(map[string]string{"passcode": "0411"})
	req2 := httptest.NewRequest(http.MethodPost, "/api/v1/reader/series/1/verify-passcode", bytes.NewReader(rightBody))
	req2.Header.Set("Content-Type", "application/json")
	w2 := httptest.NewRecorder()
	r.ServeHTTP(w2, req2)
	if w2.Code != http.StatusOK {
		t.Fatalf("expected status 200 on right PIN check, got %d", w2.Code)
	}
	var resp2 struct {
		Data map[string]bool `json:"data"`
	}
	_ = json.Unmarshal(w2.Body.Bytes(), &resp2)
	if !resp2.Data["valid"] {
		t.Fatalf("expected valid=true for right PIN 0411")
	}
}
