package author

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"mime"
	"path"
	"sort"
	"strconv"
	"strings"
	"time"

	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/classic"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// UploadController menangani unggah aset episode (halaman gambar + musik) dan
// CRUD halaman. Upload berjalan lewat server, bukan presign langsung ke R2,
// supaya setiap file lebih dulu melewati pkg/media: tipe sniff dari byte, batas
// ukuran dari admin, lalu kompresi/transcode. Hasilnya, tidak ada aset episode
// yang masuk bucket dalam bentuk mentah.
type UploadController struct {
	storage               *r2.Client
	db                    *gorm.DB
	mediaRepo             repositories.MediaObjectRepository
	masterlistInvalidator func(seriesID uint64)
}

func NewUploadController(storage *r2.Client, db *gorm.DB) *UploadController {
	return &UploadController{storage: storage, db: db}
}

// WithMediaRegistry wires SHA-256 deduplication and reference release on delete.
func (h *UploadController) WithMediaRegistry(repo repositories.MediaObjectRepository) *UploadController {
	h.mediaRepo = repo
	return h
}

// WithMasterlistInvalidator clears cached series masterlists when pages change.
func (h *UploadController) WithMasterlistInvalidator(fn func(seriesID uint64)) *UploadController {
	h.masterlistInvalidator = fn
	return h
}

func (h *UploadController) invalidateSeriesForEpisode(episodeID uint64) {
	if h.masterlistInvalidator == nil || h.db == nil || episodeID == 0 {
		return
	}
	var seriesID uint64
	if err := h.db.Table("cnt_episodes").Select("series_id").Where("id = ?", episodeID).Scan(&seriesID).Error; err == nil && seriesID > 0 {
		h.masterlistInvalidator(seriesID)
	}
}

// uploadPrefix is the only bucket prefix this controller writes to. CreatePage
// later refuses any path outside it, so a client cannot point a page at an
// arbitrary object.
const uploadPrefix = "episodes"

// Batas halaman per episode yang juga dipakai klien untuk mengatur antrean
// upload (dilaporkan lewat /uploads/limits supaya angkanya tidak dobel di dua
// tempat).
const (
	maxPagesPerEpisode   = 100
	maxPagesPerSelection = 20
)

// Limits: GET author/uploads/limits → batas yang berlaku saat ini.
// Klien memakainya untuk menampilkan copy "maks 8 MB" dan memotong resolusi di
// sisi perangkat sebelum mengirim, tanpa pernah menebak-nebak nilai server.
func (h *UploadController) Limits(c *gin.Context) {
	helper.OK(c, "Upload limits", limitsPayload())
}

func limitsPayload() gin.H {
	s := platformsettings.Current()
	p := s.Media()
	d := media.DefaultPolicy()
	maxImageBytes := p.MaxImageBytes
	if maxImageBytes <= 0 {
		maxImageBytes = d.MaxImageBytes
	}
	maxAudioBytes := p.MaxAudioBytes
	if maxAudioBytes <= 0 {
		maxAudioBytes = d.MaxAudioBytes
	}
	return gin.H{
		"max_image_mb":            max(s.MaxImageMB, 1),
		"max_audio_mb":            max(s.MaxAudioMB, 1),
		"max_image_bytes":         maxImageBytes,
		"max_audio_bytes":         maxAudioBytes,
		"ingest_image_bytes":      p.IngestLimit(media.KindImage),
		"ingest_audio_bytes":      p.IngestLimit(media.KindAudio),
		"image_max_edge":          p.MaxEdge,
		"image_jpeg_quality":      p.JPEGQuality,
		"audio_max_seconds":       p.MaxAudioSeconds,
		"audio_bitrate_kbps":      p.AudioBitrateKbps,
		"compress_enabled":        p.CompressEnabled,
		"audio_transcode_ready":   media.AudioAvailable(),
		"image_formats":           []string{"jpg", "jpeg", "png", "webp", "gif", "avif"},
		"audio_formats":           []string{"mp3", "m4a", "aac", "ogg", "wav"},
		"max_pages_per_episode":   maxPagesPerEpisode,
		"max_pages_per_selection": maxPagesPerSelection,
	}
}

