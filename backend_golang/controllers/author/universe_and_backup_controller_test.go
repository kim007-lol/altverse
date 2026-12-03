package author

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"aureader/backend/models"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

func TestUniverseControllerEndpoints(t *testing.T) {
	gin.SetMode(gin.TestMode)
	uRepo := repositories.NewInMemoryUniverseRepository()
	uSvc := services.NewUniverseService(uRepo)
	cRepo := repositories.NewInMemoryClassicStudioRepository()
	castSvc := services.NewUnifiedCastService(uRepo, nil, cRepo, nil)
	ctrl := NewUniverseController(uSvc, castSvc)

	r := gin.New()
	authMW := func(c *gin.Context) {
		c.Set("user_id", uint(10))
		c.Next()
	}
	r.GET("/author/universes", authMW, ctrl.ListUniverses)
	r.POST("/author/universes", authMW, ctrl.CreateUniverse)
	r.GET("/author/universes/:id", authMW, ctrl.GetUniverse)
	r.PUT("/author/universes/:id", authMW, ctrl.UpdateUniverse)
	r.DELETE("/author/universes/:id", authMW, ctrl.DeleteUniverse)
	r.POST("/author/universes/:id/characters", authMW, ctrl.UpsertUniverseCharacter)
	r.GET("/author/universes/:id/characters", authMW, ctrl.ListUniverseCharacters)
	r.DELETE("/author/universes/:id/characters/:charKey", authMW, ctrl.DeleteUniverseCharacter)

	// Create universe
	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/author/universes", bytes.NewBufferString(`{"name":"Dunia Senja","premise":"Fiksi kampus"}`))
	req.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(w, req)
	if w.Code != http.StatusCreated {
		t.Fatalf("POST /author/universes status=%d body=%s", w.Code, w.Body.String())
	}

	// Upsert universe character
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/author/universes/1/characters", bytes.NewBufferString(`{"char_key":"c_senja","display_name":"Senja"}`))
	req.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("POST /author/universes/1/characters status=%d body=%s", w.Code, w.Body.String())
	}

	// List universes
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodGet, "/author/universes", nil)
	r.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("GET /author/universes status=%d body=%s", w.Code, w.Body.String())
	}
	var listResp struct {
		Success bool `json:"success"`
		Data    struct {
			Universes []services.UniverseSummaryDTO `json:"universes"`
		} `json:"data"`
	}
	if err := json.Unmarshal(w.Body.Bytes(), &listResp); err != nil || !listResp.Success || len(listResp.Data.Universes) != 1 || listResp.Data.Universes[0].CharacterCount != 1 {
		t.Fatalf("unexpected list response: %s", w.Body.String())
	}
}

type backupStubService struct {
	services.ClassicStudioService
	lastMode    string
	lastPayload []byte
}

func (b *backupStubService) ExportEpisodeBackup(_ context.Context, _ uint64, _ uint64) (*services.ClassicEpisodeBackup, string, error) {
	return &services.ClassicEpisodeBackup{
		BackupVersion: 1,
		ExportedAt:    "2026-01-01T00:00:00Z",
		SeriesTitle:   "S",
		EpisodeTitle:  "E",
		EpisodeNumber: 1,
		Characters:    []services.ClassicCharacterInput{},
		Panels:        []services.ClassicBackupPanel{},
	}, "altverse-e-backup.json", nil
}

func (b *backupStubService) RestoreEpisodeBackup(_ context.Context, _ uint64, _ uint64, raw []byte, mode string) (*services.ClassicRestoreResult, error) {
	b.lastMode = mode
	b.lastPayload = raw
	if mode == "" {
		mode = "append"
	}
	return &services.ClassicRestoreResult{
		RestoredPanelsCount:     1,
		RestoredCharactersCount: 0,
		Mode:                    mode,
		Panels:                  []models.ClassicPanel{},
		Characters:              []models.ClassicCharacter{},
	}, nil
}

func TestClassicBackupControllerEnvelopeAndRawModes(t *testing.T) {
	gin.SetMode(gin.TestMode)
	stub := &backupStubService{}
	ctrl := NewClassicStudioController(stub)

	r := gin.New()
	authMW := func(c *gin.Context) {
		c.Set("user_id", uint(10))
		c.Next()
	}
	r.GET("/author/episodes/:id/classic-backup", authMW, ctrl.ExportEpisodeBackup)
	r.POST("/author/episodes/:id/classic-restore", authMW, ctrl.RestoreEpisodeBackup)

	// Export
	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/author/episodes/5/classic-backup", nil))
	if w.Code != http.StatusOK {
		t.Fatalf("GET classic-backup status=%d body=%s", w.Code, w.Body.String())
	}

	// Restore with envelope { mode: "replace", backup: { ... } }
	w = httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/author/episodes/5/classic-restore", bytes.NewBufferString(`{"mode":"replace","backup":{"backup_version":1,"panels":[]}}`))
	req.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(w, req)
	if w.Code != http.StatusOK || stub.lastMode != "replace" {
		t.Fatalf("envelope restore failed: status=%d mode=%q body=%s", w.Code, stub.lastMode, w.Body.String())
	}

	// Restore with raw backup JSON and ?mode=append
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/author/episodes/5/classic-restore?mode=append", bytes.NewBufferString(`{"backup_version":1,"panels":[]}`))
	req.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(w, req)
	if w.Code != http.StatusOK || stub.lastMode != "append" {
		t.Fatalf("raw restore failed: status=%d mode=%q body=%s", w.Code, stub.lastMode, w.Body.String())
	}
}
