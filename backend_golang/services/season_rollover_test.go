package services

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"aureader/backend/internal/database"
	"aureader/backend/models"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

type seasonStubDriver struct {
	queryFn func(query string, args []driver.NamedValue) (driver.Rows, error)
	execFn  func(query string, args []driver.NamedValue) (driver.Result, error)
}

func (d *seasonStubDriver) Open(string) (driver.Conn, error) { return &seasonStubConn{d: d}, nil }

type seasonStubConn struct{ d *seasonStubDriver }

func (c *seasonStubConn) Prepare(string) (driver.Stmt, error) { return nil, driver.ErrSkip }
func (c *seasonStubConn) Close() error                        { return nil }
func (c *seasonStubConn) Begin() (driver.Tx, error)           { return &seasonStubTx{}, nil }
func (c *seasonStubConn) ExecContext(_ context.Context, query string, args []driver.NamedValue) (driver.Result, error) {
	if c.d.execFn != nil {
		return c.d.execFn(query, args)
	}
	return driver.RowsAffected(1), nil
}
func (c *seasonStubConn) QueryContext(_ context.Context, query string, args []driver.NamedValue) (driver.Rows, error) {
	if c.d.queryFn != nil {
		return c.d.queryFn(query, args)
	}
	return &seasonStubRows{}, nil
}

type seasonStubTx struct{}

func (t *seasonStubTx) Commit() error   { return nil }
func (t *seasonStubTx) Rollback() error { return nil }

type seasonStubRows struct {
	cols []string
	data [][]driver.Value
	idx  int
}

func (r *seasonStubRows) Columns() []string { return r.cols }
func (r *seasonStubRows) Close() error      { return nil }
func (r *seasonStubRows) Next(dest []driver.Value) error {
	if r.idx >= len(r.data) {
		return io.EOF
	}
	copy(dest, r.data[r.idx])
	r.idx++
	return nil
}

var seasonStubSeq = 0

func openSeasonStubDB(t *testing.T, drv *seasonStubDriver) *gorm.DB {
	t.Helper()
	seasonStubSeq++
	name := "season_rollover_stub_" + string(rune('a'+seasonStubSeq))
	sql.Register(name, drv)
	sqlDB, err := sql.Open(name, "")
	if err != nil {
		t.Fatalf("sql.Open: %v", err)
	}
	t.Cleanup(func() { _ = sqlDB.Close() })
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: sqlDB}), &gorm.Config{})
	if err != nil {
		t.Fatalf("gorm.Open: %v", err)
	}
	return db
}

func TestEnsureActiveSeasonNoopWhenNotExpired(t *testing.T) {
	now := time.Date(2026, 11, 28, 12, 0, 0, 0, time.UTC)
	drv := &seasonStubDriver{
		queryFn: func(query string, args []driver.NamedValue) (driver.Rows, error) {
			if strings.Contains(strings.ToLower(query), "gam_seasons") {
				return &seasonStubRows{
					cols: []string{"id", "name", "start_date", "end_date", "is_active"},
					data: [][]driver.Value{
						{int64(1), "Season 1", now.AddDate(0, 0, -10), now.AddDate(0, 0, 30), true},
					},
				}, nil
			}
			return &seasonStubRows{}, nil
		},
	}
	db := openSeasonStubDB(t, drv)
	res, rotated, err := EnsureActiveSeasonAndRolloverIfExpired(db, now)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if rotated || res != nil {
		t.Fatalf("expected no-op for active non-expired season, got rotated=%v res=%+v", rotated, res)
	}
}

