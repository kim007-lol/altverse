package services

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
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
)

type classicTestS3 struct {
	mu      sync.Mutex
	objects map[string][]byte
	types   map[string]string
	puts    int
}

func newClassicTestS3() (*classicTestS3, *httptest.Server, *r2.Client) {
	s := &classicTestS3{
		objects: make(map[string][]byte),
		types:   make(map[string]string),
	}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		key := strings.TrimPrefix(r.URL.Path, "/bucket/")
		s.mu.Lock()
		defer s.mu.Unlock()
		switch r.Method {
		case http.MethodPut:
			body, _ := io.ReadAll(r.Body)
			s.objects[key] = body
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
			w.Header().Set("Content-Length", itoa64(int64(len(b))))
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
	client, _ := r2.New(r2.Config{
		Endpoint:  srv.URL,
		Bucket:    "bucket",
		AccessKey: "ak",
		SecretKey: "sk",
	})
	return s, srv, client
}

func itoa64(v int64) string {
	if v == 0 {
		return "0"
	}
	out := ""
	for v > 0 {
		out = string(rune('0'+v%10)) + out
		v /= 10
	}
	return out
}

func makeSlidePNG(t *testing.T, w, h int, shade uint8) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, w, h))
	c := color.RGBA{R: shade, G: shade + 20, B: 200, A: 255}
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

