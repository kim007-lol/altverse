package r2

import (
	"bytes"
	"context"
	"errors"
	"image"
	"image/color"
	_ "image/jpeg" // hasil resample halaman foto disimpan sebagai JPEG; decoder perlu terdaftar
	"image/png"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"aureader/backend/pkg/media"
)

// fakeS3 meniru permukaan S3/R2 yang dipakai Client: PUT, HEAD, DELETE.
// StoreProcessed harus terbukti menuliskan hasil kompresi, bukan byte mentah —
// satu-satunya cara membuktikannya tanpa menyentuh bucket asli adalah
// menangkap byte yang benar-benar diterima server.
type fakeS3 struct {
	mu       sync.Mutex
	objects  map[string][]byte
	types    map[string]string
	headSize int64 // bila > 0, HEAD berpura-pura ukuran objek berbeda
	deletes  []string
}

func (f *fakeS3) handler() http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		key := strings.TrimPrefix(r.URL.Path, "/bucket/")

		f.mu.Lock()
		defer f.mu.Unlock()

		switch r.Method {
		case http.MethodPut:
			body, err := readAll(r)
			if err != nil {
				w.WriteHeader(http.StatusInternalServerError)
				return
			}
			f.objects[key] = body
			f.types[key] = r.Header.Get("Content-Type")
			w.Header().Set("ETag", "\"fake\"")
			w.WriteHeader(http.StatusOK)
		case http.MethodHead:
			body, ok := f.objects[key]
			if !ok {
				w.WriteHeader(http.StatusNotFound)
				return
			}
			size := int64(len(body))
			if f.headSize > 0 {
				size = f.headSize
			}
			w.Header().Set("Content-Length", itoa(size))
			w.Header().Set("Content-Type", f.types[key])
			w.Header().Set("ETag", "\"fake\"")
			w.WriteHeader(http.StatusOK)
		case http.MethodDelete:
			delete(f.objects, key)
			f.deletes = append(f.deletes, key)
			w.WriteHeader(http.StatusNoContent)
		case http.MethodGet:
			body, ok := f.objects[key]
			if !ok {
				w.WriteHeader(http.StatusNotFound)
				return
			}
			http.ServeContent(w, r, key, time.Time{}, bytes.NewReader(body))
		default:
			w.WriteHeader(http.StatusMethodNotAllowed)
		}
	})
}

func readAll(r *http.Request) ([]byte, error) {
	var buf bytes.Buffer
	if _, err := buf.ReadFrom(r.Body); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

func itoa(v int64) string {
	if v == 0 {
		return "0"
	}
	digits := ""
	for v > 0 {
		digits = string(rune('0'+v%10)) + digits
		v /= 10
	}
	return digits
}

func newTestClient(t *testing.T) (*Client, *fakeS3, func()) {
	t.Helper()
	store := &fakeS3{objects: map[string][]byte{}, types: map[string]string{}}
	srv := httptest.NewServer(store.handler())

	client, err := New(Config{
		Endpoint:  srv.URL,
		AccessKey: "test-access",
		SecretKey: "test-secret",
		Region:    "auto",
		Bucket:    "bucket",
		PublicURL: "https://cdn.test",
	})
	if err != nil {
		t.Fatalf("New: %v", err)
	}
	return client, store, srv.Close
}

// Halaman besar seperti hasil ekspor penulis: 3000x2000 PNG dengan noise supaya
// kompresi punya pekerjaan nyata, sama seperti scan yang benar-benar diunggah.
func bigPage(t *testing.T) []byte {
	t.Helper()
	img := image.NewNRGBA(image.Rect(0, 0, 3000, 2000))
	seed := uint32(7)
	for y := 0; y < 2000; y++ {
		for x := 0; x < 3000; x++ {
			seed = seed*1664525 + 1013904223
			v := uint8(seed >> 24)
			img.SetNRGBA(x, y, color.NRGBA{R: v, G: uint8(v / 2), B: uint8(255 - v/3), A: 255})
		}
	}
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		t.Fatalf("encode fixture: %v", err)
	}
	return buf.Bytes()
}

