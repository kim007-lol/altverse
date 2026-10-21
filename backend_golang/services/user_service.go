package services

import (
	"errors"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

type UpdateProfileInput struct {
	Name            *string
	PenName         *string
	Bio             *string
	ThemePreference *string
	Username        *string
	ThemeColor      *string
	SocialLinks     *string // JSON mentah dari klien (kolom jsonb)
}

type UserService interface {
	GetProfile(userID uint64) (*models.User, error)
	UpdateProfile(userID uint64, input UpdateProfileInput) (*models.User, error)
	UpdateAvatar(userID uint64, avatarURL string) error
	SetBanner(userID uint64, bannerURL *string) error
	GetCoins(userID uint64) (int, error)
	AddCoins(userID uint64, amount int) error
	DeductCoins(userID uint64, amount int) error
}

type userService struct {
	userRepo repositories.UserRepository
}

func NewUserService(userRepo repositories.UserRepository) UserService {
	return &userService{userRepo: userRepo}
}

func (s *userService) GetProfile(userID uint64) (*models.User, error) {
	user, err := s.userRepo.FindByID(userID)
	if err != nil {
		return nil, errorhandler.NewNotFound("Pengguna tidak ditemukan.")
	}
	return user, nil
}

// UpdateProfile hanya menulis kolom yang dikirim klien. Memakai Save() akan
// menulis ulang seluruh baris dari snapshot lama, sehingga kolom yang berubah
// bersamaan (mis. `coins` dari webhook top-up) ikut kembali ke nilai lama.
func (s *userService) UpdateProfile(userID uint64, input UpdateProfileInput) (*models.User, error) {
	values := map[string]any{}
	if input.Name != nil {
		values["name"] = *input.Name
	}
	if input.PenName != nil {
		values["pen_name"] = input.PenName
	}
	if input.Bio != nil {
		values["bio"] = input.Bio
	}
	if input.ThemePreference != nil {
		values["theme_preference"] = *input.ThemePreference
	}
	if input.Username != nil {
		values["username"] = input.Username
	}
	if input.ThemeColor != nil {
		values["theme_color"] = input.ThemeColor
	}
	if input.SocialLinks != nil {
		values["social_links"] = input.SocialLinks
	}

	if err := s.userRepo.UpdateColumns(userID, values); err != nil {
		return nil, errorhandler.NewInternalError("Gagal menyimpan profil.")
	}
	return s.userRepo.FindByID(userID)
}

// SetBanner menyimpan URL banner; nil berarti hapus banner.
func (s *userService) SetBanner(userID uint64, bannerURL *string) error {
	if err := s.userRepo.UpdateColumns(userID, map[string]any{"banner_url": bannerURL}); err != nil {
		return errorhandler.NewInternalError("Gagal menyimpan banner.")
	}
	return nil
}

func (s *userService) UpdateAvatar(userID uint64, avatarURL string) error {
	if err := s.userRepo.UpdateColumns(userID, map[string]any{"avatar_url": avatarURL}); err != nil {
		return errorhandler.NewInternalError("Gagal menyimpan foto profil.")
	}
	return nil
}

func (s *userService) GetCoins(userID uint64) (int, error) {
	user, err := s.userRepo.FindByID(userID)
	if err != nil {
		return 0, errorhandler.NewNotFound("Pengguna tidak ditemukan.")
	}
	return user.Coins, nil
}

// AddCoins dan DeductCoins memakai jalur atomik di repository. Versi lama
// membaca user lalu Save(), yang menulis ulang SELURUH kolom dari snapshot
// lama — saldo yang baru bertambah (mis. dari webhook top-up) bisa tertimpa,
// dan dua pemotongan bersamaan bisa lolos cek saldo dua kali.
func (s *userService) AddCoins(userID uint64, amount int) error {
	if err := s.userRepo.AddCoins(userID, amount); err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return errorhandler.NewNotFound("Pengguna tidak ditemukan.")
		}
		return errorhandler.NewInternalError("Gagal menambah koin.")
	}
	return nil
}

func (s *userService) DeductCoins(userID uint64, amount int) error {
	ok, err := s.userRepo.DeductCoins(userID, amount)
	if err != nil {
		return errorhandler.NewInternalError("Gagal mengurangi koin.")
	}
	if !ok {
		return errorhandler.NewInsufficientCoin()
	}
	return nil
}
