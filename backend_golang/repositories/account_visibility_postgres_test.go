package repositories

import (
	"errors"
	"fmt"
	"os"
	"reflect"
	"testing"
	"time"

	"aureader/backend/models"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
	"gorm.io/gorm/logger"
)

func accountVisibilityPostgres(t *testing.T) *gorm.DB {
	t.Helper()
	dsn := os.Getenv("ALTVERSE_ROUTING_QC_DSN")
	if dsn == "" {
		t.Skip("requires isolated loopback PostgreSQL visibility fixture")
	}
	if dsn != "postgres://qc:local-qc-only@127.0.0.1:55442/altverse_qc?sslmode=disable" {
		t.Fatal("refusing non-fixture visibility database")
	}
	db, err := gorm.Open(postgres.New(postgres.Config{DSN: dsn, PreferSimpleProtocol: true}), &gorm.Config{
		Logger: logger.Default.LogMode(logger.Silent), DisableForeignKeyConstraintWhenMigrating: true, IgnoreRelationshipsWhenMigrating: true,
	})
	if err != nil {
		t.Fatal("isolated visibility PostgreSQL unavailable")
	}
	sqlDB, err := db.DB()
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = sqlDB.Close() })
	tx := db.Begin()
	if tx.Error != nil {
		t.Fatal(tx.Error)
	}
	t.Cleanup(func() { _ = tx.Rollback() })
	schema := fmt.Sprintf("qc_account_visibility_%d", time.Now().UnixNano())
	for _, statement := range []string{
		"CREATE SCHEMA " + schema, "SET LOCAL search_path TO " + schema,
		`CREATE TYPE usr_role AS ENUM ('reader','author','admin')`,
		`CREATE TYPE cnt_series_type AS ENUM ('manga','manhwa','manhua','webtoon','novel')`,
		`CREATE TYPE cnt_series_status AS ENUM ('draft','ongoing','completed','hiatus')`,
		`CREATE TYPE cnt_episode_status AS ENUM ('draft','published')`,
		`CREATE TABLE cnt_series_genres (series_id bigint NOT NULL, genre_id bigint NOT NULL, PRIMARY KEY(series_id,genre_id))`,
		`CREATE TABLE soc_comments (id bigint PRIMARY KEY, episode_id bigint, deleted_at timestamptz)`,
		`CREATE TABLE soc_episode_likes (episode_id bigint, user_id bigint)`,
	} {
		if err := tx.Exec(statement).Error; err != nil {
			t.Fatal("isolated visibility schema setup failed: ", err)
		}
	}
	if err := tx.AutoMigrate(&models.User{}, &models.Series{}, &models.Genre{}, &models.Episode{}, &models.Page{}, &models.EpisodeUnlock{}, &models.ReadingHistory{}); err != nil {
		t.Fatal("isolated visibility table setup failed: ", err)
	}
	past, future := time.Now().Add(-time.Hour), time.Now().Add(time.Hour)
	authors := []models.User{
		{ID: 1, Name: "Active author", Email: "active@example.test", Password: "fixture", Role: "author"},
		{ID: 2, Name: "Erased author", Email: "erased@example.test", Password: "fixture", Role: "author", AccountErasedAt: &past},
		{ID: 3, Name: "Permanently restricted", Email: "permanent@example.test", Password: "fixture", Role: "author", DeletedAt: &past},
		{ID: 4, Name: "Temporarily restricted", Email: "temporary@example.test", Password: "fixture", Role: "author", BannedUntil: &future},
		{ID: 5, Name: "Expired temporary ban", Email: "expired@example.test", Password: "fixture", Role: "author", BannedUntil: &past},
		{ID: 6, Name: "Deleted work owner", Email: "deleted-work@example.test", Password: "fixture", Role: "author"},
		{ID: 9, Name: "Buyer", Email: "buyer@example.test", Password: "fixture", Role: "reader", Coins: 100},
	}
	if err := tx.Omit(clause.Associations).Create(&authors).Error; err != nil {
		t.Fatal(err)
	}
	if err := tx.Create(&models.Genre{ID: 1, Name: "QC Genre", Slug: "qc-genre"}).Error; err != nil {
		t.Fatal(err)
	}
	for authorID := uint64(1); authorID <= 6; authorID++ {
		series := models.Series{ID: 100 + authorID, AuthorID: authorID, Title: fmt.Sprintf("QC visibility %d", authorID), Slug: fmt.Sprintf("qc-visibility-%d", authorID), Type: "novel", Status: "ongoing", AuType: "modern"}
		if authorID == 6 {
			series.DeletedAt = &past
		}
		ep := models.Episode{ID: 200 + authorID, SeriesID: series.ID, Title: "Owned episode", EpisodeNumber: 1, Status: "published", PriceCoins: 10, ModernSourceType: "studio", ExternalReviewStatus: "approved"}
		for _, record := range []any{&series, &ep, &models.EpisodeUnlock{ID: 300 + authorID, UserID: 9, EpisodeID: ep.ID, CoinsSpent: 10}, &models.ReadingHistory{UserID: 9, EpisodeID: ep.ID, LastReadAt: time.Now()}} {
			if err := tx.Omit(clause.Associations).Create(record).Error; err != nil {
				t.Fatal("isolated visibility fixture row failed: ", err)
			}
		}
		if err := tx.Exec("INSERT INTO cnt_series_genres (series_id,genre_id) VALUES (?,1)", series.ID).Error; err != nil {
			t.Fatal(err)
		}
	}
	return tx
}