// Ini inti dari seluruh fase: file yang masuk bucket sudah dikompresi,
// resolusinya di bawah batas admin, dan metadata yang dikembalikan cocok dengan
// byte yang benar-benar tertulis.
func TestStoreProcessedWritesCompressedBytesNotOriginals(t *testing.T) {
	client, store, closeFn := newTestClient(t)
	defer closeFn()

	original := bigPage(t)
	policy := media.DefaultPolicy()
	policy.MaxImageBytes = 8 << 20
	policy.MaxEdge = 1200

	url, key, rep, err := client.StoreProcessed(context.Background(), "episodes", "chapter-01.png", "image/png", original, policy)
	if err != nil {
		t.Fatalf("StoreProcessed: %v", err)
	}

	if !strings.HasPrefix(key, "episodes/") {
		t.Errorf("key = %q, harus di bawah prefix episodes/", key)
	}
	if strings.Contains(key, "..") {
		t.Errorf("key = %q, masih memuat traversal", key)
	}

	stored, ok := store.objects[key]
	if !ok {
		t.Fatalf("objek %q tidak pernah ditulis ke bucket", key)
	}
	if int64(len(stored)) >= int64(len(original)) {
		t.Errorf("file masuk bucket tanpa mengecil: %d -> %d", len(original), len(stored))
	}
	if rep.StoredByte != int64(len(stored)) {
		t.Errorf("StoredByte = %d, bucket menerima %d", rep.StoredByte, len(stored))
	}
	if rep.OriginalByte != int64(len(original)) {
		t.Errorf("OriginalByte = %d, want %d", rep.OriginalByte, len(original))
	}
	if rep.Width > policy.MaxEdge || rep.Height > policy.MaxEdge {
		t.Errorf("resolusi %dx%d melewati batas %d", rep.Width, rep.Height, policy.MaxEdge)
	}
	if rep.SavingsPercent() <= 0 {
		t.Errorf("savings = %d%%, harus melaporkan penghematan", rep.SavingsPercent())
	}
	if !strings.HasPrefix(url, "https://cdn.test/") {
		t.Errorf("public url = %q, harus memakai domain publik bucket", url)
	}
	if ct := store.types[key]; ct != rep.MIME {
		t.Errorf("Content-Type objek = %q, report MIME = %q", ct, rep.MIME)
	}

	// Yang tersimpan harus bisa didekode ulang: bukti kompresi tidak merusak
	// halaman sampai tidak terbaca.
	if _, _, err := image.Decode(bytes.NewReader(stored)); err != nil {
		t.Errorf("hasil simpan tidak bisa didekode: %v", err)
	}
}

// Non-file (mis. HTML yang menyamar jadi .png) harus ditolak sebelum satu byte
// pun menyentuh bucket.
func TestStoreProcessedRefusesNonMediaBeforeReachingBucket(t *testing.T) {
	client, store, closeFn := newTestClient(t)
	defer closeFn()

	_, _, _, err := client.StoreProcessed(
		context.Background(), "episodes", "page.png", "image/png",
		[]byte("<html><script>alert(1)</script></html>"), media.DefaultPolicy(),
	)
	if err == nil {
		t.Fatal("payload HTML diterima, harusnya ditolak")
	}
	if !isUnsupported(err) {
		t.Errorf("err = %v, ingin penolakan format", err)
	}
	if len(store.objects) != 0 {
		t.Errorf("bucket kemasian %d objek dari upload yang ditolak", len(store.objects))
	}
}

// Batas ukuran ditegakkan server, bukan janji klien.
func TestStoreProcessedEnforcesStoredCap(t *testing.T) {
	client, store, closeFn := newTestClient(t)
	defer closeFn()

	policy := media.DefaultPolicy()
	policy.MaxImageBytes = 2048 // mustahil untuk halaman 3000x2000

	_, _, _, err := client.StoreProcessed(context.Background(), "episodes", "page.png", "image/png", bigPage(t), policy)
	if err == nil {
		t.Fatal("file di atas plafon simpan diterima")
	}
	if !strings.Contains(err.Error(), "batas") && !isTooLarge(err) {
		t.Errorf("err = %v, ingin ErrTooLarge", err)
	}
	for key := range store.objects {
		t.Errorf("objek %q tertulis walau melebihi plafon", key)
	}
}

