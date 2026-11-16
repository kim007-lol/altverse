package repositories

import (
	"time"

	"aureader/backend/models"

	"gorm.io/gorm"
)

// PasswordResetRepository mengelola baris usr_password_resets. Token asli tidak
// pernah masuk ke sini: semua pencarian memakai SHA-256 hex dari token.
type PasswordResetRepository interface {
	Create(reset *models.PasswordReset) error
	FindByTokenHash(tokenHash string) (*models.PasswordReset, error)
	// LatestByUserID mengembalikan permintaan terbaru milik user (dipakai untuk
	// cooldown kirim ulang). gorm.ErrRecordNotFound bila belum pernah meminta.
	LatestByUserID(userID uint64) (*models.PasswordReset, error)
	// MarkUsed menandai terpakai HANYA bila masih belum dipakai (klausa
	// used_at IS NULL di WHERE). False berarti baris sudah diklaim pihak lain,
	// sehingga dua konfirmasi bersamaan tidak bisa dua-duanya sukses.
	MarkUsed(id uint64, usedAt time.Time) (bool, error)
	// InvalidatePending menandai semua permintaan belum terpakai milik user
	// sebagai terpakai, supaya hanya link terbaru yang berlaku.
	InvalidatePending(userID uint64, usedAt time.Time) error
}

type passwordResetRepository struct{ db *gorm.DB }

func NewPasswordResetRepository(db *gorm.DB) PasswordResetRepository {
	return &passwordResetRepository{db: db}
}

func (r *passwordResetRepository) Create(reset *models.PasswordReset) error {
	return r.db.Create(reset).Error
}

func (r *passwordResetRepository) FindByTokenHash(tokenHash string) (*models.PasswordReset, error) {
	var reset models.PasswordReset
	err := r.db.Where("token_hash = ?", tokenHash).First(&reset).Error
	return &reset, err
}

func (r *passwordResetRepository) LatestByUserID(userID uint64) (*models.PasswordReset, error) {
	var reset models.PasswordReset
	err := r.db.Where("user_id = ?", userID).
		Order("created_at DESC, id DESC").First(&reset).Error
	return &reset, err
}

func (r *passwordResetRepository) MarkUsed(id uint64, usedAt time.Time) (bool, error) {
	res := r.db.Model(&models.PasswordReset{}).
		Where("id = ? AND used_at IS NULL", id).
		UpdateColumn("used_at", usedAt)
	if res.Error != nil {
		return false, res.Error
	}
	return res.RowsAffected == 1, nil
}

func (r *passwordResetRepository) InvalidatePending(userID uint64, usedAt time.Time) error {
	return r.db.Model(&models.PasswordReset{}).
		Where("user_id = ? AND used_at IS NULL", userID).
		UpdateColumn("used_at", usedAt).Error
}