package services

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"testing"

	"aureader/backend/models"
	"aureader/backend/repositories"
)

func TestClassicBackupExportAndRestoreAppendReplaceAndGuards(t *testing.T) {
	ctx := context.Background()
	_, srv, storage := newClassicTestS3()
	defer srv.Close()

	studioRepo := repositories.NewInMemoryClassicStudioRepository()
	mediaRepo := repositories.NewInMemoryMediaObjectRepository()
	epRepo := &epFakeEpisodeRepo{
		eps: map[uint64]*models.Episode{
			501: {ID: 501, SeriesID: 50, EpisodeNumber: 1, Title: "Bab Pertama", Status: "draft"},
			502: {ID: 502, SeriesID: 50, EpisodeNumber: 2, Title: "Bab Kedua", Status: "draft"},
		},
	}
	seriesRepo := &epFakeSeriesRepo{
		series: &models.Series{ID: 50, AuthorID: 77, Title: "AU Backup Test", AuType: "classic", Status: "draft"},
	}

	studioSvc := NewClassicStudioService(studioRepo, seriesRepo, epRepo, mediaRepo, storage)
	backupSvc := studioSvc.(ClassicBackupService)

	// Seed character + 2 rendered panels in ep 501
	_, err := studioSvc.UpsertCharacter(ctx, 50, 77, ClassicCharacterInput{
		CharKey:     "c_naka",
		DisplayName: "Naka",
		Gender:      "male",
	})
	if err != nil {
		t.Fatalf("UpsertCharacter: %v", err)
	}
	p1, err := studioSvc.CreatePanel(ctx, 501, 77, ClassicPanelCreateInput{
		Mode:    "chat",
		Skin:    "whatsapp",
		DocJSON: json.RawMessage(`{"contactId":"c_naka","messages":[{"senderId":"c_naka","sender":"Naka","text":"Halo","time":"08:00","isMe":false}]}`),
	})
	if err != nil {
		t.Fatalf("CreatePanel 1: %v", err)
	}
	p2, err := studioSvc.CreatePanel(ctx, 501, 77, ClassicPanelCreateInput{
		Mode:    "post",
		Skin:    "twitter",
		DocJSON: json.RawMessage(`{"authorId":"c_naka","text":"Tweet satu"}`),
	})
	if err != nil {
		t.Fatalf("CreatePanel 2: %v", err)
	}

	// Render panel 1 to verify render_r2_key & page_id are stripped on export
	if _, err := studioSvc.RenderUploadPanel(ctx, 77, p1.PanelUID, p1.DocHash, "s1.png", "image/png", makeSlidePNG(t, 1080, 1350, 40)); err != nil {
		t.Fatalf("RenderUploadPanel: %v", err)
	}

	// 1. Export backup
	exported, filename, err := backupSvc.ExportEpisodeBackup(ctx, 501, 77)
	if err != nil {
		t.Fatalf("ExportEpisodeBackup: %v", err)
	}
	if exported.BackupVersion != 1 || exported.SeriesTitle != "AU Backup Test" || exported.EpisodeTitle != "Bab Pertama" || exported.EpisodeNumber != 1 {
		t.Fatalf("unexpected backup metadata: %+v", exported)
	}
	if len(exported.Characters) != 1 || len(exported.Panels) != 2 {
		t.Fatalf("expected 1 char & 2 panels, got chars=%d panels=%d", len(exported.Characters), len(exported.Panels))
	}
	if filename == "" {
		t.Fatal("expected non-empty filename")
	}

	rawExport, err := json.Marshal(exported)
	if err != nil {
		t.Fatalf("marshal export: %v", err)
	}
	if bytes.Contains(rawExport, []byte(p1.PanelUID)) || bytes.Contains(rawExport, []byte("render_r2_key")) || bytes.Contains(rawExport, []byte("page_id")) {
		t.Fatalf("exported backup leaked internal DB fields: %s", string(rawExport))
	}

	// 2. Restore in "append" mode into ep 502 (which already has 1 existing panel)
	existingEp2, err := studioSvc.CreatePanel(ctx, 502, 77, ClassicPanelCreateInput{
		Mode:    "narration",
		Skin:    "dark",
		DocJSON: json.RawMessage(`{"text":"Prolog lama"}`),
	})
	if err != nil {
		t.Fatalf("CreatePanel ep 502: %v", err)
	}

	resAppend, err := backupSvc.RestoreEpisodeBackup(ctx, 502, 77, rawExport, "append")
	if err != nil {
		t.Fatalf("RestoreEpisodeBackup append: %v", err)
	}
	if resAppend.Mode != "append" || resAppend.RestoredPanelsCount != 2 || len(resAppend.Panels) != 3 {
		t.Fatalf("unexpected append result: %+v", resAppend)
	}
	if resAppend.Panels[0].PanelUID != existingEp2.PanelUID {
		t.Fatal("append mode must preserve existing panel at position 1")
	}
	for _, rp := range resAppend.Panels[1:] {
		if rp.PanelUID == p1.PanelUID || rp.PanelUID == p2.PanelUID {
			t.Fatal("restored panels must get fresh unique panel_uids")
		}
		if rp.RenderStatus != models.RenderStatusPending || rp.PageID != nil || rp.RenderR2Key != nil {
			t.Fatalf("restored panel must be pending with no render_r2_key/page_id: %+v", rp)
		}
	}

	// 3. Restore in "replace" mode replaces all panels in ep 502
	resReplace, err := backupSvc.RestoreEpisodeBackup(ctx, 502, 77, rawExport, "replace")
	if err != nil {
		t.Fatalf("RestoreEpisodeBackup replace: %v", err)
	}
	if resReplace.Mode != "replace" || resReplace.RestoredPanelsCount != 2 || len(resReplace.Panels) != 2 {
		t.Fatalf("unexpected replace result: %+v", resReplace)
	}
	if resReplace.Panels[0].Position != 1 || resReplace.Panels[1].Position != 2 {
		t.Fatalf("unexpected positions after replace: %+v", resReplace.Panels)
	}

	// 4. Guard tests: oversized > 5MB, wrong version, banned skin, XSS javascript:, illegal R2 path, invalid mode
	oversized := bytes.Repeat([]byte(" "), ClassicBackupMaxBytes+10)
	if _, err := backupSvc.RestoreEpisodeBackup(ctx, 502, 77, oversized, "append"); err == nil {
		t.Fatal("expected >5MB payload rejected")
	}

	wrongVersion := []byte(`{"backup_version":2,"panels":[],"characters":[]}`)
	if _, err := backupSvc.RestoreEpisodeBackup(ctx, 502, 77, wrongVersion, "append"); err == nil {
		t.Fatal("expected backup_version != 1 rejected")
	}

	if _, err := backupSvc.RestoreEpisodeBackup(ctx, 502, 77, rawExport, "overwrite"); err == nil {
		t.Fatal("expected invalid restoreMode rejected")
	}

	// Banned skin in 2nd panel must reject ENTIRE restore with ZERO mutations!
	bannedBackup := []byte(`{
		"backup_version": 1,
		"characters": [{"char_key":"c_bad","display_name":"Bad"}],
		"panels": [
			{"mode":"chat","skin":"whatsapp","source_kind":"studio","doc_json":{"text":"Safe"}},
			{"mode":"chat","skin":"bca_transfer","source_kind":"studio","doc_json":{"text":"Fake receipt"}}
		]
	}`)
	if _, err := backupSvc.RestoreEpisodeBackup(ctx, 502, 77, bannedBackup, "replace"); err == nil {
		t.Fatal("expected banned skin backup rejected")
	}
	// Verify zero mutation happened to ep 502 panels or series 50 characters
	panelsAfterFail, _ := studioSvc.ListPanels(ctx, 502, 77)
	charsAfterFail, _ := studioSvc.ListCharacters(ctx, 50, 77)
	if len(panelsAfterFail) != 2 || len(charsAfterFail) != 1 {
		t.Fatalf("failed validation must leave state untouched, got panels=%d chars=%d", len(panelsAfterFail), len(charsAfterFail))
	}

	// javascript: URL & data:image/svg & illegal R2 path rejected
	xssPayloads := []string{
		`{"backup_version":1,"panels":[{"mode":"image","skin":"upload_image","doc_json":{"imageUrl":"javascript:alert(1)"}}]}`,
		`{"backup_version":1,"panels":[{"mode":"image","skin":"upload_image","doc_json":{"imageUrl":"data:image/svg+xml;base64,PHN2Zz48L3N2Zz4="}}]}`,
		`{"backup_version":1,"panels":[{"mode":"image","skin":"upload_image","doc_json":{"imageUrl":"proofs/secret-slip.png"}}]}`,
	}
	for idx, raw := range xssPayloads {
		if _, err := backupSvc.RestoreEpisodeBackup(ctx, 502, 77, []byte(raw), "append"); err == nil {
			t.Fatalf("expected malicious backup payload #%d rejected", idx)
		}
	}

	// 5. Atomic rollback when repository transaction fails mid-flight
	studioRepo.RestoreFailHook = func() error {
		return errors.New("simulated db failure mid-tx")
	}
	defer func() { studioRepo.RestoreFailHook = nil }()

	beforePanels, _ := studioSvc.ListPanels(ctx, 502, 77)
	if _, err := backupSvc.RestoreEpisodeBackup(ctx, 502, 77, rawExport, "replace"); err == nil {
		t.Fatal("expected simulated tx failure to return error")
	}
	afterRollbackPanels, _ := studioSvc.ListPanels(ctx, 502, 77)
	if len(afterRollbackPanels) != len(beforePanels) || afterRollbackPanels[0].PanelUID != beforePanels[0].PanelUID {
		t.Fatalf("atomic rollback failed: before=%+v after=%+v", beforePanels, afterRollbackPanels)
	}
}
