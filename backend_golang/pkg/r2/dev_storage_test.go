package r2

import (
	"bytes"
	"context"
	"image"
	"image/color"
	"image/png"
	"os"
	"path/filepath"
	"testing"

	"aureader/backend/pkg/media"
)

func TestDevStorage_E2E(t *testing.T) {
	tempDir, err := os.MkdirTemp("", "dev-storage-test-*")
	if err != nil {
		t.Fatalf("MkdirTemp failed: %v", err)
	}
	defer os.RemoveAll(tempDir)

	client, cleanup, err := StartDevStorage(tempDir, "http://localhost:8080/images")
	if err != nil {
		t.Fatalf("StartDevStorage failed: %v", err)
	}
	defer cleanup()

	// Generate a tiny test PNG
	img := image.NewRGBA(image.Rect(0, 0, 100, 100))
	for y := 0; y < 100; y++ {
		for x := 0; x < 100; x++ {
			img.Set(x, y, color.RGBA{R: 255, G: 0, B: 128, A: 255})
		}
	}
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		t.Fatalf("png.Encode failed: %v", err)
	}
	rawPNG := buf.Bytes()

	policy := media.Policy{
		MaxImageBytes:   5 << 20,
		MaxAudioBytes:   10 << 20,
		MaxEdge:         1200,
		JPEGQuality:     85,
		CompressEnabled: true,
	}

	ctx := context.Background()
	publicURL, key, report, err := client.StoreProcessed(ctx, "covers", "test_cover.png", "image/png", rawPNG, policy, media.KindImage)
	if err != nil {
		t.Fatalf("StoreProcessed failed: %v", err)
	}

	if key == "" {
		t.Errorf("Expected non-empty key")
	}
	if publicURL != "http://localhost:8080/images/"+key {
		t.Errorf("Expected publicURL to contain key, got: %s", publicURL)
	}
	if report.StoredByte <= 0 {
		t.Errorf("Expected positive stored byte, got %d", report.StoredByte)
	}

	// Verify file persisted on disk in tempDir
	diskFile := filepath.Join(tempDir, filepath.FromSlash(key))
	if _, err := os.Stat(diskFile); os.IsNotExist(err) {
		t.Errorf("File was not saved to disk at %s", diskFile)
	}

	// Verify reading through Open
	stream, err := client.Open(ctx, key, 0, 0)
	if err != nil {
		t.Fatalf("Open failed: %v", err)
	}
	defer stream.Body.Close()

	if stream.Size != report.StoredByte {
		t.Errorf("Stream size %d != stored byte %d", stream.Size, report.StoredByte)
	}

	// Verify Delete
	if err := client.Delete(ctx, key); err != nil {
		t.Errorf("Delete failed: %v", err)
	}

	// Verify Head after Delete returns error
	if _, err := client.Head(ctx, key); err == nil {
		t.Errorf("Expected Head after Delete to fail, but succeeded")
	}
}

