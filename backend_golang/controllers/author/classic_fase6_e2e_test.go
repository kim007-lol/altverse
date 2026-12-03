package author_test

import (
	"archive/zip"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"image"
	"image/color"
	"image/png"
	"io"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	authorctrl "aureader/backend/controllers/author"
	readerctrl "aureader/backend/controllers/reader"
	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

// ── In-Memory E2E Storage + Repositories ──────────────────────────────────────

type e2eMockS3 struct {
	mu      sync.Mutex
	objects map[string][]byte
	types   map[string]string
	puts    int
}

func newE2EMockS3(t *testing.T) (*e2eMockS3, *httptest.Server, *r2.Client) {
	t.Helper()
	s := &e2eMockS3{
		objects: make(map[string][]byte),
		types:   make(map[string]string),
	}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		key := strings.TrimPrefix(r.URL.Path, "/bucket/")
		s.mu.Lock()
		defer s.mu.Unlock()
		switch r.Method {
		case http.MethodPut:
			b, _ := io.ReadAll(r.Body)
			s.objects[key] = b
			s.types[key] = r.Header.Get("Content-Type")
			s.puts++
			w.Header().Set("ETag", "\"ok\"")
			w.WriteHeader(http.StatusOK)
		case http.MethodHead:
			b, ok := s.objects[key]
			if !ok {
				w.WriteHeader(http.StatusNotFound)
				return
			}
			w.Header().Set("Content-Length", strconv.Itoa(len(b)))
			w.Header().Set("Content-Type", s.types[key])
			w.WriteHeader(http.StatusOK)
		case http.MethodGet:
			b, ok := s.objects[key]
			if !ok {
				w.WriteHeader(http.StatusNotFound)
				return
			}
			http.ServeContent(w, r, key, time.Time{}, bytes.NewReader(b))
		case http.MethodDelete:
			delete(s.objects, key)
			w.WriteHeader(http.StatusNoContent)
		}
	}))
	client, err := r2.New(r2.Config{
		Endpoint:  srv.URL,
		Bucket:    "bucket",
		AccessKey: "ak",
		SecretKey: "sk",
	})
	if err != nil {
		srv.Close()
		t.Fatalf("r2.New: %v", err)
	}
	return s, srv, client
}

type e2eSeriesRepo struct {
	repositories.SeriesRepository
	series *models.Series
}

func (r *e2eSeriesRepo) FindByID(id uint64) (*models.Series, error) {
	if r.series != nil && r.series.ID == id {
		copied := *r.series
		return &copied, nil
	}
	return nil, errors.New("series not found")
}

func (r *e2eSeriesRepo) FindBySlug(slug string) (*models.Series, error) {
	if r.series != nil && r.series.Slug == slug {
		copied := *r.series
		return &copied, nil
	}
	return nil, errors.New("series not found")
}

type e2eEpisodeRepo struct {
	repositories.EpisodeRepository
	mu     sync.Mutex
	eps    map[uint64]*models.Episode
	studio *repositories.InMemoryClassicStudioRepository
}

func (r *e2eEpisodeRepo) FindByID(id uint64) (*models.Episode, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	ep, ok := r.eps[id]
	if !ok {
		return nil, errors.New("episode not found")
	}
	copied := *ep
	if r.studio != nil {
		if pages := r.studio.SnapshotPages(id); len(pages) > 0 {
			copied.Pages = pages
		}
	}
	return &copied, nil
}

func (r *e2eEpisodeRepo) FindBySeriesAndIdentifier(seriesID uint64, identifier string) (*models.Episode, error) {
	id, err := strconv.ParseUint(identifier, 10, 64)
	if err == nil {
		ep, err := r.FindByID(id)
		if err == nil && ep.SeriesID == seriesID {
			return ep, nil
		}
	}
	return nil, errors.New("episode not found")
}

