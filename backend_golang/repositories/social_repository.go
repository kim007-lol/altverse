package repositories

import (
	"aureader/backend/models"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type SocialRepository interface {
	Follow(followerID, followedID uint64) error
	Unfollow(followerID, followedID uint64) error
	IsFollowing(followerID, followedID uint64) (bool, error)
	GetFollowers(userID uint64, page, perPage int) ([]models.Follow, int64, error)
	GetFollowing(userID uint64, page, perPage int) ([]models.Follow, int64, error)
	// CountFollowers / CountFollowing dipakai evaluator badge. GetFollowers
	// juga mengembalikan halaman penuh lalu membuang isinya, padahal yang
	// dibutuhkan hanya total - COUNT(*) jauh lebih murah.
	CountFollowers(userID uint64) (int64, error)
	CountFollowing(userID uint64) (int64, error)
	// ListFollowerIDs mengembalikan seluruh follower_id dari satu author.
	// Dipakai fan-out notifikasi new_episode: yang dibutuhkan hanya id para
	// pengikut, bukan baris follow lengkap dengan preload user-nya.
	ListFollowerIDs(followedID uint64) ([]uint64, error)
	Bookmark(userID, seriesID uint64) error
	Unbookmark(userID, seriesID uint64) error
	IsBookmarked(userID, seriesID uint64) (bool, error)
	GetBookmarks(userID uint64, page, perPage int) ([]models.Bookmark, int64, error)
	// LikeSeriesOnce mencatat like permanen. Mengembalikan created=true hanya
	// bila baris baru dibuat; panggilan berulang mengembalikan created=false
	// tanpa menyentuh total_likes. UnlikeSeries tidak lagi disediakan: like
	// seri bersifat satu arah dan tidak bisa dibatalkan.
	LikeSeriesOnce(userID, seriesID uint64) (created bool, err error)
	IsSeriesLiked(userID, seriesID uint64) (bool, error)
	LikeEpisode(userID, episodeID uint64) error
	UnlikeEpisode(userID, episodeID uint64) error
	IsEpisodeLiked(userID, episodeID uint64) (bool, error)
	CountEpisodeLikes(episodeID uint64) (int64, error)
	// viewerID dipakai mengisi IsLiked per komentar; 0 (belum login) berarti
	// semua IsLiked false.
	FindCommentsByEpisodeID(episodeID uint64, page, perPage int, viewerID uint64) ([]models.Comment, int64, error)
	FindCommentByID(id uint64) (*models.Comment, error)
	CreateComment(comment *models.Comment) error
	UpdateComment(comment *models.Comment) error
	DeleteComment(id uint64) error
	// ToggleCommentLike membalik status suka satu komentar dan mengembalikan
	// (liked, likes_count) setelah perubahan. Dipisah ke repository supaya
	// penanganan error-nya eksplisit, bukan raw SQL di dalam controller.
	ToggleCommentLike(userID, commentID uint64) (liked bool, likesCount int64, err error)
	CountCommentLikes(commentID uint64) (int64, error)
}

type socialRepository struct{ db *gorm.DB }

func NewSocialRepository(db *gorm.DB) SocialRepository {
	return &socialRepository{db: db}
}

func (r *socialRepository) Follow(followerID, followedID uint64) error {
	return r.db.Create(&models.Follow{FollowerID: followerID, FollowedID: followedID}).Error
}

func (r *socialRepository) Unfollow(followerID, followedID uint64) error {
	return r.db.Where("follower_id = ? AND followed_id = ?", followerID, followedID).
		Delete(&models.Follow{}).Error
}

func (r *socialRepository) IsFollowing(followerID, followedID uint64) (bool, error) {
	var count int64
	err := r.db.Model(&models.Follow{}).
		Where("follower_id = ? AND followed_id = ?", followerID, followedID).Count(&count).Error
	return count > 0, err
}

// Order daftar bertingkat (offset/limit) harus selalu ditutup kolom unik.
// created_at pada soc_follows/soc_bookmarks tidak unik - dua follow yang
// terjadi di detik yang sama bisa berpindah posisi antar halaman, sehingga
// primary key-nya (follower_id/followed_id/series_id) ikut dipakai sebagai
// tiebreaker.
const (
	followerListOrder  = "created_at DESC, follower_id DESC"
	followingListOrder = "created_at DESC, followed_id DESC"
	bookmarkListOrder  = "created_at DESC, series_id DESC"
	commentListOrder   = "is_pinned DESC, created_at ASC, id ASC"
)

func (r *socialRepository) GetFollowers(userID uint64, page, perPage int) ([]models.Follow, int64, error) {
	var follows []models.Follow
	var total int64
	q := r.db.Model(&models.Follow{}).Where("followed_id = ?", userID)
	if err := q.Count(&total).Error; err != nil {
		return nil, 0, err
	}
	offset := (page - 1) * perPage
	// Pengikut terbaru lebih dulu; sebelumnya tidak ada ORDER BY sama sekali,
	// jadi urutan serah pada rencana eksekusi Postgres.
	err := q.Preload("Follower").Order(followerListOrder).Offset(offset).Limit(perPage).Find(&follows).Error
	return follows, total, err
}

func (r *socialRepository) GetFollowing(userID uint64, page, perPage int) ([]models.Follow, int64, error) {
	var follows []models.Follow
	var total int64
	q := r.db.Model(&models.Follow{}).Where("follower_id = ?", userID)
	if err := q.Count(&total).Error; err != nil {
		return nil, 0, err
	}
	offset := (page - 1) * perPage
	err := q.Preload("Followed").Order(followingListOrder).Offset(offset).Limit(perPage).Find(&follows).Error
	return follows, total, err
}

// CountFollowers menghitung jumlah pengikut tanpa mengambil halaman penuh.
// Evaluator badge hanya butuh angkanya.
func (r *socialRepository) CountFollowers(userID uint64) (int64, error) {
	var count int64
	err := r.db.Model(&models.Follow{}).Where("followed_id = ?", userID).Count(&count).Error
	return count, err
}

// CountFollowing menghitung jumlah akun yang diikuti user.
func (r *socialRepository) CountFollowing(userID uint64) (int64, error) {
	var count int64
	err := r.db.Model(&models.Follow{}).Where("follower_id = ?", userID).Count(&count).Error
	return count, err
}

// ListFollowerIDs men-proyeksi kolom follower_id saja (Pluck), tanpa preload
// models.User: pengirim notifikasi hanya butuh id tujuan. ORDER BY eksplisit
// ditutup kolom unik follower_id supaya urutan hasil deterministik.
func (r *socialRepository) ListFollowerIDs(followedID uint64) ([]uint64, error) {
	var ids []uint64
	err := r.db.Model(&models.Follow{}).
		Where("followed_id = ?", followedID).
		Order("follower_id").
		Pluck("follower_id", &ids).Error
	return ids, err
}

func (r *socialRepository) Bookmark(userID, seriesID uint64) error {
	return r.db.Create(&models.Bookmark{UserID: userID, SeriesID: seriesID}).Error
}

func (r *socialRepository) Unbookmark(userID, seriesID uint64) error {
	return r.db.Where("user_id = ? AND series_id = ?", userID, seriesID).
		Delete(&models.Bookmark{}).Error
}

func (r *socialRepository) IsBookmarked(userID, seriesID uint64) (bool, error) {
	var count int64
	err := r.db.Model(&models.Bookmark{}).
		Where("user_id = ? AND series_id = ?", userID, seriesID).Count(&count).Error
	return count > 0, err
}

func (r *socialRepository) GetBookmarks(userID uint64, page, perPage int) ([]models.Bookmark, int64, error) {
	if page < 1 {
		page = 1
	}
	if perPage < 1 {
		perPage = 20
	}
	var bookmarks []models.Bookmark
	q := r.db.Model(&models.Bookmark{}).Where("user_id = ?", userID)
	offset := (page - 1) * perPage
	err := q.Session(&gorm.Session{}).Preload("Series").Order(bookmarkListOrder).Offset(offset).Limit(perPage).Find(&bookmarks).Error
	if err != nil {
		return nil, 0, err
	}
	if page == 1 && len(bookmarks) < perPage {
		return bookmarks, int64(len(bookmarks)), nil
	}
	var total int64
	if err := q.Session(&gorm.Session{}).Count(&total).Error; err != nil {
		return bookmarks, int64(len(bookmarks)), nil
	}
	return bookmarks, total, nil
}

// LikeSeriesOnce menyimpan like permanen secara idempotent.
//
// Memakai INSERT ... ON CONFLICT DO NOTHING sehingga tombol yang ditekan dua
// kali (atau dua request bersamaan) hanya menghasilkan satu baris dan
// total_likes hanya bertambah sekali. RowsAffected=1 berarti like baru
// benar-benar dibuat; 0 berarti user sudah pernah menyukai seri ini.
func (r *socialRepository) LikeSeriesOnce(userID, seriesID uint64) (bool, error) {
	var created bool
	err := r.db.Transaction(func(tx *gorm.DB) error {
		like := models.SeriesLike{UserID: userID, SeriesID: seriesID}
		res := tx.Clauses(clause.OnConflict{DoNothing: true}).Create(&like)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			// Sudah pernah di-like: tidak ada baris baru, jangan tambah counter.
			return nil
		}
		created = true
		return tx.Model(&models.Series{}).Where("id = ?", seriesID).
			UpdateColumn("total_likes", gorm.Expr("total_likes + 1")).Error
	})
	return created, err
}

