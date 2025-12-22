package helper

import (
	"errors"
	"fmt"
	"io"
	"mime/multipart"
	"net/http"

	"aureader/backend/pkg/l10n"
	"aureader/backend/pkg/media"

	"github.com/gin-gonic/gin"
)

// Upload limits and extraction.
//
// Two different ceilings exist on purpose:
//   - the *stored* cap (platformsettings max_image_mb / max_audio_mb) is what
//     ends up in R2 after pkg/media has done its work;
//   - the *ingest* cap (stored cap × media.IngestFactor) guards the request body
//     so the server can accept a heavy 20 MB PNG page, compress it, and still
//     not be open-ended about memory.
var (
	// ErrNoFile: the expected multipart field is missing or empty.
	ErrNoFile = errors.New("file tidak ditemukan")
	// ErrFileTooLarge: the body exceeded the ingest cap.
	ErrFileTooLarge = errors.New("file melebihi batas unggah")
)

// MultipartOverheadLimit bounds framing and text fields separately from file bytes.
const MultipartOverheadLimit int64 = 64 << 10

// UploadFile is one validated multipart part.
type UploadFile struct {
	Filename   string
	Declared   string // content type the client sent, advisory only
	Bytes      []byte
	HeaderSize int64 // size the client claimed in the multipart header
}

// Empty true when nothing was read.
func (u *UploadFile) Empty() bool { return u == nil || len(u.Bytes) == 0 }

// ReadUpload parses the request body under MaxBytesReader and returns the named
// part. gin's default multipart memory threshold spills large files to disk, so
// a 20 MB page does not sit in RAM twice.
func ReadUpload(c *gin.Context, field string, ingestLimit int64) (*UploadFile, error) {
	if c.Request == nil {
		return nil, ErrNoFile
	}
	if ingestLimit > 0 {
		bodyLimit := ingestLimit + MultipartOverheadLimit
		if c.Request.ContentLength > bodyLimit {
			return nil, ErrFileTooLarge
		}
		c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, bodyLimit)
	}
	if err := c.Request.ParseMultipartForm(8 << 20); err != nil {
		var maxErr *http.MaxBytesError
		if errors.As(err, &maxErr) {
			return nil, ErrFileTooLarge
		}
		return nil, ErrNoFile
	}
	fh, err := c.FormFile(field)
	if err != nil || fh == nil {
		return nil, ErrNoFile
	}
	if ingestLimit > 0 && fh.Size > ingestLimit {
		return nil, ErrFileTooLarge
	}

	f, err := fh.Open()
	if err != nil {
		return nil, ErrNoFile
	}
	defer f.Close()

	data, err := readCapped(f, ingestLimit)
	if err != nil {
		return nil, err
	}
	return &UploadFile{
		Filename:   fh.Filename,
		Declared:   fh.Header.Get("Content-Type"),
		Bytes:      data,
		HeaderSize: fh.Size,
	}, nil
}

// ReadPart reads one already-parsed multipart file under the ingest cap. Endpoint
// yang menerima form besar (buat seri, update profil) memakai ini karena file
// hanya salah satu field, bukan seluruh body.
func ReadPart(fh *multipart.FileHeader, ingestLimit int64) ([]byte, error) {
	if fh == nil {
		return nil, ErrNoFile
	}
	if ingestLimit > 0 && fh.Size > ingestLimit {
		return nil, ErrFileTooLarge
	}
	f, err := fh.Open()
	if err != nil {
		return nil, ErrNoFile
	}
	defer f.Close()
	return readCapped(f, ingestLimit)
}

// readCapped is the single byte-count guard shared by both upload paths. It
// reads limit+1 so a part that reports a small header size but streams more is
// rejected instead of silently truncated - a truncated image would still decode
// and reach R2 as a broken page.
func readCapped(r io.Reader, ingestLimit int64) ([]byte, error) {
	var reader io.Reader = r
	if ingestLimit > 0 {
		reader = io.LimitReader(r, ingestLimit+1)
	}
	data, err := io.ReadAll(reader)
	if err != nil {
		return nil, ErrNoFile
	}
	if len(data) == 0 {
		return nil, ErrNoFile
	}
	if ingestLimit > 0 && int64(len(data)) > ingestLimit {
		return nil, ErrFileTooLarge
	}
	return data, nil
}