func (r *e2eEpisodeRepo) FindPagesByEpisodeID(id uint64) ([]models.Page, error) {
	if r.studio != nil {
		if pages := r.studio.SnapshotPages(id); len(pages) > 0 {
			return pages, nil
		}
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	if ep, ok := r.eps[id]; ok {
		return ep.Pages, nil
	}
	return nil, nil
}

func (r *e2eEpisodeRepo) Update(ep *models.Episode) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if cur, ok := r.eps[ep.ID]; ok {
		cur.Status = ep.Status
		cur.PublishedAt = ep.PublishedAt
	}
	return nil
}

func (r *e2eEpisodeRepo) UpdateFields(id, _ uint64, fields map[string]interface{}, pages []models.Page) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	cur, ok := r.eps[id]
	if !ok {
		return errors.New("episode not found")
	}
	if status, ok := fields["status"].(string); ok {
		cur.Status = status
	}
	if len(pages) > 0 {
		cur.Pages = pages
	}
	return nil
}

type e2eReaderRepo struct {
	studio        *repositories.InMemoryClassicStudioRepository
	series        *models.Series
	eps           *e2eEpisodeRepo
	mu            sync.Mutex
	bookmarks     map[uint64]map[uint64]time.Time
	comments      []repositories.ClassicPanelCommentRow
	nextCommentID uint64
}

func newE2EReaderRepo(studio *repositories.InMemoryClassicStudioRepository, s *models.Series, eps *e2eEpisodeRepo) *e2eReaderRepo {
	return &e2eReaderRepo{
		studio:        studio,
		series:        s,
		eps:           eps,
		bookmarks:     make(map[uint64]map[uint64]time.Time),
		nextCommentID: 1,
	}
}

func (r *e2eReaderRepo) ResolvePanelByUIDOrID(ctx context.Context, key string) (*repositories.ClassicPanelContext, error) {
	p, err := r.studio.GetPanelByUID(ctx, key)
	if err != nil || p == nil {
		return nil, nil
	}
	ep, err := r.eps.FindByID(p.EpisodeID)
	if err != nil || ep == nil {
		return nil, nil
	}
	renderedPath := ""
	if p.RenderR2Key != nil {
		renderedPath = *p.RenderR2Key
	}
	return &repositories.ClassicPanelContext{
		Panel:         *p,
		SeriesID:      r.series.ID,
		SeriesSlug:    r.series.Slug,
		SeriesTitle:   r.series.Title,
		SeriesStatus:  r.series.Status,
		AuType:        r.series.AuType,
		AuthorID:      r.series.AuthorID,
		EpisodeStatus: ep.Status,
		PriceCoins:    ep.PriceCoins,
		RenderedPath:  renderedPath,
	}, nil
}

func (r *e2eReaderRepo) AddPanelBookmark(_ context.Context, userID, panelID uint64) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.bookmarks[userID] == nil {
		r.bookmarks[userID] = make(map[uint64]time.Time)
	}
	r.bookmarks[userID][panelID] = time.Now()
	return nil
}

func (r *e2eReaderRepo) RemovePanelBookmark(_ context.Context, userID, panelID uint64) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.bookmarks[userID] != nil {
		delete(r.bookmarks[userID], panelID)
	}
	return nil
}

func (r *e2eReaderRepo) IsPanelBookmarked(_ context.Context, userID, panelID uint64) (bool, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	_, ok := r.bookmarks[userID][panelID]
	return ok, nil
}

func (r *e2eReaderRepo) ListPanelBookmarks(ctx context.Context, userID uint64, seriesID *uint64, _ int, _ int) ([]repositories.ClassicBookmarkedPanelRow, error) {
	r.mu.Lock()
	bmMap := r.bookmarks[userID]
	r.mu.Unlock()
	if len(bmMap) == 0 {
		return nil, nil
	}
	panels, _ := r.studio.ListPanels(ctx, 101)
	var out []repositories.ClassicBookmarkedPanelRow
	for _, p := range panels {
		ts, ok := bmMap[p.ID]
		if !ok {
			continue
		}
		if seriesID != nil && *seriesID != r.series.ID {
			continue
		}
		path := ""
		if p.RenderR2Key != nil {
			path = *p.RenderR2Key
		}
		out = append(out, repositories.ClassicBookmarkedPanelRow{
			PanelID:       p.ID,
			PanelUID:      p.PanelUID,
			EpisodeID:     p.EpisodeID,
			EpisodeTitle:  "Part 1: Awalan",
			EpisodeNumber: 1,
			SeriesID:      r.series.ID,
			SeriesTitle:   r.series.Title,
			SeriesSlug:    r.series.Slug,
			RenderedPath:  path,
			CreatedAt:     ts,
		})
	}
	return out, nil
}

