package services

import (
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/models"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// SetAccountModeration serializes moderation with session issuance and erasure.
// A temporary ban keeps the account tombstone clear so expiry is automatic.
func SetAccountModeration(tx *gorm.DB, id uint64, banned bool, until *time.Time) error {
	var user models.User
	if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ?", id).Take(&user).Error; err != nil {
		return err
	}
	if user.AccountErasedAt != nil {
		return gorm.ErrRecordNotFound
	}
	if banned && until != nil && !until.After(time.Now()) {
		return errorhandler.NewValidation("Pilih batas waktu pemblokiran yang masih akan datang.")
	}
	if err := RevokeAccountSessions(tx, id, banned && until == nil); err != nil {
		return err
	}
	values := map[string]any{"banned_until": nil}
	if !banned || until != nil {
		values["deleted_at"] = nil
	}
	if banned && until != nil {
		values["banned_until"] = until.UTC()
	}
	return tx.Model(&models.User{}).Where("id = ? AND account_erased_at IS NULL", id).Updates(values).Error
}
