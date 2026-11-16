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
	"time"

	"github.com/jackc/pgx/v5/pgconn"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

// TransferTip berjalan di dalam transaksi, jadi ia butuh driver yang bisa
// BEGIN/COMMIT. Pola di bawah sama dengan episode_repository_test.go: driver
// in-memory yang mencocokkan SQL satu per satu, tanpa DSN atau database nyata.

type tipSQLStep struct {
	pattern string
	columns []string
	values  [][]driver.Value
	err     error
}

type tipSQL struct {
	t     *testing.T
	steps []tipSQLStep
}

func (s *tipSQL) take(query string) (tipSQLStep, error) {
	if len(s.steps) == 0 {
		return tipSQLStep{}, fmt.Errorf("unexpected SQL: %s", query)
	}
	step := s.steps[0]
	s.steps = s.steps[1:]
	if !regexp.MustCompile(step.pattern).MatchString(query) {
		return tipSQLStep{}, fmt.Errorf("SQL = %s; want %s", query, step.pattern)
	}
	return step, nil
}

func (s *tipSQL) Connect(context.Context) (driver.Conn, error) { return &tipConn{s}, nil }
func (s *tipSQL) Driver() driver.Driver                        { return tipDriver{} }

type tipDriver struct{}

func (tipDriver) Open(string) (driver.Conn, error) { return nil, errors.New("network forbidden") }

type tipConn struct{ script *tipSQL }

func (*tipConn) Prepare(string) (driver.Stmt, error) { return nil, errors.New("prepare unexpected") }
func (*tipConn) Close() error                        { return nil }
func (c *tipConn) Begin() (driver.Tx, error)         { return c, nil }
func (*tipConn) Commit() error                       { return nil }
func (*tipConn) Rollback() error                     { return nil }

func (c *tipConn) QueryContext(_ context.Context, q string, _ []driver.NamedValue) (driver.Rows, error) {
	step, err := c.script.take(q)
	if err != nil {
		return nil, err
	}
	return &tipRows{columns: step.columns, values: step.values}, step.err
}

func (c *tipConn) ExecContext(_ context.Context, q string, _ []driver.NamedValue) (driver.Result, error) {
	step, err := c.script.take(q)
	if err != nil {
		return nil, err
	}
	return driver.RowsAffected(1), step.err
}

type tipRows struct {
	columns []string
	values  [][]driver.Value
}

func (r *tipRows) Columns() []string { return r.columns }
func (*tipRows) Close() error        { return nil }
func (r *tipRows) Next(dest []driver.Value) error {
	if len(r.values) == 0 {
		return io.EOF
	}
	copy(dest, r.values[0])
	r.values = r.values[1:]
	return nil
}

func tipTestDB(t *testing.T, steps ...tipSQLStep) *gorm.DB {
	t.Helper()
	script := &tipSQL{t: t, steps: steps}
	pool := sql.OpenDB(script)
	t.Cleanup(func() {
		pool.Close()
		if len(script.steps) > 0 {
			t.Errorf("%d unconsumed SQL steps, next: %s", len(script.steps), script.steps[0].pattern)
		}
	})
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: pool}), &gorm.Config{
		DisableAutomaticPing: true, Logger: logger.Default.LogMode(logger.Silent),
	})
	if err != nil {
		t.Fatal(err)
	}
	// gorm.ErrDuplicatedKey butuh terjemahan error pgx; tanpa ini error mentah.
	_ = pgconn.PgError{}
	return db
}