func (r *socialRepository) IsSeriesLiked(userID, seriesID uint64) (bool, error) {
	var count int64
	err := r.db.Model(&models.SeriesLike{}).
		Where("user_id = ? AND series_id = ?", userID, seriesID).Count(&count).Error
	return count > 0, err
}

func (r *socialRepository) LikeEpisode(userID, episodeID uint64) error {
	return r.db.Create(&models.EpisodeLike{UserID: userID, EpisodeID: episodeID}).Error
}

func (r *socialRepository) UnlikeEpisode(userID, episodeID uint64) error {
	return r.db.Where("user_id = ? AND episode_id = ?", userID, episodeID).
		Delete(&models.EpisodeLike{}).Error
}

func (r *socialRepository) IsEpisodeLiked(userID, episodeID uint64) (bool, error) {
	var count int64
	err := r.db.Model(&models.EpisodeLike{}).
		Where("user_id = ? AND episode_id = ?", userID, episodeID).Count(&count).Error
	return count > 0, err
}

func (r *socialRepository) CountEpisodeLikes(episodeID uint64) (int64, error) {
	var count int64
	err := r.db.Model(&models.EpisodeLike{}).Where("episode_id = ?", episodeID).Count(&count).Error
	return count, err
}

func (r *socialRepository) FindCommentsByEpisodeID(episodeID uint64, page, perPage int, viewerID uint64) ([]models.Comment, int64, error) {
	var comments []models.Comment
	var total int64
	q := r.db.Model(&models.Comment{}).
		Where("episode_id = ? AND parent_id IS NULL AND deleted_at IS NULL", episodeID)
	if err := q.Count(&total).Error; err != nil {
		return nil, 0, err
	}
	offset := (page - 1) * perPage
	// Balasan juga diberi urutan eksplisit: Preload asosiasi tanpa ORDER BY
	// mengembalikan balasan dalam urutan serah, sehingga thread bisa berubah
	// posisi setiap kali halaman komentar dimuat ulang.
	// deleted_at IS NULL pada Replies: soft delete, jadi tanpa filter ini
	// balasan yang sudah dihapus tetap ikut terkirim dan tampil di thread.
	err := q.Preload("User").
		Preload("Replies", func(db *gorm.DB) *gorm.DB {
			return db.Where("deleted_at IS NULL").Order("created_at ASC, id ASC")
		}).
		Preload("Replies.User").
		Order(commentListOrder).Offset(offset).Limit(perPage).Find(&comments).Error
	if err != nil {
		return nil, 0, err
	}
	r.fillCommentLikes(comments, viewerID)
	return comments, total, nil
}

