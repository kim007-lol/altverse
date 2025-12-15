package reader

import (
	"context"
	"encoding/json"
	"fmt"
	"net/url"
	"strconv"
	"strings"
	"sync"
	"time"

	"aureader/backend/config"
	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/accountstate"
	"aureader/backend/pkg/l10n"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"github.com/redis/go-redis/v9"
	"gorm.io/gorm"
)

const (
	fypCacheKey = "fyp:sections"
	fypCacheTTL = 15 * time.Minute
	fypMemTTL   = 5 * time.Minute
)

type authorCard struct {
	ID          uint64  `json:"id"`
	Name        string  `json:"name"`
	Username    *string `json:"username"`
	PenName     *string `json:"pen_name"`
	AvatarURL   *string `json:"avatar_url"`
	AuthorTier  string  `json:"author_tier"`
	IsFollowing bool    `json:"is_following"`
}

// publicSeriesView menyusun payload seri untuk pembaca. Field seri tetap utuh,
// tetapi objek author hanya diisi kolom publik - tanpa ini Preload("Author")
// ikut mengirim email dan saldo coin author ke siapa pun yang membuka seri.
func publicSeriesView(s models.Series) models.Series {
	s.Author = models.User{
		ID:         s.Author.ID,
		Name:       s.Author.Name,
		Username:   s.Author.Username,
		PenName:    s.Author.PenName,
		Bio:        s.Author.Bio,
		AvatarURL:  s.Author.AvatarURL,
		AuthorTier: s.Author.AuthorTier,
	}
	return s
}

func publicSeriesList(list []models.Series) []models.Series {
	for i := range list {
		list[i] = publicSeriesView(list[i])
	}
	return list
}

func (h *DiscoverController) enrichPublicSeriesAuthors(list []models.Series) []models.Series {
	if len(list) == 0 || h == nil || h.db == nil {
		return list
	}
	authorIDs := make([]uint64, 0, len(list))
	missingAuthorUser := make([]uint64, 0)
	seen := make(map[uint64]bool, len(list))
	seenMissing := make(map[uint64]bool)
	for _, s := range list {
		if s.AuthorID == 0 {
			continue
		}
		if !seen[s.AuthorID] {
			seen[s.AuthorID] = true
			authorIDs = append(authorIDs, s.AuthorID)
		}
		if s.Author.ID == 0 && !seenMissing[s.AuthorID] {
			seenMissing[s.AuthorID] = true
			missingAuthorUser = append(missingAuthorUser, s.AuthorID)
		}
	}
	if len(authorIDs) == 0 {
		return list
	}

	userMap := make(map[uint64]models.User, len(missingAuthorUser))
	if len(missingAuthorUser) > 0 {
		var users []models.User
		if err := h.db.Where("id IN ? AND deleted_at IS NULL", missingAuthorUser).Find(&users).Error; err == nil {
			for _, u := range users {
				userMap[u.ID] = u
			}
		}
	}

	var profiles []models.UserRoleProfile
	_ = h.db.Where("user_id IN ? AND role = ?", authorIDs, models.RoleAuthor).Find(&profiles).Error
	profMap := make(map[uint64]models.UserRoleProfile, len(profiles))
	for _, p := range profiles {
		profMap[p.UserID] = p
	}

	for i := range list {
		if list[i].Author.ID == 0 {
			if u, ok := userMap[list[i].AuthorID]; ok {
				list[i].Author = u
			}
		}
		if prof, ok := profMap[list[i].AuthorID]; ok {
			if prof.DisplayName != nil && strings.TrimSpace(*prof.DisplayName) != "" {
				list[i].Author.Name = strings.TrimSpace(*prof.DisplayName)
			}
			if prof.PenName != nil && strings.TrimSpace(*prof.PenName) != "" {
				list[i].Author.PenName = prof.PenName
				if strings.TrimSpace(list[i].Author.Name) == "" {
					list[i].Author.Name = strings.TrimSpace(*prof.PenName)
				}
			}
			if prof.Username != nil && strings.TrimSpace(*prof.Username) != "" {
				list[i].Author.Username = prof.Username
			}
			if prof.AvatarURL != nil && strings.TrimSpace(*prof.AvatarURL) != "" {
				list[i].Author.AvatarURL = prof.AvatarURL
			}
			if prof.Bio != nil {
				list[i].Author.Bio = prof.Bio
			}
		}
		if list[i].Author.ID == 0 && list[i].AuthorID > 0 {
			list[i].Author.ID = list[i].AuthorID
		}
		list[i] = publicSeriesView(list[i])
	}
	return list
}

func mapSeriesSort(sortParam, orderByParam string) string {
	raw := strings.ToLower(strings.TrimSpace(sortParam))
	if raw == "" {
		raw = strings.ToLower(strings.TrimSpace(orderByParam))
	}
	switch raw {
	case "trending", "popular", "views":
		return "views"
	case "new", "latest", "newest":
		return "newest"
	case "liked", "likes":
		return "likes"
	case "updated":
		return "updated"
	default:
		return ""
	}
}

type fypSections struct {
	Featured       []models.Series `json:"featured"`
	Trending       []models.Series `json:"trending"`
	Recommended    []models.Series `json:"recommended"`
	NewReleases    []models.Series `json:"new_releases"`
	Latest         []models.Series `json:"latest"`
	PopularAuthors []authorCard    `json:"popular_authors"`
}

type DiscoverController struct {
	seriesSvc   services.SeriesService
	episodeSvc  services.EpisodeService
	trackingSvc services.TrackingService
	socialSvc   services.SocialService
	userRepo    repositories.UserRepository
	rdb         *redis.Client
	db          *gorm.DB

	fypGeneration uint64
	fypSkipRedis  bool
	fypMu         sync.Mutex
	fypMemVal     fypSections
	fypMemExpiry  time.Time
	fypRebuilding bool
	fypWaiters    []chan fypSections
}

func NewDiscoverController(
	seriesSvc services.SeriesService,
	episodeSvc services.EpisodeService,
	trackingSvc services.TrackingService,
	userRepo repositories.UserRepository,
	socialSvc services.SocialService,
	rdb *redis.Client,
	db *gorm.DB,
) *DiscoverController {
	return &DiscoverController{
		seriesSvc:   seriesSvc,
		episodeSvc:  episodeSvc,
		trackingSvc: trackingSvc,
		socialSvc:   socialSvc,
		userRepo:    userRepo,
		rdb:         rdb,
		db:          db,
	}
}

