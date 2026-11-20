package repositories

import (
	"aureader/backend/models"
	"context"
	"database/sql/driver"
	"testing"
)

func TestClassicCreateRetryReturnsSamePanelUnderEpisodeLock(t *testing.T) {
	steps := append([]episodeSQLStep{{pattern: "^BEGIN$"}}, classicEpisodeIdentitySteps()...)
	steps = append(steps, episodeSQLStep{pattern: `^SELECT .* FROM "classic_panels" WHERE .*FOR UPDATE$`, columns: []string{"id"}}, episodeSQLStep{pattern: `^SELECT .* FROM "cnt_pages" WHERE .*FOR UPDATE$`, columns: []string{"id"}})
	steps = append(steps, episodeSQLStep{pattern: `^SELECT .* FROM "classic_panels" WHERE episode_id = .*client_uid =`, columns: []string{"id", "episode_id", "panel_uid", "client_uid", "position", "doc_hash"}, values: [][]driver.Value{{int64(9), int64(12), "server-uid", "client-a", int64(2), "existing"}}, check: func(args []driver.NamedValue) {
		if args[0].Value != int64(12) || args[1].Value != "client-a" {
			t.Errorf("retry scope args=%v", args)
		}
	}}, episodeSQLStep{pattern: "^COMMIT$"})
	db := episodeTestDB(t, steps...)
	key := "client-a"
	panel, err := (&gormClassicStudioRepository{db: db}).CreatePanel(context.Background(), &models.ClassicPanel{EpisodeID: 12, ClientUID: &key, DocHash: "new"})
	if err != nil {
		t.Fatal(err)
	}
	if panel.PanelUID != "server-uid" || panel.DocHash != "existing" || panel.Position != 2 {
		t.Fatal("retry changed original panel")
	}
}
func TestClassicClientUIDScopedAndRetryDoesNotConsumePosition(t *testing.T) {
	repo := NewInMemoryClassicStudioRepository()
	key := "client-1"
	p, err := repo.CreatePanel(context.Background(), &models.ClassicPanel{EpisodeID: 1, ClientUID: &key})
	if err != nil {
		t.Fatal(err)
	}
	retry, _ := repo.CreatePanel(context.Background(), &models.ClassicPanel{EpisodeID: 1, ClientUID: &key})
	if p.PanelUID != retry.PanelUID {
		t.Fatal("retry duplicated panel")
	}
	other, _ := repo.CreatePanel(context.Background(), &models.ClassicPanel{EpisodeID: 2, ClientUID: &key})
	if other.PanelUID == p.PanelUID {
		t.Fatal("key crossed episode boundary")
	}
	next, _ := repo.CreatePanel(context.Background(), &models.ClassicPanel{EpisodeID: 1})
	if next.Position != 2 {
		t.Fatalf("retry consumed position: %d", next.Position)
	}
}
