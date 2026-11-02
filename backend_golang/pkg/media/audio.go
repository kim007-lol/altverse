package media

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"log"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"
)

// audioToolchain caches the ffmpeg/ffprobe lookup: transcoding is optional, and
// probing PATH on every upload would be wasteful (and noisy in logs).
type audioToolchain struct {
	FFmpeg  string
	FFprobe string
	Ready   bool
}

var (
	audioOnce  sync.Once
	audioTools audioToolchain
)

// tools resolves ffmpeg/ffprobe from MEDIA_FFMPEG_PATH / MEDIA_FFPROBE_PATH or
// PATH. Missing binaries are not an error: uploads still get validated and
// size-limited, they are just not transcoded.
func tools() audioToolchain {
	audioOnce.Do(func() {
		ffmpeg := firstExecutable(os.Getenv("MEDIA_FFMPEG_PATH"), "ffmpeg")
		ffprobe := firstExecutable(os.Getenv("MEDIA_FFPROBE_PATH"), "ffprobe")
		audioTools = audioToolchain{FFmpeg: ffmpeg, FFprobe: ffprobe, Ready: ffmpeg != "" && ffprobe != ""}
		if audioTools.Ready {
			log.Printf("[MEDIA] ffmpeg ditemukan (%s): transcode audio aktif", ffmpeg)
		} else {
			log.Printf("[MEDIA] ffmpeg/ffprobe tidak ditemukan: audio disimpan apa adanya, hanya batas ukuran yang berlaku")
		}
	})
	return audioTools
}

func firstExecutable(configured, name string) string {
	if p := strings.TrimSpace(configured); p != "" {
		if abs, err := filepath.Abs(p); err == nil {
			if _, statErr := os.Stat(abs); statErr == nil {
				return abs
			}
		}
		if _, err := os.Stat(p); err == nil {
			return p
		}
	}
	if p, err := exec.LookPath(name); err == nil {
		return p
	}
	return ""
}

// AudioAvailable reports whether transcoding is possible on this host. Exposed
// for the limits endpoint so the admin UI can say what will actually happen.
func AudioAvailable() bool { return tools().Ready }

type probeInfo struct {
	DurationSeconds float64
	Bitrate         int64
}

// rawProbe mirrors ffprobe's JSON, which numbers everything as a string
// ("duration": "12.340000").
type rawProbe struct {
	Format struct {
		Duration string `json:"duration"`
		BitRate  string `json:"bit_rate"`
	} `json:"format"`
}

func (r rawProbe) info() (probeInfo, error) {
	var info probeInfo
	d := strings.TrimSpace(r.Format.Duration)
	if d == "" || d == "N/A" {
		return info, fmt.Errorf("ffprobe: durasi tidak terbaca")
	}
	secs, err := strconv.ParseFloat(d, 64)
	if err != nil {
		return info, fmt.Errorf("ffprobe: durasi tidak valid %q", d)
	}
	info.DurationSeconds = secs
	if br := strings.TrimSpace(r.Format.BitRate); br != "" && br != "N/A" {
		if bits, convErr := strconv.ParseInt(br, 10, 64); convErr == nil {
			info.Bitrate = bits
		}
	}
	return info, nil
}

// AudioResult mirrors imageResult for audio payloads.
type audioResult struct {
	Data        []byte
	MIME        string
	Duration    float64
	BitrateKbps int
	Encoder     string
	Note        string
}

