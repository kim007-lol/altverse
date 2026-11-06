package reader

import (
	"context"
	"encoding/json"
	"fmt"
	"strconv"
	"strings"
	"sync"
	"time"

	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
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
	ID         uint64  `json:"id"`
	PenName    *string `json:"pen_name"`
	AvatarURL  *string `json:"avatar_url"`
	AuthorTier string  `json:"author_tier"`
}

// publicSeriesView menyusun payload seri untuk pembaca. Field seri tetap utuh,
// tetapi objek author hanya diisi kolom publik — tanpa ini Preload("Author")
// ikut mengirim email dan saldo coin author ke siapa pun yang membuka seri.
func publicSeriesView(s models.Series) models.Series {
	s.Author = models.User{
		ID:         s.Author.ID,
		Name:       s.Author.Name,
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

	status := c.Query("status")
	switch status {
	case "ongoing", "completed", "hiatus":
	default:
		status = repositories.SeriesVisibleStatus
	}

	series, total, err := h.seriesSvc.List(repositories.SeriesFilter{
		Status:  status,
		Type:    c.Query("type"),
		AuType:  c.Query("au_type"),
		Search:  c.Query("search"),
		GenreID: genreID,
		Page:    page,
		PerPage: perPage,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Paginated(c, "Series fetched", publicSeriesList(series), page, perPage, total)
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

	helper.OK(c, "Series fetched", publicSeriesView(*series))
}

func (h *DiscoverController) ListEpisodes(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	series, err := h.seriesSvc.GetByID(seriesID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	if series == nil || (series.Status == "draft" && series.AuthorID != uint64(middleware.GetUserID(c)) && middleware.GetUserRole(c) != "admin") {
		helper.NotFound(c, "Series tidak ditemukan.")
		return
	}
	page, perPage := controllers.PaginationParams(c)
	episodes, total, err := h.episodeSvc.ListBySeries(seriesID, true, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Paginated(c, "Episodes fetched", episodes, page, perPage, total)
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
		series        []models.Series
		rawSupporters []struct {
			UserID     uint64  `gorm:"column:user_id"`
			Name       string  `gorm:"column:name"`
			PenName    *string `gorm:"column:pen_name"`
			AvatarURL  *string `gorm:"column:avatar_url"`
			CoinsSpent int     `gorm:"column:coins_spent"`
		}
		followerCount, seriesCount, totalViews int64
		isFollowing                            bool
	)

	var wg sync.WaitGroup
	wg.Add(4)
	go func() {
		defer wg.Done()
		author, authorErr = h.userRepo.FindByID(authorID)
	}()
	go func() {
		defer wg.Done()
		s, _, _ := h.seriesSvc.List(repositories.SeriesFilter{
			AuthorID: &authorID, Status: repositories.SeriesVisibleStatus, OrderBy: "updated", Page: 1, PerPage: 20,
		})
		series = publicSeriesList(s)
	}()
	go func() {
		defer wg.Done()
		h.db.Table("gam_season_supporters ss").
			Select("ss.user_id, u.name, u.pen_name, u.avatar_url, SUM(ss.coins_spent) AS coins_spent").
			Joins("JOIN usr_users u ON u.id = ss.user_id").
			Where("ss.author_id = ? AND u.deleted_at IS NULL", authorID).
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
	wg.Wait()

	if authorErr != nil || author == nil {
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

	canCustomizeBanner := author.AuthorTier != "bronze"
	helper.OK(c, "Author profile fetched", gin.H{
		"author": gin.H{
			"id":                   author.ID,
			"name":                 author.Name,
			"username":             author.Name,
			"pen_name":             author.PenName,
			"bio":                  author.Bio,
			"author_bio":           author.Bio,
			"avatar_url":           author.AvatarURL,
			"author_avatar_url":    author.AvatarURL,
			"author_tier":          author.AuthorTier,
			"author_banner_url":    nil,
			"social_links":         author.SocialLinks,
			"author_social_links":  author.SocialLinks,
			"followers_count":      followerCount,
			"series_count":         seriesCount,
			"total_views":          totalViews,
			"is_verified":          false,
			"can_tip":              true,
			"can_customize_banner": canCustomizeBanner,
		},
		"series":         series,
		"top_supporters": supporters,
		"is_following":   isFollowing,
		"is_self":        isSelf,
	})
}

func (h *DiscoverController) Search(c *gin.Context) {
	q := c.Query("q")
	genre := c.Query("genre")
	sort := c.Query("sort")
	page, perPage := controllers.PaginationParams(c)

	if strings.TrimSpace(q) != "" {
		h.recordSearchHistory(uint64(middleware.GetUserID(c)), q)
	}

	orderBy := map[string]string{
		"trending": "views",
		"popular":  "views",
		"new":      "newest",
		"liked":    "likes",
	}[sort]

	var genreID *uint64
	if genre != "" && genre != "all" && genre != "All" {
		var g models.Genre
		if err := h.db.Where("name ILIKE ? OR slug ILIKE ?", genre, genre).First(&g).Error; err == nil {
			genreID = &g.ID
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
	series = publicSeriesList(series)

	type userCard struct {
		ID        uint64  `json:"id"`
		Name      string  `json:"name"`
		PenName   *string `json:"pen_name"`
		AvatarURL *string `json:"avatar_url"`
		Role      string  `json:"role"`
	}
	users := make([]userCard, 0)
	if q != "" {
		var rawUsers []models.User
		h.db.Where("(name ILIKE ? OR pen_name ILIKE ?) AND deleted_at IS NULL", "%"+q+"%", "%"+q+"%").
			Limit(10).Find(&rawUsers)
		for _, u := range rawUsers {
			users = append(users, userCard{u.ID, u.Name, u.PenName, u.AvatarURL, u.Role})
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
			list, _, _ := h.seriesSvc.List(repositories.SeriesFilter{Status: repositories.SeriesVisibleStatus, OrderBy: "views", Page: 1, PerPage: 10})
			list = publicSeriesList(list)
			sections.Trending = list
			if len(list) > 5 {
				sections.Featured = list[:5]
			} else {
				sections.Featured = list
			}
		}()
		go func() {
			defer wg.Done()
			list, _, _ := h.seriesSvc.List(repositories.SeriesFilter{Status: repositories.SeriesVisibleStatus, OrderBy: "likes", Page: 1, PerPage: 10})
			sections.Recommended = publicSeriesList(list)
		}()
		go func() {
			defer wg.Done()
			list, _, _ := h.seriesSvc.List(repositories.SeriesFilter{Status: repositories.SeriesVisibleStatus, OrderBy: "newest", Page: 1, PerPage: 10})
			sections.NewReleases = publicSeriesList(list)
		}()
		go func() {
			defer wg.Done()
			list, _, _ := h.seriesSvc.List(repositories.SeriesFilter{Status: repositories.SeriesVisibleStatus, OrderBy: "updated", Page: 1, PerPage: 10})
			sections.Latest = publicSeriesList(list)
		}()
		go func() {
			defer wg.Done()
			popularAuthors, _ := h.userRepo.FindPopularAuthors(5)
			cards := make([]authorCard, 0, len(popularAuthors))
			for _, a := range popularAuthors {
				cards = append(cards, authorCard{
					ID: a.ID, PenName: a.PenName, AvatarURL: a.AvatarURL, AuthorTier: a.AuthorTier,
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
	sections := h.loadFYPSections(c.Request.Context())

	continueItems := []gin.H{}
	if userID > 0 {
		histories, _, _ := h.trackingSvc.GetReadingHistory(userID, 1, 5)
		for _, entry := range histories {
			if entry.Episode.SeriesID == 0 {
				continue
			}
			continueItems = append(continueItems, gin.H{
				"series_id":      entry.Episode.SeriesID,
				"title":          entry.Episode.Series.Title,
				"cover_url":      entry.Episode.Series.CoverURL,
				"episode_number": entry.Episode.EpisodeNumber,
				"last_episode":   fmt.Sprintf("Episode %.0f", entry.Episode.EpisodeNumber),
			})
		}
	}

	helper.OK(c, "FYP fetched", gin.H{
		"featured":         sections.Featured,
		"trending":         sections.Trending,
		"recommended":      sections.Recommended,
		"new_releases":     sections.NewReleases,
		"latest":           sections.Latest,
		"popular_authors":  sections.PopularAuthors,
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
		Where("title ILIKE ? AND status <> 'draft' AND deleted_at IS NULL", "%"+q+"%").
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

func (h *DiscoverController) GetPublicReaderProfile(c *gin.Context) {
	targetID, err := strconv.ParseUint(c.Param("userId"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid user id", nil)
		return
	}
	viewerID := uint64(middleware.GetUserID(c))
	isSelf := viewerID == targetID

	var (
		target         *models.User
		targetErr      error
		followerCount  int64
		followingCount int64
		isFollowing    bool
		wg             sync.WaitGroup
	)
	wg.Add(2)
	go func() {
		defer wg.Done()
		target, targetErr = h.userRepo.FindByID(targetID)
	}()
	go func() {
		defer wg.Done()
		var stats struct {
			FollowerCount  int64 `gorm:"column:follower_count"`
			FollowingCount int64 `gorm:"column:following_count"`
			IsFollowing    bool  `gorm:"column:is_following"`
		}
		h.db.Raw(`
			SELECT
				(SELECT COUNT(*) FROM soc_follows WHERE followed_id = ?) AS follower_count,
				(SELECT COUNT(*) FROM soc_follows WHERE follower_id = ?) AS following_count,
				EXISTS(SELECT 1 FROM soc_follows WHERE follower_id = ? AND followed_id = ? AND ? > 0 AND ? <> ?) AS is_following
		`, targetID, targetID, viewerID, targetID, viewerID, viewerID, targetID).Scan(&stats)
		followerCount = stats.FollowerCount
		followingCount = stats.FollowingCount
		isFollowing = stats.IsFollowing
	}()
	wg.Wait()

	if targetErr != nil || target == nil {
		helper.NotFound(c, "user not found")
		return
	}

	helper.OK(c, "Reader profile fetched", gin.H{
		"id":              target.ID,
		"name":            target.Name,
		"pen_name":        target.PenName,
		"avatar_url":      target.AvatarURL,
		"bio":             target.Bio,
		"level":           target.Level,
		"exp_points":      target.ExpPoints,
		"role":            target.Role,
		"followers_count": followerCount,
		"following_count": followingCount,
		"is_following":    isFollowing,
		"is_self":         isSelf,
	})
}
