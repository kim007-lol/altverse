package reader

import (
	"errors"
	"fmt"
	"strconv"
	"strings"

	"aureader/backend/controllers"
	"aureader/backend/dto"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/accountstate"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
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
	rawID := c.Param("id")
	if rawID == "" {
		rawID = c.Param("userId")
	}
	followedID, err := strconv.ParseUint(rawID, 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid user id", nil)
		return
	}
	followerID := uint64(middleware.GetUserID(c))
	if err := h.socialSvc.Unfollow(followerID, followedID); err != nil {
		controllers.HandleErr(c, err)
		return
	}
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
// diproyeksikan ke dto.PublicUser - lihat komentar pada GetFollowers.
func (h *SocialController) GetMyFollowers(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	page, perPage := controllers.PaginationParams(c)
	follows, total, err := h.socialSvc.GetFollowers(userID, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	entries := h.enrichFollowEntriesWithRoleProfiles(dto.NewFollowerEntries(follows), models.RoleReader)
	helper.Paginated(c, "Followers fetched", entries, page, perPage, total)
}

// RemoveMyFollower lets an author remove a reader from their followers list.
func (h *SocialController) RemoveMyFollower(c *gin.Context) {
	rawID := c.Param("followerId")
	if rawID == "" {
		rawID = c.Param("id")
	}
	followerID, err := strconv.ParseUint(rawID, 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid follower id", nil)
		return
	}
	authorID := uint64(middleware.GetUserID(c))
	if err := h.socialSvc.RemoveFollower(authorID, followerID); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Follower removed", gin.H{"removed": true, "follower_id": followerID})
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
	entries := h.enrichFollowEntriesWithRoleProfiles(
		dto.NewFollowingEntriesWithCounts(follows, h.followCounts(follows)),
		models.RoleAuthor,
	)
	helper.Paginated(c, "Following fetched", entries, page, perPage, total)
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
	entries := h.enrichFollowEntriesWithRoleProfiles(dto.NewFollowerEntries(follows), models.RoleReader)
	helper.Paginated(c, "Followers fetched", entries, page, perPage, total)
}

func (h *SocialController) GetFollowing(c *gin.Context) {
	userID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid user id", nil)
		return
	}
	if userID != uint64(middleware.GetUserID(c)) {
		helper.Forbidden(c, "Daftar yang diikuti hanya dapat dibuka oleh pemilik akun.")
		return
	}
	page, perPage := controllers.PaginationParams(c)
	follows, total, err := h.socialSvc.GetFollowing(userID, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	entries := h.enrichFollowEntriesWithRoleProfiles(
		dto.NewFollowingEntriesWithCounts(follows, h.followCounts(follows)),
		models.RoleAuthor,
	)
	helper.Paginated(c, "Following fetched", entries, page, perPage, total)
}

func (h *SocialController) enrichFollowEntriesWithRoleProfiles(entries []dto.FollowEntry, targetRole string) []dto.FollowEntry {
	if len(entries) == 0 {
		return entries
	}
	if h.db == nil {
		for i := range entries {
			entries[i].Role = targetRole
		}
		return entries
	}

	userIDs := make([]uint64, 0, len(entries))
	for _, e := range entries {
		if e.ID > 0 {
			userIDs = append(userIDs, e.ID)
		}
	}
	if len(userIDs) == 0 {
		return entries
	}

	var profiles []models.UserRoleProfile
	if err := h.db.Where("user_id IN ? AND role = ?", userIDs, targetRole).Find(&profiles).Error; err != nil {
		return entries
	}

	byUser := make(map[uint64]models.UserRoleProfile, len(profiles))
	for _, rp := range profiles {
		byUser[rp.UserID] = rp
	}

	for i := range entries {
		entries[i].Role = targetRole
		rp, ok := byUser[entries[i].ID]
		if !ok {
			continue
		}
		if rp.Username != nil && *rp.Username != "" {
			entries[i].Username = rp.Username
		}
		if rp.AvatarURL != nil && *rp.AvatarURL != "" {
			entries[i].AvatarURL = rp.AvatarURL
		}
		if rp.Bio != nil {
			entries[i].Bio = rp.Bio
		}
		if targetRole == models.RoleAuthor {
			if rp.PenName != nil && *rp.PenName != "" {
				entries[i].PenName = rp.PenName
			}
			if rp.DisplayName != nil && *rp.DisplayName != "" {
				entries[i].Name = *rp.DisplayName
			}
		} else {
			if rp.DisplayName != nil && *rp.DisplayName != "" {
				entries[i].Name = *rp.DisplayName
			}
			entries[i].PenName = nil
		}
	}
	return entries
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
// tetap terkirim - layar ini bukan jalur uang, tidak layak menggagalkan request.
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

// LikeSeries menyimpan like seri yang bersifat permanen. Endpoint tetap
// POST /series/:id/like agar klien lama tidak pecah, tetapi memanggilnya
// berulang kali aman: tidak ada aksi balik, tidak ada hitungan dobel.
func (h *SocialController) LikeSeries(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	userID := uint64(middleware.GetUserID(c))
	liked, created, err := h.socialSvc.LikeSeries(userID, seriesID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	// Notifikasi hanya saat like benar-benar baru; menekan tombol lagi tidak
	// mengirim notifikasi kedua.
	if created {
		h.notifySeriesLike(userID, seriesID, true)
		// Notifikasi selamat datang saat jumlah suka menembus ambang tertentu.
		h.notifySeriesLikeMilestone(seriesID)
	}
	helper.OK(c, "Series liked", gin.H{"liked": liked, "created": created})
}

// seriesLikeMilestones adalah ambang jumlah suka yang memicu notifikasi
// selamat kepada author. Daftar ini sengaja jarang supaya author tidak
// dibanjiri notifikasi saat serialnya populer.
var seriesLikeMilestones = []int64{100, 500, 1000, 5000, 10000, 50000, 100000}

// notifySeriesLikeMilestone memeriksa apakah total suka seri baru saja melewati
// salah satu ambang, lalu mengirim notifikasi selamat ke author. Dipanggil
// hanya setelah like baru benar-benar dibuat, jadi menekan tombol berulang
// tidak memicu notifikasi berkali-kali.
func (h *SocialController) notifySeriesLikeMilestone(seriesID uint64) {
	if h.db == nil || h.notifSvc == nil || h.owners == nil {
		return
	}
	helper.SafeGo("series-like-milestone-notification", func() {
		var total int64
		if err := h.db.Model(&models.SeriesLike{}).
			Where("series_id = ?", seriesID).Count(&total).Error; err != nil {
			return
		}
		// Cari ambang yang persis tersentuh oleh like ini.
		var hit int64
		for _, m := range seriesLikeMilestones {
			if total == m {
				hit = m
				break
			}
		}
		if hit == 0 {
			return
		}

		authorID, seriesTitle, err := h.owners.SeriesOwner(seriesID)
		if err != nil || authorID == 0 {
			return
		}
		_, _ = h.notifSvc.Create(services.CreateNotificationInput{
			UserID: authorID,
			Type:   "series_like_milestone",
			Title:  "Selamat, pencapaian baru!",
			Body: fmt.Sprintf(
				"Serial \"%s\" kamu sudah menembus %d suka. Terima kasih sudah berkarya!",
				seriesTitle, hit,
			),
			Data: map[string]any{"series_id": seriesID, "milestone": hit},
		})
	})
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

// resolveActorIdentity fetches the human display name/username for userID within
// the specified role without failing notifications if lookup is unconfigured.
func (h *SocialController) resolveActorIdentity(userID uint64, role string) services.ActorIdentity {
	if r, ok := h.owners.(services.ActorIdentityResolver); ok {
		if ident := r.ResolveActorIdentity(userID, role); ident.FormattedLabel() != "" {
			return ident
		}
	}
	if h.db != nil {
		return services.ResolveActorIdentityFromRepos(
			repositories.NewUserRepository(h.db),
			repositories.NewRoleProfileRepository(h.db),
			userID,
			role,
		)
	}
	return services.ActorIdentity{}
}

// notifyNewFollower memberi tahu author bahwa ada pengikut baru. Aksi
// self-follow tidak pernah dinotifikasi.
func (h *SocialController) notifyNewFollower(followerID, followedID uint64) {
	if h.notifSvc == nil || followerID == followedID {
		return
	}
	helper.SafeGo("new-follower-notification", func() {
		ident := h.resolveActorIdentity(followerID, models.RoleReader)
		primary := ident.PrimaryName()
		label := ident.FormattedLabel()

		title := "Pengikut baru!"
		body := "Seseorang mulai mengikuti kamu. Episode baru akan dinotifikasi ke pengikut."
		data := map[string]any{
			"user_id":     followerID,
			"follower_id": followerID,
			"role":        models.RoleReader,
			"action_url":  fmt.Sprintf("/u/%d", followerID),
		}
		if primary != "" {
			title = fmt.Sprintf("%s mulai mengikuti kamu!", primary)
			body = fmt.Sprintf("Reader %s kini mengikuti profil authormu.", label)
			data["follower_name"] = primary
			data["actor_name"] = primary
		}
		if ident.Username != "" {
			data["follower_username"] = ident.Username
		}
		_, _ = h.notifSvc.Create(services.CreateNotificationInput{
			UserID: followedID,
			Type:   "new_follower",
			Title:  title,
			Body:   body,
			Data:   data,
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
		actorName := h.resolveActorIdentity(userID, models.RoleReader).PrimaryName()
		body := fmt.Sprintf("Serial \"%s\" baru saja mendapat suka.", seriesTitle)
		data := map[string]any{
			"series_id":  seriesID,
			"user_id":    userID,
			"action_url": fmt.Sprintf("/series/%d", seriesID),
		}
		if actorName != "" {
			body = fmt.Sprintf("%s menyukai serial \"%s\".", actorName, seriesTitle)
			data["actor_name"] = actorName
		}
		_, _ = h.notifSvc.Create(services.CreateNotificationInput{
			UserID: authorID,
			Type:   "series_like",
			Title:  "Serial kamu disukai",
			Body:   body,
			Data:   data,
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
		actorName := h.resolveActorIdentity(userID, models.RoleReader).PrimaryName()
		body := fmt.Sprintf("Episode \"%s\" baru saja mendapat suka.", epTitle)
		data := map[string]any{
			"episode_id": episodeID,
			"series_id":  seriesID,
			"user_id":    userID,
			"action_url": fmt.Sprintf("/read/%d/%d", seriesID, episodeID),
		}
		if actorName != "" {
			body = fmt.Sprintf("%s menyukai episode \"%s\".", actorName, epTitle)
			data["actor_name"] = actorName
		}
		_, _ = h.notifSvc.Create(services.CreateNotificationInput{
			UserID: authorID,
			Type:   "episode_like",
			Title:  "Episode kamu disukai",
			Body:   body,
			Data:   data,
		})
	})
}

// notifyCommentCreated membelah dua kasus: komentar topik (baru) di episode
// author -> new_comment untuk author; balasan -> comment_reply untuk pemilik
// komentar induk. Komentar author di episodenya sendiri dan balasan ke diri
// sendiri tidak dinotifikasi.
func (h *SocialController) notifyCommentCreated(comment *models.Comment, userID, episodeID uint64) {
	if h.notifSvc == nil || h.owners == nil || comment == nil {
		return
	}
	helper.SafeGo("comment-notification", func() {
		actorName := h.resolveActorIdentity(userID, models.RoleReader).PrimaryName()
		if comment.ParentID == nil {
			authorID, seriesID, epTitle, err := h.owners.EpisodeOwner(episodeID)
			if err != nil || authorID == 0 || authorID == userID {
				return // author berkomentar di episode sendiri: skip
			}
			body := fmt.Sprintf("Episode \"%s\" kamu baru saja mendapat komentar.", epTitle)
			data := map[string]any{
				"comment_id": comment.ID,
				"episode_id": episodeID,
				"series_id":  seriesID,
				"user_id":    userID,
				"action_url": fmt.Sprintf("/read/%d/%d", seriesID, episodeID),
			}
			if actorName != "" {
				body = fmt.Sprintf("%s berkomentar di episode \"%s\".", actorName, epTitle)
				data["actor_name"] = actorName
			}
			_, _ = h.notifSvc.Create(services.CreateNotificationInput{
				UserID: authorID,
				Type:   "new_comment",
				Title:  "Komentar baru",
				Body:   body,
				Data:   data,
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
		if actorName != "" && epTitle != "" {
			body = fmt.Sprintf("%s membalas komentarmu di episode \"%s\".", actorName, epTitle)
		} else if epTitle != "" {
			body = fmt.Sprintf("Komentarmu di episode \"%s\" baru saja dibalas.", epTitle)
		} else if actorName != "" {
			body = fmt.Sprintf("%s membalas komentarmu.", actorName)
		}
		data := map[string]any{
			"comment_id": parentID,
			"reply_id":   comment.ID,
			"episode_id": comment.EpisodeID,
			"series_id":  seriesID,
			"user_id":    userID,
			"action_url": fmt.Sprintf("/read/%d/%d", seriesID, comment.EpisodeID),
		}
		if actorName != "" {
			data["actor_name"] = actorName
		}
		_, _ = h.notifSvc.Create(services.CreateNotificationInput{
			UserID: parentOwner,
			Type:   "comment_reply",
			Title:  "Komentar kamu dibalas",
			Body:   body,
			Data:   data,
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
		actorName := h.resolveActorIdentity(userID, models.RoleReader).PrimaryName()
		body := fmt.Sprintf("Komentar #%d kamu baru saja mendapat suka.", commentID)
		data := map[string]any{
			"comment_id": commentID,
			"episode_id": episodeID,
			"series_id":  seriesID,
			"user_id":    userID,
			"action_url": fmt.Sprintf("/read/%d/%d", seriesID, episodeID),
		}
		if actorName != "" {
			body = fmt.Sprintf("%s menyukai komentar #%d kamu.", actorName, commentID)
			data["actor_name"] = actorName
		}
		_, _ = h.notifSvc.Create(services.CreateNotificationInput{
			UserID: ownerID,
			Type:   "comment_like",
			Title:  "Komentar kamu disukai",
			Body:   body,
			Data:   data,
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
	viewerID := uint64(middleware.GetUserID(c))
	comments, total, err := h.socialSvc.GetComments(episodeID, page, perPage, viewerID)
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

	liked, likesCount, err := h.socialSvc.ToggleCommentLike(userID, commentID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	if liked {
		h.notifyCommentLike(userID, commentID, liked)
	}
	// likes_count (bukan like_count): nama ini yang dibaca klien Flutter.
	helper.OK(c, "Comment like toggled", gin.H{"liked": liked, "likes_count": likesCount})
}

// CreateReport menyimpan laporan konten dari user (POST /reports).
// Body memakai nama field klien: reportable_type, reportable_id, reason,
// description (opsional). Tanpa endpoint ini alur moderasi admin tidak punya
// sumber data sama sekali.
// ponytail: description digabung ke kolom reason (varchar 512) - pisahkan ke
// kolom sendiri kalau nanti butuh ditampilkan terpisah.
func (h *SocialController) CreateReport(c *gin.Context) {
	var req struct {
		TargetType     string `json:"target_type"`
		TargetID       uint64 `json:"target_id"`
		ReportableType string `json:"reportable_type"`
		ReportableID   uint64 `json:"reportable_id"`
		Reason         string `json:"reason"          binding:"required,max=200"`
		Description    string `json:"description"     binding:"omitempty,max=300"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	targetType := strings.ToLower(strings.TrimSpace(req.TargetType))
	if targetType == "" {
		targetType = strings.ToLower(strings.TrimSpace(req.ReportableType))
	}
	switch targetType {
	case "series", "episode", "comment", "panel_comment", "user":
	default:
		helper.UnprocessableEntity(c, gin.H{"target_type": "Jenis konten yang dilaporkan tidak didukung."})
		return
	}

	targetID := req.TargetID
	if targetID == 0 {
		targetID = req.ReportableID
	}
	if targetID < 1 {
		helper.UnprocessableEntity(c, gin.H{"target_id": "target_id wajib diisi."})
		return
	}

	reason := strings.TrimSpace(req.Reason)
	if reason == "" {
		helper.UnprocessableEntity(c, gin.H{"reason": "Pilih alasan laporan."})
		return
	}
	if desc := strings.TrimSpace(req.Description); desc != "" {
		reason += ": " + desc
	}
	if len([]rune(reason)) > 512 {
		reason = string([]rune(reason)[:512])
	}

	report := models.Report{
		ReporterID: uint64(middleware.GetUserID(c)),
		TargetType: targetType,
		TargetID:   targetID,
		Reason:     reason,
		Status:     "pending",
	}
	if targetType == "user" && targetID == report.ReporterID {
		helper.BadRequest(c, "Kamu tidak bisa melaporkan akun sendiri.", nil)
		return
	}
	duplicate := errors.New("pending report exists")
	err := h.db.WithContext(c.Request.Context()).Transaction(func(tx *gorm.DB) error {
		// Serialize submissions by this reporter without altering historical reports.
		var reporter models.User
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Select("id").Where("id = ? AND deleted_at IS NULL", report.ReporterID).Take(&reporter).Error; err != nil {
			return err
		}
		tables := map[string]string{"series": "cnt_series", "episode": "cnt_episodes", "comment": "soc_comments", "panel_comment": "classic_panel_comments", "user": "usr_users"}
		var target struct{ ID uint64 }
		if err := tx.Table(tables[targetType]).Select("id").Where("id = ? AND deleted_at IS NULL", targetID).Take(&target).Error; err != nil {
			return err
		}
		var existing models.Report
		err := tx.Select("id").Where("reporter_id = ? AND target_type = ? AND target_id = ? AND status = 'pending'", report.ReporterID, targetType, targetID).Take(&existing).Error
		if err == nil {
			return duplicate
		}
		if !errors.Is(err, gorm.ErrRecordNotFound) {
			return err
		}
		return tx.Create(&report).Error
	})
	switch {
	case errors.Is(err, duplicate):
		helper.Conflict(c, "Laporan kamu sedang ditinjau.")
	case errors.Is(err, gorm.ErrRecordNotFound):
		helper.NotFound(c, "Konten yang dilaporkan tidak ditemukan.")
	case err != nil:
		helper.InternalError(c, "Laporan belum terkirim. Coba lagi.")
	default:
		helper.Created(c, "Laporan terkirim.", report)
	}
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

	rows := make([]row, 0)
	h.db.Table("soc_reports").
		Select("id, target_type, target_id, reason, status, TO_CHAR(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD\"T\"HH24:MI:SS\"Z\"') AS created_at").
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
		Joins("JOIN cnt_episodes ep ON ep.id = c.episode_id AND ep.deleted_at IS NULL").
		Joins("JOIN cnt_series s ON s.id = ep.series_id AND s.deleted_at IS NULL").
		Where(accountstate.SeriesAuthorSQL("s")).
		Where("c.user_id = ? AND c.deleted_at IS NULL", userID).
		Count(&total)

	rows := make([]row, 0)
	h.db.Table("soc_comments c").
		Select("c.id, c.content, TO_CHAR(c.created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD\"T\"HH24:MI:SS\"Z\"') AS created_at, c.episode_id, ep.title AS episode_title, ep.episode_number, s.id AS series_id, s.title AS series_title, s.cover_url AS series_cover").
		Joins("JOIN cnt_episodes ep ON ep.id = c.episode_id AND ep.deleted_at IS NULL").
		Joins("JOIN cnt_series s ON s.id = ep.series_id AND s.deleted_at IS NULL").
		Where(accountstate.SeriesAuthorSQL("s")).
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
