package services

import (
	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/repositories"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"github.com/google/uuid"
	"io"
	"mime"
	"net/http"
	"path"
	"strings"
	"time"
)

func aiImagePolicy(count int) media.Policy {
	p := media.DefaultPolicy()
	p.MaxImageBytes = int64(min(5<<20, (18<<20)/max(1, count)))
	p.MaxEdge = 1600
	p.PassThroughUnderBytes = 250 << 10
	return p
}

func aiDigestImageLimit(value int) int {
	if value < 1 {
		return 15
	}
	return min(15, value)
}
func (s *AIStudioService) UploadAttachment(ctx context.Context, author, episode uint64, requestID, filename, mimeType string, data []byte) (map[string]any, error) {
	snap, err := s.owned(ctx, author, episode)
	if err != nil {
		return nil, err
	}
	if len(data) == 0 || len(data) > 5<<20 {
		return nil, aiError(422, "invalid_output", "Pilih screenshot gambar maksimal 5 MB.")
	}
	if requestID == "" {
		requestID = uuid.NewString() // Backward-compatible clients cannot replay.
	}
	if !aiRequestID.MatchString(requestID) {
		return nil, aiError(422, "invalid_output", "Identitas unggahan tidak valid. Pilih ulang screenshot lalu coba lagi.")
	}
	sum := sha256.Sum256(data)
	contentHash := hex.EncodeToString(sum[:])
	processed, mimeType, _, err := media.ProcessImage(ctx, filename, mimeType, data, aiImagePolicy(1))
	if err != nil {
		return nil, aiError(422, "invalid_output", "Gambar belum dapat dibaca. Gunakan JPG, PNG, atau WebP maksimal 5 MB.")
	}
	scope := aiScope(author, snap.Series.ID, episode)
	if s.private == nil {
		return nil, aiError(503, "provider_unconfigured", "Penyimpanan pribadi belum tersedia.")
	}
	a := &models.AIAttachment{ID: uuid.NewString(), RequestID: requestID, ContentHash: contentHash, AuthorID: author, SeriesID: snap.Series.ID, EpisodeID: episode, MIME: mimeType, ExpiresAt: time.Now().UTC().Add(24 * time.Hour)}
	if err := s.repo.ReserveAttachment(ctx, a); err != nil {
		if errors.Is(err, repositories.ErrAIQuota) {
			return nil, aiError(429, "attachment_limit", "Maksimal 5 screenshot aktif per episode dan 20 per akun selama 24 jam. Gunakan gambar yang sudah diunggah atau coba lagi nanti.")
		}
		if errors.Is(err, repositories.ErrAIAttachmentExpired) {
			return nil, aiError(422, "attachment_expired", "Screenshot sudah kedaluwarsa. Pilih ulang gambar untuk membuat unggahan baru.")
		}
		if errors.Is(err, repositories.ErrAIConflict) {
			return nil, aiError(409, "revision_conflict", "Identitas unggahan sudah dipakai untuk gambar atau episode berbeda. Pilih ulang screenshot.")
		}
		return nil, err
	}
	if a.PayloadRef != "" {
		return map[string]any{"attachment": a}, nil
	}
	ref, err := s.putTrackedPrivate(ctx, scope, processed)
	if err != nil {
		// Keep the shared request reservation: another replay may still be
		// completing it, and retrying this request must not consume a slot.
		return nil, aiError(503, "invalid_output", "Screenshot belum berhasil disimpan. Coba lagi.")
	}
	a.PayloadRef = ref
	if err := s.repo.AttachPrivateImage(ctx, a); err != nil {
		// UPDATE may have committed before a connection failure. Retain the
		// tracked object and reservation until reference-aware TTL cleanup.
		if existing, readErr := s.repo.Attachment(ctx, author, snap.Series.ID, a.ID); readErr == nil && existing.ContentHash == contentHash && existing.PayloadRef != "" {
			return map[string]any{"attachment": existing}, nil
		}
		return nil, err
	}
	return map[string]any{"attachment": a}, nil
}

// FetchDigestHTML shares the exact SSRF target/dial restrictions with link
// moderation. It sends no cookies, credentials, JS/browser execution or proxy.
func (v *ExternalLinkValidator) FetchDigestHTML(ctx context.Context, raw string) ([]byte, error) {
	ctx, cancel := context.WithTimeout(ctx, 8*time.Second)
	defer cancel()
	target, err := v.validateTarget(ctx, raw)
	if err != nil {
		return nil, err
	}
	transport := v.roundTripper
	if transport == nil {
		transport = &http.Transport{Proxy: nil, DialContext: v.guardedDial, DisableKeepAlives: true, TLSHandshakeTimeout: 3 * time.Second, ResponseHeaderTimeout: 3 * time.Second, MaxResponseHeaderBytes: 32 << 10}
	}
	client := http.Client{Timeout: 8 * time.Second, Transport: transport, CheckRedirect: func(req *http.Request, via []*http.Request) error {
		if len(via) > 3 {
			return errors.New("too many redirects")
		}
		_, err := v.validateTarget(ctx, req.URL.String())
		return err
	}}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, target.String(), nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Accept", "text/html, application/xhtml+xml")
	res, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer res.Body.Close()
	kind, _, err := mime.ParseMediaType(res.Header.Get("Content-Type"))
	if err != nil || res.StatusCode < 200 || res.StatusCode >= 300 || (kind != "text/html" && kind != "application/xhtml+xml") {
		return nil, errors.New("public HTML unavailable")
	}
	body, err := io.ReadAll(io.LimitReader(res.Body, 128<<10+1))
	if err != nil || len(body) > 128<<10 {
		return nil, errors.New("source too large")
	}
	return body, nil
}

