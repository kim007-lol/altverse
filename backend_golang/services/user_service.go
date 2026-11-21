package services

import (
	"errors"
	"strings"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/moderation"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

type UpdateProfileInput struct {
	Role            *string
	Name            *string
	PenName         *string
	Bio             *string
	ThemePreference *string
	Username        *string
	ThemeColor      *string
	SocialLinks     *string // JSON mentah dari klien (kolom jsonb)
	AvatarURL       *string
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

	// roleProfiles menjaga tabel profil per-peran tetap sinkron saat profil
	// diedit, sehingga perubahan tidak hilang ketika pengguna berganti peran.
	// Nil bila belum dirangkai: jalur lama tetap berfungsi.
	roleProfiles repositories.RoleProfileRepository
}

// UserServiceOption menyuntik dependensi tambahan tanpa mengubah pemanggil lama.
type UserServiceOption func(*userService)

// WithUserRoleProfiles mengaktifkan sinkronisasi profil per-peran pada layanan
// pengguna (nama berbeda dari opsi auth agar tidak bentrok dalam satu package).
func WithUserRoleProfiles(repo repositories.RoleProfileRepository) UserServiceOption {
	return func(s *userService) { s.roleProfiles = repo }
}

func NewUserService(userRepo repositories.UserRepository, opts ...UserServiceOption) UserService {
	s := &userService{userRepo: userRepo}
	for _, apply := range opts {
		if apply != nil {
			apply(s)
		}
	}
	return s
}

func seedRoleProfileFromUser(user *models.User, role string) map[string]any {
	values := map[string]any{}
	if user == nil {
		return values
	}
	if strings.TrimSpace(user.Name) != "" {
		values["display_name"] = user.Name
	}
	if role == models.RoleAuthor && user.PenName != nil && strings.TrimSpace(*user.PenName) != "" {
		values["pen_name"] = *user.PenName
		if _, ok := values["display_name"]; !ok {
			values["display_name"] = *user.PenName
		}
	}
	if user.Bio != nil {
		values["bio"] = *user.Bio
	}
	if user.AvatarURL != nil {
		values["avatar_url"] = *user.AvatarURL
	}
	if user.BannerURL != nil {
		values["banner_url"] = *user.BannerURL
	}
	if user.SocialLinks != nil {
		values["social_links"] = *user.SocialLinks
	}
	if user.Username != nil {
		values["username"] = *user.Username
	}
	return values
}

func overlayRoleProfileOnUser(user *models.User, role string, prof *models.UserRoleProfile) {
	if user == nil || prof == nil {
		return
	}
	if role == models.RoleAuthor {
		if prof.PenName != nil && strings.TrimSpace(*prof.PenName) != "" {
			user.PenName = prof.PenName
		}
		if prof.DisplayName != nil && strings.TrimSpace(*prof.DisplayName) != "" {
			user.Name = *prof.DisplayName
		} else if prof.PenName != nil && strings.TrimSpace(*prof.PenName) != "" {
			user.Name = *prof.PenName
		}
	} else {
		if prof.DisplayName != nil && strings.TrimSpace(*prof.DisplayName) != "" {
			user.Name = *prof.DisplayName
		}
	}
	// Field identitas visual & sosmed wajib terisolasi penuh per-role (termasuk
	// saat nil/kosong) agar bio, avatar, banner, dan social_links tidak bocor
	// antar profil Reader dan Author.
	user.Bio = prof.Bio
	user.AvatarURL = prof.AvatarURL
	user.BannerURL = prof.BannerURL
	user.SocialLinks = prof.SocialLinks
	if prof.Username != nil && strings.TrimSpace(*prof.Username) != "" {
		user.Username = prof.Username
	}
}

func (s *userService) GetProfile(userID uint64) (*models.User, error) {
	user, err := s.userRepo.FindByID(userID)
	if err != nil {
		return nil, errorhandler.NewNotFound("Pengguna tidak ditemukan.")
	}
	if s.roleProfiles != nil && (user.Role == models.RoleReader || user.Role == models.RoleAuthor) {
		if prof, err := s.roleProfiles.Find(userID, user.Role); err == nil && prof != nil {
			overlayRoleProfileOnUser(user, user.Role, prof)
		}
	}
	return user, nil
}

// UpdateProfile hanya menulis kolom yang dikirim klien. Memakai Save() akan
// menulis ulang seluruh baris dari snapshot lama, sehingga kolom yang berubah
// bersamaan (mis. `coins` dari webhook top-up) ikut kembali ke nilai lama.
func (s *userService) UpdateProfile(userID uint64, input UpdateProfileInput) (*models.User, error) {
	if err := moderation.CheckFields(input.Bio); err != nil {
		return nil, errorhandler.NewValidation(err.Error())
	}
	currentUser, err := s.userRepo.FindByID(userID)
	if err != nil {
		return nil, errorhandler.NewNotFound("Pengguna tidak ditemukan.")
	}

	activeRole := currentUser.Role
	if activeRole != models.RoleAuthor && activeRole != models.RoleReader {
		activeRole = models.RoleReader
	}
	targetRole := activeRole
	if input.Role != nil && (*input.Role == models.RoleReader || *input.Role == models.RoleAuthor) {
		targetRole = *input.Role
	}

	if s.roleProfiles != nil {
		// Pastikan role aktif yang sedang berjalan sudah punya snapshot di
		// usr_role_profiles sebelum kita menulis perubahan baru.
		if existing, err := s.roleProfiles.Find(userID, activeRole); err == nil && existing == nil {
			_ = s.roleProfiles.Upsert(userID, activeRole, seedRoleProfileFromUser(currentUser, activeRole))
		}

		profileValues := map[string]any{}
		if targetRole == models.RoleReader {
			if input.Name != nil {
				profileValues["display_name"] = *input.Name
			}
		} else {
			if input.PenName != nil {
				profileValues["pen_name"] = *input.PenName
				if input.Name == nil {
					profileValues["display_name"] = *input.PenName
				}
			}
			if input.Name != nil {
				profileValues["display_name"] = *input.Name
			}
		}
		if input.Bio != nil {
			profileValues["bio"] = *input.Bio
		}
		if input.Username != nil {
			profileValues["username"] = *input.Username
		}
		if input.SocialLinks != nil {
			profileValues["social_links"] = *input.SocialLinks
		}
		if input.AvatarURL != nil {
			profileValues["avatar_url"] = *input.AvatarURL
		}
		if len(profileValues) > 0 {
			_ = s.roleProfiles.Upsert(userID, targetRole, profileValues)
		}
	}

	values := map[string]any{}
	if input.ThemePreference != nil {
		values["theme_preference"] = *input.ThemePreference
	}
	if input.ThemeColor != nil {
		values["theme_color"] = input.ThemeColor
	}

	// Hanya sinkronkan kolom identitas usr_users bila pengeditan menargetkan
	// role yang sedang aktif (atau jalur tanpa roleProfiles). Dengan begitu,
	// mengedit profil Reader tidak pernah menimpa pen_name/bio/social_links Author,
	// dan mengedit profil Author tidak pernah menimpa profil Reader.
	if s.roleProfiles == nil || targetRole == activeRole {
		if targetRole == models.RoleReader {
			if input.Name != nil {
				values["name"] = *input.Name
			}
			if s.roleProfiles == nil && input.PenName != nil {
				values["pen_name"] = input.PenName
			}
		} else {
			if input.PenName != nil {
				values["pen_name"] = input.PenName
				if input.Name == nil {
					values["name"] = *input.PenName
				}
			}
			if input.Name != nil {
				values["name"] = *input.Name
			}
		}
		if input.Bio != nil {
			values["bio"] = input.Bio
		}
		if input.Username != nil {
			values["username"] = input.Username
		}
		if input.SocialLinks != nil {
			values["social_links"] = input.SocialLinks
		}
		if input.AvatarURL != nil {
			values["avatar_url"] = *input.AvatarURL
		}
	} else if targetRole == models.RoleAuthor && input.PenName != nil {
		// Jaga kolom pen_name di usr_users tetap mutakhir untuk query kartu seri.
		values["pen_name"] = input.PenName
	}

	if len(values) > 0 {
		if err := s.userRepo.UpdateColumns(userID, values); err != nil {
			return nil, errorhandler.NewInternalError("Gagal menyimpan profil.")
		}
	}

	return s.GetProfile(userID)
}

// SetBanner menyimpan URL banner; nil berarti hapus banner.
func (s *userService) SetBanner(userID uint64, bannerURL *string) error {
	if err := s.userRepo.UpdateColumns(userID, map[string]any{"banner_url": bannerURL}); err != nil {
		return errorhandler.NewInternalError("Gagal menyimpan banner.")
	}
	if s.roleProfiles != nil {
		if user, err := s.userRepo.FindByID(userID); err == nil {
			_ = s.roleProfiles.Upsert(userID, user.Role, map[string]any{"banner_url": bannerURL})
		}
	}
	return nil
}

func (s *userService) UpdateAvatar(userID uint64, avatarURL string) error {
	if err := s.userRepo.UpdateColumns(userID, map[string]any{"avatar_url": avatarURL}); err != nil {
		return errorhandler.NewInternalError("Gagal menyimpan foto profil.")
	}
	if s.roleProfiles != nil {
		if user, err := s.userRepo.FindByID(userID); err == nil {
			_ = s.roleProfiles.Upsert(userID, user.Role, map[string]any{"avatar_url": avatarURL})
		}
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
// lama - saldo yang baru bertambah (mis. dari webhook top-up) bisa tertimpa,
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