// fillCommentLikes mengisi LikesCount (semua komentar) dan IsLiked (khusus
// viewer) untuk komentar induk maupun balasannya, memakai dua query agregat
// supaya tidak ada N+1.
func (r *socialRepository) fillCommentLikes(comments []models.Comment, viewerID uint64) {
	ids := make([]uint64, 0, len(comments))
	for _, c := range comments {
		ids = append(ids, c.ID)
		for _, rep := range c.Replies {
			ids = append(ids, rep.ID)
		}
	}
	if len(ids) == 0 {
		return
	}

	type countRow struct {
		CommentID uint64 `gorm:"column:comment_id"`
		Total     int64  `gorm:"column:total"`
	}
	counts := make([]countRow, 0, len(ids))
	if err := r.db.Table("soc_comment_likes").
		Select("comment_id, COUNT(*) AS total").
		Where("comment_id IN ?", ids).
		Group("comment_id").Scan(&counts).Error; err != nil {
		return // hitungan hanya untuk tampilan; jangan gagalkan listing
	}
	byComment := make(map[uint64]int64, len(counts))
	for _, row := range counts {
		byComment[row.CommentID] = row.Total
	}

	likedByViewer := make(map[uint64]bool, len(ids))
	if viewerID != 0 {
		var likedIDs []uint64
		if err := r.db.Table("soc_comment_likes").
			Where("user_id = ? AND comment_id IN ?", viewerID, ids).
			Pluck("comment_id", &likedIDs).Error; err == nil {
			for _, id := range likedIDs {
				likedByViewer[id] = true
			}
		}
	}

	apply := func(c *models.Comment) {
		c.LikesCount = byComment[c.ID]
		c.IsLiked = likedByViewer[c.ID]
	}
	for i := range comments {
		apply(&comments[i])
		for j := range comments[i].Replies {
			apply(&comments[i].Replies[j])
		}
	}
}

