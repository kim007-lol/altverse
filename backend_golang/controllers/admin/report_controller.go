package admin

import (
	"errors"
	"fmt"
	"strconv"
	"time"

	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type ReportController struct {
	db       *gorm.DB
	notifSvc services.NotificationService
}

var errSelfModeration = errors.New("cannot moderate own account")
var errReportAlreadyReviewed = errors.New("report already reviewed")

func NewReportController(db *gorm.DB, notif ...services.NotificationService) *ReportController {
	var ns services.NotificationService
	if len(notif) > 0 {
		ns = notif[0]
	}
	return &ReportController{db: db, notifSvc: ns}
}

// ListReports returns all community reports with reporter info, target content preview, and target owner.
// Query params: page, per_page, status (pending|resolved|dismissed)
func (h *ReportController) ListReports(c *gin.Context) {
	page, perPage := controllers.PaginationParams(c)
	status := c.Query("status")

	type reportRow struct {
		ID             uint64    `gorm:"column:id"               json:"id"`
		ReporterID     uint64    `gorm:"column:reporter_id"      json:"reporter_id"`
		ReporterName   string    `gorm:"column:reporter_name"    json:"reporter_name"`
		TargetType     string    `gorm:"column:target_type"      json:"target_type"`
		TargetID       uint64    `gorm:"column:target_id"        json:"target_id"`
		TargetPreview  string    `gorm:"column:target_preview"   json:"target_preview"`
		TargetUserID   uint64    `gorm:"column:target_user_id"   json:"target_user_id"`
		TargetUserName string    `gorm:"column:target_user_name" json:"target_user_name"`
		Reason         string    `gorm:"column:reason"           json:"reason"`
		Status         string    `gorm:"column:status"           json:"status"`
		CreatedAt      time.Time `gorm:"column:created_at"       json:"created_at"`
	}

	baseQuery := func() *gorm.DB {
		q := h.db.Table("soc_reports r").
			Joins("LEFT JOIN usr_users u ON u.id = r.reporter_id")
		if status != "" {
			q = q.Where("r.status = ?", status)
		}
		return q
	}

	var total int64
	baseQuery().Count(&total)

	var rows []reportRow
	// Tiebreaker unik `r.id DESC` mencegah report berpindah posisi antar halaman
	// bila created_at-nya identik. Preview konten dan pemilik target diambil
	// hanya untuk baris pada halaman aktif.
	baseQuery().
		Select(`r.id, r.reporter_id, COALESCE(u.name, 'User #' || r.reporter_id) AS reporter_name,
		        r.target_type, r.target_id, r.reason, r.status, r.created_at,
		        CASE r.target_type
		          WHEN 'series' THEN COALESCE((SELECT s.title || ' [' || s.status || CASE WHEN s.deleted_at IS NOT NULL THEN ' • TAKEDOWN' ELSE '' END || ']' FROM cnt_series s WHERE s.id = r.target_id), '[Series #' || r.target_id || ' tidak ditemukan]')
		          WHEN 'episode' THEN COALESCE((SELECT 'Ep ' || e.episode_number || ': ' || e.title || ' (' || COALESCE(s.title, 'Series') || CASE WHEN e.deleted_at IS NOT NULL THEN ' • DIHAPUS' ELSE '' END || ')' FROM cnt_episodes e LEFT JOIN cnt_series s ON s.id = e.series_id WHERE e.id = r.target_id), '[Episode #' || r.target_id || ' tidak ditemukan]')
		          WHEN 'comment' THEN COALESCE((SELECT '"' || LEFT(c.content, 180) || '"' FROM soc_comments c WHERE c.id = r.target_id), '[Komentar #' || r.target_id || ' sudah dihapus]')
		          WHEN 'panel_comment' THEN COALESCE((SELECT LEFT(c.body, 180) FROM classic_panel_comments c WHERE c.id = r.target_id AND c.deleted_at IS NULL), '[Komentar panel sudah dihapus]')
		          WHEN 'user' THEN COALESCE((SELECT u2.name || ' (' || u2.email || CASE WHEN u2.deleted_at IS NOT NULL THEN ' • BANNED' ELSE '' END || ')' FROM usr_users u2 WHERE u2.id = r.target_id), '[User #' || r.target_id || ' tidak ditemukan]')
		          ELSE r.target_type || ' #' || r.target_id
		        END AS target_preview,
		        CASE r.target_type
		          WHEN 'series' THEN COALESCE((SELECT s.author_id FROM cnt_series s WHERE s.id = r.target_id), 0)
		          WHEN 'episode' THEN COALESCE((SELECT s.author_id FROM cnt_episodes e JOIN cnt_series s ON s.id = e.series_id WHERE e.id = r.target_id), 0)
		          WHEN 'comment' THEN COALESCE((SELECT c.user_id FROM soc_comments c WHERE c.id = r.target_id), 0)
		          WHEN 'panel_comment' THEN COALESCE((SELECT c.user_id FROM classic_panel_comments c WHERE c.id = r.target_id), 0)
		          WHEN 'user' THEN r.target_id
		          ELSE 0
		        END AS target_user_id,
		        CASE r.target_type
		          WHEN 'series' THEN COALESCE((SELECT u2.name FROM cnt_series s JOIN usr_users u2 ON u2.id = s.author_id WHERE s.id = r.target_id), '')
		          WHEN 'episode' THEN COALESCE((SELECT u2.name FROM cnt_episodes e JOIN cnt_series s ON s.id = e.series_id JOIN usr_users u2 ON u2.id = s.author_id WHERE e.id = r.target_id), '')
		          WHEN 'comment' THEN COALESCE((SELECT u2.name FROM soc_comments c JOIN usr_users u2 ON u2.id = c.user_id WHERE c.id = r.target_id), '')
		          WHEN 'panel_comment' THEN COALESCE((SELECT u2.name FROM classic_panel_comments c JOIN usr_users u2 ON u2.id = c.user_id WHERE c.id = r.target_id), '')
		          WHEN 'user' THEN COALESCE((SELECT u2.name FROM usr_users u2 WHERE u2.id = r.target_id), '')
		          ELSE ''
		        END AS target_user_name`).
		Order("r.created_at DESC, r.id DESC").
		Offset((page - 1) * perPage).Limit(perPage).
		Scan(&rows)

	helper.Paginated(c, "Reports fetched", rows, page, perPage, total)
}

// ResolveReport updates a report's status and optionally executes a real moderation
// action ("delete_target" to remove/takedown the reported content, or "ban_user"
// to suspend the offending account + revoke sessions + remove the content).
// Body: {"status": "resolved" | "dismissed", "action"?: "none" | "delete_target" | "ban_user"}
func (h *ReportController) ResolveReport(c *gin.Context) {
	reportID := c.Param("id")

	var body struct {
		Status string `json:"status" binding:"required"`
		Action string `json:"action"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if body.Status != "resolved" && body.Status != "dismissed" {
		helper.BadRequest(c, "status must be resolved or dismissed", nil)
		return
	}
	if body.Action != "" && body.Action != "none" && body.Action != "delete_target" && body.Action != "ban_user" {
		helper.BadRequest(c, "action must be none, delete_target, or ban_user", nil)
		return
	}
	if body.Status != "resolved" && body.Action != "" && body.Action != "none" {
		helper.BadRequest(c, "Laporan yang diabaikan tidak menjalankan tindakan moderasi.", nil)
		return
	}

	type repInfo struct {
		ID         uint64 `gorm:"column:id"`
		ReporterID uint64 `gorm:"column:reporter_id"`
		TargetType string `gorm:"column:target_type"`
		TargetID   uint64 `gorm:"column:target_id"`
		Reason     string `gorm:"column:reason"`
		Status     string `gorm:"column:status"`
	}
	var rep repInfo
	var targetOwnerID uint64
	var revokedID uint64

	err := h.db.WithContext(c.Request.Context()).Transaction(func(tx *gorm.DB) error {
		if err := tx.Table("soc_reports").
			Clauses(clause.Locking{Strength: "UPDATE"}).
			Select("id, reporter_id, target_type, target_id, reason, status").
			Where("id = ?", reportID).
			Take(&rep).Error; err != nil {
			return err
		}
		if rep.ID == 0 {
			return gorm.ErrRecordNotFound
		}
		if rep.Status != "pending" {
			return errReportAlreadyReviewed
		}

		// Cari pemilik konten bila diperlukan untuk tindakan moderasi atau notifikasi
		switch rep.TargetType {
		case "series":
			if err := tx.Raw("SELECT author_id FROM cnt_series WHERE id = ?", rep.TargetID).Scan(&targetOwnerID).Error; err != nil {
				return err
			}
		case "episode":
			if err := tx.Raw("SELECT s.author_id FROM cnt_episodes e JOIN cnt_series s ON s.id = e.series_id WHERE e.id = ?", rep.TargetID).Scan(&targetOwnerID).Error; err != nil {
				return err
			}
		case "comment":
			if err := tx.Raw("SELECT user_id FROM soc_comments WHERE id = ?", rep.TargetID).Scan(&targetOwnerID).Error; err != nil {
				return err
			}
		case "panel_comment":
			if err := tx.Raw("SELECT user_id FROM classic_panel_comments WHERE id = ?", rep.TargetID).Scan(&targetOwnerID).Error; err != nil {
				return err
			}
		case "user":
			targetOwnerID = rep.TargetID
		}
		if body.Action == "ban_user" || (body.Action == "delete_target" && rep.TargetType == "user") {
			if targetOwnerID == 0 {
				return gorm.ErrRecordNotFound
			}
			revokedID = targetOwnerID
			if revokedID == uint64(middleware.GetUserID(c)) {
				return errSelfModeration
			}
			// Account -> series ordering matches erasure and author writes.
			if err := services.SetAccountModeration(tx, revokedID, true, nil); err != nil {
				return err
			}
		}

		now := time.Now()
		if body.Action == "delete_target" || body.Action == "ban_user" {
			switch rep.TargetType {
			case "series":
				if err := tx.Exec("UPDATE cnt_series SET deleted_at = ? WHERE id = ? AND deleted_at IS NULL", now, rep.TargetID).Error; err != nil {
					return err
				}
			case "episode":
				if err := tx.Exec("UPDATE cnt_episodes SET deleted_at = ? WHERE id = ? AND deleted_at IS NULL", now, rep.TargetID).Error; err != nil {
					return err
				}
			case "comment":
				_ = tx.Exec("DELETE FROM soc_comment_likes WHERE comment_id = ?", rep.TargetID).Error
				if err := tx.Exec("DELETE FROM soc_comments WHERE id = ? OR parent_id = ?", rep.TargetID, rep.TargetID).Error; err != nil {
					return err
				}
			case "panel_comment":
				if err := tx.Exec("UPDATE classic_panel_comments SET deleted_at = ? WHERE id = ? AND deleted_at IS NULL", now, rep.TargetID).Error; err != nil {
					return err
				}
			case "user":
				revokedID = rep.TargetID
			}
		}

		return tx.Exec("UPDATE soc_reports SET status = ?, updated_at = ? WHERE id = ?",
			body.Status, now, rep.ID).Error
	})
	if err != nil {
		if errors.Is(err, errReportAlreadyReviewed) {
			helper.Conflict(c, "Laporan ini sudah ditinjau. Muat ulang daftar laporan.")
			return
		}
		if errors.Is(err, errSelfModeration) {
			helper.BadRequest(c, "Tidak bisa memblokir akun sendiri.", nil)
			return
		}
		if errors.Is(err, gorm.ErrRecordNotFound) {
			helper.NotFound(c, "report not found")
			return
		}
		helper.InternalError(c, "failed to resolve report")
		return
	}
	middleware.NotifySessionRevoked(revokedID)

	if h.notifSvc != nil {
		rInfo := rep
		ownerID := targetOwnerID
		action := body.Action
		status := body.Status
		helper.SafeGo("report-resolve-notification", func() {
			if rInfo.ReporterID > 0 && status == "resolved" {
				_, _ = h.notifSvc.Create(services.CreateNotificationInput{
					UserID: rInfo.ReporterID,
					Type:   "announcement",
					Title:  "Laporan Kamu Telah Ditindaklanjuti",
					Body:   fmt.Sprintf("Terima kasih! Laporanmu mengenai %s #%d telah ditinjau dan ditindaklanjuti oleh tim moderator.", rInfo.TargetType, rInfo.TargetID),
					Data:   map[string]any{"category": "moderation_notice", "report_id": rInfo.ID},
				})
			}
			if ownerID > 0 && (action == "delete_target" || action == "ban_user") {
				_, _ = h.notifSvc.Create(services.CreateNotificationInput{
					UserID: ownerID,
					Type:   "announcement",
					Title:  "Pemberitahuan Moderasi Konten",
					Body:   fmt.Sprintf("Konten %s #%d kamu telah diturunkan oleh moderator karena melanggar pedoman komunitas (%s).", rInfo.TargetType, rInfo.TargetID, rInfo.Reason),
					Data:   map[string]any{"category": "moderation_notice", "target_type": rInfo.TargetType, "target_id": rInfo.TargetID},
				})
			}
		})
	}

	helper.OK(c, "Report updated", gin.H{
		"report_id": rep.ID,
		"status":    body.Status,
		"action":    body.Action,
	})
}

// GetReportDetail returns full moderation context for a single report.
func (h *ReportController) GetReportDetail(c *gin.Context) {
	reportID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid report id", nil)
		return
	}
	type detailRow struct {
		ID                   uint64    `gorm:"column:id"               json:"id"`
		ReporterID           uint64    `gorm:"column:reporter_id"      json:"reporter_id"`
		ReporterName         string    `gorm:"column:reporter_name"    json:"reporter_name"`
		ReporterEmail        string    `gorm:"column:reporter_email"   json:"reporter_email"`
		TargetType           string    `gorm:"column:target_type"      json:"target_type"`
		TargetID             uint64    `gorm:"column:target_id"        json:"target_id"`
		TargetPreview        string    `gorm:"column:target_preview"   json:"target_preview"`
		TargetUserID         uint64    `gorm:"column:target_user_id"   json:"target_user_id"`
		TargetUserName       string    `gorm:"column:target_user_name" json:"target_user_name"`
		TargetUserEmail      string    `gorm:"column:target_user_email" json:"target_user_email"`
		Reason               string    `gorm:"column:reason"           json:"reason"`
		Status               string    `gorm:"column:status"           json:"status"`
		CreatedAt            time.Time `gorm:"column:created_at"       json:"created_at"`
		UpdatedAt            time.Time `gorm:"column:updated_at"       json:"updated_at"`
		ModernSourceType     string    `gorm:"column:modern_source_type" json:"modern_source_type,omitempty"`
		ExternalURL          *string   `gorm:"column:external_url" json:"external_url,omitempty"`
		ExternalDomain       string    `gorm:"-" json:"external_domain,omitempty"`
		ExternalReviewStatus string    `gorm:"column:external_review_status" json:"external_review_status,omitempty"`
		ExternalRevision     int64     `gorm:"column:external_revision" json:"external_revision,omitempty"`
	}
	var row detailRow
	res := h.db.Table("soc_reports r").
		Joins("LEFT JOIN usr_users u ON u.id = r.reporter_id").
		Joins("LEFT JOIN cnt_episodes reported_episode ON r.target_type = 'episode' AND reported_episode.id = r.target_id").
		Select(`r.id, r.reporter_id, COALESCE(u.name, 'User #' || r.reporter_id) AS reporter_name,
		        COALESCE(u.email, '') AS reporter_email,
		        r.target_type, r.target_id, r.reason, r.status, r.created_at, r.updated_at,
		        reported_episode.modern_source_type,
		        CASE WHEN reported_episode.modern_source_type = 'external_link' THEN reported_episode.external_url ELSE NULL END AS external_url,
		        reported_episode.external_review_status,reported_episode.external_revision,
		        CASE r.target_type
		          WHEN 'series' THEN COALESCE((SELECT s.title || ' [' || s.status || CASE WHEN s.deleted_at IS NOT NULL THEN ' • TAKEDOWN' ELSE '' END || ']' FROM cnt_series s WHERE s.id = r.target_id), '[Series #' || r.target_id || ' tidak ditemukan]')
		          WHEN 'episode' THEN COALESCE((SELECT 'Ep ' || e.episode_number || ': ' || e.title || ' (' || COALESCE(s.title, 'Series') || CASE WHEN e.deleted_at IS NOT NULL THEN ' • DIHAPUS' ELSE '' END || ')' FROM cnt_episodes e LEFT JOIN cnt_series s ON s.id = e.series_id WHERE e.id = r.target_id), '[Episode #' || r.target_id || ' tidak ditemukan]')
		          WHEN 'comment' THEN COALESCE((SELECT '"' || c.content || '"' FROM soc_comments c WHERE c.id = r.target_id), '[Komentar #' || r.target_id || ' sudah dihapus]')
		          WHEN 'panel_comment' THEN COALESCE((SELECT c.body FROM classic_panel_comments c WHERE c.id = r.target_id AND c.deleted_at IS NULL), '[Komentar panel sudah dihapus]')
		          WHEN 'user' THEN COALESCE((SELECT u2.name || ' (' || u2.email || CASE WHEN u2.deleted_at IS NOT NULL THEN ' • BANNED' ELSE '' END || ')' FROM usr_users u2 WHERE u2.id = r.target_id), '[User #' || r.target_id || ' tidak ditemukan]')
		          ELSE r.target_type || ' #' || r.target_id
		        END AS target_preview,
		        CASE r.target_type
		          WHEN 'series' THEN COALESCE((SELECT s.author_id FROM cnt_series s WHERE s.id = r.target_id), 0)
		          WHEN 'episode' THEN COALESCE((SELECT s.author_id FROM cnt_episodes e JOIN cnt_series s ON s.id = e.series_id WHERE e.id = r.target_id), 0)
		          WHEN 'comment' THEN COALESCE((SELECT c.user_id FROM soc_comments c WHERE c.id = r.target_id), 0)
		          WHEN 'panel_comment' THEN COALESCE((SELECT c.user_id FROM classic_panel_comments c WHERE c.id = r.target_id), 0)
		          WHEN 'user' THEN r.target_id
		          ELSE 0
		        END AS target_user_id,
		        CASE r.target_type
		          WHEN 'series' THEN COALESCE((SELECT u2.name FROM cnt_series s JOIN usr_users u2 ON u2.id = s.author_id WHERE s.id = r.target_id), '')
		          WHEN 'episode' THEN COALESCE((SELECT u2.name FROM cnt_episodes e JOIN cnt_series s ON s.id = e.series_id JOIN usr_users u2 ON u2.id = s.author_id WHERE e.id = r.target_id), '')
		          WHEN 'comment' THEN COALESCE((SELECT u2.name FROM soc_comments c JOIN usr_users u2 ON u2.id = c.user_id WHERE c.id = r.target_id), '')
		          WHEN 'panel_comment' THEN COALESCE((SELECT u2.name FROM classic_panel_comments c JOIN usr_users u2 ON u2.id = c.user_id WHERE c.id = r.target_id), '')
		          WHEN 'user' THEN COALESCE((SELECT u2.name FROM usr_users u2 WHERE u2.id = r.target_id), '')
		          ELSE ''
		        END AS target_user_name,
		        CASE r.target_type
		          WHEN 'series' THEN COALESCE((SELECT u2.email FROM cnt_series s JOIN usr_users u2 ON u2.id = s.author_id WHERE s.id = r.target_id), '')
		          WHEN 'episode' THEN COALESCE((SELECT u2.email FROM cnt_episodes e JOIN cnt_series s ON s.id = e.series_id JOIN usr_users u2 ON u2.id = s.author_id WHERE e.id = r.target_id), '')
		          WHEN 'comment' THEN COALESCE((SELECT u2.email FROM soc_comments c JOIN usr_users u2 ON u2.id = c.user_id WHERE c.id = r.target_id), '')
		          WHEN 'panel_comment' THEN COALESCE((SELECT u2.email FROM classic_panel_comments c JOIN usr_users u2 ON u2.id = c.user_id WHERE c.id = r.target_id), '')
		          WHEN 'user' THEN COALESCE((SELECT u2.email FROM usr_users u2 WHERE u2.id = r.target_id), '')
		          ELSE ''
		        END AS target_user_email`).
		Where("r.id = ?", reportID).
		Take(&row)
	if res.Error != nil {
		if errors.Is(res.Error, gorm.ErrRecordNotFound) {
			helper.NotFound(c, "report not found")
			return
		}
		helper.InternalError(c, "failed to load report detail")
		return
	}
	if row.TargetType == "episode" && row.ModernSourceType == "external_link" && row.ExternalURL != nil {
		if target, err := services.NormalizeExternalURL(*row.ExternalURL); err == nil {
			row.ExternalDomain = target.Hostname()
		}
	} else {
		row.ExternalURL = nil
	}
	helper.OK(c, "Report detail fetched", gin.H{"report": row})
}