// UploadMedia: POST author/uploads/media (multipart, field "file").
// Alur lama (signed-url + PUT langsung dari klien) dihapus dari rute publik:
// file yang tidak lewat server tidak pernah dikompresi dan tidak bisa dibatasi.
func (h *UploadController) UploadMedia(c *gin.Context) {
	if h.storage == nil {
		helper.ServiceUnavailable(c, "penyimpanan objek (R2) tidak dikonfigurasi")
		return
	}
	policy := platformsettings.Current().Media()

	// ReadUpload must install its body cap BEFORE PostForm parses multipart.
	// Use the larger ingest allowance (default 32/48 MiB): legacy clients omit
	// kind, and client labels must not decide resource policy. media.Process
	// enforces the sniffed type's ingest limit and the existing stored caps.
	limit := max(policy.IngestLimit(media.KindImage), policy.IngestLimit(media.KindAudio))
	if limit <= 0 {
		defaults := media.DefaultPolicy()
		limit = max(defaults.IngestLimit(media.KindImage), defaults.IngestLimit(media.KindAudio))
	}
	file, err := helper.ReadUpload(c, "file", limit)
	if err != nil {
		helper.RejectUpload(c, err, policy)
		return
	}

	kind := strings.TrimSpace(c.PostForm("kind"))
	if kind != "" && !allowedUploadKinds[kind] {
		helper.UnprocessableEntity(c, map[string][]string{"kind": {"Jenis unggahan tidak dikenal. Pilihan: cover, page, music, avatar, banner, wallpaper, icon, audio, image."}})
		return
	}

	var (
		url, key string
		rep      media.Report
		deduped  bool
	)
	if h.mediaRepo != nil {
		url, key, rep, deduped, err = h.storage.StoreProcessedDedup(
			c.Request.Context(), uploadPrefix, file.Filename, file.Declared, file.Bytes, policy,
			repositories.NewR2MediaDedupAdapter(h.mediaRepo),
			media.KindImage, media.KindAudio,
		)
	} else {
		url, key, rep, err = h.storage.StoreProcessed(
			c.Request.Context(), uploadPrefix, file.Filename, file.Declared, file.Bytes, policy,
			media.KindImage, media.KindAudio,
		)
	}
	if err != nil {
		if helper.IsRejectedUpload(err) {
			helper.RejectUpload(c, err, policy)
			return
		}
		helper.InternalError(c, "File gagal disimpan ke penyimpanan. Coba lagi ya.")
		return
	}

	helper.OK(c, "File diproses dan tersimpan", gin.H{
		"path":             key,
		"public_url":       url,
		"url":              url,
		"kind":             rep.Kind,
		"mime":             rep.MIME,
		"width":            rep.Width,
		"height":           rep.Height,
		"duration_seconds": rep.DurationSecs,
		"original_bytes":   rep.OriginalByte,
		"stored_bytes":     rep.StoredByte,
		"savings_percent":  rep.SavingsPercent(),
		"encoder":          rep.Encoder,
		"note":             rep.Note,
		"deduplicated":     deduped,
	})
}

// ownsEpisode true bila episode ada dan seri induknya milik userID.
func (h *UploadController) ownsEpisode(episodeID, userID uint64) bool {
	var count int64
	h.db.Table("cnt_episodes e").
		Joins("JOIN cnt_series s ON s.id = e.series_id").
		Where("e.id = ? AND s.author_id = ? AND e.deleted_at IS NULL", episodeID, userID).
		Count(&count)
	return count > 0
}

const classicEpisodeOwnerPredicate = "e.id = ? AND s.author_id = ? AND s.au_type = 'classic' AND e.deleted_at IS NULL"

func (h *UploadController) ownsClassicEpisode(episodeID, userID uint64) bool {
	var count int64
	h.db.Table("cnt_episodes e").
		Joins("JOIN cnt_series s ON s.id = e.series_id").
		Where(classicEpisodeOwnerPredicate, episodeID, userID).
		Count(&count)
	return count > 0
}

type pageResponse struct {
	ID        uint64 `gorm:"column:id"          json:"id"`
	ImagePath string `gorm:"column:image_path"  json:"image_path"`
	PageOrder int    `gorm:"column:page_order"  json:"page_order"`
	FileSize  int    `gorm:"-"                  json:"file_size"`
}

