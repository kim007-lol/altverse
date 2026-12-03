package services

import (
	"context"
	"encoding/json"
	"fmt"
	"html"
	"regexp"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"aureader/backend/dto"
	"aureader/backend/errorhandler"
	"aureader/backend/models"
	pkgcache "aureader/backend/pkg/cache"
	"aureader/backend/pkg/moderation"
	"aureader/backend/repositories"
)

const (
	masterlistCacheBytes = 4 << 20 // 4 MiB RAM LRU for hot series masterlists
	masterlistCacheTTL   = 60 * time.Second
	maxPanelCommentRunes = 1000
	maxPanelKeyRunes     = 64
)

var (
	scriptStyleTagRe = regexp.MustCompile(`(?is)<\s*(script|style)[^>]*>.*?<\s*/\s*(script|style)\s*>`)
	anyHTMLTagRe     = regexp.MustCompile(`(?s)<[^>]*>`)
	multiSpaceRe     = regexp.MustCompile(`[ \t]{2,}`)
	multiNewlineRe   = regexp.MustCompile(`\n{3,}`)
)

// EpisodeUnlockChecker is the minimal access contract needed by ClassicReaderService.
type EpisodeUnlockChecker interface {
	IsUnlocked(userID, episodeID uint64) (bool, error)
}

type unlockServiceCheckerAdapter struct {
	svc UnlockService
}

// NewUnlockServiceChecker adapts UnlockService to EpisodeUnlockChecker.
func NewUnlockServiceChecker(svc UnlockService) EpisodeUnlockChecker {
	return &unlockServiceCheckerAdapter{svc: svc}
}

func (a *unlockServiceCheckerAdapter) IsUnlocked(userID, episodeID uint64) (bool, error) {
	if a.svc == nil {
		return false, nil
	}
	info, err := a.svc.GetAccess(userID, episodeID)
	if err != nil {
		return false, err
	}
	return info.HasAccess(), nil
}

// ClassicPanelCommentDTO is the safe external payload returned for panel comments.
type ClassicPanelCommentDTO struct {
	ID        uint64         `json:"id"`
	PanelID   uint64         `json:"panel_id"`
	PanelUID  string         `json:"panel_uid,omitempty"`
	ParentID  *uint64        `json:"parent_id,omitempty"`
	Body      string         `json:"body"`
	CreatedAt time.Time      `json:"created_at"`
	Author    dto.PublicUser `json:"author"`
}

// ClassicMasterlistDTO holds parts & cast cards for a classic AU series.
type ClassicMasterlistDTO struct {
	SeriesID uint64                                     `json:"series_id"`
	Title    string                                     `json:"title"`
	Slug     string                                     `json:"slug"`
	AuType   string                                     `json:"au_type"`
	Parts    []repositories.ClassicMasterlistEpisodeRow `json:"parts"`
	Cast     []repositories.ClassicMasterlistCastRow    `json:"cast"`
}

type cachedMasterlistEntry struct {
	ExpiresAt time.Time            `json:"expires_at"`
	Payload   ClassicMasterlistDTO `json:"payload"`
}

type ClassicReaderService struct {
	repo            repositories.ClassicReaderRepository
	unlock          EpisodeUnlockChecker
	masterlistCache *pkgcache.StringLRU
}

func NewClassicReaderService(repo repositories.ClassicReaderRepository, unlock EpisodeUnlockChecker) *ClassicReaderService {
	return &ClassicReaderService{
		repo:            repo,
		unlock:          unlock,
		masterlistCache: pkgcache.NewStringLRU(masterlistCacheBytes),
	}
}

func (s *ClassicReaderService) InvalidateSeriesMasterlist(seriesID uint64) {
	if s == nil || s.masterlistCache == nil || seriesID == 0 {
		return
	}
	s.masterlistCache.Delete(fmt.Sprintf("ml:%d:0", seriesID))
	s.masterlistCache.Delete(fmt.Sprintf("ml:%d:1", seriesID))
}

// SanitizePanelCommentText removes scripts/HTML/control runes cleanly without double-escaping quotes.
func SanitizePanelCommentText(raw string) string {
	clean := scriptStyleTagRe.ReplaceAllString(raw, " ")
	clean = anyHTMLTagRe.ReplaceAllString(clean, "")
	clean = html.UnescapeString(clean)
	// Strip any tags introduced after unescape.
	clean = scriptStyleTagRe.ReplaceAllString(clean, " ")
	clean = anyHTMLTagRe.ReplaceAllString(clean, "")

	var b strings.Builder
	b.Grow(len(clean))
	for _, r := range clean {
		if r == '\n' {
			b.WriteRune('\n')
			continue
		}
		if r == '\r' || r == '\t' || unicode.IsControl(r) {
			if r == '\t' {
				b.WriteRune(' ')
			}
			continue
		}
		b.WriteRune(r)
	}
	out := multiSpaceRe.ReplaceAllString(b.String(), " ")
	out = multiNewlineRe.ReplaceAllString(out, "\n\n")
	return strings.TrimSpace(out)
}

