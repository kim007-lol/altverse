package helper

import (
	"bytes"
	"encoding/json"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"aureader/backend/pkg/media"

	"github.com/gin-gonic/gin"
)

func init() { gin.SetMode(gin.TestMode) }

// multipartRequest builds a real multipart body so the parser, the
// MaxBytesReader wrapper and the per-part guard are all exercised the same way
// they are in production.
func multipartRequest(t *testing.T, field string, content []byte, extra map[string]string) *gin.Context {
	t.Helper()
	body := &bytes.Buffer{}
	w := multipart.NewWriter(body)
	if field != "" {
		part, err := w.CreateFormFile(field, "page-01.png")
		if err != nil {
			t.Fatalf("CreateFormFile: %v", err)
		}
		if _, err := part.Write(content); err != nil {
			t.Fatalf("write part: %v", err)
		}
	}
	for k, v := range extra {
		if err := w.WriteField(k, v); err != nil {
			t.Fatalf("WriteField: %v", err)
		}
	}
	if err := w.Close(); err != nil {
		t.Fatalf("close writer: %v", err)
	}

	req := httptest.NewRequest(http.MethodPost, "/author/uploads/media", body)
	req.Header.Set("Content-Type", w.FormDataContentType())

	c, _ := gin.CreateTestContext(httptest.NewRecorder())
	c.Request = req
	return c
}

func TestReadUploadReturnsThePart(t *testing.T) {
	payload := bytes.Repeat([]byte("png-bytes"), 500)
	c := multipartRequest(t, "file", payload, nil)

	file, err := ReadUpload(c, "file", 8<<20)
	if err != nil {
		t.Fatalf("ReadUpload error: %v", err)
	}
	if file.Filename != "page-01.png" {
		t.Errorf("filename = %q, want page-01.png", file.Filename)
	}
	if int64(len(file.Bytes)) != int64(len(payload)) {
		t.Errorf("byte count = %d, want %d", len(file.Bytes), len(payload))
	}
	if file.Empty() {
		t.Error("file dianggap kosong padahal berisi")
	}
}

func TestReadUploadMissingFieldIsErrNoFile(t *testing.T) {
	c := multipartRequest(t, "", nil, map[string]string{"title": "x"})

	if _, err := ReadUpload(c, "file", 8<<20); err != ErrNoFile {
		t.Fatalf("err = %v, want ErrNoFile", err)
	}
}

// Batas ingest harus memotong sebelum body di-buffer, dan pesannya harus
// menyebut angka server, bukan asumsi klien.
func TestReadUploadRejectsBodyOverIngestCap(t *testing.T) {
	big := bytes.Repeat([]byte{0x01}, 200_000)
	c := multipartRequest(t, "file", big, nil)

	if _, err := ReadUpload(c, "file", 64<<10); err != ErrFileTooLarge {
		t.Fatalf("err = %v, want ErrFileTooLarge", err)
	}
}

// Part yang mengklaim ukuran kecil tapi streaming lebih panjang harus tetap
// tertangkap, bukan terpotong diam-diam jadi gambar rusak.
func TestReadCappedCatchesLyingPartSize(t *testing.T) {
	const limit = 1024
	data := bytes.Repeat([]byte("a"), limit*3)

	_, err := readCapped(bytes.NewReader(data), limit)
	if err != ErrFileTooLarge {
		t.Fatalf("err = %v, want ErrFileTooLarge", err)
	}
}

func TestRejectUploadGivesActionableIndonesianCopy(t *testing.T) {
	p := media.DefaultPolicy()
	recorder := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(recorder)

	RejectUpload(c, media.ErrTooLarge, p)

	if recorder.Code != 422 {
		t.Fatalf("status = %d, want 422", recorder.Code)
	}

	var envelope struct {
		Success bool                `json:"success"`
		Message string              `json:"message"`
		Errors  map[string][]string `json:"errors"`
	}
	if err := json.Unmarshal(recorder.Body.Bytes(), &envelope); err != nil {
		t.Fatalf("response bukan JSON valid: %v", err)
	}
	if !strings.Contains(envelope.Message, "gambar maksimal") {
		t.Errorf("message = %q, harus menyebut batas gambar", envelope.Message)
	}
	if got := envelope.Errors["file"]; len(got) != 1 || got[0] != envelope.Message {
		t.Errorf("errors.file = %v, harus memuat copy yang sama dengan message", got)
	}
	if strings.Contains(recorder.Body.String(), "map[") {
		t.Errorf("bocor sintaks Go ke UI: %s", recorder.Body.String())
	}
}

func TestMediaErrorMessageQuotesLiveAdminLimits(t *testing.T) {
	p := media.DefaultPolicy()
	p.MaxImageBytes = 3 << 20
	p.MaxAudioBytes = 20 << 20

	msg := MediaErrorMessage(media.ErrTooLarge, p)
	for _, want := range []string{"3 MB", "20 MB"} {
		if !strings.Contains(msg, want) {
			t.Errorf("pesan %q tidak memuat batas %s", msg, want)
		}
	}

	if msg := MediaErrorMessage(media.ErrTooLong, p); !strings.Contains(msg, "600 detik") {
		t.Errorf("pesan durasi = %q, harus memuat batas detik aktif", msg)
	}
}
