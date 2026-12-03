package services

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"

	"aureader/backend/config"
	"aureader/backend/errorhandler"
	"aureader/backend/pkg/r2"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

func TestParseAdminDeleteConfirmation(t *testing.T) {
	for _, valid := range []string{"HAPUS", "hapus", "  Hapus ", "DELETE", "delete", " Delete "} {
		if !ParseAdminDeleteConfirmation(valid) {
			t.Fatalf("expected valid confirmation %q", valid)
		}
	}
	for _, invalid := range []string{"", "   ", "YES", "BAN", "HAPUS SEKARANG", "DROP", "123"} {
		if ParseAdminDeleteConfirmation(invalid) {
			t.Fatalf("expected invalid confirmation %q", invalid)
		}
	}
}

func TestExtractAdminDeleteMediaRefs(t *testing.T) {
	prev := config.App
	config.App = &config.Config{
		AppURL:      "https://api.altverse.test",
		R2PublicURL: "https://cdn.altverse.test",
	}
	t.Cleanup(func() { config.App = prev })

	ref := `{"r2_key":"au-modern/episodes/ep-1.json","public_url":"https://cdn.altverse.test/au-modern/episodes/ep-1.json"}`
	payload := `{"scenes":[{"id":"s1","mediaUrl":"https://cdn.altverse.test/au-modern/media/chat-1.webp"},{"id":"s2","imageUrl":"/api/v1/images/episodes/legacy.png"},{"id":"s3","url":"https://thirdparty.invalid/not-ours.png"}]}`

	refs := extractMediaRefsFromInputs([]string{
		ref,
		payload,
		"r2://covers/series-1.webp",
		"https://api.altverse.test/api/images/avatars/u-1.webp",
		"classic/panels/p-1.webp",
		"https://external.example.org/banner.jpg",
	}, false)

	want := map[string]bool{
		"au-modern/episodes/ep-1.json":    true,
		"au-modern/media/chat-1.webp":     true,
		"episodes/legacy.png":             true,
		"covers/series-1.webp":            true,
		"avatars/u-1.webp":                true,
		"classic/panels/p-1.webp":         true,
	}
	got := make(map[string]bool, len(refs))
	for _, k := range refs {
		got[k] = true
	}
	for k := range want {
		if !got[k] {
			t.Fatalf("missing extracted key %q in %v", k, refs)
		}
	}
	if got["not-ours.png"] || got["banner.jpg"] {
		t.Fatalf("external third-party URL leaked into R2 keys: %v", refs)
	}
}

type adminDeleteFakeStep struct {
	match    string
	isQuery  bool
	columns  []string
	rows     [][]driver.Value
	affected int64
	err      error
}

type adminDeleteFakeRecorder struct {
	mu       sync.Mutex
	queries  []string
	args     [][]any
	steps    []adminDeleteFakeStep
	idx      int
}

func (r *adminDeleteFakeRecorder) next(kind, sqlText string, args []driver.NamedValue) (adminDeleteFakeStep, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	norm := strings.Join(strings.Fields(sqlText), " ")
	matchTarget := strings.ReplaceAll(norm, `"`, "")
	r.queries = append(r.queries, kind+": "+norm)
	flat := make([]any, len(args))
	for i, a := range args {
		flat[i] = a.Value
	}
	r.args = append(r.args, flat)

	if len(r.steps) == 0 {
		return adminDeleteFakeStep{affected: 1}, nil
	}
	if r.idx < len(r.steps) && strings.Contains(matchTarget, r.steps[r.idx].match) {
		step := r.steps[r.idx]
		r.idx++
		return step, step.err
	}
	for _, s := range r.steps {
		if s.match != "" && strings.Contains(matchTarget, s.match) {
			return s, s.err
		}
	}
	return adminDeleteFakeStep{affected: 1}, nil
}

type adminDeleteDriver struct {
	rec *adminDeleteFakeRecorder
}

func (d *adminDeleteDriver) Open(string) (driver.Conn, error) {
	return &adminDeleteConn{rec: d.rec}, nil
}

type adminDeleteConn struct{ rec *adminDeleteFakeRecorder }