func (h *DiscoverController) ListSeries(c *gin.Context) {
	page, perPage := controllers.PaginationParams(c)

	var genreID *uint64
	if g := c.Query("genre_id"); g != "" {
		if id, err := strconv.ParseUint(g, 10, 64); err == nil {
			genreID = &id
		}
	}
	if genreID == nil {
		if g := c.Query("genre"); g != "" && g != "all" && g != "All" {
			if id, err := strconv.ParseUint(g, 10, 64); err == nil {
				genreID = &id
			} else {
				var gm models.Genre
				if err := h.db.Where("name ILIKE ? OR slug ILIKE ?", g, g).First(&gm).Error; err == nil {
					genreID = &gm.ID
				}
			}
		}
	}

	status := c.Query("status")
	switch status {
	case "ongoing", "completed", "hiatus":
	default:
		status = repositories.SeriesVisibleStatus
	}

	search := strings.TrimSpace(c.Query("search"))
	if search == "" {
		search = strings.TrimSpace(c.Query("q"))
	}

	series, total, err := h.seriesSvc.List(repositories.SeriesFilter{
		Status:  status,
		Type:    c.Query("type"),
		AuType:  c.Query("au_type"),
		Search:  search,
		GenreID: genreID,
		OrderBy: mapSeriesSort(c.Query("sort"), c.Query("order_by")),
		Page:    page,
		PerPage: perPage,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Paginated(c, "Series fetched", h.enrichPublicSeriesAuthors(series), page, perPage, total)
}

func (h *DiscoverController) GetSeries(c *gin.Context) {
	param := c.Param("id")
	var (
		series *models.Series
		err    error
	)
	if id, parseErr := strconv.ParseUint(param, 10, 64); parseErr == nil {
		series, err = h.seriesSvc.GetByID(id)
	} else {
		series, err = h.seriesSvc.GetBySlug(param)
	}
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	viewerID := uint64(middleware.GetUserID(c))
	if series.Status == "draft" && viewerID != series.AuthorID && middleware.GetUserRole(c) != "admin" {
		helper.NotFound(c, "Series tidak ditemukan.")
		return
	}

	enriched := h.enrichPublicSeriesAuthors([]models.Series{*series})
	view := enriched[0]
	// Halaman detail seri menampilkan status like pembaca, status follow
	// pembaca terhadap author, dan jumlah follower author. Ketiganya bukan
	// kolom cnt_series, jadi harus diisi di sini. Tanpa ini UI selalu
	// menampilkan "belum di-like"/"belum di-follow" dan "0 followers" - dan
	// ketukan pada tombol follow justru meng-unfollow author yang sudah diikuti.
	view.IsLiked = h.isSeriesLikedBy(viewerID, view.ID)
	view.IsBookmarked = h.isSeriesBookmarkedBy(viewerID, view.ID)
	if middleware.GetUserRole(c) == models.RoleReader {
		view.IsFollowingAuthor = h.isFollowingAuthor(viewerID, view.AuthorID)
	}
	view.AuthorFollowersCount = h.authorFollowerCount(view.AuthorID)
	view.LastReadEpisode = h.lastReadEpisodeForSeries(viewerID, view.ID)

	helper.OK(c, "Series fetched", view)
}

// lastReadEpisodeForSeries mengambil episode terakhir yang dibaca viewer pada
// seri tertentu dari trc_reading_histories. viewerID 0 selalu nil.
func (h *DiscoverController) lastReadEpisodeForSeries(viewerID, seriesID uint64) *models.LastReadEpisodeSummary {
	if viewerID == 0 || seriesID == 0 || h.db == nil {
		return nil
	}
	var row struct {
		EpisodeID          uint64    `gorm:"column:episode_id"`
		EpisodeNumber      float64   `gorm:"column:episode_number"`
		Title              string    `gorm:"column:title"`
		LastReadPage       int       `gorm:"column:last_read_page"`
		ProgressPercentage float64   `gorm:"column:progress_percentage"`
		LastReadAt         time.Time `gorm:"column:last_read_at"`
	}
	err := h.db.Table("trc_reading_histories rh").
		Select("rh.episode_id, ep.episode_number, ep.title, rh.last_read_page, rh.progress_percentage, rh.last_read_at").
		Joins("JOIN cnt_episodes ep ON ep.id = rh.episode_id AND ep.deleted_at IS NULL").
		Where("rh.user_id = ? AND ep.series_id = ?", viewerID, seriesID).
		Order("rh.last_read_at DESC, rh.episode_id DESC").
		Limit(1).
		Scan(&row).Error
	if err != nil || row.EpisodeID == 0 {
		return nil
	}
	return &models.LastReadEpisodeSummary{
		EpisodeID:          row.EpisodeID,
		EpisodeNumber:      row.EpisodeNumber,
		Title:              row.Title,
		LastReadPage:       row.LastReadPage,
		ProgressPercentage: row.ProgressPercentage,
		LastReadAt:         row.LastReadAt,
	}
}

// isSeriesLikedBy melaporkan apakah viewer sudah menyukai seri. viewerID 0
// (belum login) selalu false tanpa menyentuh database.
func (h *DiscoverController) isSeriesLikedBy(viewerID, seriesID uint64) bool {
	if viewerID == 0 || seriesID == 0 || h.db == nil {
		return false
	}
	var count int64
	if err := h.db.Model(&models.SeriesLike{}).
		Where("user_id = ? AND series_id = ?", viewerID, seriesID).Count(&count).Error; err != nil {
		return false
	}
	return count > 0
}

// isSeriesBookmarkedBy melaporkan apakah viewer sudah menyimpan seri ke bookmark.
func (h *DiscoverController) isSeriesBookmarkedBy(viewerID, seriesID uint64) bool {
	if viewerID == 0 || seriesID == 0 || h.db == nil {
		return false
	}
	var count int64
	if err := h.db.Model(&models.Bookmark{}).
		Where("user_id = ? AND series_id = ?", viewerID, seriesID).Count(&count).Error; err != nil {
		return false
	}
	return count > 0
}

// isFollowingAuthor melaporkan apakah viewer mengikuti author. viewerID 0 atau
// mengikuti diri sendiri selalu false.
func (h *DiscoverController) isFollowingAuthor(viewerID, authorID uint64) bool {
	if viewerID == 0 || authorID == 0 || viewerID == authorID {
		return false
	}
	var count int64
	if err := h.db.Model(&models.Follow{}).
		Where("follower_id = ? AND followed_id = ?", viewerID, authorID).Count(&count).Error; err != nil {
		return false
	}
	return count > 0
}

// authorFollowerCount menghitung follower author. Kegagalan query dikembalikan
// sebagai 0 supaya kartu author tetap tampil walau hitungan gagal.
func (h *DiscoverController) authorFollowerCount(authorID uint64) int64 {
	if authorID == 0 {
		return 0
	}
	var count int64
	if err := h.db.Table("soc_follows").
		Where("followed_id = ?", authorID).Count(&count).Error; err != nil {
		return 0
	}
	return count
}

func (h *DiscoverController) ListEpisodes(c *gin.Context) {
	param := c.Param("id")
	var (
		series *models.Series
		err    error
	)
	if id, parseErr := strconv.ParseUint(param, 10, 64); parseErr == nil {
		series, err = h.seriesSvc.GetByID(id)
	} else {
		series, err = h.seriesSvc.GetBySlug(param)
	}
	if err != nil || series == nil || (series.Status == "draft" && series.AuthorID != uint64(middleware.GetUserID(c)) && middleware.GetUserRole(c) != "admin") {
		helper.NotFound(c, "Series tidak ditemukan.")
		return
	}
	seriesID := series.ID
	page, perPage := controllers.PaginationParams(c)
	episodes, total, err := h.episodeSvc.ListBySeries(seriesID, true, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	var viewerID uint64
	if uid := middleware.GetUserID(c); uid > 0 {
		viewerID = uint64(uid)
	}
	applyEpisodeUnlockState(episodes, viewerID, series.AuthorID, func(episodeIDs []uint64) (map[uint64]bool, error) {
		if h.db == nil || viewerID == 0 || len(episodeIDs) == 0 {
			return nil, nil
		}
		var unlockedIDs []uint64
		if err := h.db.Table("trx_episode_unlocks").
			Where("user_id = ? AND episode_id IN ?", viewerID, episodeIDs).
			Pluck("episode_id", &unlockedIDs).Error; err != nil {
			return nil, err
		}
		res := make(map[uint64]bool, len(unlockedIDs))
		for _, id := range unlockedIDs {
			res[id] = true
		}
		return res, nil
	})
	h.applyEpisodeReadHistory(episodes, viewerID, seriesID)
	helper.Paginated(c, "Episodes fetched", episodes, page, perPage, total)
}

// applyEpisodeReadHistory menandai episode yang pernah dibaca dan episode yang
// paling terakhir dibaca oleh viewer pada seri ini.
func (h *DiscoverController) applyEpisodeReadHistory(episodes []models.Episode, viewerID, seriesID uint64) {
	if viewerID == 0 || seriesID == 0 || h.db == nil || len(episodes) == 0 {
		return
	}
	type historyRow struct {
		EpisodeID          uint64  `gorm:"column:episode_id"`
		ProgressPercentage float64 `gorm:"column:progress_percentage"`
	}
	var rows []historyRow
	if err := h.db.Table("trc_reading_histories rh").
		Select("rh.episode_id, rh.progress_percentage").
		Joins("JOIN cnt_episodes ep ON ep.id = rh.episode_id AND ep.deleted_at IS NULL").
		Where("rh.user_id = ? AND ep.series_id = ?", viewerID, seriesID).
		Order("rh.last_read_at DESC, rh.episode_id DESC").
		Scan(&rows).Error; err != nil || len(rows) == 0 {
		return
	}
	lastReadEpID := rows[0].EpisodeID
	progressByEp := make(map[uint64]float64, len(rows))
	for _, r := range rows {
		progressByEp[r.EpisodeID] = r.ProgressPercentage
	}
	for i := range episodes {
		if pct, ok := progressByEp[episodes[i].ID]; ok {
			episodes[i].IsRead = true
			episodes[i].ReadProgress = pct
			if episodes[i].ID == lastReadEpID {
				episodes[i].IsLastRead = true
			}
		}
	}
}

type episodeUnlockLookup func(episodeIDs []uint64) (map[uint64]bool, error)

func applyEpisodeUnlockState(
	episodes []models.Episode,
	viewerID uint64,
	seriesAuthorID uint64,
	lookupUnlocked episodeUnlockLookup,
) {
	if len(episodes) == 0 {
		return
	}
	isAuthor := viewerID > 0 && viewerID == seriesAuthorID
	var paidIDs []uint64
	if !isAuthor && viewerID > 0 {
		for i := range episodes {
			if episodes[i].PriceCoins > 0 {
				paidIDs = append(paidIDs, episodes[i].ID)
			}
		}
	}
	var unlockedMap map[uint64]bool
	if len(paidIDs) > 0 && lookupUnlocked != nil {
		if m, err := lookupUnlocked(paidIDs); err == nil {
			unlockedMap = m
		}
	}
	for i := range episodes {
		unlocked := episodes[i].PriceCoins <= 0 || isAuthor || unlockedMap[episodes[i].ID]
		episodes[i].IsUnlocked = unlocked
		episodes[i].IsLocked = !unlocked
	}
}

func (h *DiscoverController) ListGenres(c *gin.Context) {
	genres, err := h.seriesSvc.ListGenres()
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Genres fetched", genres)
}

func (h *DiscoverController) GetAuthorProfile(c *gin.Context) {
	authorID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid author id", nil)
		return
	}
	viewerID := uint64(middleware.GetUserID(c))
	isSelf := viewerID == authorID

	var (
		author        *models.User
		authorErr     error
		authorProf    models.UserRoleProfile
		hasAuthorProf bool
		series        []models.Series
		rawSupporters []struct {
			UserID     uint64  `gorm:"column:user_id"`
			Name       string  `gorm:"column:name"`
			PenName    *string `gorm:"column:pen_name"`
			AvatarURL  *string `gorm:"column:avatar_url"`
			CoinsSpent int     `gorm:"column:coins_spent"`
		}
		rawAuthorBadges []struct {
			ID             uint64    `gorm:"column:id"`
			Name           string    `gorm:"column:name"`
			Slug           string    `gorm:"column:slug"`
			Description    *string   `gorm:"column:description"`
			IconURL        *string   `gorm:"column:icon_url"`
			ConditionType  string    `gorm:"column:condition_type"`
			ConditionValue int       `gorm:"column:condition_value"`
			IsPinned       bool      `gorm:"column:is_pinned"`
			EarnedAt       time.Time `gorm:"column:earned_at"`
		}
		followerCount, seriesCount, totalViews int64
		isFollowing                            bool
	)

	var wg sync.WaitGroup
	wg.Add(6)
	go func() {
		defer wg.Done()
		author, authorErr = h.userRepo.FindByID(authorID)
	}()
	go func() {
		defer wg.Done()
		if err := h.db.Where("user_id = ? AND role = ?", authorID, models.RoleAuthor).First(&authorProf).Error; err == nil {
			hasAuthorProf = true
		}
	}()
	go func() {
		defer wg.Done()
		s, _, _ := h.seriesSvc.List(repositories.SeriesFilter{
			AuthorID: &authorID, Status: repositories.SeriesVisibleStatus, OrderBy: "updated", Page: 1, PerPage: 20,
		})
		series = h.enrichPublicSeriesAuthors(s)
	}()
	go func() {
		defer wg.Done()
		h.db.Table("gam_season_supporters ss").
			Select("ss.user_id, u.name, u.pen_name, u.avatar_url, SUM(ss.coins_spent) AS coins_spent").
			Joins("JOIN usr_users u ON u.id = ss.user_id").
			Where("ss.author_id = ? AND u.deleted_at IS NULL AND u.role != 'admin'", authorID).
			Group("ss.user_id, u.name, u.pen_name, u.avatar_url").
			Order("coins_spent DESC, ss.user_id DESC").Limit(10).Scan(&rawSupporters)
	}()
	go func() {
		defer wg.Done()
		var stats struct {
			FollowerCount int64 `gorm:"column:follower_count"`
			SeriesCount   int64 `gorm:"column:series_count"`
			TotalViews    int64 `gorm:"column:total_views"`
			IsFollowing   bool  `gorm:"column:is_following"`
		}
		h.db.Raw(`
			SELECT
				(SELECT COUNT(*) FROM soc_follows WHERE followed_id = ?) AS follower_count,
				(SELECT COUNT(*) FROM cnt_series WHERE author_id = ? AND status <> 'draft' AND deleted_at IS NULL) AS series_count,
				COALESCE((SELECT SUM(total_views) FROM cnt_series WHERE author_id = ? AND deleted_at IS NULL), 0) AS total_views,
				EXISTS(SELECT 1 FROM soc_follows WHERE follower_id = ? AND followed_id = ? AND ? > 0 AND ? <> ?) AS is_following
		`, authorID, authorID, authorID, viewerID, authorID, viewerID, viewerID, authorID).Scan(&stats)
		followerCount = stats.FollowerCount
		seriesCount = stats.SeriesCount
		totalViews = stats.TotalViews
		isFollowing = stats.IsFollowing
	}()
	go func() {
		defer wg.Done()
		h.db.Table("gam_user_badges ub").
			Select("b.id, b.name, b.slug, b.description, b.icon_url, b.condition_type, b.condition_value, ub.is_pinned, ub.earned_at").
			Joins("JOIN gam_badges b ON b.id = ub.badge_id").
			Where("ub.user_id = ?", authorID).
			Order("ub.is_pinned DESC, CASE WHEN b.condition_type IN ('followers_count', 'author_rank') THEN 0 ELSE 1 END ASC, ub.earned_at DESC, b.id ASC").
			Limit(12).
			Scan(&rawAuthorBadges)
	}()
	wg.Wait()

	if authorErr != nil || author == nil || author.Role == "admin" || author.IsRestricted(time.Now()) {
		helper.NotFound(c, "author not found")
		return
	}
	isAuthor := author.Role == models.RoleAuthor ||
		hasAuthorProf ||
		seriesCount > 0 ||
		(author.PenName != nil && strings.TrimSpace(*author.PenName) != "")
	if !isAuthor {
		helper.NotFound(c, "author not found")
		return
	}

	supporters := make([]gin.H, 0, len(rawSupporters))
	for _, s := range rawSupporters {
		supporters = append(supporters, gin.H{
			"user": gin.H{
				"id":         s.UserID,
				"name":       s.Name,
				"pen_name":   s.PenName,
				"avatar_url": s.AvatarURL,
			},
			"total_spend": s.CoinsSpent,
		})
	}

	authorTier := services.NormalizeAuthorTier(author.AuthorTier)
	if h.db != nil {
		if syncedTier, _, _ := services.EvaluateAndSyncAuthorTier(h.db, authorID, nil); syncedTier != "" {
			authorTier = syncedTier
		}
	}
	canCustomizeBanner := services.CanCustomizeAuthorBanner(authorTier, author.IsAuthorPro())
	authorPenName := firstNonEmptyPtr(authorProf.PenName, authorProf.DisplayName, author.PenName)
	authorDisplayName := author.Name
	if authorPenName != nil && strings.TrimSpace(*authorPenName) != "" {
		authorDisplayName = *authorPenName
	}

	var (
		authorBio    *string
		authorAvatar *string
		authorBanner *string
		authorSocial *string
	)
	if hasAuthorProf {
		// Profil author punya baris sendiri: jangan fallback ke usr_users karena
		// kolom usr_users menyimpan profil peran yang sedang aktif (bisa milik Reader).
		authorBio = authorProf.Bio
		authorAvatar = authorProf.AvatarURL
		authorBanner = authorProf.BannerURL
		authorSocial = authorProf.SocialLinks
	} else if author.Role == models.RoleAuthor {
		authorBio = author.Bio
		authorAvatar = author.AvatarURL
		authorBanner = author.BannerURL
		authorSocial = author.SocialLinks
	}

	authorUsername := ""
	if hasAuthorProf && authorProf.Username != nil && strings.TrimSpace(*authorProf.Username) != "" {
		authorUsername = strings.TrimSpace(*authorProf.Username)
	} else if author.Role == models.RoleAuthor && author.Username != nil && strings.TrimSpace(*author.Username) != "" {
		authorUsername = strings.TrimSpace(*author.Username)
	}

	locale := helper.RequestLocale(c)
	authorBadges := make([]gin.H, 0, len(rawAuthorBadges))
	for _, b := range rawAuthorBadges {
		name := b.Name
		desc := b.Description
		if locale != "" {
			name = l10n.TranslateMessage(locale, name)
			if desc != nil && *desc != "" {
				tr := l10n.TranslateMessage(locale, *desc)
				desc = &tr
			}
		}
		meta := services.ResolveBadgeMeta(b.Slug, b.ConditionType, b.ConditionValue)
		authorBadges = append(authorBadges, gin.H{
			"id":              b.ID,
			"name":            name,
			"slug":            b.Slug,
			"description":     desc,
			"icon_url":        b.IconURL,
			"condition_type":  b.ConditionType,
			"condition_value": b.ConditionValue,
			"category":        meta.Category,
			"tier":            meta.Tier,
			"tier_order":      meta.TierOrder,
			"is_seasonal":     meta.IsSeasonal,
			"is_pinned":       b.IsPinned,
			"earned_at":       b.EarnedAt,
		})
	}

	viewerIsReader := middleware.GetUserRole(c) == models.RoleReader
	helper.OK(c, "Author profile fetched", gin.H{
		"author": gin.H{
			"id":                   author.ID,
			"name":                 authorDisplayName,
			"username":             authorUsername,
			"pen_name":             authorPenName,
			"bio":                  authorBio,
			"author_bio":           authorBio,
			"avatar_url":                readerProfileMediaURL(authorAvatar),
			"author_avatar_url":         readerProfileMediaURL(authorAvatar),
			"author_tier":               authorTier,
			"is_author_pro":             author.IsAuthorPro(),
			"banner_url":                readerProfileMediaURL(authorBanner),
			"author_banner_url":         readerProfileMediaURL(authorBanner),
			"social_links":              authorSocial,
			"author_social_links":       authorSocial,
			"followers_count":           followerCount,
			"series_count":              seriesCount,
			"total_views":               totalViews,
			"joined_at":                 author.CreatedAt,
			"is_verified":               authorTier == "popular",
			"can_tip":                   true,
			"can_customize_banner":      canCustomizeBanner,
			"banner_unlock_requirement": "silver_or_pro",
		},
		"badges":         authorBadges,
		"series":         series,
		"top_supporters": supporters,
		"is_following":   isFollowing && viewerIsReader,
		"is_self":        isSelf,
	})
}

func (h *DiscoverController) Search(c *gin.Context) {
	q := strings.TrimSpace(c.Query("q"))
	if q == "" {
		q = strings.TrimSpace(c.Query("search"))
	}
	genre := c.Query("genre")
	orderBy := mapSeriesSort(c.Query("sort"), c.Query("order_by"))
	page, perPage := controllers.PaginationParams(c)

	if strings.TrimSpace(q) != "" {
		h.recordSearchHistory(uint64(middleware.GetUserID(c)), q)
	}

	var genreID *uint64
	if g := c.Query("genre_id"); g != "" {
		if id, err := strconv.ParseUint(g, 10, 64); err == nil {
			genreID = &id
		}
	}
	if genreID == nil && genre != "" && genre != "all" && genre != "All" {
		if id, err := strconv.ParseUint(genre, 10, 64); err == nil {
			genreID = &id
		} else {
			var g models.Genre
			if err := h.db.Where("name ILIKE ? OR slug ILIKE ?", genre, genre).First(&g).Error; err == nil {
				genreID = &g.ID
			}
		}
	}

	series, total, _ := h.seriesSvc.List(repositories.SeriesFilter{
		Search:  q,
		AuType:  c.Query("au_type"),
		GenreID: genreID,
		Status:  repositories.SeriesVisibleStatus,
		OrderBy: orderBy,
		Page:    page,
		PerPage: perPage,
	})
	series = h.enrichPublicSeriesAuthors(series)

	type userCard struct {
		ID               uint64  `json:"id"`
		Name             string  `json:"name"`
		PenName          *string `json:"pen_name"`
		AvatarURL        *string `json:"avatar_url"`
		Role             string  `json:"role"`
		HasAuthorProfile bool    `json:"has_author_profile"`
	}
	users := make([]userCard, 0)
	if q != "" {
		var rawUsers []models.User
		pattern := helper.ContainsILike(q)
		h.db.Where("(name ILIKE ? OR pen_name ILIKE ?) AND role != 'admin' AND deleted_at IS NULL", pattern, pattern).
			Where(accountstate.ActiveSQL("usr_users")).
			Limit(10).Find(&rawUsers)

		authorIDs := make(map[uint64]bool, len(rawUsers))
		if len(rawUsers) > 0 {
			ids := make([]uint64, len(rawUsers))
			for i, u := range rawUsers {
				ids[i] = u.ID
			}
			var profIDs []uint64
			h.db.Model(&models.UserRoleProfile{}).
				Where("user_id IN ? AND role = ?", ids, models.RoleAuthor).
				Pluck("user_id", &profIDs)
			for _, id := range profIDs {
				authorIDs[id] = true
			}
			var seriesAuthorIDs []uint64
			h.db.Table("cnt_series").
				Where("author_id IN ? AND deleted_at IS NULL", ids).
				Distinct("author_id").
				Pluck("author_id", &seriesAuthorIDs)
			for _, id := range seriesAuthorIDs {
				authorIDs[id] = true
			}
		}

		for _, u := range rawUsers {
			hasAuthor := u.Role == models.RoleAuthor ||
				authorIDs[u.ID] ||
				(u.PenName != nil && strings.TrimSpace(*u.PenName) != "")
			users = append(users, userCard{u.ID, u.Name, u.PenName, u.AvatarURL, u.Role, hasAuthor})
		}
	}

	lastPage := 1
	if perPage > 0 && total > 0 {
		lastPage = int((total + int64(perPage) - 1) / int64(perPage))
	}

	helper.OK(c, "Search results", gin.H{
		"data":  series,
		"users": users,
		"meta": gin.H{
			"total":     total,
			"page":      page,
			"per_page":  perPage,
			"last_page": lastPage,
		},
	})
}

// InvalidateFYP removes all public snapshots after a successful content write.
func (h *DiscoverController) InvalidateFYP(ctx context.Context) {
	h.fypMu.Lock()
	defer h.fypMu.Unlock()
	h.fypGeneration++
	h.fypMemVal = fypSections{}
	h.fypMemExpiry = time.Time{}
	h.fypSkipRedis = true
	if h.rdb != nil {
		bounded, cancel := context.WithTimeout(ctx, 2*time.Second)
		defer cancel()
		_ = h.rdb.Del(bounded, fypCacheKey).Err()
	}
}

func (h *DiscoverController) InvalidateContentCache() gin.HandlerFunc {
	return func(c *gin.Context) {
		c.Next()
		if c.Request.Method == "GET" || c.Request.Method == "HEAD" || c.Request.Method == "OPTIONS" || c.Writer.Status() < 200 || c.Writer.Status() >= 300 {
			return
		}
		path := c.Request.URL.Path
		if (strings.HasSuffix(path, "/auth/account") && c.Request.Method == "DELETE") ||
			(strings.Contains(path, "/admin/users/") && (strings.HasSuffix(path, "/status") || c.Request.Method == "DELETE")) ||
			strings.Contains(path, "/admin/reports/") {
			h.InvalidateFYP(context.Background())
			return
		}
		if (strings.Contains(path, "/author/") || strings.Contains(path, "/admin/")) &&
			(strings.Contains(path, "/series") || strings.Contains(path, "/episodes") || strings.Contains(path, "/pages") || strings.Contains(path, "/content")) {
			h.InvalidateFYP(context.Background())
		}
	}
}

func (h *DiscoverController) WarmFYP() {
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
		defer cancel()
		_ = h.loadFYPSections(ctx)
	}()
}

// fetchSeriesOrderedByIDs loads multiple non-draft series via a single batch
// call when the underlying service supports it, preserving requested order and
// deduplicating repeated IDs.
func (h *DiscoverController) fetchSeriesOrderedByIDs(ids []uint64) []models.Series {
	if len(ids) == 0 || h.seriesSvc == nil {
		return nil
	}
	seen := make(map[uint64]bool, len(ids))
	unique := make([]uint64, 0, len(ids))
	for _, id := range ids {
		if id > 0 && !seen[id] {
			seen[id] = true
			unique = append(unique, id)
		}
	}
	if len(unique) == 0 {
		return nil
	}
	var raw []models.Series
	if lister, ok := h.seriesSvc.(services.SeriesSummaryBatchLister); ok {
		loaded, err := lister.GetSummariesByIDs(unique)
		if err == nil {
			raw = loaded
		}
	} else {
		raw = make([]models.Series, 0, len(unique))
		for _, id := range unique {
			if s, err := h.seriesSvc.GetByID(id); err == nil && s != nil {
				raw = append(raw, *s)
			}
		}
	}
	byID := make(map[uint64]models.Series, len(raw))
	for _, s := range raw {
		if s.Status != "draft" && s.DeletedAt == nil {
			byID[s.ID] = s
		}
	}
	out := make([]models.Series, 0, len(unique))
	for _, id := range unique {
		if s, ok := byID[id]; ok {
			out = append(out, s)
		}
	}
	return out
}

func (h *DiscoverController) loadTrendingDaily(limit int) []models.Series {
	if limit <= 0 {
		limit = 10
	}
	var dailyRows []struct {
		SeriesID   uint64 `gorm:"column:series_id"`
		DailyViews int64  `gorm:"column:daily_views"`
	}
	if h.db != nil {
		_ = h.db.Raw(`
			SELECT e.series_id, COUNT(vl.id) AS daily_views
			FROM trc_views_log vl
			JOIN cnt_episodes e ON e.id = vl.episode_id AND e.deleted_at IS NULL
			JOIN cnt_series s ON s.id = e.series_id AND s.deleted_at IS NULL AND s.status <> 'draft'
			WHERE vl.viewed_at >= NOW() - INTERVAL '24 hours'
			GROUP BY e.series_id
			ORDER BY daily_views DESC
			LIMIT ?
		`, limit).Scan(&dailyRows).Error
	}

	dailyIDs := make([]uint64, len(dailyRows))
	for i, row := range dailyRows {
		dailyIDs[i] = row.SeriesID
	}
	result := h.fetchSeriesOrderedByIDs(dailyIDs)
	seenIDs := make(map[uint64]bool, limit)
	for _, s := range result {
		seenIDs[s.ID] = true
	}

	// Default fallback: penuhi dari all-time total_views & total_likes
	if len(result) < limit {
		fallbackList, _, _ := h.seriesSvc.List(repositories.SeriesFilter{
			Status:  repositories.SeriesVisibleStatus,
			OrderBy: "views",
			Page:    1,
			PerPage: limit + 5,
		})
		for _, s := range fallbackList {
			if !seenIDs[s.ID] {
				result = append(result, s)
				seenIDs[s.ID] = true
				if len(result) >= limit {
					break
				}
			}
		}
	}
	return result
}

func (h *DiscoverController) loadLatestUpdates(limit int) []models.Series {
	if limit <= 0 {
		limit = 10
	}
	var epRows []struct {
		SeriesID          uint64     `gorm:"column:series_id"`
		LatestEpNumber    float64    `gorm:"column:latest_ep_number"`
		LatestEpPublished *time.Time `gorm:"column:latest_ep_time"`
	}
	if h.db != nil {
		_ = h.db.Raw(`
			SELECT e.series_id,
			       MAX(e.episode_number) AS latest_ep_number,
			       MAX(COALESCE(e.published_at, e.created_at)) AS latest_ep_time
			FROM cnt_episodes e
			JOIN cnt_series s ON s.id = e.series_id AND s.deleted_at IS NULL AND s.status <> 'draft'
			WHERE e.status = 'published' AND e.deleted_at IS NULL
			GROUP BY e.series_id
			ORDER BY latest_ep_time DESC
			LIMIT ?
		`, limit).Scan(&epRows).Error
	}

	epIDs := make([]uint64, len(epRows))
	latestNumBySeries := make(map[uint64]float64, len(epRows))
	for i, r := range epRows {
		epIDs[i] = r.SeriesID
		latestNumBySeries[r.SeriesID] = r.LatestEpNumber
	}
	result := h.fetchSeriesOrderedByIDs(epIDs)
	seenIDs := make(map[uint64]bool, limit)
	for i := range result {
		if n, ok := latestNumBySeries[result[i].ID]; ok {
			result[i].LastEpisodeNumber = n
		}
		seenIDs[result[i].ID] = true
	}

	// Fallback jika belum semua seri memiliki episode
	if len(result) < limit {
		fallbackList, _, _ := h.seriesSvc.List(repositories.SeriesFilter{
			Status:  repositories.SeriesVisibleStatus,
			OrderBy: "updated",
			Page:    1,
			PerPage: limit + 5,
		})
		for _, s := range fallbackList {
			if !seenIDs[s.ID] {
				result = append(result, s)
				seenIDs[s.ID] = true
				if len(result) >= limit {
					break
				}
			}
		}
	}
	return result
}

func (h *DiscoverController) getPersonalizedRecommendations(ctx context.Context, userID uint64, limit int) []models.Series {
	if userID == 0 || h.db == nil {
		return nil
	}
	if limit <= 0 {
		limit = 10
	}

	// 1. Cari top genre pembaca dari riwayat baca & bookmark
	var topGenreIDs []uint64
	_ = h.db.Raw(`
		SELECT genre_id FROM (
			SELECT sg.genre_id, COUNT(*) AS affinity
			FROM trc_reading_histories rh
			JOIN cnt_episodes e ON e.id = rh.episode_id AND e.deleted_at IS NULL
			JOIN cnt_series_genres sg ON sg.series_id = e.series_id
			WHERE rh.user_id = ?
			GROUP BY sg.genre_id

			UNION ALL

			SELECT sg.genre_id, COUNT(*) * 2 AS affinity
			FROM soc_bookmarks b
			JOIN cnt_series_genres sg ON sg.series_id = b.series_id
			WHERE b.user_id = ?
			GROUP BY sg.genre_id
		) combined
		GROUP BY genre_id
		ORDER BY SUM(affinity) DESC
		LIMIT 3
	`, userID, userID).Pluck("genre_id", &topGenreIDs).Error

	// 2. Format favorit pembaca (modern vs classic)
	var preferredAuTypes []string
	_ = h.db.Raw(`
		SELECT s.au_type
		FROM trc_reading_histories rh
		JOIN cnt_episodes e ON e.id = rh.episode_id AND e.deleted_at IS NULL
		JOIN cnt_series s ON s.id = e.series_id AND s.deleted_at IS NULL
		WHERE rh.user_id = ?
		GROUP BY s.au_type
		ORDER BY COUNT(*) DESC
		LIMIT 1
	`, userID).Pluck("au_type", &preferredAuTypes).Error

	preferredAuType := ""
	if len(preferredAuTypes) > 0 {
		preferredAuType = preferredAuTypes[0]
	}

	if len(topGenreIDs) == 0 && preferredAuType == "" {
		return nil
	}

	query := h.db.Table("cnt_series").
		Distinct("cnt_series.id").
		Joins("LEFT JOIN cnt_series_genres sg ON sg.series_id = cnt_series.id").
		Where("cnt_series.status <> 'draft' AND cnt_series.deleted_at IS NULL")

	if len(topGenreIDs) > 0 {
		query = query.Where("sg.genre_id IN (?) OR cnt_series.au_type = ?", topGenreIDs, preferredAuType)
	} else if preferredAuType != "" {
		query = query.Where("cnt_series.au_type = ?", preferredAuType)
	}

	var seriesIDs []uint64
	_ = query.Order("cnt_series.total_likes DESC, cnt_series.total_views DESC, cnt_series.id DESC").
		Limit(limit).
		Pluck("cnt_series.id", &seriesIDs).Error

	if len(seriesIDs) == 0 {
		return nil
	}

	return h.enrichPublicSeriesAuthors(h.fetchSeriesOrderedByIDs(seriesIDs))
}

// loadFYPSections menyajikan 5 seksi utama beranda melalui hierarki L1 RAM ->
// L2 Redis -> Singleflight PostgreSQL agar tahan lonjakan ratusan ribu user
// tanpa cache stampede (thundering herd).
func (h *DiscoverController) loadFYPSections(ctx context.Context) fypSections {
	now := time.Now()
	h.fypMu.Lock()
	if now.Before(h.fypMemExpiry) {
		val := h.fypMemVal
		h.fypMu.Unlock()
		return val
	}
	// Stale-while-revalidate: jika sudah pernah terisi di RAM, langsung kembalikan
	// nilai lama (<1ms) sambil merefresh di background.
	hasStale := !h.fypMemExpiry.IsZero()
	if hasStale {
		val := h.fypMemVal
		if !h.fypRebuilding {
			h.fypRebuilding = true
			go h.rebuildFYPAsync()
		}
		h.fypMu.Unlock()
		return val
	}
	if h.fypRebuilding {
		ch := make(chan fypSections, 1)
		h.fypWaiters = append(h.fypWaiters, ch)
		h.fypMu.Unlock()
		select {
		case val := <-ch:
			return val
		case <-ctx.Done():
			return fypSections{}
		}
	}
	h.fypRebuilding = true
	h.fypMu.Unlock()

	return h.doRebuildFYP(ctx)
}

func (h *DiscoverController) rebuildFYPAsync() {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	_ = h.doRebuildFYP(ctx)
}

// loadSeasonSpotlightSeries resolves the top published series of the most
// recent season winner for the requested Top Author rank (rank 1 = Featured
// Homepage Banner for 30 days, rank 2 = Featured Recommendation Slot for 14 days).
func (h *DiscoverController) loadSeasonSpotlightSeries(rank int) *models.Series {
	if h == nil || h.db == nil || rank <= 0 {
		return nil
	}
	var authorID uint64
	err := h.db.Raw(`
		SELECT user_id
		FROM gam_season_reward_payouts
		WHERE category = 'top_author'
		  AND rank = ?
		  AND reward_expires_at IS NOT NULL
		  AND reward_expires_at > NOW()
		ORDER BY season_id DESC, id DESC
		LIMIT 1
	`, rank).Scan(&authorID).Error
	if err != nil || authorID == 0 {
		return nil
	}
	var seriesID uint64
	if err := h.db.Table("cnt_series").
		Select("id").
		Where("author_id = ? AND status <> 'draft' AND deleted_at IS NULL", authorID).
		Order("total_views DESC, total_likes DESC, id DESC").
		Limit(1).
		Scan(&seriesID).Error; err != nil || seriesID == 0 {
		return nil
	}
	fetched := h.enrichPublicSeriesAuthors(h.fetchSeriesOrderedByIDs([]uint64{seriesID}))
	if len(fetched) == 0 {
		return nil
	}
	return &fetched[0]
}

func prependUniqueSeries(target []models.Series, spotlight *models.Series, maxLen int) []models.Series {
	if spotlight == nil || spotlight.ID == 0 {
		return target
	}
	out := make([]models.Series, 0, len(target)+1)
	out = append(out, *spotlight)
	for _, item := range target {
		if item.ID == spotlight.ID {
			continue
		}
		out = append(out, item)
		if maxLen > 0 && len(out) >= maxLen {
			break
		}
	}
	return out
}

func (h *DiscoverController) doRebuildFYP(ctx context.Context) fypSections {
	h.fypMu.Lock()
	generation, skipRedis := h.fypGeneration, h.fypSkipRedis
	h.fypMu.Unlock()
	var sections fypSections
	cacheHit := false
	if h.rdb != nil && !skipRedis {
		if cached, err := h.rdb.Get(ctx, fypCacheKey).Bytes(); err == nil {
			if jsonErr := json.Unmarshal(cached, &sections); jsonErr == nil && len(sections.Trending) > 0 {
				cacheHit = true
			}
		}
	}

	if !cacheHit {
		var wg sync.WaitGroup
		wg.Add(5)
		go func() {
			defer wg.Done()
			list := h.loadTrendingDaily(10)
			list = h.enrichPublicSeriesAuthors(list)
			sections.Trending = list
			featured := list
			if len(featured) > 5 {
				featured = featured[:5]
			}
			// Rank #1 Top Creator reward: 30-day Featured Homepage Banner slot
			if winnerBanner := h.loadSeasonSpotlightSeries(1); winnerBanner != nil {
				featured = prependUniqueSeries(featured, winnerBanner, 5)
			}
			sections.Featured = featured
		}()
		go func() {
			defer wg.Done()
			list, _, _ := h.seriesSvc.List(repositories.SeriesFilter{Status: repositories.SeriesVisibleStatus, OrderBy: "likes", Page: 1, PerPage: 10})
			rec := h.enrichPublicSeriesAuthors(list)
			// Rank #2 Top Creator reward: 14-day Featured Recommendation Slot
			if winnerRec := h.loadSeasonSpotlightSeries(2); winnerRec != nil {
				rec = prependUniqueSeries(rec, winnerRec, 10)
			}
			sections.Recommended = rec
		}()
		go func() {
			defer wg.Done()
			list, _, _ := h.seriesSvc.List(repositories.SeriesFilter{Status: repositories.SeriesVisibleStatus, OrderBy: "newest", Page: 1, PerPage: 10})
			sections.NewReleases = h.enrichPublicSeriesAuthors(list)
		}()
		go func() {
			defer wg.Done()
			list := h.loadLatestUpdates(10)
			sections.Latest = h.enrichPublicSeriesAuthors(list)
		}()
		go func() {
			defer wg.Done()
			popularAuthors, _ := h.userRepo.FindPopularAuthors(5)
			cards := make([]authorCard, 0, len(popularAuthors))
			for _, a := range popularAuthors {
				cards = append(cards, authorCard{
					ID: a.ID, Name: a.Name, Username: a.Username, PenName: a.PenName, AvatarURL: a.AvatarURL, AuthorTier: a.AuthorTier,
				})
			}
			sections.PopularAuthors = cards
		}()
		wg.Wait()

	}

	h.fypMu.Lock()
	if generation != h.fypGeneration && ctx.Err() == nil {
		h.fypMu.Unlock()
		return h.doRebuildFYP(ctx)
	}
	if generation != h.fypGeneration {
		sections = fypSections{}
	} else if h.rdb != nil && !cacheHit {
		if b, marshalErr := json.Marshal(sections); marshalErr == nil {
			if h.rdb.Set(ctx, fypCacheKey, b, fypCacheTTL).Err() == nil {
				h.fypSkipRedis = false
			}
		}
	}
	h.fypMemVal = sections
	if generation == h.fypGeneration {
		h.fypMemExpiry = time.Now().Add(fypMemTTL)
	}
	h.fypRebuilding = false
	waiters := h.fypWaiters
	h.fypWaiters = nil
	h.fypMu.Unlock()

	for _, ch := range waiters {
		ch <- sections
	}
	return sections
}

func (h *DiscoverController) GetFYP(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	sections := h.filterFYPVisibility(c.Request.Context(), h.loadFYPSections(c.Request.Context()))

	continueItems := []gin.H{}
	if userID > 0 {
		histories, _, _ := h.trackingSvc.GetReadingHistory(userID, 1, 5)
		for _, entry := range histories {
			if entry.Episode.SeriesID == 0 ||
				entry.Episode.DeletedAt != nil ||
				entry.Episode.Series.ID == 0 ||
				entry.Episode.Series.DeletedAt != nil ||
				entry.Episode.Series.Status == "draft" {
				continue
			}
			continueItems = append(continueItems, buildContinueReadingItem(entry))
		}
	}

	popularAuthors := make([]authorCard, len(sections.PopularAuthors))
	copy(popularAuthors, sections.PopularAuthors)
	if userID > 0 && middleware.GetUserRole(c) == models.RoleReader && len(popularAuthors) > 0 {
		authorIDs := make([]uint64, 0, len(popularAuthors))
		for _, a := range popularAuthors {
			authorIDs = append(authorIDs, a.ID)
		}
		var followedIDs []uint64
		h.db.Table("soc_follows").
			Where("follower_id = ? AND followed_id IN ?", userID, authorIDs).
			Pluck("followed_id", &followedIDs)
		followedMap := make(map[uint64]bool, len(followedIDs))
		for _, id := range followedIDs {
			followedMap[id] = true
		}
		for i := range popularAuthors {
			popularAuthors[i].IsFollowing = followedMap[popularAuthors[i].ID]
		}
	}

	recommendedList := sections.Recommended
	if userID > 0 {
		if personalized := h.getPersonalizedRecommendations(c.Request.Context(), userID, 10); len(personalized) > 0 {
			recommendedList = personalized
		}
	}

	helper.OK(c, "FYP fetched", gin.H{
		"featured":         sections.Featured,
		"trending":         sections.Trending,
		"recommended":      recommendedList,
		"new_releases":     sections.NewReleases,
		"latest":           sections.Latest,
		"popular_authors":  popularAuthors,
		"continue_reading": continueItems,
	})
}

func (h *DiscoverController) GetSearchSuggestions(c *gin.Context) {
	q := c.Query("q")
	if len(q) < 2 {
		helper.OK(c, "Suggestions fetched", gin.H{"data": []string{}})
		return
	}
	titles := make([]string, 0)
	h.db.Model(&models.Series{}).
		Where("title ILIKE ? AND status <> 'draft' AND deleted_at IS NULL", helper.ContainsILike(q)).
		Where(accountstate.SeriesAuthorSQL("cnt_series")).
		Limit(8).Pluck("title", &titles)
	helper.OK(c, "Suggestions fetched", gin.H{"data": titles})
}

const (
	searchHistoryMax = 10
	searchHistoryTTL = 30 * 24 * time.Hour
)

func searchHistoryKey(userID uint64) string {
	return fmt.Sprintf("search:history:%d", userID)
}

func (h *DiscoverController) recordSearchHistory(userID uint64, q string) {
	if h.rdb == nil || userID == 0 {
		return
	}
	q = strings.TrimSpace(q)
	if q == "" {
		return
	}
	ctx := context.Background()
	key := searchHistoryKey(userID)
	pipe := h.rdb.Pipeline()
	pipe.LRem(ctx, key, 0, q)
	pipe.LPush(ctx, key, q)
	pipe.LTrim(ctx, key, 0, searchHistoryMax-1)
	pipe.Expire(ctx, key, searchHistoryTTL)
	_, _ = pipe.Exec(ctx)
}

func (h *DiscoverController) GetSearchHistory(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	history := make([]string, 0)
	if h.rdb != nil {
		if items, err := h.rdb.LRange(context.Background(), searchHistoryKey(userID), 0, -1).Result(); err == nil {
			history = items
		}
	}
	helper.OK(c, "Search history fetched", gin.H{"data": history})
}

func (h *DiscoverController) ClearSearchHistory(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	if h.rdb != nil {
		_, _ = h.rdb.Del(context.Background(), searchHistoryKey(userID)).Result()
	}
	helper.NoContent(c, "Search history cleared")
}

func firstNonEmptyPtr(ptrs ...*string) *string {
	for _, p := range ptrs {
		if p != nil && strings.TrimSpace(*p) != "" {
			return p
		}
	}
	return nil
}

func (h *DiscoverController) GetPublicReaderProfile(c *gin.Context) {
	targetID, err := strconv.ParseUint(c.Param("userId"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid user id", nil)
		return
	}
	viewerID := uint64(middleware.GetUserID(c))
	isSelf := viewerID == targetID

	type badgeRow struct {
		ID             uint64    `gorm:"column:id"`
		Name           string    `gorm:"column:name"`
		Slug           string    `gorm:"column:slug"`
		Description    *string   `gorm:"column:description"`
		IconURL        *string   `gorm:"column:icon_url"`
		ConditionType  string    `gorm:"column:condition_type"`
		ConditionValue int       `gorm:"column:condition_value"`
		IsPinned       bool      `gorm:"column:is_pinned"`
		EarnedAt       time.Time `gorm:"column:earned_at"`
	}
	type followedAuthorRow struct {
		ID          uint64  `gorm:"column:id"`
		Name        string  `gorm:"column:name"`
		PenName     *string `gorm:"column:pen_name"`
		DisplayName *string `gorm:"column:display_name"`
		AvatarURL   *string `gorm:"column:avatar_url"`
		AuthorTier  string  `gorm:"column:author_tier"`
	}

	var (
		target           *models.User
		targetErr        error
		readerProf       models.UserRoleProfile
		hasReaderProf    bool
		followingCount   int64
		bookmarksCount   int64
		unlockedCount    int64
		authorProfCount  int64
		authorSeriesCnt  int64
		gamTotalXP       int64
		rawBadges        []badgeRow
		rawFollowingAuth []followedAuthorRow
		wg               sync.WaitGroup
	)
	wg.Add(5)
	go func() {
		defer wg.Done()
		target, targetErr = h.userRepo.FindByID(targetID)
	}()
	go func() {
		defer wg.Done()
		if err := h.db.Where("user_id = ? AND role = ?", targetID, models.RoleReader).First(&readerProf).Error; err == nil {
			hasReaderProf = true
		}
	}()
	go func() {
		defer wg.Done()
		var stats struct {
			FollowingCount int64 `gorm:"column:following_count"`
			BookmarksCount int64 `gorm:"column:bookmarks_count"`
			UnlockedCount  int64 `gorm:"column:unlocked_count"`
			AuthorProfCnt  int64 `gorm:"column:author_prof_cnt"`
			AuthorSerCnt   int64 `gorm:"column:author_ser_cnt"`
			GamTotalXP     int64 `gorm:"column:gam_total_xp"`
		}
		h.db.Raw(`
			SELECT
				(SELECT COUNT(*) FROM soc_follows WHERE follower_id = ?) AS following_count,
				(SELECT COUNT(*) FROM soc_bookmarks WHERE user_id = ?) AS bookmarks_count,
				(SELECT COUNT(*) FROM trx_episode_unlocks WHERE user_id = ?) AS unlocked_count,
				(SELECT COUNT(*) FROM usr_role_profiles WHERE user_id = ? AND role = 'author') AS author_prof_cnt,
				(SELECT COUNT(*) FROM cnt_series WHERE author_id = ? AND deleted_at IS NULL) AS author_ser_cnt,
				COALESCE((SELECT total_xp FROM gam_user_xp WHERE user_id = ?), 0) AS gam_total_xp
		`, targetID, targetID, targetID, targetID, targetID, targetID).Scan(&stats)
		followingCount = stats.FollowingCount
		bookmarksCount = stats.BookmarksCount
		unlockedCount = stats.UnlockedCount
		authorProfCount = stats.AuthorProfCnt
		authorSeriesCnt = stats.AuthorSerCnt
		gamTotalXP = stats.GamTotalXP
	}()
	go func() {
		defer wg.Done()
		h.db.Table("gam_user_badges ub").
			Select("b.id, b.name, b.slug, b.description, b.icon_url, b.condition_type, b.condition_value, ub.is_pinned, ub.earned_at").
			Joins("JOIN gam_badges b ON b.id = ub.badge_id").
			Where("ub.user_id = ?", targetID).
			Order("ub.is_pinned DESC, ub.earned_at DESC, b.id ASC").
			Limit(12).
			Scan(&rawBadges)
	}()
	go func() {
		defer wg.Done()
		if !isSelf {
			return
		}
		h.db.Table("soc_follows f").
			Select("u.id, u.name, COALESCE(NULLIF(rp.pen_name, ''), NULLIF(rp.display_name, ''), u.pen_name) AS pen_name, rp.display_name, COALESCE(NULLIF(rp.avatar_url, ''), u.avatar_url) AS avatar_url, u.author_tier").
			Joins("JOIN usr_users u ON u.id = f.followed_id").
			Joins("LEFT JOIN usr_role_profiles rp ON rp.user_id = u.id AND rp.role = 'author'").
			Where("f.follower_id = ? AND u.deleted_at IS NULL AND u.role != 'admin' AND (u.role = 'author' OR rp.id IS NOT NULL)", targetID).
			Where(accountstate.ActiveSQL("u")).
			Order("f.created_at DESC, f.followed_id DESC").
			Limit(6).
			Scan(&rawFollowingAuth)
	}()
	wg.Wait()

	if targetErr != nil || target == nil || target.Role == "admin" || target.IsRestricted(time.Now()) {
		helper.NotFound(c, "user not found")
		return
	}

	displayName := target.Name
	if hasReaderProf && readerProf.DisplayName != nil && strings.TrimSpace(*readerProf.DisplayName) != "" {
		displayName = *readerProf.DisplayName
	}
	readerUsername := ""
	if hasReaderProf && readerProf.Username != nil && strings.TrimSpace(*readerProf.Username) != "" {
		readerUsername = strings.TrimSpace(*readerProf.Username)
	} else if target.Role == models.RoleReader && target.Username != nil && strings.TrimSpace(*target.Username) != "" {
		readerUsername = strings.TrimSpace(*target.Username)
	}

	var (
		readerBio    *string
		readerAvatar *string
		readerBanner *string
		readerSocial *string
	)
	if hasReaderProf {
		// Profil reader punya baris sendiri: jangan fallback ke usr_users karena
		// kolom usr_users menyimpan profil peran yang sedang aktif (bisa milik Author).
		readerBio = readerProf.Bio
		readerAvatar = readerProf.AvatarURL
		readerBanner = readerProf.BannerURL
		readerSocial = readerProf.SocialLinks
	} else if target.Role == models.RoleReader {
		readerBio = target.Bio
		readerAvatar = target.AvatarURL
		readerBanner = target.BannerURL
		readerSocial = target.SocialLinks
	}

	hasAuthorProfile := target.Role == models.RoleAuthor ||
		authorProfCount > 0 ||
		authorSeriesCnt > 0 ||
		(target.PenName != nil && strings.TrimSpace(*target.PenName) != "")

	locale := helper.RequestLocale(c)
	badges := make([]gin.H, 0, len(rawBadges))
	for _, b := range rawBadges {
		name := b.Name
		desc := b.Description
		if locale != "" {
			name = l10n.TranslateMessage(locale, name)
			if desc != nil && *desc != "" {
				tr := l10n.TranslateMessage(locale, *desc)
				desc = &tr
			}
		}
		meta := services.ResolveBadgeMeta(b.Slug, b.ConditionType, b.ConditionValue)
		badges = append(badges, gin.H{
			"id":              b.ID,
			"name":            name,
			"slug":            b.Slug,
			"description":     desc,
			"icon_url":        b.IconURL,
			"condition_type":  b.ConditionType,
			"condition_value": b.ConditionValue,
			"category":        meta.Category,
			"tier":            meta.Tier,
			"tier_order":      meta.TierOrder,
			"is_seasonal":     meta.IsSeasonal,
			"is_pinned":       b.IsPinned,
			"earned_at":       b.EarnedAt,
		})
	}

	followingAuthors := make([]gin.H, 0, len(rawFollowingAuth))
	authorSeriesCounts := make(map[uint64]int64, len(rawFollowingAuth))
	if h.db != nil && len(rawFollowingAuth) > 0 {
		authorIDs := make([]uint64, 0, len(rawFollowingAuth))
		for _, a := range rawFollowingAuth {
			authorIDs = append(authorIDs, a.ID)
		}
		var rows []struct {
			AuthorID uint64 `gorm:"column:author_id"`
			Total    int64  `gorm:"column:total"`
		}
		if err := h.db.Table("cnt_series").
			Select("author_id, COUNT(*) AS total").
			Where("author_id IN ? AND status != ? AND deleted_at IS NULL", authorIDs, "draft").
			Group("author_id").
			Scan(&rows).Error; err == nil {
			for _, r := range rows {
				authorSeriesCounts[r.AuthorID] = r.Total
			}
		}
	}

	for _, a := range rawFollowingAuth {
		authorLabel := a.Name
		if a.PenName != nil && strings.TrimSpace(*a.PenName) != "" {
			authorLabel = *a.PenName
		} else if a.DisplayName != nil && strings.TrimSpace(*a.DisplayName) != "" {
			authorLabel = *a.DisplayName
		}
		followingAuthors = append(followingAuthors, gin.H{
			"id":           a.ID,
			"name":         a.Name,
			"pen_name":     authorLabel,
			"avatar_url":   a.AvatarURL,
			"author_tier":  a.AuthorTier,
			"series_count": authorSeriesCounts[a.ID],
		})
	}

	effectiveXP := target.ExpPoints
	if int(gamTotalXP) > effectiveXP {
		effectiveXP = int(gamTotalXP)
	}
	calcLevel, xpInLevel, xpNeeded := services.LevelProgress(effectiveXP)
	if calcLevel < target.Level {
		calcLevel = target.Level
	}
	canCustomizeReaderBanner := services.CanCustomizeReaderBanner(calcLevel)

	profile := gin.H{
		"id":                        target.ID,
		"name":                      displayName,
		"username":                  readerUsername,
		"pen_name":                  nil,
		"avatar_url":                readerProfileMediaURL(readerAvatar),
		"banner_url":                readerProfileMediaURL(readerBanner),
		"bio":                       readerBio,
		"social_links":              readerSocial,
		"level":                     calcLevel,
		"exp_points":                effectiveXP,
		"xp":                        effectiveXP,
		"lifetime_xp":               effectiveXP,
		"xp_in_level":               xpInLevel,
		"xp_needed":                 xpNeeded,
		"next_level_xp":             xpNeeded,
		"role":                      target.Role,
		"nameplate_id":              target.NameplateID,
		"author_tier":               target.AuthorTier,
		"is_author_pro":             target.IsAuthorPro(),
		"has_author_profile":        hasAuthorProfile,
		"can_customize_banner":      canCustomizeReaderBanner,
		"reader_banner_min_level":   services.ReaderBannerMinLevel,
		"banner_unlock_requirement": "reader_level_5",
		// Reader tidak memiliki fitur pengikut / tidak dapat di-follow.
		"followers_count": int64(0),
		"following_count": followingCount,
		"badges":          badges,
		"is_following":    false,
		"is_self":         isSelf,
		"joined_at":       target.CreatedAt,
	}
	if isSelf {
		profile["author_pro_until"] = target.AuthorProUntil
		profile["bookmarks_count"] = bookmarksCount
		profile["unlocked_count"] = unlockedCount
		profile["following_authors"] = followingAuthors
	}
	helper.OK(c, "Reader profile fetched", profile)
}

func readerProfileMediaURL(value *string) *string {
	if value == nil || config.App == nil || config.App.R2PublicURL == "" {
		return value
	}
	parsed, err := url.Parse(*value)
	if err != nil || parsed.Scheme != "https" || !strings.HasSuffix(parsed.Hostname(), ".r2.dev") ||
		(!strings.HasPrefix(parsed.Path, "/avatars/") && !strings.HasPrefix(parsed.Path, "/banners/")) {
		return value
	}
	resolved := strings.TrimRight(config.App.R2PublicURL, "/") + parsed.EscapedPath()
	return &resolved
}

func buildContinueReadingItem(entry models.ReadingHistory) gin.H {
	item := gin.H{
		"series_id":           entry.Episode.SeriesID,
		"series_slug":         entry.Episode.Series.Slug,
		"title":               entry.Episode.Series.Title,
		"cover_url":           entry.Episode.Series.CoverURL,
		"au_type":             entry.Episode.Series.AuType,
		"last_episode_id":     entry.EpisodeID,
		"episode_number":      entry.Episode.EpisodeNumber,
		"last_episode":        fmt.Sprintf("Episode %.0f", entry.Episode.EpisodeNumber),
		"last_episode_title":  entry.Episode.Title,
		"progress_percentage": entry.ProgressPercentage,
		"last_read_at":        entry.LastReadAt,
	}
	return item
}
