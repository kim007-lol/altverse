package services

import (
	"fmt"
	"strings"

	"aureader/backend/models"
	"aureader/backend/repositories"
)

// ActorIdentity holds human-readable naming fields for notification messages.
type ActorIdentity struct {
	DisplayName string
	Username    string
}

// PrimaryName returns display name first, falling back to "@username" when available.
func (a ActorIdentity) PrimaryName() string {
	if name := strings.TrimSpace(a.DisplayName); name != "" {
		return name
	}
	if handle := strings.TrimPrefix(strings.TrimSpace(a.Username), "@"); handle != "" {
		return "@" + handle
	}
	return ""
}

// FormattedLabel returns "DisplayName (@username)" when both are distinct, or the available name.
func (a ActorIdentity) FormattedLabel() string {
	name := strings.TrimSpace(a.DisplayName)
	handle := strings.TrimPrefix(strings.TrimSpace(a.Username), "@")
	if name != "" && handle != "" && !strings.EqualFold(name, handle) {
		return fmt.Sprintf("%s (@%s)", name, handle)
	}
	if name != "" {
		return name
	}
	if handle != "" {
		return "@" + handle
	}
	return ""
}

// ActorIdentityResolver optionally provides role-isolated actor display identity.
type ActorIdentityResolver interface {
	ResolveActorIdentity(userID uint64, role string) ActorIdentity
}

// UserIdentityWirer attaches user and role profile repositories for actor name resolution.
type UserIdentityWirer interface {
	SetUserIdentity(userRepo repositories.UserRepository, roleProfiles repositories.RoleProfileRepository)
}

// ResolveActorIdentityFromRepos resolves display name and username strictly per role
// (reader vs author) using usr_role_profiles first and falling back to usr_users.
func ResolveActorIdentityFromRepos(
	userRepo repositories.UserRepository,
	roleProfiles repositories.RoleProfileRepository,
	userID uint64,
	role string,
) ActorIdentity {
	if userID == 0 {
		return ActorIdentity{}
	}
	var out ActorIdentity
	var hasRoleProfile bool

	if roleProfiles != nil {
		if prof, err := roleProfiles.Find(userID, role); err == nil && prof != nil {
			hasRoleProfile = true
			if role == models.RoleAuthor && prof.PenName != nil && strings.TrimSpace(*prof.PenName) != "" {
				out.DisplayName = strings.TrimSpace(*prof.PenName)
			} else if prof.DisplayName != nil && strings.TrimSpace(*prof.DisplayName) != "" {
				out.DisplayName = strings.TrimSpace(*prof.DisplayName)
			}
			if prof.Username != nil && strings.TrimSpace(*prof.Username) != "" {
				out.Username = strings.TrimSpace(*prof.Username)
			}
		}
	}

	if userRepo != nil && (!hasRoleProfile || out.DisplayName == "" || out.Username == "") {
		if u, err := userRepo.FindByID(userID); err == nil && u != nil {
			if out.Username == "" && u.Username != nil && strings.TrimSpace(*u.Username) != "" {
				out.Username = strings.TrimSpace(*u.Username)
			}
			if out.DisplayName == "" && !hasRoleProfile {
				if role == models.RoleAuthor && u.PenName != nil && strings.TrimSpace(*u.PenName) != "" {
					out.DisplayName = strings.TrimSpace(*u.PenName)
				} else if strings.TrimSpace(u.Name) != "" {
					out.DisplayName = strings.TrimSpace(u.Name)
				}
			} else if out.DisplayName == "" && role == models.RoleAuthor {
				if u.PenName != nil && strings.TrimSpace(*u.PenName) != "" {
					out.DisplayName = strings.TrimSpace(*u.PenName)
				} else if strings.TrimSpace(u.Name) != "" {
					out.DisplayName = strings.TrimSpace(u.Name)
				}
			}
		}
	}

	return out
}