// ListPages: GET author/episodes/:id/pages.
func (h *UploadController) ListPages(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	if !h.ownsEpisode(episodeID, userID) {
		helper.Forbidden(c, "")
		return
	}
	if !h.ownsClassicEpisode(episodeID, userID) {
		helper.UnprocessableEntity(c, gin.H{"format": "Halaman visual hanya tersedia untuk episode AU Classic. Gunakan Studio AU Modern untuk episode ini."})
		return
	}

	rows := make([]pageResponse, 0)
	h.db.Table("cnt_pages").
		Select("id, image_url AS image_path, page_number AS page_order").
		Where("episode_id = ?", episodeID).
		Order("page_number ASC").Scan(&rows)

	helper.OK(c, "Pages fetched", rows)
}

type createPageRequest struct {
	ImagePath string `json:"image_path" binding:"required"`
	FileSize  int    `json:"file_size"`
}

// validImagePath memastikan path halaman berasal dari prefix halaman upload
// (episodes/ atau classic/), bukan skema asing atau path privat.
func validImagePath(p string) bool {
	if p == "" || len(p) > 512 {
		return false
	}
	if strings.Contains(p, "..") || strings.ContainsAny(p, "?#\\") {
		return false
	}
	// Skema apa pun ("https://", "javascript:", "data:") tidak diterima.
	if strings.Contains(p, "://") || strings.Contains(p, ":") {
		return false
	}
	if !strings.HasPrefix(p, uploadPrefix+"/") && !strings.HasPrefix(p, "classic/") {
		return false
	}
	return isImageKey(p)
}

// isImageKey menolak path musik sebagai halaman: hanya aset gambar yang boleh
// masuk cnt_pages.
func isImageKey(p string) bool {
	switch strings.ToLower(path.Ext(p)) {
	case ".jpg", ".jpeg", ".png", ".webp", ".gif", ".avif":
		return true
	}
	return false
}

// CreatePage: POST author/episodes/:id/pages → simpan metadata satu halaman.
func (h *UploadController) CreatePage(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	if !h.ownsEpisode(episodeID, userID) {
		helper.Forbidden(c, "")
		return
	}
	if !h.ownsClassicEpisode(episodeID, userID) {
		helper.UnprocessableEntity(c, gin.H{"format": "Halaman visual hanya tersedia untuk episode AU Classic. Gunakan Studio AU Modern untuk episode ini."})
		return
	}

	var req createPageRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if !validImagePath(req.ImagePath) {
		helper.UnprocessableEntity(c, gin.H{"image_path": "Path gambar tidak valid. Unggah file lewat halaman ini dulu ya."})
		return
	}

	// Halaman hanya boleh menunjuk ke objek yang benar-benar ada di bucket.
	// Metadata yang lebih dulu tersimpan daripada file-nya membuat pembaca
	// dapat 404 di tengah episode.
	contentType := mime.TypeByExtension(strings.ToLower(path.Ext(req.ImagePath)))
	if h.storage != nil {
		meta, headErr := h.storage.Head(c.Request.Context(), req.ImagePath)
		if headErr != nil {
			helper.UnprocessableEntity(c, gin.H{"image_path": "File halaman belum tersimpan penuh. Unggah ulang halaman ini ya."})
			return
		}
		if strings.HasPrefix(meta.ContentType, "image/") {
			contentType = meta.ContentType
		}
	}

	// The legacy endpoint keeps its response shape, but shares the native
	// transaction/position allocator so photo and Studio clients cannot race.
	rawDoc, _ := json.Marshal(map[string]any{"imageUrl": req.ImagePath, "caption": "", "effect": "none", "crop": map[string]float64{"x": 0, "y": 0, "zoom": 1}})
	norm, err := classic.ValidateAndNormalizePanel(c.Request.Context(), classic.PanelInput{Mode: "image", Skin: "upload_image", SourceKind: "upload", DocJSON: rawDoc}, nil)
	if err != nil {
		helper.UnprocessableEntity(c, gin.H{"image_path": "Gambar belum dapat dipakai. Unggah ulang halaman ini ya."})
		return
	}
	repo := repositories.NewClassicStudioRepository(h.db)
	panels, err := repo.CreateUploadSlides(c.Request.Context(), episodeID, []repositories.UploadSlideCreateSpec{{R2Key: req.ImagePath, MIME: contentType, DocJSON: norm.DocJSON, DocHash: norm.DocHash}})
	if errors.Is(err, repositories.ErrClassicPanelLimit) {
		helper.UnprocessableEntity(c, gin.H{"image_path": "Maksimal 100 halaman per episode, termasuk panel Studio yang belum dirender."})
		return
	}
	if err != nil || len(panels) != 1 || panels[0].PageID == nil {
		helper.InternalError(c, "gagal menyimpan halaman")
		return
	}
	h.invalidateSeriesForEpisode(episodeID)

	helper.Created(c, "Page created", gin.H{
		"page": gin.H{"id": *panels[0].PageID, "page_order": panels[0].Position},
	})
}

