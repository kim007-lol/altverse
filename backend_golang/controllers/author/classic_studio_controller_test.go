package author

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestClassicStudioControllerSchemaAndBannedSkin422(t *testing.T) {
	gin.SetMode(gin.TestMode)
	ctrl := NewClassicStudioController(nil)

	// 1. GET /author/classic/schema returns full contract schema without DB.
	r := gin.New()
	r.Use(func(c *gin.Context) {
		c.Set("user_id", uint(42))
		c.Next()
	})
	r.GET("/author/classic/schema", ctrl.GetSchema)
	r.POST("/author/episodes/:id/panels", ctrl.CreatePanel)

	req := httptest.NewRequest(http.MethodGet, "/author/classic/schema", nil)
	rec := httptest.NewRecorder()
	r.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("schema status = %d, want 200", rec.Code)
	}
	var schemaResp struct {
		Success bool `json:"success"`
		Data    struct {
			FormatVersion int                    `json:"format_version"`
			BannedSkins   []string               `json:"banned_skins"`
			AspectRatios  map[string]interface{} `json:"aspect_ratios"`
		} `json:"data"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &schemaResp); err != nil {
		t.Fatalf("parse schema json: %v", err)
	}
	if !schemaResp.Success || schemaResp.Data.FormatVersion != 2 || len(schemaResp.Data.BannedSkins) == 0 || len(schemaResp.Data.AspectRatios) != 4 {
		t.Fatalf("unexpected schema response: %+v", schemaResp)
	}

	// 2. Banned skin submitted cleanly triggers 422 before hitting DB/service.
	badBody, _ := json.Marshal(map[string]interface{}{
		"mode":     "image",
		"skin":     "bank_transfer",
		"doc_json": map[string]interface{}{"text": "Bukti Transfer BRI"},
	})
	badReq := httptest.NewRequest(http.MethodPost, "/author/episodes/101/panels", bytes.NewReader(badBody))
	badReq.Header.Set("Content-Type", "application/json")
	badRec := httptest.NewRecorder()
	r.ServeHTTP(badRec, badReq)
	if badRec.Code != http.StatusUnprocessableEntity {
		t.Fatalf("banned skin status = %d, want 422 body=%s", badRec.Code, badRec.Body.String())
	}
}

