package author

import (
	"bytes"
	"encoding/json"
	"go/ast"
	"go/parser"
	"go/token"
	"io"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"testing"

	"aureader/backend/helper"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"

	"github.com/gin-gonic/gin"
)

// Regresi E-05: gambar ~16 MB harus diterima di lapis ingest (batas 32 MB pada
// default), bukan ditolak di plafon simpan 8 MB. Payload sengaja bukan gambar
// sungguhan: setelah lolos ingest ia ditolak karena format, bukan karena
// ukuran. Itu membuktikan body 16 MB dibaca penuh tanpa transcode atau tulisan
// R2 sungguhan (Detect gagal sebelum Put).
func TestUploadMediaAccepts16MBImageAtIngest(t *testing.T) {
	gin.SetMode(gin.TestMode)
	storage, err := r2.New(r2.Config{
		Endpoint:  "http://127.0.0.1:0",
		AccessKey: "test",
		SecretKey: "test",
		Bucket:    "test",
	})
	if err != nil {
		t.Fatalf("r2.New: %v", err)
	}
	h := NewUploadController(storage, nil)

	payload := bytes.Repeat([]byte{0x01}, 16<<20)
	body := &bytes.Buffer{}
	w := multipart.NewWriter(body)
	part, err := w.CreateFormFile("file", "page-01.png")
	if err != nil {
		t.Fatalf("CreateFormFile: %v", err)
	}
	if _, err := part.Write(payload); err != nil {
		t.Fatalf("write part: %v", err)
	}
	if err := w.WriteField("kind", "page"); err != nil {
		t.Fatalf("WriteField: %v", err)
	}
	if err := w.Close(); err != nil {
		t.Fatalf("close writer: %v", err)
	}

	req := httptest.NewRequest(http.MethodPost, "/api/v1/author/uploads/media", body)
	req.Header.Set("Content-Type", w.FormDataContentType())
	rec := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(rec)
	c.Request = req

	h.UploadMedia(c)

	if rec.Code != http.StatusUnprocessableEntity {
		t.Fatalf("status = %d, want 422 (penolakan format, bukan ukuran)", rec.Code)
	}
	var envelope struct {
		Message string `json:"message"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &envelope); err != nil {
		t.Fatalf("response bukan JSON valid: %v", err)
	}
	if strings.Contains(envelope.Message, "terlalu besar untuk diunggah") {
		t.Fatalf("gambar 16 MB ditolak di ingest padahal batasnya 32 MB: %q", envelope.Message)
	}
	if !strings.Contains(envelope.Message, "Format file tidak didukung") {
		t.Fatalf("pesan = %q, want penolakan format setelah lolos ingest", envelope.Message)
	}
}

// uploadZeroReader streams fixtures without allocating another body-sized buffer.
type uploadZeroReader struct{}

func (uploadZeroReader) Read(p []byte) (int, error) {
	clear(p)
	return len(p), nil
}

type uploadCountingReader struct {
	io.Reader
	n int64
}

func (r *uploadCountingReader) Read(p []byte) (int, error) {
	n, err := r.Reader.Read(p)
	r.n += int64(n)
	return n, err
}

// Only rejection paths are exercised: a zero-value R2 client has no transport,
// credentials or connection. Unexpected storage access fails locally, never on R2.
func rejectedUpload(t *testing.T, size int64, signature []byte, kind string, contentLength int64) (*httptest.ResponseRecorder, int64) {
	t.Helper()
	gin.SetMode(gin.TestMode)
	var framing bytes.Buffer
	w := multipart.NewWriter(&framing)
	if _, err := w.CreateFormFile("file", "fixture.bin"); err != nil {
		t.Fatal(err)
	}
	prefix := append([]byte(nil), framing.Bytes()...)
	framing.Reset()
	if kind != "" {
		if err := w.WriteField("kind", kind); err != nil {
			t.Fatal(err)
		}
	}
	if err := w.Close(); err != nil {
		t.Fatal(err)
	}
	counter := &uploadCountingReader{Reader: io.MultiReader(
		bytes.NewReader(prefix), bytes.NewReader(signature),
		io.LimitReader(uploadZeroReader{}, size-int64(len(signature))),
		bytes.NewReader(framing.Bytes()),
	)}
	req := httptest.NewRequest(http.MethodPost, "/author/uploads/media", counter)
	req.ContentLength = contentLength
	req.Header.Set("Content-Type", w.FormDataContentType())
	t.Cleanup(func() {
		if req.MultipartForm != nil {
			if err := req.MultipartForm.RemoveAll(); err != nil {
				t.Error(err)
			}
		}
	})
	rec := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(rec)
	c.Request = req
	NewUploadController(&r2.Client{}, nil).UploadMedia(c)
	return rec, counter.n
}

func TestUploadMediaBoundsParsingBeforeKind(t *testing.T) {
	p := platformsettings.Current().Media()
	limit := max(p.IngestLimit(media.KindImage), p.IngestLimit(media.KindAudio)) + helper.MultipartOverheadLimit
	for _, length := range []int64{-1, 1, limit + (64 << 10)} {
		t.Run(strconv.FormatInt(length, 10), func(t *testing.T) {
			// Put kind after the oversized file, as real clients may do. PostForm
			// must not consume this body before ReadUpload installs the limit.
			rec, read := rejectedUpload(t, limit+(64<<10), nil, "invalid", length)
			if read > limit+1 {
				t.Errorf("parser consumed %d bytes before enforcing cap %d", read, limit)
			}
			if length > limit && read != 0 {
				t.Errorf("known oversized body consumed %d bytes, want zero", read)
			}
			if rec.Code != 422 || !strings.Contains(rec.Body.String(), "terlalu besar untuk diunggah") {
				t.Errorf("want ingest rejection, got %d: %s", rec.Code, rec.Body.String())
			}
		})
	}
}

func TestUploadMediaLegacyAudioKeeps48MiBIngestAllowance(t *testing.T) {
	p := platformsettings.Current().Media()
	if p.IngestLimit(media.KindAudio) != 48<<20 {
		t.Fatal("expected default 48 MiB audio ingest policy")
	}
	// Sniffable WAV; rejection at the existing stored cap is deterministic and
	// happens before ffmpeg or R2. This tests ingest, not successful transcoding.
	for _, kind := range []string{"", "page", "audio"} {
		t.Run("kind="+kind, func(t *testing.T) {
			rec, _ := rejectedUpload(t, (48<<20)-1024, []byte("RIFF\x00\x00\x00\x00WAVEfmt "), kind, -1)
			if rec.Code != 422 || !strings.Contains(rec.Body.String(), "setelah kompresi") {
				t.Fatalf("audio must reach processing, not image ingest cap: %d %s", rec.Code, rec.Body.String())
			}
		})
	}
}

func TestUploadMediaImageLabeledAudioUsesImageIngestCap(t *testing.T) {
	// A PNG signature with an invalid image body: size must be rejected before
	// decoding, even when the client requests the larger audio allowance.
	rec, _ := rejectedUpload(t, (32<<20)+1, []byte("\x89PNG\r\n\x1a\n"), "audio", -1)
	if rec.Code != 422 || !strings.Contains(rec.Body.String(), "sebelum kompresi") {
		t.Fatalf("want actual-image size rejection before decode, got %d %s", rec.Code, rec.Body.String())
	}
}

func TestUploadMediaKindValidationContract(t *testing.T) {
	for _, kind := range []string{"cover", "page", "music", "avatar", "banner", "wallpaper", "icon", "audio", "image", " audio ", "", "invalid"} {
		t.Run("kind="+kind, func(t *testing.T) {
			rec, _ := rejectedUpload(t, 1024, nil, kind, -1)
			if rec.Code != 422 {
				t.Fatalf("status = %d, want 422", rec.Code)
			}
			var response struct {
				Errors map[string][]string `json:"errors"`
			}
			if err := json.Unmarshal(rec.Body.Bytes(), &response); err != nil {
				t.Fatal(err)
			}
			field := "file"
			if kind == "invalid" {
				field = "kind"
			}
			if len(response.Errors[field]) == 0 {
				t.Fatalf("want errors.%s, got %s", field, rec.Body.String())
			}
		})
	}
}

// Static regression guard deliberately avoids executing any page DB deletion.
// Page ownership does not imply ownership of its attached object; detaching must
// not access storage (including through an alias passed to a cleanup helper).
func TestDeletePageDoesNotAccessObjectStorage(t *testing.T) {
	_, current, _, ok := runtime.Caller(0)
	if !ok {
		t.Fatal("cannot locate controller source")
	}
	file, err := parser.ParseFile(token.NewFileSet(), filepath.Join(filepath.Dir(current), "upload_controller.go"), nil, 0)
	if err != nil {
		t.Fatal(err)
	}
	for _, decl := range file.Decls {
		fn, ok := decl.(*ast.FuncDecl)
		if !ok || fn.Name.Name != "DeletePage" || fn.Recv == nil {
			continue
		}
		ast.Inspect(fn.Body, func(n ast.Node) bool {
			if sel, ok := n.(*ast.SelectorExpr); ok && sel.Sel.Name == "storage" {
				t.Error("DeletePage must only detach metadata; object cleanup requires explicit ownership-aware maintenance")
			}
			return true
		})
		return
	}
	t.Fatal("DeletePage method not found")
}

func TestLegacyPageMutationsUseNativePanelWriters(t *testing.T) {
	_, current, _, _ := runtime.Caller(0)
	file, err := parser.ParseFile(token.NewFileSet(), filepath.Join(filepath.Dir(current), "upload_controller.go"), nil, 0)
	if err != nil {
		t.Fatal(err)
	}
	for _, decl := range file.Decls {
		fn, ok := decl.(*ast.FuncDecl)
		if !ok || (fn.Name.Name != "DeletePage" && fn.Name.Name != "ReorderPages") {
			continue
		}
		native := false
		ast.Inspect(fn.Body, func(n ast.Node) bool {
			if sel, ok := n.(*ast.SelectorExpr); ok {
				if sel.Sel.Name == "Transaction" {
					t.Errorf("%s maintains an independent page-first transaction", fn.Name.Name)
				}
				if sel.Sel.Name == "DeletePanel" || sel.Sel.Name == "ReorderPanels" {
					native = true
				}
			}
			return true
		})
		if !native {
			t.Errorf("%s bypasses native parent-first panel writer", fn.Name.Name)
		}
	}
}

// Payload GET limits harus selaras dengan policy yang ditegakkan server:
// byte ingest = stored cap x IngestFactor, field byte terisi (bukan null),
// dan field mb mengikuti platformsettings.
func TestLimitsPayloadMatchesPolicy(t *testing.T) {
	s := platformsettings.Current()
	p := s.Media()
	payload := limitsPayload()

	wantBytes := map[string]int64{
		"max_image_bytes":    p.MaxImageBytes,
		"max_audio_bytes":    p.MaxAudioBytes,
		"ingest_image_bytes": p.IngestLimit(media.KindImage),
		"ingest_audio_bytes": p.IngestLimit(media.KindAudio),
	}
	for key, want := range wantBytes {
		got, ok := payload[key].(int64)
		if !ok {
			t.Fatalf("%s = %v (%T), harus int64 terisi", key, payload[key], payload[key])
		}
		if got != want {
			t.Errorf("%s = %d, want %d", key, got, want)
		}
	}
	if payload["max_image_mb"] != s.MaxImageMB || payload["max_audio_mb"] != s.MaxAudioMB {
		t.Errorf("field mb tidak mengikuti platformsettings: %v / %v", payload["max_image_mb"], payload["max_audio_mb"])
	}
	if p.IngestLimit(media.KindImage) != p.MaxImageBytes*media.IngestFactor ||
		p.IngestLimit(media.KindAudio) != p.MaxAudioBytes*media.IngestFactor {
		t.Error("ingest limit harus stored cap x IngestFactor")
	}

	// Bentuk JSON yang dilihat klien: angka byte tetap angka, bukan null.
	raw, err := json.Marshal(payload)
	if err != nil {
		t.Fatalf("marshal payload: %v", err)
	}
	var decoded map[string]any
	if err := json.Unmarshal(raw, &decoded); err != nil {
		t.Fatalf("unmarshal payload: %v", err)
	}
	for key, want := range wantBytes {
		got, ok := decoded[key].(float64)
		if !ok {
			t.Fatalf("%s hilang/null di JSON: %v", key, decoded[key])
		}
		if int64(got) != want {
			t.Errorf("%s di JSON = %v, want %d", key, got, want)
		}
	}
}
