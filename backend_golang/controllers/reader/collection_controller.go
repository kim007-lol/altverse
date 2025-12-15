package reader

import (
	"strconv"

	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/accountstate"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// CollectionController mengelola koleksi seri milik reader (buat, lihat, hapus,
// tambah/hapus seri). Semua operasi di-scope ke user yang login.
type CollectionController struct {
	db *gorm.DB
}

func NewCollectionController(db *gorm.DB) *CollectionController {
	return &CollectionController{db: db}
}

// List: GET reader/collections → daftar koleksi + jumlah seri + cover terbaru.
// Opsional: ?series_id=N menandai apakah seri tersebut sudah ada di tiap koleksi.
func (h *CollectionController) List(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	seriesFilter, _ := strconv.ParseUint(c.Query("series_id"), 10, 64)

	type row struct {
		ID             uint64  `gorm:"column:id"              json:"id"`
		Name           string  `gorm:"column:name"            json:"name"`
		Description    *string `gorm:"column:description"     json:"description"`
		SeriesCount    int     `gorm:"column:series_count"    json:"series_count"`
		CoverURL       *string `gorm:"column:cover_url"       json:"cover_url"`
		ContainsSeries bool    `gorm:"-"                      json:"contains_series"`
	}
	rows := make([]row, 0)
	h.db.Raw(`
		SELECT c.id, c.name, c.description,
		       (SELECT COUNT(*) FROM soc_collection_series cs JOIN cnt_series s ON s.id = cs.series_id
		        WHERE cs.collection_id = c.id AND s.deleted_at IS NULL AND s.status <> 'draft' AND `+accountstate.SeriesAuthorSQL("s")+`) AS series_count,
		       (SELECT s.cover_url FROM soc_collection_series cs JOIN cnt_series s ON s.id = cs.series_id
		        WHERE cs.collection_id = c.id AND s.deleted_at IS NULL AND s.status <> 'draft' AND `+accountstate.SeriesAuthorSQL("s")+`
		        ORDER BY cs.created_at DESC LIMIT 1) AS cover_url
		FROM soc_collections c
		WHERE c.user_id = ?
		ORDER BY c.created_at DESC
	`, userID).Scan(&rows)

	if seriesFilter > 0 && len(rows) > 0 {
		colIDs := make([]uint64, 0, len(rows))
		for _, r := range rows {
			colIDs = append(colIDs, r.ID)
		}
		var matchedIDs []uint64
		h.db.Table("soc_collection_series").
			Where("collection_id IN ? AND series_id = ?", colIDs, seriesFilter).
			Pluck("collection_id", &matchedIDs)
		matched := make(map[uint64]bool, len(matchedIDs))
		for _, id := range matchedIDs {
			matched[id] = true
		}
		for i := range rows {
			rows[i].ContainsSeries = matched[rows[i].ID]
		}
	}

	helper.OK(c, "Collections fetched", gin.H{"data": rows})
}

type createCollectionRequest struct {
	Name        string `json:"name" binding:"required,min=1,max=255"`
	Description string `json:"description"`
}

// Create: POST reader/collections.
func (h *CollectionController) Create(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))

	var req createCollectionRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	col := models.Collection{UserID: userID, Name: req.Name}
	if req.Description != "" {
		col.Description = &req.Description
	}
	if err := h.db.Create(&col).Error; err != nil {
		helper.InternalError(c, "gagal membuat koleksi")
		return
	}

	helper.Created(c, "Collection created", gin.H{
		"id": col.ID, "name": col.Name, "description": col.Description,
	})
}

// owns memastikan koleksi milik user.
func (h *CollectionController) owns(colID, userID uint64) bool {
	var count int64
	h.db.Table("soc_collections").
		Where("id = ? AND user_id = ?", colID, userID).Count(&count)
	return count > 0
}

