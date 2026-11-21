package shared

import (
	"context"
	"os"
	"strings"
	"testing"
	"time"

	"aureader/backend/config"
	"aureader/backend/models"
	"aureader/backend/services"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

type fixtureStoredUnlock struct {
	services.UnlockService
	db *gorm.DB
}

func (fixture fixtureStoredUnlock) GetAccess(user, episode uint64) (*services.AccessInfo, error) {
	var count int64
	err := fixture.db.Model(&models.EpisodeUnlock{}).Where("user_id = ? AND episode_id = ?", user, episode).Count(&count).Error
	return &services.AccessInfo{IsPremium: true, Unlocked: count == 1}, err
}

func TestEpisodeMediaGuardPostgresFixture(t *testing.T) {
	dsn := os.Getenv("ALTVERSE_PLAYAUTH_QC_DSN")
	if dsn == "" {
		t.Skip("set ALTVERSE_PLAYAUTH_QC_DSN to the isolated local fixture")
	}
	if dsn != "postgres://postgres:isolated-qc-fixture@127.0.0.1:55438/altverse_playauth_qc?sslmode=disable" {
		t.Fatal("refusing non-fixture PostgreSQL target")
	}
	db, err := gorm.Open(postgres.Open(dsn), &gorm.Config{Logger: logger.Default.LogMode(logger.Silent)})
	if err != nil {
		t.Fatal(err)
	}
	tx := db.Begin()
	if tx.Error != nil {
		t.Fatal(tx.Error)
	}
	t.Cleanup(func() { _ = tx.Rollback().Error })
	previous := config.App
	config.App = &config.Config{R2PublicURL: "https://fixture.altverse.test"}
	t.Cleanup(func() { config.App = previous })
	stamp := time.Now().Format("20060102150405.000000000")
	author := models.User{Name: "Media author", Email: "media-author-" + stamp + "@altverse.test", Password: "fixture", Role: "author"}
	reader := models.User{Name: "Media reader", Email: "media-reader-" + stamp + "@altverse.test", Password: "fixture", Role: "reader"}
	for _, user := range []*models.User{&author, &reader} {
		if err := tx.Create(user).Error; err != nil {
			t.Fatal(err)
		}
	}
	var series uint64
	if err := tx.Raw("INSERT INTO cnt_series(author_id,title,slug,status) VALUES(?,?,?,'ongoing') RETURNING id",
		author.ID, "Media fixture", "media-"+stamp).Scan(&series).Error; err != nil {
		t.Fatal(err)
	}
	makeEpisode := func(number, price int, status string) uint64 {
		t.Helper()
		var id uint64
		if err := tx.Raw("INSERT INTO cnt_episodes(series_id,title,episode_number,price_coins,status) VALUES(?,?,?,?,?) RETURNING id",
			series, "Media fixture", number, price, status).Scan(&id).Error; err != nil {
			t.Fatal(err)
		}
		return id
	}
	premium := makeEpisode(1, 10, "published")
	free := makeEpisode(2, 0, "published")
	draft := makeEpisode(3, 0, "draft")
	single := makeEpisode(4, 10, "published")
	keys := []string{"episodes/" + stamp + "/preview.png", "classic/" + stamp + "/paid.png", "episodes/" + stamp + "/free.png",
		"episodes/" + stamp + "/draft.png", "episodes/" + stamp + "/single.png"}
	for _, page := range []struct {
		episode uint64
		number  int
		key     string
	}{
		{premium, 1, keys[0]}, {premium, 2, keys[1]}, {free, 1, keys[2]}, {draft, 1, keys[3]}, {single, 1, keys[4]},
	} {
		if err := tx.Exec("INSERT INTO cnt_pages(episode_id,page_number,image_url) VALUES(?,?,?)",
			page.episode, page.number, page.key).Error; err != nil {
			t.Fatal(err)
		}
	}
	if err := tx.Create(&models.EpisodeUnlock{UserID: reader.ID, EpisodeID: premium, CoinsSpent: 10}).Error; err != nil {
		t.Fatal(err)
	}
	asset := "episodes/" + stamp + "/inspector.png"
	for _, key := range append(append([]string{}, keys...), asset) {
		if err := tx.Create(&models.SysMediaObject{R2Key: key, SHA256: strings.Repeat("a", 64), MIME: "image/png", RefCount: 1, Status: models.MediaStatusActive}).Error; err != nil {
			t.Fatal(err)
		}
	}
	png := []byte("\x89PNG\r\n\x1a\n" + strings.Repeat("x", 50))
	ctrl, bucket := newProxyTBucket(t, map[string][]byte{keys[2]: png, asset: png},
		map[string]string{keys[2]: "image/png", asset: "image/png"})
	ctrl.WithEpisodeMediaGuard(tx, fixtureStoredUnlock{db: tx})
	for _, scenario := range []struct {
		key     string
		user    uint64
		admin   bool
		allowed bool
	}{
		{keys[0], 0, false, true},
		{keys[1], 0, false, false},
		{keys[1], author.ID, false, true},
		{keys[1], reader.ID, false, true},
		{keys[2], 0, false, true},
		{keys[3], 0, false, false},
		{keys[3], author.ID, false, true},
		{keys[4], 0, false, false},
		{asset, author.ID, false, true},
		{asset, 0, false, true}, // UploadMedia's public app/inspector asset, not a page.
		{"episodes/" + stamp + "/absent.png", author.ID, true, false},
	} {
		allowed, err := ctrl.episodeMediaGuard(context.Background(), scenario.key, scenario.user, scenario.admin)
		if err != nil || allowed != scenario.allowed {
			t.Fatalf("guard %q user=%d admin=%t allowed=%t want=%t err=%v", scenario.key, scenario.user, scenario.admin, allowed, scenario.allowed, err)
		}
	}
	if response := doGet(ctrl, "/images/"+asset, nil); response.Code != 200 {
		t.Fatalf("registered inspector photo before render failed: %d", response.Code)
	}
	response := doGet(ctrl, "/images/"+keys[2], nil)
	if response.Code != 200 {
		t.Fatalf("free image read failed status=%d body=%s", response.Code, response.Body.String())
	}
	gets := bucket.gets
	if err := tx.Exec("UPDATE cnt_episodes SET status = 'draft' WHERE id = ?", free).Error; err != nil {
		t.Fatal(err)
	}
	for _, headers := range []map[string]string{nil, {"If-None-Match": response.Header().Get("ETag")}} {
		blocked := doGet(ctrl, "/images/"+keys[2], headers)
		if blocked.Code != 404 || bucket.gets != gets {
			t.Fatalf("cache bypass: status=%d gets=%d initial=%d", blocked.Code, bucket.gets, gets)
		}
	}
}
