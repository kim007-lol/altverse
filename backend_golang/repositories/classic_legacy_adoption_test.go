package repositories

import (
	"aureader/backend/models"
	"context"
	"database/sql/driver"
	"testing"
)

func TestClassicLegacyAdoptionMergesPendingAndRenderedPanelsWithoutLosingIdentity(t *testing.T) {
	pageID := uint64(31)
	panelID := uint64(9)
	uid := "keep-rendered-uid"
	panels := []models.ClassicPanel{{ID: 9, EpisodeID: 12, PanelUID: uid, Position: 2, PageID: &pageID, SourceKind: "studio", DocHash: "keep-doc"}, {ID: 10, EpisodeID: 12, PanelUID: "pending", Position: 3, RenderStatus: "pending"}}
	pages := []models.Page{{ID: 30, EpisodeID: 12, PageNumber: 1, ImageURL: "episodes/first.webp"}, {ID: 31, EpisodeID: 12, PageNumber: 2, ImageURL: "classic/rendered.webp", PanelID: &panelID, PanelUID: &uid}}
	plan, changed, err := classicAdoptionPlan(context.Background(), 12, panels, pages)
	if err != nil || !changed || len(plan) != 3 {
		t.Fatalf("plan = %#v changed=%v err=%v", plan, changed, err)
	}
	if !plan[0].New || plan[0].Panel.SourceKind != "upload" || plan[1].Panel.PanelUID != uid || plan[1].Panel.DocHash != "keep-doc" || plan[2].Panel.PanelUID != "pending" {
		t.Fatal("adoption lost an existing panel or document")
	}
	if plan[0].Page.ID != 30 || plan[1].Page.ID != 31 || plan[0].Page.ImageURL != "episodes/first.webp" {
		t.Fatal("reader data changed")
	}
	for i := range plan {
		plan[i].Panel.Position = i + 1
		if plan[i].New {
			plan[i].Panel.ID = uint64(100 + i)
		}
		if p := plan[i].Page; p != nil {
			p.PageNumber, p.PanelID, p.PanelUID = i+1, &plan[i].Panel.ID, &plan[i].Panel.PanelUID
			plan[i].Panel.PageID = &p.ID
		}
	}
	adoptedPanels := []models.ClassicPanel{plan[0].Panel, plan[1].Panel, plan[2].Panel}
	adoptedPages := []models.Page{*plan[0].Page, *plan[1].Page}
	retry, changed, err := classicAdoptionPlan(context.Background(), 12, adoptedPanels, adoptedPages)
	if err != nil || changed || len(retry) != 3 || retry[0].Panel.PanelUID != plan[0].Panel.PanelUID {
		t.Fatal("retry is not idempotent")
	}
}

func TestClassicLegacyAdoptionResolvesOverlappingPendingPositions(t *testing.T) {
	panels := []models.ClassicPanel{{ID: 9, PanelUID: "pending", Position: 1}}
	pages := []models.Page{{ID: 30, PageNumber: 1, ImageURL: "episodes/first.webp"}, {ID: 31, PageNumber: 2, ImageURL: "episodes/second.webp"}}
	plan, changed, err := classicAdoptionPlan(context.Background(), 12, panels, pages)
	if err != nil || !changed || len(plan) != 3 {
		t.Fatal("mixed legacy plan unavailable")
	}
	if plan[0].Page.ID != 30 || plan[1].Panel.PanelUID != "pending" || plan[2].Page.ID != 31 {
		t.Fatal("legacy reader order or pending panel was lost")
	}
}

func TestClassicLegacyAdoptionRejectsAmbiguousExistingLinks(t *testing.T) {
	id := uint64(30)
	_, _, err := classicAdoptionPlan(context.Background(), 12, []models.ClassicPanel{{ID: 1, PageID: &id}, {ID: 2, PageID: &id}}, []models.Page{{ID: 30, ImageURL: "episodes/first.webp"}})
	if err == nil {
		t.Fatal("ambiguous page link was silently reassigned")
	}
}

