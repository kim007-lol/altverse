package repositories

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"errors"
	"fmt"
	"io"
	"regexp"
	"strings"
	"testing"

	"aureader/backend/models"
	"github.com/jackc/pgx/v5/pgconn"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

// A strict in-memory SQL driver: no DSN, network, migrations or real database.
// Kept local because this workspace has no sqlmock dependency.
type episodeSQLStep struct {
	pattern string
	columns []string
	values  [][]driver.Value
	err     error
	check   func([]driver.NamedValue)
}
type episodeSQL struct {
	t     *testing.T
	steps []episodeSQLStep
}

// take tidak boleh memanggil t.Fatalf: ia berjalan di dalam callback driver
// database/sql. Goexit dari Fatalf membuat defer Rollback GORM deadlock
// menunggu closemu Tx, dan test menggantung sampai timeout 10 menit.
// Ketidakcocokan dikembalikan sebagai error supaya gagal cepat dan jelas.
func (s *episodeSQL) take(query string, args []driver.NamedValue) (episodeSQLStep, error) {
	if len(s.steps) == 0 {
		return episodeSQLStep{}, fmt.Errorf("unexpected SQL: %s", query)
	}
	step := s.steps[0]
	s.steps = s.steps[1:]
	if !regexp.MustCompile(step.pattern).MatchString(query) {
		return episodeSQLStep{}, fmt.Errorf("SQL = %s; want %s", query, step.pattern)
	}
	if step.check != nil {
		step.check(args)
	}
	return step, nil
}
func (s *episodeSQL) Connect(context.Context) (driver.Conn, error) { return &episodeConn{s}, nil }
func (s *episodeSQL) Driver() driver.Driver                        { return episodeDriver{} }

type episodeDriver struct{}

func (episodeDriver) Open(string) (driver.Conn, error) { return nil, errors.New("network forbidden") }

type episodeConn struct{ script *episodeSQL }

func (*episodeConn) Prepare(string) (driver.Stmt, error) {
	return nil, errors.New("prepare unexpected")
}
func (*episodeConn) Close() error { return nil }
func (c *episodeConn) Begin() (driver.Tx, error) {
	step, err := c.script.take("BEGIN", nil)
	if err != nil {
		return nil, err
	}
	return c, step.err
}
func (c *episodeConn) Commit() error {
	step, err := c.script.take("COMMIT", nil)
	if err != nil {
		return err
	}
	return step.err
}
func (c *episodeConn) Rollback() error {
	step, err := c.script.take("ROLLBACK", nil)
	if err != nil {
		return err
	}
	return step.err
}
func (c *episodeConn) QueryContext(_ context.Context, q string, args []driver.NamedValue) (driver.Rows, error) {
	step, err := c.script.take(q, args)
	if err != nil {
		return nil, err
	}
	return &episodeRows{columns: step.columns, values: step.values}, step.err
}
func (c *episodeConn) ExecContext(_ context.Context, q string, args []driver.NamedValue) (driver.Result, error) {
	step, err := c.script.take(q, args)
	if err != nil {
		return nil, err
	}
	return driver.RowsAffected(1), step.err
}

type episodeRows struct {
	columns []string
	values  [][]driver.Value
}

