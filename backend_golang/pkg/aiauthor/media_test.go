package aiauthor

import (
	"encoding/json"
	"slices"
	"testing"
)

func TestMediaReferencesDoesNotPromoteDialogueLinksToAssets(t *testing.T) {
	var doc any
	_ = json.Unmarshal([]byte(`{"text":"https://example.com/not-an-asset.png","notes":{"pinned_notes":"episodes/not-media.png"},"device":{"wallpapers":["wallpapers/approved.png"]},"messages":[{"text":"do not use https://other.example/image","media_url":"episodes/approved.jpg"}],"photos":[{"photo":"episodes/photo.png"}],"avatarUrl":"avatars/cast.png"}`), &doc)
	refs := MediaReferences(doc)
	for _, wanted := range []string{"wallpapers/approved.png", "episodes/approved.jpg", "episodes/photo.png", "avatars/cast.png"} {
		if !slices.Contains(refs, wanted) {
			t.Fatal("missing media slot", wanted, refs)
		}
	}
	if len(refs) != 4 {
		t.Fatal("promoted story text", refs)
	}
}
