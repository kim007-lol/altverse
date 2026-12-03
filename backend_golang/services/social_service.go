package services

import (
	"errors"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/moderation"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

type CreateCommentInput struct {
	EpisodeID uint64
	ParentID  *uint64
	Content   string
}

type SocialService interface {
	Follow(followerID, followedID uint64) error
	Unfollow(followerID, followedID uint64) error
	RemoveFollower(authorID, followerID uint64) error
	ToggleFollow(followerID, followedID uint64) (following bool, err error)
	IsFollowing(followerID, followedID uint64) (bool, error)
	GetFollowers(userID uint64, page, perPage int) ([]models.Follow, int64, error)
	GetFollowing(userID uint64, page, perPage int) ([]models.Follow, int64, error)
	Bookmark(userID, seriesID uint64) error
	Unbookmark(userID, seriesID uint64) error
	ToggleBookmark(userID, seriesID uint64) (bookmarked bool, err error)
	IsBookmarked(userID, seriesID uint64) (bool, error)
	GetBookmarks(userID uint64, page, perPage int) ([]models.Bookmark, int64, error)
	ToggleEpisodeLike(userID, episodeID uint64) (liked bool, err error)
	// LikeSeries bersifat permanen (sekali like tidak bisa dibatalkan).
	// created hanya true saat baris like baru benar-benar dibuat.
	LikeSeries(userID, seriesID uint64) (liked bool, created bool, err error)
	HasLikedSeries(userID, seriesID uint64) (bool, error)
	IsEpisodeLiked(userID, episodeID uint64) (bool, error)
	CountEpisodeLikes(episodeID uint64) (int64, error)
	GetComments(episodeID uint64, page, perPage int, viewerID uint64) ([]models.Comment, int64, error)
	CreateComment(userID uint64, input CreateCommentInput) (*models.Comment, error)
	DeleteComment(commentID, userID uint64) error
	// ToggleCommentLike membalik suka satu komentar. Mengembalikan galat
	// NotFound bila komentarnya tidak ada / sudah dihapus, sehingga controller
	// tidak perlu menyentuh database sendiri.
	ToggleCommentLike(userID, commentID uint64) (liked bool, likesCount int64, err error)
}

type SocialServiceOption func(*socialService)

// WithFollowUsers memasang repository akun dan profil peran supaya aturan arah
// jejaring sosial (hanya Reader yang bisa melakukan Follow, dan hanya Author
// yang bisa menjadi target Follow) ditegakkan hingga lapisan service.
func WithFollowUsers(userRepo repositories.UserRepository, roleProfiles repositories.RoleProfileRepository) SocialServiceOption {
	return func(s *socialService) {
		s.userRepo = userRepo
		s.roleProfiles = roleProfiles
	}
}

type socialService struct {
	socialRepo   repositories.SocialRepository
	userRepo     repositories.UserRepository
	roleProfiles repositories.RoleProfileRepository
}

func NewSocialService(socialRepo repositories.SocialRepository, opts ...SocialServiceOption) SocialService {
	s := &socialService{socialRepo: socialRepo}
	for _, opt := range opts {
		if opt != nil {
			opt(s)
		}
	}
	return s
}

func (s *socialService) isAuthorTarget(target *models.User) (bool, error) {
	if target == nil || target.DeletedAt != nil || target.Role == models.RoleAdmin {
		return false, nil
	}
	if target.Role == models.RoleAuthor {
		return true, nil
	}
	if s.roleProfiles != nil {
		return s.roleProfiles.HasAuthorProfile(target.ID)
	}
	return false, nil
}

func (s *socialService) validateFollowActor(followerID uint64) error {
	if followerID == 0 {
		return errorhandler.NewBadRequest("invalid user id")
	}
	if s.userRepo == nil {
		return nil
	}
	follower, err := s.userRepo.FindByID(followerID)
	if err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return errorhandler.NewNotFound("Pengguna tidak ditemukan.")
		}
		return errorhandler.NewInternalError("")
	}
	if follower.DeletedAt != nil {
		return errorhandler.NewNotFound("Pengguna tidak ditemukan.")
	}
	if follower.Role != models.RoleReader {
		return errorhandler.NewForbidden("Hanya akun mode Reader yang dapat mengikuti kreator. Beralih ke mode Reader terlebih dahulu.")
	}
	return nil
}

