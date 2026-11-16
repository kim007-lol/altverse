package media

import (
	"bytes"
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"math"
	"math/rand"
	"testing"
)

func testPolicy() Policy { return DefaultPolicy() }

// flatPage mimics a scanned manga page: white paper with grain, hard black line
// art and a few grey tone areas. Lossless PNG is normally the right answer for
// this; the grain keeps the fixture from compressing like a synthetic stripe.
func flatPage(t *testing.T, w, h int) []byte {
	t.Helper()
	img := image.NewNRGBA(image.Rect(0, 0, w, h))
	rng := rand.New(rand.NewSource(7))
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			grain := rng.Intn(9) - 4
			c := color.NRGBA{
				R: clamp8(250 + grain),
				G: clamp8(248 + grain),
				B: clamp8(244 + grain),
				A: 255,
			}
			switch {
			case x%97 < 3, y%113 < 2:
				c = color.NRGBA{A: 255}
			case (x/64+y/64)%5 == 0:
				c = color.NRGBA{R: clamp8(190 + grain), G: clamp8(190 + grain), B: clamp8(195 + grain), A: 255}
			}
			img.SetNRGBA(x, y, c)
		}
	}
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		t.Fatalf("encode fixture: %v", err)
	}
	return buf.Bytes()
}

func clamp8(v int) uint8 {
	if v < 0 {
		return 0
	}
	if v > 255 {
		return 255
	}
	return uint8(v)
}

// noisyPage mimics a photo cover: uncompressible pixels, where JPEG must win.
func noisyPage(t *testing.T, w, h int) []byte {
	t.Helper()
	rng := rand.New(rand.NewSource(42))
	img := image.NewNRGBA(image.Rect(0, 0, w, h))
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			i := y*img.Stride + x*4
			img.Pix[i], img.Pix[i+1], img.Pix[i+2], img.Pix[i+3] =
				uint8(rng.Intn(256)), uint8(rng.Intn(256)), uint8(rng.Intn(256)), 255
		}
	}
	var buf bytes.Buffer
	if err := jpeg.Encode(&buf, img, &jpeg.Options{Quality: 98}); err != nil {
		t.Fatalf("encode fixture: %v", err)
	}
	return buf.Bytes()
}

func TestDetectRefusesNonMedia(t *testing.T) {
	html := []byte("<!DOCTYPE html><script>alert(1)</script>")
	if _, err := Detect("page.png", "image/png", html); err != ErrUnsupported {
		t.Fatalf("HTML payload must be refused, got %v", err)
	}
	if _, err := Detect("page.png", "image/png", nil); err != ErrCorrupt {
		t.Fatalf("empty payload must be refused, got %v", err)
	}
}

func TestDetectTrustsBytesNotClientClaims(t *testing.T) {
	f := flatPage(t, 40, 40)
	format, err := Detect("halaman-01.png", "image/png", f)
	if err != nil || format.Kind != KindImage || format.MIME != "image/png" {
		t.Fatalf("unexpected format %+v %v", format, err)
	}
	// A lie about the declared kind is refused; a lie about the name is ignored.
	if _, err := Detect("halaman.txt", "audio/mpeg", f); err != ErrUnsupported {
		t.Fatalf("kind mismatch must be refused, got %v", err)
	}
}

func TestSmallImageIsStoredByteIdentical(t *testing.T) {
	// A small, already-optimised PNG: the pipeline must not touch its bytes.
	img := image.NewNRGBA(image.Rect(0, 0, 300, 400))
	for y := 0; y < 400; y++ {
		for x := 0; x < 300; x++ {
			c := color.NRGBA{R: 245, G: 240, B: 235, A: 255}
			if (x/30+y/30)%2 == 0 {
				c = color.NRGBA{R: 30, G: 30, B: 34, A: 255}
			}
			img.SetNRGBA(x, y, c)
		}
	}
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		t.Fatal(err)
	}
	data := buf.Bytes()
	p := testPolicy()
	if int64(len(data)) > p.PassThroughUnderBytes {
		t.Skipf("fixture (%d bytes) is not small; nothing to assert", len(data))
	}
	out, mime, rep, err := Process(context.Background(), "page.png", "image/png", data, p)
	if err != nil {
		t.Fatalf("process: %v", err)
	}
	if !bytes.Equal(out, data) {
		t.Fatalf("small file must not be re-encoded (encoder=%s)", rep.Encoder)
	}
	if mime != "image/png" || rep.Encoder != "passthrough" {
		t.Fatalf("unexpected result %s/%s", mime, rep.Encoder)
	}
}

