package reader

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type stubUnlockChecker struct {
	unlocked map[uint64]bool
}

func (s *stubUnlockChecker) IsUnlocked(userID, episodeID uint64) (bool, error) {
	if s == nil {
		return false, nil
	}
	return s.unlocked[episodeID], nil
}

type fakeClassicReaderRepo struct {
	series        map[uint64]*models.Series
	panels        map[string]*repositories.ClassicPanelContext
	bookmarks     map[uint64]map[uint64]time.Time // userID -> panelID
	comments      []repositories.ClassicPanelCommentRow
	nextCommentID uint64
	masterParts   map[uint64][]repositories.ClassicMasterlistEpisodeRow
	masterCast    map[uint64][]repositories.ClassicMasterlistCastRow
}

func newFakeClassicReaderRepo() *fakeClassicReaderRepo {
	return &fakeClassicReaderRepo{
		series:        map[uint64]*models.Series{},
		panels:        map[string]*repositories.ClassicPanelContext{},
		bookmarks:     map[uint64]map[uint64]time.Time{},
		comments:      []repositories.ClassicPanelCommentRow{},
		nextCommentID: 1,
		masterParts:   map[uint64][]repositories.ClassicMasterlistEpisodeRow{},
		masterCast:    map[uint64][]repositories.ClassicMasterlistCastRow{},
	}
}

func (r *fakeClassicReaderRepo) ResolvePanelByUIDOrID(_ context.Context, key string) (*repositories.ClassicPanelContext, error) {
	if p, ok := r.panels[key]; ok {
		return p, nil
	}
	return nil, nil
}

func (r *fakeClassicReaderRepo) AddPanelBookmark(_ context.Context, userID, panelID uint64) error {
	if r.bookmarks[userID] == nil {
		r.bookmarks[userID] = map[uint64]time.Time{}
	}
	r.bookmarks[userID][panelID] = time.Now()
	return nil
}

func (r *fakeClassicReaderRepo) RemovePanelBookmark(_ context.Context, userID, panelID uint64) error {
	if r.bookmarks[userID] != nil {
		delete(r.bookmarks[userID], panelID)
	}
	return nil
}

func (r *fakeClassicReaderRepo) IsPanelBookmarked(_ context.Context, userID, panelID uint64) (bool, error) {
	if userID == 0 {
		return false, nil
	}
	_, ok := r.bookmarks[userID][panelID]
	return ok, nil
}

func (r *fakeClassicReaderRepo) ListPanelBookmarks(_ context.Context, userID uint64, seriesID *uint64, limit int, offset int) ([]repositories.ClassicBookmarkedPanelRow, error) {
	var out []repositories.ClassicBookmarkedPanelRow
	for _, ctxPanel := range r.panels {
		ts, ok := r.bookmarks[userID][ctxPanel.Panel.ID]
		if !ok {
			continue
		}
		if seriesID != nil && *seriesID != ctxPanel.SeriesID {
			continue
		}
		out = append(out, repositories.ClassicBookmarkedPanelRow{
			PanelID:      ctxPanel.Panel.ID,
			PanelUID:     ctxPanel.Panel.PanelUID,
			EpisodeID:    ctxPanel.Panel.EpisodeID,
			EpisodeTitle: "Part 1",
			SeriesID:     ctxPanel.SeriesID,
			SeriesTitle:  ctxPanel.SeriesTitle,
			SeriesSlug:   ctxPanel.SeriesSlug,
			RenderedPath: ctxPanel.RenderedPath,
			CreatedAt:    ts,
			PriceCoins:   ctxPanel.PriceCoins,
			AuthorID:     ctxPanel.AuthorID,
		})
	}
	return out, nil
}

func (r *fakeClassicReaderRepo) ListPanelComments(_ context.Context, panelID uint64, cursor uint64, limit int) ([]repositories.ClassicPanelCommentRow, int64, error) {
	var out []repositories.ClassicPanelCommentRow
	var total int64
	for _, c := range r.comments {
		if c.PanelID != panelID || c.DeletedAt != nil {
			continue
		}
		total++
		if cursor > 0 && c.ID >= cursor {
			continue
		}
		out = append(out, c)
		if len(out) >= limit {
			break
		}
	}
	return out, total, nil
}

