package database

import (
	"bytes"
	"context"
	"database/sql"
	"database/sql/driver"
	"errors"
	"log"
	"strings"
	"testing"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

// Capture the actual execution path, not DryRun: no network or database driver
// is involved, and transaction attempts are rejected and counted.
type indexSQLCapture struct {
	statements []string
	begins     int
	unexpected int
	failAt     int
}

func (p *indexSQLCapture) ExecContext(_ context.Context, query string, _ ...interface{}) (sql.Result, error) {
	p.statements = append(p.statements, strings.Join(strings.Fields(query), " "))
	if len(p.statements) == p.failAt {
		return nil, errors.New("injected index failure")
	}
	return driver.RowsAffected(0), nil
}

func (p *indexSQLCapture) PrepareContext(context.Context, string) (*sql.Stmt, error) {
	p.unexpected++
	return nil, errors.New("unexpected prepare")
}

func (p *indexSQLCapture) QueryContext(context.Context, string, ...interface{}) (*sql.Rows, error) {
	p.unexpected++
	return nil, errors.New("unexpected query")
}

func (p *indexSQLCapture) QueryRowContext(context.Context, string, ...interface{}) *sql.Row {
	p.unexpected++
	return nil
}

func (p *indexSQLCapture) BeginTx(context.Context, *sql.TxOptions) (gorm.ConnPool, error) {
	p.begins++
	return nil, errors.New("concurrent indexes must not run in a transaction")
}

func newIndexCaptureDB(t *testing.T, pool *indexSQLCapture) *gorm.DB {
	t.Helper()
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: pool}), &gorm.Config{
		DisableAutomaticPing: true,
		Logger:               logger.Default.LogMode(logger.Silent),
	})
	if err != nil {
		t.Fatal(err)
	}
	return db
}

func assertRuntimeIndexSQL(t *testing.T, pool *indexSQLCapture) {
	t.Helper()
	// Preserve all 37 performance indexes while excluding schema work
	// and both full-table counter reconciliations from the live path.
	if len(pool.statements) != 37 {
		t.Errorf("live path executed %d statements, want 37 indexes only", len(pool.statements))
	}
	for _, stmt := range pool.statements {
		if !strings.HasPrefix(stmt, "CREATE INDEX CONCURRENTLY IF NOT EXISTS ") {
			t.Errorf("live path must execute only concurrent indexes, got %q", stmt)
		}
	}
	if pool.begins != 0 || pool.unexpected != 0 {
		t.Errorf("live path attempted transactions=%d, unexpected operations=%d", pool.begins, pool.unexpected)
	}
}

func TestRuntimeIndexesOnlyConcurrentSQL(t *testing.T) {
	pool := &indexSQLCapture{}
	EnsureRuntimeIndexes(newIndexCaptureDB(t, pool))
	assertRuntimeIndexSQL(t, pool)
}

func TestRuntimeIndexesReportsPartialFailure(t *testing.T) {
	var output bytes.Buffer
	oldOutput := log.Writer()
	log.SetOutput(&output)
	t.Cleanup(func() { log.SetOutput(oldOutput) })

	pool := &indexSQLCapture{failAt: 2}
	EnsureRuntimeIndexes(newIndexCaptureDB(t, pool))
	assertRuntimeIndexSQL(t, pool)
	got := output.String()
	if !strings.Contains(got, "injected index failure") || !strings.Contains(got, "36 succeeded, 1 failed (total 37)") {
		t.Errorf("partial failure must be reported honestly, got %q", got)
	}
	if strings.Contains(got, "verified") || strings.Contains(got, "counters synchronized") {
		t.Errorf("live path must not claim all indexes verified or counters synchronized: %q", got)
	}
}