func TestOversizedPageIsDownscaledAndShrunk(t *testing.T) {
	data := flatPage(t, 3000, 2000)
	p := testPolicy()
	out, mime, rep, err := Process(context.Background(), "page.png", "image/png", data, p)
	if err != nil {
		t.Fatalf("process: %v", err)
	}
	if rep.Width > p.MaxEdge || rep.Height > p.MaxEdge {
		t.Fatalf("longest edge must be capped at %d, got %dx%d", p.MaxEdge, rep.Width, rep.Height)
	}
	if int64(len(out)) >= int64(len(data)) {
		t.Fatalf("expected shrink, got %d -> %d", len(data), len(out))
	}
	if mime != "image/png" && mime != "image/jpeg" {
		t.Fatalf("unexpected mime %s", mime)
	}
	if rep.OriginalByte != int64(len(data)) || rep.StoredByte != int64(len(out)) {
		t.Fatalf("report byte counts wrong: %+v", rep)
	}
	// The stored page must still decode and keep its aspect ratio.
	if _, _, err := image.DecodeConfig(bytes.NewReader(out)); err != nil {
		t.Fatalf("stored page is not decodable: %v", err)
	}
	if got, want := float64(rep.Width)/float64(rep.Height), 3000.0/2000.0; math.Abs(got-want) > 0.02 {
		t.Fatalf("aspect ratio drifted: %.3f vs %.3f", got, want)
	}
	t.Logf("page: 3000x2000 %d B -> %s %dx%d %d B (hemat %d%%, %s)",
		len(data), mime, rep.Width, rep.Height, len(out), rep.SavingsPercent(), rep.Note)
}

func TestPhotoCoverStaysJPEGAndNeverGrows(t *testing.T) {
	data := noisyPage(t, 2600, 1400)
	_, mime, rep, err := Process(context.Background(), "cover.jpg", "image/jpeg", data, testPolicy())
	if err != nil {
		t.Fatalf("process: %v", err)
	}
	if mime != "image/jpeg" {
		t.Fatalf("noisy photo should stay JPEG, got %s", mime)
	}
	if rep.StoredByte > rep.OriginalByte {
		t.Fatalf("output must never be larger: %d > %d", rep.StoredByte, rep.OriginalByte)
	}
	t.Logf("cover: %d -> %d bytes via %s (%s)", rep.OriginalByte, rep.StoredByte, rep.Encoder, rep.Note)
}

func TestHardSizeCapRejects(t *testing.T) {
	p := testPolicy()
	p.PassThroughUnderBytes = 1
	p.MaxImageBytes = 2048
	if _, _, _, err := Process(context.Background(), "page.png", "image/png", flatPage(t, 900, 1200), p); !errors.Is(err, ErrTooLarge) {
		t.Fatalf("expected ErrTooLarge, got %v", err)
	}
}

