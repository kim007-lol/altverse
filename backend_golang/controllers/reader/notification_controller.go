package reader

import (
	"encoding/json"
	"strconv"

	"aureader/backend/controllers"
	"aureader/backend/dto"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/pkg/l10n"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type NotificationController struct {
	notifSvc services.NotificationService
}

func NewNotificationController(notifSvc services.NotificationService) *NotificationController {
	return &NotificationController{notifSvc: notifSvc}
}

// List returns the user's notifications (paginated) plus the unread count.
func (h *NotificationController) List(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	page, perPage := controllers.PaginationParams(c)
	items, unread, total, err := h.notifSvc.List(userID, c.Query("role"), page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	locale := helper.RequestLocale(c)
	if locale != "" {
		for i := range items {
			items[i].Title = l10n.TranslateMessage(locale, items[i].Title)
			items[i].Body = l10n.TranslateMessage(locale, items[i].Body)
		}
	}
	helper.OK(c, "Notifications fetched", gin.H{
		"data":         items,
		"unread_count": unread,
		"total":        total,
		"page":         page,
		"per_page":     perPage,
	})
}

func (h *NotificationController) UnreadCount(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	count, err := h.notifSvc.UnreadCount(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Unread count fetched", gin.H{"unread_count": count})
}

func (h *NotificationController) MarkRead(c *gin.Context) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid notification id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	if err := h.notifSvc.MarkRead(id, userID); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Notification marked as read")
}

func (h *NotificationController) MarkAllRead(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	if err := h.notifSvc.MarkAllRead(userID); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "All notifications marked as read")
}

// GetPreferences membalas peta datar {tipe: aktif} karena itulah bentuk yang
// dibaca layar pengaturan notifikasi di klien.
func (h *NotificationController) GetPreferences(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	prefs, err := h.notifSvc.GetPreferences(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	flat := make(gin.H, len(prefs))
	for _, p := range prefs {
		flat[p.Type] = p.Enabled
	}
	helper.OK(c, "Preferences fetched", flat)
}

func (h *NotificationController) UpdatePreferences(c *gin.Context) {
	body, err := c.GetRawData()
	if err != nil {
		helper.UnprocessableEntity(c, gin.H{"preferences": "Format pengaturan tidak dikenali."})
		return
	}

	updates, err := parsePreferenceUpdates(body)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	userID := uint64(middleware.GetUserID(c))
	if err := h.notifSvc.UpdatePreferences(userID, updates); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Preferences updated", nil)
}

// parsePreferenceUpdates menerima dua bentuk body: struktur
// {"preferences":[{"type":..,"enabled":..}]} atau peta datar
// {"new_comment":true, ...} yang dikirim layar pengaturan Flutter. Body sudah
// dibaca lebih dulu supaya bisa dicoba ke dua bentuk tanpa kehilangan isinya.
func parsePreferenceUpdates(body []byte) ([]services.PreferenceUpdate, error) {
	var structured dto.UpdatePreferencesRequest
	if err := json.Unmarshal(body, &structured); err == nil && len(structured.Preferences) > 0 {
		updates := make([]services.PreferenceUpdate, 0, len(structured.Preferences))
		for _, p := range structured.Preferences {
			if p.Enabled == nil || !services.IsKnownNotificationType(p.Type) {
				continue
			}
			u := services.PreferenceUpdate{
				Type:        p.Type,
				Enabled:     *p.Enabled,
				PushEnabled: *p.Enabled,
			}
			if p.PushEnabled != nil {
				u.PushEnabled = *p.PushEnabled
			}
			if p.EmailEnabled != nil {
				u.EmailEnabled = *p.EmailEnabled
			}
			updates = append(updates, u)
		}
		if len(updates) > 0 {
			return updates, nil
		}
	}

	var flat map[string]any
	if err := json.Unmarshal(body, &flat); err != nil {
		return nil, errorhandler.NewValidation("Format pengaturan notifikasi tidak dikenali.")
	}

	updates := make([]services.PreferenceUpdate, 0, len(flat))
	for k, v := range flat {
		enabled, ok := v.(bool)
		if !ok || !services.IsKnownNotificationType(k) {
			continue
		}
		updates = append(updates, services.PreferenceUpdate{
			Type:        k,
			Enabled:     enabled,
			PushEnabled: enabled,
		})
	}
	if len(updates) == 0 {
		return nil, errorhandler.NewValidation("Tidak ada pengaturan notifikasi yang bisa disimpan.")
	}
	return updates, nil
}

func (h *NotificationController) Cleanup(c *gin.Context) {
	var req dto.CleanupRequest
	_ = c.ShouldBindJSON(&req) // body optional; days defaults in the service
	userID := uint64(middleware.GetUserID(c))
	deleted, err := h.notifSvc.Cleanup(userID, req.Days)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Notifications cleaned up", gin.H{"deleted_count": deleted})
}
