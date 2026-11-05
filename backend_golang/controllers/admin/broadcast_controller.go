package admin

import (
	"context"
	"time"

	"aureader/backend/helper"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type BroadcastController struct {
	db       *gorm.DB
	notifSvc services.NotificationService
}

func NewBroadcastController(db *gorm.DB, notifSvc services.NotificationService) *BroadcastController {
	return &BroadcastController{db: db, notifSvc: notifSvc}
}

// Send broadcasts an in-app notification to all users or a specific role segment.
// Body: {title, body, type?, target: "all"|"reader"|"author"}
func (h *BroadcastController) Send(c *gin.Context) {
	var req struct {
		Title  string `json:"title"  binding:"required"`
		Body   string `json:"body"   binding:"required"`
		Type   string `json:"type"`
		Target string `json:"target" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if req.Type == "" {
		req.Type = "announcement"
	}
	if req.Target != "all" && req.Target != "reader" && req.Target != "author" {
		helper.BadRequest(c, "target must be all, reader, or author", nil)
		return
	}

	// Hitung jumlah penerima langsung di SQL tanpa memuat ratusan ribu ID ke RAM.
	var recipientCount int64
	countQ := h.db.Table("usr_users").Where("deleted_at IS NULL")
	if req.Target != "all" {
		countQ = countQ.Where("role = ?", req.Target)
	}
	countQ.Count(&recipientCount)

	if recipientCount == 0 {
		helper.OK(c, "No recipients found", gin.H{"queued": 0, "target": req.Target})
		return
	}

	// Eksekusi INSERT berbasis himpunan (set-based INSERT ... SELECT) di background
	// agar 100.000+ user selesai dalam 1 query SQL tanpa bottleneck N+1 roundtrip.
	// Tipe disimpan sebagai 'announcement' (katalog resmi yang tampak di Reader &
	// Author) dengan sub-kategori asli disimpan pada kolom JSONB data.
	helper.SafeGo("broadcast-notifications", func() {
		if req.Target == "all" {
			h.db.Exec(`
				INSERT INTO ntf_notifications (user_id, type, title, body, data, is_read, created_at)
				SELECT u.id, 'announcement', ?, ?, jsonb_build_object('category', ?::text, 'target', ?::text), false, NOW()
				FROM usr_users u
				LEFT JOIN ntf_preferences p ON p.user_id = u.id AND p.notification_type = 'announcement'
				WHERE u.deleted_at IS NULL AND (p.enabled IS NULL OR p.enabled = true)
			`, req.Title, req.Body, req.Type, req.Target)
		} else {
			h.db.Exec(`
				INSERT INTO ntf_notifications (user_id, type, title, body, data, is_read, created_at)
				SELECT u.id, 'announcement', ?, ?, jsonb_build_object('category', ?::text, 'target', ?::text), false, NOW()
				FROM usr_users u
				LEFT JOIN ntf_preferences p ON p.user_id = u.id AND p.notification_type = 'announcement'
				WHERE u.deleted_at IS NULL AND u.role = ? AND (p.enabled IS NULL OR p.enabled = true)
			`, req.Title, req.Body, req.Type, req.Target, req.Target)
		}
		services.PublishBroadcast(h.notifSvc, req.Type, req.Title, req.Body, req.Target)

		// Kirim juga ke seluruh device token FCM terdaftar (Android/iOS) agar HP
		// pengguna berbunyi di status bar OS meskipun aplikasi sedang ditutup total.
		if fcm := services.GlobalFCMSender(); fcm != nil {
			type tokenRow struct {
				UserID uint64 `gorm:"column:user_id"`
				Token  string `gorm:"column:token"`
			}
			var tokens []tokenRow
			tokQ := h.db.Table("ntf_device_tokens dt").
				Select("dt.user_id, dt.token").
				Joins("JOIN usr_users u ON u.id = dt.user_id AND u.deleted_at IS NULL").
				Joins("LEFT JOIN ntf_preferences p ON p.user_id = u.id AND p.notification_type = 'announcement'").
				Where("p.push_enabled IS NULL OR p.push_enabled = true")
			if req.Target != "all" {
				tokQ = tokQ.Where("u.role = ?", req.Target)
			}
			tokQ.Limit(5000).Scan(&tokens)

			dataMap := map[string]string{
				"type":     "announcement",
				"category": req.Type,
				"target":   req.Target,
			}
			for _, tr := range tokens {
				ctx, cancel := context.WithTimeout(context.Background(), 6*time.Second)
				_ = fcm.SendToDeviceToken(ctx, tr.UserID, tr.Token, req.Title, req.Body, dataMap)
				cancel()
			}
		}
	})

	helper.OK(c, "Broadcast queued", gin.H{"queued": recipientCount, "target": req.Target})
}
