package media

import (
	"bytes"
	"errors"
	"fmt"
	"image"
	_ "image/gif" // registers the GIF decoder for image.DecodeConfig
	"image/jpeg"
	"image/png"
	"math"

	xdraw "golang.org/x/image/draw"
	xwebp "golang.org/x/image/webp"
)

// maxDecodePixels guards the server against a decompression bomb: a small PNG
// can expand to hundreds of megabytes of RGBA. Comic pages stay far below this.
const maxDecodePixels = 40_000_000

// ErrTooManyPixels is returned for images above maxDecodePixels.
var ErrTooManyPixels = errors.New("resolusi gambar terlalu tinggi")

// imageResult is the outcome of processing one image payload.
type imageResult struct {
	Data    []byte
	MIME    string
	Width   int
	Height  int
	Encoder string
	Note    string
}

// processImage applies the policy to an image payload.
//
// Order of decisions, each one deliberately protecting quality:
//  1. Formats that cannot be re-encoded without damage (GIF, APNG, AVIF,
//     animated WebP) are size-checked and stored byte-identical.
//  2. Compression switched off by the admin -> store as-is after the size check.
//  3. Files that already fit MaxEdge and the small-size threshold are stored
//     as-is; re-encoding them could only lose detail.
//  4. Anything else is decoded once, downscaled (never upscaled) with a
//     mipmap-aware Catmull-Rom filter, then encoded as optimised PNG and as
//     JPEG. When the image had to be resized the resized pixels are stored
//     (the resolution cap is a hard rule); when only its size was large the
//     original bytes win unless a candidate clearly beats them.
func processImage(data []byte, format Format, p Policy) (imageResult, error) {
	res := imageResult{Data: data, MIME: format.MIME, Encoder: "passthrough"}

	if format.Passthru {
		if err := checkImageBytes(int64(len(data)), p); err != nil {
			return res, err
		}
		res.Note = "format dipertahankan tanpa re-encode (animasi/kompatibilitas perangkat)"
		return res, nil
	}
	if format.MIME == "image/webp" && IsAnimatedWebP(data) {
		if err := checkImageBytes(int64(len(data)), p); err != nil {
			return res, err
		}
		res.Note = "WebP animasi disimpan apa adanya"
		return res, nil
	}

	bounds, err := decodeConfig(data, format.MIME)
	if err != nil {
		return res, err
	}
	res.Width, res.Height = bounds.Dx(), bounds.Dy()
	if res.Width <= 0 || res.Height <= 0 {
		return res, ErrCorrupt
	}
	if int64(res.Width)*int64(res.Height) > maxDecodePixels {
		return res, ErrTooManyPixels
	}

	fitsDimensions := p.MaxEdge <= 0 || (res.Width <= p.MaxEdge && res.Height <= p.MaxEdge)
	alreadySmall := int64(len(data)) <= p.PassThroughUnderBytes
	if !p.CompressEnabled || (fitsDimensions && alreadySmall) {
		if err := checkImageBytes(int64(len(data)), p); err != nil {
			return res, err
		}
		if !p.CompressEnabled {
			res.Note = "kompresi nonaktif dari admin"
		} else {
			res.Note = "sudah cukup kecil, kualitas asli dipertahankan"
		}
		return res, nil
	}

	src, err := decodeImage(data, format.MIME)
	if err != nil {
		return res, ErrCorrupt
	}

	// Downscale only when the image exceeds the cap; equal or smaller pixels are
	// left untouched.
	scaled := src
	if !fitsDimensions {
		scaled = downscale(src, p.MaxEdge)
		res.Width, res.Height = scaled.Bounds().Dx(), scaled.Bounds().Dy()
	}

	// Two different guarantees, one per branch:
	//   - The dimension cap is a hard rule: when the image was too big, the
	//     resized pixels must be stored even if they cost a few more bytes
	//     (resampled line art compresses worse than the original).
	//   - Byte savings are a soft rule: when dimensions already fit, the
	//     original bytes win unless a candidate clearly beats them.
	var (
		best        []byte
		bestMIME    = format.MIME
		bestEncoder = "passthrough"
	)
	pngBytes, pngErr := encodePNG(scaled)
	jpegBytes, jpegErr := []byte(nil), error(nil)
	if !hasAlpha(scaled) {
		jpegBytes, jpegErr = encodeJPEG(scaled, p.JPEGQuality)
	}
	if pngErr != nil && jpegErr != nil {
		return res, fmt.Errorf("encode hasil kompresi: %w", pngErr)
	}

	switch {
	case !fitsDimensions:
		if pngErr == nil {
			best, bestMIME, bestEncoder = pngBytes, "image/png", "png"
		}
		if jpegErr == nil && (best == nil || len(jpegBytes) < len(best)) {
			best, bestMIME, bestEncoder = jpegBytes, "image/jpeg", "jpeg"
		}
		if len(best) >= len(data) {
			res.Note = "diperkecil ke batas resolusi; byte sedikit naik karena hasil resample lebih sulit dikompresi"
		}
	default:
		best, bestMIME, bestEncoder = data, format.MIME, "passthrough"
		if pngErr == nil && beats(pngBytes, best, bestMIME == "image/png") {
			best, bestMIME, bestEncoder = pngBytes, "image/png", "png"
		}
		if jpegErr == nil && beats(jpegBytes, best, bestMIME == "image/jpeg") {
			best, bestMIME, bestEncoder = jpegBytes, "image/jpeg", "jpeg"
		}
		if bestEncoder == "passthrough" {
			res.Note = "re-encode tidak menghemat byte, file asli yang disimpan"
		}
	}

	if err := checkImageBytes(int64(len(best)), p); err != nil {
		res.Data = best
		return res, err
	}
	res.Data, res.MIME, res.Encoder = best, bestMIME, bestEncoder
	return res, nil
}