func (r *e2eReaderRepo) ListPanelComments(_ context.Context, panelID uint64, _ uint64, _ int) ([]repositories.ClassicPanelCommentRow, int64, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	var out []repositories.ClassicPanelCommentRow
	for _, c := range r.comments {
		if c.PanelID == panelID && c.DeletedAt == nil {
			out = append(out, c)
		}
	}
	return out, int64(len(out)), nil
}

func (r *e2eReaderRepo) FindPanelCommentByID(_ context.Context, commentID uint64) (*repositories.ClassicPanelCommentRow, *repositories.ClassicPanelContext, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	for i := range r.comments {
		if r.comments[i].ID == commentID {
			return &r.comments[i], nil, nil
		}
	}
	return nil, nil, nil
}

func (r *e2eReaderRepo) CreatePanelComment(_ context.Context, c *models.ClassicPanelComment) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	c.ID = r.nextCommentID
	c.CreatedAt = time.Now()
	r.nextCommentID++
	r.comments = append(r.comments, repositories.ClassicPanelCommentRow{
		ClassicPanelComment: *c,
		Author: models.User{
			ID:       c.UserID,
			Name:     "Reader E2E",
			Email:    "hidden-pii@example.com",
			Password: "hashed-password-never-expose",
			Role:     "reader",
		},
	})
	return nil
}

func (r *e2eReaderRepo) SoftDeletePanelComment(_ context.Context, _ uint64) error {
	return nil
}

func (r *e2eReaderRepo) ResolveSeriesBasic(_ context.Context, key string) (*models.Series, error) {
	if key == r.series.Slug || key == strconv.FormatUint(r.series.ID, 10) {
		copied := *r.series
		return &copied, nil
	}
	return nil, nil
}

func (r *e2eReaderRepo) LoadSeriesMasterlist(_ context.Context, seriesID uint64, includeDrafts bool) ([]repositories.ClassicMasterlistEpisodeRow, []repositories.ClassicMasterlistCastRow, error) {
	r.eps.mu.Lock()
	defer r.eps.mu.Unlock()
	var eps []repositories.ClassicMasterlistEpisodeRow
	for _, ep := range r.eps.eps {
		if ep.SeriesID != seriesID {
			continue
		}
		if !includeDrafts && ep.Status != "published" {
			continue
		}
		slideCount := len(ep.Pages)
		if r.studio != nil {
			if snaps := r.studio.SnapshotPages(ep.ID); len(snaps) > 0 {
				slideCount = len(snaps)
			}
		}
		eps = append(eps, repositories.ClassicMasterlistEpisodeRow{
			EpisodeID:     ep.ID,
			EpisodeNumber: ep.EpisodeNumber,
			Title:         ep.Title,
			Status:        ep.Status,
			PriceCoins:    ep.PriceCoins,
			PublishedAt:   ep.PublishedAt,
			SlideCount:    slideCount,
		})
	}
	chars, _ := r.studio.ListCharacters(context.Background(), seriesID)
	var cast []repositories.ClassicMasterlistCastRow
	for _, c := range chars {
		h := ""
		if c.Handle != nil {
			h = *c.Handle
		}
		cast = append(cast, repositories.ClassicMasterlistCastRow{
			ID:        c.ID,
			Name:      c.DisplayName,
			Handle:    h,
			Badge:     c.VerifiedTier,
			SortOrder: c.SortOrder,
		})
	}
	return eps, cast, nil
}

type e2eSocialStub struct {
	services.SocialService
}

