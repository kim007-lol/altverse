package repositories

import (
	"time"

	"aureader/backend/models"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// DeviceTokenRepository menyimpan token push perangkat per user.
//
// Hanya tiga metode yang diekspos, dan ketiganya punya pemakai hari ini:
// Upsert + DeleteByToken dipakai endpoint registrasi perangkat, ListByUser
// dipakai layar "perangkat saya" DAN akan menjadi titik baca implementasi FCM.
// TouchLastSeen sengaja TIDAK ada: Upsert sudah menulis ulang last_seen_at,
// jadi metode itu hanya akan jadi kode mati - penghapusan token mati dilakukan
// dengan memfilter LastSeenAt hasil ListByUser.
type DeviceTokenRepository interface {
	// Upsert menyisipkan perangkat baru atau memperbarui baris dengan
	// (user_id, token) yang sudah ada - termasuk platform, device_name, dan
	// last_seen_at.
	Upsert(t *models.DeviceToken) error

	// ListByUser mengembalikan seluruh perangkat user, terbaru dulu.
	ListByUser(userID uint64) ([]models.DeviceToken, error)

	// DeleteByToken menghapus satu token milik user; mengembalikan jumlah baris
	// yang kena (0 = token tidak terdaftar milik user ini).
	DeleteByToken(userID uint64, token string) (int64, error)
}

type deviceTokenRepository struct{ db *gorm.DB }

func NewDeviceTokenRepository(db *gorm.DB) DeviceTokenRepository {
	return &deviceTokenRepository{db: db}
}

// Upsert memakai pola yang sama dengan UpsertPreference: INSERT dengan
// ON CONFLICT pada kunci unik (user_id, token) lalu perbarui kolom yang boleh
// berubah. Catatan perilaku: device_name ditulis ulang tiap registrasi, jadi
// klien harus selalu mengirim nama perangkatnya - body tanpa device_name berarti
// menghapus label lama.
func (r *deviceTokenRepository) Upsert(t *models.DeviceToken) error {
	if t.LastSeenAt.IsZero() {
		t.LastSeenAt = time.Now()
	}
	return r.db.Transaction(func(tx *gorm.DB) error {
		var owner models.User
		if err := tx.Select("id").Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ? AND deleted_at IS NULL", t.UserID).Take(&owner).Error; err != nil {
			return err
		}
		return tx.Clauses(clause.OnConflict{
			Columns: []clause.Column{{Name: "user_id"}, {Name: "token"}},
			DoUpdates: clause.AssignmentColumns([]string{
				"platform", "device_name", "last_seen_at", "updated_at",
			}),
		}).Create(t).Error
	})
}

func (r *deviceTokenRepository) ListByUser(userID uint64) ([]models.DeviceToken, error) {
	var items []models.DeviceToken
	// Urutan deterministik: dua perangkat bisa terdaftar pada detik yang sama,
	// jadi `id DESC` menutup created_at (konstanta yang sama dipakai
	// notification_repository untuk inbox).
	err := r.db.Where("user_id = ?", userID).
		Order(ledgerNewestFirstOrder).
		Find(&items).Error
	return items, err
}

// DeleteByToken selalu dibatasi ke user_id: tanpa itu, satu token yang
// kebetulan sama (kasus: login pindah akun) bisa dihapus oleh user lain.
func (r *deviceTokenRepository) DeleteByToken(userID uint64, token string) (int64, error) {
	res := r.db.Where("user_id = ? AND token = ?", userID, token).Delete(&models.DeviceToken{})
	return res.RowsAffected, res.Error
}
