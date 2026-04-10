package reader

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http/httptest"
	"os"
	"testing"
	"time"

	"aureader/backend/models"
	"github.com/gin-gonic/gin"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

func TestFYPPostgresRechecksCachedCardsAfterAccountRestriction(t *testing.T) {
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
	name := fmt.Sprintf("qc_fyp_visibility_%d", time.Now().UnixNano())
	for _, sql := range []string{
		"CREATE SCHEMA " + name, "SET LOCAL search_path TO " + name,
		`CREATE TABLE usr_users (id bigint PRIMARY KEY, deleted_at timestamptz, account_erased_at timestamptz, banned_until timestamptz)`,
		`CREATE TABLE cnt_series (id bigint PRIMARY KEY, author_id bigint REFERENCES usr_users, status text, deleted_at timestamptz, title text DEFAULT '', cover_url text)`,
		`CREATE TABLE soc_collections (id bigint PRIMARY KEY, user_id bigint, name text, description text, created_at timestamptz DEFAULT now())`,
		`CREATE TABLE soc_collection_series (collection_id bigint, series_id bigint, created_at timestamptz DEFAULT now())`,
		`INSERT INTO usr_users(id,deleted_at,account_erased_at,banned_until) VALUES (1,NULL,NULL,NULL),(2,NULL,NULL,now()+interval '1 hour'),(3,now(),NULL,NULL),(4,NULL,now(),NULL),(5,NULL,NULL,now()-interval '1 minute')`,
		`INSERT INTO cnt_series(id,author_id,status) VALUES(101,1,'ongoing'),(102,2,'ongoing'),(103,3,'ongoing'),(104,4,'ongoing'),(105,5,'ongoing')`,
		`INSERT INTO soc_collections(id,user_id,name) VALUES(1,1,'Owned fixture')`,
		`INSERT INTO soc_collection_series(collection_id,series_id) SELECT 1,id FROM cnt_series`,
	} {
		if err := tx.Exec(sql).Error; err != nil {
			t.Fatal(err)
		}
	}
	controller := &DiscoverController{db: tx}
	gin.SetMode(gin.TestMode)
	router := gin.New()
	router.Use(func(c *gin.Context) { c.Set("user_id", uint(1)) })
	collections := NewCollectionController(tx)
	router.GET("/collections", collections.List)
	router.GET("/collections/:id", collections.Detail)
	checkCollection := func(want int) {
		t.Helper()
		listResponse, detailResponse := httptest.NewRecorder(), httptest.NewRecorder()
		router.ServeHTTP(listResponse, httptest.NewRequest("GET", "/collections", nil))
		router.ServeHTTP(detailResponse, httptest.NewRequest("GET", "/collections/1", nil))
		var list struct {
			Data struct {
				Data []struct {
					Count int `json:"series_count"`
				} `json:"data"`
			} `json:"data"`
		}
		var detail struct {
			Data struct {
				Series []json.RawMessage `json:"series"`
			} `json:"data"`
		}
		if listResponse.Code != 200 || detailResponse.Code != 200 || json.Unmarshal(listResponse.Body.Bytes(), &list) != nil || json.Unmarshal(detailResponse.Body.Bytes(), &detail) != nil || len(list.Data.Data) != 1 || list.Data.Data[0].Count != want || len(detail.Data.Series) != want {
			t.Fatalf("collection count/detail mismatch want=%d", want)
		}
	}
	cached := fypSections{}
	for id := uint64(1); id <= 5; id++ {
		cached.Featured = append(cached.Featured, models.Series{ID: 100 + id, AuthorID: id})
		cached.PopularAuthors = append(cached.PopularAuthors, authorCard{ID: id})
	}
	visible := controller.filterFYPVisibility(context.Background(), cached)
	if len(visible.Featured) != 2 || visible.Featured[0].ID != 101 || visible.Featured[1].ID != 105 || len(visible.PopularAuthors) != 2 {
		t.Fatal("cached cards expose restricted authors or hide expired suspensions")
	}
	if len(cached.Featured) != 5 || len(cached.PopularAuthors) != 5 {
		t.Fatal("visibility filter mutated shared cache")
	}
	checkCollection(2)
	if err := tx.Exec("UPDATE usr_users SET banned_until=now()+interval '1 hour' WHERE id=1").Error; err != nil {
		t.Fatal(err)
	}
	visible = controller.filterFYPVisibility(context.Background(), cached)
	if len(visible.Featured) != 1 || visible.Featured[0].ID != 105 {
		t.Fatal("cached content survived a new suspension")
	}
	checkCollection(1)
	if err := tx.Exec("UPDATE usr_users SET banned_until=now()-interval '1 minute' WHERE id=2").Error; err != nil {
		t.Fatal(err)
	}
	visible = controller.filterFYPVisibility(context.Background(), cached)
	if len(visible.Featured) != 2 || visible.Featured[0].ID != 102 {
		t.Fatal("expiry needs manual restore to become visible")
	}
	if err := tx.Exec("ALTER TABLE cnt_series RENAME TO unavailable_series").Error; err != nil {
		t.Fatal(err)
	}
	visible = controller.filterFYPVisibility(context.Background(), cached)
	if len(visible.Featured) != 0 || len(visible.PopularAuthors) != 0 {
		t.Fatal("visibility DB failure leaked stale cards")
	}
}