func (r *socialRepository) FindCommentByID(id uint64) (*models.Comment, error) {
	var comment models.Comment
	err := r.db.Where("id = ? AND deleted_at IS NULL", id).First(&comment).Error
	return &comment, err
}

func (r *socialRepository) CreateComment(comment *models.Comment) error {
	return r.db.Create(comment).Error
}

func (r *socialRepository) UpdateComment(comment *models.Comment) error {
	return r.db.Save(comment).Error
}

func (r *socialRepository) DeleteComment(id uint64) error {
	return r.db.Model(&models.Comment{}).Where("id = ?", id).
		Update("deleted_at", gorm.Expr("NOW()")).Error
}

// ToggleCommentLike membalik status suka satu komentar dalam satu transaksi.
// INSERT memakai ON CONFLICT DO NOTHING supaya dua ketukan bersamaan tidak
// menghasilkan baris ganda, dan pengembalian (liked, count) dihitung setelah
// perubahan, bukan dari nilai yang dibaca sebelumnya.
func (r *socialRepository) ToggleCommentLike(userID, commentID uint64) (bool, int64, error) {
	var liked bool
	var count int64
	err := r.db.Transaction(func(tx *gorm.DB) error {
		var existing int64
		if err := tx.Table("soc_comment_likes").
			Where("user_id = ? AND comment_id = ?", userID, commentID).
			Count(&existing).Error; err != nil {
			return err
		}
		if existing == 0 {
			if err := tx.Exec(
				"INSERT INTO soc_comment_likes (user_id, comment_id, created_at) VALUES (?, ?, NOW()) ON CONFLICT DO NOTHING",
				userID, commentID,
			).Error; err != nil {
				return err
			}
			liked = true
		} else {
			if err := tx.Exec(
				"DELETE FROM soc_comment_likes WHERE user_id = ? AND comment_id = ?",
				userID, commentID,
			).Error; err != nil {
				return err
			}
			liked = false
		}
		return tx.Table("soc_comment_likes").
			Where("comment_id = ?", commentID).Count(&count).Error
	})
	return liked, count, err
}

// CountCommentLikes menghitung total suka satu komentar.
func (r *socialRepository) CountCommentLikes(commentID uint64) (int64, error) {
	var count int64
	err := r.db.Table("soc_comment_likes").Where("comment_id = ?", commentID).Count(&count).Error
	return count, err
}
