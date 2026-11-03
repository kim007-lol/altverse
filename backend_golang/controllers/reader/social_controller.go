package reader

import (
	"fmt"
	"strconv"

	"aureader/backend/controllers"
	"aureader/backend/dto"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type SocialController struct {
	socialSvc   services.SocialService
	db          *gorm.DB
	activitySvc services.ActivityService
	notifSvc    services.NotificationService
	owners      services.OwnerResolver
}

func NewSocialController(
	socialSvc services.SocialService,
	db *gorm.DB,
	activitySvc services.ActivityService,
	notifSvc services.NotificationService,
	owners services.OwnerResolver,
) *SocialController {
	return &SocialController{
		socialSvc:   socialSvc,
		db:          db,
		activitySvc: activitySvc,
		notifSvc:    notifSvc,
		owners:      owners,
	}
}

func (h *SocialController) Follow(c *gin.Context) {
	followedID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid user id", nil)
		return
	}
	followerID := uint64(middleware.GetUserID(c))
	if err := h.socialSvc.Follow(followerID, followedID); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	h.recordFollow(followerID, followedID)
	h.notifyNewFollower(followerID, followedID)
	helper.NoContent(c, "Followed successfully")
}

func (h *SocialController) Unfollow(c *gin.Context) {
	followedID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid user id", nil)
		return
	}
	followerID := uint64(middleware.GetUserID(c))
	_ = h.socialSvc.Unfollow(followerID, followedID)
	helper.NoContent(c, "Unfollowed successfully")
}