func (r *fakeClassicReaderRepo) FindPanelCommentByID(_ context.Context, commentID uint64) (*repositories.ClassicPanelCommentRow, *repositories.ClassicPanelContext, error) {
	for i := range r.comments {
		c := r.comments[i]
		if c.ID == commentID && c.DeletedAt == nil {
			for _, ctxPanel := range r.panels {
				if ctxPanel.Panel.ID == c.PanelID {
					return &c, ctxPanel, nil
				}
			}
		}
	}
	return nil, nil, nil
}

func (r *fakeClassicReaderRepo) CreatePanelComment(_ context.Context, comment *models.ClassicPanelComment) error {
	comment.ID = r.nextCommentID
	comment.CreatedAt = time.Now()
	r.nextCommentID++
	r.comments = append(r.comments, repositories.ClassicPanelCommentRow{
		ClassicPanelComment: *comment,
		Author: models.User{
			ID:       comment.UserID,
			Name:     "Reader",
			Email:    "secret-do-not-leak@example.com",
			Password: "hashed-secret-never-leak",
			Coins:    9999,
			Role:     "reader",
		},
	})
	return nil
}

func (r *fakeClassicReaderRepo) SoftDeletePanelComment(_ context.Context, commentID uint64) error {
	now := time.Now()
	for i := range r.comments {
		if r.comments[i].ID == commentID {
			r.comments[i].DeletedAt = &now
		}
	}
	return nil
}

func (r *fakeClassicReaderRepo) ResolveSeriesBasic(_ context.Context, key string) (*models.Series, error) {
	for _, s := range r.series {
		if s.Slug == key || key == "1" && s.ID == 1 || key == "2" && s.ID == 2 {
			return s, nil
		}
	}
	return nil, nil
}

func (r *fakeClassicReaderRepo) LoadSeriesMasterlist(_ context.Context, seriesID uint64, includeDrafts bool) ([]repositories.ClassicMasterlistEpisodeRow, []repositories.ClassicMasterlistCastRow, error) {
	var eps []repositories.ClassicMasterlistEpisodeRow
	for _, ep := range r.masterParts[seriesID] {
		if !includeDrafts && ep.Status != "published" {
			continue
		}
		eps = append(eps, ep)
	}
	return eps, r.masterCast[seriesID], nil
}

