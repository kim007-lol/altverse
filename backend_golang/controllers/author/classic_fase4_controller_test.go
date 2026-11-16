package author

import (
	"bytes"
	"context"
	"encoding/json"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"testing"

	"aureader/backend/models"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type stubFase4ClassicService struct {
	services.ClassicStudioService
	uploadedItems []services.UploadSlideInput
	assets        []models.ClassicSeriesAsset
}

func (s *stubFase4ClassicService) ListSeriesAssets(_ context.Context, _ uint64, _ uint64, _ string) ([]models.ClassicSeriesAsset, error) {
	return s.assets, nil
}

func (s *stubFase4ClassicService) DeleteSeriesAsset(_ context.Context, _ uint64, _ uint64, _ uint64) error {
	return nil
}

func strPtrFase4(s string) *string { return &s }

func (s *stubFase4ClassicService) UploadEpisodeSlides(_ context.Context, episodeID uint64, _ uint64, items []services.UploadSlideInput) ([]models.ClassicPanel, error) {
	s.uploadedItems = append([]services.UploadSlideInput(nil), items...)
	out := make([]models.ClassicPanel, len(items))
	for i, it := range items {
		out[i] = models.ClassicPanel{
			EpisodeID:   episodeID,
			PanelUID:    "pan_test",
			SourceKind:  "upload",
			Mode:        "image",
			Skin:        "upload_image",
			RenderR2Key: strPtrFase4(it.R2Key),
		}
	}
	return out, nil
}

func TestClassicFase4ControllerValidationAndContracts(t *testing.T) {
	gin.SetMode(gin.TestMode)
	svc := &stubFase4ClassicService{
		assets: []models.ClassicSeriesAsset{
			{ID: 9, SeriesID: 7, AssetType: "scene", Label: strPtrFase4("Kafe Malam"), R2Key: "uploads/assets/kafe.webp"},
		},
	}
	ctrl := NewClassicStudioController(svc)

	r := gin.New()
	r.Use(func(c *gin.Context) {
		c.Set("user_id", uint(42))
		c.Next()
	})
	r.GET("/author/series/:id/classic-assets", ctrl.ListSeriesAssets)
	r.POST("/author/series/:id/classic-assets", ctrl.UploadSeriesAsset)
	r.DELETE("/author/series/:id/classic-assets/:assetId", ctrl.DeleteSeriesAsset)
	r.POST("/author/episodes/:id/panels/upload-slides", ctrl.UploadEpisodeSlides)

	// 1. Invalid IDs return 400.
	recBadID := httptest.NewRecorder()
	r.ServeHTTP(recBadID, httptest.NewRequest(http.MethodGet, "/author/series/abc/classic-assets", nil))
	if recBadID.Code != http.StatusBadRequest {
		t.Fatalf("bad series id status = %d, want 400", recBadID.Code)
	}

	recBadAssetID := httptest.NewRecorder()
	r.ServeHTTP(recBadAssetID, httptest.NewRequest(http.MethodDelete, "/author/series/1/classic-assets/nope", nil))
	if recBadAssetID.Code != http.StatusBadRequest {
		t.Fatalf("bad asset id status = %d, want 400", recBadAssetID.Code)
	}

	// 2. List & Delete return 200.
	recList := httptest.NewRecorder()
	r.ServeHTTP(recList, httptest.NewRequest(http.MethodGet, "/author/series/7/classic-assets?asset_type=scene", nil))
	if recList.Code != http.StatusOK {
		t.Fatalf("list assets status = %d, want 200", recList.Code)
	}

	recDel := httptest.NewRecorder()
	r.ServeHTTP(recDel, httptest.NewRequest(http.MethodDelete, "/author/series/7/classic-assets/9", nil))
	if recDel.Code != http.StatusOK {
		t.Fatalf("delete asset status = %d, want 200", recDel.Code)
	}

	// 3. UploadSeriesAsset without multipart file rejects cleanly with 400.
	var emptyMP bytes.Buffer
	mw := multipart.NewWriter(&emptyMP)
	_ = mw.WriteField("asset_type", "scene")
	_ = mw.Close()
	reqNoFile := httptest.NewRequest(http.MethodPost, "/author/series/7/classic-assets", &emptyMP)
	reqNoFile.Header.Set("Content-Type", mw.FormDataContentType())
	recNoFile := httptest.NewRecorder()
	r.ServeHTTP(recNoFile, reqNoFile)
	if recNoFile.Code != http.StatusUnprocessableEntity {
		t.Fatalf("missing multipart file status = %d, want 422 body=%s", recNoFile.Code, recNoFile.Body.String())
	}

	// 4. UploadEpisodeSlides rejects empty batch and >20 items with 422.
	emptyItemsBody, _ := json.Marshal(map[string]interface{}{"items": []interface{}{}})
	reqEmptyItems := httptest.NewRequest(http.MethodPost, "/author/episodes/5/panels/upload-slides", bytes.NewReader(emptyItemsBody))
	reqEmptyItems.Header.Set("Content-Type", "application/json")
	recEmptyItems := httptest.NewRecorder()
	r.ServeHTTP(recEmptyItems, reqEmptyItems)
	if recEmptyItems.Code != http.StatusUnprocessableEntity {
		t.Fatalf("empty items status = %d, want 422", recEmptyItems.Code)
	}

	oversized := make([]map[string]interface{}, 21)
	for i := range oversized {
		oversized[i] = map[string]interface{}{"r2_key": "uploads/pages/sample.webp"}
	}
	overBody, _ := json.Marshal(map[string]interface{}{"items": oversized})
	reqOver := httptest.NewRequest(http.MethodPost, "/author/episodes/5/panels/upload-slides", bytes.NewReader(overBody))
	reqOver.Header.Set("Content-Type", "application/json")
	recOver := httptest.NewRecorder()
	r.ServeHTTP(recOver, reqOver)
	if recOver.Code != http.StatusUnprocessableEntity {
		t.Fatalf("oversized batch status = %d, want 422", recOver.Code)
	}

	// 5. Valid batch returns 201 and forwards sanitized items to service.
	validBody, _ := json.Marshal(map[string]interface{}{
		"items": []map[string]interface{}{
			{"r2_key": "uploads/pages/slide1.webp", "width": 1080, "height": 1350, "mime_type": "image/webp"},
		},
	})
	reqValid := httptest.NewRequest(http.MethodPost, "/author/episodes/5/panels/upload-slides", bytes.NewReader(validBody))
	reqValid.Header.Set("Content-Type", "application/json")
	recValid := httptest.NewRecorder()
	r.ServeHTTP(recValid, reqValid)
	if recValid.Code != http.StatusCreated || len(svc.uploadedItems) != 1 {
		t.Fatalf("valid payload status=%d items=%d body=%s", recValid.Code, len(svc.uploadedItems), recValid.Body.String())
	}
}
