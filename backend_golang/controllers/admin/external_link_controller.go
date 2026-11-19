package admin

import (
	"net/http"
	"strconv"
	"strings"
	"unicode/utf8"

	"aureader/backend/controllers"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/models"
	"aureader/backend/services"
	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type ExternalLinkController struct {
	db      *gorm.DB
	checker services.ExternalLinkChecker
}

func NewExternalLinkController(db *gorm.DB, checker services.ExternalLinkChecker) *ExternalLinkController {
	if checker == nil {
		checker = services.NewExternalLinkValidator()
	}
	return &ExternalLinkController{db: db, checker: checker}
}

type externalReviewRow struct {
	ID                   uint64  `json:"id"`
	SeriesID             uint64  `json:"series_id"`
	SeriesTitle          string  `json:"series_title"`
	Title                string  `json:"title"`
	AuthorID             uint64  `json:"author_id"`
	AuthorName           string  `json:"author_name"`
	ExternalURL          *string `json:"external_url"`
	ExternalReviewStatus string  `json:"external_review_status"`
	ExternalReviewReason *string `json:"external_review_reason"`
	ExternalRevision     int64   `json:"external_revision"`
	ExternalEmbeddable   bool    `json:"external_embeddable"`
	DuplicateCount       int64   `json:"duplicate_count"`
}

func (h *ExternalLinkController) List(c *gin.Context) {
	status := strings.TrimSpace(c.DefaultQuery("status", "pending_review"))
	if status != "all" && status != "approved" && status != "pending_review" && status != "rejected" {
		controllers.HandleErr(c, errorhandler.NewValidation("Status review tidak dikenali."))
		return
	}
	if h.db == nil {
		helper.ServiceUnavailable(c, "Daftar review belum tersedia. Coba lagi nanti.")
		return
	}
	page, perPage := controllers.PaginationParams(c)
	query := h.db.WithContext(c.Request.Context()).Table("cnt_episodes e").Joins("JOIN cnt_series s ON s.id = e.series_id AND s.deleted_at IS NULL").Joins("LEFT JOIN usr_users u ON u.id = s.author_id").Where("e.deleted_at IS NULL AND e.modern_source_type = ?", "external_link")
	if status != "all" {
		query = query.Where("e.external_review_status = ?", status)
	}
	var total int64
	if err := query.Session(&gorm.Session{}).Count(&total).Error; err != nil {
		helper.InternalError(c, "Daftar review belum berhasil dimuat.")
		return
	}
	rows := []externalReviewRow{}
	err := query.Select(`e.id,e.series_id,s.title AS series_title,e.title,s.author_id,COALESCE(u.pen_name,u.name,'') AS author_name,e.external_url,e.external_review_status,e.external_review_reason,e.external_revision,e.external_embeddable,
		(SELECT COUNT(*) FROM cnt_episodes d JOIN cnt_series ds ON ds.id=d.series_id WHERE d.deleted_at IS NULL AND ds.deleted_at IS NULL AND d.modern_source_type='external_link' AND d.external_url_normalized=e.external_url_normalized AND ds.author_id<>s.author_id) AS duplicate_count`).Order("e.updated_at ASC,e.id ASC").Offset((page - 1) * perPage).Limit(perPage).Find(&rows).Error
	if err != nil {
		helper.InternalError(c, "Daftar review belum berhasil dimuat.")
		return
	}
	helper.Paginated(c, "Daftar review sumber eksternal", rows, page, perPage, total)
}

func (h *ExternalLinkController) Review(c *gin.Context) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		helper.BadRequest(c, "Episode tidak ditemukan.", nil)
		return
	}
	var req struct {
		Approved              *bool  `json:"approved" binding:"required"`
		Reason                string `json:"reason"`
		Revision              *int64 `json:"expected_external_revision" binding:"required"`
		DuplicateAcknowledged bool   `json:"duplicate_acknowledged"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if *req.Revision < 0 || utf8.RuneCountInString(strings.TrimSpace(req.Reason)) > 1024 || (!*req.Approved && strings.TrimSpace(req.Reason) == "") {
		controllers.HandleErr(c, errorhandler.NewValidation("Tuliskan alasan review yang jelas, maksimal 1024 karakter."))
		return
	}
	if h.db == nil {
		helper.ServiceUnavailable(c, "Review belum tersedia. Coba lagi nanti.")
		return
	}
	var snapshot models.Episode
	if err := h.db.WithContext(c.Request.Context()).Where("id = ? AND deleted_at IS NULL", id).First(&snapshot).Error; err != nil || !snapshot.IsExternalLink() || snapshot.ExternalURL == nil || snapshot.ExternalURLNormalized == nil {
		helper.NotFound(c, "Sumber eksternal tidak ditemukan.")
		return
	}
	if snapshot.ExternalRevision != *req.Revision {
		helper.Conflict(c, "Tautan telah berubah. Muat ulang daftar lalu periksa sumber terbaru.")
		return
	}
	var checked *services.ExternalLinkResult
	if *req.Approved {
		checked, err = h.checker.Check(c.Request.Context(), *snapshot.ExternalURL)
		if err != nil {
			controllers.HandleErr(c, err)
			return
		}
		if checked == nil || checked.NormalizedURL != *snapshot.ExternalURLNormalized {
			helper.Conflict(c, "Tujuan tautan berubah sejak diajukan. Minta author memeriksa dan mengirim ulang tautan.")
			return
		}
	}
	decision := "rejected"
	if *req.Approved {
		decision = "approved"
	}
	err = h.db.WithContext(c.Request.Context()).Transaction(func(tx *gorm.DB) error {
		var current models.Episode
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND deleted_at IS NULL", id).First(&current).Error; err != nil {
			return errorhandler.NewNotFound("Episode tidak ditemukan.")
		}
		if !current.IsExternalLink() || current.ExternalRevision != snapshot.ExternalRevision || current.ExternalURL == nil || *current.ExternalURL != *snapshot.ExternalURL || current.ExternalURLNormalized == nil || *current.ExternalURLNormalized != *snapshot.ExternalURLNormalized {
			return errorhandler.NewConflict("Tautan berubah saat diperiksa. Muat ulang dan review sumber terbaru.")
		}
		if *req.Approved {
			candidate := current
			candidate.ExternalReviewStatus = "approved"
			if !services.ExternalEpisodeReadable(&candidate) {
				return errorhandler.NewValidation("Tautan tidak lagi diizinkan oleh kebijakan domain saat ini.")
			}
			var series models.Series
			if err := tx.Where("id = ? AND deleted_at IS NULL", current.SeriesID).First(&series).Error; err != nil || series.AuType != "modern" {
				return errorhandler.NewNotFound("Seri AU Modern tidak ditemukan.")
			}
			var duplicate int64
			if err := tx.Table("cnt_episodes d").Joins("JOIN cnt_series s ON s.id=d.series_id AND s.deleted_at IS NULL").Where("d.deleted_at IS NULL AND d.modern_source_type = ? AND d.external_url_normalized = ? AND s.author_id <> ?", "external_link", *current.ExternalURLNormalized, series.AuthorID).Count(&duplicate).Error; err != nil {
				return err
			}
			if duplicate > 0 && !req.DuplicateAcknowledged {
				return errorhandler.NewConflict("Tautan ini juga digunakan author lain. Periksa hak atas karya, lalu konfirmasi pemeriksaan duplikat sebelum menyetujui.")
			}
		}
		reason := strings.TrimSpace(req.Reason)
		var reasonValue any
		if reason != "" {
			reasonValue = reason
		}
		updates := map[string]any{"external_review_status": decision, "external_review_reason": reasonValue}
		if checked != nil {
			updates["external_embeddable"] = checked.Embeddable
		}
		updated := tx.Model(&models.Episode{}).Where("id = ? AND modern_source_type = ? AND external_revision = ? AND external_url_normalized = ? AND deleted_at IS NULL", id, "external_link", *req.Revision, *snapshot.ExternalURLNormalized).Updates(updates)
		if updated.Error != nil {
			return updated.Error
		}
		if updated.RowsAffected != 1 {
			return errorhandler.NewConflict("Tautan berubah saat review. Muat ulang dan coba lagi.")
		}
		return nil
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	c.JSON(http.StatusOK, helper.Response{Success: true, Message: "Keputusan review tersimpan.", Data: gin.H{"id": id, "external_review_status": decision, "external_revision": *req.Revision}})
}