func (s *socialService) validateFollowTarget(followedID uint64) error {
	if followedID == 0 {
		return errorhandler.NewBadRequest("invalid user id")
	}
	if s.userRepo == nil {
		return nil
	}
	target, err := s.userRepo.FindByID(followedID)
	if err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return errorhandler.NewNotFound("Author tidak ditemukan.")
		}
		return errorhandler.NewInternalError("")
	}
	if target.DeletedAt != nil {
		return errorhandler.NewNotFound("Author tidak ditemukan.")
	}
	if target.Role == models.RoleAdmin {
		return errorhandler.NewForbidden("Hanya akun Author yang dapat diikuti.")
	}
	isAuthor, err := s.isAuthorTarget(target)
	if err != nil {
		return errorhandler.NewInternalError("")
	}
	if !isAuthor {
		return errorhandler.NewBadRequest("Hanya akun Author yang dapat diikuti. Akun Reader tidak dapat di-follow.")
	}
	return nil
}

func (s *socialService) Follow(followerID, followedID uint64) error {
	if followerID == followedID {
		return errorhandler.NewBadRequest("cannot follow yourself")
	}
	if err := s.validateFollowActor(followerID); err != nil {
		return err
	}
	if err := s.validateFollowTarget(followedID); err != nil {
		return err
	}
	already, err := s.socialRepo.IsFollowing(followerID, followedID)
	if err != nil {
		return errorhandler.NewInternalError("")
	}
	if already {
		return errorhandler.NewConflict("Kamu sudah mengikuti pengguna ini.")
	}
	if err := s.socialRepo.Follow(followerID, followedID); err != nil {
		// A concurrent double-tap can slip past the pre-check; the unique
		// constraint then surfaces as a clean 409 rather than a 500.
		if errors.Is(err, gorm.ErrDuplicatedKey) {
			return errorhandler.NewConflict("Kamu sudah mengikuti pengguna ini.")
		}
		return errorhandler.NewInternalError("")
	}
	return nil
}

func (s *socialService) Unfollow(followerID, followedID uint64) error {
	if err := s.validateFollowActor(followerID); err != nil {
		return err
	}
	return s.socialRepo.Unfollow(followerID, followedID)
}

// RemoveFollower allows an Author (in active author mode) to remove one of
// their followers. Unlike Unfollow, the caller is the followed author and the
// target is the reader following them.
func (s *socialService) RemoveFollower(authorID, followerID uint64) error {
	if authorID == 0 || followerID == 0 {
		return errorhandler.NewBadRequest("invalid user id")
	}
	if authorID == followerID {
		return errorhandler.NewBadRequest("cannot remove yourself")
	}
	if s.userRepo != nil {
		author, err := s.userRepo.FindByID(authorID)
		if err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return errorhandler.NewNotFound("Author tidak ditemukan.")
			}
			return errorhandler.NewInternalError("")
		}
		if author.DeletedAt != nil {
			return errorhandler.NewNotFound("Author tidak ditemukan.")
		}
		if author.Role != models.RoleAuthor {
			return errorhandler.NewForbidden("Hanya akun mode Author yang dapat menghapus pengikut. Beralih ke mode Author terlebih dahulu.")
		}
	}
	already, err := s.socialRepo.IsFollowing(followerID, authorID)
	if err != nil {
		return errorhandler.NewInternalError("")
	}
	if !already {
		return errorhandler.NewNotFound("Pengguna tersebut tidak mengikuti akunmu.")
	}
	if err := s.socialRepo.Unfollow(followerID, authorID); err != nil {
		return errorhandler.NewInternalError("")
	}
	return nil
}

// ToggleFollow follows when not yet following, unfollows otherwise.
// Returns the resulting follow state.
func (s *socialService) ToggleFollow(followerID, followedID uint64) (bool, error) {
	if followerID == followedID {
		return false, errorhandler.NewBadRequest("cannot follow yourself")
	}
	if err := s.validateFollowActor(followerID); err != nil {
		return false, err
	}
	already, err := s.socialRepo.IsFollowing(followerID, followedID)
	if err != nil {
		return false, errorhandler.NewInternalError("")
	}
	if already {
		return false, s.socialRepo.Unfollow(followerID, followedID)
	}
	if err := s.validateFollowTarget(followedID); err != nil {
		return false, err
	}
	if err := s.socialRepo.Follow(followerID, followedID); err != nil {
		return false, errorhandler.NewInternalError("")
	}
	return true, nil
}

