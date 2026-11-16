package shared

import (
	"fmt"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"

	"aureader/backend/pkg/r2"

	"github.com/gin-gonic/gin"
)

// fakeBucket adalah pengganti R2 untuk test: HEAD mengembalikan metadata, GET
// menghormati Range persis seperti S3. Dengan ini jalur buffer/stream/304 proxy
// bisa dibuktikan tanpa menyentuh bucket asli milik user.
type fakeBucket struct {
	objects map[string][]byte
	types   map[string]string
	etags   map[string]string
	mtime   time.Time
	gets    int // jumlah GET yang benar-benar menyentuh storage
	heads   int
}

func (f *fakeBucket) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	key := strings.TrimPrefix(r.URL.Path, "/test-bucket/")
	body, ok := f.objects[key]
	if !ok {
		w.Header().Set("Content-Type", "application/xml")
		w.WriteHeader(http.StatusNotFound)
		fmt.Fprint(w, `<Error><Code>NoSuchKey</Code><Message>The specified key does not exist.</Message></Error>`)
		return
	}
	etag := f.etags[key]
	ct := f.types[key]
	if ct == "" {
		ct = "application/octet-stream"
	}
	w.Header().Set("ETag", etag)
	w.Header().Set("Content-Type", ct)
	w.Header().Set("Last-Modified", f.mtime.UTC().Format(http.TimeFormat))

	if r.Method == http.MethodHead {
		f.heads++
		w.Header().Set("Content-Length", strconv.Itoa(len(body)))
		w.WriteHeader(http.StatusOK)
		return
	}

	if rng := r.Header.Get("Range"); rng != "" {
		start, end, ok := parseTestRange(rng, int64(len(body)))
		if !ok {
			w.Header().Set("Content-Range", "bytes */"+strconv.Itoa(len(body)))
			w.WriteHeader(http.StatusRequestedRangeNotSatisfiable)
			return
		}
		f.gets++
		part := body[start : end+1]
		w.Header().Set("Content-Range", fmt.Sprintf("bytes %d-%d/%d", start, end, len(body)))
		w.Header().Set("Content-Length", strconv.Itoa(len(part)))
		w.WriteHeader(http.StatusPartialContent)
		w.Write(part)
		return
	}

	f.gets++
	w.Header().Set("Content-Length", strconv.Itoa(len(body)))
	w.WriteHeader(http.StatusOK)
	w.Write(body)
}

func parseTestRange(spec string, size int64) (int64, int64, bool) {
	if !strings.HasPrefix(spec, "bytes=") {
		return 0, 0, false
	}
	a, b, found := strings.Cut(strings.TrimPrefix(spec, "bytes="), "-")
	if !found {
		return 0, 0, false
	}
	start, err := strconv.ParseInt(a, 10, 64)
	if err != nil || start >= size {
		return 0, 0, false
	}
	end := size - 1
	if b != "" {
		if v, err := strconv.ParseInt(b, 10, 64); err == nil && v < end {
			end = v
		}
	}
	return start, end, true
}

func newProxyTBucket(t *testing.T, objects map[string][]byte, types map[string]string) (*ImageProxyController, *fakeBucket) {
	t.Helper()
	fake := &fakeBucket{
		objects: objects,
		types:   types,
		etags:   map[string]string{},
		mtime:   time.Now().UTC().Truncate(time.Second),
	}
	for k, v := range objects {
		fake.etags[k] = fmt.Sprintf("\"%x\"", len(v))
	}
	srv := httptest.NewServer(fake)
	t.Cleanup(srv.Close)

	store, err := r2.New(r2.Config{
		Endpoint:  srv.URL,
		AccessKey: "ak",
		SecretKey: "sk",
		Region:    "auto",
		Bucket:    "test-bucket",
	})
	if err != nil {
		t.Fatalf("r2.New: %v", err)
	}
	return NewImageProxyController(store, 8), fake
}