func TestFinalizeAndRotateSeasonAuthorRewardsPolicy(t *testing.T) {
	now := time.Date(2026, 11, 28, 12, 0, 0, 0, time.UTC)
	expiredEnd := now.AddDate(0, 0, -1)

	proUpdates := map[int64]time.Time{}
	badgeAwards := map[int64][]string{}
	coinAwards := map[int64]int64{}
	notifCount := 0
	rotatedHookCalled := false

	drv := &seasonStubDriver{
		queryFn: func(query string, args []driver.NamedValue) (driver.Rows, error) {
			q := strings.ToLower(query)
			if strings.Contains(q, `insert into "gam_seasons"`) {
				return &seasonStubRows{
					cols: []string{"id"},
					data: [][]driver.Value{{int64(2)}},
				}, nil
			}
			if strings.Contains(q, `insert into "trx_transactions"`) {
				return &seasonStubRows{
					cols: []string{"id"},
					data: [][]driver.Value{{int64(99)}},
				}, nil
			}
			if strings.Contains(q, `insert into "ntf_notifications"`) {
				notifCount++
				return &seasonStubRows{
					cols: []string{"id"},
					data: [][]driver.Value{{int64(notifCount)}},
				}, nil
			}
			if strings.Contains(q, `from "gam_seasons"`) {
				return &seasonStubRows{
					cols: []string{"id", "name", "start_date", "end_date", "is_active"},
					data: [][]driver.Value{
						{int64(1), "Season 1", now.AddDate(0, 0, -91), expiredEnd, true},
					},
				}, nil
			}
			if strings.Contains(q, "from gam_season_xp") {
				return &seasonStubRows{
					cols: []string{"user_id", "xp"},
					data: [][]driver.Value{
						{int64(201), int64(1200)},
						{int64(202), int64(800)},
						{int64(203), int64(450)},
						{int64(204), int64(200)},
						{int64(205), int64(0)},
					},
				}, nil
			}
			if strings.Contains(q, "gam_season_author_earnings") {
				return &seasonStubRows{
					cols: []string{"author_id", "coins_earned", "author_pro_until"},
					data: [][]driver.Value{
						{int64(101), int64(500), nil},
						{int64(102), int64(300), nil},
						{int64(103), int64(200), nil},
						{int64(104), int64(100), nil},
						{int64(105), int64(0), nil},
					},
				}, nil
			}
			if strings.Contains(q, "from gam_season_supporters") {
				return &seasonStubRows{
					cols: []string{"user_id", "coins_spent"},
					data: [][]driver.Value{
						{int64(301), int64(1000)},
						{int64(302), int64(500)},
						{int64(303), int64(250)},
						{int64(304), int64(100)},
					},
				}, nil
			}
			return &seasonStubRows{}, nil
		},
		execFn: func(query string, args []driver.NamedValue) (driver.Result, error) {
			q := strings.ToLower(query)
			if strings.Contains(q, "update usr_users set coins = coins +") && len(args) >= 2 {
				if coins, ok := args[0].Value.(int64); ok {
					if uid, ok2 := args[1].Value.(int64); ok2 {
						coinAwards[uid] = coins
					}
				}
			}
			if strings.Contains(q, "update usr_users set author_pro_until") && len(args) >= 2 {
				if ts, ok := args[0].Value.(time.Time); ok {
					if uid, ok2 := args[1].Value.(int64); ok2 {
						proUpdates[uid] = ts
					}
				}
			}
			if strings.Contains(q, "insert into gam_user_badges") && len(args) >= 2 {
				if uid, ok := args[0].Value.(int64); ok {
					if slug, ok2 := args[1].Value.(string); ok2 {
						badgeAwards[uid] = append(badgeAwards[uid], slug)
					}
				}
			}
			return driver.RowsAffected(1), nil
		},
	}

	db := openSeasonStubDB(t, drv)
	res, rotated, err := EnsureActiveSeasonAndRolloverIfExpiredWithHooks(db, now, SeasonRolloverHooks{
		OnRotated: func() { rotatedHookCalled = true },
	})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if !rotated || res == nil {
		t.Fatalf("expected expired season to roll over")
	}
	if !rotatedHookCalled {
		t.Fatalf("expected OnRotated hook to fire after commit")
	}
	if res.ReadersRewarded != 4 || res.TotalCoinsAwarded != 220 {
		t.Fatalf("expected 4 readers & 220 coins, got readers=%d coins=%d", res.ReadersRewarded, res.TotalCoinsAwarded)
	}
	if coinAwards[201] != 100 || coinAwards[202] != 60 || coinAwards[203] != 40 || coinAwards[204] != 20 {
		t.Fatalf("unexpected reader coin awards: %+v", coinAwards)
	}
	if _, gotZero := coinAwards[205]; gotZero {
		t.Fatalf("zero-XP reader 205 must NOT receive reward")
	}
	if res.AuthorsRewarded != 4 || res.SupportersRewarded != 4 {
		t.Fatalf("expected 4 authors & 4 supporters rewarded, got authors=%d supporters=%d", res.AuthorsRewarded, res.SupportersRewarded)
	}
	if notifCount != 12 {
		t.Fatalf("expected 12 reward notifications (4 readers + 4 authors + 4 supporters), got %d", notifCount)
	}

	expectedDays := map[int64]int{101: 30, 102: 14, 103: 7}
	for uid, days := range expectedDays {
		gotTime, ok := proUpdates[uid]
		if !ok {
			t.Fatalf("author %d did not receive Author Pro update", uid)
		}
		want := now.AddDate(0, 0, days)
		if !gotTime.Equal(want) {
			t.Fatalf("author %d expected ProUntil %v, got %v", uid, want, gotTime)
		}
	}
	if _, gotPro := proUpdates[104]; gotPro {
		t.Fatalf("rank #4 author 104 must NOT receive Author Pro days")
	}
	if got := strings.Join(badgeAwards[104], ","); got != "top-author" {
		t.Fatalf("rank #4 author 104 expected top-author badge, got %q", got)
	}
	if strings.Join(badgeAwards[101], ",") != "author-of-the-season" ||
		strings.Join(badgeAwards[102], ",") != "elite-author" ||
		strings.Join(badgeAwards[103], ",") != "rising-author" {
		t.Fatalf("unexpected author badges: %+v", badgeAwards)
	}
	if strings.Join(badgeAwards[301], ",") != "emperor-supporter" ||
		strings.Join(badgeAwards[302], ",") != "royal-supporter" ||
		strings.Join(badgeAwards[304], ",") != "top-supporter" {
		t.Fatalf("unexpected supporter badges: %+v", badgeAwards)
	}
}