func isValidPanelKey(key string) bool {
	if key == "" || utf8.RuneCountInString(key) > maxPanelKeyRunes {
		return false
	}
	for _, r := range key {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '-' || r == '_' {
			continue
		}
		return false
	}
	return true
}

func (s *ClassicReaderService) resolveAccessiblePanel(
	ctx context.Context,
	panelKey string,
	userID uint64,
	role string,
) (*repositories.ClassicPanelContext, error) {
	key := strings.TrimSpace(panelKey)
	if !isValidPanelKey(key) {
		return nil, errorhandler.NewNotFound("Panel tidak ditemukan.")
	}
	panelCtx, err := s.repo.ResolvePanelByUIDOrID(ctx, key)
	if err != nil {
		return nil, errorhandler.NewInternalError("Gagal memuat data panel.")
	}
	if panelCtx == nil {
		return nil, errorhandler.NewNotFound("Panel tidak ditemukan.")
	}

	isPrivileged := role == "admin" || (userID > 0 && panelCtx.AuthorID == userID)
	if (panelCtx.SeriesStatus == "draft" || panelCtx.EpisodeStatus != "published") && !isPrivileged {
		return nil, errorhandler.NewNotFound("Panel tidak ditemukan.")
	}

	if panelCtx.PriceCoins > 0 && !isPrivileged {
		if userID == 0 || s.unlock == nil {
			return nil, errorhandler.NewForbidden("Buka episode terlebih dahulu untuk berinteraksi dengan panel ini.")
		}
		unlocked, uErr := s.unlock.IsUnlocked(userID, panelCtx.Panel.EpisodeID)
		if uErr != nil || !unlocked {
			return nil, errorhandler.NewForbidden("Buka episode terlebih dahulu untuk berinteraksi dengan panel ini.")
		}
	}

	return panelCtx, nil
}

func (s *ClassicReaderService) BookmarkPanel(
	ctx context.Context,
	userID uint64,
	role string,
	panelKey string,
) (map[string]interface{}, error) {
	if userID == 0 {
		return nil, errorhandler.NewUnauthorized("Masuk untuk menyimpan panel.")
	}
	panelCtx, err := s.resolveAccessiblePanel(ctx, panelKey, userID, role)
	if err != nil {
		return nil, err
	}
	if err := s.repo.AddPanelBookmark(ctx, userID, panelCtx.Panel.ID); err != nil {
		return nil, errorhandler.NewInternalError("Gagal menyimpan bookmark panel.")
	}
	return map[string]interface{}{
		"bookmarked": true,
		"panel_id":   panelCtx.Panel.ID,
		"panel_uid":  panelCtx.Panel.PanelUID,
	}, nil
}

func (s *ClassicReaderService) UnbookmarkPanel(
	ctx context.Context,
	userID uint64,
	role string,
	panelKey string,
) (map[string]interface{}, error) {
	if userID == 0 {
		return nil, errorhandler.NewUnauthorized("Masuk terlebih dahulu.")
	}
	key := strings.TrimSpace(panelKey)
	if !isValidPanelKey(key) {
		return nil, errorhandler.NewNotFound("Panel tidak ditemukan.")
	}
	panelCtx, err := s.repo.ResolvePanelByUIDOrID(ctx, key)
	if err != nil {
		return nil, errorhandler.NewInternalError("Gagal memuat data panel.")
	}
	if panelCtx == nil {
		return nil, errorhandler.NewNotFound("Panel tidak ditemukan.")
	}
	if err := s.repo.RemovePanelBookmark(ctx, userID, panelCtx.Panel.ID); err != nil {
		return nil, errorhandler.NewInternalError("Gagal menghapus bookmark panel.")
	}
	return map[string]interface{}{
		"bookmarked": false,
		"panel_id":   panelCtx.Panel.ID,
		"panel_uid":  panelCtx.Panel.PanelUID,
	}, nil
}