func doGet(ctrl *ImageProxyController, path string, headers map[string]string) *httptest.ResponseRecorder {
	gin.SetMode(gin.TestMode)
	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(http.MethodGet, path, nil)
	for k, v := range headers {
		c.Request.Header.Set(k, v)
	}
	// /images/*filepath → Gin menaruh "episodes/1.png" di Param("filepath").
	c.Params = gin.Params{{Key: "filepath", Value: "/" + strings.TrimPrefix(path, "/images/")}}
	ctrl.Serve(c)
	// Gin menunda penulisan status sampai ada body; handler 304/416 kita tidak
	// menulis body, jadi di engine nyata Engine.ServeHTTP yang mem-flush. Test
	// memakai context langsung, jadi flush sendiri.
	c.Writer.WriteHeaderNow()
	return w
}

func TestNewImageProxyControllerNilWithoutStorage(t *testing.T) {
	if ctrl := NewImageProxyController(nil, 8); ctrl != nil {
		t.Fatal("proxy harus nil bila R2 tidak dikonfigurasi, supaya rute /images tidak didaftarkan")
	}
}

func TestProxyRejectsKeysOutsideAllowlist(t *testing.T) {
	objects := map[string][]byte{"private/export.csv": []byte("rahasia")}
	ctrl, fake := newProxyTBucket(t, objects, map[string]string{"private/export.csv": "text/csv"})

	for _, key := range []string{"private/export.csv", "episodes/../../etc/passwd", "episodes/a.svg", ""} {
		w := doGet(ctrl, "/images/"+key, nil)
		if w.Code != http.StatusNotFound {
			t.Errorf("key %q harus 404, dapat %d", key, w.Code)
		}
	}
	if fake.gets != 0 {
		t.Errorf("key terlarang tidak boleh menyentuh storage sama sekali, GET=%d", fake.gets)
	}
}

func TestProxyServesPageAndCachesSecondHit(t *testing.T) {
	page := []byte("\x89PNG\r\n\x1a\n" + strings.Repeat("a", 500))
	ctrl, fake := newProxyTBucket(t,
		map[string][]byte{"episodes/1/page-01.png": page},
		map[string]string{"episodes/1/page-01.png": "image/png"})

	w := doGet(ctrl, "/images/episodes/1/page-01.png", nil)
	if w.Code != http.StatusOK {
		t.Fatalf("status = %d, ingin 200", w.Code)
	}
	if got := w.Header().Get("Content-Type"); got != "image/png" {
		t.Errorf("content-type = %q", got)
	}
	if got := w.Header().Get("X-Cache"); got != "MISS" {
		t.Errorf("X-Cache = %q, ingin MISS", got)
	}
	if w.Header().Get("ETag") == "" {
		t.Error("ETag wajib ada: tanpa itu reader mengunduh ulang tiap geser halaman")
	}
	if w.Header().Get("Accept-Ranges") != "bytes" {
		t.Error("Accept-Ranges harus bytes supaya pemutar musik bisa seek")
	}

	firstGets := fake.gets
	w2 := doGet(ctrl, "/images/episodes/1/page-01.png", nil)
	if w2.Header().Get("X-Cache") != "HIT" {
		t.Errorf("request kedua harus HIT, dapat %q", w2.Header().Get("X-Cache"))
	}
	if fake.gets != firstGets {
		t.Error("cache HIT tidak boleh memanggil storage")
	}
	if w2.Body.String() != string(page) {
		t.Error("byte dari cache harus identik dengan byte asli")
	}
}

func TestProxyHonoursIfNoneMatch(t *testing.T) {
	page := []byte("\x89PNG\r\n\x1a\n" + strings.Repeat("b", 200))
	ctrl, fake := newProxyTBucket(t,
		map[string][]byte{"covers/a.png": page},
		map[string]string{"covers/a.png": "image/png"})

	first := doGet(ctrl, "/images/covers/a.png", nil)
	etag := first.Header().Get("ETag")
	if etag == "" {
		t.Fatal("tidak ada ETag untuk dipakai If-None-Match")
	}
	getsAfterFirst := fake.gets

	w := doGet(ctrl, "/images/covers/a.png", map[string]string{"If-None-Match": etag})
	if w.Code != http.StatusNotModified {
		t.Fatalf("If-None-Match yang cocok harus 304, dapat %d", w.Code)
	}
	if w.Body.Len() != 0 {
		t.Errorf("304 tidak boleh berisi body (%d byte)", w.Body.Len())
	}
	if fake.gets != getsAfterFirst {
		t.Error("304 tidak boleh membaca body dari storage")
	}

	// ETag lain harus tetap dilayani 200.
	if w := doGet(ctrl, "/images/covers/a.png", map[string]string{"If-None-Match": `"other"`}); w.Code != http.StatusOK {
		t.Errorf("ETag tidak cocok harus 200, dapat %d", w.Code)
	}
}