func (c *adminDeleteConn) Prepare(string) (driver.Stmt, error) { return nil, errors.New("not implemented") }
func (c *adminDeleteConn) Close() error                       { return nil }
func (c *adminDeleteConn) Begin() (driver.Tx, error)          { return c.BeginTx(context.Background(), driver.TxOptions{}) }
func (c *adminDeleteConn) BeginTx(context.Context, driver.TxOptions) (driver.Tx, error) {
	return &adminDeleteTx{}, nil
}
func (c *adminDeleteConn) ExecContext(_ context.Context, query string, args []driver.NamedValue) (driver.Result, error) {
	step, err := c.rec.next("EXEC", query, args)
	if err != nil {
		return nil, err
	}
	return driver.RowsAffected(step.affected), nil
}
func (c *adminDeleteConn) QueryContext(_ context.Context, query string, args []driver.NamedValue) (driver.Rows, error) {
	step, err := c.rec.next("QUERY", query, args)
	if err != nil {
		return nil, err
	}
	cols := step.columns
	if len(cols) == 0 {
		cols = []string{"id"}
	}
	return &adminDeleteRows{cols: cols, data: step.rows}, nil
}

type adminDeleteTx struct{}

func (adminDeleteTx) Commit() error   { return nil }
func (adminDeleteTx) Rollback() error { return nil }

type adminDeleteRows struct {
	cols []string
	data [][]driver.Value
	pos  int
}

func (r *adminDeleteRows) Columns() []string { return r.cols }
func (r *adminDeleteRows) Close() error      { return nil }
func (r *adminDeleteRows) Next(dest []driver.Value) error {
	if r.pos >= len(r.data) {
		return io.EOF
	}
	copy(dest, r.data[r.pos])
	r.pos++
	return nil
}

func newAdminDeleteMockDB(t *testing.T, steps []adminDeleteFakeStep) (*gorm.DB, *adminDeleteFakeRecorder) {
	t.Helper()
	rec := &adminDeleteFakeRecorder{steps: steps}
	connector := &adminDeleteConnector{drv: &adminDeleteDriver{rec: rec}}
	sqlDB := sql.OpenDB(connector)
	t.Cleanup(func() { _ = sqlDB.Close() })
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: sqlDB, PreferSimpleProtocol: true}), &gorm.Config{
		Logger: logger.Default.LogMode(logger.Silent),
	})
	if err != nil {
		t.Fatal(err)
	}
	return db, rec
}

type adminDeleteConnector struct{ drv driver.Driver }

func (c *adminDeleteConnector) Connect(context.Context) (driver.Conn, error) { return c.drv.Open("") }
func (c *adminDeleteConnector) Driver() driver.Driver                        { return c.drv }

func newFakeR2ForAdminDelete(t *testing.T) (*r2.Client, *[]string) {
	t.Helper()
	var mu sync.Mutex
	var deleted []string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodDelete {
			mu.Lock()
			deleted = append(deleted, strings.TrimPrefix(r.URL.Path, "/test-bucket/"))
			mu.Unlock()
			w.WriteHeader(http.StatusNoContent)
			return
		}
		w.WriteHeader(http.StatusNotFound)
	}))
	t.Cleanup(srv.Close)
	cli, err := r2.New(r2.Config{
		Endpoint:  srv.URL,
		AccessKey: "test-ak",
		SecretKey: "test-sk",
		Bucket:    "test-bucket",
		PublicURL: "https://cdn.altverse.test",
	})
	if err != nil {
		t.Fatal(err)
	}
	return cli, &deleted
}

func TestAdminDeleteUserRejectsSelfAndAdminBeforeAndDuringTx(t *testing.T) {
	db, rec := newAdminDeleteMockDB(t, []adminDeleteFakeStep{
		{
			match:   "FROM usr_users",
			columns: []string{"id", "role", "avatar_url", "banner_url"},
			rows:    [][]driver.Value{{int64(7), "admin", nil, nil}},
		},
	})

	if _, err := AdminDeleteUser(context.Background(), db, 10, 10, "HAPUS", AdminDeleteOptions{}); err == nil {
		t.Fatal("expected self-delete rejection")
	}
	if _, err := AdminDeleteUser(context.Background(), db, 10, 5, "WRONG", AdminDeleteOptions{}); err == nil {
		t.Fatal("expected invalid confirmation rejection")
	}

	_, err := AdminDeleteUser(context.Background(), db, 10, 7, "DELETE", AdminDeleteOptions{})
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) || appErr.Code != http.StatusForbidden {
		t.Fatalf("expected 403 AppError deleting admin user, got %v queries=%v", err, rec.queries)
	}
	for _, q := range rec.queries {
		if strings.Contains(q, "DELETE FROM usr_users") {
			t.Fatalf("unexpected delete executed for protected admin account: %v", rec.queries)
		}
	}
}

