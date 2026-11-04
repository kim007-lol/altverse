package services

import (
	"fmt"
	"strings"
	"testing"
	"time"

	"aureader/backend/models"
)

func TestValidateModernQuota_FreeVsPro(t *testing.T) {
	freeSeries := &models.Series{AuType: "modern", Author: models.User{}}
	future := time.Now().Add(24 * time.Hour)
	proSeries := &models.Series{AuType: "modern", Author: models.User{AuthorProUntil: &future}}

	// 4 checkpoints -> ditolak untuk Free Author, diterima untuk Author Pro
	fourCheckpoints := `{"checkpoints":[{"id":1,"scenes":[]},{"id":2,"scenes":[]},{"id":3,"scenes":[]},{"id":4,"scenes":[]}]}`
	if err := validateModernQuota(freeSeries, &fourCheckpoints); err == nil {
		t.Fatalf("expected Free Author to be rejected for >3 checkpoints")
	}
	if err := validateModernQuota(proSeries, &fourCheckpoints); err != nil {
		t.Fatalf("expected Author Pro to allow >3 checkpoints, got: %v", err)
	}

	// Custom call audio -> ditolak untuk Free Author
	withAudio := `{"checkpoints":[{"id":1,"scenes":[{"type":"call","audio_url":"https://cdn.example/ring.mp3"}]}]}`
	if err := validateModernQuota(freeSeries, &withAudio); err == nil {
		t.Fatalf("expected Free Author to be rejected for custom call audio")
	}
	if err := validateModernQuota(proSeries, &withAudio); err != nil {
		t.Fatalf("expected Author Pro to allow custom call audio, got: %v", err)
	}

	// >15 scenes -> ditolak untuk Free Author
	scenes := make([]string, 16)
	for i := range scenes {
		scenes[i] = fmt.Sprintf(`{"type":"chat","id":"s%d"}`, i)
	}
	sixteenScenes := fmt.Sprintf(`{"checkpoints":[{"id":1,"scenes":[%s]}]}`, strings.Join(scenes, ","))
	if err := validateModernQuota(freeSeries, &sixteenScenes); err == nil {
		t.Fatalf("expected Free Author to be rejected for >15 scenes")
	}
}