func (s *ClassicReaderService) ListBookmarkedPanels(
	ctx context.Context,
	userID uint64,
	seriesID *uint64,
	limit int,
	offset int,
) ([]repositories.ClassicBookmarkedPanelRow, error) {
	if userID == 0 {
		return nil, errorhandler.NewUnauthorized("Masuk terlebih dahulu.")
	}
	rows, err := s.repo.ListPanelBookmarks(ctx, userID, seriesID, limit, offset)
	if err != nil {
		return nil, errorhandler.NewInternalError("Gagal memuat panel tersimpan.")
	}
	if rows == nil {
		rows = []repositories.ClassicBookmarkedPanelRow{}
	}
	filtered := make([]repositories.ClassicBookmarkedPanelRow, 0, len(rows))
	for _, row := range rows {
		if row.PriceCoins > 0 && row.AuthorID != userID {
			if s.unlock == nil {
				continue
			}
			unlocked, uErr := s.unlock.IsUnlocked(userID, row.EpisodeID)
			if uErr != nil || !unlocked {
				continue
			}
		}
		filtered = append(filtered, row)
	}
	return filtered, nil
}

func (s *ClassicReaderService) ListPanelComments(
	ctx context.Context,
	userID uint64,
	role string,
	panelKey string,
	cursor uint64,
	limit int,
) (map[string]interface{}, error) {
	panelCtx, err := s.resolveAccessiblePanel(ctx, panelKey, userID, role)
	if err != nil {
		return nil, err
	}
	if limit <= 0 || limit > 50 {
		limit = 20
	}
	rows, total, err := s.repo.ListPanelComments(ctx, panelCtx.Panel.ID, cursor, limit)
	if err != nil {
		return nil, errorhandler.NewInternalError("Gagal memuat komentar panel.")
	}

	items := make([]ClassicPanelCommentDTO, 0, len(rows))
	var nextCursor *uint64
	for _, r := range rows {
		items = append(items, ClassicPanelCommentDTO{
			ID:        r.ID,
			PanelID:   r.PanelID,
			PanelUID:  panelCtx.Panel.PanelUID,
			ParentID:  r.ParentID,
			Body:      r.Body,
			CreatedAt: r.CreatedAt,
			Author:    dto.NewPublicUser(r.Author),
		})
	}
	if len(rows) == limit && len(rows) > 0 {
		lastID := rows[len(rows)-1].ID
		nextCursor = &lastID
	}

	bookmarked := false
	if userID > 0 {
		if b, bErr := s.repo.IsPanelBookmarked(ctx, userID, panelCtx.Panel.ID); bErr == nil {
			bookmarked = b
		}
	}

	return map[string]interface{}{
		"panel_id":    panelCtx.Panel.ID,
		"panel_uid":   panelCtx.Panel.PanelUID,
		"bookmarked":  bookmarked,
		"comments":    items,
		"total":       total,
		"next_cursor": nextCursor,
	}, nil
}

func (s *ClassicReaderService) CreatePanelComment(
	ctx context.Context,
	userID uint64,
	role string,
	panelKey string,
	rawBody string,
	parentID *uint64,
) (*ClassicPanelCommentDTO, error) {
	if userID == 0 {
		return nil, errorhandler.NewUnauthorized("Masuk untuk berkomentar pada panel.")
	}
	panelCtx, err := s.resolveAccessiblePanel(ctx, panelKey, userID, role)
	if err != nil {
		return nil, err
	}

	cleaned := SanitizePanelCommentText(rawBody)
	if err := moderation.CheckUGC(cleaned); err != nil {
		return nil, errorhandler.NewValidation(err.Error())
	}
	if cleaned == "" {
		return nil, errorhandler.NewValidation("Komentar tidak boleh kosong.")
	}
	if utf8.RuneCountInString(cleaned) > maxPanelCommentRunes {
		return nil, errorhandler.NewValidation("Komentar maksimal 1000 karakter.")
	}

	if parentID != nil && *parentID > 0 {
		parent, _, pErr := s.repo.FindPanelCommentByID(ctx, *parentID)
		if pErr != nil || parent == nil || parent.PanelID != panelCtx.Panel.ID {
			return nil, errorhandler.NewBadRequest("Komentar induk tidak valid untuk panel ini.")
		}
	}

	rec := &models.ClassicPanelComment{
		PanelID:  panelCtx.Panel.ID,
		UserID:   userID,
		ParentID: parentID,
		Body:     cleaned,
	}
	if err := s.repo.CreatePanelComment(ctx, rec); err != nil {
		return nil, errorhandler.NewInternalError("Gagal menyimpan komentar panel.")
	}

	row, _, fErr := s.repo.FindPanelCommentByID(ctx, rec.ID)
	var authorDTO dto.PublicUser
	if fErr == nil && row != nil && row.Author.ID > 0 {
		authorDTO = dto.NewPublicUser(row.Author)
	} else {
		authorDTO = dto.PublicUser{ID: userID}
	}

	return &ClassicPanelCommentDTO{
		ID:        rec.ID,
		PanelID:   rec.PanelID,
		PanelUID:  panelCtx.Panel.PanelUID,
		ParentID:  rec.ParentID,
		Body:      rec.Body,
		CreatedAt: rec.CreatedAt,
		Author:    authorDTO,
	}, nil
}