func TestAdminDeleteSeriesCascadesCleansR2AndInvalidatesMasterlist(t *testing.T) {
	prev := config.App
	config.App = &config.Config{R2PublicURL: "https://cdn.altverse.test"}
	t.Cleanup(func() { config.App = prev })

	r2Client, deletedR2 := newFakeR2ForAdminDelete(t)
	steps := []adminDeleteFakeStep{
		// Match post-commit ref checks cleanly without colliding with subquery SELECTs.
		{
			match:   "SELECT ( EXISTS",
			columns: []string{"exists"},
			rows:    [][]driver.Value{{false}},
		},
		{
			match:   "SELECT EXISTS (SELECT 1 FROM cnt_episodes",
			columns: []string{"exists"},
			rows:    [][]driver.Value{{false}},
		},
		{
			match:   "SELECT id, author_id, title",
			columns: []string{"id", "author_id", "title", "cover_url", "banner_url", "phone_config", "characters"},
			rows:    [][]driver.Value{{int64(42), int64(5), "Test Series", "https://cdn.altverse.test/covers/s42.webp", nil, nil, nil}},
		},
		{
			match:   "SELECT id, music_url",
			columns: []string{"id", "music_url", "au_script", "modern_draft", "modern_published"},
			rows:    [][]driver.Value{{int64(101), "music/ep101.mp3", `{"r2_key":"au-modern/episodes/ep101.json"}`, nil, nil}},
		},
		{
			match:   "SELECT episode_id, image_url FROM cnt_pages",
			columns: []string{"episode_id", "image_url"},
			rows:    [][]driver.Value{{int64(101), "episodes/101/p1.webp"}},
		},
		{
			match:   "SELECT id, episode_id, render_r2_key FROM classic_panels",
			columns: []string{"id", "episode_id", "render_r2_key"},
			rows:    [][]driver.Value{{int64(501), int64(101), "classic/panels/p501.webp"}},
		},
		{
			match:   "SELECT avatar_r2_key FROM classic_characters",
			columns: []string{"avatar_r2_key"},
			rows:    [][]driver.Value{{"avatars/char-1.webp"}},
		},
		{
			match:   "SELECT r2_key FROM classic_series_assets",
			columns: []string{"r2_key"},
			rows:    [][]driver.Value{{"classic/assets/shared.webp"}},
		},
	}
	db, rec := newAdminDeleteMockDB(t, steps)

	var invalidated []uint64
	res, err := AdminDeleteSeries(context.Background(), db, 42, "HAPUS", AdminDeleteOptions{
		Storage: r2Client,
		InvalidateMasterlist: func(id uint64) {
			invalidated = append(invalidated, id)
		},
	})
	if err != nil {
		t.Fatalf("AdminDeleteSeries failed: %v queries=%v", err, rec.queries)
	}
	if res.TargetID != 42 || len(invalidated) != 1 || invalidated[0] != 42 {
		t.Fatalf("unexpected result or masterlist invalidation: res=%+v invalidated=%v", res, invalidated)
	}

	joinedSQL := strings.Join(rec.queries, "\n")
	for _, must := range []string{
		"DELETE FROM ai_generation_logs",
		"DELETE FROM classic_render_jobs",
		"DELETE FROM cnt_pages",
		"DELETE FROM classic_panels",
		"DELETE FROM cnt_episodes",
		"DELETE FROM cnt_series WHERE id IN",
		"UPDATE sys_media_objects",
	} {
		if !strings.Contains(joinedSQL, must) {
			t.Fatalf("expected SQL containing %q, got:\n%s", must, joinedSQL)
		}
	}
	if len(*deletedR2) == 0 {
		t.Fatalf("expected unreferenced R2 objects to be deleted; queries=%v", rec.queries)
	}
	deletedSet := make(map[string]bool, len(*deletedR2))
	for _, k := range *deletedR2 {
		deletedSet[k] = true
	}
	if !deletedSet["covers/s42.webp"] || !deletedSet["au-modern/episodes/ep101.json"] {
		t.Fatalf("expected series cover and au_script JSON deleted from R2, got %v", *deletedR2)
	}
}