// DeletePage: DELETE author/pages/:id.
func (h *UploadController) DeletePage(c *gin.Context) {
	pageID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid page id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))

	// Cek kepemilikan lewat rantai page→episode→series.
	var count int64
	h.db.Table("cnt_pages p").
		Joins("JOIN cnt_episodes e ON e.id = p.episode_id").
		Joins("JOIN cnt_series s ON s.id = e.series_id").
		Where("p.id = ? AND s.author_id = ? AND s.au_type = 'classic' AND e.deleted_at IS NULL AND s.deleted_at IS NULL", pageID, userID).
		Count(&count)
	if count == 0 {
		helper.Forbidden(c, "")
		return
	}

	var pageMeta struct {
		EpisodeID uint64 `gorm:"column:episode_id"`
		ImageURL  string `gorm:"column:image_url"`
	}
	if err := h.db.Table("cnt_pages").Select("episode_id, image_url").Where("id = ?", pageID).Take(&pageMeta).Error; err != nil {
		helper.NotFound(c, "Halaman tidak ditemukan.")
		return
	}
	repo := repositories.NewClassicStudioRepository(h.db)
	panels, err := repo.ListPanels(c.Request.Context(), pageMeta.EpisodeID)
	if err != nil {
		helper.InternalError(c, "gagal memuat halaman")
		return
	}
	panelUID := ""
	for _, panel := range panels {
		if panel.PageID != nil && *panel.PageID == pageID {
			panelUID = panel.PanelUID
			break
		}
	}
	if panelUID == "" {
		helper.NotFound(c, "Halaman tidak ditemukan.")
		return
	}
	oldKey, err := repo.DeletePanel(c.Request.Context(), panelUID, pageMeta.EpisodeID)
	if errors.Is(err, repositories.ErrClassicNotFound) {
		helper.NotFound(c, "Halaman sudah dihapus. Muat ulang daftar halaman.")
		return
	}
	if err != nil {
		helper.InternalError(c, "gagal menghapus halaman")
		return
	}
	if oldKey != "" {
		pageMeta.ImageURL = oldKey
	}
	if cleanKey := strings.TrimSpace(pageMeta.ImageURL); cleanKey != "" && h.mediaRepo != nil {
		var remaining int64
		refErr := h.db.Raw(`
			SELECT
				(SELECT COUNT(*) FROM cnt_pages p JOIN cnt_episodes e ON e.id = p.episode_id WHERE e.deleted_at IS NULL AND p.image_url = ?) +
				(SELECT COUNT(*) FROM classic_panels cp JOIN cnt_episodes e ON e.id = cp.episode_id WHERE e.deleted_at IS NULL AND cp.render_r2_key = ?) +
				(SELECT COUNT(*) FROM classic_series_assets WHERE r2_key = ?)
		`, cleanKey, cleanKey, cleanKey).Scan(&remaining).Error

		shouldRelease := refErr == nil && remaining == 0
		if refErr == nil && !shouldRelease {
			if obj, fErr := h.mediaRepo.FindByKey(c.Request.Context(), cleanKey); fErr == nil && obj != nil && int64(obj.RefCount) > remaining {
				shouldRelease = true
			}
		}
		if shouldRelease {
			h.releaseMediaRef(c.Request.Context(), cleanKey)
		}
	}
	h.invalidateSeriesForEpisode(pageMeta.EpisodeID)
	helper.NoContent(c, "Page deleted")
}

func (h *UploadController) releaseMediaRef(ctx context.Context, r2Key string) {
	if h.mediaRepo == nil || strings.TrimSpace(r2Key) == "" {
		return
	}
	_, _, _ = h.mediaRepo.ReleaseRef(ctx, strings.TrimSpace(r2Key), 24*time.Hour)
}

type reorderPageItem struct {
	ID    uint64 `json:"id"`
	Order int    `json:"order"`
}

type reorderRequest struct {
	Pages []reorderPageItem `json:"pages"`
}

var errInvalidReorderPages = errors.New("daftar halaman tidak sesuai dengan episode ini")

