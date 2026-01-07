package services

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

func lockSessionUser(tx *gorm.DB, id uint64) (*models.User, error) {
	var user models.User
	err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
		Where("id = ? AND deleted_at IS NULL", id).Take(&user).Error
	if err == nil && user.IsRestricted(time.Now()) {
		err = gorm.ErrRecordNotFound
	}
	return &user, err
}

func safeSessionDBError(err error) error {
	if err == nil {
		return nil
	}
	var app *errorhandler.AppError
	if errors.As(err, &app) {
		return err
	}
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return errorhandler.NewUnauthorized("Sesi tidak berlaku. Silakan masuk lagi.")
	}
	return errorhandler.NewInternalError("Sesi belum dapat diperbarui. Silakan coba lagi.")
}

// RevokeAccountSessions changes the account epoch and removes its refresh
// credentials in the same transaction. The caller notifies sockets after commit.
func RevokeAccountSessions(tx *gorm.DB, id uint64, ban bool) error {
	if id == 0 {
		return gorm.ErrRecordNotFound
	}
	values := map[string]any{
		"token_valid_after": gorm.Expr("GREATEST(clock_timestamp(), token_valid_after + interval '1 microsecond')"),
	}
	if ban {
		values["deleted_at"] = gorm.Expr("COALESCE(deleted_at, clock_timestamp())")
	}
	result := tx.Model(&models.User{}).Where("id = ?", id).Updates(values)
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return tx.Where("user_id = ?", id).Delete(&models.RefreshToken{}).Error
}

func (s *authService) rotateRefreshToken(claims *helper.Claims) (*TokenPair, error) {
	var pair *TokenPair
	err := s.sessionDB.Transaction(func(tx *gorm.DB) error {
		user, err := lockSessionUser(tx, uint64(claims.UserID))
		if err != nil {
			return err
		}
		if middleware.SessionEpoch(user.TokenValidAfter) != claims.SessionEpoch {
			return errorhandler.NewUnauthorized("Sesi telah dicabut. Silakan masuk lagi.")
		}
		// A single transaction and account lock serialize rotation, revocation,
		// and sign-in. A second use cannot mint another refresh token.
		removed := tx.Where("user_id = ? AND token_id = ? AND expires_at > ?", user.ID, claims.ID, time.Now()).
			Delete(&models.RefreshToken{})
		if removed.Error != nil {
			return removed.Error
		}
		if removed.RowsAffected != 1 {
			return errorhandler.NewUnauthorized("Sesi telah berakhir. Silakan masuk lagi.")
		}
		pair, err = createTokenPair(user, claims.GoogleVerifiedAt, func(row *models.RefreshToken) error { return tx.Create(row).Error }, helper.TokenSessionStart(claims))
		return err
	})
	return pair, safeSessionDBError(err)
}