// ToggleFollow follows/unfollows :userId for the current user. Returns {following}.
func (h *SocialController) ToggleFollow(c *gin.Context) {
	followedID, err := strconv.ParseUint(c.Param("userId"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid user id", nil)
		return
	}
	followerID := uint64(middleware.GetUserID(c))
	following, err := h.socialSvc.ToggleFollow(followerID, followedID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	if following {
		h.recordFollow(followerID, followedID)
		h.notifyNewFollower(followerID, followedID)
	}
	helper.OK(c, "Follow toggled", gin.H{"following": following})
}

// CheckFollow reports whether the current user follows :userId.
func (h *SocialController) CheckFollow(c *gin.Context) {
	followedID, err := strconv.ParseUint(c.Param("userId"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid user id", nil)
		return
	}
	followerID := uint64(middleware.GetUserID(c))
	following, err := h.socialSvc.IsFollowing(followerID, followedID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Follow status fetched", gin.H{"following": following})
}

// GetMyFollowers lists the current user's followers (self-scoped, no path param).
// Daftar ini berisi user orang lain (pengikutku = akun lain), jadi side-nya
// diproyeksikan ke dto.PublicUser — lihat komentar pada GetFollowers.
func (h *SocialController) GetMyFollowers(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	page, perPage := controllers.PaginationParams(c)
	follows, total, err := h.socialSvc.GetFollowers(userID, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Paginated(c, "Followers fetched", dto.NewFollowerEntries(follows), page, perPage, total)
}

// GetMyFollowing lists the authors the current user follows (self-scoped).
func (h *SocialController) GetMyFollowing(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	page, perPage := controllers.PaginationParams(c)
	follows, total, err := h.socialSvc.GetFollowing(userID, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Paginated(c, "Following fetched",
		dto.NewFollowingEntriesWithCounts(follows, h.followCounts(follows)), page, perPage, total)
}

// GetFollowers mengirim baris soc_follows dengan sisi `follower` diproyeksikan.
// models.Follow tidak dikirim utuh karena Preload("Follower") menempelkan
// models.User lengkap: email, saldo coin, dan social_links pengikut ikut keluar.
func (h *SocialController) GetFollowers(c *gin.Context) {
	userID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid user id", nil)
		return
	}
	page, perPage := controllers.PaginationParams(c)
	follows, total, err := h.socialSvc.GetFollowers(userID, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Paginated(c, "Followers fetched", dto.NewFollowerEntries(follows), page, perPage, total)
}

func (h *SocialController) GetFollowing(c *gin.Context) {
	userID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid user id", nil)
		return
	}
	page, perPage := controllers.PaginationParams(c)
	follows, total, err := h.socialSvc.GetFollowing(userID, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Paginated(c, "Following fetched",
		dto.NewFollowingEntriesWithCounts(follows, h.followCounts(follows)), page, perPage, total)
}

// followCounts menghitung jumlah pengikut dan jumlah seri TERBIT untuk semua
// author pada satu halaman "yang diikuti" dengan DUA query GROUP BY.
//
// Dua hal yang bikin helper ini ada:
//   - layar Following membaca followers_count dan series_count, dan angka itu
//     tidak pernah dikirim oleh endpoint mana pun, jadi setiap tile tertulis
//     "0 followers 0 series";
//   - mengambilnya per baris akan jadi 2 query x per_page (N+1) di layar yang
//     paling sering di-scroll pembaca.
//
// Definisi "seri" sengaja disamakan dengan kartu author di
// discover_controller.GetAuthorProfile: status <> 'draft' dan belum dihapus,
// supaya angka di dua tempat tidak beda.
//
// Kedua query best-effort: kalau salah satu gagal, angkanya tampil 0 dan daftar
// tetap terkirim — layar ini bukan jalur uang, tidak layak menggagalkan request.
func (h *SocialController) followCounts(follows []models.Follow) map[uint64]dto.FollowCounts {
	ids := make([]uint64, 0, len(follows))
	for _, f := range follows {
		if f.Followed.ID != 0 {
			ids = append(ids, f.FollowedID)
		}
	}
	counts := make(map[uint64]dto.FollowCounts, len(ids))
	if len(ids) == 0 {
		return counts
	}

	type aggRow struct {
		UserID uint64 `gorm:"column:user_id"`
		Total  int64  `gorm:"column:total"`
	}

	var followerRows, seriesRows []aggRow
	h.db.Table("soc_follows").
		Select("followed_id AS user_id, COUNT(*) AS total").
		Where("followed_id IN ?", ids).
		Group("followed_id").
		Scan(&followerRows)
	h.db.Table("cnt_series").
		Select("author_id AS user_id, COUNT(*) AS total").
		Where("author_id IN ? AND status <> 'draft' AND deleted_at IS NULL", ids).
		Group("author_id").
		Scan(&seriesRows)

	for _, r := range followerRows {
		counts[r.UserID] = dto.FollowCounts{Followers: r.Total}
	}
	for _, r := range seriesRows {
		c := counts[r.UserID]
		c.Series = r.Total
		counts[r.UserID] = c
	}
	return counts
}

func (h *SocialController) Bookmark(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	if err := h.socialSvc.Bookmark(userID, seriesID); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	if h.activitySvc != nil {
		h.activitySvc.Record(userID, "bookmark")
	}
	helper.NoContent(c, "Bookmarked successfully")
}

func (h *SocialController) Unbookmark(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	_ = h.socialSvc.Unbookmark(userID, seriesID)
	helper.NoContent(c, "Bookmark removed")
}

func (h *SocialController) GetBookmarks(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	page, perPage := controllers.PaginationParams(c)
	bookmarks, total, err := h.socialSvc.GetBookmarks(userID, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Paginated(c, "Bookmarks fetched", bookmarks, page, perPage, total)
}

// ToggleBookmark adds/removes a bookmark on :seriesId. Returns {bookmarked}.
func (h *SocialController) ToggleBookmark(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("seriesId"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	bookmarked, err := h.socialSvc.ToggleBookmark(userID, seriesID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	if bookmarked && h.activitySvc != nil {
		h.activitySvc.Record(userID, "bookmark")
	}
	helper.OK(c, "Bookmark toggled", gin.H{"bookmarked": bookmarked})
}

// CheckBookmark reports whether the current user bookmarked :seriesId.
func (h *SocialController) CheckBookmark(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("seriesId"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	bookmarked, err := h.socialSvc.IsBookmarked(userID, seriesID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Bookmark status fetched", gin.H{"bookmarked": bookmarked})
}

func (h *SocialController) ToggleSeriesLike(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	liked, err := h.socialSvc.ToggleSeriesLike(userID, seriesID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	h.notifySeriesLike(userID, seriesID, liked)
	helper.OK(c, "Like toggled", gin.H{"liked": liked})
}

func (h *SocialController) ToggleEpisodeLike(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	liked, err := h.socialSvc.ToggleEpisodeLike(userID, episodeID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	if liked && h.activitySvc != nil {
		h.activitySvc.Record(userID, "like_episode")
	}
	h.notifyEpisodeLike(userID, episodeID, liked)
	helper.OK(c, "Like toggled", gin.H{"liked": liked})
}

// ToggleEpisodeLikeNested handles the nested reader path
// (reader/series/:id/episodes/:episodeId/like), reading :episodeId.
func (h *SocialController) ToggleEpisodeLikeNested(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("episodeId"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	liked, err := h.socialSvc.ToggleEpisodeLike(userID, episodeID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	if liked && h.activitySvc != nil {
		h.activitySvc.Record(userID, "like_episode")
	}
	h.notifyEpisodeLike(userID, episodeID, liked)
	helper.OK(c, "Like toggled", gin.H{"liked": liked})
}

// recordFollow mencatat misi/XP follow untuk follower dan mengevaluasi badge
// followers_count milik author yang di-follow.
func (h *SocialController) recordFollow(followerID, followedID uint64) {
	if h.activitySvc == nil {
		return
	}
	h.activitySvc.Record(followerID, "follow")
	h.activitySvc.RefreshBadges(followedID)
}

// ─── Produser notifikasi (best-effort) ──────────────────────────────────────────────
//
// Semua notify* di bawah mengikuti kontrak yang sama, ditiru dari
// unlock_service.notifyAuthor dan jalur tip di wallet_controller:
//   - notifSvc/owners nil → diam saja (notifikasi boleh tidak terpasang);
//   - dijalankan di helper.SafeGo supaya lookup pemilik tidak memblokir
//     respons request user;
//   - lookup pemilik gagal → lewati notifikasi, JANGAN gagalkan aksi user;
//   - hasil Create selalu diabaikan; preferensi user dihormati di dalam
//     NotificationService.Create (tipe yang dimatikan mengembalikan nil).

// notifyNewFollower memberi tahu author bahwa ada pengikut baru. Aksi
// self-follow tidak pernah dinotifikasi.
func (h *SocialController) notifyNewFollower(followerID, followedID uint64) {
	if h.notifSvc == nil || followerID == followedID {
		return
	}
	helper.SafeGo("new-follower-notification", func() {
		_, _ = h.notifSvc.Create(services.CreateNotificationInput{
			UserID: followedID,
			Type:   "new_follower",
			Title:  "Pengikut baru!",
			Body:   "Seseorang mulai mengikuti kamu — episode baru penulis yang kamu ikuti akan dinotifikasi.",
			Data:   map[string]any{"user_id": followerID},
		})
	})
}

// notifySeriesLike memberi tahu author bahwa serialnya disukai. Hanya api
// transition "jadi suka" yang berbunyi; unlike tidak dinotifikasi.
func (h *SocialController) notifySeriesLike(userID, seriesID uint64, liked bool) {
	if h.notifSvc == nil || h.owners == nil || !liked {
		return
	}
	helper.SafeGo("series-like-notification", func() {
		authorID, seriesTitle, err := h.owners.SeriesOwner(seriesID)
		if err != nil || authorID == 0 || authorID == userID {
			return // pemilik tidak diketahui / self-like: skip
		}
		_, _ = h.notifSvc.Create(services.CreateNotificationInput{
			UserID: authorID,
			Type:   "series_like",
			Title:  "Serial kamu disukai",
			Body:   fmt.Sprintf("Serial \"%s\" baru saja mendapat suka.", seriesTitle),
			Data:   map[string]any{"series_id": seriesID, "user_id": userID},
		})
	})
}

// notifyEpisodeLike adalah versi per-episode dari notifySeriesLike; dipakai
// oleh kedua route like episode (flat dan nested).
func (h *SocialController) notifyEpisodeLike(userID, episodeID uint64, liked bool) {
	if h.notifSvc == nil || h.owners == nil || !liked {
		return
	}
	helper.SafeGo("episode-like-notification", func() {
		authorID, seriesID, epTitle, err := h.owners.EpisodeOwner(episodeID)
		if err != nil || authorID == 0 || authorID == userID {
			return
		}
		_, _ = h.notifSvc.Create(services.CreateNotificationInput{
			UserID: authorID,
			Type:   "episode_like",
			Title:  "Episode kamu disukai",
			Body:   fmt.Sprintf("Episode \"%s\" baru saja mendapat suka.", epTitle),
			Data: map[string]any{
				"episode_id": episodeID,
				"series_id":  seriesID,
				"user_id":    userID,
			},
		})
	})
}

// notifyCommentCreated membelah dua kasus: komentar topik (baru) di episode
// author → new_comment untuk author; balasan → comment_reply untuk pemilik
// komentar induk. Komentar author di episodenya sendiri dan balasan ke diri
// sendiri tidak dinotifikasi.
func (h *SocialController) notifyCommentCreated(comment *models.Comment, userID, episodeID uint64) {
	if h.notifSvc == nil || h.owners == nil || comment == nil {
		return
	}
	helper.SafeGo("comment-notification", func() {
		if comment.ParentID == nil {
			authorID, seriesID, epTitle, err := h.owners.EpisodeOwner(episodeID)
			if err != nil || authorID == 0 || authorID == userID {
				return // author berkomentar di episode sendiri: skip
			}
			_, _ = h.notifSvc.Create(services.CreateNotificationInput{
				UserID: authorID,
				Type:   "new_comment",
				Title:  "Komentar baru",
				Body:   fmt.Sprintf("Episode \"%s\" kamu baru saja mendapat komentar.", epTitle),
				Data: map[string]any{
					"comment_id": comment.ID,
					"episode_id": episodeID,
					"series_id":  seriesID,
					"user_id":    userID,
				},
			})
			return
		}

		parentID := *comment.ParentID
		parentOwner, _, err := h.owners.CommentOwner(parentID)
		if err != nil || parentOwner == 0 || parentOwner == userID {
			return // membalas komentar sendiri: skip
		}
		_, seriesID, epTitle, err := h.owners.EpisodeOwner(comment.EpisodeID)
		if err != nil {
			seriesID = 0 // body/data tetap terkirim; episode_id cukup untuk deep-link
		}
		body := "Komentarmu baru saja dibalas."
		if epTitle != "" {
			body = fmt.Sprintf("Komentarmu di episode \"%s\" baru saja dibalas.", epTitle)
		}
		_, _ = h.notifSvc.Create(services.CreateNotificationInput{
			UserID: parentOwner,
			Type:   "comment_reply",
			Title:  "Komentar kamu dibalas",
			Body:   body,
			Data: map[string]any{
				"comment_id": parentID,
				"reply_id":   comment.ID,
				"episode_id": comment.EpisodeID,
				"series_id":  seriesID,
				"user_id":    userID,
			},
		})
	})
}

// notifyCommentLike memberi tahu PEMILIK komentar bahwa komennya disukai.
// Unlike tidak dinotifikasi; self-like diskip.
func (h *SocialController) notifyCommentLike(userID, commentID uint64, liked bool) {
	if h.notifSvc == nil || h.owners == nil || !liked {
		return
	}
	helper.SafeGo("comment-like-notification", func() {
		ownerID, episodeID, err := h.owners.CommentOwner(commentID)
		if err != nil || ownerID == 0 || ownerID == userID {
			return
		}
		_, seriesID, _, err := h.owners.EpisodeOwner(episodeID)
		if err != nil {
			seriesID = 0
		}
		_, _ = h.notifSvc.Create(services.CreateNotificationInput{
			UserID: ownerID,
			Type:   "comment_like",
			Title:  "Komentar kamu disukai",
			Body:   fmt.Sprintf("Komentar #%d kamu baru saja mendapat suka.", commentID),
			Data: map[string]any{
				"comment_id": commentID,
				"episode_id": episodeID,
				"series_id":  seriesID,
				"user_id":    userID,
			},
		})
	})
}

func (h *SocialController) GetComments(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	page, perPage := controllers.PaginationParams(c)
	comments, total, err := h.socialSvc.GetComments(episodeID, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	// Comment.User (dan Comment.Replies[].User) adalah user orang lain dan
	// endpointnya publik: dipetakan ke dto.CommentEntry supaya saldo coin serta
	// email komentator tidak ikut terkirim.
	helper.Paginated(c, "Comments fetched", dto.NewCommentEntries(comments), page, perPage, total)
}

func (h *SocialController) CreateComment(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}

	var req dto.CreateCommentRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	userID := uint64(middleware.GetUserID(c))
	comment, err := h.socialSvc.CreateComment(userID, services.CreateCommentInput{
		EpisodeID: episodeID,
		ParentID:  req.ParentID,
		Content:   req.Content,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	if h.activitySvc != nil {
		h.activitySvc.Record(userID, "comment")
	}
	h.notifyCommentCreated(comment, userID, episodeID)
	helper.Created(c, "Comment posted", comment)
}

func (h *SocialController) DeleteComment(c *gin.Context) {
	commentID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid comment id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	if err := h.socialSvc.DeleteComment(commentID, userID); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Comment deleted")
}

// ToggleCommentLike likes or unlikes a comment. Returns {liked, like_count}.
func (h *SocialController) ToggleCommentLike(c *gin.Context) {
	commentID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid comment id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))

	var existing struct{ Count int }
	h.db.Raw("SELECT COUNT(*) AS count FROM soc_comment_likes WHERE user_id = ? AND comment_id = ?", userID, commentID).Scan(&existing)

	liked := existing.Count == 0
	if liked {
		h.db.Exec("INSERT INTO soc_comment_likes (user_id, comment_id, created_at) VALUES (?, ?, NOW()) ON CONFLICT DO NOTHING", userID, commentID)
	} else {
		h.db.Exec("DELETE FROM soc_comment_likes WHERE user_id = ? AND comment_id = ?", userID, commentID)
	}

	var likeCount int64
	h.db.Raw("SELECT COUNT(*) FROM soc_comment_likes WHERE comment_id = ?", commentID).Scan(&likeCount)
	h.notifyCommentLike(userID, commentID, liked)
	helper.OK(c, "Comment like toggled", gin.H{"liked": liked, "like_count": likeCount})
}

// CreateReport menyimpan laporan konten dari user (POST /reports).
// Body memakai nama field klien: reportable_type, reportable_id, reason,
// description (opsional). Tanpa endpoint ini alur moderasi admin tidak punya
// sumber data sama sekali.
// ponytail: description digabung ke kolom reason (varchar 512) — pisahkan ke
// kolom sendiri kalau nanti butuh ditampilkan terpisah.
func (h *SocialController) CreateReport(c *gin.Context) {
	var req struct {
		TargetType  string `json:"reportable_type" binding:"required,oneof=series episode comment user"`
		TargetID    uint64 `json:"reportable_id"   binding:"required,min=1"`
		Reason      string `json:"reason"          binding:"required,max=200"`
		Description string `json:"description"     binding:"omitempty,max=300"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	reason := req.Reason
	if req.Description != "" {
		reason += ": " + req.Description
	}

	report := models.Report{
		ReporterID: uint64(middleware.GetUserID(c)),
		TargetType: req.TargetType,
		TargetID:   req.TargetID,
		Reason:     reason,
		Status:     "pending",
	}
	if err := h.db.Create(&report).Error; err != nil {
		helper.InternalError(c, "failed to submit report")
		return
	}
	helper.Created(c, "Report submitted", report)
}

// GetMyReports returns the current user's own submitted content reports.
func (h *SocialController) GetMyReports(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	page, perPage := controllers.PaginationParams(c)
	offset := (page - 1) * perPage

	type row struct {
		ID         uint64 `gorm:"column:id"          json:"id"`
		TargetType string `gorm:"column:target_type" json:"target_type"`
		TargetID   uint64 `gorm:"column:target_id"   json:"target_id"`
		Reason     string `gorm:"column:reason"      json:"reason"`
		Status     string `gorm:"column:status"      json:"status"`
		CreatedAt  string `gorm:"column:created_at"  json:"created_at"`
	}

	var total int64
	h.db.Table("soc_reports").Where("reporter_id = ?", userID).Count(&total)

	var rows []row
	h.db.Table("soc_reports").
		Select("id, target_type, target_id, reason, status, created_at").
		Where("reporter_id = ?", userID).
		// Tiebreaker unik id agar halaman berikutnya tidak mengulang/melewatkan
		// report yang dibuat pada detik yang sama.
		Order("created_at DESC, id DESC").Offset(offset).Limit(perPage).Scan(&rows)

	lastPage := 1
	if perPage > 0 && total > 0 {
		lastPage = int((total + int64(perPage) - 1) / int64(perPage))
	}

	helper.OK(c, "Reports fetched", gin.H{
		"data": rows,
		"meta": gin.H{"total": total, "page": page, "per_page": perPage, "last_page": lastPage},
	})
}

// DeleteReport removes a report submitted by the current user.
func (h *SocialController) DeleteReport(c *gin.Context) {
	reportID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid report id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))

	result := h.db.Exec("DELETE FROM soc_reports WHERE id = ? AND reporter_id = ?", reportID, userID)
	if result.RowsAffected == 0 {
		helper.NotFound(c, "report not found")
		return
	}
	helper.NoContent(c, "Report deleted")
}

// GetMyComments returns the current user's comments with episode and series context.
func (h *SocialController) GetMyComments(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	page, perPage := controllers.PaginationParams(c)
	offset := (page - 1) * perPage

	type row struct {
		ID            uint64  `gorm:"column:id"             json:"id"`
		Content       string  `gorm:"column:content"        json:"content"`
		CreatedAt     string  `gorm:"column:created_at"     json:"created_at"`
		EpisodeID     uint64  `gorm:"column:episode_id"     json:"episode_id"`
		EpisodeTitle  string  `gorm:"column:episode_title"  json:"episode_title"`
		EpisodeNumber float64 `gorm:"column:episode_number" json:"episode_number"`
		SeriesID      uint64  `gorm:"column:series_id"      json:"series_id"`
		SeriesTitle   string  `gorm:"column:series_title"   json:"series_title"`
		SeriesCover   *string `gorm:"column:series_cover"  json:"cover_url"`
	}

	var total int64
	h.db.Table("soc_comments c").
		Joins("JOIN cnt_episodes ep ON ep.id = c.episode_id").
		Joins("JOIN cnt_series s ON s.id = ep.series_id").
		Where("c.user_id = ? AND c.deleted_at IS NULL", userID).
		Count(&total)

	rows := make([]row, 0)
	h.db.Table("soc_comments c").
		Select("c.id, c.content, c.created_at, c.episode_id, ep.title AS episode_title, ep.episode_number, s.id AS series_id, s.title AS series_title, s.cover_url AS series_cover").
		Joins("JOIN cnt_episodes ep ON ep.id = c.episode_id").
		Joins("JOIN cnt_series s ON s.id = ep.series_id").
		Where("c.user_id = ? AND c.deleted_at IS NULL", userID).
		Order("c.created_at DESC, c.id DESC").Offset(offset).Limit(perPage).Scan(&rows)

	lastPage := 1
	if perPage > 0 && total > 0 {
		lastPage = int((total + int64(perPage) - 1) / int64(perPage))
	}

	helper.OK(c, "Comments fetched", gin.H{
		"data": rows,
		"meta": gin.H{
			"total":     total,
			"page":      page,
			"per_page":  perPage,
			"last_page": lastPage,
		},
	})
}