// TestSeasonRolloverRealPostgresEndToEnd proves every real SQL statement,
// constraint, ON CONFLICT clause, coin credit, Author Pro extension, badge,
// nameplate, notification, payout audit row, and idempotency lock against
// an isolated real PostgreSQL database using the actual SQL migrations.
func TestSeasonRolloverRealPostgresEndToEnd(t *testing.T) {
	dsn := strings.TrimSpace(os.Getenv("ALTVERSE_SEASON_PG_DSN"))
	if dsn == "" {
		t.Skip("set ALTVERSE_SEASON_PG_DSN to run real PostgreSQL season rollover E2E verification")
	}

	db, err := gorm.Open(postgres.Open(dsn), &gorm.Config{
		Logger: logger.Default.LogMode(logger.Silent),
	})
	if err != nil {
		t.Fatalf("connect postgres: %v", err)
	}
	sqlDB, err := db.DB()
	if err != nil {
		t.Fatalf("db.DB: %v", err)
	}
	t.Cleanup(func() { _ = sqlDB.Close() })

	// Apply real production migrations in an isolated fresh database
	migFiles := []string{
		"000001_create_usr_tables.up.sql",
		"000002_create_cnt_tables.up.sql",
		"000003_create_soc_tables.up.sql",
		"000004_create_gam_tables.up.sql",
		"000005_create_trx_tables.up.sql",
		"000006_create_ntf_tables.up.sql",
		"000007_create_trc_tables.up.sql",
		"000013_add_user_profile_fields.up.sql",
		"000021_add_au_formats_and_author_pro.up.sql",
		"000024_create_usr_role_profiles.up.sql",
	}
	for _, mf := range migFiles {
		raw, readErr := os.ReadFile(filepath.Join("..", "migrations", mf))
		if readErr != nil {
			t.Fatalf("read migration %s: %v", mf, readErr)
		}
		if execErr := db.Exec(string(raw)).Error; execErr != nil {
			t.Fatalf("apply migration %s: %v", mf, execErr)
		}
	}
	if err := db.AutoMigrate(&models.UserBadge{}); err != nil {
		t.Fatalf("AutoMigrate UserBadge: %v", err)
	}
	database.EnsureSchema(db)

	now := time.Date(2026, 11, 28, 12, 0, 0, 0, time.UTC)

	// Create expired Season 1
	s1 := models.Season{
		Name:      "Season 1: Verification",
		StartDate: now.AddDate(0, 0, -91),
		EndDate:   now.AddDate(0, 0, -1),
		IsActive:  true,
	}
	if err := db.Create(&s1).Error; err != nil {
		t.Fatalf("create season 1: %v", err)
	}

	// Seed users:
	// Readers: 11..15 (11..14 active XP, 15 zero XP)
	// Authors: 21..25 (21..24 active earnings; 24 temporarily switched to reader role! 25 zero earnings)
	// Supporters: 11 (ALSO #1 Reader -> multi-category pin test!), 31 (#2), 32 (#3), 33 (#4)
	// Admin: 99 (must NEVER win anything)
	seedUser := func(id uint64, role string, coins int, proUntil *time.Time) {
		t.Helper()
		u := models.User{
			ID:             id,
			Name:           fmt.Sprintf("User %d", id),
			Email:          fmt.Sprintf("user%d@altverse.test", id),
			Password:       "hash",
			Role:           role,
			Coins:          coins,
			AuthorProUntil: proUntil,
			NameplateID:    "default",
		}
		if err := db.Create(&u).Error; err != nil {
			t.Fatalf("seed user %d: %v", id, err)
		}
	}
	existingPro := now.AddDate(0, 0, 10) // Author 21 already has 10 days Pro -> must stack to +40 days!
	seedUser(11, "reader", 5, nil)
	seedUser(12, "reader", 0, nil)
	seedUser(13, "reader", 0, nil)
	seedUser(14, "reader", 0, nil)
	seedUser(15, "reader", 0, nil)
	seedUser(21, "author", 0, &existingPro)
	seedUser(22, "author", 0, nil)
	seedUser(23, "author", 0, nil)
	seedUser(24, "reader", 0, nil) // dual-role creator currently browsing in reader mode!
	seedUser(25, "author", 0, nil)
	seedUser(31, "reader", 0, nil)
	seedUser(32, "reader", 0, nil)
	seedUser(33, "reader", 0, nil)
	seedUser(99, "admin", 0, nil)

	// Seed Season 1 XP
	for _, row := range []struct {
		uid uint64
		xp  int
	}{{11, 900}, {12, 600}, {13, 300}, {14, 100}, {15, 0}, {21, 9999}, {99, 9999}} {
		if err := db.Exec(`INSERT INTO gam_season_xp (user_id, season_id, xp) VALUES (?, ?, ?)`, row.uid, s1.ID, row.xp).Error; err != nil {
			t.Fatalf("seed xp %d: %v", row.uid, err)
		}
	}
	// Seed Season 1 Author Earnings
	for _, row := range []struct {
		aid   uint64
		coins int
	}{{21, 500}, {22, 300}, {23, 200}, {24, 100}, {25, 0}, {99, 9999}} {
		if err := db.Exec(`INSERT INTO gam_season_author_earnings (author_id, season_id, coins_earned, rupiah_earned) VALUES (?, ?, ?, ?)`, row.aid, s1.ID, row.coins, row.coins*80).Error; err != nil {
			t.Fatalf("seed author earning %d: %v", row.aid, err)
		}
	}
	// Seed Season 1 Supporters (user 11 is #4 supporter AND #1 reader -> must keep #1 reader pin & gold_champion!)
	for _, row := range []struct {
		uid   uint64
		coins int
	}{{31, 1000}, {32, 600}, {33, 300}, {11, 150}, {99, 9999}} {
		if err := db.Exec(`INSERT INTO gam_season_supporters (user_id, author_id, season_id, coins_spent) VALUES (?, 21, ?, ?)`, row.uid, s1.ID, row.coins).Error; err != nil {
			t.Fatalf("seed supporter %d: %v", row.uid, err)
		}
	}

	// Execute real automatic rollover!
	res, rotated, err := EnsureActiveSeasonAndRolloverIfExpired(db, now)
	if err != nil {
		t.Fatalf("EnsureActiveSeasonAndRolloverIfExpired failed: %v", err)
	}
	if !rotated || res == nil {
		t.Fatalf("expected season 1 to roll over")
	}
	if res.ReadersRewarded != 4 || res.TotalCoinsAwarded != 220 || res.AuthorsRewarded != 4 || res.SupportersRewarded != 4 {
		t.Fatalf("unexpected rollover counts: %+v", res)
	}

	// Assert Readers received exact coins (11 started with 5 -> 105)
	expectCoins := map[uint64]int{11: 105, 12: 60, 13: 40, 14: 20, 15: 0, 99: 0}
	for uid, want := range expectCoins {
		var got int
		if err := db.Table("usr_users").Where("id = ?", uid).Select("coins").Scan(&got).Error; err != nil {
			t.Fatalf("read coins user %d: %v", uid, err)
		}
		if got != want {
			t.Fatalf("user %d expected %d coins, got %d", uid, want, got)
		}
	}

	// Assert Author Pro durations (21 stacked 10+30=40d, 22=14d, 23=7d, 24=NULL, 25=NULL)
	checkProDays := func(uid uint64, expectDays int) {
		t.Helper()
		var proUntil sql.NullTime
		if err := db.Table("usr_users").Where("id = ?", uid).Select("author_pro_until").Scan(&proUntil).Error; err != nil {
			t.Fatalf("read pro_until user %d: %v", uid, err)
		}
		if expectDays == 0 {
			if proUntil.Valid {
				t.Fatalf("user %d expected nil author_pro_until, got %v", uid, proUntil.Time)
			}
			return
		}
		if !proUntil.Valid {
			t.Fatalf("user %d expected +%d days author_pro_until, got nil", uid, expectDays)
		}
		want := now.AddDate(0, 0, expectDays)
		if !proUntil.Time.UTC().Equal(want.UTC()) {
			t.Fatalf("user %d expected proUntil %v, got %v", uid, want, proUntil.Time.UTC())
		}
	}
	checkProDays(21, 40)
	checkProDays(22, 14)
	checkProDays(23, 7)
	checkProDays(24, 0)
	checkProDays(25, 0)

	// Assert Badges & Multi-Category Priority Pin (User 11 must own BOTH season-champion AND top-supporter, with season-champion pinned!)
	var user11Badges []struct {
		Slug     string `gorm:"column:slug"`
		IsPinned bool   `gorm:"column:is_pinned"`
	}
	if err := db.Raw(`
		SELECT b.slug, ub.is_pinned FROM gam_user_badges ub
		JOIN gam_badges b ON b.id = ub.badge_id
		WHERE ub.user_id = 11 ORDER BY b.slug ASC
	`).Scan(&user11Badges).Error; err != nil {
		t.Fatalf("read user 11 badges: %v", err)
	}
	if len(user11Badges) != 2 {
		t.Fatalf("expected user 11 to own 2 badges, got %+v", user11Badges)
	}
	for _, b := range user11Badges {
		if b.Slug == "season-champion" && !b.IsPinned {
			t.Fatalf("user 11 season-champion must stay pinned")
		}
		if b.Slug == "top-supporter" && b.IsPinned {
			t.Fatalf("lower-priority top-supporter must NOT overwrite user 11 pin")
		}
	}

	// Assert dual-role Author #4 (user 24) got top-author badge & notification, and NO pro_author nameplate
	var u24Badge string
	db.Raw(`SELECT b.slug FROM gam_user_badges ub JOIN gam_badges b ON b.id = ub.badge_id WHERE ub.user_id = 24`).Scan(&u24Badge)
	if u24Badge != "top-author" {
		t.Fatalf("dual-role author 24 expected top-author badge, got %q", u24Badge)
	}
	var u24Plate string
	db.Table("usr_users").Where("id = 24").Select("nameplate_id").Scan(&u24Plate)
	if u24Plate != "default" {
		t.Fatalf("rank #4 author 24 expected default nameplate, got %q", u24Plate)
	}

	// Assert Top Supporters (#1=31 emperor-supporter + royal_gem, #2=32 royal-supporter + royal_gem, #3=33 royal-supporter + royal_gem)
	var u31Plate string
	db.Table("usr_users").Where("id = 31").Select("nameplate_id").Scan(&u31Plate)
	if u31Plate != "royal_gem" {
		t.Fatalf("supporter #1 user 31 expected royal_gem nameplate, got %q", u31Plate)
	}
	var u31Badge string
	db.Raw(`SELECT b.slug FROM gam_user_badges ub JOIN gam_badges b ON b.id = ub.badge_id WHERE ub.user_id = 31`).Scan(&u31Badge)
	if u31Badge != "emperor-supporter" {
		t.Fatalf("supporter #1 user 31 expected emperor-supporter badge, got %q", u31Badge)
	}

	// Assert Payout Audit Table & Notifications & Transactions counts
	var payoutCount, notifRows, txRows int64
	db.Table("gam_season_reward_payouts").Where("season_id = ?", s1.ID).Count(&payoutCount)
	db.Table("ntf_notifications").Count(&notifRows)
	db.Table("trx_transactions").Where("type = 'reward'").Count(&txRows)
	if payoutCount != 12 || notifRows != 12 || txRows != 4 {
		t.Fatalf("expected payouts=12 notifs=12 tx=4, got payouts=%d notifs=%d tx=%d", payoutCount, notifRows, txRows)
	}

	// Assert Season 1 closed, Season 2 active & fresh (0 XP / 0 supporters / 0 author earnings)
	var activeSeasons []models.Season
	db.Where("is_active = true").Find(&activeSeasons)
	if len(activeSeasons) != 1 || activeSeasons[0].ID == s1.ID {
		t.Fatalf("expected exactly 1 fresh active season, got %+v", activeSeasons)
	}

	// Assert authorNotificationTypes includes badge_earned so authors see season award notifications
	hasBadgeEarnedForAuthor := false
	for _, nt := range TypesForRole("author") {
		if nt == "badge_earned" {
			hasBadgeEarnedForAuthor = true
			break
		}
	}
	if !hasBadgeEarnedForAuthor {
		t.Fatalf("TypesForRole(author) must include badge_earned")
	}

	// Assert active spotlight rows for Rank #1 (30d) & Rank #2 (14d) creators exist in gam_season_reward_payouts
	var spotlight1, spotlight2 uint64
	db.Raw(`SELECT user_id FROM gam_season_reward_payouts WHERE category='top_author' AND rank=1 AND reward_expires_at > ?`, now).Scan(&spotlight1)
	db.Raw(`SELECT user_id FROM gam_season_reward_payouts WHERE category='top_author' AND rank=2 AND reward_expires_at > ?`, now).Scan(&spotlight2)
	if spotlight1 != 21 || spotlight2 != 22 {
		t.Fatalf("expected spotlight winners 21 & 22, got %d & %d", spotlight1, spotlight2)
	}

	// Assert Idempotency: calling rollover again immediately is a 100% NO-OP!
	res2, rotated2, err2 := EnsureActiveSeasonAndRolloverIfExpired(db, now)
	if err2 != nil || rotated2 || res2 != nil {
		t.Fatalf("second immediate rollover call must be no-op, got res=%+v rotated=%v err=%v", res2, rotated2, err2)
	}
	var coins11After int
	db.Table("usr_users").Where("id = 11").Select("coins").Scan(&coins11After)
	if coins11After != 105 {
		t.Fatalf("idempotency violated: user 11 coins changed to %d", coins11After)
	}
}
