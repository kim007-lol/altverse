package repositories

import (
	"context"
	"errors"
	"strconv"
	"strings"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/accountstate"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// ClassicPanelContext bundles a resolved classic_panel with its parent episode
// and series authorization metadata so reader endpoints can enforce access
// control in one query.
type ClassicPanelContext struct {
	Panel         models.ClassicPanel `json:"panel"`
	SeriesID      uint64              `json:"series_id"`
	SeriesSlug    string              `json:"series_slug"`
	SeriesTitle   string              `json:"series_title"`
	SeriesStatus  string              `json:"series_status"`
	AuType        string              `json:"au_type"`
	AuthorID      uint64              `json:"author_id"`
	EpisodeStatus string              `json:"episode_status"`
	PriceCoins    int                 `json:"coin_price"`
	RenderedPath  string              `json:"rendered_path"`
}

// ClassicPanelCommentRow pairs a panel comment with its loaded Author user record.
type ClassicPanelCommentRow struct {
	models.ClassicPanelComment
	Author models.User
}

// ClassicBookmarkedPanelRow represents one saved panel entry in a reader's vault.
type ClassicBookmarkedPanelRow struct {
	PanelID       uint64    `json:"panel_id"`
	PanelUID      string    `json:"panel_uid"`
	EpisodeID     uint64    `json:"episode_id"`
	EpisodeTitle  string    `json:"episode_title"`
	EpisodeNumber float64   `json:"episode_number"`
	SeriesID      uint64    `json:"series_id"`
	SeriesTitle   string    `json:"series_title"`
	SeriesSlug    string    `json:"series_slug"`
	RenderedPath  string    `json:"rendered_path"`
	CreatedAt     time.Time `json:"created_at"`
	PriceCoins    int       `json:"-"`
	AuthorID      uint64    `json:"-"`
}

// ClassicMasterlistEpisodeRow summarizes a single part in the Series Masterlist.
type ClassicMasterlistEpisodeRow struct {
	EpisodeID     uint64     `json:"episode_id"`
	EpisodeNumber float64    `json:"episode_number"`
	Title         string     `json:"title"`
	Status        string     `json:"status"`
	PriceCoins    int        `json:"coin_price"`
	Unlocked      *bool      `json:"unlocked,omitempty"`
	PublishedAt   *time.Time `json:"published_at,omitempty"`
	SlideCount    int        `json:"slide_count"`
	FirstPagePath string     `json:"teaser_image"`
	FirstPanelUID string     `json:"first_panel_uid,omitempty"`
}

// ClassicMasterlistCastRow describes a public cast card shown in the Masterlist.
type ClassicMasterlistCastRow struct {
	ID         uint64 `json:"id"`
	Name       string `json:"name"`
	Handle     string `json:"handle"`
	AvatarPath string `json:"avatar_path"`
	Badge      string `json:"badge,omitempty"`
	Bio        string `json:"bio,omitempty"`
	SortOrder  int    `json:"sort_order"`
}

type ClassicReaderRepository interface {
	ResolvePanelByUIDOrID(ctx context.Context, key string) (*ClassicPanelContext, error)
	AddPanelBookmark(ctx context.Context, userID, panelID uint64) error
	RemovePanelBookmark(ctx context.Context, userID, panelID uint64) error
	IsPanelBookmarked(ctx context.Context, userID, panelID uint64) (bool, error)
	ListPanelBookmarks(ctx context.Context, userID uint64, seriesID *uint64, limit int, offset int) ([]ClassicBookmarkedPanelRow, error)
	ListPanelComments(ctx context.Context, panelID uint64, cursor uint64, limit int) ([]ClassicPanelCommentRow, int64, error)
	FindPanelCommentByID(ctx context.Context, commentID uint64) (*ClassicPanelCommentRow, *ClassicPanelContext, error)
	CreatePanelComment(ctx context.Context, comment *models.ClassicPanelComment) error
	SoftDeletePanelComment(ctx context.Context, commentID uint64) error
	ResolveSeriesBasic(ctx context.Context, key string) (*models.Series, error)
	LoadSeriesMasterlist(ctx context.Context, seriesID uint64, includeDrafts bool) ([]ClassicMasterlistEpisodeRow, []ClassicMasterlistCastRow, error)
}

type classicReaderRepository struct {
	db *gorm.DB
}

func NewClassicReaderRepository(db *gorm.DB) ClassicReaderRepository {
	return &classicReaderRepository{db: db}
}

func (r *classicReaderRepository) ResolvePanelByUIDOrID(ctx context.Context, key string) (*ClassicPanelContext, error) {
	if r.db == nil || strings.TrimSpace(key) == "" {
		return nil, nil
	}

	type joinedRow struct {
		ID            uint64
		PanelUID      string
		EpisodeID     uint64
		Position      int
		Mode          string
		Skin          string
		RenderR2Key   *string
		RenderWidth   int
		RenderHeight  int
		RenderStatus  string
		PageID        *uint64
		SeriesID      uint64
		SeriesSlug    string
		SeriesTitle   string
		SeriesStatus  string
		AuType        string
		AuthorID      uint64
		EpisodeStatus string
		PriceCoins    int
		PageImageURL  string
	}

	var row joinedRow
	q := r.db.WithContext(ctx).Table("classic_panels AS cp").
		Select(`cp.id, cp.panel_uid, cp.episode_id, cp.position, cp.mode, cp.skin,
			cp.render_r2_key, cp.render_width, cp.render_height, cp.render_status, cp.page_id,
			e.series_id, s.slug AS series_slug, s.title AS series_title, s.status AS series_status,
			s.au_type, s.author_id, e.status AS episode_status, e.price_coins,
			COALESCE(pg.image_url, cp.render_r2_key, '') AS page_image_url`).
		Joins("JOIN cnt_episodes AS e ON e.id = cp.episode_id AND e.deleted_at IS NULL").
		Joins("JOIN cnt_series AS s ON s.id = e.series_id AND s.deleted_at IS NULL").
		Where(accountstate.SeriesAuthorSQL("s")).
		Joins("LEFT JOIN cnt_pages AS pg ON pg.id = cp.page_id")

	if numID, err := strconv.ParseUint(key, 10, 64); err == nil && numID > 0 {
		q = q.Where("cp.id = ? OR cp.panel_uid = ?", numID, key)
	} else {
		q = q.Where("cp.panel_uid = ?", key)
	}

	if err := q.Limit(1).Scan(&row).Error; err != nil {
		return nil, err
	}
	if row.ID == 0 {
		return nil, nil
	}

	return &ClassicPanelContext{
		Panel: models.ClassicPanel{
			ID:           row.ID,
			PanelUID:     row.PanelUID,
			EpisodeID:    row.EpisodeID,
			Position:     row.Position,
			Mode:         row.Mode,
			Skin:         row.Skin,
			RenderR2Key:  row.RenderR2Key,
			RenderWidth:  row.RenderWidth,
			RenderHeight: row.RenderHeight,
			RenderStatus: row.RenderStatus,
			PageID:       row.PageID,
		},
		SeriesID:      row.SeriesID,
		SeriesSlug:    row.SeriesSlug,
		SeriesTitle:   row.SeriesTitle,
		SeriesStatus:  row.SeriesStatus,
		AuType:        row.AuType,
		AuthorID:      row.AuthorID,
		EpisodeStatus: row.EpisodeStatus,
		PriceCoins:    row.PriceCoins,
		RenderedPath:  row.PageImageURL,
	}, nil
}

func (r *classicReaderRepository) AddPanelBookmark(ctx context.Context, userID, panelID uint64) error {
	bm := models.ClassicPanelBookmark{UserID: userID, PanelID: panelID}
	return r.db.WithContext(ctx).
		Clauses(clause.OnConflict{DoNothing: true}).
		Create(&bm).Error
}

func (r *classicReaderRepository) RemovePanelBookmark(ctx context.Context, userID, panelID uint64) error {
	return r.db.WithContext(ctx).
		Where("user_id = ? AND panel_id = ?", userID, panelID).
		Delete(&models.ClassicPanelBookmark{}).Error
}

func (r *classicReaderRepository) IsPanelBookmarked(ctx context.Context, userID, panelID uint64) (bool, error) {
	if userID == 0 || panelID == 0 {
		return false, nil
	}
	var count int64
	if err := r.db.WithContext(ctx).Model(&models.ClassicPanelBookmark{}).
		Where("user_id = ? AND panel_id = ?", userID, panelID).
		Count(&count).Error; err != nil {
		return false, err
	}
	return count > 0, nil
}

func (r *classicReaderRepository) ListPanelBookmarks(
	ctx context.Context,
	userID uint64,
	seriesID *uint64,
	limit int,
	offset int,
) ([]ClassicBookmarkedPanelRow, error) {
	if limit <= 0 || limit > 50 {
		limit = 20
	}
	if offset < 0 {
		offset = 0
	}

	var rows []ClassicBookmarkedPanelRow
	q := r.db.WithContext(ctx).Table("classic_panel_bookmarks AS b").
		Select(`cp.id AS panel_id, cp.panel_uid, cp.episode_id,
			e.title AS episode_title, e.episode_number,
			s.id AS series_id, s.title AS series_title, s.slug AS series_slug,
			COALESCE(pg.image_url, cp.render_r2_key, '') AS rendered_path,
			b.created_at,
			e.price_coins, s.author_id`).
		Joins("JOIN classic_panels AS cp ON cp.id = b.panel_id").
		Joins("JOIN cnt_episodes AS e ON e.id = cp.episode_id AND e.deleted_at IS NULL AND e.status = 'published'").
		Joins("JOIN cnt_series AS s ON s.id = e.series_id AND s.deleted_at IS NULL AND s.status != 'draft'").
		Where(accountstate.SeriesAuthorSQL("s")).
		Joins("LEFT JOIN cnt_pages AS pg ON pg.id = cp.page_id").
		Where("b.user_id = ? AND (e.price_coins <= 0 OR s.author_id = ? OR EXISTS (SELECT 1 FROM trx_episode_unlocks u WHERE u.episode_id = e.id AND u.user_id = ?))", userID, userID, userID)

	if seriesID != nil && *seriesID > 0 {
		q = q.Where("s.id = ?", *seriesID)
	}

	if err := q.Order("b.created_at DESC, cp.id DESC").Limit(limit).Offset(offset).Scan(&rows).Error; err != nil {
		return nil, err
	}
	return rows, nil
}

func (r *classicReaderRepository) ListPanelComments(
	ctx context.Context,
	panelID uint64,
	cursor uint64,
	limit int,
) ([]ClassicPanelCommentRow, int64, error) {
	if limit <= 0 || limit > 50 {
		limit = 20
	}

	var total int64
	if err := r.db.WithContext(ctx).Model(&models.ClassicPanelComment{}).
		Where("panel_id = ? AND deleted_at IS NULL", panelID).
		Count(&total).Error; err != nil {
		return nil, 0, err
	}

	var comments []models.ClassicPanelComment
	q := r.db.WithContext(ctx).
		Where("panel_id = ? AND deleted_at IS NULL", panelID)
	if cursor > 0 {
		q = q.Where("id < ?", cursor)
	}
	if err := q.Order("id DESC").Limit(limit).Find(&comments).Error; err != nil {
		return nil, 0, err
	}
	if len(comments) == 0 {
		return []ClassicPanelCommentRow{}, total, nil
	}

	userIDs := make([]uint64, 0, len(comments))
	seen := make(map[uint64]struct{}, len(comments))
	for _, c := range comments {
		if _, ok := seen[c.UserID]; !ok {
			seen[c.UserID] = struct{}{}
			userIDs = append(userIDs, c.UserID)
		}
	}

	var users []models.User
	if err := r.db.WithContext(ctx).
		Select("id, name, username, pen_name, avatar_url, bio, level, exp_points, role, nameplate_id, author_pro_until").
		Where("id IN ?", userIDs).
		Find(&users).Error; err != nil {
		return nil, 0, err
	}
	byID := make(map[uint64]models.User, len(users))
	for _, u := range users {
		byID[u.ID] = u
	}

	rows := make([]ClassicPanelCommentRow, 0, len(comments))
	for _, c := range comments {
		rows = append(rows, ClassicPanelCommentRow{
			ClassicPanelComment: c,
			Author:              byID[c.UserID],
		})
	}
	return rows, total, nil
}

func (r *classicReaderRepository) FindPanelCommentByID(
	ctx context.Context,
	commentID uint64,
) (*ClassicPanelCommentRow, *ClassicPanelContext, error) {
	var c models.ClassicPanelComment
	if err := r.db.WithContext(ctx).
		Where("id = ? AND deleted_at IS NULL", commentID).
		First(&c).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return nil, nil, nil
		}
		return nil, nil, err
	}

	panelCtx, err := r.ResolvePanelByUIDOrID(ctx, strconv.FormatUint(c.PanelID, 10))
	if err != nil {
		return nil, nil, err
	}
	var author models.User
	_ = r.db.WithContext(ctx).
		Select("id, name, username, pen_name, avatar_url, bio, level, exp_points, role, nameplate_id, author_pro_until").
		Where("id = ?", c.UserID).
		First(&author).Error

	return &ClassicPanelCommentRow{ClassicPanelComment: c, Author: author}, panelCtx, nil
}