// beats reports whether a candidate is worth storing instead of the original.
// A 10% margin avoids pointless generational loss; re-compressing an already
// lossy source in the same format has to save at least 25% to be accepted.
func beats(candidate, original []byte, sameFormatRecompress bool) bool {
	if len(candidate) == 0 || len(candidate) >= len(original) {
		return false
	}
	ratio := float64(len(candidate)) / float64(len(original))
	if sameFormatRecompress {
		return ratio <= 0.75
	}
	return ratio <= 0.90
}

func checkImageBytes(size int64, p Policy) error {
	if limit := p.LimitFor(KindImage); limit > 0 && size > limit {
		return ErrTooLarge
	}
	return nil
}

// decodeConfig reads only header dimensions.
func decodeConfig(data []byte, mime string) (image.Rectangle, error) {
	if mime == "image/webp" {
		cfg, err := xwebp.DecodeConfig(bytes.NewReader(data))
		if err != nil {
			return image.Rectangle{}, ErrCorrupt
		}
		return image.Rect(0, 0, cfg.Width, cfg.Height), nil
	}
	cfg, _, err := image.DecodeConfig(bytes.NewReader(data))
	if err != nil {
		return image.Rectangle{}, ErrCorrupt
	}
	return image.Rect(0, 0, cfg.Width, cfg.Height), nil
}

func decodeImage(data []byte, mime string) (image.Image, error) {
	if mime == "image/webp" {
		img, err := xwebp.Decode(bytes.NewReader(data))
		if err != nil {
			return nil, ErrCorrupt
		}
		return img, nil
	}
	img, _, err := image.Decode(bytes.NewReader(data))
	if err != nil {
		return nil, ErrCorrupt
	}
	return img, nil
}

// downscale shrinks the longest edge to maxEdge. It never upscales; callers
// have already checked that the image is too big.
func downscale(src image.Image, maxEdge int) image.Image {
	b := src.Bounds()
	w, h := b.Dx(), b.Dy()
	if maxEdge <= 0 || (w <= maxEdge && h <= maxEdge) {
		return src
	}
	scale := float64(maxEdge) / float64(max(w, h))
	nw, nh := int(math.Round(float64(w)*scale)), int(math.Round(float64(h)*scale))
	if nw < 1 {
		nw = 1
	}
	if nh < 1 {
		nh = 1
	}
	dst := image.NewNRGBA(image.Rect(0, 0, nw, nh))
	xdraw.CatmullRom.Scale(dst, dst.Bounds(), src, b, xdraw.Over, nil)
	return dst
}

// hasAlpha reports whether any pixel is not fully opaque. Decoded images are
// usually *image.NRGBA / *image.RGBA, so the raw row scan covers the common
// case without calling At() per pixel.
func hasAlpha(img image.Image) bool {
	switch m := img.(type) {
	case *image.NRGBA:
		return scanAlpha(m.Pix, m.Stride, m.Rect.Dx(), m.Rect.Dy())
	case *image.RGBA:
		return scanAlpha(m.Pix, m.Stride, m.Rect.Dx(), m.Rect.Dy())
	}
	b := img.Bounds()
	for y := b.Min.Y; y < b.Max.Y; y++ {
		for x := b.Min.X; x < b.Max.X; x++ {
			if _, _, _, a := img.At(x, y).RGBA(); a != 0xFFFF {
				return true
			}
		}
	}
	return false
}

func scanAlpha(pix []byte, stride, width, height int) bool {
	for y := 0; y < height; y++ {
		row := pix[y*stride:]
		if len(row) < width*4 {
			return true // short slice: be conservative and keep PNG
		}
		for x := 3; x < width*4; x += 4 {
			if row[x] != 0xFF {
				return true
			}
		}
	}
	return false
}

func encodePNG(img image.Image) ([]byte, error) {
	var buf bytes.Buffer
	enc := png.Encoder{CompressionLevel: png.BestCompression}
	if err := enc.Encode(&buf, flatten(img)); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

func encodeJPEG(img image.Image, quality int) ([]byte, error) {
	if quality <= 0 || quality > 100 {
		quality = 88
	}
	var buf bytes.Buffer
	if err := jpeg.Encode(&buf, flatten(img), &jpeg.Options{Quality: quality}); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

// flatten copies the source into a fresh NRGBA with origin at (0,0). Encoders
// dislike non-zero image origins, and the copy also converts palette/gray
// models into something both PNG and JPEG handle directly.
func flatten(img image.Image) image.Image {
	if nrgba, ok := img.(*image.NRGBA); ok && nrgba.Rect.Min.X == 0 && nrgba.Rect.Min.Y == 0 {
		return nrgba
	}
	b := img.Bounds()
	out := image.NewNRGBA(image.Rect(0, 0, b.Dx(), b.Dy()))
	xdraw.Draw(out, out.Bounds(), img, b.Min, xdraw.Src)
	return out
}
