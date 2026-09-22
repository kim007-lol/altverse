package reader

import (
	"strconv"

	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"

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

// List: GET reader/collections → daftar koleksi + jumlah seri.
func (h *CollectionController) List(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))

	type row struct {
		ID          uint64  `gorm:"column:id"          json:"id"`
		Name        string  `gorm:"column:name"        json:"name"`
		Description *string `gorm:"column:description" json:"description"`
		SeriesCount int     `gorm:"column:series_count" json:"series_count"`
	}
	rows := make([]row, 0)
	h.db.Raw(`
		SELECT c.id, c.name, c.description,
		       (SELECT COUNT(*) FROM soc_collection_series cs WHERE cs.collection_id = c.id) AS series_count
		FROM soc_collections c
		WHERE c.user_id = ?
		ORDER BY c.created_at DESC
	`, userID).Scan(&rows)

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
		Title    string  `gorm:"column:title"     json:"title"`
		CoverURL *string `gorm:"column:cover_url" json:"cover_url"`
	}
	series := make([]seriesRow, 0)
	h.db.Raw(`
		SELECT s.id, s.title, s.cover_url
		FROM soc_collection_series cs
		JOIN cnt_series s ON s.id = cs.series_id AND s.deleted_at IS NULL
		WHERE cs.collection_id = ?
		ORDER BY cs.created_at DESC
	`, colID).Scan(&series)

	helper.OK(c, "Collection fetched", gin.H{
		"id":          col.ID,
		"name":        col.Name,
		"description": col.Description,
		"series":      series,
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
