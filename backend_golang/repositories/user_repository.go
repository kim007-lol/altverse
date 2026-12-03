package repositories

import (
	"aureader/backend/models"
	"aureader/backend/pkg/accountstate"
	"context"
	"strings"

	"gorm.io/gorm"
)

type UserRepository interface {
	FindByID(id uint64) (*models.User, error)
	FindByEmail(email string) (*models.User, error)
	FindByUsername(username string) (*models.User, error)
	Create(user *models.User) error
	Update(user *models.User) error
	// UpdateColumns menulis hanya kolom yang disebut, bukan seluruh baris.
	// Dipakai untuk perubahan profil supaya kolom yang berubah bersamaan
	// (mis. `coins` dari webhook top-up) tidak tertimpa nilai lama.
	UpdateColumns(userID uint64, values map[string]any) error
	// AddCoins atomically increments a user's coin balance, avoiding the
	// lost-update race of a read-modify-write Save. Returns ErrRecordNotFound
	// when no row matched (user tidak ada / sudah dihapus).
	AddCoins(userID uint64, delta int) error
	// DeductCoins atomically subtracts coins only when the balance covers it.
	// Returns false when the balance is insufficient (tidak ada baris diubah),
	// sehingga dua pemotongan bersamaan tidak bisa membuat saldo negatif.
	DeductCoins(userID uint64, delta int) (bool, error)
	SoftDelete(id uint64) error
	CreateRefreshToken(token *models.RefreshToken) error
	FindRefreshToken(jti string) (*models.RefreshToken, error)
	DeleteRefreshToken(jti string) error
	DeleteAllRefreshTokens(userID uint64) error
	// FindPopularAuthors returns the top n authors ranked by total follower count.
	FindPopularAuthors(limit int) ([]models.User, error)
}

type userRepository struct{ db *gorm.DB }

func NewUserRepository(db *gorm.DB) UserRepository {
	return &userRepository{db: db}
}

func (r *userRepository) FindByID(id uint64) (*models.User, error) {
	var user models.User
	err := r.db.First(&user, id).Error
	return &user, err
}

func (r *userRepository) FindByEmail(email string) (*models.User, error) {
	var user models.User
	err := r.db.Where("LOWER(email) = LOWER(?) AND deleted_at IS NULL", strings.TrimSpace(email)).Where(accountstate.ActiveSQL("usr_users")).First(&user).Error
	return &user, err
}

func (r *userRepository) FindByUsername(username string) (*models.User, error) {
	var user models.User
	err := r.db.Where("LOWER(username) = LOWER(?) AND deleted_at IS NULL", username).Where(accountstate.ActiveSQL("usr_users")).First(&user).Error
	return &user, err
}

func (r *userRepository) Create(user *models.User) error {
	return r.db.Create(user).Error
}

func (r *userRepository) Update(user *models.User) error {
	return r.db.Save(user).Error
}

func (r *userRepository) UpdateColumns(userID uint64, values map[string]any) error {
	if len(values) == 0 {
		return nil
	}
	res := r.db.Model(&models.User{}).Where("id = ? AND deleted_at IS NULL", userID).Updates(values)
	if res.Error != nil {
		return res.Error
	}
	if res.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

func (r *userRepository) AddCoins(userID uint64, delta int) error {
	res := r.db.Model(&models.User{}).
		Where("id = ? AND deleted_at IS NULL", userID).
		UpdateColumn("coins", gorm.Expr("coins + ?", delta))
	if res.Error != nil {
		return res.Error
	}
	if res.RowsAffected == 0 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

func (r *userRepository) DeductCoins(userID uint64, delta int) (bool, error) {
	// Syarat `coins >= delta` ada di klausa WHERE, jadi pengurangan dan
	// pemeriksaan saldo terjadi dalam satu pernyataan (atomik).
	res := r.db.Model(&models.User{}).
		Where("id = ? AND deleted_at IS NULL AND coins >= ?", userID, delta).
		UpdateColumn("coins", gorm.Expr("coins - ?", delta))
	if res.Error != nil {
		return false, res.Error
	}
	return res.RowsAffected == 1, nil
}

func (r *userRepository) SoftDelete(id uint64) error {
	return r.db.Model(&models.User{}).Where("id = ?", id).
		Updates(map[string]any{
			"deleted_at": gorm.Expr("NOW()"),
			"email":      gorm.Expr("'deleted+' || id::text || '@deleted.altverse.local'"),
			"username":   nil,
		}).Error
}

func (r *userRepository) CreateRefreshToken(token *models.RefreshToken) error {
	return r.db.Create(token).Error
}

func (r *userRepository) FindRefreshToken(jti string) (*models.RefreshToken, error) {
	var token models.RefreshToken
	err := r.db.Where("token_id = ?", jti).First(&token).Error
	return &token, err
}

func (r *userRepository) DeleteRefreshToken(jti string) error {
	return r.db.Where("token_id = ?", jti).Delete(&models.RefreshToken{}).Error
}

func (r *userRepository) DeleteAllRefreshTokens(userID uint64) error {
	return r.db.Where("user_id = ?", userID).Delete(&models.RefreshToken{}).Error
}

// ResetAccountPassword sets a new credential and invalidates existing sessions
// atomically. The deleted_at predicate prevents an erased account from being
// restored by an already-open password reset flow.
func (r *userRepository) ResetAccountPassword(ctx context.Context, userID uint64, hash string) error {
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		result := tx.Model(&models.User{}).Where("id = ? AND deleted_at IS NULL", userID).
			Updates(map[string]any{
				"password": hash, "password_auth": true,
				"token_valid_after": gorm.Expr("GREATEST(clock_timestamp(), token_valid_after + interval '1 microsecond')"),
			})
		if result.Error != nil {
			return result.Error
		}
		if result.RowsAffected != 1 {
			return gorm.ErrRecordNotFound
		}
		return tx.Where("user_id = ?", userID).Delete(&models.RefreshToken{}).Error
	})
}

func (r *userRepository) FindPopularAuthors(limit int) ([]models.User, error) {
	var users []models.User
	// Subquery: count followers per author, then left join to filter only author-role users.
	err := r.db.
		Joins("LEFT JOIN (SELECT followed_id, COUNT(*) AS follower_count FROM soc_follows GROUP BY followed_id) fc ON fc.followed_id = usr_users.id").
		Where("usr_users.role = 'author' AND usr_users.deleted_at IS NULL").
		Where(accountstate.ActiveSQL("usr_users")).
		Order("COALESCE(fc.follower_count, 0) DESC, usr_users.id DESC").
		Limit(limit).
		Find(&users).Error
	return users, err
}