func (s *socialService) IsFollowing(followerID, followedID uint64) (bool, error) {
	if s.userRepo != nil && followerID > 0 {
		if err := s.validateFollowActor(followerID); err != nil {
			return false, nil
		}
	}
	return s.socialRepo.IsFollowing(followerID, followedID)
}

func (s *socialService) GetFollowers(userID uint64, page, perPage int) ([]models.Follow, int64, error) {
	if s.userRepo != nil {
		target, err := s.userRepo.FindByID(userID)
		if err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return nil, 0, errorhandler.NewNotFound("Author tidak ditemukan.")
			}
			return nil, 0, errorhandler.NewInternalError("")
		}
		isAuthor, err := s.isAuthorTarget(target)
		if err != nil {
			return nil, 0, errorhandler.NewInternalError("")
		}
		if !isAuthor {
			return nil, 0, errorhandler.NewForbidden("Daftar pengikut hanya tersedia untuk akun Author.")
		}
	}
	return s.socialRepo.GetFollowers(userID, page, perPage)
}

func (s *socialService) GetFollowing(userID uint64, page, perPage int) ([]models.Follow, int64, error) {
	if s.userRepo != nil {
		user, err := s.userRepo.FindByID(userID)
		if err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return nil, 0, errorhandler.NewNotFound("Pengguna tidak ditemukan.")
			}
			return nil, 0, errorhandler.NewInternalError("")
		}
		if user.DeletedAt != nil {
			return nil, 0, errorhandler.NewNotFound("Pengguna tidak ditemukan.")
		}
		if user.Role != models.RoleReader {
			return nil, 0, errorhandler.NewForbidden("Author tidak memiliki daftar Following. Beralih ke mode Reader untuk melihat kreator yang diikuti.")
		}
	}
	return s.socialRepo.GetFollowing(userID, page, perPage)
}

func (s *socialService) Bookmark(userID, seriesID uint64) error {
	already, err := s.socialRepo.IsBookmarked(userID, seriesID)
	if err != nil {
		return errorhandler.NewInternalError("")
	}
	if already {
		return errorhandler.NewConflict("Series ini sudah ada di bookmark kamu.")
	}
	if err := s.socialRepo.Bookmark(userID, seriesID); err != nil {
		if errors.Is(err, gorm.ErrDuplicatedKey) {
			return errorhandler.NewConflict("Series ini sudah ada di bookmark kamu.")
		}
		return errorhandler.NewInternalError("")
	}
	return nil
}

func (s *socialService) Unbookmark(userID, seriesID uint64) error {
	return s.socialRepo.Unbookmark(userID, seriesID)
}

// ToggleBookmark bookmarks when not yet bookmarked, removes it otherwise.
// Returns the resulting bookmark state.
func (s *socialService) ToggleBookmark(userID, seriesID uint64) (bool, error) {
	already, err := s.socialRepo.IsBookmarked(userID, seriesID)
	if err != nil {
		return false, errorhandler.NewInternalError("")
	}
	if already {
		return false, s.socialRepo.Unbookmark(userID, seriesID)
	}
	return true, s.socialRepo.Bookmark(userID, seriesID)
}

func (s *socialService) IsBookmarked(userID, seriesID uint64) (bool, error) {
	return s.socialRepo.IsBookmarked(userID, seriesID)
}

func (s *socialService) GetBookmarks(userID uint64, page, perPage int) ([]models.Bookmark, int64, error) {
	return s.socialRepo.GetBookmarks(userID, page, perPage)
}

// LikeSeries menyukai seri secara permanen. Like bersifat satu arah: sekali
// tersimpan, tidak bisa dibatalkan, jadi panggilan berulang tidak mengubah
// apa pun. Mengembalikan true bila seri kini dalam keadaan disukai, dan
// created=true hanya saat baris like baru benar-benar dibuat (dipakai pemanggil
// untuk memutuskan apakah notifikasi perlu dikirim).
func (s *socialService) LikeSeries(userID, seriesID uint64) (liked bool, created bool, err error) {
	if userID == 0 || seriesID == 0 {
		return false, false, errorhandler.NewBadRequest("invalid like target")
	}
	inserted, err := s.socialRepo.LikeSeriesOnce(userID, seriesID)
	if err != nil {
		return false, false, errorhandler.NewInternalError("")
	}
	return true, inserted, nil
}

