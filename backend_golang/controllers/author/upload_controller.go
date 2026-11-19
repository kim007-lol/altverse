package author

import (
	"context"
	"errors"
	"fmt"
	"path"
	"strconv"
	"strings"
	"time"

	"aureader/backend/helper"
	"aureader/backend/middleware"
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

	var existing int64
	h.db.Table("cnt_pages").Where("episode_id = ?", episodeID).Count(&existing)
	if existing >= maxPagesPerEpisode {
		helper.UnprocessableEntity(c, gin.H{"image_path": "Maksimal 100 halaman per episode."})
		return
	}

	// Halaman hanya boleh menunjuk ke objek yang benar-benar ada di bucket.
	// Metadata yang lebih dulu tersimpan daripada file-nya membuat pembaca
	// dapat 404 di tengah episode.
	if h.storage != nil {
		if _, headErr := h.storage.Head(c.Request.Context(), req.ImagePath); headErr != nil {
			helper.UnprocessableEntity(c, gin.H{"image_path": "File halaman belum tersimpan penuh. Unggah ulang halaman ini ya."})
			return
		}
	}

	// Urutan halaman baru = MAX(page_number)+1 dalam episode tsb.
	var nextOrder int
	h.db.Table("cnt_pages").
		Select("COALESCE(MAX(page_number), 0) + 1").
		Where("episode_id = ?", episodeID).Scan(&nextOrder)

	type pageInsert struct {
		ID         uint64 `gorm:"column:id;primaryKey"`
		EpisodeID  uint64 `gorm:"column:episode_id"`
		PageNumber int    `gorm:"column:page_number"`
		ImageURL   string `gorm:"column:image_url"`
	}
	row := pageInsert{EpisodeID: episodeID, PageNumber: nextOrder, ImageURL: req.ImagePath}
	if err := h.db.Table("cnt_pages").Create(&row).Error; err != nil {
		helper.InternalError(c, "gagal menyimpan halaman")
		return
	}
	h.invalidateSeriesForEpisode(episodeID)

	helper.Created(c, "Page created", gin.H{
		"page": gin.H{"id": row.ID, "page_order": row.PageNumber},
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
		Where("p.id = ? AND s.author_id = ? AND s.au_type = 'classic'", pageID, userID).
		Count(&count)
	if count == 0 {
		helper.Forbidden(c, "")
		return
	}

	var pageMeta struct {
		EpisodeID  uint64  `gorm:"column:episode_id"`
		ImageURL   string  `gorm:"column:image_url"`
		PageNumber int     `gorm:"column:page_number"`
		PanelID    *uint64 `gorm:"column:panel_id"`
	}
	if err := h.db.Transaction(func(tx *gorm.DB) error {
		if e := tx.Table("cnt_pages").Select("episode_id, image_url, page_number, panel_id").Where("id = ?", pageID).Take(&pageMeta).Error; e != nil {
			return e
		}
		if e := tx.Table("cnt_pages").Where("id = ?", pageID).Delete(nil).Error; e != nil {
			return e
		}
		// Hapus panel Classic yang tertaut ke halaman ini agar panel terhapus
		// tidak tertinggal dalam status stale dan menghalangi publish / hidup lagi.
		var linkedPanels []struct {
			ID       uint64 `gorm:"column:id"`
			Position int    `gorm:"column:position"`
		}
		if pageMeta.PanelID != nil && *pageMeta.PanelID > 0 {
			_ = tx.Table("classic_panels").Select("id, position").
				Where("episode_id = ? AND (page_id = ? OR id = ?)", pageMeta.EpisodeID, pageID, *pageMeta.PanelID).
				Find(&linkedPanels).Error
		} else {
			_ = tx.Table("classic_panels").Select("id, position").
				Where("episode_id = ? AND page_id = ?", pageMeta.EpisodeID, pageID).
				Find(&linkedPanels).Error
		}
		if len(linkedPanels) > 0 {
			ids := make([]uint64, len(linkedPanels))
			for i, lp := range linkedPanels {
				ids[i] = lp.ID
			}
			if e := tx.Table("classic_panels").Where("id IN ?", ids).Delete(nil).Error; e != nil {
				return e
			}
			// Renumber panel posisi secara padat setelah penghapusan.
			var remPanels []uint64
			if e := tx.Table("classic_panels").Where("episode_id = ?", pageMeta.EpisodeID).
				Order("position ASC, id ASC").Pluck("id", &remPanels).Error; e != nil {
				return e
			}
			const offset = 100000
			if len(remPanels) > 0 {
				if e := tx.Exec("UPDATE classic_panels SET position = position + ? WHERE episode_id = ?", offset, pageMeta.EpisodeID).Error; e != nil {
					return e
				}
				for idx, pid := range remPanels {
					if e := tx.Table("classic_panels").Where("id = ?", pid).Update("position", idx+1).Error; e != nil {
						return e
					}
				}
			}
		}
		// Rapikan urutan page_number agar berurutan 1..N dan sinkron dengan studio.
		var remPages []uint64
		if e := tx.Table("cnt_pages").Where("episode_id = ?", pageMeta.EpisodeID).
			Order("page_number ASC, id ASC").Pluck("id", &remPages).Error; e != nil {
			return e
		}
		const pageOffset = 100000
		if len(remPages) > 0 {
			if e := tx.Exec("UPDATE cnt_pages SET page_number = page_number + ? WHERE episode_id = ?", pageOffset, pageMeta.EpisodeID).Error; e != nil {
				return e
			}
			for idx, pid := range remPages {
				if e := tx.Table("cnt_pages").Where("id = ?", pid).Update("page_number", idx+1).Error; e != nil {
					return e
				}
			}
		}
		return nil
	}); err != nil {
		helper.InternalError(c, "gagal menghapus halaman")
		return
	}

	if cleanKey := strings.TrimSpace(pageMeta.ImageURL); cleanKey != "" && h.mediaRepo != nil {
		var remaining int64
		_ = h.db.Raw(`
			SELECT
				(SELECT COUNT(*) FROM cnt_pages p JOIN cnt_episodes e ON e.id = p.episode_id WHERE e.deleted_at IS NULL AND p.image_url = ?) +
				(SELECT COUNT(*) FROM classic_panels cp JOIN cnt_episodes e ON e.id = cp.episode_id WHERE e.deleted_at IS NULL AND cp.render_r2_key = ?) +
				(SELECT COUNT(*) FROM classic_series_assets WHERE r2_key = ?)
		`, cleanKey, cleanKey, cleanKey).Scan(&remaining).Error

		shouldRelease := remaining == 0
		if !shouldRelease {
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
	ids, err := validateReorderPagesRequest(req, maxPagesPerEpisode)
	if err != nil {
		helper.UnprocessableEntity(c, gin.H{"pages": err.Error()})
		return
	}

	// page_number unik per (episode, number); untuk menghindari bentrok UNIQUE
	// saat menukar urutan, offset dulu ke ruang angka besar lalu set final.
	err = h.db.Transaction(func(tx *gorm.DB) error {
		var ownedCount int64
		if e := tx.Table("cnt_pages").
			Where("episode_id = ? AND id IN ?", episodeID, ids).
			Count(&ownedCount).Error; e != nil {
			return e
		}
		if ownedCount != int64(len(ids)) {
			return errInvalidReorderPages
		}
		const offset = 100000
		for _, p := range req.Pages {
			if e := tx.Table("cnt_pages").
				Where("id = ? AND episode_id = ?", p.ID, episodeID).
				Update("page_number", p.Order+offset).Error; e != nil {
				return e
			}
		}
		for _, p := range req.Pages {
			if e := tx.Table("cnt_pages").
				Where("id = ? AND episode_id = ?", p.ID, episodeID).
				Update("page_number", p.Order).Error; e != nil {
				return e
			}
		}
		return nil
	})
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