func TestProxyServesRangeForAudioSeek(t *testing.T) {
	// Objek besar → jalur stream (head.Size > maxProxyImageBytes diuji terpisah
	// dengan ukuran sebenarnya; di sini kita pakai Range pada objek kecil yang
	// dilayani http.ServeContent).
	body := []byte(strings.Repeat("Z", 4096))
	ctrl, _ := newProxyTBucket(t,
		map[string][]byte{"episodes/1/music.mp3": body},
		map[string]string{"episodes/1/music.mp3": "audio/mpeg"})

	w := doGet(ctrl, "/images/episodes/1/music.mp3", map[string]string{"Range": "bytes=1000-1999"})
	if w.Code != http.StatusPartialContent {
		t.Fatalf("Range yang sah harus 206, dapat %d", w.Code)
	}
	if got := w.Header().Get("Content-Range"); got != "bytes 1000-1999/4096" {
		t.Errorf("Content-Range = %q", got)
	}
	if w.Body.Len() != 1000 {
		t.Errorf("body = %d byte, ingin 1000", w.Body.Len())
	}
	if ct := w.Header().Get("Content-Type"); ct != "audio/mpeg" {
		t.Errorf("audio harus tetap content-type aslinya, dapat %q", ct)
	}
	// Musik tidak masuk LRU: cache gambar tidak boleh dimakan file 10 MB.
	if status := doGet(ctrl, "/images/episodes/1/music.mp3", nil).Header().Get("X-Cache"); status == "HIT" {
		t.Error("musik tidak boleh mengisi cache gambar")
	}
}

func TestProxySniffsUnsafeContentType(t *testing.T) {
	html := []byte("<html><script>alert(1)</script></html>")
	ctrl, _ := newProxyTBucket(t,
		map[string][]byte{"covers/x.png": html},
		map[string]string{"covers/x.png": "text/html"})

	w := doGet(ctrl, "/images/covers/x.png", nil)
	if got := w.Header().Get("Content-Type"); got != "application/octet-stream" {
		t.Errorf("HTML yang menyamar jadi gambar harus jadi octet-stream, dapat %q", got)
	}
	if d := w.Header().Get("Content-Disposition"); !strings.HasPrefix(d, "attachment") {
		t.Errorf("payload tak dikenal harus diunduh, bukan dibuka inline: %q", d)
	}
	if w.Header().Get("X-Content-Type-Options") != "nosniff" {
		t.Error("nosniff wajib ada di semua respon proxy")
	}
}

func TestProxyStreamsOversizedObject(t *testing.T) {
	// Objek di atas maxProxyImageBytes tidak pernah di-buffer: dia lewat
	// serveStreamed. Kita buat objek sedikit lebih besar dari plafon.
	size := maxProxyImageBytes + 4096
	body := make([]byte, size)
	for i := range body {
		body[i] = byte('A' + i%26)
	}
	ctrl, fake := newProxyTBucket(t,
		map[string][]byte{"episodes/1/huge.mp3": body},
		map[string]string{"episodes/1/huge.mp3": "audio/mpeg"})

	w := doGet(ctrl, "/images/episodes/1/huge.mp3", map[string]string{"Range": "bytes=200-299"})
	if w.Code != http.StatusPartialContent {
		t.Fatalf("stream 206 diharapkan, dapat %d", w.Code)
	}
	if w.Body.Len() != 100 {
		t.Errorf("potongan = %d byte, ingin 100", w.Body.Len())
	}
	if !strings.Contains(string(w.Body.Bytes()), "A") {
		t.Error("isi potongan salah")
	}
	if fake.gets == 0 {
		t.Error("jalur stream harus tetap membaca storage")
	}

	// Range tidak masuk akal → 416 dengan total ukuran.
	w = doGet(ctrl, "/images/episodes/1/huge.mp3", map[string]string{"Range": "bytes=99999999999-"})
	if w.Code != http.StatusRequestedRangeNotSatisfiable {
		t.Errorf("Range di luar objek harus 416, dapat %d", w.Code)
	}
	if cr := w.Header().Get("Content-Range"); cr != "bytes */"+strconv.Itoa(size) {
		t.Errorf("Content-Range 416 = %q", cr)
	}
}

