// Package media is the single place that decides what happens to an uploaded
// file before it reaches Cloudflare R2. Every asset path (episode pages, music,
// covers, avatars) funnels through Detect + Process so an oversized or
// uncompressed file can never be stored, whatever client produced it.
//
// The guiding rule is "smaller, never worse": a file that already fits the
// policy is passed through untouched, re-encoding only ever happens when it
// actually buys bytes, and the encoder refuses any output that is larger than
// its input. That is what keeps comic pages from turning soft ("burik").
package media

import (
	"errors"
)

// Kind is the coarse category of an upload. It drives which limits apply and
// which processor runs.
type Kind string

const (
	KindUnknown  Kind = ""
	KindImage    Kind = "image"
	KindAudio    Kind = "audio"
	KindDocument Kind = "document"
)

// Errors returned by Process. Controllers map them to user-facing messages.
var (
	// ErrTooLarge: the decoded/original file exceeds the configured cap.
	ErrTooLarge = errors.New("file terlalu besar")
	// ErrUnsupported: format cannot be accepted (not an allowed image/audio type).
	ErrUnsupported = errors.New("format file tidak didukung")
	// ErrCorrupt: the bytes claim a supported format but cannot be decoded.
	ErrCorrupt = errors.New("file rusak atau tidak lengkap")
	// ErrTooLong: audio duration exceeds the configured cap.
	ErrTooLong = errors.New("durasi audio terlalu panjang")
)

// Policy carries the runtime-tunable media rules. Values come from
// platformsettings so an admin can change limits without a deploy.
type Policy struct {
	// MaxImageBytes / MaxAudioBytes are hard caps per upload, enforced before
	// and after processing.
	MaxImageBytes int64
	MaxAudioBytes int64

	// MaxEdge is the longest side (px) a stored image may have. Bigger inputs
	// are downscaled once with a high-quality filter; smaller inputs are never
	// touched, so nothing is upscaled or re-resampled for no reason.
	MaxEdge int

	// JPEGQuality used when a page is re-encoded as JPEG (1-100).
	JPEGQuality int

	// PassThroughUnderBytes: files below this size are stored as-is. Re-encoding
	// an already-small image only loses quality, so it is skipped.
	PassThroughUnderBytes int64

	// MaxAudioSeconds rejects absurdly long tracks before transcoding.
	MaxAudioSeconds int
	// AudioBitrateKbps is the target MP3 bitrate when transcoding helps.
	AudioBitrateKbps int

	// CompressEnabled false disables re-encoding entirely (limits still apply).
	CompressEnabled bool
}

// DefaultPolicy mirrors platformsettings.Defaults so a binary started without a
// settings row still behaves sanely.
func DefaultPolicy() Policy {
	return Policy{
		MaxImageBytes:         8 << 20,
		MaxAudioBytes:         12 << 20,
		MaxEdge:               2048,
		JPEGQuality:           88,
		PassThroughUnderBytes: 500 << 10,
		MaxAudioSeconds:       600,
		AudioBitrateKbps:      128,
		CompressEnabled:       true,
	}
}

// ClassicSlidePolicy returns the 1080px-width slide compression caps (up to
// 1080x1920 for 9:16 stories) used by the unified AU Classic studio and reader.
func ClassicSlidePolicy() Policy {
	return Policy{
		MaxImageBytes:         2 << 20,
		MaxAudioBytes:         12 << 20,
		MaxEdge:               1920,
		JPEGQuality:           85,
		PassThroughUnderBytes: 500 << 10,
		MaxAudioSeconds:       600,
		AudioBitrateKbps:      128,
		CompressEnabled:       true,
	}
}

// LimitFor returns the byte cap for a kind.
func (p Policy) LimitFor(k Kind) int64 {
	switch k {
	case KindAudio:
		return p.MaxAudioBytes
	case KindDocument:
		return p.MaxImageBytes
	default:
		return p.MaxImageBytes
	}
}

// normalized repairs partial policies (e.g. a legacy settings document) field
// by field instead of falling back wholesale.
func (p Policy) normalized() Policy {
	d := DefaultPolicy()
	if p.MaxImageBytes <= 0 {
		p.MaxImageBytes = d.MaxImageBytes
	}
	if p.MaxAudioBytes <= 0 {
		p.MaxAudioBytes = d.MaxAudioBytes
	}
	if p.MaxEdge <= 0 {
		p.MaxEdge = d.MaxEdge
	}
	if p.JPEGQuality <= 0 || p.JPEGQuality > 100 {
		p.JPEGQuality = d.JPEGQuality
	}
	if p.PassThroughUnderBytes <= 0 {
		p.PassThroughUnderBytes = d.PassThroughUnderBytes
	}
	if p.MaxAudioSeconds <= 0 {
		p.MaxAudioSeconds = d.MaxAudioSeconds
	}
	if p.AudioBitrateKbps <= 0 {
		p.AudioBitrateKbps = d.AudioBitrateKbps
	}
	return p
}

// Report describes what Process actually did, so the API can tell the author
// "5.2 MB jadi 780 KB" instead of failing silently.
type Report struct {
	Kind         Kind    `json:"kind"`
	MIME         string  `json:"mime"`
	OriginalByte int64   `json:"original_bytes"`
	StoredByte   int64   `json:"stored_bytes"`
	Width        int     `json:"width,omitempty"`
	Height       int     `json:"height,omitempty"`
	DurationSecs float64 `json:"duration_seconds,omitempty"`
	Encoder      string  `json:"encoder"`
	Note         string  `json:"note,omitempty"`
}

// SavingsPercent is the integer percentage of bytes saved (0 when nothing was
// saved). Used for the author-facing summary string.
func (r Report) SavingsPercent() int {
	if r.OriginalByte <= 0 || r.StoredByte >= r.OriginalByte {
		return 0
	}
	return int((float64(r.OriginalByte-r.StoredByte) / float64(r.OriginalByte)) * 100)
}