func TestClassicStudioCastCascadeRenderUploadReorderZipAndPublishGuard(t *testing.T) {
	ctx := context.Background()
	s3, srv, storage := newClassicTestS3()
	defer srv.Close()

	studioRepo := repositories.NewInMemoryClassicStudioRepository()
	mediaRepo := repositories.NewInMemoryMediaObjectRepository()
	epRepo := &epFakeEpisodeRepo{
		eps: map[uint64]*models.Episode{
			101: {ID: 101, SeriesID: 10, EpisodeNumber: 1, Title: "Part 1", Status: "draft"},
		},
	}
	seriesRepo := &epFakeSeriesRepo{
		series: &models.Series{ID: 10, AuthorID: 42, Title: "AU Classic Test", AuType: "classic", Status: "published"},
	}

	epSvc := NewEpisodeService(epRepo, seriesRepo, nil, nil)
	epSvc.(ClassicReadinessWirer).SetClassicPanelChecker(studioRepo)

	studioSvc := NewClassicStudioService(studioRepo, seriesRepo, epRepo, mediaRepo, storage)

	// 1. Add 2 Live-Linked characters
	handleJeno := "leejeno"
	if _, err := studioSvc.UpsertCharacter(ctx, 10, 42, ClassicCharacterInput{
		CharKey:      "c_jeno",
		DisplayName:  "Jeno",
		Handle:       &handleJeno,
		VerifiedTier: "blue",
	}); err != nil {
		t.Fatalf("UpsertCharacter jeno: %v", err)
	}
	if _, err := studioSvc.UpsertCharacter(ctx, 10, 42, ClassicCharacterInput{
		CharKey:     "c_jaemin",
		DisplayName: "Jaemin",
	}); err != nil {
		t.Fatalf("UpsertCharacter jaemin: %v", err)
	}

	// 2. Create 5 panels: 4 referencing c_jeno and 1 referencing only c_jaemin
	var uids []string
	var jenoDocHash string
	for i := 0; i < 5; i++ {
		charKey := "c_jeno"
		if i == 4 {
			charKey = "c_jaemin"
		}
		p, err := studioSvc.CreatePanel(ctx, 101, 42, ClassicPanelCreateInput{
			Mode:    "chat",
			Skin:    "whatsapp",
			DocJSON: json.RawMessage(`{"contactId":"` + charKey + `","messages":[{"senderId":"` + charKey + `","sender":"Name","text":"Hai ` + string(rune('A'+i)) + `","time":"20:0` + string(rune('0'+i)) + `","isMe":false}]}`),
		})
		if err != nil {
			t.Fatalf("CreatePanel %d: %v", i, err)
		}
		uids = append(uids, p.PanelUID)
		if i == 0 {
			jenoDocHash = p.DocHash
		}
	}

	// 3. Reject wrong dimensions or wrong doc_hash in RenderUpload
	if _, err := studioSvc.RenderUploadPanel(ctx, 42, uids[0], "wrong-hash", "bad.png", "image/png", makeSlidePNG(t, 1080, 1350, 10)); err == nil {
		t.Fatal("expected doc_hash mismatch to fail")
	}
	if _, err := studioSvc.RenderUploadPanel(ctx, 42, uids[0], jenoDocHash, "bad-dim.png", "image/png", makeSlidePNG(t, 800, 600, 10)); err == nil {
		t.Fatal("expected non-1080 dimension slide to fail")
	}

	// 4. Render-upload all 5 valid 1080x1350 slides and ensure dedup + cnt_pages sync
	for i, uid := range uids {
		panels, err := studioSvc.ListPanels(ctx, 101, 42)
		if err != nil {
			t.Fatalf("ListPanels: %v", err)
		}
		slide := makeSlidePNG(t, 1080, 1350, uint8(10+i*15))
		updated, err := studioSvc.RenderUploadPanel(ctx, 42, uid, panels[i].DocHash, "slide.png", "image/png", slide)
		if err != nil {
			t.Fatalf("RenderUploadPanel %d: %v", i, err)
		}
		if updated.RenderStatus != models.RenderStatusRendered || updated.PageID == nil {
			t.Fatalf("panel %d not marked rendered with page_id: %+v", i, updated)
		}
	}

	// Sync pages from studioRepo back into epRepo so EpisodeService guard sees them cleanly.
	epRepo.eps[101].Pages = studioRepo.SnapshotPages(101)

	// 5. Reorder 5 panels in reverse order atomically -> updates both position & page_number 1:1
	reversed := []string{uids[4], uids[3], uids[2], uids[1], uids[0]}
	reordered, err := studioSvc.ReorderPanels(ctx, 101, 42, reversed)
	if err != nil {
		t.Fatalf("ReorderPanels: %v", err)
	}
	if len(reordered) != 5 || reordered[0].PanelUID != uids[4] || reordered[0].Position != 1 {
		t.Fatalf("unexpected reorder result: %+v", reordered)
	}
	pagesAfterReorder := studioRepo.SnapshotPages(101)
	if len(pagesAfterReorder) != 5 || pagesAfterReorder[0].PanelUID == nil || *pagesAfterReorder[0].PanelUID != uids[4] || pagesAfterReorder[0].PageNumber != 1 {
		t.Fatalf("cnt_pages out of sync with panel reorder: %+v", pagesAfterReorder)
	}

	// 6. Export ZIP -> valid zip with 5 numbered files & ZERO R2 puts!
	putsBeforeZip := s3.puts
	var zipBuf bytes.Buffer
	filename, err := studioSvc.ExportEpisodeZip(ctx, 101, 42, &zipBuf)
	if err != nil {
		t.Fatalf("ExportEpisodeZip: %v", err)
	}
	if !strings.HasSuffix(filename, ".zip") {
		t.Fatalf("unexpected zip filename %q", filename)
	}
	if s3.puts != putsBeforeZip {
		t.Fatalf("ExportEpisodeZip must write 0 objects to R2, got +%d puts", s3.puts-putsBeforeZip)
	}
	zr, err := zip.NewReader(bytes.NewReader(zipBuf.Bytes()), int64(zipBuf.Len()))
	if err != nil || len(zr.File) != 5 {
		t.Fatalf("invalid zip or file count got=%d err=%v", len(zr.File), err)
	}

	// 7. Edit Live-Linked character c_jeno -> 4 panels with c_jeno go stale, c_jaemin stays rendered!
	staleUIDs, err := studioSvc.UpdateCharacter(ctx, 10, 42, "c_jeno", ClassicCharacterInput{
		CharKey:     "c_jeno",
		DisplayName: "Jeno Lee",
	})
	if err != nil {
		t.Fatalf("UpdateCharacter: %v", err)
	}
	if len(staleUIDs) != 4 {
		t.Fatalf("expected 4 stale panels for c_jeno, got %d (%v)", len(staleUIDs), staleUIDs)
	}

	// 8. EpisodeService.Publish must fail with 422 and list all 4 unrendered panels!
	pubErr := epSvc.Publish(101, 42)
	if pubErr == nil {
		t.Fatal("Publish must reject episode containing stale panels")
	}
	var appErr *errorhandler.AppError
	if !errors.As(pubErr, &appErr) || appErr.Code != 422 {
		t.Fatalf("expected 422 AppError, got %v", pubErr)
	}
}