func (e2eSocialStub) IsEpisodeLiked(_, _ uint64) (bool, error)  { return false, nil }
func (e2eSocialStub) CountEpisodeLikes(_ uint64) (int64, error) { return 0, nil }
func (e2eSocialStub) GetComments(_ uint64, _, _ int, _ uint64) ([]models.Comment, int64, error) {
	return nil, 0, nil
}

type e2eUnlockStub struct {
	services.UnlockService
	eps *e2eEpisodeRepo
}

func (u *e2eUnlockStub) GetAccess(userID, episodeID uint64) (*services.AccessInfo, error) {
	ep, err := u.eps.FindByID(episodeID)
	if err != nil {
		return nil, err
	}
	return &services.AccessInfo{
		IsPremium: ep.PriceCoins > 0,
		IsOwn:     userID == 42,
		Unlocked:  false,
		Status:    ep.Status,
		SeriesID:  ep.SeriesID,
		CoinPrice: ep.PriceCoins,
	}, nil
}

func makeE2EPNG(t *testing.T, w, h int, shade uint8) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, w, h))
	c := color.RGBA{R: shade, G: shade + 30, B: 210, A: 255}
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			img.Set(x, y, c)
		}
	}
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		t.Fatalf("png.Encode: %v", err)
	}
	return buf.Bytes()
}

// ── Full E2E Lifecycle Test (Fase 0-6) ───────────────────────────────────────

