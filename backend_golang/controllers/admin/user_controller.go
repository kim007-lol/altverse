package admin

import (
	"fmt"
	"strconv"
	"time"

	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type UserController struct {
	db       *gorm.DB
	notifSvc services.NotificationService
}

func NewUserController(db *gorm.DB, notif ...services.NotificationService) *UserController {
	var ns services.NotificationService
	if len(notif) > 0 {
		ns = notif[0]
	}
	return &UserController{db: db, notifSvc: ns}
}

// ListUsers returns a paginated, searchable list of all users.
// Query params: page, per_page, search (name/email), role (reader|author|admin), pro (active|free)
func (h *UserController) ListUsers(c *gin.Context) {
	page, perPage := controllers.PaginationParams(c)
	search := c.Query("search")
	role := c.Query("role")
	pro := c.Query("pro")

	type userRow struct {
		ID             uint64     `gorm:"column:id"               json:"id"`
		Name           string     `gorm:"column:name"             json:"name"`
		Email          string     `gorm:"column:email"            json:"email"`
		Role           string     `gorm:"column:role"             json:"role"`
		AvatarURL      *string    `gorm:"column:avatar_url"       json:"avatar_url"`
		Coins          int        `gorm:"column:coins"            json:"coins"`
		Level          int        `gorm:"column:level"            json:"level"`
		AuthorProUntil *time.Time `gorm:"column:author_pro_until" json:"author_pro_until"`
		IsAuthorPro    bool       `gorm:"column:is_author_pro"    json:"is_author_pro"`
		Status         string     `gorm:"column:status"           json:"status"`
		CreatedAt      time.Time  `gorm:"column:created_at"       json:"created_at"`
		DeletedAt      *time.Time `gorm:"column:deleted_at"       json:"deleted_at,omitempty"`
	}

	baseQuery := func() *gorm.DB {
		q := h.db.Table("usr_users")
		if search != "" {
			q = q.Where("name ILIKE ? OR email ILIKE ?", "%"+search+"%", "%"+search+"%")
		}
		if role != "" {
			q = q.Where("role = ?", role)
		}
		switch pro {
		case "active":
			q = q.Where("author_pro_until IS NOT NULL AND author_pro_until > NOW()")
		case "free":
			q = q.Where("author_pro_until IS NULL OR author_pro_until <= NOW()")
		}
		return q
	}

	var total int64
	baseQuery().Count(&total)

	var rows []userRow
	// Daftar user admin di-pagination dengan OFFSET, jadi ORDER BY wajib ditutup
	// kolom unik. created_at saja tidak cukup: dua user bisa terdaftar pada
	// timestamp yang sama dan bergeser antar halaman.
	baseQuery().
		Select(`id, name, email, role, avatar_url, coins, level, author_pro_until,
		        CASE WHEN author_pro_until IS NOT NULL AND author_pro_until > NOW() THEN TRUE ELSE FALSE END AS is_author_pro,
		        deleted_at, created_at,
		        CASE WHEN deleted_at IS NOT NULL THEN 'banned' ELSE 'active' END AS status`).
		Order("created_at DESC, id DESC").
		Offset((page - 1) * perPage).Limit(perPage).
		Scan(&rows)

	helper.Paginated(c, "Users fetched", rows, page, perPage, total)
}

// UpdateUserStatus suspends or restores a user by toggling deleted_at.
// Body: {"status": "active" | "banned"}
func (h *UserController) UpdateUserStatus(c *gin.Context) {
	userID := c.Param("id")

	var body struct {
		Status string `json:"status" binding:"required"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	if userID == strconv.FormatUint(uint64(middleware.GetUserID(c)), 10) {
		helper.BadRequest(c, "tidak bisa mengubah status akun sendiri", nil)
		return
	}

	banning := body.Status == "banned" || body.Status == "suspended"
	if body.Status != "active" && !banning {
		helper.BadRequest(c, "status must be active, banned, or suspended", nil)
		return
	}

	// Perubahan status dan pencabutan refresh token harus bersama: akun yang
	// di-ban tetapi refresh token-nya masih hidup bisa terus memperpanjang sesi.
	err := h.db.Transaction(func(tx *gorm.DB) error {
		var res *gorm.DB
		if banning {
			res = tx.Exec("UPDATE usr_users SET deleted_at = ? WHERE id = ? AND deleted_at IS NULL", time.Now(), userID)
		} else {
			res = tx.Exec("UPDATE usr_users SET deleted_at = NULL WHERE id = ?", userID)
		}
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			// Mungkin statusnya sudah sama; bedakan dari user yang tidak ada.
			var count int64
			if err := tx.Table("usr_users").Where("id = ?", userID).Count(&count).Error; err != nil {
				return err
			}
			if count == 0 {
				return gorm.ErrRecordNotFound
			}
		}
		if banning {
			return tx.Exec("DELETE FROM usr_refresh_tokens WHERE user_id = ?", userID).Error
		}
		return nil
	})
	if err != nil {
		if err == gorm.ErrRecordNotFound {
			helper.NotFound(c, "user not found")
			return
		}
		helper.InternalError(c, "failed to update user status")
		return
	}

	helper.OK(c, "User status updated", gin.H{"user_id": userID, "status": body.Status})
}

// UpdateAuthorPro mengatur masa aktif Author Pro secara manual oleh admin
// (POST /admin/users/:id/author-pro, body: {"days": 30} atau {"days": 0}).
func (h *UserController) UpdateAuthorPro(c *gin.Context) {
	userID := c.Param("id")
	var body struct {
		Days int `json:"days"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	var until *time.Time
	if body.Days > 0 {
		t := time.Now().AddDate(0, 0, body.Days)
		until = &t
	}
	res := h.db.Exec("UPDATE usr_users SET author_pro_until = ? WHERE id = ?", until, userID)
	if res.Error != nil {
		helper.InternalError(c, "failed to update author pro")
		return
	}
	if res.RowsAffected == 0 {
		helper.NotFound(c, "user not found")
		return
	}
	if uid, parseErr := strconv.ParseUint(userID, 10, 64); parseErr == nil && h.notifSvc != nil {
		days := body.Days
		helper.SafeGo("admin-author-pro-notif", func() {
			if days > 0 {
				durLabel := fmt.Sprintf("%d hari", days)
				if days >= 3650 {
					durLabel = "Lifetime (Selamanya)"
				}
				_, _ = h.notifSvc.Create(services.CreateNotificationInput{
					UserID: uid,
					Type:   "announcement",
					Title:  "Author Pro Diaktifkan!",
					Body:   fmt.Sprintf("Langganan Author Pro (%s) telah diaktifkan untuk akunmu. Nikmati kuota AU Modern tanpa batas dan potongan 0%%!", durLabel),
					Data:   map[string]any{"category": "author_pro_activated", "days": days},
				})
			} else {
				_, _ = h.notifSvc.Create(services.CreateNotificationInput{
					UserID: uid,
					Type:   "announcement",
					Title:  "Status Author Pro Berakhir",
					Body:   "Masa aktif Author Pro akunmu telah dinonaktifkan oleh admin.",
					Data:   map[string]any{"category": "author_pro_deactivated"},
				})
			}
		})
	}
	helper.OK(c, "Author Pro updated", gin.H{
		"user_id":          userID,
		"author_pro_until": until,
		"is_author_pro":    until != nil,
	})
}

// GetUserDetail returns full profile data for a single user.
func (h *UserController) GetUserDetail(c *gin.Context) {
	userID := c.Param("id")

	type userDetail struct {
		ID             uint64     `gorm:"column:id"               json:"id"`
		Name           string     `gorm:"column:name"             json:"name"`
		Email          string     `gorm:"column:email"            json:"email"`
		Role           string     `gorm:"column:role"             json:"role"`
		AvatarURL      *string    `gorm:"column:avatar_url"       json:"avatar_url"`
		PenName        *string    `gorm:"column:pen_name"         json:"pen_name"`
		Coins          int        `gorm:"column:coins"            json:"coins"`
		Level          int        `gorm:"column:level"            json:"level"`
		ExpPoints      int        `gorm:"column:exp_points"       json:"exp_points"`
		AuthorTier     string     `gorm:"column:author_tier"      json:"author_tier"`
		AuthorProUntil *time.Time `gorm:"column:author_pro_until" json:"author_pro_until"`
		IsAuthorPro    bool       `gorm:"column:is_author_pro"    json:"is_author_pro"`
		Status         string     `gorm:"column:status"           json:"status"`
		CreatedAt      time.Time  `gorm:"column:created_at"       json:"created_at"`
		DeletedAt      *time.Time `gorm:"column:deleted_at"       json:"deleted_at,omitempty"`
		SeriesCount    int64      `gorm:"column:series_count"     json:"series_count"`
	}

	var row userDetail
	h.db.Raw(`
		SELECT u.*,
		       CASE WHEN u.author_pro_until IS NOT NULL AND u.author_pro_until > NOW() THEN TRUE ELSE FALSE END AS is_author_pro,
		       CASE WHEN u.deleted_at IS NOT NULL THEN 'banned' ELSE 'active' END AS status,
		       (SELECT COUNT(*) FROM cnt_series s WHERE s.author_id = u.id AND s.deleted_at IS NULL) AS series_count
		FROM usr_users u
		WHERE u.id = ?
	`, userID).Scan(&row)

	if row.ID == 0 {
		helper.NotFound(c, "user not found")
		return
	}

	helper.OK(c, "User detail fetched", row)
}
