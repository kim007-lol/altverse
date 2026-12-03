package reader

import (
	"errors"
	"net/http"
	"strconv"
	"strings"
	"time"

	"aureader/backend/controllers"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/l10n"
	"aureader/backend/services"
	"github.com/gin-gonic/gin"
	"github.com/golang-jwt/jwt/v5"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

func externalReadSource(ep *models.Episode) string {
	if ep.ExternalURLNormalized != nil {
		return strings.TrimSpace(*ep.ExternalURLNormalized)
	}
	if ep.ExternalURL != nil {
		if u, err := services.NormalizeExternalURL(*ep.ExternalURL); err == nil {
			return u.String()
		}
	}
	return ""
}

// ExternalReadHandler records an external episode only after a signed entry
// capability has aged 15 server seconds. This proves elapsed entry time, not
// human attention or visibility inside a cross-origin document.
func (h *ReadingController) ExternalReadHandler(db *gorm.DB) gin.HandlerFunc {
	return func(c *gin.Context) {
		seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
		if err != nil || seriesID == 0 {
			helper.BadRequest(c, "Seri tidak ditemukan.", nil)
			return
		}
		episodeID, err := strconv.ParseUint(c.Param("episodeId"), 10, 64)
		if err != nil || episodeID == 0 {
			helper.BadRequest(c, "Episode tidak ditemukan.", nil)
			return
		}
		var body struct {
			Token string `json:"token" binding:"required"`
		}
		if err := c.ShouldBindJSON(&body); err != nil {
			helper.UnprocessableEntity(c, err)
			return
		}
		uid := uint64(middleware.GetUserID(c))
		access, err := checkEpisodeReadableAccess(c, h.unlockSvc, h.episodeSvc, uid, seriesID, episodeID)
		if err != nil {
			controllers.HandleErr(c, err)
			return
		}
		snapshot, err := h.episodeSvc.GetByID(episodeID)
		if err != nil || snapshot == nil || snapshot.ID != episodeID || snapshot.SeriesID != seriesID || !snapshot.IsExternalLink() || snapshot.Status != "published" || !services.ExternalEpisodeReadable(snapshot) {
			helper.NotFound(c, "Sumber bacaan tidak tersedia.")
			return
		}
		now := time.Now().UTC()
		peer := helper.ExternalReadPeer(c.ClientIP(), c.GetHeader("User-Agent"))
		source := externalReadSource(snapshot)
		if _, err := helper.VerifyExternalReadToken(body.Token, uid, seriesID, episodeID, snapshot.ExternalRevision, source, peer, now); err != nil {
			if errors.Is(err, jwt.ErrTokenNotValidYet) {
				msg := l10n.TranslateMessage(helper.RequestLocale(c), "Lanjutkan membaca setidaknya 15 detik sebelum progres dicatat.")
				c.JSON(http.StatusTooEarly, helper.Response{Success: false, Message: msg, Data: gin.H{"retry_after_seconds": 15}})
			} else {
				helper.Conflict(c, "Sesi baca berubah atau kedaluwarsa. Muat ulang episode untuk melanjutkan.")
			}
			return
		}
		if db == nil {
			helper.ServiceUnavailable(c, "Progres belum dapat dicatat. Coba lagi nanti.")
			return
		}
		counted := false
		owner := false
		err = db.WithContext(c.Request.Context()).Transaction(func(tx *gorm.DB) error {
			// Match author updates and purchases: series first, then episode.
			// Reversing this order can deadlock an editor against a qualified read.
			var series models.Series
			if err := tx.Clauses(clause.Locking{Strength: "SHARE"}).Where("id = ? AND deleted_at IS NULL", seriesID).First(&series).Error; err != nil {
				return errorhandler.NewNotFound("Seri tidak ditemukan.")
			}
			owner = uid > 0 && series.AuthorID == uid
			if series.AuType != "modern" || (series.Status == "draft" && !owner && middleware.GetUserRole(c) != "admin") {
				return errorhandler.NewNotFound("Seri tidak ditemukan.")
			}
			var current models.Episode
			if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND series_id = ? AND deleted_at IS NULL", episodeID, seriesID).First(&current).Error; err != nil {
				return errorhandler.NewNotFound("Episode tidak ditemukan.")
			}
			if !current.IsExternalLink() || current.Status != "published" || !services.ExternalEpisodeReadable(&current) {
				return errorhandler.NewNotFound("Sumber bacaan tidak tersedia.")
			}
			if current.ExternalRevision != snapshot.ExternalRevision || externalReadSource(&current) != source {
				return errorhandler.NewConflict("Tautan berubah. Muat ulang episode untuk melanjutkan.")
			}
			if current.PriceCoins > 0 && !owner && !access.Unlocked {
				return errorhandler.NewForbidden("Beli episode ini dulu untuk melanjutkan membaca.")
			}
			day := jakartaToday(now)
			ip := c.ClientIP()
			query := tx.Model(&models.ViewLog{}).Where("episode_id = ? AND viewed_at >= ?", episodeID, day)
			if uid > 0 {
				query = query.Where("user_id = ?", uid)
			} else {
				query = query.Where("user_id IS NULL AND ip_address = ?", ip)
			}
			var existing int64
			if err := query.Count(&existing).Error; err != nil {
				return err
			}
			if existing > 0 {
				return nil
			}
			var user *uint64
			if uid > 0 {
				user = &uid
			}
			if err := tx.Create(&models.ViewLog{EpisodeID: episodeID, UserID: user, IPAddress: &ip, ViewedAt: now}).Error; err != nil {
				return err
			}
			if err := tx.Model(&models.Episode{}).Where("id = ?", episodeID).UpdateColumn("total_views", gorm.Expr("total_views + 1")).Error; err != nil {
				return err
			}
			if err := tx.Model(&models.Series{}).Where("id = ?", seriesID).UpdateColumn("total_views", gorm.Expr("total_views + 1")).Error; err != nil {
				return err
			}
			if uid > 0 {
				history := models.ReadingHistory{UserID: uid, EpisodeID: episodeID, LastReadPage: 1, ProgressPercentage: 1, LastReadAt: now}
				if err := tx.Clauses(clause.OnConflict{Columns: []clause.Column{{Name: "user_id"}, {Name: "episode_id"}}, DoUpdates: clause.Assignments(map[string]any{"last_read_at": now, "updated_at": now})}).Create(&history).Error; err != nil {
					return err
				}
			}
			counted = true
			return nil
		})
		if err != nil {
			controllers.HandleErr(c, err)
			return
		}
		if counted && uid > 0 && !owner && h.activitySvc != nil {
			h.activitySvc.Record(uid, "read_episode")
		}
		helper.OK(c, "Progres baca dicatat.", gin.H{"qualified": true, "counted": counted})
	}
}
