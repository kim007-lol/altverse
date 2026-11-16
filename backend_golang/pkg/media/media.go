package media

import (
	"context"
	"fmt"
	"log"
)

// IngestFactor is how much larger an upload body may be than the stored cap.
// The server can then compress a 20 MB PNG page down instead of refusing it,
// while the request reader still has a hard ceiling that stops abuse.
const IngestFactor = 4

// ErrIngestTooLarge distinguishes the original input cap from the stored cap.
var ErrIngestTooLarge = fmt.Errorf("%w: input exceeds ingest limit", ErrTooLarge)

// IngestLimit returns the byte ceiling that should guard the request body.
func (p Policy) IngestLimit(k Kind) int64 {
	return p.LimitFor(k) * IngestFactor
}

// Process sniffs the payload, routes it to the right processor and returns the
// bytes that must be stored plus a report of what happened.
//
// Callers must not trust filename/declared: they only nudge the report. The
// decision of "is this an image or audio, and which container" comes from the
// bytes.
func Process(ctx context.Context, filename, declared string, data []byte, p Policy) ([]byte, string, Report, error) {
	p = p.normalized()

	format, err := Detect(filename, declared, data)
	if err != nil {
		return nil, "", Report{}, err
	}

	rep := Report{
		Kind:         format.Kind,
		MIME:         format.MIME,
		OriginalByte: int64(len(data)),
		StoredByte:   int64(len(data)),
		Encoder:      "passthrough",
	}

	if limit := p.IngestLimit(format.Kind); limit > 0 && int64(len(data)) > limit {
		return nil, "", rep, fmt.Errorf("%w: %d > %d bytes", ErrIngestTooLarge, len(data), limit)
	}

	switch format.Kind {
	case KindImage:
		res, procErr := processImage(data, format, p)
		if procErr != nil {
			rep.Width, rep.Height = res.Width, res.Height
			return nil, "", rep, procErr
		}
		rep.MIME, rep.Encoder, rep.Note = res.MIME, res.Encoder, res.Note
		rep.Width, rep.Height = res.Width, res.Height
		rep.StoredByte = int64(len(res.Data))
		if err := finalCheck(res.Data, format.Kind, p); err != nil {
			return nil, "", rep, err
		}
		return res.Data, res.MIME, rep, nil

	case KindAudio:
		res, procErr := processAudio(ctx, data, format, p)
		if procErr != nil {
			rep.DurationSecs, rep.Note = res.Duration, res.Note
			return nil, "", rep, procErr
		}
		rep.MIME, rep.Encoder, rep.Note = res.MIME, res.Encoder, res.Note
		rep.DurationSecs, rep.StoredByte = res.Duration, int64(len(res.Data))
		if err := finalCheck(res.Data, format.Kind, p); err != nil {
			return nil, "", rep, err
		}
		return res.Data, res.MIME, rep, nil

	case KindDocument:
		if err := finalCheck(data, format.Kind, p); err != nil {
			return nil, "", rep, err
		}
		return data, format.MIME, rep, nil
	}

	return nil, "", rep, ErrUnsupported
}

// ProcessImage is the strict variant for endpoints that only accept pictures
// (covers, avatars, banners).
func ProcessImage(ctx context.Context, filename, declared string, data []byte, p Policy) ([]byte, string, Report, error) {
	out, mime, rep, err := Process(ctx, filename, declared, data, p)
	if err != nil {
		return nil, "", rep, err
	}
	if rep.Kind != KindImage {
		return nil, "", rep, ErrUnsupported
	}
	return out, mime, rep, nil
}

// ProcessAudio is the strict variant for endpoints that only accept music.
func ProcessAudio(ctx context.Context, filename, declared string, data []byte, p Policy) ([]byte, string, Report, error) {
	out, mime, rep, err := Process(ctx, filename, declared, data, p)
	if err != nil {
		return nil, "", rep, err
	}
	if rep.Kind != KindAudio {
		return nil, "", rep, ErrUnsupported
	}
	return out, mime, rep, nil
}

func finalCheck(data []byte, k Kind, p Policy) error {
	limit := p.LimitFor(k)
	if limit > 0 && int64(len(data)) > limit {
		log.Printf("[MEDIA] hasil pemrosesan masih melebihi batas (%d > %d)", len(data), limit)
		return fmt.Errorf("%w: hasil akhir %d byte, batas %d byte", ErrTooLarge, len(data), limit)
	}
	return nil
}

// SniffImageDimensions sniffs the real byte format of an image payload and
// decodes its header dimensions (for formats supported by Go decoders) without
// allocating full RGBA pixels.
func SniffImageDimensions(filename, declared string, data []byte) (mime string, width int, height int, err error) {
	format, err := Detect(filename, declared, data)
	if err != nil {
		return "", 0, 0, err
	}
	if format.Kind != KindImage {
		return "", 0, 0, ErrUnsupported
	}
	if format.Passthru {
		return format.MIME, 0, 0, nil
	}
	bounds, decErr := decodeConfig(data, format.MIME)
	if decErr != nil {
		return "", 0, 0, decErr
	}
	return format.MIME, bounds.Dx(), bounds.Dy(), nil
}
