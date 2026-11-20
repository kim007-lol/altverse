package services

import (
	"strings"
	"testing"

	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/repositories"
)

func TestAICurrentUploadUsesOnlyConfirmedFreshRecap(t *testing.T) {
	snap := &repositories.AICanvasSnapshot{Series: models.Series{ID: 1, AuType: "classic"}, Episode: models.Episode{ID: 2, SeriesID: 1}}
	ex := aiauthor.Extraction{Quality: "sparse", ImageKeys: []string{"legacy.png"}, SourceHash: "source"}
	missing := aiCurrentContext(snap, ex, nil)
	if missing["needs_recap"] != true || missing["confirmed"] != false {
		t.Fatal("unread current images treated as known", missing)
	}
	recap := &models.AIEpisodeMemory{SourceHash: aiSourceFingerprint(snap, ex), Summary: "Laras menerima telepon.", TailText: "Telepon berdering.", Quality: "manual", Confirmed: true}
	confirmed := aiCurrentContext(snap, ex, recap)
	if confirmed["needs_recap"] != false || confirmed["summary"] != recap.Summary || confirmed["tail_text"] != recap.TailText || confirmed["confirmed"] != true {
		t.Fatal("current recap not available", confirmed)
	}
	recap.SourceHash = "old"
	stale := aiCurrentContext(snap, ex, recap)
	if stale["needs_recap"] != true || stale["summary"] != "" || stale["stale"] != true {
		t.Fatal("stale current recap became canon", stale)
	}
	recap.SourceHash = aiSourceFingerprint(snap, ex)
	recap.Confirmed = false
	if aiCurrentContext(snap, ex, recap)["summary"] != "" {
		t.Fatal("unconfirmed current recap became canon")
	}
}

func TestAICurrentPartialNativeExposesCoverageWithoutBlockingTextWork(t *testing.T) {
	snap := &repositories.AICanvasSnapshot{Series: models.Series{ID: 1, AuType: "classic"}, Episode: models.Episode{ID: 2, SeriesID: 1}}
	partial := aiCurrentContext(snap, aiauthor.Extraction{Quality: "partial", Text: "Teks asli pada panel.", Summary: "Teks asli", ImageKeys: []string{"photo.png"}}, nil)
	if partial["needs_recap"] != false || partial["quality"] != "partial" || !strings.Contains(partial["reason"].(string), "gambar") {
		t.Fatal("partial coverage hidden or blocked", partial)
	}
	native := aiCurrentContext(snap, aiauthor.Extraction{Quality: "native", Text: "Asli", Summary: "Asli", TailText: "Akhir"}, nil)
	if native["confirmed"] != true || native["summary"] != "Asli" || native["needs_recap"] != false {
		t.Fatal("native source broken", native)
	}
}

func TestAIEffectivePromptLimitMatchesValidationDefault(t *testing.T) {
	for _, tc := range [][2]int{{0, 1500}, {-1, 1500}, {500, 500}, {10000, 10000}} {
		if actual := aiEffectivePromptChars(tc[0]); actual != tc[1] {
			t.Fatal("wrong advertised prompt limit", tc, actual)
		}
	}
}
