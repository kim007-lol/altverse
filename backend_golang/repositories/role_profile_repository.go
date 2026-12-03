package repositories

import (
	"errors"

	"aureader/backend/models"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// RoleProfileRepository menyimpan identitas tampilan per peran. Satu akun boleh
// punya satu profil reader dan satu profil author yang saling independen.
type RoleProfileRepository interface {
	Find(userID uint64, role string) (*models.UserRoleProfile, error)
	FindAll(userID uint64) ([]models.UserRoleProfile, error)
	// Upsert membuat atau memperbarui profil untuk (userID, role). Hanya kolom
	// yang dikirim pada `values` yang ditulis.
	Upsert(userID uint64, role string, values map[string]any) error
	// HasAuthorProfile true bila akun punya profil author. Ini penanda penulis
	// sejati, lepas dari role yang sedang aktif.
	HasAuthorProfile(userID uint64) (bool, error)
}

type roleProfileRepository struct{ db *gorm.DB }

func NewRoleProfileRepository(db *gorm.DB) RoleProfileRepository {
	return &roleProfileRepository{db: db}
}

func (r *roleProfileRepository) Find(userID uint64, role string) (*models.UserRoleProfile, error) {
	var p models.UserRoleProfile
	err := r.db.Where("user_id = ? AND role = ?", userID, role).First(&p).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		// Profil belum ada bukan kesalahan pemanggil: switch-role ke peran yang
		// belum pernah dipakai memang belum punya baris.
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &p, nil
}

func (r *roleProfileRepository) FindAll(userID uint64) ([]models.UserRoleProfile, error) {
	var rows []models.UserRoleProfile
	err := r.db.Where("user_id = ?", userID).Find(&rows).Error
	return rows, err
}

func (r *roleProfileRepository) Upsert(userID uint64, role string, values map[string]any) error {
	// Bangun map kolom yang akan di-insert, selalu sertakan kunci. Baris harus
	// ada walau `values` kosong: memanggil switch-role tanpa mengisi profil apa
	// pun tetap harus menghasilkan baris - itulah yang menandai akun ini punya
	// profil author.
	cols := map[string]any{"user_id": userID, "role": role}
	updates := []string{"updated_at"}
	for k, v := range values {
		cols[k] = v
		updates = append(updates, k)
	}

	return r.db.Transaction(func(tx *gorm.DB) error {
		// An in-flight profile edit must not repopulate an erased account.
		var owner models.User
		if err := tx.Select("id").Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ? AND deleted_at IS NULL", userID).Take(&owner).Error; err != nil {
			return err
		}
		return tx.Clauses(clause.OnConflict{
			Columns:   []clause.Column{{Name: "user_id"}, {Name: "role"}},
			DoUpdates: clause.AssignmentColumns(updates),
		}).Model(&models.UserRoleProfile{}).Create(cols).Error
	})
}

func (r *roleProfileRepository) HasAuthorProfile(userID uint64) (bool, error) {
	var count int64
	err := r.db.Model(&models.UserRoleProfile{}).
		Where("user_id = ? AND role = ?", userID, models.RoleAuthor).Count(&count).Error
	return count > 0, err
}