// ResolveAuthorDisplayName resolves an author's display name for a series notification,
// checking usr_role_profiles (role=author), userRepo, and finally series.Author.
func ResolveAuthorDisplayName(
	userRepo repositories.UserRepository,
	roleProfiles repositories.RoleProfileRepository,
	series *models.Series,
) string {
	if series == nil {
		return ""
	}
	if ident := ResolveActorIdentityFromRepos(userRepo, roleProfiles, series.AuthorID, models.RoleAuthor); ident.PrimaryName() != "" {
		return ident.PrimaryName()
	}
	if series.Author.PenName != nil && strings.TrimSpace(*series.Author.PenName) != "" {
		return strings.TrimSpace(*series.Author.PenName)
	}
	if strings.TrimSpace(series.Author.Name) != "" {
		return strings.TrimSpace(series.Author.Name)
	}
	if series.Author.Username != nil && strings.TrimSpace(*series.Author.Username) != "" {
		return "@" + strings.TrimPrefix(strings.TrimSpace(*series.Author.Username), "@")
	}
	return ""
}

// OwnerResolver menjawab satu pertanyaan kecil untuk para produser notifikasi:
// "siapa penerima notifikasi untuk objek ini?" Rantai lookup-nya
// episode → series → author dan comment → user; tidak ada yang mencapainya
// dari SocialService saat ini, jadi controller tidak punya jalan lain untuk
// mengetahui pemilik konten tanpa helper ini.
//
// Sengaja tanpa caching: resolver ini hanya dipanggil di jalur best-effort
// (fire-and-forget) setelah aksi user berhasil, bukan di hot path baca.
type OwnerResolver interface {
	// EpisodeOwner menelusuri episode → seri induk dan mengembalikan author
	// seri tersebut beserta id seri dan judul episode untuk body notifikasi.
	EpisodeOwner(episodeID uint64) (authorID uint64, seriesID uint64, episodeTitle string, err error)
	// SeriesOwner mengembalikan author dan judul sebuah seri.
	SeriesOwner(seriesID uint64) (authorID uint64, title string, err error)
	// CommentOwner mengembalikan pembuat komentar dan episode tempat komentar
	// itu berada (untuk like/balasan, penerimanya pemilik komentar, bukan
	// penulis episode).
	CommentOwner(commentID uint64) (authorID uint64, episodeID uint64, err error)
}

// ownerResolver merangkai ketiga repository gorm yang sudah ada; dia hanya
// membaca, tidak pernah menulis.
type ownerResolver struct {
	episodeRepo  repositories.EpisodeRepository
	seriesRepo   repositories.SeriesRepository
	socialRepo   repositories.SocialRepository
	userRepo     repositories.UserRepository
	roleProfiles repositories.RoleProfileRepository
}

func NewOwnerResolver(
	episodeRepo repositories.EpisodeRepository,
	seriesRepo repositories.SeriesRepository,
	socialRepo repositories.SocialRepository,
) OwnerResolver {
	return &ownerResolver{episodeRepo: episodeRepo, seriesRepo: seriesRepo, socialRepo: socialRepo}
}

func (r *ownerResolver) SetUserIdentity(userRepo repositories.UserRepository, roleProfiles repositories.RoleProfileRepository) {
	r.userRepo = userRepo
	r.roleProfiles = roleProfiles
}

func (r *ownerResolver) ResolveActorIdentity(userID uint64, role string) ActorIdentity {
	return ResolveActorIdentityFromRepos(r.userRepo, r.roleProfiles, userID, role)
}

func (r *ownerResolver) EpisodeOwner(episodeID uint64) (uint64, uint64, string, error) {
	ep, err := r.episodeRepo.FindByID(episodeID)
	if err != nil {
		return 0, 0, "", err
	}
	series, err := r.seriesRepo.FindByID(ep.SeriesID)
	if err != nil {
		return 0, 0, "", err
	}
	return series.AuthorID, series.ID, ep.Title, nil
}

func (r *ownerResolver) SeriesOwner(seriesID uint64) (uint64, string, error) {
	series, err := r.seriesRepo.FindByID(seriesID)
	if err != nil {
		return 0, "", err
	}
	return series.AuthorID, series.Title, nil
}

func (r *ownerResolver) CommentOwner(commentID uint64) (uint64, uint64, error) {
	comment, err := r.socialRepo.FindCommentByID(commentID)
	if err != nil || comment == nil {
		return 0, 0, err
	}
	return comment.UserID, comment.EpisodeID, nil
}