func TestProcessEnforcesActualImageIngestLimit(t *testing.T) {
	p := testPolicy()
	limit := p.IngestLimit(KindImage)
	for _, extra := range []int64{0, 1} {
		t.Run(fmt.Sprintf("limit_plus_%d", extra), func(t *testing.T) {
			// A valid tiny PNG padded past IEND still decodes and compresses far
			// below the stored cap. Checking only the final output misses abuse.
			data := make([]byte, limit+extra)
			copy(data, flatPage(t, 40, 40))
			out, _, rep, err := Process(context.Background(), "claimed-audio.mp3", "application/octet-stream", data, p)
			if rep.Kind != KindImage || rep.OriginalByte != int64(len(data)) {
				t.Fatalf("report must use actual bytes: %+v", rep)
			}
			if extra > 0 {
				if !errors.Is(err, ErrTooLarge) || len(out) != 0 {
					t.Fatalf("image over %d-byte ingest cap must fail, got %d bytes, %v", limit, len(out), err)
				}
				if rep.Width != 0 || rep.Height != 0 {
					t.Fatal("oversized original must be rejected before image decoding")
				}
			} else if err != nil || int64(len(out)) > p.MaxImageBytes {
				t.Fatalf("image exactly at ingest cap should compress within stored cap: %d bytes, %v", len(out), err)
			}
		})
	}
}

func TestStoredCapsStillApplyBelowIngestLimit(t *testing.T) {
	for _, tc := range []struct {
		name, mime string
		kind       Kind
		data       []byte
	}{
		{"page.png", "image/png", KindImage, flatPage(t, 40, 40)},
		{"ost.wav", "audio/wav", KindAudio, synthWav(t, 200_000_000)},
	} {
		t.Run(tc.name, func(t *testing.T) {
			p := testPolicy()
			p.CompressEnabled = false
			cap := int64(len(tc.data)) / 2
			if tc.kind == KindImage {
				p.MaxImageBytes = cap
			} else {
				p.MaxAudioBytes = cap
			}
			if int64(len(tc.data)) > p.IngestLimit(tc.kind) {
				t.Fatal("fixture must fit ingest limit")
			}
			out, _, _, err := Process(context.Background(), tc.name, tc.mime, tc.data, p)
			if !errors.Is(err, ErrTooLarge) || errors.Is(err, ErrIngestTooLarge) || len(out) != 0 {
				t.Fatalf("stored cap must reject without ingest error: output=%d err=%v", len(out), err)
			}
		})
	}
}

func TestGIFPassesThroughUnchanged(t *testing.T) {
	gif := []byte("GIF87a\x01\x00\x01\x00\x80\x00\x00\x00\x00\x00\xff\xff\xff,\x00\x00\x00\x00\x01\x00\x01\x00\x00\x02\x02D\x01\x00;")
	out, mime, rep, err := Process(context.Background(), "sticker.gif", "image/gif", gif, testPolicy())
	if err != nil {
		t.Fatalf("gif: %v", err)
	}
	if !bytes.Equal(out, gif) || mime != "image/gif" || rep.Encoder != "passthrough" {
		t.Fatalf("gif must be stored untouched, got %s/%s", mime, rep.Encoder)
	}
}

func TestTransparencyKeepsAlphaChannel(t *testing.T) {
	img := image.NewNRGBA(image.Rect(0, 0, 1200, 1200))
	for y := 0; y < 1200; y++ {
		for x := 0; x < 1200; x++ {
			a := uint8(0)
			if (x/40+y/40)%2 == 0 {
				a = 128
			}
			img.SetNRGBA(x, y, color.NRGBA{R: 20, G: 30, B: 40, A: a})
		}
	}
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		t.Fatal(err)
	}
	p := testPolicy()
	p.PassThroughUnderBytes = 1 // force the processing path
	out, mime, _, err := Process(context.Background(), "logo.png", "image/png", buf.Bytes(), p)
	if err != nil {
		t.Fatalf("process: %v", err)
	}
	if mime != "image/png" {
		t.Fatalf("transparent image must stay PNG (alpha preserved), got %s", mime)
	}
	decoded, err := png.Decode(bytes.NewReader(out))
	if err != nil {
		t.Fatalf("output undecodable: %v", err)
	}
	if _, _, _, a := decoded.At(10, 10).RGBA(); a == 0xFFFF {
		t.Fatal("alpha channel was flattened during processing")
	}
}

func TestStrictVariantsRejectTheWrongKind(t *testing.T) {
	img := flatPage(t, 60, 60)
	if _, _, _, err := ProcessAudio(context.Background(), "a.png", "image/png", img, testPolicy()); err != ErrUnsupported {
		t.Fatalf("ProcessAudio must reject an image, got %v", err)
	}
}