func TestFase5ReadEpisodeReturnsTopLevelPagesWhenUnlockedAndKeepsLockedProtected(t *testing.T) {
	gin.SetMode(gin.TestMode)

	panelID := uint64(501)
	panelUID := "pan-slide-1"
	webpMime := "image/webp"
	pages := []models.Page{
		{ID: 1, PageNumber: 1, ImageURL: "/api/images/ep/1.webp", PanelID: &panelID, PanelUID: &panelUID, Width: 1080, Height: 1350, MimeType: &webpMime},
		{ID: 2, PageNumber: 2, ImageURL: "/api/images/ep/2.webp", Width: 1080, Height: 1350, MimeType: &webpMime},
	}

	epSvc := &lockSecurityEpisodeService{pages: pages}
	unlockSvc := &lockSecurityUnlockService{unlockedMap: map[uint64]bool{}}
	socSvc := &lockSecuritySocialService{}
	ctrl := NewReadingController(epSvc, nil, unlockSvc, socSvc, nil)

	r := gin.New()
	r.Use(func(c *gin.Context) {
		c.Set("user_id", uint(7))
		c.Set("role", "reader")
		c.Next()
	})
	r.GET("/reader/series/:id/episodes/:episodeId", ctrl.ReadEpisodeNested)
	r.POST("/track/read", ctrl.TrackRead)

	// Free episode (999) delivers top-level pages with panel_uid & dimensions.
	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest("GET", "/reader/series/1/episodes/999", nil))
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d", w.Code)
	}
	var body struct {
		Data map[string]interface{} `json:"data"`
	}
	if err := json.Unmarshal(w.Body.Bytes(), &body); err != nil {
		t.Fatalf("decode failed: %v", err)
	}
	topPages, ok := body.Data["pages"].([]interface{})
	if !ok || len(topPages) != 2 {
		t.Fatalf("expected top-level data.pages len=2, got %#v", body.Data["pages"])
	}
	firstPage := topPages[0].(map[string]interface{})
	if firstPage["panel_uid"] != "pan-slide-1" || firstPage["width"].(float64) != 1080 {
		t.Fatalf("expected panel_uid and dimensions in top-level page, got %#v", firstPage)
	}

	// TrackRead accepts qualified telemetry & rejects negative slides_viewed.
	badPayload := bytes.NewBufferString(`{"episode_id":999,"last_page":2,"progress":100,"dwell_ms":-50,"slides_viewed":-1}`)
	wBad := httptest.NewRecorder()
	reqBad := httptest.NewRequest("POST", "/track/read", badPayload)
	reqBad.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(wBad, reqBad)
	if wBad.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 on negative telemetry, got %d", wBad.Code)
	}

	goodPayload := bytes.NewBufferString(`{"episode_id":999,"last_page":2,"progress":100,"dwell_ms":6500,"slides_viewed":3,"qualified":true}`)
	wGood := httptest.NewRecorder()
	reqGood := httptest.NewRequest("POST", "/track/read", goodPayload)
	reqGood.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(wGood, reqGood)
	if wGood.Code != http.StatusOK {
		t.Fatalf("expected 200 on qualified read track, got %d (%s)", wGood.Code, wGood.Body.String())
	}
}