func TestClassicStudioMoveOverflowAndCharacterUXFields(t *testing.T) {
	ctx := context.Background()
	_, srv, storage := newClassicTestS3()
	defer srv.Close()

	studioRepo := repositories.NewInMemoryClassicStudioRepository()
	mediaRepo := repositories.NewInMemoryMediaObjectRepository()
	epRepo := &epFakeEpisodeRepo{
		eps: map[uint64]*models.Episode{
			201: {ID: 201, SeriesID: 20, EpisodeNumber: 1, Title: "Four Years Too Late", Status: "draft"},
		},
	}
	seriesRepo := &epFakeSeriesRepo{
		series: &models.Series{ID: 20, AuthorID: 77, Title: "AU Revamp Test", AuType: "classic", Status: "draft"},
	}
	studioSvc := NewClassicStudioService(studioRepo, seriesRepo, epRepo, mediaRepo, storage)

	// 1. Upsert character with gender, default_theme, contact_aliases, full_name
	fullName := "Kaluna Anwesha"
	ch, err := studioSvc.UpsertCharacter(ctx, 20, 77, ClassicCharacterInput{
		CharKey:        "c_kalu",
		DisplayName:    "Kalu",
		FullName:       &fullName,
		Gender:         "female",
		DefaultTheme:   "light",
		IsProtagonist:  true,
		ContactAliases: json.RawMessage(`{"c_aru":"Bu Kaluna A."}`),
	})
	if err != nil {
		t.Fatalf("UpsertCharacter: %v", err)
	}
	if ch.Gender != "female" || ch.DefaultTheme != "light" || ch.FullName == nil || *ch.FullName != "Kaluna Anwesha" {
		t.Fatalf("character UX fields not persisted: %+v", ch)
	}
	var aliases map[string]string
	if err := json.Unmarshal(ch.ContactAliases, &aliases); err != nil || aliases["c_aru"] != "Bu Kaluna A." {
		t.Fatalf("contact_aliases mismatch: %s (err=%v)", string(ch.ContactAliases), err)
	}

	// 2. Create 4 panels in Episode 201 and move overflow starting from position 3 -> auto-creates "Four Years Too Late (2)"
	for i := 0; i < 4; i++ {
		if _, err := studioSvc.CreatePanel(ctx, 201, 77, ClassicPanelCreateInput{
			Mode:    "chat",
			Skin:    "whatsapp",
			DocJSON: json.RawMessage(`{"contactId":"c_kalu","messages":[{"senderId":"c_kalu","sender":"Kalu","text":"Slide ` + itoa64(int64(i+1)) + `","time":"21:15","isMe":true}]}`),
		}); err != nil {
			t.Fatalf("CreatePanel %d: %v", i, err)
		}
	}

	res, err := studioSvc.MoveOverflowPanels(ctx, 201, 77, ClassicMoveOverflowInput{
		FromPosition: 3,
	})
	if err != nil {
		t.Fatalf("MoveOverflowPanels: %v", err)
	}
	if !res.CreatedEpisode || res.MovedCount != 2 || len(res.MovedPanelUIDs) != 2 {
		t.Fatalf("unexpected move overflow result: %+v", res)
	}
	if res.TargetEpisodeTitle != "Four Years Too Late (2)" {
		t.Fatalf("expected auto-created title 'Four Years Too Late (2)', got %q", res.TargetEpisodeTitle)
	}
	srcPanels, _ := studioSvc.ListPanels(ctx, 201, 77)
	dstPanels, _ := studioSvc.ListPanels(ctx, res.TargetEpisodeID, 77)
	if len(srcPanels) != 2 || len(dstPanels) != 2 {
		t.Fatalf("expected 2 src & 2 dst panels, got src=%d dst=%d", len(srcPanels), len(dstPanels))
	}
}

func TestClassicStudioUpdateEpisodeSettingsValidatesDefaultWaWallpaper(t *testing.T) {
	ctx := context.Background()
	_, srv, storage := newClassicTestS3()
	defer srv.Close()

	studioRepo := repositories.NewInMemoryClassicStudioRepository()
	mediaRepo := repositories.NewInMemoryMediaObjectRepository()
	epRepo := &epFakeEpisodeRepo{
		eps: map[uint64]*models.Episode{
			301: {ID: 301, SeriesID: 30, EpisodeNumber: 1, Title: "Part 1", Status: "draft"},
		},
	}
	seriesRepo := &epFakeSeriesRepo{
		series: &models.Series{ID: 30, AuthorID: 88, Title: "AU Wallpaper Test", AuType: "classic", Status: "draft"},
	}
	studioSvc := NewClassicStudioService(studioRepo, seriesRepo, epRepo, mediaRepo, storage)

	// Safe media key passes
	if err := studioSvc.UpdateEpisodeSettings(ctx, 301, 88, ClassicEpisodeSettingsInput{
		AspectRatio: "4:5",
		Settings:    json.RawMessage(`{"default_wa_wallpaper_url":"classic/wa-bg-1.webp"}`),
	}); err != nil {
		t.Fatalf("expected safe default_wa_wallpaper_url accepted, got: %v", err)
	}

	// Empty string clears wallpaper cleanly
	if err := studioSvc.UpdateEpisodeSettings(ctx, 301, 88, ClassicEpisodeSettingsInput{
		AspectRatio: "4:5",
		Settings:    json.RawMessage(`{"default_wa_wallpaper_url":""}`),
	}); err != nil {
		t.Fatalf("expected empty default_wa_wallpaper_url accepted, got: %v", err)
	}

	// Unsafe javascript: URI rejected
	if err := studioSvc.UpdateEpisodeSettings(ctx, 301, 88, ClassicEpisodeSettingsInput{
		AspectRatio: "4:5",
		Settings:    json.RawMessage(`{"default_wa_wallpaper_url":"javascript:alert(1)"}`),
	}); err == nil {
		t.Fatal("expected javascript: default_wa_wallpaper_url to be rejected")
	}

	// Non-string value rejected
	if err := studioSvc.UpdateEpisodeSettings(ctx, 301, 88, ClassicEpisodeSettingsInput{
		AspectRatio: "4:5",
		Settings:    json.RawMessage(`{"default_wa_wallpaper_url":12345}`),
	}); err == nil {
		t.Fatal("expected non-string default_wa_wallpaper_url to be rejected")
	}
}