// TestTransferTipLooksUpAuthorProfileNotRole mengunci perbaikan bug "Penerima
// tip bukan author saat penulis sedang di mode reader".
//
// Cek lama membaca kolom usr_users.role (bisa 'reader' saat penulis berganti
// mode); cek baru membaca keberadaan baris profil author di usr_role_profiles.
// Test ini memverifikasi SQL yang dibentuk, bukan efek barisnya.
func TestTransferTipLooksUpAuthorProfileNotRole(t *testing.T) {
	var queries []string

	db := tipTestDB(t,
		// 1. Kunci baris penerima + ambil identitas untuk pengecekan profil/role.
		tipSQLStep{
			pattern: `SELECT name, pen_name, role FROM usr_users WHERE id = .* FOR UPDATE`,
			columns: []string{"name", "pen_name", "role"},
			values:  [][]driver.Value{{"Budi", "Budi Tulis", "reader"}},
		},
		// 2. Cek keberadaan profil author: ADA (count 1), jadi tidak perlu
		//    fallback dan penerima langsung diterima sebagai penulis.
		tipSQLStep{
			pattern: `usr_role_profiles`,
			columns: []string{"count"},
			values:  [][]driver.Value{{int64(1)}},
		},
		// 3+ Mutasi saldo + ledger; hasilnya tidak diperiksa di sini.
		tipSQLStep{pattern: `usr_users`},
		tipSQLStep{pattern: `usr_users`},
		tipSQLStep{pattern: `trx_transactions`},
		tipSQLStep{pattern: `trx_transactions`},
	)

	if err := db.Callback().Query().After("gorm:query").Register("test:capture_tip", func(tx *gorm.DB) {
		if sql := tx.Statement.SQL.String(); sql != "" {
			queries = append(queries, sql)
		}
	}); err != nil {
		t.Fatal(err)
	}

	_, _ = NewTransactionRepository(db).TransferTip(7, 42, 10, "TIP-1", "test", 0, time.Time{})

	joined := strings.Join(queries, "\n")
	// Baris profil author dicek lewat usr_role_profiles.
	if !strings.Contains(joined, "usr_role_profiles") {
		t.Errorf("cek penerima tip harus membaca usr_role_profiles")
	}
	// Role usr_users tidak lagi dipakai sebagai penentu tunggal.
	if regexp.MustCompile(`SELECT role FROM "?usr_users"?`).MatchString(joined) {
		t.Errorf("cek penerima tip masih memakai kolom role usr_users")
	}
}

// TestTransferTipAllowsUserWithActiveAuthorRole ensures users who just switched
// to role='author' (even before publishing a series or setting a pen_name)
// can receive tips without being falsely rejected as "bukan author".
func TestTransferTipAllowsUserWithActiveAuthorRole(t *testing.T) {
	db := tipTestDB(t,
		tipSQLStep{
			pattern: `^SELECT name, pen_name, role FROM usr_users WHERE id = .* AND deleted_at IS NULL FOR UPDATE$`,
			columns: []string{"name", "pen_name", "role"},
			values:  [][]driver.Value{{"Penulis Baru", nil, "author"}},
		},
		tipSQLStep{
			pattern: `^SELECT count\(\*\) FROM "usr_role_profiles" WHERE .*$`,
			columns: []string{"count"},
			values:  [][]driver.Value{{int64(0)}},
		},
		tipSQLStep{pattern: `usr_users`},
		tipSQLStep{pattern: `usr_users`},
		tipSQLStep{pattern: `trx_transactions`},
		tipSQLStep{pattern: `trx_transactions`},
	)

	if _, err := NewTransactionRepository(db).TransferTip(7, 88, 10, "TIP-3", "test", 0, time.Time{}); errors.Is(err, ErrTipRecipientNotAuthor) {
		t.Fatalf("user dengan role='author' ditolak sebagai bukan author: %v", err)
	}
}

// TestTransferTipRejectsPureReader memastikan pembaca murni (tanpa profil author
// dan tanpa serial) tetap ditolak, sehingga perbaikan tidak membuka celah.
func TestTransferTipRejectsPureReader(t *testing.T) {
	db := tipTestDB(t,
		tipSQLStep{
			pattern: `^SELECT name, pen_name, role FROM usr_users WHERE id = .* AND deleted_at IS NULL FOR UPDATE$`,
			columns: []string{"name", "pen_name", "role"},
			values:  [][]driver.Value{{"Pembaca", nil, "reader"}},
		},
		tipSQLStep{
			pattern: `^SELECT count\(\*\) FROM "usr_role_profiles" WHERE .*$`,
			columns: []string{"count"},
			values:  [][]driver.Value{{int64(0)}},
		},
		tipSQLStep{
			pattern: `^SELECT count\(\*\) FROM "cnt_series" WHERE .*$`,
			columns: []string{"count"},
			values:  [][]driver.Value{{int64(0)}},
		},
	)

	_, err := NewTransactionRepository(db).TransferTip(7, 99, 10, "TIP-2", "test", 0, time.Time{})
	if !errors.Is(err, ErrTipRecipientNotAuthor) {
		t.Fatalf("err = %v, ingin ErrTipRecipientNotAuthor", err)
	}
}
