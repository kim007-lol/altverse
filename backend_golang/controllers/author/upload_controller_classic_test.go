package author

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"

	"github.com/gin-gonic/gin"
)

func TestLimitsPayloadHasNonZeroMediaCaps(t *testing.T) {
	payload := limitsPayload()
	maxImg, ok := payload["max_image_bytes"].(int64)
	if !ok || maxImg <= 0 {
		t.Fatalf("expected positive int64 max_image_bytes, got %#v", payload["max_image_bytes"])
	}
	maxAud, ok := payload["max_audio_bytes"].(int64)
	if !ok || maxAud <= 0 {
		t.Fatalf("expected positive int64 max_audio_bytes, got %#v", payload["max_audio_bytes"])
	}
}

func TestValidImagePathAllowsEpisodesAndClassicOnly(t *testing.T) {
	cases := []struct {
		path string
		want bool
	}{
		{"episodes/12/slide-01.webp", true},
		{"classic/12/panel-abc.png", true},
		{"classic/slide.jpg", true},
		{"proofs/secret.png", false},
		{"avatars/u1.webp", false},
		{"classic/../episodes/a.png", false},
		{"https://evil.com/classic/a.png", false},
		{"classic/audio.mp3", false},
	}
	for _, tc := range cases {
		if got := validImagePath(tc.path); got != tc.want {
			t.Errorf("validImagePath(%q) = %v, want %v", tc.path, got, tc.want)
		}
	}
}

func TestDeletePageReleasesMediaRef(t *testing.T) {
	gin.SetMode(gin.TestMode)
	repo := repositories.NewInMemoryMediaObjectRepository()
	ctx := context.Background()
	_, _ = repo.RegisterOrIncrement(ctx, &models.SysMediaObject{
		R2Key:  "classic/page-to-delete.webp",
		SHA256: strings.Repeat("c", 64),
	})

	h := NewUploadController(nil, nil).WithMediaRegistry(repo)
	if h.mediaRepo == nil {
		t.Fatal("expected mediaRepo wired")
	}

	// Verify releasePageMedia helper transitions ref_count -> 0 / pending_gc.
	h.releaseMediaRef(ctx, "classic/page-to-delete.webp")
	due, _ := repo.ListDueGC(ctx, time.Now().UTC().Add(25*time.Hour), 10)
	if len(due) != 1 || due[0].R2Key != "classic/page-to-delete.webp" {
		t.Fatalf("expected released key pending_gc after grace, got %+v", due)
	}

	// Ensure invalid page id still returns 400 safely.
	rec := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(rec)
	c.Request = httptest.NewRequest(http.MethodDelete, "/author/pages/bad", nil)
	c.Params = gin.Params{{Key: "id", Value: "bad"}}
	c.Set("user_id", uint(1))
	h.DeletePage(c)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("status = %d, want 400", rec.Code)
	}
}
