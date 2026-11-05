package repositories

import (
	"time"

	"aureader/backend/models"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type NotificationRepository interface {
	Create(n *models.Notification) error
	// ListByUser dan CountUnread menerima `types` opsional; bila terisi, hanya
	// tipe di daftar itu yang dihitung (dipakai filter ?role= di klien).
	ListByUser(userID uint64, types []string, page, perPage int) ([]models.Notification, int64, error)
	CountUnread(userID uint64, types []string) (int64, error)
	MarkRead(id, userID uint64) (int64, error)
	MarkAllRead(userID uint64) error
	DeleteReadOlderThan(userID uint64, before time.Time) (int64, error)

	ListPreferences(userID uint64) ([]models.NotificationPreference, error)
	UpsertPreference(pref *models.NotificationPreference) error

	// ExistsRecent melapor apakah user sudah punya notifikasi bertipe `notifType`
	// yang dibuat sejak `since`. Dipakai produser yang event-nya bisa muncul
	// berulang pada layar yang sama (daily_reward): tanpa ini, user yang
	// me-refresh status 50 kali mendapat 50 baris notifikasi.
	ExistsRecent(userID uint64, notifType string, since time.Time) (bool, error)
}

type notificationRepository struct{ db *gorm.DB }

func NewNotificationRepository(db *gorm.DB) NotificationRepository {
	return &notificationRepository{db: db}
}

func (r *notificationRepository) Create(n *models.Notification) error {
	return r.db.Create(n).Error
}

// ExistsRecent adalah gerbang dedupe untuk produser yang event-nya muncul
// berulang (mis. GET /wallet/daily-status). `since` selalu awal hari WIB, sama
// seperti cara klaim harian dihitung, jadi notifikasi harian maksimal satu
// baris per hari per user. Query-nya agregat di atas index user_id dengan
// filter tipe + created_at, sehingga paling mahal beberapa baris per hari.
func (r *notificationRepository) ExistsRecent(userID uint64, notifType string, since time.Time) (bool, error) {
	var count int64
	err := r.db.Model(&models.Notification{}).
		Where("user_id = ? AND \"type\" = ? AND created_at >= ?", userID, notifType, since).
		Count(&count).Error
	if err != nil {
		return false, err
	}
	return count > 0, nil
}

func (r *notificationRepository) ListByUser(userID uint64, types []string, page, perPage int) ([]models.Notification, int64, error) {
	if page < 1 {
		page = 1
	}
	if perPage < 1 {
		perPage = 20
	}
	var items []models.Notification
	base := r.db.Model(&models.Notification{}).Where("user_id = ?", userID)
	if len(types) > 0 {
		base = base.Where("\"type\" IN ?", types)
	}
	err := base.Session(&gorm.Session{}).
		Order(ledgerNewestFirstOrder).
		Offset((page - 1) * perPage).
		Limit(perPage).
		Find(&items).Error
	if err != nil {
		return nil, 0, err
	}
	if page == 1 && len(items) < perPage {
		return items, int64(len(items)), nil
	}
	var total int64
	if err := base.Session(&gorm.Session{}).Count(&total).Error; err != nil {
		return items, int64(len(items)), nil
	}
	return items, total, nil
}

func (r *notificationRepository) CountUnread(userID uint64, types []string) (int64, error) {
	q := r.db.Model(&models.Notification{}).
		Where("user_id = ? AND is_read = ?", userID, false)
	if len(types) > 0 {
		q = q.Where("\"type\" IN ?", types)
	}
	var count int64
	err := q.Count(&count).Error
	return count, err
}

// MarkRead flips a single notification to read, scoped to its owner.
// Returns the number of rows affected (0 = not found or not owned).
func (r *notificationRepository) MarkRead(id, userID uint64) (int64, error) {
	now := time.Now()
	res := r.db.Model(&models.Notification{}).
		Where("id = ? AND user_id = ? AND is_read = ?", id, userID, false).
		Updates(map[string]any{"is_read": true, "read_at": now})
	return res.RowsAffected, res.Error
}

func (r *notificationRepository) MarkAllRead(userID uint64) error {
	now := time.Now()
	return r.db.Model(&models.Notification{}).
		Where("user_id = ? AND is_read = ?", userID, false).
		Updates(map[string]any{"is_read": true, "read_at": now}).Error
}

func (r *notificationRepository) DeleteReadOlderThan(userID uint64, before time.Time) (int64, error) {
	res := r.db.
		Where("user_id = ? AND is_read = ? AND created_at < ?", userID, true, before).
		Delete(&models.Notification{})
	return res.RowsAffected, res.Error
}

func (r *notificationRepository) ListPreferences(userID uint64) ([]models.NotificationPreference, error) {
	var prefs []models.NotificationPreference
	err := r.db.Where("user_id = ?", userID).Find(&prefs).Error
	return prefs, err
}

// UpsertPreference inserts or updates a preference row keyed by (user_id, notification_type).
func (r *notificationRepository) UpsertPreference(pref *models.NotificationPreference) error {
	return r.db.Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "user_id"}, {Name: "notification_type"}},
		DoUpdates: clause.AssignmentColumns([]string{"enabled", "push_enabled", "email_enabled", "updated_at"}),
	}).Create(pref).Error
}
