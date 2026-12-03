package aiauthor

import (
	"aureader/backend/pkg/r2"
	"bytes"
	"context"
	"errors"
	"io"
	"strings"
	"testing"
)

type memoryBlobs struct {
	objects map[string][]byte
	mime    string
}

func (m *memoryBlobs) Put(_ context.Context, k string, b []byte, mt string) error {
	m.objects[k] = append([]byte(nil), b...)
	m.mime = mt
	return nil
}
func (m *memoryBlobs) Open(_ context.Context, k string, _, _ int64) (*r2.Stream, error) {
	b, ok := m.objects[k]
	if !ok {
		return nil, errors.New("missing")
	}
	return &r2.Stream{Body: io.NopCloser(bytes.NewReader(b)), Size: int64(len(b))}, nil
}
func (m *memoryBlobs) Head(_ context.Context, k string) (r2.HeadResult, error) {
	return r2.HeadResult{Size: int64(len(m.objects[k]))}, nil
}
func (m *memoryBlobs) Delete(_ context.Context, k string) error { delete(m.objects, k); return nil }

func TestPrivateStoreEncryptsAndScopesEveryOperation(t *testing.T) {
	blobs := &memoryBlobs{objects: map[string][]byte{}}
	store, err := NewPrivateStore(blobs, "local-test-memory-secret-with-at-least-32-bytes")
	if err != nil {
		t.Fatal(err)
	}
	scope := Scope{AuthorID: 1, SeriesID: 10, EpisodeID: 100}
	raw := []byte(`{"pinned_notes":"private cliffhanger"}`)
	ref, err := store.Put(context.Background(), scope, raw)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.HasPrefix(ref, "ai-private/u1/s10/e100/") || bytes.Contains(blobs.objects[ref], []byte("cliffhanger")) || blobs.mime != "application/octet-stream" {
		t.Fatal("public/plaintext AI memory")
	}
	restored, err := store.Get(context.Background(), scope, ref)
	if err != nil || !bytes.Equal(raw, restored) {
		t.Fatalf("roundtrip %s %v", restored, err)
	}
	for _, other := range []Scope{{AuthorID: 2, SeriesID: 10, EpisodeID: 100}, {AuthorID: 1, SeriesID: 11, EpisodeID: 100}, {AuthorID: 1, SeriesID: 10, EpisodeID: 101}} {
		if _, err := store.Get(context.Background(), other, ref); err == nil {
			t.Fatal("cross-scope read")
		}
		if err := store.Delete(context.Background(), other, ref); err == nil {
			t.Fatal("cross-scope delete")
		}
	}
	blobs.objects[ref][len(blobs.objects[ref])-1] ^= 1
	if _, err := store.Get(context.Background(), scope, ref); err == nil {
		t.Fatal("tampering accepted")
	}
}

func TestPrivateStoreRejectsTraversalAndChecksWrite(t *testing.T) {
	blobs := &memoryBlobs{objects: map[string][]byte{}}
	store, _ := NewPrivateStore(blobs, "local-test-memory-secret-with-at-least-32-bytes")
	scope := Scope{AuthorID: 1, SeriesID: 10}
	for _, ref := range []string{"https://cdn.example.com/a.json", "episodes/a.json", "ai-private/u1/s10/e0/../e1/x.bin", "ai-private/u1/s10/e0/%2e%2e/x.bin"} {
		if _, err := store.Get(context.Background(), scope, ref); err == nil {
			t.Fatalf("unsafe reference %s", ref)
		}
	}
	if _, err := store.Put(context.Background(), Scope{}, []byte(`{}`)); err == nil {
		t.Fatal("empty owner")
	}
	if _, err := store.Put(context.Background(), scope, make([]byte, 9<<20)); err == nil {
		t.Fatal("unbounded payload")
	}
}

func TestPrivateStoreRegistersPlannedKeyBeforeUploading(t *testing.T) {
	blobs := &memoryBlobs{objects: map[string][]byte{}}
	store, _ := NewPrivateStore(blobs, "local-test-memory-secret-with-at-least-32-bytes")
	scope := Scope{AuthorID: 1, SeriesID: 2}
	called := false
	ref, err := store.PutTracked(context.Background(), scope, []byte(`{}`), func(key string) error {
		called = true
		if len(blobs.objects) != 0 || !strings.HasPrefix(key, scope.Prefix()) {
			t.Fatal("object uploaded before registry")
		}
		return nil
	})
	if err != nil || !called || len(blobs.objects[ref]) == 0 {
		t.Fatal("tracked write failed", err)
	}
	count := len(blobs.objects)
	_, err = store.PutTracked(context.Background(), scope, []byte(`{}`), func(string) error { return errors.New("registry unavailable") })
	if err == nil || len(blobs.objects) != count {
		t.Fatal("upload continued without durable registry")
	}
}
