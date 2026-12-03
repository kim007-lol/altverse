package admin

import (
	"fmt"
	"strconv"
	"time"

	"aureader/backend/controllers"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/pkg/r2"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type UserController struct {
	db                    *gorm.DB
	notifSvc              services.NotificationService
	storage               *r2.Client
	masterlistInvalidator func(seriesID uint64)
}

func NewUserController(db *gorm.DB, notif ...services.NotificationService) *UserController {
	var ns services.NotificationService
	if len(notif) > 0 {
		ns = notif[0]
	}
	return &UserController{db: db, notifSvc: ns}
}

// WithStorage attaches an optional R2 client for hard-deleting media assets on account deletion.
func (h *UserController) WithStorage(storage *r2.Client) *UserController {
	h.storage = storage
	return h
}

// SetMasterlistInvalidator attaches a cache invalidator for deleted author series masterlists.
func (h *UserController) SetMasterlistInvalidator(fn func(seriesID uint64)) {
	h.masterlistInvalidator = fn
}

// ListUsers returns a paginated, searchable list of all users.
// Query params: page, per_page, search (name/email), role (reader|author|admin), pro (active|free)
func (h *UserController) ListUsers(c *gin.Context) {
	page, perPage := controllers.PaginationParams(c)
	search := c.Query("search")
	role := c.Query("role")
	pro := c.Query("pro")

	type userRow struct {
		ID              uint64     `gorm:"column:id"               json:"id"`
		Name            string     `gorm:"column:name"             json:"name"`
		Username        *string    `gorm:"column:username"         json:"username"`
		Email           string     `gorm:"column:email"            json:"email"`
		Role            string     `gorm:"column:role"             json:"role"`
		AvatarURL       *string    `gorm:"column:avatar_url"       json:"avatar_url"`
		Coins           int        `gorm:"column:coins"            json:"coins"`
		Level           int        `gorm:"column:level"            json:"level"`
		AuthorProUntil  *time.Time `gorm:"column:author_pro_until" json:"author_pro_until"`
		IsAuthorPro     bool       `gorm:"column:is_author_pro"    json:"is_author_pro"`
		Status          string     `gorm:"column:status"           json:"status"`
		CreatedAt       time.Time  `gorm:"column:created_at"       json:"created_at"`
		DeletedAt       *time.Time `gorm:"column:deleted_at"       json:"deleted_at,omitempty"`
		BannedUntil     *time.Time `gorm:"column:banned_until" json:"banned_until"`
		AccountErasedAt *time.Time `gorm:"column:account_erased_at" json:"account_erased_at"`
	}

	baseQuery := func() *gorm.DB {
		q := h.db.Table("usr_users")
		if search != "" {
			q = q.Where("name ILIKE ? OR email ILIKE ? OR username ILIKE ?", "%"+search+"%", "%"+search+"%", "%"+search+"%")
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
		Select(`id, name, username, email, role, avatar_url, coins, level, author_pro_until,
		        CASE WHEN author_pro_until IS NOT NULL AND author_pro_until > NOW() THEN TRUE ELSE FALSE END AS is_author_pro,
		        deleted_at, created_at, banned_until, account_erased_at,
		        CASE WHEN deleted_at IS NOT NULL OR account_erased_at IS NOT NULL THEN 'banned' WHEN banned_until > NOW() THEN 'suspended' ELSE 'active' END AS status`).
		Order("created_at DESC, id DESC").
		Offset((page - 1) * perPage).Limit(perPage).
		Scan(&rows)

	helper.Paginated(c, "Users fetched", rows, page, perPage, total)
}

// UpdateUserStatus suspends or restores a user by toggling deleted_at.
// Body: {"status": "active" | "banned"}
func (h *UserController) UpdateUserStatus(c *gin.Context) {
	userID := c.Param("id")
	id, err := strconv.ParseUint(userID, 10, 64)
	if err != nil || id == 0 {
		helper.BadRequest(c, "ID akun tidak valid.", nil)
		return
	}

	var body struct {
		Status      string     `json:"status" binding:"required"`
		BannedUntil *time.Time `json:"banned_until"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	if id == uint64(middleware.GetUserID(c)) {
		helper.BadRequest(c, "tidak bisa mengubah status akun sendiri", nil)
		return
	}

	banning := body.Status == "banned" || body.Status == "suspended"
	if body.Status != "active" && !banning {
		helper.BadRequest(c, "status must be active, banned, or suspended", nil)
		return
	}
	if body.Status == "suspended" && (body.BannedUntil == nil || !body.BannedUntil.After(time.Now())) {
		helper.BadRequest(c, "Pilih tanggal berakhir pemblokiran sementara yang masih akan datang.", nil)
		return
	}
	if body.Status != "suspended" && body.BannedUntil != nil {
		helper.BadRequest(c, "Batas waktu hanya digunakan untuk pemblokiran sementara.", nil)
		return
	}

	// Perubahan status dan pencabutan refresh token harus bersama: akun yang
	// di-ban tetapi refresh token-nya masih hidup bisa terus memperpanjang sesi.
	err = h.db.WithContext(c.Request.Context()).Transaction(func(tx *gorm.DB) error {
		return services.SetAccountModeration(tx, id, banning, body.BannedUntil)
	})
	if err != nil {
		if err == gorm.ErrRecordNotFound {
			helper.NotFound(c, "user not found")
			return
		}
		if app, ok := err.(*errorhandler.AppError); ok {
			helper.BadRequest(c, app.Message, nil)
			return
		}
		helper.InternalError(c, "Status akun belum dapat diperbarui. Silakan coba lagi.")
		return
	}

	middleware.NotifySessionRevoked(id)
	helper.OK(c, "Status akun diperbarui", gin.H{"user_id": userID, "status": body.Status, "banned_until": body.BannedUntil})
}

// UpdateAuthorPro mengatur masa aktif Author Pro secara manual oleh admin
// (POST /admin/users/:id/author-pro, body: {"days": 30} atau {"until_date": "2027-12-31"}).
func (h *UserController) UpdateAuthorPro(c *gin.Context) {
	userID := c.Param("id")
	var body struct {
		Days      int     `json:"days"`
		UntilDate *string `json:"until_date"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	var until *time.Time
	if body.UntilDate != nil && *body.UntilDate != "" {
		if t, err := time.Parse(time.RFC3339, *body.UntilDate); err == nil {
			until = &t
		} else if t, err := time.Parse("2006-01-02", *body.UntilDate); err == nil {
			t = t.Add(23*time.Hour + 59*time.Minute + 59*time.Second)
			until = &t
		}
	} else if body.Days > 0 {
		t := time.Now().AddDate(0, 0, body.Days)
		until = &t
	}

	var res *gorm.DB
	if until != nil {
		// Otomatis promosikan pembaca menjadi author bila diberi Author Pro
		res = h.db.Exec("UPDATE usr_users SET author_pro_until = ?, role = CASE WHEN role = 'reader' THEN 'author' ELSE role END WHERE id = ?", until, userID)
	} else {
		res = h.db.Exec("UPDATE usr_users SET author_pro_until = NULL WHERE id = ?", userID)
	}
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
			if until != nil {
				durLabel := fmt.Sprintf("%d hari", days)
				if days >= 3650 || (days == 0 && body.UntilDate != nil) {
					if days >= 3650 {
						durLabel = "Lifetime (Selamanya)"
					} else {
						durLabel = fmt.Sprintf("hingga %s", until.Format("02 Jan 2006"))
					}
				}
				_, _ = h.notifSvc.Create(services.CreateNotificationInput{
					UserID: uid,
					Type:   "announcement",
					Title:  "Author Pro Diaktifkan!",
					Body:   fmt.Sprintf("Akses Author Pro (%s) telah diaktifkan untuk akunmu oleh Admin Altverse. Nikmati kuota AU Modern tanpa batas dan potongan 0%%!", durLabel),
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
		ID              uint64     `gorm:"column:id"               json:"id"`
		Name            string     `gorm:"column:name"             json:"name"`
		Email           string     `gorm:"column:email"            json:"email"`
		Role            string     `gorm:"column:role"             json:"role"`
		AvatarURL       *string    `gorm:"column:avatar_url"       json:"avatar_url"`
		PenName         *string    `gorm:"column:pen_name"         json:"pen_name"`
		Coins           int        `gorm:"column:coins"            json:"coins"`
		Level           int        `gorm:"column:level"            json:"level"`
		ExpPoints       int        `gorm:"column:exp_points"       json:"exp_points"`
		AuthorTier      string     `gorm:"column:author_tier"      json:"author_tier"`
		AuthorProUntil  *time.Time `gorm:"column:author_pro_until" json:"author_pro_until"`
		IsAuthorPro     bool       `gorm:"column:is_author_pro"    json:"is_author_pro"`
		Status          string     `gorm:"column:status"           json:"status"`
		CreatedAt       time.Time  `gorm:"column:created_at"       json:"created_at"`
		DeletedAt       *time.Time `gorm:"column:deleted_at"       json:"deleted_at,omitempty"`
		BannedUntil     *time.Time `gorm:"column:banned_until" json:"banned_until"`
		AccountErasedAt *time.Time `gorm:"column:account_erased_at" json:"account_erased_at"`
		SeriesCount     int64      `gorm:"column:series_count"     json:"series_count"`
	}

	var row userDetail
	h.db.Raw(`
		SELECT u.*,
		       CASE WHEN u.author_pro_until IS NOT NULL AND u.author_pro_until > NOW() THEN TRUE ELSE FALSE END AS is_author_pro,
		       CASE WHEN u.deleted_at IS NOT NULL OR u.account_erased_at IS NOT NULL THEN 'banned' WHEN u.banned_until > NOW() THEN 'suspended' ELSE 'active' END AS status,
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

// DeleteUser permanently deletes a non-admin user and all owned works/data.
func (h *UserController) DeleteUser(c *gin.Context) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		helper.BadRequest(c, "ID akun tidak valid.", nil)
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

	actorID := uint64(middleware.GetUserID(c))
	if actorID == id {
		helper.BadRequest(c, "tidak bisa menghapus akun sendiri", nil)
		return
	}
	if !services.ParseAdminDeleteConfirmation(body.Confirmation) {
		helper.BadRequest(c, "Ketik HAPUS atau DELETE untuk mengonfirmasi penghapusan permanen.", nil)
		return
	}

	res, err := services.AdminDeleteUser(c.Request.Context(), h.db, actorID, id, body.Confirmation, services.AdminDeleteOptions{
		Storage:              h.storage,
		InvalidateMasterlist: h.masterlistInvalidator,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	helper.OK(c, "User permanently deleted", res)
}