func TestFase5ClassicReaderPanelBookmarksCommentsAndMasterlistSecurity(t *testing.T) {
	gin.SetMode(gin.TestMode)

	repo := newFakeClassicReaderRepo()
	repo.series[1] = &models.Series{ID: 1, AuthorID: 42, Title: "Senja Kampus", Slug: "senja-kampus", Status: "published", AuType: "classic"}
	repo.series[2] = &models.Series{ID: 2, AuthorID: 42, Title: "Draft Rahasia", Slug: "draft-rahasia", Status: "draft", AuType: "classic"}

	repo.panels["pan-pub-free"] = &repositories.ClassicPanelContext{
		Panel:         models.ClassicPanel{ID: 10, PanelUID: "pan-pub-free", EpisodeID: 101},
		RenderedPath:  "/api/images/10.webp",
		SeriesID:      1,
		SeriesSlug:    "senja-kampus",
		SeriesTitle:   "Senja Kampus",
		SeriesStatus:  "published",
		AuType:        "classic",
		AuthorID:      42,
		EpisodeStatus: "published",
		PriceCoins:    0,
	}
	repo.panels["pan-locked-paid"] = &repositories.ClassicPanelContext{
		Panel:         models.ClassicPanel{ID: 11, PanelUID: "pan-locked-paid", EpisodeID: 102},
		RenderedPath:  "/api/images/11.webp",
		SeriesID:      1,
		SeriesSlug:    "senja-kampus",
		SeriesTitle:   "Senja Kampus",
		SeriesStatus:  "published",
		AuType:        "classic",
		AuthorID:      42,
		EpisodeStatus: "published",
		PriceCoins:    15,
	}
	repo.panels["pan-draft"] = &repositories.ClassicPanelContext{
		Panel:         models.ClassicPanel{ID: 12, PanelUID: "pan-draft", EpisodeID: 201},
		RenderedPath:  "/api/images/12.webp",
		SeriesID:      2,
		SeriesSlug:    "draft-rahasia",
		SeriesTitle:   "Draft Rahasia",
		SeriesStatus:  "draft",
		AuType:        "classic",
		AuthorID:      42,
		EpisodeStatus: "draft",
	}

	repo.masterParts[1] = []repositories.ClassicMasterlistEpisodeRow{
		{EpisodeID: 101, EpisodeNumber: 1, Title: "Part 1", Status: "published", SlideCount: 8, FirstPagePath: "/api/images/10.webp", FirstPanelUID: "pan-pub-free"},
		{EpisodeID: 103, EpisodeNumber: 2, Title: "Draft Part 2", Status: "draft", SlideCount: 4},
	}
	repo.masterCast[1] = []repositories.ClassicMasterlistCastRow{
		{ID: 1, Name: "Haikal", Handle: "@haikal_k", AvatarPath: "/api/images/cast1.webp", SortOrder: 0},
	}

	unlock := &stubUnlockChecker{unlocked: map[uint64]bool{}}
	svc := services.NewClassicReaderService(repo, unlock)
	ctrl := NewClassicReaderController(svc)

	asUser := func(uid uint64, role string) *gin.Engine {
		e := gin.New()
		e.Use(func(c *gin.Context) {
			if uid > 0 {
				c.Set("user_id", uint(uid))
				c.Set("role", role)
			}
			c.Next()
		})
		e.POST("/reader/panels/:panelUid/bookmark", ctrl.BookmarkPanel)
		e.DELETE("/reader/panels/:panelUid/bookmark", ctrl.UnbookmarkPanel)
		e.GET("/reader/bookmarks/panels", ctrl.ListBookmarkedPanels)
		e.GET("/reader/panels/:panelUid/comments", ctrl.ListPanelComments)
		e.POST("/reader/panels/:panelUid/comments", ctrl.CreatePanelComment)
		e.DELETE("/reader/panel-comments/:commentId", ctrl.DeletePanelComment)
		e.GET("/reader/series/:id/masterlist", ctrl.GetSeriesMasterlist)
		return e
	}

	guest := asUser(0, "")
	readerA := asUser(7, "reader")
	readerB := asUser(8, "reader")

	// 1. Guest blocked on auth-required panel bookmark/comment write (401).
	w := httptest.NewRecorder()
	guest.ServeHTTP(w, httptest.NewRequest("POST", "/reader/panels/pan-pub-free/bookmark", nil))
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 for guest bookmark, got %d", w.Code)
	}

	// 2. Reader cannot access locked paid panel comments or bookmark (403) nor draft panel (404).
	w = httptest.NewRecorder()
	readerA.ServeHTTP(w, httptest.NewRequest("POST", "/reader/panels/pan-locked-paid/bookmark", nil))
	if w.Code != http.StatusForbidden {
		t.Fatalf("expected 403 on locked paid panel bookmark, got %d", w.Code)
	}
	w = httptest.NewRecorder()
	readerA.ServeHTTP(w, httptest.NewRequest("GET", "/reader/panels/pan-draft/comments", nil))
	if w.Code != http.StatusNotFound {
		t.Fatalf("expected 404 on draft panel comments, got %d", w.Code)
	}

	// 3. Reader bookmarks free published panel, lists it, and unbookmarks it.
	w = httptest.NewRecorder()
	readerA.ServeHTTP(w, httptest.NewRequest("POST", "/reader/panels/pan-pub-free/bookmark", nil))
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 on bookmark, got %d", w.Code)
	}
	w = httptest.NewRecorder()
	readerA.ServeHTTP(w, httptest.NewRequest("GET", "/reader/bookmarks/panels", nil))
	if w.Code != http.StatusOK || !strings.Contains(w.Body.String(), "pan-pub-free") {
		t.Fatalf("expected bookmarked panel in list, got %d %s", w.Code, w.Body.String())
	}
	w = httptest.NewRecorder()
	readerA.ServeHTTP(w, httptest.NewRequest("DELETE", "/reader/panels/pan-pub-free/bookmark", nil))
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 on unbookmark, got %d", w.Code)
	}

	// 4. Comment XSS sanitization, email non-leakage via PublicUser, and cross-user delete block (403).
	w = httptest.NewRecorder()
	req := httptest.NewRequest("POST", "/reader/panels/pan-pub-free/comments", bytes.NewBufferString(`{"body":"<script>alert(1)</script>Gemes <b>banget</b>!"}`))
	req.Header.Set("Content-Type", "application/json")
	readerA.ServeHTTP(w, req)
	if w.Code != http.StatusCreated {
		t.Fatalf("expected 201 create comment, got %d (%s)", w.Code, w.Body.String())
	}
	bodyStr := w.Body.String()
	if strings.Contains(bodyStr, "<script>") || strings.Contains(bodyStr, "<b>") {
		t.Fatalf("XSS SECURITY BREACH: unsanitized tags returned: %s", bodyStr)
	}
	if strings.Contains(bodyStr, "secret-do-not-leak@example.com") {
		t.Fatalf("PII SECURITY BREACH: author email leaked in panel comment: %s", bodyStr)
	}

	// Reader B cannot delete Reader A's comment (comment 1).
	w = httptest.NewRecorder()
	readerB.ServeHTTP(w, httptest.NewRequest("DELETE", "/reader/panel-comments/1", nil))
	if w.Code != http.StatusForbidden {
		t.Fatalf("expected 403 on cross-user comment delete, got %d", w.Code)
	}
	// Reader A can delete own comment.
	w = httptest.NewRecorder()
	readerA.ServeHTTP(w, httptest.NewRequest("DELETE", "/reader/panel-comments/1", nil))
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 on owner comment delete, got %d", w.Code)
	}

	// 5. Masterlist filters draft parts for readers and returns 404 on draft series.
	w = httptest.NewRecorder()
	readerA.ServeHTTP(w, httptest.NewRequest("GET", "/reader/series/senja-kampus/masterlist", nil))
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 masterlist, got %d", w.Code)
	}
	ml := w.Body.String()
	if !strings.Contains(ml, "Part 1") || strings.Contains(ml, "Draft Part 2") || !strings.Contains(ml, "Haikal") {
		t.Fatalf("unexpected masterlist payload: %s", ml)
	}
	w = httptest.NewRecorder()
	readerA.ServeHTTP(w, httptest.NewRequest("GET", "/reader/series/draft-rahasia/masterlist", nil))
	if w.Code != http.StatusNotFound {
		t.Fatalf("expected 404 on draft series masterlist, got %d", w.Code)
	}

	// 6. Paid bookmarked panel must not leak to user without active unlock, then appears after unlock.
	_ = repo.AddPanelBookmark(context.Background(), 7, 11)
	w = httptest.NewRecorder()
	readerA.ServeHTTP(w, httptest.NewRequest("GET", "/reader/bookmarks/panels", nil))
	if w.Code != http.StatusOK || strings.Contains(w.Body.String(), "pan-locked-paid") {
		t.Fatalf("PAYWALL BREACH: locked paid bookmark leaked in list: %d %s", w.Code, w.Body.String())
	}
	unlock.unlocked[102] = true
	w = httptest.NewRecorder()
	readerA.ServeHTTP(w, httptest.NewRequest("GET", "/reader/bookmarks/panels", nil))
	if w.Code != http.StatusOK || !strings.Contains(w.Body.String(), "pan-locked-paid") {
		t.Fatalf("expected unlocked paid bookmark after unlock, got %d %s", w.Code, w.Body.String())
	}

	// 7. Masterlist invalidation flushes stale cached payload cleanly.
	repo.masterParts[1] = append(repo.masterParts[1], repositories.ClassicMasterlistEpisodeRow{
		EpisodeID: 29, EpisodeNumber: 3, Title: "Part 3 Baru", Status: "published", PriceCoins: 0,
	})
	svc.InvalidateSeriesMasterlist(1)
	w = httptest.NewRecorder()
	readerA.ServeHTTP(w, httptest.NewRequest("GET", "/reader/series/senja-kampus/masterlist", nil))
	if w.Code != http.StatusOK || !strings.Contains(w.Body.String(), "Part 3 Baru") {
		t.Fatalf("expected fresh Part 3 Baru after InvalidateSeriesMasterlist, got %d %s", w.Code, w.Body.String())
	}
}

