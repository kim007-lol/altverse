package r2

import (
	"bytes"
	"context"
	"image"
	"image/color"
	"image/png"
	"net/http/httptest"
	"sync"
	"testing"

	"aureader/backend/pkg/media"
)

type memoryDedupRegistry struct {
	mu      sync.Mutex
	byKey   map[string]MediaRecord
	bySHA25 map[string]string
}

func newMemoryDedupRegistry() *memoryDedupRegistry {
	return &memoryDedupRegistry{
		byKey:   make(map[string]MediaRecord),
		bySHA25: make(map[string]string),
	}
}

func (m *memoryDedupRegistry) FindActiveBySHA256(_ context.Context, sha256Hex string) (*MediaRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	key, ok := m.bySHA25[sha256Hex]
	if !ok {
		return nil, nil
	}
	rec, ok := m.byKey[key]
	if !ok || rec.Status != "active" {
		return nil, nil
	}
	cp := rec
	return &cp, nil
}

func (m *memoryDedupRegistry) RegisterOrIncrement(_ context.Context, rec MediaRecord) (*MediaRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if existingKey, ok := m.bySHA25[rec.SHA256]; ok {
		cur := m.byKey[existingKey]
		if cur.Status == "active" {
			cur.RefCount++
			m.byKey[existingKey] = cur
			cp := cur
			return &cp, nil
		}
	}
	rec.Status = "active"
	if rec.RefCount <= 0 {
		rec.RefCount = 1
	}
	m.byKey[rec.R2Key] = rec
	if rec.SHA256 != "" {
		m.bySHA25[rec.SHA256] = rec.R2Key
	}
	cp := rec
	return &cp, nil
}

func encodeSolidPNG(t *testing.T, w, h int) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, w, h))
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			img.Set(x, y, color.RGBA{R: 25, G: 120, B: 230, A: 255})
		}
	}
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		t.Fatalf("png.Encode: %v", err)
	}
	return buf.Bytes()
}

func TestStoreProcessedDedupReusesIdenticalBytes(t *testing.T) {
	s3 := &fakeS3{objects: map[string][]byte{}, types: map[string]string{}}
	srv := httptest.NewServer(s3.handler())
	defer srv.Close()

	client, err := New(Config{
		Endpoint:  srv.URL,
		Bucket:    "bucket",
		AccessKey: "ak",
		SecretKey: "sk",
	})
	if err != nil {
		t.Fatalf("r2.New: %v", err)
	}

	reg := newMemoryDedupRegistry()
	ctx := context.Background()
	policy := media.ClassicSlidePolicy()
	if policy.MaxEdge != 1920 || policy.MaxImageBytes != 2<<20 {
		t.Fatalf("unexpected ClassicSlidePolicy: %+v", policy)
	}

	raw := encodeSolidPNG(t, 1080, 1350)

	_, key1, rep1, dedup1, err := client.StoreProcessedDedup(ctx, "classic", "slide.png", "image/png", raw, policy, reg, media.KindImage)
	if err != nil {
		t.Fatalf("first StoreProcessedDedup: %v", err)
	}
	if dedup1 {
		t.Fatal("first upload must not report dedup=true")
	}
	if rep1.Width != 1080 || rep1.Height != 1350 {
		t.Fatalf("unexpected dimensions: %dx%d", rep1.Width, rep1.Height)
	}

	// Second upload of identical image bytes: must deduplicate (zero additional R2 objects).
	_, key2, _, dedup2, err := client.StoreProcessedDedup(ctx, "classic", "slide-copy.png", "image/png", raw, policy, reg, media.KindImage)
	if err != nil {
		t.Fatalf("second StoreProcessedDedup: %v", err)
	}
	if !dedup2 {
		t.Fatal("second upload of identical bytes must report dedup=true")
	}
	if key2 != key1 {
		t.Fatalf("expected key reuse %q, got %q", key1, key2)
	}
	s3.mu.Lock()
	objectCount := len(s3.objects)
	s3.mu.Unlock()
	if objectCount != 1 {
		t.Fatalf("expected strictly 1 R2 object in bucket, got %d", objectCount)
	}
	if reg.byKey[key1].RefCount != 2 {
		t.Fatalf("expected ref_count=2 after dedup hit, got %d", reg.byKey[key1].RefCount)
	}
}
