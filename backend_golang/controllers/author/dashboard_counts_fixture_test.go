package author

import (
	"fmt"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"os"
	"testing"
	"time"
)

func TestDashboardCountsDraftAndPublishedEpisodesPostgres(t *testing.T) {
	dsn := os.Getenv("ALTVERSE_ROUTING_QC_DSN")
	if dsn == "" {
		t.Skip("requires isolated loopback PostgreSQL fixture")
	}
	if dsn != "postgres://qc:local-qc-only@127.0.0.1:55442/altverse_qc?sslmode=disable" {
		t.Fatal("refusing non-fixture database")
	}
	db, err := gorm.Open(postgres.Open(dsn), &gorm.Config{})
	if err != nil {
		t.Fatal(err)
	}
	sqlDB, _ := db.DB()
	t.Cleanup(func() { sqlDB.Close() })
	err = db.Transaction(func(tx *gorm.DB) error {
		schema := fmt.Sprintf("qc10_dashboard_%d", time.Now().UnixNano())
		for _, stmt := range []string{
			"CREATE SCHEMA " + schema, "SET LOCAL search_path TO " + schema,
			"CREATE TABLE cnt_series (id bigint, author_id bigint, status text, total_likes bigint DEFAULT 0, deleted_at timestamptz)",
			"CREATE TABLE cnt_episodes (id bigint, series_id bigint, status text, total_views bigint DEFAULT 0, deleted_at timestamptz)",
			"CREATE TABLE soc_follows (followed_id bigint)", "CREATE TABLE soc_episode_likes (episode_id bigint)",
			"INSERT INTO cnt_series (id,author_id,status) VALUES (1,7,'draft'),(2,8,'ongoing')",
			"INSERT INTO cnt_episodes (id,series_id,status) VALUES (1,1,'draft'),(2,1,'published'),(3,2,'published')",
			"INSERT INTO cnt_episodes (id,series_id,status,deleted_at) VALUES (4,1,'draft',NOW())",
		} {
			if err := tx.Exec(stmt).Error; err != nil {
				return err
			}
		}
		got := NewDashboardController(tx, nil).statsFor(7)
		if got.TotalEpisodes != 2 || got.PublishedEpisodes != 1 || got.TotalSeries != 1 {
			t.Fatalf("wrong owned counts including drafts: %+v", got)
		}
		return nil
	})
	if err != nil {
		t.Fatal(err)
	}
}