func TestClassicFase6FullEndToEndLifecycle(t *testing.T) {
	gin.SetMode(gin.TestMode)
	s3, srv, storage := newE2EMockS3(t)
	defer srv.Close()

	now := time.Now()
	series := &models.Series{
		ID:       10,
		AuthorID: 42,
		Title:    "Kisah Jakarta Fiksi",
		Slug:     "au-fase6",
		AuType:   "classic",
		Status:   "published",
	}
	epRepo := &e2eEpisodeRepo{
		eps: map[uint64]*models.Episode{
			101: {ID: 101, SeriesID: 10, EpisodeNumber: 1, Title: "Part 1: Awalan", Status: "published", PublishedAt: &now},
			102: {ID: 102, SeriesID: 10, EpisodeNumber: 2, Title: "Part 2: Rahasia (Draft)", Status: "draft"},
			103: {
				ID: 103, SeriesID: 10, EpisodeNumber: 3, Title: "Part 3: Berbayar", Status: "published", PriceCoins: 15, PublishedAt: &now,
				Pages: []models.Page{
					{ID: 901, EpisodeID: 103, PageNumber: 1, ImageURL: "slides/ep103-1.webp"},
					{ID: 902, EpisodeID: 103, PageNumber: 2, ImageURL: "slides/ep103-2.webp"},
				},
			},
		},
	}
	studioRepo := repositories.NewInMemoryClassicStudioRepository()
	epRepo.studio = studioRepo
	seriesRepo := &e2eSeriesRepo{series: series}
	mediaRepo := repositories.NewInMemoryMediaObjectRepository()

	studioSvc := services.NewClassicStudioService(studioRepo, seriesRepo, epRepo, mediaRepo, storage)
	epSvc := services.NewEpisodeService(epRepo, seriesRepo, nil, nil)
	epSvc.(services.ClassicReadinessWirer).SetClassicPanelChecker(studioRepo)

	unlockStub := &e2eUnlockStub{eps: epRepo}
	readerRepo := newE2EReaderRepo(studioRepo, series, epRepo)
	readerSvc := services.NewClassicReaderService(readerRepo, services.NewUnlockServiceChecker(unlockStub))

	authorH := authorctrl.NewClassicStudioController(studioSvc)
	readingH := readerctrl.NewReadingController(epSvc, nil, unlockStub, e2eSocialStub{}, nil)
	classicReaderH := readerctrl.NewClassicReaderController(readerSvc)

	r := gin.New()
	r.Use(func(c *gin.Context) {
		uid, _ := strconv.ParseUint(c.GetHeader("X-Test-User"), 10, 64)
		role := c.GetHeader("X-Test-Role")
		if role == "" {
			role = "reader"
		}
		c.Set("user_id", uint(uid))
		c.Set("role", role)
		c.Next()
	})
	authG := r.Group("/api/v1/author")
	{
		authG.POST("/series/:id/classic-characters", authorH.UpsertCharacter)
		authG.PUT("/series/:id/classic-characters/:charKey", authorH.UpdateCharacter)
		authG.PUT("/episodes/:id/classic-settings", authorH.UpdateEpisodeSettings)
		authG.POST("/episodes/:id/panels", authorH.CreatePanel)
		authG.POST("/episodes/:id/panels/upload-slides", authorH.UploadEpisodeSlides)
		authG.POST("/panels/:panelId/render-upload", authorH.RenderUploadPanel)
		authG.GET("/episodes/:id/export-zip", authorH.ExportEpisodeZip)
	}
	readG := r.Group("/api/v1/reader")
	{
		readG.GET("/series/:id/episodes/:episodeId", readingH.ReadEpisodeNested)
		readG.GET("/series/:id/masterlist", classicReaderH.GetSeriesMasterlist)
		readG.POST("/panels/:panelUid/bookmark", classicReaderH.BookmarkPanel)
		readG.GET("/bookmarks/panels", classicReaderH.ListBookmarkedPanels)
		readG.POST("/panels/:panelUid/comments", classicReaderH.CreatePanelComment)
		readG.GET("/panels/:panelUid/comments", classicReaderH.ListPanelComments)
	}

	doReq := func(method, path string, userID uint64, role string, body interface{}, ct string, rawBody []byte) *httptest.ResponseRecorder {
		var rd io.Reader
		if rawBody != nil {
			rd = bytes.NewReader(rawBody)
		} else if body != nil {
			b, _ := json.Marshal(body)
			rd = bytes.NewReader(b)
			if ct == "" {
				ct = "application/json"
			}
		}
		req := httptest.NewRequest(method, path, rd)
		req.Header.Set("X-Test-User", strconv.FormatUint(userID, 10))
		req.Header.Set("X-Test-Role", role)
		if ct != "" {
			req.Header.Set("Content-Type", ct)
		}
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)
		return rec
	}

	// 1. Author upserts Live-Linked Cast member c_kai
	handleKai := "kaipratama"
	recCast := doReq(http.MethodPost, "/api/v1/author/series/10/classic-characters", 42, "author", map[string]interface{}{
		"char_key":      "c_kai",
		"display_name":  "Kai Pratama",
		"handle":        handleKai,
		"verified_tier": "blue",
	}, "", nil)
	if recCast.Code != http.StatusOK && recCast.Code != http.StatusCreated {
		t.Fatalf("upsert cast = %d body=%s", recCast.Code, recCast.Body.String())
	}

	// 2. Anti-forgery & XSS security checks return 422 before persistence
	recBan := doReq(http.MethodPost, "/api/v1/author/episodes/101/panels", 42, "author", map[string]interface{}{
		"mode":     "image",
		"skin":     "bank_transfer",
		"doc_json": map[string]interface{}{"text": "Bukti palsu"},
	}, "", nil)
	if recBan.Code != http.StatusUnprocessableEntity {
		t.Fatalf("banned skin status = %d, want 422", recBan.Code)
	}
	recXSS := doReq(http.MethodPost, "/api/v1/author/episodes/101/panels", 42, "author", map[string]interface{}{
		"mode":     "profile",
		"skin":     "ig_profile",
		"doc_json": map[string]interface{}{"gridPhotos": []map[string]string{{"id": "1", "url": "javascript:alert(1)"}}},
	}, "", nil)
	if recXSS.Code != http.StatusUnprocessableEntity {
		t.Fatalf("unsafe javascript URI in profile gridPhotos = %d, want 422", recXSS.Code)
	}

	// 3. Reject banned skin inside classic_settings.panel_templates, then save valid template
	recBadTpl := doReq(http.MethodPut, "/api/v1/author/episodes/101/classic-settings", 42, "author", map[string]interface{}{
		"classic_aspect_ratio": "4:5",
		"classic_settings": map[string]interface{}{
			"watermark_text": "Altverse · Cerita Fiksi",
			"panel_templates": []map[string]interface{}{
				{"id": "tpl_bad", "name": "Bad", "mode": "image", "skin": "ktp"},
			},
		},
	}, "", nil)
	if recBadTpl.Code != http.StatusUnprocessableEntity {
		t.Fatalf("banned template skin = %d, want 422", recBadTpl.Code)
	}
	recGoodSet := doReq(http.MethodPut, "/api/v1/author/episodes/101/classic-settings", 42, "author", map[string]interface{}{
		"classic_aspect_ratio": "4:5",
		"classic_settings": map[string]interface{}{
			"watermark_text": "Altverse · Cerita Fiksi",
			"panel_templates": []map[string]interface{}{
				{"id": "tpl_prof", "name": "Profil Kai", "mode": "profile", "skin": "x_profile"},
			},
		},
	}, "", nil)
	if recGoodSet.Code != http.StatusOK && recGoodSet.Code != http.StatusNoContent {
		t.Fatalf("valid classic-settings = %d body=%s", recGoodSet.Code, recGoodSet.Body.String())
	}

	// 4. Create 6 Fase 6 panels (with c_kai referenced in profile & story via characterKey)
	fase6Defs := []struct {
		mode string
		skin string
		doc  map[string]interface{}
	}{
		{"profile", "x_profile", map[string]interface{}{"characterKey": "c_kai", "displayName": "Kai", "handle": "@kaipratama"}},
		{"story", "ig_story", map[string]interface{}{"characterKey": "c_kai", "caption": "Hujan di Sudirman"}},
		{"story_notes", "ig_note", map[string]interface{}{"notes": []map[string]interface{}{{"id": "n1", "name": "Kai", "note": "Butuh kopi"}}}},
		{"live", "tiktok_live", map[string]interface{}{"hostName": "Kai", "liveComments": []map[string]interface{}{{"id": "c1", "name": "Fan", "text": "Halo kak!"}}}},
		{"inbox", "imessage_inbox", map[string]interface{}{"inboxRows": []map[string]interface{}{{"id": "r1", "name": "Sena", "preview": "Dimana?", "unreadCount": 2}}}},
		{"corpo", "gmail_thread", map[string]interface{}{"subject": "[RAHASIA] Tender", "emails": []map[string]interface{}{{"id": "e1", "senderName": "HRD", "body": "Mohon dicek."}}}},
	}
	var createdUIDs []string
	var docHashes []string
	for _, p := range fase6Defs {
		recP := doReq(http.MethodPost, "/api/v1/author/episodes/101/panels", 42, "author", map[string]interface{}{
			"mode":     p.mode,
			"skin":     p.skin,
			"doc_json": p.doc,
		}, "", nil)
		if recP.Code != http.StatusCreated {
			t.Fatalf("create panel %s/%s = %d body=%s", p.mode, p.skin, recP.Code, recP.Body.String())
		}
		var out struct {
			Data struct {
				Panel struct {
					PanelUID string `json:"panel_uid"`
					DocHash  string `json:"doc_hash"`
				} `json:"panel"`
			} `json:"data"`
		}
		_ = json.Unmarshal(recP.Body.Bytes(), &out)
		createdUIDs = append(createdUIDs, out.Data.Panel.PanelUID)
		docHashes = append(docHashes, out.Data.Panel.DocHash)
	}

	// 5. Render-upload all 6 1080x1350 PNG slides via multipart controller -> syncs cnt_pages
	for i, uid := range createdUIDs {
		var mp bytes.Buffer
		mw := multipart.NewWriter(&mp)
		_ = mw.WriteField("doc_hash", docHashes[i])
		fw, _ := mw.CreateFormFile("file", "slide.png")
		_, _ = fw.Write(makeE2EPNG(t, 1080, 1350, uint8(10+i*12)))
		_ = mw.Close()
		recUp := doReq(http.MethodPost, "/api/v1/author/panels/"+uid+"/render-upload", 42, "author", nil, mw.FormDataContentType(), mp.Bytes())
		if recUp.Code != http.StatusOK {
			t.Fatalf("render-upload %s = %d body=%s", uid, recUp.Code, recUp.Body.String())
		}
	}

	// 6. Direct photo upload batch enforces allowed prefix & uploads valid 7th slide
	recBadBatch := doReq(http.MethodPost, "/api/v1/author/episodes/101/panels/upload-slides", 42, "author", map[string]interface{}{
		"items": []map[string]interface{}{
			{"r2_key": "evil/../hack.webp", "width": 1080, "height": 1350, "mime_type": "image/webp"},
		},
	}, "", nil)
	if recBadBatch.Code != http.StatusUnprocessableEntity {
		t.Fatalf("traversal upload-slides = %d, want 422", recBadBatch.Code)
	}
	s3.mu.Lock()
	s3.objects["episodes/101/foto-7.png"] = makeE2EPNG(t, 1080, 1350, 99)
	s3.types["episodes/101/foto-7.png"] = "image/png"
	s3.mu.Unlock()
	recBatch := doReq(http.MethodPost, "/api/v1/author/episodes/101/panels/upload-slides", 42, "author", map[string]interface{}{
		"items": []map[string]interface{}{
			{"r2_key": "episodes/101/foto-7.png", "width": 1080, "height": 1350, "mime_type": "image/png"},
		},
	}, "", nil)
	if recBatch.Code != http.StatusCreated {
		t.Fatalf("upload-slides = %d body=%s", recBatch.Code, recBatch.Body.String())
	}

	// 7. Export episode ZIP returns all 7 slides & performs ZERO R2 writes
	putsBeforeZip := s3.puts
	recZip := doReq(http.MethodGet, "/api/v1/author/episodes/101/export-zip", 42, "author", nil, "", nil)
	if recZip.Code != http.StatusOK {
		t.Fatalf("export-zip = %d body=%s", recZip.Code, recZip.Body.String())
	}
	if s3.puts != putsBeforeZip {
		t.Fatalf("export-zip performed unexpected R2 PUTs: +%d", s3.puts-putsBeforeZip)
	}
	zr, err := zip.NewReader(bytes.NewReader(recZip.Body.Bytes()), int64(recZip.Body.Len()))
	if err != nil || len(zr.File) != 7 {
		t.Fatalf("expected 7 slides inside ZIP, got count=%d err=%v", len(zr.File), err)
	}

	// 8. Reader reads free Ep101 -> top-level pages carousel with 7 unified slides
	recRead := doReq(http.MethodGet, "/api/v1/reader/series/10/episodes/101", 77, "reader", nil, "", nil)
	if recRead.Code != http.StatusOK {
		t.Fatalf("ReadEpisodeNested 101 = %d body=%s", recRead.Code, recRead.Body.String())
	}
	var readResp struct {
		Data struct {
			Locked bool          `json:"locked"`
			AuType string        `json:"au_type"`
			Pages  []models.Page `json:"pages"`
		} `json:"data"`
	}
	_ = json.Unmarshal(recRead.Body.Bytes(), &readResp)
	if readResp.Data.Locked || readResp.Data.AuType != "classic" || len(readResp.Data.Pages) != 7 {
		t.Fatalf("unexpected reader carousel payload: locked=%v au=%s pages=%d", readResp.Data.Locked, readResp.Data.AuType, len(readResp.Data.Pages))
	}

	// 9. Reader reads paywalled Ep103 -> locked: true, zero top-level pages, <=1 preview page
	recLocked := doReq(http.MethodGet, "/api/v1/reader/series/10/episodes/103", 77, "reader", nil, "", nil)
	if recLocked.Code != http.StatusOK {
		t.Fatalf("ReadEpisodeNested 103 = %d body=%s", recLocked.Code, recLocked.Body.String())
	}
	var lockedResp struct {
		Data struct {
			Locked       bool          `json:"locked"`
			Pages        []models.Page `json:"pages"`
			PreviewPages []models.Page `json:"preview_pages"`
		} `json:"data"`
	}
	_ = json.Unmarshal(recLocked.Body.Bytes(), &lockedResp)
	if !lockedResp.Data.Locked || len(lockedResp.Data.Pages) != 0 || len(lockedResp.Data.PreviewPages) > 1 {
		t.Fatalf("paywall leak on Ep103: locked=%v pages=%d preview=%d", lockedResp.Data.Locked, len(lockedResp.Data.Pages), len(lockedResp.Data.PreviewPages))
	}

	// 10. Per-panel Bookmark & Comment XSS sanitization + PII redaction
	targetPanelUID := createdUIDs[0]
	if recBM := doReq(http.MethodPost, "/api/v1/reader/panels/"+targetPanelUID+"/bookmark", 77, "reader", nil, "", nil); recBM.Code != http.StatusOK {
		t.Fatalf("bookmark panel = %d body=%s", recBM.Code, recBM.Body.String())
	}
	recListBM := doReq(http.MethodGet, "/api/v1/reader/bookmarks/panels?series_id=10", 77, "reader", nil, "", nil)
	if recListBM.Code != http.StatusOK || !strings.Contains(recListBM.Body.String(), targetPanelUID) {
		t.Fatalf("list panel bookmarks = %d body=%s", recListBM.Code, recListBM.Body.String())
	}

	recCmt := doReq(http.MethodPost, "/api/v1/reader/panels/"+targetPanelUID+"/comments", 77, "reader", map[string]string{
		"body": `<script>alert("xss")</script><b>Adegan</b> profil ini keren!`,
	}, "", nil)
	if recCmt.Code != http.StatusCreated {
		t.Fatalf("create panel comment = %d body=%s", recCmt.Code, recCmt.Body.String())
	}
	rawCmt := recCmt.Body.String()
	if strings.Contains(rawCmt, "<script>") || strings.Contains(rawCmt, "hidden-pii@example.com") || strings.Contains(rawCmt, "hashed-password") {
		t.Fatalf("XSS or PII leaked in panel comment response: %s", rawCmt)
	}
	if !strings.Contains(rawCmt, "Adegan profil ini keren!") {
		t.Fatalf("expected clean plain text comment body, got: %s", rawCmt)
	}

	// 11. Masterlist returns published parts & Live Cast while hiding draft Ep102
	recML := doReq(http.MethodGet, "/api/v1/reader/series/au-fase6/masterlist", 0, "reader", nil, "", nil)
	if recML.Code != http.StatusOK {
		t.Fatalf("masterlist = %d body=%s", recML.Code, recML.Body.String())
	}
	mlBody := recML.Body.String()
	if strings.Contains(mlBody, "Part 2: Rahasia (Draft)") || !strings.Contains(mlBody, "Part 1: Awalan") || !strings.Contains(mlBody, "Kai Pratama") {
		t.Fatalf("masterlist draft filter or cast mismatch: %s", mlBody)
	}

	// 12. Live-Linked Cast edit marks referencing profile & story panels stale & blocks re-publish
	recUpdCast := doReq(http.MethodPut, "/api/v1/author/series/10/classic-characters/c_kai", 42, "author", map[string]interface{}{
		"char_key":     "c_kai",
		"display_name": "Kaiandra Pratama",
	}, "", nil)
	if recUpdCast.Code != http.StatusOK {
		t.Fatalf("update cast = %d body=%s", recUpdCast.Code, recUpdCast.Body.String())
	}
	var updOut struct {
		Data struct {
			StalePanelUIDs []string `json:"stale_panel_uids"`
		} `json:"data"`
	}
	_ = json.Unmarshal(recUpdCast.Body.Bytes(), &updOut)
	if len(updOut.Data.StalePanelUIDs) != 2 {
		t.Fatalf("expected 2 stale panels (profile & story referencing c_kai), got %d (%v)", len(updOut.Data.StalePanelUIDs), updOut.Data.StalePanelUIDs)
	}

	epRepo.mu.Lock()
	epRepo.eps[101].Status = "draft"
	epRepo.mu.Unlock()

	pubErr := epSvc.Publish(101, 42)
	var appErr *errorhandler.AppError
	if !errors.As(pubErr, &appErr) || appErr.Code != 422 {
		t.Fatalf("expected Publish guard 422 to block episode with stale rendered panels, got err=%v", pubErr)
	}
}