func visibilitySeriesIDs(rows []models.Series) []uint64 {
	ids := make([]uint64, len(rows))
	for i, row := range rows {
		ids[i] = row.ID
	}
	return ids
}

func TestAccountVisibilityPostgresDetailSearchLibraryAndHistory(t *testing.T) {
	tx := accountVisibilityPostgres(t)
	seriesRepo, episodeRepo := NewSeriesRepository(tx), NewEpisodeRepository(tx)
	for authorID := uint64(1); authorID <= 6; authorID++ {
		visible := authorID == 1 || authorID == 5
		_, byID := seriesRepo.FindByID(100 + authorID)
		_, bySlug := seriesRepo.FindBySlug(fmt.Sprintf("qc-visibility-%d", authorID))
		_, byEpisode := episodeRepo.FindByID(200 + authorID)
		if visible {
			if byID != nil || bySlug != nil || byEpisode != nil {
				t.Fatalf("active/expired-ban author %d hidden: %v / %v / %v", authorID, byID, bySlug, byEpisode)
			}
		} else if !errors.Is(byID, gorm.ErrRecordNotFound) || !errors.Is(bySlug, gorm.ErrRecordNotFound) || !errors.Is(byEpisode, gorm.ErrRecordNotFound) {
			t.Fatalf("restricted/deleted author or work %d remains visible", authorID)
		}
		rows, total, err := seriesRepo.FindByAuthorID(authorID, 1, 20)
		if err != nil || (visible && (total != 1 || len(rows) != 1)) || (!visible && (total != 0 || len(rows) != 0)) {
			t.Fatalf("author list eligibility mismatch for %d: %d/%d %v", authorID, total, len(rows), err)
		}
	}
	genreID := uint64(1)
	rows, total, err := seriesRepo.FindAll(SeriesFilter{Status: SeriesVisibleStatus, Search: "QC visibility", GenreID: &genreID, Page: 1, PerPage: 1, OrderBy: "newest"})
	if err != nil || total != 2 || len(rows) != 1 || rows[0].ID != 105 {
		t.Fatalf("search/count/page leaked restricted authors: total=%d ids=%v error=%v", total, visibilitySeriesIDs(rows), err)
	}
	batch, err := seriesRepo.(SeriesBatchFinder).FindByIDs([]uint64{104, 105, 101, 102, 106, 103})
	if err != nil || !reflect.DeepEqual(visibilitySeriesIDs(batch), []uint64{105, 101}) {
		t.Fatalf("batch lookup leaked/reordered restricted works: %v %v", visibilitySeriesIDs(batch), err)
	}
	unlocks, count, err := NewEpisodeUnlockRepository(tx).ListByUser(9, 1, 20)
	if err != nil || count != 2 || len(unlocks) != 2 {
		t.Fatalf("unlock library includes unavailable author works: %d/%d %v", count, len(unlocks), err)
	}
	for _, row := range unlocks {
		if row.EpisodeID != 201 && row.EpisodeID != 205 {
			t.Fatal("unlock library leaked restricted author content")
		}
	}
	histories, count, err := NewTrackingRepository(tx).FindReadingHistoriesByUser(9, 1, 20)
	if err != nil || count != 2 || len(histories) != 2 {
		t.Fatalf("reading history includes unavailable author works: %d/%d %v", count, len(histories), err)
	}
	for _, row := range histories {
		if row.EpisodeID != 201 && row.EpisodeID != 205 {
			t.Fatal("history leaked restricted author content")
		}
	}
	var retained int64
	if err := tx.Model(&models.EpisodeUnlock{}).Where("user_id=9").Count(&retained).Error; err != nil || retained != 6 {
		t.Fatal("visibility filtering destroyed financial purchase rows")
	}
	for _, authorID := range []uint64{2, 3, 4, 6} {
		if err := NewEpisodeUnlockRepository(tx).Unlock(9, 200+authorID, 100+authorID, authorID, 10); !errors.Is(err, ErrEpisodeUnavailable) {
			t.Fatalf("unavailable author/work %d admitted a purchase: %v", authorID, err)
		}
	}
	var buyer models.User
	if err := tx.Where("id=9").First(&buyer).Error; err != nil || buyer.Coins != 100 {
		t.Fatal("rejected purchases changed the buyer balance")
	}
	// Expiry makes a fresh lookup eligible again without rewriting the work or
	// restoring an erased account. Session epochs are tested by middleware.
	if err := tx.Model(&models.User{}).Where("id=4").Update("banned_until", time.Now().Add(-time.Minute)).Error; err != nil {
		t.Fatal(err)
	}
	if _, err := seriesRepo.FindByID(104); err != nil {
		t.Fatal("fresh public read did not recover after a temporary ban expired: ", err)
	}
	if _, total, err := NewEpisodeUnlockRepository(tx).ListByUser(9, 1, 20); err != nil || total != 3 {
		t.Fatal("unlock library did not recover after temporary ban expiry")
	}
}

