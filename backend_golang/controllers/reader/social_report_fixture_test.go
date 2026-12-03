package reader

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"sync"
	"testing"
	"time"

	"aureader/backend/models"

	"github.com/gin-gonic/gin"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

func TestCreateReportPostgresFixture(t *testing.T) {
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
	stamp := time.Now().Format("20060102150405.000000000")
	users := []models.User{
		{Name: "Report fixture author", Email: "report-author-" + stamp + "@altverse.test", Password: "fixture", Role: "author"},
		{Name: "Report fixture reader", Email: "report-reader-" + stamp + "@altverse.test", Password: "fixture", Role: "reader"},
	}
	for index := range users {
		if err := db.Create(&users[index]).Error; err != nil {
			t.Fatal(err)
		}
	}
	var series, episode, panel, panelComment uint64
	for _, statement := range []struct {
		query string
		args  []any
		id    *uint64
	}{
		{"INSERT INTO cnt_series(author_id,title,slug) VALUES(?,?,?) RETURNING id", []any{users[0].ID, "Report fixture", "report-" + stamp}, &series},
	} {
		if err := db.Raw(statement.query, statement.args...).Scan(statement.id).Error; err != nil {
			t.Fatal(err)
		}
	}
	if err := db.Raw("INSERT INTO cnt_episodes(series_id,title,episode_number) VALUES(?,?,1) RETURNING id", series, "Report fixture").Scan(&episode).Error; err != nil {
		t.Fatal(err)
	}
	if err := db.Raw("INSERT INTO classic_panels(episode_id,panel_uid,position) VALUES(?,?,1) RETURNING id", episode, stamp).Scan(&panel).Error; err != nil {
		t.Fatal(err)
	}
	if err := db.Raw("INSERT INTO classic_panel_comments(panel_id,user_id,body) VALUES(?,?,?) RETURNING id", panel, users[0].ID, "Reported panel comment").Scan(&panelComment).Error; err != nil {
		t.Fatal(err)
	}
	controller := NewSocialController(nil, db, nil, nil, nil)
	router := gin.New()
	router.POST("/report", func(c *gin.Context) { c.Set("user_id", uint(users[1].ID)); c.Next() }, controller.CreateReport)
	send := func(kind string, id uint64) (int, string) {
		body, _ := json.Marshal(map[string]any{"target_type": kind, "target_id": id, "reason": "Konten tidak sesuai"})
		request := httptest.NewRequest(http.MethodPost, "/report", bytes.NewReader(body))
		request.Header.Set("Content-Type", "application/json")
		response := httptest.NewRecorder()
		router.ServeHTTP(response, request)
		return response.Code, response.Body.String()
	}
	for _, scenario := range []struct {
		kind   string
		id     uint64
		status int
	}{
		{"episode", 9223372036854775806, 404},
		{"user", users[1].ID, 400},
		{"episode", episode, 201},
		{"episode", episode, 409},
		{"panel_comment", panelComment, 201},
		{"panel_comment", panelComment, 409},
	} {
		if status, body := send(scenario.kind, scenario.id); status != scenario.status {
			t.Fatalf("%s target=%d status=%d want=%d body=%s", scenario.kind, scenario.id, status, scenario.status, body)
		}
	}
	start := make(chan struct{})
	statuses := make(chan int, 8)
	var tasks sync.WaitGroup
	for range 8 {
		tasks.Go(func() {
			<-start
			status, _ := send("series", series)
			statuses <- status
		})
	}
	close(start)
	tasks.Wait()
	close(statuses)
	counts := map[int]int{}
	for status := range statuses {
		counts[status]++
	}
	if counts[201] != 1 || counts[409] != 7 {
		t.Fatalf("concurrent report statuses: %v", counts)
	}
	var count int64
	if err := db.Model(&models.Report{}).Where("reporter_id = ? AND target_type = ? AND target_id = ? AND status = ?", users[1].ID, "series", series, "pending").Count(&count).Error; err != nil || count != 1 {
		t.Fatalf("pending duplicates count=%d err=%v", count, err)
	}
	// Retain rows in this explicitly isolated fixture so concurrent commits can
	// be inspected. No tables, prior fixtures, or production rows are removed.
}
