package shared

import (
	"context"
	"fmt"
	"os"
	"testing"
	"time"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

func TestEpisodeMediaPostgresAuthorModerationPrecedesPublicAccess(t *testing.T) {
	dsn := os.Getenv("ALTVERSE_ROUTING_QC_DSN")
	if dsn == "" {
		t.Skip("requires owned loopback PostgreSQL")
	}
	if dsn != "postgres://qc:local-qc-only@127.0.0.1:55442/altverse_qc?sslmode=disable" {
		t.Fatal("refusing non-fixture database")
	}
	db, err := gorm.Open(postgres.Open(dsn), &gorm.Config{Logger: logger.Default.LogMode(logger.Silent)})
	if err != nil {
		t.Fatal(err)
	}
	connection, err := db.DB()
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = connection.Close() })
	tx := db.Begin()
	if tx.Error != nil {
		t.Fatal(tx.Error)
	}
	t.Cleanup(func() { _ = tx.Rollback() })
	schema := fmt.Sprintf("qc_account_media_%d", time.Now().UnixNano())
	for _, sql := range []string{
		"CREATE SCHEMA " + schema, "SET LOCAL search_path TO " + schema,
		`CREATE TABLE usr_users(id bigint PRIMARY KEY,deleted_at timestamptz,account_erased_at timestamptz,banned_until timestamptz)`,
		`CREATE TABLE cnt_series(id bigint PRIMARY KEY,author_id bigint REFERENCES usr_users,status text,deleted_at timestamptz)`,
		`CREATE TABLE cnt_episodes(id bigint PRIMARY KEY,series_id bigint REFERENCES cnt_series,status text,price_coins int,deleted_at timestamptz)`,
		`CREATE TABLE cnt_pages(id bigint PRIMARY KEY,episode_id bigint REFERENCES cnt_episodes,page_number int,image_url text)`,
		`CREATE TABLE classic_panels(episode_id bigint REFERENCES cnt_episodes,render_r2_key text)`,
		`CREATE TABLE sys_media_objects(r2_key text,status text)`,
		`INSERT INTO usr_users(id,deleted_at,account_erased_at,banned_until) VALUES(1,NULL,NULL,NULL),(2,NULL,NULL,now()+interval '1 hour'),(3,NULL,now(),NULL),(4,now(),NULL,NULL),(5,NULL,NULL,now()-interval '1 hour')`,
		`INSERT INTO cnt_series(id,author_id,status) SELECT id+10,id,'ongoing' FROM usr_users`,
		`INSERT INTO cnt_episodes(id,series_id,status,price_coins) SELECT id+100,id+10,'published',0 FROM usr_users`,
		`INSERT INTO cnt_pages(id,episode_id,page_number,image_url) SELECT id,id+100,1,'classic/author-'||id||'.webp' FROM usr_users`,
		`INSERT INTO sys_media_objects(r2_key,status) SELECT image_url,'active' FROM cnt_pages`,
	} {
		if err := tx.Exec(sql).Error; err != nil {
			t.Fatal(err)
		}
	}
	controller := (&ImageProxyController{}).WithEpisodeMediaGuard(tx, nil)
	for _, tc := range []struct {
		id      int
		allowed bool
	}{{1, true}, {2, false}, {3, false}, {4, false}, {5, true}} {
		key := fmt.Sprintf("classic/author-%d.webp", tc.id)
		allowed, err := controller.episodeMediaGuard(context.Background(), key, 0, false)
		if err != nil || allowed != tc.allowed {
			t.Fatalf("author=%d access=%v want=%v err=%v", tc.id, allowed, tc.allowed, err)
		}
	}
	if err := tx.Exec("UPDATE usr_users SET banned_until=now()+interval '1 hour' WHERE id=1").Error; err != nil {
		t.Fatal(err)
	}
	if allowed, err := controller.episodeMediaGuard(context.Background(), "classic/author-1.webp", 0, false); err != nil || allowed {
		t.Fatal("public media survived a new suspension")
	}
	if allowed, err := controller.episodeMediaGuard(context.Background(), "classic/author-1.webp", 99, true); err != nil || !allowed {
		t.Fatal("authenticated Admin moderation preview was unintentionally blocked")
	}
}