// Detail: GET reader/collections/:id → koleksi + daftar seri di dalamnya.
func (h *CollectionController) Detail(c *gin.Context) {
	colID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid collection id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))

	var col models.Collection
	if err := h.db.Where("id = ? AND user_id = ?", colID, userID).First(&col).Error; err != nil {
		helper.NotFound(c, "Koleksi tidak ditemukan")
		return
	}

	type seriesRow struct {
		ID       uint64  `gorm:"column:id"        json:"id"`
		Slug     *string `gorm:"column:slug"      json:"slug"`
		Title    string  `gorm:"column:title"     json:"title"`
		CoverURL *string `gorm:"column:cover_url" json:"cover_url"`
		AuType   string  `gorm:"column:au_type"   json:"au_type"`
	}
	series := make([]seriesRow, 0)
	h.db.Raw(`
		SELECT s.id, s.slug, s.title, s.cover_url, s.au_type
		FROM soc_collection_series cs
		JOIN cnt_series s ON s.id = cs.series_id AND s.deleted_at IS NULL
		WHERE cs.collection_id = ? AND s.status <> 'draft' AND `+accountstate.SeriesAuthorSQL("s")+`
		ORDER BY cs.created_at DESC
	`, colID).Scan(&series)

	helper.OK(c, "Collection fetched", gin.H{
		"id":          col.ID,
		"name":        col.Name,
		"description": col.Description,
		"series":      series,
	})
}

type updateCollectionRequest struct {
	Name        string  `json:"name" binding:"required,min=1,max=255"`
	Description *string `json:"description"`
}

// Update: PUT reader/collections/:id -> ubah nama/deskripsi folder koleksi.
func (h *CollectionController) Update(c *gin.Context) {
	colID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid collection id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	if !h.owns(colID, userID) {
		helper.Forbidden(c, "")
		return
	}

	var req updateCollectionRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	updates := map[string]any{"name": req.Name}
	if req.Description != nil {
		updates["description"] = req.Description
	}
	if err := h.db.Model(&models.Collection{}).
		Where("id = ? AND user_id = ?", colID, userID).
		Updates(updates).Error; err != nil {
		helper.InternalError(c, "gagal memperbarui koleksi")
		return
	}

	helper.OK(c, "Collection updated", gin.H{
		"id":          colID,
		"name":        req.Name,
		"description": req.Description,
	})
}

// Delete: DELETE reader/collections/:id (cascade menghapus relasi seri).
func (h *CollectionController) Delete(c *gin.Context) {
	colID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid collection id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	if !h.owns(colID, userID) {
		helper.Forbidden(c, "")
		return
	}
	if err := h.db.Delete(&models.Collection{}, colID).Error; err != nil {
		helper.InternalError(c, "gagal menghapus koleksi")
		return
	}
	helper.NoContent(c, "Collection deleted")
}

type addSeriesRequest struct {
	SeriesID uint64 `json:"series_id" binding:"required"`
}

// AddSeries: POST reader/collections/:id/series.
func (h *CollectionController) AddSeries(c *gin.Context) {
	colID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid collection id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	if !h.owns(colID, userID) {
		helper.Forbidden(c, "")
		return
	}

	var req addSeriesRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	// Idempoten: kalau seri sudah ada, jangan gagal.
	var visible int64
	if err := h.db.Table("cnt_series").Where("id = ? AND deleted_at IS NULL AND status <> 'draft'", req.SeriesID).
		Where(accountstate.SeriesAuthorSQL("cnt_series")).Count(&visible).Error; err != nil {
		helper.InternalError(c, "Seri belum dapat diperiksa. Silakan coba lagi.")
		return
	}
	if visible != 1 {
		helper.NotFound(c, "Seri tidak tersedia.")
		return
	}
	link := models.CollectionSeries{CollectionID: colID, SeriesID: req.SeriesID}
	if err := h.db.Where(link).FirstOrCreate(&link).Error; err != nil {
		helper.InternalError(c, "gagal menambah seri ke koleksi")
		return
	}
	helper.OK(c, "Series added to collection", nil)
}

// RemoveSeries: DELETE reader/collections/:id/series/:seriesId.
func (h *CollectionController) RemoveSeries(c *gin.Context) {
	colID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid collection id", nil)
		return
	}
	seriesID, err := strconv.ParseUint(c.Param("seriesId"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	if !h.owns(colID, userID) {
		helper.Forbidden(c, "")
		return
	}

	if err := h.db.Where("collection_id = ? AND series_id = ?", colID, seriesID).
		Delete(&models.CollectionSeries{}).Error; err != nil {
		helper.InternalError(c, "gagal menghapus seri dari koleksi")
		return
	}
	helper.NoContent(c, "Series removed from collection")
}