func (s *authService) updateRoleUser(user *models.User) error {
	if s.sessionDB == nil {
		return s.userRepo.Update(user)
	}
	res := s.sessionDB.Model(&models.User{}).
		Where("id = ? AND deleted_at IS NULL AND token_valid_after IS NOT DISTINCT FROM ?", user.ID, user.TokenValidAfter).
		Updates(map[string]any{
			"role": user.Role, "name": user.Name, "username": user.Username, "pen_name": user.PenName,
			"bio": user.Bio, "avatar_url": user.AvatarURL, "banner_url": user.BannerURL,
			"social_links": user.SocialLinks, "theme_color": user.ThemeColor,
		})
	if res.Error != nil {
		return res.Error
	}
	if res.RowsAffected != 1 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

type AccountDeletionStatus struct {
	PasswordRequired     bool `json:"password_required"`
	GoogleReauthRequired bool `json:"google_reauth_required"`
}

func accountDeletionStatus(user *models.User, googleLinked bool, googleAt int64, now time.Time) AccountDeletionStatus {
	if !googleLinked || (user.PasswordAuth != nil && *user.PasswordAuth) {
		return AccountDeletionStatus{PasswordRequired: true}
	}
	// Historical Google registrations used a random bcrypt hash that is
	// indistinguishable from a normal password. Require a freshly verified
	// Google session for these accounts, as for new Google-only accounts.
	recentGoogle := googleAt > 0 && googleAt <= now.Unix() &&
		now.Unix()-googleAt <= int64((10*time.Minute)/time.Second)
	return AccountDeletionStatus{PasswordRequired: !recentGoogle, GoogleReauthRequired: !recentGoogle}
}

func (s *authService) AccountDeletionStatus(ctx context.Context, claims *helper.Claims) (AccountDeletionStatus, error) {
	if claims == nil || s.sessionDB == nil {
		return AccountDeletionStatus{}, errorhandler.NewServiceUnavailable("Pengaturan penghapusan akun belum tersedia.")
	}
	var user models.User
	db := s.sessionDB.WithContext(ctx)
	err := db.Where("id = ? AND deleted_at IS NULL", claims.UserID).Take(&user).Error
	if err != nil {
		return AccountDeletionStatus{}, safeSessionDBError(err)
	}
	linked, err := accountHasGoogle(db, user.ID)
	return accountDeletionStatus(&user, linked, claims.GoogleVerifiedAt, time.Now()), safeSessionDBError(err)
}

func accountHasGoogle(tx *gorm.DB, userID uint64) (bool, error) {
	var count int64
	err := tx.Model(&models.SocialAccount{}).Where("user_id = ? AND provider = ?", userID, ProviderGoogle).Count(&count).Error
	return count > 0, err
}

func confirmAccountDeletion(user *models.User, googleLinked bool, googleAt int64, password, confirmation string) error {
	if password != "" {
		if !helper.CheckPassword(user.Password, password) {
			return errorhandler.NewBadRequest("Kata sandi salah. Periksa lalu coba lagi.")
		}
		return nil
	}
	status := accountDeletionStatus(user, googleLinked, googleAt, time.Now())
	if status.GoogleReauthRequired {
		return &errorhandler.AppError{Code: 422, ErrorCode: "google_reauth_required",
			Message: "Masuk ulang dengan Google untuk mengonfirmasi penghapusan akun."}
	}
	if status.PasswordRequired {
		return errorhandler.NewBadRequest("Masukkan kata sandi untuk mengonfirmasi penghapusan akun.")
	}
	cleaned := strings.ToUpper(strings.TrimSpace(confirmation))
	if cleaned != "HAPUS" && cleaned != "DELETE" {
		return errorhandler.NewBadRequest("Ketik HAPUS untuk mengonfirmasi penghapusan akun.")
	}
	return nil
}

func (s *authService) DeleteAccount(ctx context.Context, claims *helper.Claims, password, confirmation string) error {
	if claims == nil || s.sessionDB == nil {
		return errorhandler.NewServiceUnavailable("Penghapusan akun belum tersedia.")
	}
	id := uint64(claims.UserID)
	err := s.sessionDB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		user, err := lockSessionUser(tx, id)
		if err != nil {
			return err
		}
		if middleware.SessionEpoch(user.TokenValidAfter) != claims.SessionEpoch {
			return errorhandler.NewUnauthorized("Sesi telah berubah. Silakan masuk lagi.")
		}
		if user.Role == models.RoleAdmin {
			return errorhandler.NewForbidden("Penghapusan akun administrator harus ditangani oleh pengelola.")
		}
		linked, err := accountHasGoogle(tx, id)
		if err != nil {
			return err
		}
		if err := confirmAccountDeletion(user, linked, claims.GoogleVerifiedAt, password, confirmation); err != nil {
			return err
		}
		if err := RevokeAccountSessions(tx, id, true); err != nil {
			return err
		}
		if err := eraseOwnedWorksTx(tx, id); err != nil {
			return err
		}
		identifiers := map[string]any{
			"username": nil, "bio": nil, "avatar_url": nil, "banner_url": nil,
			"pen_name": nil, "social_links": nil,
		}
		if err := tx.Model(&models.UserRoleProfile{}).Where("user_id = ?", id).
			Updates(map[string]any{
				"display_name": nil, "username": nil, "bio": nil, "avatar_url": nil,
				"banner_url": nil, "pen_name": nil, "social_links": nil,
			}).Error; err != nil {
			return err
		}
		for _, record := range []any{&models.DeviceToken{}, &models.SocialAccount{}, &models.PasswordReset{}} {
			if err := tx.Where("user_id = ?", id).Delete(record).Error; err != nil {
				return err
			}
		}
		// Hand private attachments to the existing retryable object cleanup.
		if err := tx.Model(&models.AIAttachment{}).Where("author_id = ? AND expires_at > clock_timestamp()", id).
			Update("expires_at", gorm.Expr("clock_timestamp()")).Error; err != nil {
			return err
		}
		if err := tx.Model(&models.AIJob{}).
			Where("author_id = ? AND status IN ?", id, []string{"queued", "running"}).
			Updates(map[string]any{
				"status": "cancelled", "lease_until": nil, "finished_at": gorm.Expr("clock_timestamp()"),
			}).Error; err != nil {
			return err
		}
		// Strip private payload refs without removing the historical rows.
		// The tracked R2 objects become eligible for retryable orphan cleanup.
		if err := tx.Model(&models.AIJob{}).Where("author_id = ?", id).
			Updates(map[string]any{"input_ref": "", "result_ref": ""}).Error; err != nil {
			return err
		}
		if err := tx.Model(&models.AIApply{}).Where("author_id = ?", id).Update("before_ref", "").Error; err != nil {
			return err
		}
		for _, record := range []any{&models.AISeriesMemory{}, &models.AIEpisodeSession{}} {
			if err := tx.Model(record).Where("author_id = ?", id).Update("payload_ref", "").Error; err != nil {
				return err
			}
		}
		if err := tx.Model(&models.AIEpisodeMemory{}).Where("author_id = ?", id).
			Updates(map[string]any{"payload_ref": "", "summary": "", "tail_text": "", "confirmed": false}).Error; err != nil {
			return err
		}
		identifiers["name"] = "Akun dihapus"
		identifiers["email"] = fmt.Sprintf("deleted+%d@deleted.altverse.local", id)
		identifiers["password"] = ""
		identifiers["account_erased_at"] = gorm.Expr("clock_timestamp()")
		return tx.Model(&models.User{}).Where("id = ?", id).Updates(identifiers).Error
	})
	if err == nil {
		middleware.NotifySessionRevoked(id)
	}
	return safeSessionDBError(err)
}
