package services

import (
	"context"
	"testing"

	"aureader/backend/models"
	"aureader/backend/repositories"
)

func TestClassicFase4AssetBankAndUploadSlides(t *testing.T) {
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
		series: &models.Series{ID: 10, AuthorID: 42, Title: "AU Classic Fase 4", AuType: "classic", Status: "draft"},
	}

	svc := NewClassicStudioService(studioRepo, seriesRepo, epRepo, mediaRepo, storage)

	// 1. Uploading identical image twice to Series Asset Bank stores only 1 object in R2 (SHA-256 dedup).
	imgBytes := makeSlidePNG(t, 640, 800, 55)
	a1, err := svc.UploadSeriesAsset(ctx, 10, 42, "scene", nil, "Stasiun Hujan", "stasiun.png", "image/png", imgBytes)
	if err != nil {
		t.Fatalf("UploadSeriesAsset 1: %v", err)
	}
	a2, err := svc.UploadSeriesAsset(ctx, 10, 42, "prop", nil, "Payung", "payung.png", "image/png", imgBytes)
	if err != nil {
		t.Fatalf("UploadSeriesAsset 2: %v", err)
	}
	if a1.R2Key != a2.R2Key {
		t.Fatalf("expected SHA-256 deduplicated R2Key, got %q != %q", a1.R2Key, a2.R2Key)
	}
	if s3.puts != 1 {
		t.Fatalf("expected exactly 1 S3 put across 2 duplicate assets, got %d", s3.puts)
	}

	// 2. List filter & cross-series IDOR protection on delete
	scenes, err := svc.ListSeriesAssets(ctx, 10, 42, "scene")
	if err != nil || len(scenes) != 1 || scenes[0].ID != a1.ID {
		t.Fatalf("ListSeriesAssets filtered got=%v err=%v", scenes, err)
	}
	if err := svc.DeleteSeriesAsset(ctx, 999, 42, a1.ID); err == nil {
		t.Fatal("expected delete from wrong series ID to fail")
	}
	if err := svc.DeleteSeriesAsset(ctx, 10, 777, a1.ID); err == nil {
		t.Fatal("expected delete from non-owner user to fail")
	}
	if err := svc.DeleteSeriesAsset(ctx, 10, 42, a1.ID); err != nil {
		t.Fatalf("DeleteSeriesAsset owner: %v", err)
	}

	// 3. Reject unsafe keys in UploadEpisodeSlides
	if _, err := svc.UploadEpisodeSlides(ctx, 101, 42, []UploadSlideInput{
		{R2Key: "../secret.png"},
	}); err == nil {
		t.Fatal("expected path traversal key to fail")
	}
	if _, err := svc.UploadEpisodeSlides(ctx, 101, 42, []UploadSlideInput{
		{R2Key: "https://evil.example/a.png"},
	}); err == nil {
		t.Fatal("expected external URL key to fail")
	}

	// 4. Valid UploadEpisodeSlides creates unified classic_panels (source_kind='upload') + cnt_pages 1:1
	//    and increments shared asset ref_count so deleting a2 does not drop ref_count to zero.
	panels, err := svc.UploadEpisodeSlides(ctx, 101, 42, []UploadSlideInput{
		{R2Key: a2.R2Key, Width: 1080, Height: 1350, MimeType: "image/png", Caption: "Slide cepat 1", Effect: "flashback_sepia"},
	})
	if err != nil {
		t.Fatalf("UploadEpisodeSlides valid: %v", err)
	}
	if len(panels) != 1 || panels[0].SourceKind != "upload" || panels[0].Skin != "upload_image" || panels[0].PageID == nil {
		t.Fatalf("unexpected uploaded slide panel: %+v", panels)
	}
	if err := svc.DeleteSeriesAsset(ctx, 10, 42, a2.ID); err != nil {
		t.Fatalf("DeleteSeriesAsset a2: %v", err)
	}
	mediaObj, _ := mediaRepo.FindByKey(ctx, a2.R2Key)
	if mediaObj == nil || mediaObj.Status != models.MediaStatusActive || mediaObj.RefCount < 1 {
		t.Fatalf("expected shared asset key to remain active with RefCount>=1 while slide uses it, got %+v", mediaObj)
	}
	pages := studioRepo.SnapshotPages(101)
	if len(pages) != 1 || pages[0].PanelUID == nil || *pages[0].PanelUID != panels[0].PanelUID {
		t.Fatalf("expected 1:1 synced cnt_pages row, got %+v", pages)
	}
}