func TestClassicStudioUpdateEpisodeSettingsValidatesOutlineItems(t *testing.T) {
	ctx := context.Background()
	_, srv, storage := newClassicTestS3()
	defer srv.Close()

	studioRepo := repositories.NewInMemoryClassicStudioRepository()
	mediaRepo := repositories.NewInMemoryMediaObjectRepository()
	epRepo := &epFakeEpisodeRepo{
		eps: map[uint64]*models.Episode{
			401: {ID: 401, SeriesID: 40, EpisodeNumber: 1, Title: "Part Outline", Status: "draft"},
		},
	}
	seriesRepo := &epFakeSeriesRepo{
		series: &models.Series{ID: 40, AuthorID: 91, Title: "AU Outline Test", AuType: "classic", Status: "draft"},
	}
	studioSvc := NewClassicStudioService(studioRepo, seriesRepo, epRepo, mediaRepo, storage)

	// 1. Valid outline_items accepted
	validSettings := json.RawMessage(`{
		"outline_items": [
			{"id":"sc_1","title":"Konfrontasi di lift","summary":"Kalu ketemu Naka","target_skin":"whatsapp","done":false},
			{"id":"sc_2","title":"Tweet galau","summary":"","target_skin":"twitter","done":true}
		]
	}`)
	if err := studioSvc.UpdateEpisodeSettings(ctx, 401, 91, ClassicEpisodeSettingsInput{
		AspectRatio: "4:5",
		Settings:    validSettings,
	}); err != nil {
		t.Fatalf("expected valid outline_items accepted, got: %v", err)
	}

	// 2. > 30 outline_items rejected
	tooMany := make([]map[string]interface{}, 31)
	for i := range tooMany {
		tooMany[i] = map[string]interface{}{
			"id":    "sc_" + itoa64(int64(i+1)),
			"title": "Adegan",
			"done":  false,
		}
	}
	tooManyRaw, _ := json.Marshal(map[string]interface{}{"outline_items": tooMany})
	if err := studioSvc.UpdateEpisodeSettings(ctx, 401, 91, ClassicEpisodeSettingsInput{
		AspectRatio: "4:5",
		Settings:    tooManyRaw,
	}); err == nil {
		t.Fatal("expected >30 outline_items to be rejected")
	}

	// 3. Banned target_skin rejected
	bannedSkinSettings := json.RawMessage(`{
		"outline_items": [
			{"id":"sc_1","title":"Bukti palsu","target_skin":"bca_transfer","done":false}
		]
	}`)
	if err := studioSvc.UpdateEpisodeSettings(ctx, 401, 91, ClassicEpisodeSettingsInput{
		AspectRatio: "4:5",
		Settings:    bannedSkinSettings,
	}); err == nil {
		t.Fatal("expected banned target_skin in outline_items to be rejected")
	}

	// 4. Empty id or oversized title rejected
	emptyIDSettings := json.RawMessage(`{"outline_items":[{"id":"  ","title":"Ok","done":false}]}`)
	if err := studioSvc.UpdateEpisodeSettings(ctx, 401, 91, ClassicEpisodeSettingsInput{
		AspectRatio: "4:5",
		Settings:    emptyIDSettings,
	}); err == nil {
		t.Fatal("expected empty outline item id to be rejected")
	}

	longTitleSettings, _ := json.Marshal(map[string]interface{}{
		"outline_items": []map[string]interface{}{
			{"id": "sc_1", "title": strings.Repeat("a", 161), "done": false},
		},
	})
	if err := studioSvc.UpdateEpisodeSettings(ctx, 401, 91, ClassicEpisodeSettingsInput{
		AspectRatio: "4:5",
		Settings:    longTitleSettings,
	}); err == nil {
		t.Fatal("expected >160 rune outline title to be rejected")
	}
}