func (r *classicReaderRepository) CreatePanelComment(ctx context.Context, comment *models.ClassicPanelComment) error {
	return r.db.WithContext(ctx).Create(comment).Error
}

func (r *classicReaderRepository) SoftDeletePanelComment(ctx context.Context, commentID uint64) error {
	now := time.Now()
	return r.db.WithContext(ctx).
		Model(&models.ClassicPanelComment{}).
		Where("id = ? AND deleted_at IS NULL", commentID).
		Update("deleted_at", now).Error
}

func (r *classicReaderRepository) ResolveSeriesBasic(ctx context.Context, key string) (*models.Series, error) {
	key = strings.TrimSpace(key)
	if r.db == nil || key == "" {
		return nil, nil
	}
	var s models.Series
	var err error
	if id, pErr := strconv.ParseUint(key, 10, 64); pErr == nil && id > 0 {
		err = r.db.WithContext(ctx).Where("id = ? AND deleted_at IS NULL", id).Where(accountstate.SeriesAuthorSQL("cnt_series")).First(&s).Error
	} else {
		err = r.db.WithContext(ctx).Where("slug = ? AND deleted_at IS NULL", key).Where(accountstate.SeriesAuthorSQL("cnt_series")).First(&s).Error
	}
	if err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return nil, nil
		}
		return nil, err
	}
	return &s, nil
}