func TestAdminDeleteEpisodeUpdatesParentSeriesTotals(t *testing.T) {
	steps := []adminDeleteFakeStep{
		{
			match:   "FROM cnt_episodes",
			columns: []string{"id", "series_id", "music_url", "au_script", "modern_draft", "modern_published"},
			rows:    [][]driver.Value{{int64(99), int64(12), nil, nil, nil, nil}},
		},
		{
			match:   "FROM cnt_pages",
			columns: []string{"episode_id", "image_url"},
			rows:    nil,
		},
		{
			match:   "FROM classic_panels",
			columns: []string{"id", "episode_id", "render_r2_key"},
			rows:    nil,
		},
	}
	db, rec := newAdminDeleteMockDB(t, steps)
	var invalidated []uint64
	res, err := AdminDeleteEpisode(context.Background(), db, 99, "DELETE", AdminDeleteOptions{
		InvalidateMasterlist: func(id uint64) {
			invalidated = append(invalidated, id)
		},
	})
	if err != nil {
		t.Fatalf("AdminDeleteEpisode failed: %v queries=%v", err, rec.queries)
	}
	if res.TargetID != 99 || res.DeletedEpisodeCount != 1 {
		t.Fatalf("unexpected result: %+v", res)
	}
	if len(invalidated) != 1 || invalidated[0] != 12 {
		t.Fatalf("expected parent series 12 masterlist invalidated, got %v", invalidated)
	}
	joinedSQL := strings.Join(rec.queries, "\n")
	if strings.Contains(joinedSQL, "ai_series_memories") {
		t.Fatalf("episode delete must not query ai_series_memories (has no episode_id), got:\n%s", joinedSQL)
	}
	if !strings.Contains(joinedSQL, "DELETE FROM cnt_episodes WHERE id IN") {
		t.Fatalf("expected cnt_episodes delete, got:\n%s", joinedSQL)
	}
	if !strings.Contains(joinedSQL, fmt.Sprintf("UPDATE cnt_series SET total_views")) {
		t.Fatalf("expected parent series total_views recalculation, got:\n%s", joinedSQL)
	}
}