func (s *AIStudioService) digestInputs(ctx context.Context, job *models.AIJob, input *aiJobInput) ([]aiauthor.ImageInput, string, error) {
	source, err := s.owned(ctx, job.AuthorID, input.SourceEpisodeID)
	if err != nil || source.Series.ID != job.SeriesID {
		return nil, "", errors.New("source unavailable")
	}
	ex, _, err := s.native(ctx, source)
	if err != nil || aiSourceFingerprint(source, ex) != input.SourceHash {
		return nil, "", errors.New("source changed")
	}
	images := []aiauthor.ImageInput{}
	input.DigestCoverage = map[string]any{"images_examined": 0, "total_images": len(ex.ImageKeys), "sampled_pages": []any{}, "origin": "episode"}
	for _, id := range input.Command.AttachmentIDs {
		a, err := s.repo.Attachment(ctx, job.AuthorID, job.SeriesID, id)
		if err != nil {
			return nil, "", aiError(422, "attachment_expired", "Screenshot sudah kedaluwarsa. Unggah ulang gambar yang ingin dipelajari.")
		}
		data, err := s.private.Get(ctx, aiScope(job.AuthorID, job.SeriesID, a.EpisodeID), a.PayloadRef)
		if err != nil {
			return nil, "", err
		}
		data, mimeType, _, err := media.ProcessImage(ctx, "screenshot", a.MIME, data, aiImagePolicy(len(input.Command.AttachmentIDs)))
		if err != nil {
			return nil, "", err
		}
		images = append(images, aiauthor.ImageInput{MIME: mimeType, Data: data})
	}
	if len(images) > 0 {
		input.DigestCoverage = map[string]any{"images_examined": len(images), "total_images": len(images), "sampled_pages": []any{}, "origin": "author_screenshots", "note": "Screenshot yang dipilih author hanya mencakup adegan yang terlihat, bukan seluruh situs."}
		return images, "partial", nil
	}
	if source.Episode.IsExternalLink() {
		if source.Episode.ExternalURL == nil {
			return nil, "", errors.New("no URL")
		}
		body, err := NewExternalLinkValidator().FetchDigestHTML(ctx, *source.Episode.ExternalURL)
		if err != nil {
			return nil, "", aiError(422, "needs_recap", "Situs belum dapat dibaca tanpa login. Tempel naskah atau unggah screenshot adegan penutup.")
		}
		text, err := aiauthor.ExtractExternalHTML(body)
		if err != nil || text.Quality == "sparse" {
			return nil, "", aiError(422, "needs_recap", "Halaman membutuhkan interaksi atau isinya belum cukup jelas. Tempel naskah, unggah screenshot, atau isi ringkasan manual.")
		}
		var packet map[string]any
		_ = json.Unmarshal(input.Packet, &packet)
		packet["source_text"] = aiClip(text.Text, 12000)
		packet["source_title"] = text.Title
		packet["extraction_quality"] = "partial"
		input.Packet, err = CompactAIContext(packet)
		if err != nil {
			return nil, "", err
		}
		return images, "partial", nil
	}
	limit := aiDigestImageLimit(platformsettings.Current().AIVisionDigestMaxImagesPerEpisode)
	indices := aiauthor.SampleImageIndices(len(ex.ImageKeys), limit)
	sampledPages := []map[string]any{}
	for _, index := range indices {
		key := strings.TrimSpace(ex.ImageKeys[index])
		for _, p := range source.Pages {
			if p.ImageURL == key {
				sampledPages = append(sampledPages, map[string]any{"page_id": p.ID, "page_number": p.PageNumber})
			}
		}
		if s.storage == nil {
			return nil, "", errors.New("storage unavailable")
		}
		if strings.Contains(key, "://") {
			resolved, ok := s.storage.KeyFromRef(key)
			if !ok {
				return nil, "", aiError(422, "needs_recap", "Gambar lama berada di luar penyimpanan yang dapat diperiksa. Unggah screenshot atau isi ringkasan manual.")
			}
			key = resolved
		}
		stream, err := s.storage.Open(ctx, key, 0, 0)
		if err != nil {
			return nil, "", err
		}
		data, readErr := io.ReadAll(io.LimitReader(stream.Body, 8<<20+1))
		_ = stream.Body.Close()
		if readErr != nil || len(data) > 8<<20 {
			return nil, "", errors.New("image too large")
		}
		data, mime, _, err := media.ProcessImage(ctx, path.Base(key), "", data, aiImagePolicy(len(indices)))
		if err != nil {
			return nil, "", err
		}
		images = append(images, aiauthor.ImageInput{MIME: mime, Data: data})
	}
	quality := "complete"
	input.DigestCoverage = map[string]any{"images_examined": len(images), "total_images": len(ex.ImageKeys), "sampled_pages": sampledPages, "sampled_image_indices": indices, "origin": "episode"}
	if len(indices) < len(ex.ImageKeys) || len(ex.Text) > 12000 || len(images) > 0 {
		quality = "partial"
	}
	if len(images) == 0 && strings.TrimSpace(ex.Text) == "" {
		return nil, "", aiError(422, "needs_recap", "Belum ada isi episode yang dapat dipelajari. Isi ringkasan manual terlebih dahulu.")
	}
	return images, quality, nil
}