func (r *classicReaderRepository) LoadSeriesMasterlist(
	ctx context.Context,
	seriesID uint64,
	includeDrafts bool,
) ([]ClassicMasterlistEpisodeRow, []ClassicMasterlistCastRow, error) {
	statusFilter := "AND e.status = 'published' AND (e.modern_source_type <> 'external_link' OR e.external_review_status = 'approved')"
	if includeDrafts {
		statusFilter = ""
	}

	var parts []ClassicMasterlistEpisodeRow
	partsSQL := `SELECT
		e.id AS episode_id,
		e.episode_number,
		e.title,
		e.status,
		e.price_coins,
		e.published_at,
		COALESCE(stats.slide_count, 0) AS slide_count,
		COALESCE(fp.image_url, '') AS first_page_path,
		COALESCE(fp.panel_uid, '') AS first_panel_uid
	FROM cnt_episodes e
	LEFT JOIN (
		SELECT episode_id, COUNT(*) AS slide_count
		FROM cnt_pages
		GROUP BY episode_id
	) stats ON stats.episode_id = e.id
	LEFT JOIN LATERAL (
		SELECT image_url, panel_uid
		FROM cnt_pages p
		WHERE p.episode_id = e.id
		ORDER BY p.page_number ASC, p.id ASC
		LIMIT 1
	) fp ON TRUE
	WHERE e.series_id = ? AND e.deleted_at IS NULL ` + statusFilter + `
	ORDER BY e.episode_number ASC, e.id ASC`

	if err := r.db.WithContext(ctx).Raw(partsSQL, seriesID).Scan(&parts).Error; err != nil {
		return nil, nil, err
	}

	var cast []ClassicMasterlistCastRow
	castSQL := `SELECT
		id,
		display_name AS name,
		COALESCE(handle, '') AS handle,
		COALESCE(avatar_r2_key, '') AS avatar_path,
		COALESCE(role_tag, '') AS badge,
		COALESCE(full_name, '') AS bio,
		sort_order
	FROM classic_characters
	WHERE series_id = ?
	ORDER BY sort_order ASC, id ASC`

	if err := r.db.WithContext(ctx).Raw(castSQL, seriesID).Scan(&cast).Error; err != nil {
		return nil, nil, err
	}

	return parts, cast, nil
}
