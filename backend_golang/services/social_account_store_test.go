package services

// Test socialAccountStore.CreateUserWithSocialAccount di atas driver database/sql
// scripted: callback GORM Transaction sungguhan yang dieksekusi (BEGIN/COMMIT/
// ROLLBACK), tanpa PostgreSQL, tanpa jaringan. Yang dipastikan: user dan tautan
// lahir dalam SATU transaksi, ID user mengalir ke tautan, dan kegagalan mana pun
// menggulung semuanya sehingga tidak ada akun yatim tanpa cara masuk.

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"errors"
	"io"
	"strings"
	"testing"
	"time"

	"aureader/backend/models"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

type socStoreStep struct {
	kind     string // BEGIN, QUERY, COMMIT, ROLLBACK
	table    string // substring nama tabel yang wajib ada di query
	err      error
	returnID int64
}

type socStoreScript struct {
	t           *testing.T
	steps       []socStoreStep
	socialArgs  []driver.NamedValue
	socialQuery string
}

func (s *socStoreScript) take(kind, query string, args []driver.NamedValue) socStoreStep {
	s.t.Helper()
	if len(s.steps) == 0 {
		s.t.Fatalf("langkah tak terduga: %s %s", kind, query)
	}
	step := s.steps[0]
	s.steps = s.steps[1:]
	if kind != step.kind {
		s.t.Fatalf("dapat %s %s; ingin %s", kind, query, step.kind)
	}
	if step.table != "" && !strings.Contains(query, step.table) {
		s.t.Fatalf("query %q tidak memuat tabel %q", query, step.table)
	}
	if strings.Contains(query, "usr_social_accounts") {
		s.socialArgs = args
		s.socialQuery = query
	}
	return step
}

func (s *socStoreScript) Connect(context.Context) (driver.Conn, error) {
	return &socStoreConn{s}, nil
}
func (*socStoreScript) Driver() driver.Driver { return socStoreDriver{} }

type socStoreDriver struct{}

func (socStoreDriver) Open(string) (driver.Conn, error) {
	return nil, errors.New("jaringan dilarang di test social account store")
}

type socStoreConn struct{ script *socStoreScript }

func (*socStoreConn) Prepare(string) (driver.Stmt, error) {
	return nil, errors.New("prepared statement tak terduga")
}
func (*socStoreConn) Close() error { return nil }
func (c *socStoreConn) Begin() (driver.Tx, error) {
	step := c.script.take("BEGIN", "", nil)
	return c, step.err
}
func (c *socStoreConn) Commit() error   { return c.script.take("COMMIT", "", nil).err }
func (c *socStoreConn) Rollback() error { return c.script.take("ROLLBACK", "", nil).err }
func (c *socStoreConn) ExecContext(_ context.Context, query string, args []driver.NamedValue) (driver.Result, error) {
	step := c.script.take("EXEC", query, args)
	return driver.RowsAffected(1), step.err
}
func (c *socStoreConn) QueryContext(_ context.Context, query string, args []driver.NamedValue) (driver.Rows, error) {
	step := c.script.take("QUERY", query, args)
	if step.err != nil {
		return nil, step.err
	}
	return &socStoreRows{id: step.returnID}, nil
}

type socStoreRows struct{ id int64 }

func (*socStoreRows) Columns() []string { return []string{"id"} }
func (*socStoreRows) Close() error      { return nil }
func (r *socStoreRows) Next(dest []driver.Value) error {
	if r.id == 0 {
		return io.EOF
	}
	dest[0] = r.id
	r.id = 0
	return nil
}

func socStoreTestDB(t *testing.T, steps ...socStoreStep) (*gorm.DB, *socStoreScript) {
	t.Helper()
	script := &socStoreScript{t: t, steps: steps}
	pool := sql.OpenDB(script)
	t.Cleanup(func() {
		if err := pool.Close(); err != nil {
			t.Error(err)
		}
		if len(script.steps) != 0 {
			t.Errorf("%d langkah SQL belum terpakai; berikutnya: %s %s", len(script.steps), script.steps[0].kind, script.steps[0].table)
		}
	})
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: pool}), &gorm.Config{
		DisableAutomaticPing: true,
		Logger:               logger.Default.LogMode(logger.Silent),
		NowFunc:              func() time.Time { return time.Date(2026, time.November, 12, 3, 4, 5, 0, time.UTC) },
	})
	if err != nil {
		t.Fatal(err)
	}
	return db, script
}