func TestAudioRejectsOversized(t *testing.T) {
	p := testPolicy()
	p.MaxAudioBytes = 1024
	wav := synthWav(t, 200_000_000) // 0.2 s ≈ 17 KB
	if _, _, _, err := Process(context.Background(), "ost.wav", "audio/wav", wav, p); !errors.Is(err, ErrTooLarge) {
		t.Fatalf("expected ErrTooLarge for audio, got %v", err)
	}
}

func TestAudioWithoutFFmpegStillAcceptsValidFile(t *testing.T) {
	wav := synthWav(t, 200_000_000)
	out, mime, rep, err := Process(context.Background(), "ost.wav", "audio/wav", wav, testPolicy())
	if err != nil {
		t.Fatalf("audio upload must not fail because ffmpeg is missing: %v", err)
	}
	if AudioAvailable() {
		if mime != "audio/mpeg" || rep.Encoder != "mp3" {
			t.Fatalf("with ffmpeg present expect mp3, got %s/%s", mime, rep.Encoder)
		}
		if rep.StoredByte >= rep.OriginalByte {
			t.Fatalf("transcode did not shrink: %d -> %d", rep.OriginalByte, rep.StoredByte)
		}
		if math.Abs(rep.DurationSecs-0.2) > 0.1 {
			t.Fatalf("duration probe wrong: %.3f", rep.DurationSecs)
		}
	} else {
		if !bytes.Equal(out, wav) || mime != "audio/wav" {
			t.Fatalf("without ffmpeg expect passthrough, got %s", mime)
		}
		t.Log("ffmpeg absent: passthrough branch verified")
	}
}

func TestAudioRejectsTooLong(t *testing.T) {
	if !AudioAvailable() {
		t.Skip("duration probe needs ffprobe")
	}
	p := testPolicy()
	p.MaxAudioSeconds = 1
	if _, _, _, err := Process(context.Background(), "long.wav", "audio/wav", synthWav(t, 3_000_000_000), p); err == nil {
		t.Fatal("expected rejection for over-long audio")
	}
}

func TestPolicyNormalization(t *testing.T) {
	p := Policy{JPEGQuality: -5, MaxEdge: 0}.normalized()
	d := DefaultPolicy()
	if p.JPEGQuality != d.JPEGQuality || p.MaxEdge != d.MaxEdge || p.MaxImageBytes != d.MaxImageBytes {
		t.Fatalf("broken policy fields were not repaired: %+v", p)
	}
}

// synthWav builds a PCM mono 44.1kHz 16-bit sine wave: a container every decoder
// accepts, and a size the audio policy visibly improves on.
func synthWav(t *testing.T, durNanos int64) []byte {
	t.Helper()
	const rate = 44100
	samples := int(durNanos / int64(timeSecond) * rate)
	if samples < 1 {
		samples = rate / 10
	}
	dataSize := samples * 2
	var buf bytes.Buffer
	buf.WriteString("RIFF")
	binary.Write(&buf, binary.LittleEndian, uint32(36+dataSize))
	buf.WriteString("WAVEfmt ")
	binary.Write(&buf, binary.LittleEndian, uint32(16))
	binary.Write(&buf, binary.LittleEndian, uint16(1))
	binary.Write(&buf, binary.LittleEndian, uint16(1))
	binary.Write(&buf, binary.LittleEndian, uint32(rate))
	binary.Write(&buf, binary.LittleEndian, uint32(rate*2))
	binary.Write(&buf, binary.LittleEndian, uint16(2))
	binary.Write(&buf, binary.LittleEndian, uint16(16))
	buf.WriteString("data")
	binary.Write(&buf, binary.LittleEndian, uint32(dataSize))
	for i := 0; i < samples; i++ {
		v := int16(math.Sin(2*math.Pi*440*float64(i)/rate) * 12000)
		binary.Write(&buf, binary.LittleEndian, v)
	}
	return buf.Bytes()
}

const timeSecond int64 = 1_000_000_000