func classicEpisodeIdentitySteps() []episodeSQLStep {
	return []episodeSQLStep{
		{pattern: `^SELECT .* FROM "cnt_episodes" WHERE .*`, columns: []string{"id", "series_id"}, values: [][]driver.Value{{int64(12), int64(5)}}},
		{pattern: `^SELECT .* FROM "cnt_series" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(5)}}},
		{pattern: `^SELECT .* FROM "cnt_episodes" WHERE .*FOR UPDATE$`, columns: []string{"id", "series_id"}, values: [][]driver.Value{{int64(12), int64(5)}}},
	}
}

func TestClassicListAdoptsLegacyPageWithoutCopyingOrReplacingReaderRow(t *testing.T) {
	steps := []episodeSQLStep{{pattern: "^BEGIN$"}}
	steps = append(steps, classicEpisodeIdentitySteps()...)
	steps = append(steps,
		episodeSQLStep{pattern: `^SELECT .* FROM "classic_panels" WHERE .*FOR UPDATE$`, columns: []string{"id"}},
		episodeSQLStep{pattern: `^SELECT .* FROM "cnt_pages" WHERE .*FOR UPDATE$`, columns: []string{"id", "episode_id", "page_number", "image_url"}, values: [][]driver.Value{{int64(31), int64(12), int64(1), "episodes/legacy.webp"}}},
		episodeSQLStep{pattern: `^UPDATE cnt_pages SET page_number = page_number \+`, check: func(args []driver.NamedValue) {
			if args[1].Value != int64(12) {
				t.Errorf("wrong episode: %v", args)
			}
		}},
		episodeSQLStep{pattern: `^INSERT INTO "classic_panels" .*RETURNING "id"$`, columns: []string{"id"}, values: [][]driver.Value{{int64(9)}}},
		episodeSQLStep{pattern: `^UPDATE "cnt_pages" SET .* WHERE id = .*episode_id =`, check: func(args []driver.NamedValue) {
			if args[len(args)-2].Value != int64(31) || args[len(args)-1].Value != int64(12) {
				t.Errorf("replaced or re-scoped reader page: %v", args)
			}
		}},
		episodeSQLStep{pattern: `^SELECT .* FROM "classic_panels" WHERE .*ORDER BY position ASC, id ASC$`, columns: []string{"id", "episode_id", "panel_uid", "position", "source_kind", "page_id", "render_r2_key", "render_status"}, values: [][]driver.Value{{int64(9), int64(12), "stable-upload", int64(1), "upload", int64(31), "episodes/legacy.webp", "rendered"}}},
		episodeSQLStep{pattern: "^COMMIT$"},
	)
	panels, err := (&gormClassicStudioRepository{db: episodeTestDB(t, steps...)}).ListPanels(context.Background(), 12)
	if err != nil {
		t.Fatal(err)
	}
	if len(panels) != 1 || panels[0].PageID == nil || *panels[0].PageID != 31 || panels[0].RenderR2Key == nil || *panels[0].RenderR2Key != "episodes/legacy.webp" {
		t.Fatalf("legacy page unavailable in studio: %#v", panels)
	}
}

func TestClassicListAlreadyAdoptedPageHasNoMetadataWrites(t *testing.T) {
	panelRows := episodeSQLStep{pattern: `^SELECT .* FROM "classic_panels" WHERE .*FOR UPDATE$`, columns: []string{"id", "episode_id", "panel_uid", "position", "page_id"}, values: [][]driver.Value{{int64(9), int64(12), "same-uid", int64(1), int64(31)}}}
	pageRows := episodeSQLStep{pattern: `^SELECT .* FROM "cnt_pages" WHERE .*FOR UPDATE$`, columns: []string{"id", "episode_id", "page_number", "image_url", "panel_id", "panel_uid"}, values: [][]driver.Value{{int64(31), int64(12), int64(1), "episodes/legacy.webp", int64(9), "same-uid"}}}
	steps := append([]episodeSQLStep{{pattern: "^BEGIN$"}}, classicEpisodeIdentitySteps()...)
	steps = append(steps, panelRows, pageRows)
	panelRows.pattern = `^SELECT .* FROM "classic_panels" WHERE .*ORDER BY position ASC, id ASC$`
	steps = append(steps, panelRows, episodeSQLStep{pattern: "^COMMIT$"})
	got, err := (&gormClassicStudioRepository{db: episodeTestDB(t, steps...)}).ListPanels(context.Background(), 12)
	if err != nil || len(got) != 1 || got[0].PanelUID != "same-uid" {
		t.Fatalf("idempotent list=%v err=%v", got, err)
	}
}

func TestClassicCastMutationLocksParentBeforeCastAndPanelInvalidation(t *testing.T) {
	db := episodeTestDB(t,
		episodeSQLStep{pattern: "^BEGIN$"}, episodeParentLock(),
		episodeSQLStep{pattern: `^DELETE FROM "classic_characters" WHERE series_id = .*char_key =`},
		episodeSQLStep{pattern: `(?s)UPDATE classic_panels p.*RETURNING p.panel_uid`, columns: []string{"panel_uid"}},
		episodeSQLStep{pattern: "^COMMIT$"},
	)
	if _, err := (&gormClassicStudioRepository{db: db}).DeleteCharacter(context.Background(), 5, "cast-a"); err != nil {
		t.Fatal(err)
	}
}