// Legacy photo clients order only rendered pages. Preserve pending panel slots
// and translate that request into a full native order, with one ordinal writer.
func classicPanelOrderForPages(panels []models.ClassicPanel, pages []reorderPageItem) ([]string, error) {
	byPage := make(map[uint64]string, len(pages))
	for _, panel := range panels {
		if panel.PageID != nil {
			if _, exists := byPage[*panel.PageID]; exists {
				return nil, errInvalidReorderPages
			}
			byPage[*panel.PageID] = panel.PanelUID
		}
	}
	if len(byPage) != len(pages) {
		return nil, errInvalidReorderPages
	}
	ordered := append([]reorderPageItem(nil), pages...)
	sort.Slice(ordered, func(i, j int) bool { return ordered[i].Order < ordered[j].Order })
	pageUIDs := make([]string, 0, len(ordered))
	seen := map[uint64]bool{}
	for _, page := range ordered {
		uid, found := byPage[page.ID]
		if !found || seen[page.ID] {
			return nil, errInvalidReorderPages
		}
		seen[page.ID] = true
		pageUIDs = append(pageUIDs, uid)
	}
	result := make([]string, 0, len(panels))
	idx := 0
	for _, panel := range panels {
		uid := panel.PanelUID
		if panel.PageID != nil {
			uid = pageUIDs[idx]
			idx++
		}
		result = append(result, uid)
	}
	return result, nil
}

func validateReorderPagesRequest(req reorderRequest, maxPages int) ([]uint64, error) {
	if len(req.Pages) == 0 {
		return nil, errors.New("daftar halaman tidak boleh kosong")
	}
	if len(req.Pages) > maxPages {
		return nil, fmt.Errorf("maksimal %d halaman per episode", maxPages)
	}
	ids := make([]uint64, 0, len(req.Pages))
	seenIDs := make(map[uint64]bool, len(req.Pages))
	seenOrders := make(map[int]bool, len(req.Pages))
	for _, p := range req.Pages {
		if p.ID == 0 || seenIDs[p.ID] {
			return nil, errors.New("id halaman tidak valid atau duplikat")
		}
		if p.Order < 1 || p.Order > maxPages || seenOrders[p.Order] {
			return nil, fmt.Errorf("urutan halaman harus unik antara 1 sampai %d", maxPages)
		}
		seenIDs[p.ID] = true
		seenOrders[p.Order] = true
		ids = append(ids, p.ID)
	}
	return ids, nil
}

// ReorderPages: PATCH author/episodes/:id/reorder → set ulang page_number.
func (h *UploadController) ReorderPages(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	if !h.ownsEpisode(episodeID, userID) {
		helper.Forbidden(c, "")
		return
	}
	if !h.ownsClassicEpisode(episodeID, userID) {
		helper.UnprocessableEntity(c, gin.H{"format": "Halaman visual hanya tersedia untuk episode AU Classic. Gunakan Studio AU Modern untuk episode ini."})
		return
	}

	var req reorderRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	_, err = validateReorderPagesRequest(req, maxPagesPerEpisode)
	if err != nil {
		helper.UnprocessableEntity(c, gin.H{"pages": err.Error()})
		return
	}

	repo := repositories.NewClassicStudioRepository(h.db)
	panels, err := repo.ListPanels(c.Request.Context(), episodeID)
	if err != nil {
		helper.InternalError(c, "gagal memuat urutan halaman")
		return
	}
	orderedUIDs, err := classicPanelOrderForPages(panels, req.Pages)
	if err == nil {
		_, err = repo.ReorderPanels(c.Request.Context(), episodeID, orderedUIDs)
		if errors.Is(err, repositories.ErrClassicInvalidReorder) {
			err = errInvalidReorderPages
		}
	}
	if errors.Is(err, errInvalidReorderPages) {
		helper.UnprocessableEntity(c, gin.H{"pages": err.Error()})
		return
	}
	if err != nil {
		helper.InternalError(c, "gagal menyusun ulang halaman")
		return
	}
	h.invalidateSeriesForEpisode(episodeID)
	helper.NoContent(c, "Pages reordered")
}

// allowedUploadKinds membatasi nilai field kind pada unggahan.
var allowedUploadKinds = map[string]bool{"cover": true, "page": true, "music": true, "avatar": true, "banner": true, "wallpaper": true, "icon": true, "audio": true, "image": true}
