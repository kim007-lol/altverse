package admin

import (
	"errors"
	"fmt"
	"strconv"
	"time"

	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/pkg/r2"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type ContentController struct {
	db                    *gorm.DB
	notifSvc              services.NotificationService
	storage               *r2.Client
	masterlistInvalidator func(seriesID uint64)
}

func NewContentController(db *gorm.DB, notif ...services.NotificationService) *ContentController {
	var ns services.NotificationService
	if len(notif) > 0 {
		ns = notif[0]
	}
	return &ContentController{db: db, notifSvc: ns}
}

// WithStorage attaches an optional R2 client for hard-deleting content media assets.
func (h *ContentController) WithStorage(storage *r2.Client) *ContentController {
	h.storage = storage
	return h
}

// SetMasterlistInvalidator attaches a cache invalidator for deleted series/episodes.
func (h *ContentController) SetMasterlistInvalidator(fn func(seriesID uint64)) {
	h.masterlistInvalidator = fn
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

// GetSeriesDetail returns full moderation metadata and episode breakdown for one series.
func (h *ContentController) GetSeriesDetail(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	type seriesDetail struct {
		ID          uint64     `gorm:"column:id"           json:"id"`
		Title       string     `gorm:"column:title"        json:"title"`
		Slug        string     `gorm:"column:slug"         json:"slug"`
		Synopsis    *string    `gorm:"column:synopsis"     json:"synopsis"`
		AuthorID    uint64     `gorm:"column:author_id"    json:"author_id"`
		AuthorName  string     `gorm:"column:author_name"  json:"author_name"`
		AuthorEmail string     `gorm:"column:author_email" json:"author_email"`
		Type        string     `gorm:"column:type"         json:"type"`
		AUType      string     `gorm:"column:au_type"      json:"au_type"`
		AgeRating   string     `gorm:"column:age_rating"   json:"age_rating"`
		CoverURL    *string    `gorm:"column:cover_url"    json:"cover_url"`
		Status      string     `gorm:"column:status"       json:"status"`
		TotalViews  int64      `gorm:"column:total_views"  json:"total_views"`
		TotalLikes  int64      `gorm:"column:total_likes"  json:"total_likes"`
		CreatedAt   time.Time  `gorm:"column:created_at"   json:"created_at"`
		UpdatedAt   time.Time  `gorm:"column:updated_at"   json:"updated_at"`
		DeletedAt   *time.Time `gorm:"column:deleted_at"   json:"deleted_at"`
	}
	var series seriesDetail
	res := h.db.Table("cnt_series s").
		Joins("LEFT JOIN usr_users u ON u.id = s.author_id").
		Select(`s.id, s.title, s.slug, s.synopsis, s.author_id, COALESCE(u.name, '') AS author_name,
		        COALESCE(u.email, '') AS author_email, s.type, s.au_type, COALESCE(s.age_rating, 'all') AS age_rating,
		        s.cover_url, s.status, s.total_views, s.total_likes, s.created_at, s.updated_at, s.deleted_at`).
		Where("s.id = ?", seriesID).
		Take(&series)
	if res.Error != nil {
		if errors.Is(res.Error, gorm.ErrRecordNotFound) {
			helper.NotFound(c, "series not found")
			return
		}
		helper.InternalError(c, "failed to load series detail")
		return
	}

	type epRow struct {
		ID            uint64     `gorm:"column:id"             json:"id"`
		EpisodeNumber float64    `gorm:"column:episode_number" json:"episode_number"`
		Title         string     `gorm:"column:title"          json:"title"`
		Status        string     `gorm:"column:status"         json:"status"`
		PriceCoins    int        `gorm:"column:price_coins"    json:"coin_price"`
		TotalViews    int64      `gorm:"column:total_views"    json:"total_views"`
		PagesCount    int64      `gorm:"column:pages_count"    json:"pages_count"`
		PublishedAt   *time.Time `gorm:"column:published_at"   json:"published_at"`
		CreatedAt     time.Time  `gorm:"column:created_at"     json:"created_at"`
		DeletedAt     *time.Time `gorm:"column:deleted_at"     json:"deleted_at"`
	}
	episodes := make([]epRow, 0)
	h.db.Table("cnt_episodes e").
		Select(`e.id, e.episode_number, e.title, e.status, e.price_coins, e.total_views,
		        (SELECT COUNT(*) FROM cnt_pages p WHERE p.episode_id = e.id) AS pages_count,
		        e.published_at, e.created_at, e.deleted_at`).
		Where("e.series_id = ?", seriesID).
		Order("e.episode_number ASC, e.id ASC").
		Scan(&episodes)

	helper.OK(c, "Series detail fetched", gin.H{
		"series":   series,
		"episodes": episodes,
	})
}

// DeleteSeries permanently removes a series, all child episodes, and unreferenced R2 objects.
func (h *ContentController) DeleteSeries(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || seriesID == 0 {
		helper.BadRequest(c, "ID series tidak valid.", nil)
		return
	}

	var body struct {
		Confirmation string `json:"confirmation" binding:"required"`
		Reason       string `json:"reason"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if !services.ParseAdminDeleteConfirmation(body.Confirmation) {
		helper.BadRequest(c, "Ketik HAPUS atau DELETE untuk mengonfirmasi penghapusan permanen.", nil)
		return
	}

	res, err := services.AdminDeleteSeries(c.Request.Context(), h.db, seriesID, body.Confirmation, services.AdminDeleteOptions{
		Storage:              h.storage,
		InvalidateMasterlist: h.masterlistInvalidator,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	helper.OK(c, "Series permanently deleted", res)
}

// DeleteEpisode permanently removes a single episode, updates parent totals, and cleans R2 objects.
func (h *ContentController) DeleteEpisode(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || episodeID == 0 {
		helper.BadRequest(c, "ID episode tidak valid.", nil)
		return
	}

	var body struct {
		Confirmation string `json:"confirmation" binding:"required"`
		Reason       string `json:"reason"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if !services.ParseAdminDeleteConfirmation(body.Confirmation) {
		helper.BadRequest(c, "Ketik HAPUS atau DELETE untuk mengonfirmasi penghapusan permanen.", nil)
		return
	}

	res, err := services.AdminDeleteEpisode(c.Request.Context(), h.db, episodeID, body.Confirmation, services.AdminDeleteOptions{
		Storage:              h.storage,
		InvalidateMasterlist: h.masterlistInvalidator,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	helper.OK(c, "Episode permanently deleted", res)
}