// HasLikedSeries melaporkan apakah user sudah menyukai seri. Dipakai UI untuk
// mengunci tombol like setelah like pertama.
func (s *socialService) HasLikedSeries(userID, seriesID uint64) (bool, error) {
	if userID == 0 || seriesID == 0 {
		return false, nil
	}
	return s.socialRepo.IsSeriesLiked(userID, seriesID)
}

func (s *socialService) ToggleEpisodeLike(userID, episodeID uint64) (bool, error) {
	liked, err := s.socialRepo.IsEpisodeLiked(userID, episodeID)
	if err != nil {
		return false, errorhandler.NewInternalError("")
	}
	if liked {
		return false, s.socialRepo.UnlikeEpisode(userID, episodeID)
	}
	return true, s.socialRepo.LikeEpisode(userID, episodeID)
}

func (s *socialService) IsEpisodeLiked(userID, episodeID uint64) (bool, error) {
	return s.socialRepo.IsEpisodeLiked(userID, episodeID)
}

func (s *socialService) CountEpisodeLikes(episodeID uint64) (int64, error) {
	return s.socialRepo.CountEpisodeLikes(episodeID)
}

func (s *socialService) GetComments(episodeID uint64, page, perPage int, viewerID uint64) ([]models.Comment, int64, error) {
	return s.socialRepo.FindCommentsByEpisodeID(episodeID, page, perPage, viewerID)
}

func (s *socialService) CreateComment(userID uint64, input CreateCommentInput) (*models.Comment, error) {
	if err := moderation.CheckUGC(input.Content); err != nil {
		return nil, errorhandler.NewValidation(err.Error())
	}
	if input.ParentID != nil {
		parent, err := s.socialRepo.FindCommentByID(*input.ParentID)
		if err != nil {
			return nil, errorhandler.NewNotFound("Komentar yang kamu balas tidak ditemukan.")
		}
		// Balasan harus berada di thread yang sama. Tanpa cek ini, balasan ke
		// komentar episode lain akan tersimpan dengan episode_id baru tetapi
		// parent_id dari episode lama, sehingga muncul di dua thread sekaligus.
		if parent.EpisodeID != input.EpisodeID {
			return nil, errorhandler.NewBadRequest("Komentar yang dibalas bukan dari episode ini.")
		}
		// Only one level of nesting allowed
		if parent.ParentID != nil {
			return nil, errorhandler.NewBadRequest("cannot reply to a reply")
		}
	}

	comment := &models.Comment{
		UserID:    userID,
		EpisodeID: input.EpisodeID,
		ParentID:  input.ParentID,
		Content:   input.Content,
	}
	if err := s.socialRepo.CreateComment(comment); err != nil {
		return nil, errorhandler.NewInternalError("failed to create comment")
	}
	return comment, nil
}

func (s *socialService) DeleteComment(commentID, userID uint64) error {
	comment, err := s.socialRepo.FindCommentByID(commentID)
	if err != nil {
		return errorhandler.NewNotFound("Komentar tidak ditemukan.")
	}
	if comment.UserID != userID {
		return errorhandler.NewForbidden("Kamu hanya bisa menghapus komentar milikmu sendiri.")
	}
	return s.socialRepo.DeleteComment(commentID)
}

// ToggleCommentLike memvalidasi keberadaan komentar lebih dulu, baru membalik
// status sukanya. Sebelumnya controller menyentuh database langsung dan
// mengabaikan galat, sehingga menyukai komentar yang tidak ada tetap menjawab
// sukses dengan hitungan 0.
func (s *socialService) ToggleCommentLike(userID, commentID uint64) (bool, int64, error) {
	if userID == 0 || commentID == 0 {
		return false, 0, errorhandler.NewBadRequest("invalid like target")
	}
	if _, err := s.socialRepo.FindCommentByID(commentID); err != nil {
		return false, 0, errorhandler.NewNotFound("Komentar tidak ditemukan.")
	}
	liked, count, err := s.socialRepo.ToggleCommentLike(userID, commentID)
	if err != nil {
		return false, 0, errorhandler.NewInternalError("")
	}
	return liked, count, nil
}