func TestCreateUserWithSocialAccountCommitsBothInOneTransaction(t *testing.T) {
	db, script := socStoreTestDB(t,
		socStoreStep{kind: "BEGIN"},
		socStoreStep{kind: "QUERY", table: `INSERT INTO "usr_users"`, returnID: 7},
		socStoreStep{kind: "QUERY", table: `INSERT INTO "usr_social_accounts"`, returnID: 1},
		socStoreStep{kind: "COMMIT"},
	)
	store := NewSocialAccountStore(db)
	tx, ok := store.(SocialAccountTxStore)
	if !ok {
		t.Fatal("store produksi harus mengimplementasikan SocialAccountTxStore")
	}

	user := &models.User{Name: "Pembaca", Email: "pembaca@altverse.test", Password: "hash:acak", Role: "reader"}
	account := &models.SocialAccount{Provider: ProviderGoogle, ProviderUserID: "sub-123", Email: user.Email}
	if err := tx.CreateUserWithSocialAccount(user, account); err != nil {
		t.Fatalf("transaksi gagal: %v", err)
	}
	if user.ID != 7 {
		t.Errorf("user.ID = %d, ingin 7 dari RETURNING", user.ID)
	}
	if account.UserID != 7 {
		t.Errorf("account.UserID = %d, ingin mengikuti user.ID", account.UserID)
	}
	// INSERT tautan harus benar-benar membawa user_id hasil RETURNING.
	found := false
	for _, arg := range script.socialArgs {
		if v, ok := arg.Value.(int64); ok && v == 7 {
			found = true
		}
	}
	if !found {
		t.Errorf("INSERT tautan tidak membawa user_id 7; args=%v query=%s", script.socialArgs, script.socialQuery)
	}
}

func TestCreateUserWithSocialAccountRollsBackWhenLinkFails(t *testing.T) {
	boom := errors.New("duplicate key value violates unique constraint uq_social_accounts_provider_sub")
	db, _ := socStoreTestDB(t,
		socStoreStep{kind: "BEGIN"},
		socStoreStep{kind: "QUERY", table: `INSERT INTO "usr_users"`, returnID: 7},
		socStoreStep{kind: "QUERY", table: `INSERT INTO "usr_social_accounts"`, err: boom},
		socStoreStep{kind: "ROLLBACK"},
	)
	store := NewSocialAccountStore(db).(SocialAccountTxStore)

	user := &models.User{Name: "Pembaca", Email: "pembaca@altverse.test", Password: "hash:acak", Role: "reader"}
	account := &models.SocialAccount{Provider: ProviderGoogle, ProviderUserID: "sub-123", Email: user.Email}
	err := store.CreateUserWithSocialAccount(user, account)
	if !errors.Is(err, boom) {
		t.Fatalf("err = %v, ingin error tautan diteruskan", err)
	}
	// Cleanup memverifikasi ROLLBACK terpakai dan tidak ada COMMIT tersisa.
}

func TestCreateUserWithSocialAccountRollsBackWhenUserFails(t *testing.T) {
	boom := errors.New("duplicate key value violates unique constraint usr_users_email_key")
	db, _ := socStoreTestDB(t,
		socStoreStep{kind: "BEGIN"},
		socStoreStep{kind: "QUERY", table: `INSERT INTO "usr_users"`, err: boom},
		socStoreStep{kind: "ROLLBACK"},
	)
	store := NewSocialAccountStore(db).(SocialAccountTxStore)

	user := &models.User{Name: "Pembaca", Email: "pembaca@altverse.test", Password: "hash:acak", Role: "reader"}
	account := &models.SocialAccount{Provider: ProviderGoogle, ProviderUserID: "sub-123", Email: user.Email}
	if err := store.CreateUserWithSocialAccount(user, account); !errors.Is(err, boom) {
		t.Fatalf("err = %v, ingin error user diteruskan", err)
	}
}