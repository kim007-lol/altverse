package r2

import (
	"context"
	"strings"
	"testing"

	"aureader/backend/pkg/media"
)

func TestStoreAndResolveAuDocumentOffloadsToR2(t *testing.T) {
	client, cleanup, err := StartDevStorage("", "https://pub-f5ef4dcb047c458ba79723646fa83618.r2.dev")
	if err != nil {
		t.Fatalf("StartDevStorage failed: %v", err)
	}
	defer cleanup()

	rawJSON := `{"checkpoints":[{"id":1,"title":"CP 1","scenes":[{"type":"chat","sender":"Ares","text":"Halo dari R2"}]}]}`
	ref, publicURL, err := client.StoreAuDocument(
		context.Background(),
		"au-modern/episodes",
		"series-9-ep-1",
		rawJSON,
		media.DefaultPolicy(),
	)
	if err != nil {
		t.Fatalf("StoreAuDocument failed: %v", err)
	}
	if !IsR2Ref(ref) || !strings.Contains(ref, "au-modern/episodes/") {
		t.Fatalf("expected R2 pointer reference containing au-modern/episodes/, got %s", ref)
	}
	if !strings.HasPrefix(publicURL, "https://pub-f5ef4dcb047c458ba79723646fa83618.r2.dev/au-modern/episodes/") {
		t.Fatalf("unexpected publicURL: %s", publicURL)
	}

	resolved, err := client.ResolveAuDocument(context.Background(), ref)
	if err != nil {
		t.Fatalf("ResolveAuDocument failed: %v", err)
	}
	if resolved != rawJSON {
		t.Fatalf("resolved JSON mismatch: got %s, want %s", resolved, rawJSON)
	}

	client.DeleteAuDocument(context.Background(), ref)
}