func (r *episodeRows) Columns() []string { return r.columns }
func (*episodeRows) Close() error        { return nil }
func (r *episodeRows) Next(dest []driver.Value) error {
	if len(r.values) == 0 {
		return io.EOF
	}
	copy(dest, r.values[0])
	r.values = r.values[1:]
	return nil
}
func episodeTestDB(t *testing.T, steps ...episodeSQLStep) *gorm.DB {
	t.Helper()
	script := &episodeSQL{t: t, steps: steps}
	pool := sql.OpenDB(script)
	t.Cleanup(func() {
		pool.Close()
		if len(script.steps) > 0 {
			t.Errorf("%d unconsumed SQL steps, next: %s", len(script.steps), script.steps[0].pattern)
		}
	})
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: pool}), &gorm.Config{DisableAutomaticPing: true, Logger: logger.Default.LogMode(logger.Silent)})
	if err != nil {
		t.Fatal(err)
	}
	return db
}
func episodeParentLock() episodeSQLStep {
	return episodeSQLStep{pattern: `^SELECT .* FROM "cnt_series" WHERE .*id = \$1.*deleted_at IS NULL.*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(5)}}}
}
func episodeInsert() episodeSQLStep {
	return episodeSQLStep{pattern: `^INSERT INTO "cnt_episodes" .*RETURNING "id"$`, columns: []string{"id"}, values: [][]driver.Value{{int64(11)}}}
}

type episodeAtomicWriter interface {
	CreateWithNumber(*models.Episode, *float64) error
	UpdateFields(uint64, uint64, map[string]interface{}, []models.Page) error
}

func requireEpisodeWriter(t *testing.T, r EpisodeRepository) episodeAtomicWriter {
	t.Helper()
	writer, ok := r.(episodeAtomicWriter)
	if !ok {
		t.Fatal("repository lacks atomic numbered create / patch writes")
	}
	return writer
}

func TestEpisodeCreateLocksParentEvenWithExplicitZero(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, episodeParentLock(), episodeInsert(), episodeSQLStep{pattern: "^COMMIT$"})
	ep := &models.Episode{SeriesID: 5, Title: "Prologue", EpisodeNumber: 0}
	if err := NewEpisodeRepository(db).Create(ep); err != nil {
		t.Fatal(err)
	}
	if ep.EpisodeNumber != 0 {
		t.Fatal("explicit zero changed")
	}
}
func TestEpisodeAutoNumberIncludesDeletedAndSerializesBeforeMax(t *testing.T) {
	for _, maximum := range []float64{0, 1, 7.5} {
		t.Run(fmt.Sprint(maximum), func(t *testing.T) {
			// Anchored aggregate deliberately excludes a deleted_at predicate: retained
			// rows still participate in UNIQUE(series_id, episode_number).
			db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, episodeParentLock(),
				episodeSQLStep{pattern: `^SELECT COALESCE\(MAX\(episode_number\), 0\) FROM "cnt_episodes" WHERE series_id = \$1$`, columns: []string{"max"}, values: [][]driver.Value{{maximum}}},
				episodeInsert(), episodeSQLStep{pattern: "^COMMIT$"})
			ep := &models.Episode{SeriesID: 5, Title: "Next"}
			if err := requireEpisodeWriter(t, NewEpisodeRepository(db)).CreateWithNumber(ep, nil); err != nil {
				t.Fatal(err)
			}
			if ep.EpisodeNumber != maximum+1 {
				t.Fatalf("number=%v, want %v", ep.EpisodeNumber, maximum+1)
			}
		})
	}
}
func TestEpisodeCreatePageFailureRollsBackEpisode(t *testing.T) {
	failure := errors.New("page insert failed")
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, episodeParentLock(), episodeInsert(),
		episodeSQLStep{pattern: `^INSERT INTO "cnt_pages"`, err: failure}, episodeSQLStep{pattern: "^ROLLBACK$"})
	ep := &models.Episode{SeriesID: 5, EpisodeNumber: 2, Pages: []models.Page{{PageNumber: 1, ImageURL: "page"}}}
	if err := NewEpisodeRepository(db).Create(ep); !errors.Is(err, failure) {
		t.Fatalf("got %v", err)
	}
}
func TestEpisodeUpdatePageFailureRollsBackMetadata(t *testing.T) {
	failure := errors.New("page insert failed")
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, episodeParentLock(),
		episodeSQLStep{pattern: `^UPDATE "cnt_episodes" SET "title"=\$1,"updated_at"=\$2 WHERE id = \$3 AND series_id = \$4 AND deleted_at IS NULL$`},
		episodeSQLStep{pattern: `^DELETE FROM "cnt_pages" WHERE episode_id = \$1$`},
		episodeSQLStep{pattern: `^INSERT INTO "cnt_pages"`, err: failure}, episodeSQLStep{pattern: "^ROLLBACK$"})
	err := requireEpisodeWriter(t, NewEpisodeRepository(db)).UpdateFields(11, 5, map[string]interface{}{"title": "Updated"}, []models.Page{{PageNumber: 1, ImageURL: "page"}})
	if !errors.Is(err, failure) {
		t.Fatalf("got %v", err)
	}
}
func TestEpisodeUpdateEmptyPagesClearsAtomically(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, episodeParentLock(),
		episodeSQLStep{pattern: `^UPDATE "cnt_episodes" SET "title"=\$1,"updated_at"=\$2 WHERE id = \$3 AND series_id = \$4 AND deleted_at IS NULL$`},
		episodeSQLStep{pattern: `^DELETE FROM "cnt_pages" WHERE episode_id = \$1$`}, episodeSQLStep{pattern: "^COMMIT$"})
	if err := requireEpisodeWriter(t, NewEpisodeRepository(db)).UpdateFields(11, 5, map[string]interface{}{"title": "Updated"}, []models.Page{}); err != nil {
		t.Fatal(err)
	}
}
func TestEpisodeLegacyUpdateDoesNotSaveAssociationsOrCounters(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, episodeParentLock(),
		episodeSQLStep{pattern: `^UPDATE "cnt_episodes" SET .* WHERE id = \$\d+ AND series_id = \$\d+ AND deleted_at IS NULL$`}, episodeSQLStep{pattern: "^COMMIT$"})
	// All SQL is captured; forbid unsafe columns as well as association statements.
	script := db.ConnPool.(*sql.DB) // only to emphasize this is the fake pool
	_ = script
	if err := db.Callback().Update().Before("gorm:update").Register("test:check_patch", func(tx *gorm.DB) {
		if fields, ok := tx.Statement.Dest.(map[string]interface{}); ok {
			for _, key := range []string{"total_views", "series_id", "deleted_at", "created_at"} {
				if _, found := fields[key]; found {
					t.Errorf("stale column %s", key)
				}
			}
		} else {
			t.Error("expected explicit field map, not Save")
		}
	}); err != nil {
		t.Fatal(err)
	}
	ep := &models.Episode{ID: 11, SeriesID: 5, Title: "Updated", TotalViews: 1, Series: models.Series{ID: 5, Title: "stale"}, Pages: []models.Page{{ID: 1, ImageURL: "stale"}}}
	if err := NewEpisodeRepository(db).Update(ep); err != nil {
		t.Fatal(err)
	}
}
func TestEpisodePublishTimestampUsesDatabaseTransition(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, episodeParentLock(),
		episodeSQLStep{pattern: `^UPDATE "cnt_episodes" SET "published_at"=CASE WHEN status <> 'published' OR published_at IS NULL THEN NOW\(\) ELSE published_at END,"status"=\$1,"updated_at"=\$2 WHERE \(id = \$3 AND series_id = \$4 AND deleted_at IS NULL\) AND \(\(modern_source_type <> 'external_link' OR external_review_status = 'approved'\)\)$`}, episodeSQLStep{pattern: "^COMMIT$"})
	if err := requireEpisodeWriter(t, NewEpisodeRepository(db)).UpdateFields(11, 5, map[string]interface{}{"status": "published"}, nil); err != nil {
		t.Fatal(err)
	}
}
func TestEpisodeDuplicateCreateReturnsActionableConflict(t *testing.T) {
	duplicate := episodeInsert()
	duplicate.err = &pgconn.PgError{Code: "23505", ConstraintName: "cnt_episodes_series_id_episode_number_key"}
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, episodeParentLock(), duplicate, episodeSQLStep{pattern: "^ROLLBACK$"})
	err := NewEpisodeRepository(db).Create(&models.Episode{SeriesID: 5, EpisodeNumber: 0})
	if err == nil || !strings.Contains(err.Error(), "episode number") {
		t.Fatalf("want actionable episode number error, got %v", err)
	}
}
