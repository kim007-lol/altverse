package author

import (
	"encoding/json"
	"testing"

	"aureader/backend/models"
)

func TestAuthorEpisodeViewExposesOwnedExternalSourceAndBGM(t *testing.T) {
	source, normalized := "https://story.pages.dev/part/#chapter-1", "https://story.pages.dev/part"
	music, title, reason := "music/episode.mp3", "Musik cerita", "Menunggu pemeriksaan admin."
	ep := models.Episode{
		ModernSourceType: "external_link", ExternalURL: &source, ExternalURLNormalized: &normalized,
		ExternalReviewReason: &reason, ExternalReviewStatus: "pending_review", ExternalRevision: 5,
		MusicURL: &music, MusicTitle: &title,
	}
	b, err := json.Marshal(toAuthorEpisodeView(ep))
	if err != nil {
		t.Fatal(err)
	}
	var got map[string]any
	if err := json.Unmarshal(b, &got); err != nil {
		t.Fatal(err)
	}
	for field, want := range map[string]any{"external_url": source, "external_url_normalized": normalized, "external_review_reason": reason, "external_revision": float64(5), "music_path": music, "music_title": title} {
		if got[field] != want {
			t.Fatalf("%s=%v want=%v", field, got[field], want)
		}
	}
}
