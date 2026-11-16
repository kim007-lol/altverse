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

func TestResolveAuDocumentEnforcesSizeLimitAndBoundedCache(t *testing.T) {
	client, cleanup, err := StartDevStorage("", "https://pub-f5ef4dcb047c458ba79723646fa83618.r2.dev")
	if err != nil {
		t.Fatalf("StartDevStorage failed: %v", err)
	}
	defer cleanup()

	// Test oversized R2 document is rejected instead of unbounded io.ReadAll.
	oversized := strings.Repeat("a", maxAuDocBytes+64)
	if err := client.Put(context.Background(), "au-modern/episodes/too-big.json", []byte(oversized), "application/json"); err != nil {
		t.Fatalf("Put oversized failed: %v", err)
	}
	if _, err := client.ResolveAuDocument(context.Background(), "r2://au-modern/episodes/too-big.json"); err == nil {
		t.Fatalf("expected ResolveAuDocument to reject document larger than maxAuDocBytes")
	}

	// Test bounded StringLRU cache caps total cached bytes via cache reset helper.
	smallCache := NewAuDocCacheForTest(100)
	prev := swapAuDocCacheForTest(smallCache)
	defer swapAuDocCacheForTest(prev)

	for i := 0; i < 6; i++ {
		key := "au-modern/episodes/doc-" + string(rune('a'+i)) + ".json"
		val := strings.Repeat(string(rune('0'+i)), 30)
		auDocCachePut(key, val)
	}
	_, curBytes, maxBytes := auDocCacheStats()
	if curBytes > maxBytes || maxBytes != 100 {
		t.Fatalf("expected bounded cache <= 100 bytes, got cur=%d max=%d", curBytes, maxBytes)
	}
}

func TestExtractR2KeyParsesBothLegacyAndJsonPointerFormats(t *testing.T) {
	if key, ok := ExtractR2Key("r2://au-modern/episodes/ep-1.json"); !ok || key != "au-modern/episodes/ep-1.json" {
		t.Fatalf("expected r2:// key extraction, got ok=%v key=%q", ok, key)
	}
	if key, ok := ExtractR2Key(`{"r2_key":"au-modern/series/s-1.json","public_url":"https://cdn.example/au-modern/series/s-1.json"}`); !ok || key != "au-modern/series/s-1.json" {
		t.Fatalf("expected JSON pointer key extraction, got ok=%v key=%q", ok, key)
	}
	if _, ok := ExtractR2Key(`{"checkpoints":[{"id":1}]}`); ok {
		t.Fatal("plain AU script JSON must not be treated as R2 key pointer")
	}
}