func TestAccountVisibilityPostgresSeriesWritesRejectErasedOrDeletedTargets(t *testing.T) {
	tx := accountVisibilityPostgres(t)
	repo := NewSeriesRepository(tx)
	original, err := repo.FindByID(101)
	if err != nil {
		t.Fatal(err)
	}
	if err := tx.Model(&models.User{}).Where("id=1").Update("account_erased_at", time.Now()).Error; err != nil {
		t.Fatal(err)
	}
	original.Title = "Stale request must not overwrite"
	if err := repo.Update(original); !errors.Is(err, gorm.ErrRecordNotFound) {
		t.Fatal("erased author can update a stale series", err)
	}
	newWork := &models.Series{ID: 900, AuthorID: 1, Title: "Late create", Slug: "late-create", Type: "novel", Status: "draft", AuType: "modern"}
	if err := repo.Create(newWork); !errors.Is(err, gorm.ErrRecordNotFound) {
		t.Fatal("erased author can create another work", err)
	}
	// A live author must not resurrect a soft-deleted or nonexistent work by
	// sending a stale model to Update/UpdateWithGenres (GORM Save may upsert).
	deleted := &models.Series{ID: 106, AuthorID: 6, Title: "Resurrection", Slug: "resurrection", Type: "novel", Status: "ongoing", AuType: "modern"}
	for _, update := range []func() error{
		func() error { return repo.Update(deleted) },
		func() error { return repo.(SeriesGenreUpdater).UpdateWithGenres(deleted, []models.Genre{}) },
		func() error { copy := *deleted; copy.ID = 999; return repo.Update(&copy) },
	} {
		if err := update(); !errors.Is(err, gorm.ErrRecordNotFound) {
			t.Fatal("stale write resurrected/created a deleted or missing series", err)
		}
	}
	var count int64
	if err := tx.Model(&models.Series{}).Where("id IN (900,999)").Count(&count).Error; err != nil || count != 0 {
		t.Fatal("failed author update inserted a new series")
	}
	var kept models.Series
	if err := tx.Where("id=101").First(&kept).Error; err != nil || kept.Title != "QC visibility 1" {
		t.Fatal("erased author write changed retained work metadata")
	}
	other, err := repo.FindByID(105)
	if err != nil {
		t.Fatal("unrelated expired-ban author became unavailable")
	}
	other.Title = "Unaffected active author"
	if err := repo.Update(other); err != nil {
		t.Fatal("another active author can no longer update work: ", err)
	}
}