// Bila HEAD melaporkan ukuran berbeda dari yang kita kirim, metadata tidak
// boleh menunjuk objek yang tidak cocok: file dibersihkan dan request gagal.
func TestStoreProcessedCleansUpWhenHeadDisagrees(t *testing.T) {
	client, store, closeFn := newTestClient(t)
	defer closeFn()

	store.headSize = 12345 // yoyo palsu

	small := media.DefaultPolicy()
	small.PassThroughUnderBytes = 1
	small.MaxImageBytes = 8 << 20

	_, _, _, err := client.StoreProcessed(context.Background(), "covers", "cover.png", "image/png", tinyPNG(t), small)
	if err == nil {
		t.Fatal("ukuran HEAD yang bohong harus membuat penyimpanan gagal")
	}
	if len(store.deletes) != 1 {
		t.Fatalf("objek yatim tidak dihapus: deletes=%v", store.deletes)
	}
	if len(store.objects) != 0 {
		t.Errorf("objek masih tertinggal di bucket: %v", store.objects)
	}
}

func tinyPNG(t *testing.T) []byte {
	t.Helper()
	var buf bytes.Buffer
	if err := png.Encode(&buf, image.NewRGBA(image.Rect(0, 0, 8, 8))); err != nil {
		t.Fatalf("encode: %v", err)
	}
	return buf.Bytes()
}

func isUnsupported(err error) bool { return errors.Is(err, media.ErrUnsupported) }
func isTooLarge(err error) bool    { return errors.Is(err, media.ErrTooLarge) }

// NewKey harus menahan nama file jahat di luar path objek.
func TestNewKeySanitizesFilenames(t *testing.T) {
	client, _, closeFn := newTestClient(t)
	defer closeFn()

	for _, name := range []string{"../../evil.html", "page?.png", `C:\images\halaman 01.png`, ""} {
		key := client.NewKey("episodes", name, "image/png")
		if strings.Contains(key, "..") {
			t.Errorf("key dari %q = %q, ada traversal", name, key)
		}
		if strings.Count(key, "/") != 1 || !strings.HasPrefix(key, "episodes/") {
			t.Errorf("key dari %q = %q, keluar dari prefix", name, key)
		}
		if !strings.HasSuffix(key, ".png") {
			t.Errorf("key dari %q = %q, ekstensi bukan dari mime", name, key)
		}
		if strings.ContainsAny(key, "?\\ ") {
			t.Errorf("key dari %q = %q, masih memuat karakter path/query", key, key)
		}
	}
}

// Saat endpoint hanya meminta gambar atau audio (seperti episodes/ atau covers/),
// dokumen valid (seperti JSON/PDF) harus ditolak sebelum masuk ke bucket.
func TestStoreProcessedRefusesDocumentWhenOnlyImageOrAudioWanted(t *testing.T) {
	client, store, closeFn := newTestClient(t)
	defer closeFn()

	validJSON := []byte(`{"title":"evil document disguised as json"}`)
	_, _, _, err := client.StoreProcessed(
		context.Background(), "episodes", "data.json", "application/json",
		validJSON, media.DefaultPolicy(), media.KindImage, media.KindAudio,
	)
	if err == nil {
		t.Fatal("dokumen json diterima di endpoint media, harusnya ditolak")
	}
	if !isUnsupported(err) {
		t.Errorf("err = %v, ingin penolakan jenis file yang tidak diizinkan", err)
	}
	if len(store.objects) != 0 {
		t.Errorf("bucket kemasukan %d objek dari jenis file yang tidak diizinkan", len(store.objects))
	}
}
