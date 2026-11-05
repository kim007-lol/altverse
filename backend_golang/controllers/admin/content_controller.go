package admin

import (
	"fmt"
	"time"

	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type ContentController struct {
	db       *gorm.DB
	notifSvc services.NotificationService
}

func NewContentController(db *gorm.DB, notif ...services.NotificationService) *ContentController {
	var ns services.NotificationService
	if len(notif) > 0 {
		ns = notif[0]
	}
	return &ContentController{db: db, notifSvc: ns}
}

// ListSeries returns all series for admin review with author info.
// Query params: page, per_page, search, status (published|ongoing|completed|hiatus|draft|taken_down), au_type (classic|modern)
func (h *ContentController) ListSeries(c *gin.Context) {
	page, perPage := controllers.PaginationParams(c)
	search := c.Query("search")
	status := c.Query("status")
	auType := c.Query("au_type")

	type seriesRow struct {
		ID         uint64     `gorm:"column:id"           json:"id"`
		Title      string     `gorm:"column:title"        json:"title"`
		AuthorID   uint64     `gorm:"column:author_id"    json:"author_id"`
		AuthorName string     `gorm:"column:author_name"  json:"author_name"`
		Type       string     `gorm:"column:type"         json:"type"`
		AUType     string     `gorm:"column:au_type"      json:"au_type"`
		CoverURL   *string    `gorm:"column:cover_url"    json:"cover_url"`
		Status     string     `gorm:"column:status"       json:"status"`
		TotalViews int64      `gorm:"column:total_views"  json:"total_views"`
		TotalLikes int        `gorm:"column:total_likes"  json:"total_likes"`
		EpCount    int64      `gorm:"column:ep_count"     json:"ep_count"`
		CreatedAt  time.Time  `gorm:"column:created_at"   json:"created_at"`
		DeletedAt  *time.Time `gorm:"column:deleted_at"   json:"deleted_at"`
	}

	// Filter diterapkan pada tabel cnt_series (+ usr_users bila ada pencarian).
	// Menghindari LEFT JOIN cnt_episodes + GROUP BY pada seluruh tabel agar
	// COUNT dan ORDER BY + LIMIT selalu berjalan lewat Index Scan O(perPage).
	baseQuery := func() *gorm.DB {
		q := h.db.Table("cnt_series s").
			Joins("LEFT JOIN usr_users u ON u.id = s.author_id")

		if search != "" {
			q = q.Where("s.title ILIKE ? OR u.name ILIKE ?", "%"+search+"%", "%"+search+"%")
		}
		if auType == "classic" || auType == "modern" {
			q = q.Where("s.au_type = ?", auType)
		}
		switch status {
		case "taken_down":
			q = q.Where("s.deleted_at IS NOT NULL")
		case "published":
			// "published" pada UI admin memetakan karya yang tayang aktif (ongoing/completed)
			// karena enum cnt_series_status adalah ('draft', 'ongoing', 'completed', 'hiatus').
			q = q.Where("s.status IN ('ongoing', 'completed') AND s.deleted_at IS NULL")
		case "draft", "ongoing", "completed", "hiatus":
			q = q.Where("s.status = ? AND s.deleted_at IS NULL", status)
		}
		return q
	}

	var total int64
	baseQuery().Count(&total)

	var rows []seriesRow
	// Agregasi jumlah episode dan total views hanya dieksekusi untuk 20 baris
	// seri yang tampil di halaman aktif menggunakan indeks idx_cnt_episodes_series_status_num.
	baseQuery().
		Select(`s.id, s.title, s.author_id, COALESCE(u.name, '') AS author_name, s.type, s.au_type, s.cover_url, s.status,
		        COALESCE((SELECT SUM(e.total_views) FROM cnt_episodes e WHERE e.series_id = s.id AND e.deleted_at IS NULL), 0) AS total_views,
		        s.total_likes,
		        (SELECT COUNT(*) FROM cnt_episodes e WHERE e.series_id = s.id AND e.deleted_at IS NULL) AS ep_count,
		        s.created_at, s.deleted_at`).
		Order("s.created_at DESC, s.id DESC").
		Offset((page - 1) * perPage).Limit(perPage).
		Scan(&rows)

	helper.Paginated(c, "Content fetched", rows, page, perPage, total)
}

// TakedownSeries soft-deletes a series (hides from all readers).
func (h *ContentController) TakedownSeries(c *gin.Context) {
	seriesID := c.Param("id")
	now := time.Now()
	result := h.db.Exec("UPDATE cnt_series SET deleted_at = ? WHERE id = ? AND deleted_at IS NULL", now, seriesID)
	if result.RowsAffected == 0 {
		helper.NotFound(c, "series not found or already taken down")
		return
	}
	if h.notifSvc != nil {
		sID := seriesID
		helper.SafeGo("series-takedown-notif", func() {
			var info struct {
				AuthorID uint64 `gorm:"column:author_id"`
				Title    string `gorm:"column:title"`
			}
			h.db.Table("cnt_series").Select("author_id, title").Where("id = ?", sID).Scan(&info)
			if info.AuthorID > 0 {
				_, _ = h.notifSvc.Create(services.CreateNotificationInput{
					UserID: info.AuthorID,
					Type:   "announcement",
					Title:  "Series Diturunkan oleh Moderator",
					Body:   fmt.Sprintf("Karya \"%s\" telah di-takedown sementara oleh tim moderator. Hubungi Admin bila membutuhkan klarifikasi.", info.Title),
					Data:   map[string]any{"category": "moderation_notice", "series_id": sID},
				})
			}
		})
	}
	helper.OK(c, "Series taken down", gin.H{"series_id": seriesID})
}

// RestoreSeries reverses a takedown.
func (h *ContentController) RestoreSeries(c *gin.Context) {
	seriesID := c.Param("id")
	h.db.Exec("UPDATE cnt_series SET deleted_at = NULL WHERE id = ?", seriesID)
	if h.notifSvc != nil {
		sID := seriesID
		helper.SafeGo("series-restore-notif", func() {
			var info struct {
				AuthorID uint64 `gorm:"column:author_id"`
				Title    string `gorm:"column:title"`
			}
			h.db.Table("cnt_series").Select("author_id, title").Where("id = ?", sID).Scan(&info)
			if info.AuthorID > 0 {
				_, _ = h.notifSvc.Create(services.CreateNotificationInput{
					UserID: info.AuthorID,
					Type:   "announcement",
					Title:  "Series Dipulihkan!",
					Body:   fmt.Sprintf("Karya \"%s\" telah dipulihkan oleh Admin dan kini tampil kembali untuk pembaca.", info.Title),
					Data:   map[string]any{"category": "moderation_notice", "series_id": sID},
				})
			}
		})
	}
	helper.OK(c, "Series restored", gin.H{"series_id": seriesID})
}