func TestAdminDeleteUserCascadesWorksFinanceSocialAndR2(t *testing.T) {
	prev := config.App
	config.App = &config.Config{R2PublicURL: "https://cdn.altverse.test"}
	t.Cleanup(func() { config.App = prev })

	r2Client, deletedR2 := newFakeR2ForAdminDelete(t)
	steps := []adminDeleteFakeStep{
		{
			match:   "SELECT ( EXISTS",
			columns: []string{"exists"},
			rows:    [][]driver.Value{{false}},
		},
		{
			match:   "SELECT EXISTS (SELECT 1 FROM cnt_episodes",
			columns: []string{"exists"},
			rows:    [][]driver.Value{{false}},
		},
		{
			match:   "SELECT id, role, avatar_url, banner_url FROM usr_users",
			columns: []string{"id", "role", "avatar_url", "banner_url"},
			rows:    [][]driver.Value{{int64(25), "author", "avatars/u25.webp", "banners/u25.webp"}},
		},
		{
			match:   "SELECT avatar_url, banner_url FROM usr_role_profiles",
			columns: []string{"avatar_url", "banner_url"},
			rows:    [][]driver.Value{{"avatars/u25-author.webp", nil}},
		},
		{
			match:   "SELECT payment_url FROM trx_top_ups",
			columns: []string{"payment_url"},
			rows:    [][]driver.Value{{"proofs/u25-receipt.webp"}},
		},
		{
			match:   "SELECT id FROM cnt_series WHERE author_id",
			columns: []string{"id"},
			rows:    [][]driver.Value{{int64(88)}},
		},
		{
			match:   "SELECT id, author_id, title",
			columns: []string{"id", "author_id", "title", "cover_url", "banner_url", "phone_config", "characters"},
			rows:    [][]driver.Value{{int64(88), int64(25), "Tester Work", "covers/s88.webp", nil, nil, nil}},
		},
		{
			match:   "SELECT id, music_url",
			columns: []string{"id", "music_url", "au_script", "modern_draft", "modern_published"},
			rows:    nil,
		},
		{
			match:   "SELECT avatar_r2_key FROM classic_characters",
			columns: []string{"avatar_r2_key"},
			rows:    nil,
		},
		{
			match:   "SELECT r2_key FROM classic_series_assets",
			columns: []string{"r2_key"},
			rows:    nil,
		},
		{
			match:    "DELETE FROM usr_users",
			affected: 1,
		},
		{
			match:   "SELECT count(*) FROM trx_top_ups",
			columns: []string{"count"},
			rows:    [][]driver.Value{{int64(0)}},
		},
	}
	db, rec := newAdminDeleteMockDB(t, steps)
	var invalidated []uint64
	res, err := AdminDeleteUser(context.Background(), db, 1, 25, "hapus", AdminDeleteOptions{
		Storage: r2Client,
		InvalidateMasterlist: func(id uint64) {
			invalidated = append(invalidated, id)
		},
	})
	if err != nil {
		t.Fatalf("AdminDeleteUser failed: %v queries=%v", err, rec.queries)
	}
	if res.TargetID != 25 || len(res.DeletedSeriesIDs) != 1 || res.DeletedSeriesIDs[0] != 88 {
		t.Fatalf("unexpected delete user result: %+v", res)
	}
	if len(invalidated) != 1 || invalidated[0] != 88 {
		t.Fatalf("expected series 88 masterlist invalidated, got %v", invalidated)
	}
	joinedSQL := strings.Join(rec.queries, "\n")
	for _, must := range []string{
		"DELETE FROM usr_refresh_tokens",
		"DELETE FROM trx_episode_unlocks",
		"DELETE FROM trx_transactions",
		"DELETE FROM trx_top_ups",
		"DELETE FROM trx_withdrawals",
		"DELETE FROM gam_user_xp",
		"DELETE FROM ntf_notifications",
		"DELETE FROM soc_follows",
		"DELETE FROM soc_reports",
		"DELETE FROM cnt_series WHERE id IN",
		"DELETE FROM usr_users WHERE id =",
	} {
		if !strings.Contains(joinedSQL, must) {
			t.Fatalf("expected SQL containing %q, got:\n%s", must, joinedSQL)
		}
	}
	deletedSet := make(map[string]bool, len(*deletedR2))
	for _, k := range *deletedR2 {
		deletedSet[k] = true
	}
	for _, wantKey := range []string{"avatars/u25.webp", "avatars/u25-author.webp", "banners/u25.webp", "covers/s88.webp", "proofs/u25-receipt.webp"} {
		if !deletedSet[wantKey] {
			t.Fatalf("expected R2 key %q deleted, got %v", wantKey, *deletedR2)
		}
	}
}

func TestAdminDeleteSkipsR2DeletionWhenStillReferenced(t *testing.T) {
	r2Client, deletedR2 := newFakeR2ForAdminDelete(t)
	steps := []adminDeleteFakeStep{
		{
			match:   "SELECT ( EXISTS",
			columns: []string{"exists"},
			rows:    [][]driver.Value{{true}},
		},
		{
			match:   "SELECT id, author_id, title",
			columns: []string{"id", "author_id", "title", "cover_url", "banner_url", "phone_config", "characters"},
			rows:    [][]driver.Value{{int64(77), int64(5), "Shared Asset Series", "covers/shared.webp", nil, nil, nil}},
		},
		{
			match:   "SELECT id, music_url",
			columns: []string{"id", "music_url", "au_script", "modern_draft", "modern_published"},
			rows:    nil,
		},
		{
			match:   "SELECT avatar_r2_key FROM classic_characters",
			columns: []string{"avatar_r2_key"},
			rows:    nil,
		},
		{
			match:   "SELECT r2_key FROM classic_series_assets",
			columns: []string{"r2_key"},
			rows:    nil,
		},
	}
	db, _ := newAdminDeleteMockDB(t, steps)
	res, err := AdminDeleteSeries(context.Background(), db, 77, "DELETE", AdminDeleteOptions{Storage: r2Client})
	if err != nil {
		t.Fatalf("AdminDeleteSeries failed: %v", err)
	}
	if res.DeletedR2Objects != 0 || len(*deletedR2) != 0 {
		t.Fatalf("expected referenced R2 asset kept untouched, deleted=%v", *deletedR2)
	}
}