// processAudio enforces the duration/bitrate policy and transcodes to MP3 when
// that genuinely saves bytes. Without ffmpeg the file is still validated (real
// container + hard size cap) and stored unchanged.
func processAudio(ctx context.Context, data []byte, format Format, p Policy) (audioResult, error) {
	res := audioResult{Data: data, MIME: format.MIME, Encoder: "passthrough"}

	if err := checkAudioBytes(int64(len(data)), p); err != nil {
		return res, err
	}

	t := tools()
	if !t.Ready || !p.CompressEnabled {
		if !p.CompressEnabled {
			res.Note = "kompresi nonaktif dari admin"
		} else {
			res.Note = "ffmpeg tidak tersedia di server: file divalidasi dan dibatasi tanpa transcode"
		}
		return res, nil
	}

	info, err := probeAudio(ctx, t, data, format.MIME)
	if err != nil {
		// Unreadable media is rejected rather than stored: an episode music file
		// that no player can open is worse than a failed upload.
		log.Printf("[MEDIA] probe audio gagal (%s, %d byte): %v", format.MIME, len(data), err)
		return res, ErrCorrupt
	}
	res.Duration = info.DurationSeconds
	if info.Bitrate > 0 {
		res.BitrateKbps = int(info.Bitrate / 1000)
	}
	if p.MaxAudioSeconds > 0 && info.DurationSeconds > float64(p.MaxAudioSeconds) {
		return res, fmt.Errorf("%w: maksimal %d detik", ErrTooLong, p.MaxAudioSeconds)
	}

	// Already an MP3 at or below the target bitrate: transcoding would only
	// lose quality, so keep the bytes.
	targetBits := p.AudioBitrateKbps * 1000
	if format.MIME == "audio/mpeg" && targetBits > 0 && info.Bitrate > 0 && info.Bitrate <= int64(targetBits) {
		res.Note = fmt.Sprintf("MP3 %d kbps sudah di bawah target %d kbps", res.BitrateKbps, p.AudioBitrateKbps)
		return res, nil
	}

	out, err := transcodeAudio(ctx, t, data, format.MIME, p)
	if err != nil {
		log.Printf("[MEDIA] transcode audio gagal, menyimpan file asli: %v", err)
		res.Note = "transcode gagal, file asli disimpan"
		return res, nil
	}
	if len(out) >= len(data) {
		res.Note = "hasil transcode lebih besar, file asli disimpan"
		return res, nil
	}
	if err := checkAudioBytes(int64(len(out)), p); err != nil {
		return res, err
	}
	res.Data, res.MIME, res.Encoder = out, "audio/mpeg", "mp3"
	res.BitrateKbps = p.AudioBitrateKbps
	return res, nil
}

func checkAudioBytes(size int64, p Policy) error {
	if limit := p.LimitFor(KindAudio); limit > 0 && size > limit {
		return ErrTooLarge
	}
	return nil
}

// withTempFile writes data to a temp file, runs fn, then removes it.
func withTempFile(data []byte, suffix string, fn func(path string) error) error {
	dir, err := os.MkdirTemp("", "aureader-media-*")
	if err != nil {
		return err
	}
	defer os.RemoveAll(dir)
	path := filepath.Join(dir, "input"+suffix)
	if err := os.WriteFile(path, data, 0o600); err != nil {
		return err
	}
	return fn(path)
}

func probeAudio(ctx context.Context, t audioToolchain, data []byte, mime string) (probeInfo, error) {
	var info probeInfo
	err := withTempFile(data, extensionFor(mime), func(path string) error {
		cctx, cancel := context.WithTimeout(ctx, 30*time.Second)
		defer cancel()
		cmd := exec.CommandContext(cctx, t.FFprobe,
			"-v", "error", "-hide_banner",
			"-show_entries", "format=duration,bit_rate",
			"-of", "json", path)
		var stdout, stderr bytes.Buffer
		cmd.Stdout, cmd.Stderr = &stdout, &stderr
		if err := cmd.Run(); err != nil {
			return fmt.Errorf("ffprobe: %w: %s", err, strings.TrimSpace(stderr.String()))
		}
		var payload rawProbe
		if err := json.Unmarshal(stdout.Bytes(), &payload); err != nil {
			return err
		}
		parsed, err := payload.info()
		if err != nil {
			return err
		}
		info = parsed
		return nil
	})
	return info, err
}

func transcodeAudio(ctx context.Context, t audioToolchain, data []byte, mime string, p Policy) ([]byte, error) {
	var out []byte
	err := withTempFile(data, extensionFor(mime), func(inPath string) error {
		dir := filepath.Dir(inPath)
		outPath := filepath.Join(dir, "output.mp3")
		cctx, cancel := context.WithTimeout(ctx, 5*time.Minute)
		defer cancel()

		bitrate := p.AudioBitrateKbps
		if bitrate <= 0 {
			bitrate = 128
		}
		cmd := exec.CommandContext(cctx, t.FFmpeg,
			"-hide_banner", "-loglevel", "error", "-y",
			"-i", inPath,
			"-vn", "-map", "0:a:0",
			"-c:a", "libmp3lame", "-b:a", strconv.Itoa(bitrate)+"k",
			"-ac", "2",
			"-f", "mp3", outPath)
		var stderr bytes.Buffer
		cmd.Stderr = &stderr
		if err := cmd.Run(); err != nil {
			return fmt.Errorf("ffmpeg: %w: %s", err, strings.TrimSpace(stderr.String()))
		}
		bin, err := os.ReadFile(outPath)
		if err != nil {
			return err
		}
		if len(bin) == 0 {
			return fmt.Errorf("ffmpeg: output kosong")
		}
		out = bin
		return nil
	})
	return out, err
}

func extensionFor(mime string) string {
	if f, ok := lookupFormat(mime); ok {
		return f.Ext
	}
	return ".bin"
}
