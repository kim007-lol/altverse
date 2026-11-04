package media

import (
	"bytes"
	"path/filepath"
	"strings"

	"github.com/gabriel-vasile/mimetype"
)

// Format describes one accepted container: the canonical MIME stored in R2, the
// sniffed labels that map to it, and the file extension we write into the key.
type Format struct {
	MIME     string
	Kind     Kind
	Ext      string
	Passthru bool // bytes are stored as-is; no decoder/encoder available (or animation must survive)
}

// formats is the allowlist. Anything not here is refused, which is what stops a
// client from uploading HTML/SVG and having it served from the public bucket.
var formats = []Format{
	{MIME: "image/jpeg", Kind: KindImage, Ext: ".jpg"},
	{MIME: "image/png", Kind: KindImage, Ext: ".png"},
	{MIME: "image/webp", Kind: KindImage, Ext: ".webp"},
	{MIME: "image/gif", Kind: KindImage, Ext: ".gif", Passthru: true},
	{MIME: "image/apng", Kind: KindImage, Ext: ".png", Passthru: true},
	{MIME: "image/avif", Kind: KindImage, Ext: ".avif", Passthru: true},
	{MIME: "audio/mpeg", Kind: KindAudio, Ext: ".mp3"},
	{MIME: "audio/mp4", Kind: KindAudio, Ext: ".m4a"},
	{MIME: "audio/aac", Kind: KindAudio, Ext: ".aac"},
	{MIME: "audio/ogg", Kind: KindAudio, Ext: ".ogg"},
	{MIME: "audio/wav", Kind: KindAudio, Ext: ".wav"},
	{MIME: "application/pdf", Kind: KindDocument, Ext: ".pdf", Passthru: true},
	{MIME: "application/json", Kind: KindDocument, Ext: ".json", Passthru: true},
	{MIME: "text/plain", Kind: KindDocument, Ext: ".txt", Passthru: true},
	{MIME: "text/csv", Kind: KindDocument, Ext: ".csv", Passthru: true},
	{MIME: "application/vnd.openxmlformats-officedocument.wordprocessingml.document", Kind: KindDocument, Ext: ".docx", Passthru: true},
	{MIME: "application/msword", Kind: KindDocument, Ext: ".doc", Passthru: true},
}

// sniffLabels maps MIME-type labels reported by mimetype (and a few aliases seen
// in the wild) onto our canonical MIME.
var sniffLabels = map[string]string{
	"image/jpeg":  "image/jpeg",
	"image/jpg":   "image/jpeg",
	"image/png":   "image/png",
	"image/apng":  "image/apng",
	"image/webp":  "image/webp",
	"image/gif":   "image/gif",
	"image/avif":  "image/avif",
	"image/heif":  "image/avif", // same ISO-BMFF container family; treated as passthrough
	"audio/mpeg":  "audio/mpeg",
	"audio/mp3":   "audio/mpeg",
	"audio/mp4":   "audio/mp4",
	"audio/m4a":   "audio/mp4",
	"audio/aac":   "audio/aac",
	"audio/ogg":   "audio/ogg",
	"audio/opus":  "audio/ogg",
	"audio/wav":   "audio/wav",
	"audio/x-wav": "audio/wav",
	"application/pdf":  "application/pdf",
	"application/json": "application/json",
	"text/plain":       "text/plain",
	"text/csv":         "text/csv",
	"application/vnd.openxmlformats-officedocument.wordprocessingml.document": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
	"application/msword": "application/msword",
}

func lookupFormat(canonical string) (Format, bool) {
	for _, f := range formats {
		if f.MIME == canonical {
			return f, true
		}
	}
	return Format{}, false
}

// Detect classifies the real bytes, not the client's claim. `declared` is the
// content type the client sent (may be empty or "application/octet-stream") and
// `filename` its suggested name. The sniffed kind wins whenever the two
// disagree, because the object is later served straight from the bucket.
func Detect(filename, declared string, data []byte) (Format, error) {
	if len(data) == 0 {
		return Format{}, ErrCorrupt
	}
	sniffed := strings.ToLower(strings.TrimSpace(mimetype.Detect(data).String()))
	canonical, ok := sniffLabels[sniffed]
	if !ok {
		// RIFF containers first (mimetype only labels the common VP8/VP8L WebP
		// variants), then ISO-BMFF, where audio (`.m4a`) and video (`.mp4`)
		// share one box layout and only the brand or extension can tell them
		// apart.
		if canonical = sniffRIFF(data); canonical == "" {
			if canonical = sniffISOBMFF(filename, data); canonical == "" {
				return Format{}, ErrUnsupported
			}
		}
	}
	format, ok := lookupFormat(canonical)
	if !ok {
		return Format{}, ErrUnsupported
	}

	// If the client declared a different *kind*, refuse: a page that sniffs as
	// audio (or vice versa) means something is off upstream.
	if d := strings.ToLower(strings.TrimSpace(strings.Split(declared, ";")[0])); d != "" && d != "application/octet-stream" {
		if mapped, known := sniffLabels[d]; known && kindOf(mapped) != format.Kind {
			return Format{}, ErrUnsupported
		}
	}
	return format, nil
}

// sniffISOBMFF separates M4A audio from MP4 video, which mimetype both report as
// "video/mp4" because they share the ftyp box.
func sniffISOBMFF(filename string, data []byte) string {
	if len(data) < 12 || !bytes.Equal(data[4:8], []byte("ftyp")) {
		return ""
	}
	brand := strings.ToLower(string(data[8:11]))
	switch brand {
	case "m4a", "m4b", "m4p":
		return "audio/mp4"
	}
	switch strings.ToLower(filepath.Ext(filename)) {
	case ".m4a", ".m4b", ".m4p":
		return "audio/mp4"
	}
	return ""
}

func kindOf(canonical string) Kind {
	if f, ok := lookupFormat(canonical); ok {
		return f.Kind
	}
	return KindUnknown
}

// ExtensionFor maps a canonical MIME back to the file extension used in the
// object key, so a PNG that was converted to JPEG is not served from a .png
// name (some clients and CDNs sniff by extension).
func ExtensionFor(mime string) string {
	if f, ok := lookupFormat(mime); ok {
		return f.Ext
	}
	return ".bin"
}

// sniffRIFF handles RIFF payloads that mimetype labels too generically.
func sniffRIFF(data []byte) string {
	if len(data) < 12 || !bytes.Equal(data[0:4], []byte("RIFF")) {
		return ""
	}
	switch tag := string(data[8:12]); tag {
	case "WEBP":
		return "image/webp"
	case "AVIF", "AVIS":
		return "image/avif"
	case "WAVE":
		return "audio/wav"
	}
	return ""
}

// IsAnimatedWebP reports whether a WebP payload carries animation (ANMF).
// The decoder in golang.org/x/image/webp only renders the first frame, so
// animated files are passed through untouched instead of flattened.
func IsAnimatedWebP(data []byte) bool {
	return bytes.Contains(data[12:min(len(data), 4096)], []byte("ANMF"))
}