func TestProxyMissingObjectIs404(t *testing.T) {
	ctrl, _ := newProxyTBucket(t, map[string][]byte{}, map[string]string{})
	w := doGet(ctrl, "/images/episodes/1/kosong.png", nil)
	if w.Code != http.StatusNotFound {
		t.Errorf("objek hilang harus 404, dapat %d", w.Code)
	}
}

func TestCacheStatsReportsUsage(t *testing.T) {
	ctrl, _ := newProxyTBucket(t, map[string][]byte{}, map[string]string{})
	gin.SetMode(gin.TestMode)
	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(http.MethodGet, "/image-cache/stats", nil)
	ctrl.CacheStats(c)
	if w.Code != http.StatusOK {
		t.Fatalf("stats = %d", w.Code)
	}
	// max_mb 8 → tidak boleh panic atau pembagian nol.
	if !strings.Contains(w.Body.String(), "max_mb") {
		t.Errorf("body = %s", w.Body.String())
	}
}

func TestProxyRejectsSpoofedHTMLAndSVGAndSetsCSP(t *testing.T) {
	validPNG := []byte("\x89PNG\r\n\x1a\n" + strings.Repeat("p", 128))
	ctrl, _ := newProxyTBucket(t,
		map[string][]byte{
			"covers/spoof-html.png": []byte("<html><script>alert(1)</script></html>"),
			"covers/spoof-svg.png":  []byte(`<svg xmlns="http://www.w3.org/2000/svg" onload="alert(1)"></svg>`),
			"classic/panel-1.png":   validPNG,
			"proofs/receipt.png":    validPNG,
		},
		map[string]string{
			"covers/spoof-html.png": "image/png",
			"covers/spoof-svg.png":  "image/png",
			"classic/panel-1.png":   "image/png",
			"proofs/receipt.png":    "image/png",
		})

	for _, spoof := range []string{"/images/covers/spoof-html.png", "/images/covers/spoof-svg.png"} {
		w := doGet(ctrl, spoof, nil)
		if got := w.Header().Get("Content-Type"); got != "application/octet-stream" {
			t.Errorf("%s: Content-Type = %q, want application/octet-stream", spoof, got)
		}
		if disp := w.Header().Get("Content-Disposition"); !strings.HasPrefix(disp, "attachment") {
			t.Errorf("%s: Content-Disposition = %q, want attachment", spoof, disp)
		}
		if csp := w.Header().Get("Content-Security-Policy"); !strings.Contains(csp, "default-src 'none'") {
			t.Errorf("%s: missing strict CSP sandbox header, got %q", spoof, csp)
		}
	}

	okResp := doGet(ctrl, "/images/classic/panel-1.png", nil)
	if okResp.Code != http.StatusOK {
		t.Fatalf("classic/panel-1.png status = %d, want 200", okResp.Code)
	}
	if csp := okResp.Header().Get("Content-Security-Policy"); !strings.Contains(csp, "default-src 'none'") {
		t.Errorf("classic image missing strict CSP sandbox header, got %q", csp)
	}

	proofResp := doGet(ctrl, "/images/proofs/receipt.png", nil)
	if proofResp.Code != http.StatusNotFound {
		t.Errorf("proofs prefix must remain blocked (404), got %d", proofResp.Code)
	}
}