func (s *ClassicReaderService) DeletePanelComment(
	ctx context.Context,
	userID uint64,
	role string,
	commentID uint64,
) error {
	if userID == 0 {
		return errorhandler.NewUnauthorized("Masuk terlebih dahulu.")
	}
	row, panelCtx, err := s.repo.FindPanelCommentByID(ctx, commentID)
	if err != nil {
		return errorhandler.NewInternalError("Gagal memverifikasi komentar.")
	}
	if row == nil {
		return errorhandler.NewNotFound("Komentar tidak ditemukan.")
	}

	isSeriesAuthor := panelCtx != nil && panelCtx.AuthorID == userID
	if row.UserID != userID && !isSeriesAuthor && role != "admin" {
		return errorhandler.NewForbidden("Kamu tidak memiliki izin untuk menghapus komentar ini.")
	}
	return s.repo.SoftDeletePanelComment(ctx, commentID)
}

func (s *ClassicReaderService) GetSeriesMasterlist(
	ctx context.Context,
	seriesKey string,
	userID uint64,
	role string,
) (*ClassicMasterlistDTO, error) {
	series, err := s.repo.ResolveSeriesBasic(ctx, seriesKey)
	if err != nil {
		return nil, errorhandler.NewInternalError("Gagal memuat seri.")
	}
	if series == nil {
		return nil, errorhandler.NewNotFound("Seri tidak ditemukan.")
	}

	isPrivileged := role == "admin" || (userID > 0 && series.AuthorID == userID)
	if series.Status == "draft" && !isPrivileged {
		return nil, errorhandler.NewNotFound("Seri tidak ditemukan.")
	}

	cacheFlag := "0"
	if isPrivileged {
		cacheFlag = "1"
	}
	cacheKey := fmt.Sprintf("ml:%d:%s", series.ID, cacheFlag)
	if s.masterlistCache != nil && !isPrivileged {
		if raw, ok := s.masterlistCache.Get(cacheKey); ok {
			var cached cachedMasterlistEntry
			if uErr := json.Unmarshal([]byte(raw), &cached); uErr == nil && time.Now().Before(cached.ExpiresAt) {
				s.annotateMasterlistUnlocks(&cached.Payload, userID, isPrivileged)
				return &cached.Payload, nil
			}
		}
	}

	parts, cast, err := s.repo.LoadSeriesMasterlist(ctx, series.ID, isPrivileged)
	if err != nil {
		return nil, errorhandler.NewInternalError("Gagal memuat masterlist seri.")
	}
	if parts == nil {
		parts = []repositories.ClassicMasterlistEpisodeRow{}
	}
	if cast == nil {
		cast = []repositories.ClassicMasterlistCastRow{}
	}

	dtoPayload := ClassicMasterlistDTO{
		SeriesID: series.ID,
		Title:    series.Title,
		Slug:     series.Slug,
		AuType:   series.AuType,
		Parts:    parts,
		Cast:     cast,
	}

	if s.masterlistCache != nil && !isPrivileged {
		if raw, mErr := json.Marshal(cachedMasterlistEntry{
			ExpiresAt: time.Now().Add(masterlistCacheTTL),
			Payload:   dtoPayload,
		}); mErr == nil {
			s.masterlistCache.Put(cacheKey, string(raw))
		}
	}

	s.annotateMasterlistUnlocks(&dtoPayload, userID, isPrivileged)
	return &dtoPayload, nil
}

func (s *ClassicReaderService) annotateMasterlistUnlocks(payload *ClassicMasterlistDTO, userID uint64, isPrivileged bool) {
	if payload == nil || len(payload.Parts) == 0 || userID == 0 {
		return
	}
	for i := range payload.Parts {
		if payload.Parts[i].PriceCoins <= 0 {
			continue
		}
		if isPrivileged {
			v := true
			payload.Parts[i].Unlocked = &v
			continue
		}
		if s.unlock != nil {
			unlocked, uErr := s.unlock.IsUnlocked(userID, payload.Parts[i].EpisodeID)
			if uErr == nil {
				v := unlocked
				payload.Parts[i].Unlocked = &v
			}
		}
	}
}
