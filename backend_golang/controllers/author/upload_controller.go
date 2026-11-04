package author

import (
	"log"
	"path"
	"strconv"
	"strings"

	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// UploadController menangani unggah aset episode (halaman gambar + musik) dan
// CRUD halaman. Upload berjalan lewat server, bukan presign langsung ke R2,
// supaya setiap file lebih dulu melewati pkg/media: tipe sniff dari byte, batas
// ukuran dari admin, lalu kompresi/transcode. Hasilnya, tidak ada aset episode
// yang masuk bucket dalam bentuk mentah.
type UploadController struct {
	storage *r2.Client
	db      *gorm.DB
}

func NewUploadController(storage *r2.Client, db *gorm.DB) *UploadController {
	return &UploadController{storage: storage, db: db}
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
	return gin.H{
		"max_image_mb":            s.MaxImageMB,
		"max_audio_mb":            s.MaxAudioMB,
		"max_image_bytes":         p.MaxImageBytes,
		"max_audio_bytes":         p.MaxAudioBytes,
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

	// Satu plafon ingest untuk kedua jenis file: tipe baruKnown setelah byte
	// dibaca, jadi batas per-kind ditegakkan di media.Process.
	ingest := policy.IngestLimit(media.KindImage)
	if audio := policy.IngestLimit(media.KindAudio); audio > ingest {
		ingest = audio
	}

	file, err := helper.ReadUpload(c, "file", ingest)
	if err != nil {
		helper.RejectUpload(c, err, policy)
		return
	}

	url, key, rep, err := h.storage.StoreProcessed(
		c.Request.Context(), uploadPrefix, file.Filename, file.Declared, file.Bytes, policy,
		media.KindImage, media.KindAudio,
	)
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

	rows := make([]pageResponse, 0)
	h.db.Table("cnt_pages").
		Select("id, image_url AS image_path, page_number AS page_order").
		Where("episode_id = ?", episodeID).
		Order("page_number ASC").Scan(&rows)

	helper.OK(c, "Pages fetched", gin.H{"data": rows})
}

type createPageRequest struct {
	ImagePath string `json:"image_path" binding:"required"`
	FileSize  int    `json:"file_size"`
}

// validImagePath memastikan path halaman berasal dari alur upload kita: key
// relatif di dalam prefix episodes/, bukan URL dengan skema asing. Tanpa ini,
// klien bisa menyimpan "javascript:..." atau URL domain penyerang ke
// cnt_pages.image_url, yang lalu dirender ke pembaca.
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
	if !strings.HasPrefix(p, uploadPrefix+"/") {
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
		Where("p.id = ? AND s.author_id = ?", pageID, userID).
		Count(&count)
	if count == 0 {
		helper.Forbidden(c, "")
		return
	}

	// Ambil key-nya lebih dulu supaya objek R2 bisa ikut dihapus: baris metadata
	// yang hilang sementara file-nya tertinggal menumpuk biaya storage dan
	// tidak bisa ditemukan lagi.
	var imageURL string
	h.db.Table("cnt_pages").Select("image_url").Where("id = ?", pageID).Scan(&imageURL)

	if err := h.db.Table("cnt_pages").Where("id = ?", pageID).Delete(nil).Error; err != nil {
		helper.InternalError(c, "gagal menghapus halaman")
		return
	}

	if h.storage != nil && validImagePath(imageURL) {
		if delErr := h.storage.Delete(c.Request.Context(), imageURL); delErr != nil {
			log.Printf("[UPLOAD] gagal menghapus objek halaman %s: %v", imageURL, delErr)
		}
	}
	helper.NoContent(c, "Page deleted")
}

type reorderRequest struct {
	Pages []struct {
		ID    uint64 `json:"id"`
		Order int    `json:"order"`
	} `json:"pages"`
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

	var req reorderRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	// page_number unik per (episode, number); untuk menghindari bentrok UNIQUE
	// saat menukar urutan, offset dulu ke ruang angka besar lalu set final.
	err = h.db.Transaction(func(tx *gorm.DB) error {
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
	if err != nil {
		helper.InternalError(c, "gagal menyusun ulang halaman")
		return
	}
	helper.NoContent(c, "Pages reordered")
}