// IsRejectedUpload menandai gagal yang merupakan tanggung jawab pengunggah
// (format, ukuran, durasi) sehingga layak dibalas 422 dengan copy yang bisa
// ditindaklanjuti, bukan 500.
func IsRejectedUpload(err error) bool {
	return errors.Is(err, media.ErrUnsupported) ||
		errors.Is(err, media.ErrTooLarge) ||
		errors.Is(err, media.ErrTooLong) ||
		errors.Is(err, media.ErrTooManyPixels) ||
		errors.Is(err, media.ErrCorrupt) ||
		errors.Is(err, ErrFileTooLarge) ||
		errors.Is(err, ErrNoFile)
}

// MediaErrorMessage translates a pkg/media failure into copy an author can act
// on. The limits quoted here are the live admin values, so the message can never
// drift from what the server actually enforces.
func MediaErrorMessage(err error, p media.Policy) string {
	switch {
	case errors.Is(err, media.ErrIngestTooLarge), errors.Is(err, ErrFileTooLarge):
		return fmt.Sprintf(
			"File terlalu besar untuk diunggah: gambar maks %s, musik maks %s sebelum kompresi.",
			FormatBytes(p.IngestLimit(media.KindImage)), FormatBytes(p.IngestLimit(media.KindAudio)))
	case errors.Is(err, media.ErrTooLarge):
		return fmt.Sprintf(
			"Ukuran file melebihi batas: gambar maksimal %s, musik maksimal %s setelah kompresi.",
			FormatBytes(p.LimitFor(media.KindImage)), FormatBytes(p.LimitFor(media.KindAudio)))
	case errors.Is(err, media.ErrTooManyPixels):
		return "Resolusi gambar terlalu tinggi. Maksimal 40 megapiksel per file."
	case errors.Is(err, media.ErrTooLong):
		return fmt.Sprintf("Durasi musik terlalu panjang. Maksimal %d detik per file.", p.MaxAudioSeconds)
	case errors.Is(err, media.ErrUnsupported):
		return "Format file tidak didukung. Pakai JPG, PNG, WebP, GIF, AVIF untuk gambar, atau MP3, M4A, AAC, OGG, WAV untuk musik."
	case errors.Is(err, media.ErrCorrupt):
		return "File rusak atau tidak bisa dibaca. Coba ekspor ulang lalu unggah lagi."
	case errors.Is(err, ErrNoFile):
		return "File belum terpasang. Pilih gambar atau musik dulu ya."
	default:
		return "File gagal diproses. Coba lagi sebentar ya."
	}
}

// FormatBytes renders a byte count the way the author UI shows it.
func FormatBytes(b int64) string {
	switch {
	case b >= 1<<20 && b%(1<<20) == 0:
		return fmt.Sprintf("%d MB", b/(1<<20))
	case b >= 1<<20:
		return fmt.Sprintf("%.1f MB", float64(b)/(1<<20))
	case b >= 1<<10:
		return fmt.Sprintf("%d KB", b/(1<<10))
	default:
		return fmt.Sprintf("%d B", b)
	}
}

// RejectUpload menjawab 422 dengan copy Indonesia yang sama di `message` dan
// `errors.file`. helper.UnprocessableEntity tidak dipakai di sini karena
// normalizeErrors() akan meratakan map[string]string jadi "map[file:...]" -
// string Go yang bocor ke UI penulis.
func RejectUpload(c *gin.Context, err error, p media.Policy) {
	msg := l10n.TranslateMessage(RequestLocale(c), MediaErrorMessage(err, p))
	c.JSON(http.StatusUnprocessableEntity, Response{
		Success: false,
		Message: msg,
		Errors:  map[string][]string{"file": {msg}},
	})
}
