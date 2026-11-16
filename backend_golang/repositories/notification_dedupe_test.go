package repositories

import (
	"strings"
	"sync"
	"testing"
	"time"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

// ─── penangkap SQL DryRun ───────────────────────────────────────────────────
//
// ExistsRecent adalah gerbang dedupe notifikasi daily_reward. Yang harus dijamin
// bukan "fungsi mengembalikan bool" (itu dijaga test pemanggilnya) melainkan
// "query-nya benar-benar menyempitkan ke satu user, satu tipe, dan sejak awal
// hari" - kalau salah satu predikat hilang, user lain atau hari lain bisa
// menahan/membuka pengingat. Dipakai sesi DryRun + deadConnPool dari
// list_order_test.go: statement disusun, tidak ada koneksi yang pernah disentuh.

type sqlTap struct {
	mu     sync.Mutex
	sqls   []string
	vars   [][]any
	tables []string
}

func (t *sqlTap) capture(tx *gorm.DB) {
	t.mu.Lock()
	defer t.mu.Unlock()
	t.sqls = append(t.sqls, tx.Statement.SQL.String())
	t.vars = append(t.vars, append([]any(nil), tx.Statement.Vars...))
	table := tx.Statement.Table
	if table == "" && tx.Statement.Schema != nil {
		table = tx.Statement.Schema.Table
	}
	t.tables = append(t.tables, table)
}

func (t *sqlTap) last() (string, []any, string) {
	t.mu.Lock()
	defer t.mu.Unlock()
	if len(t.sqls) == 0 {
		return "", nil, ""
	}
	i := len(t.sqls) - 1
	return t.sqls[i], t.vars[i], t.tables[i]
}

func newSQLTapDB(t *testing.T) (*gorm.DB, *sqlTap) {
	t.Helper()

	tap := &sqlTap{}
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: deadConnPool{}}), &gorm.Config{
		DryRun:                 true,
		DisableAutomaticPing:   true,
		SkipDefaultTransaction: true,
	})
	if err != nil {
		t.Fatalf("gorm.Open DryRun: %v", err)
	}
	if err := db.Callback().Query().After("gorm:query").Register("test:capture_sql", tap.capture); err != nil {
		t.Fatalf("register callback penangkap SQL: %v", err)
	}
	return db, tap
}

// ─── ExistsRecent ───────────────────────────────────────────────────────────

func TestExistsRecentNarrowsByUserTypeAndDay(t *testing.T) {
	db, tap := newSQLTapDB(t)
	repo := NewNotificationRepository(db)

	since := time.Date(2026, 11, 3, 0, 0, 0, 0, time.FixedZone("WIB", 7*60*60))
	found, err := repo.ExistsRecent(7, "daily_reward", since)
	if err != nil {
		t.Fatalf("ExistsRecent pada DryRun: %v", err)
	}
	// DryRun tidak pernah mengembalikan baris, jadi agregatnya 0 → false.
	if found {
		t.Error("ExistsRecent = true tanpa baris, mau false")
	}

	sql, vars, table := tap.last()
	if table != "ntf_notifications" {
		t.Errorf("table = %q, mau ntf_notifications", table)
	}
	if !strings.Contains(sql, "count(*)") {
		t.Errorf("ExistsRecent harus agregat count, SQL = %q", sql)
	}
	for _, predikat := range []string{"user_id = ", `"type" = `, "created_at >= "} {
		if !strings.Contains(sql, predikat) {
			t.Errorf("SQL kehilangan predikat %q: %q", predikat, sql)
		}
	}
	if len(vars) != 3 {
		t.Fatalf("vars = %v, mau 3 (user, tipe, since)", vars)
	}
	if vars[0] != uint64(7) || vars[1] != "daily_reward" {
		t.Errorf("vars[0:2] = %v, mau [7 daily_reward]", vars[:2])
	}
	if got, ok := vars[2].(time.Time); !ok || !got.Equal(since) {
		t.Errorf("vars[2] = %v, mau %v", vars[2], since)
	}
}

// Predikat tipe harus terkuot: "type" adalah kata cadangan di Postgres, dan
// repository lain di file ini sudah memakai "\"type\" IN ?" untuk alasan yang
// sama. Tanpa kutipan, query gagal di server.
func TestExistsRecentQuotesReservedTypeColumn(t *testing.T) {
	db, tap := newSQLTapDB(t)
	repo := NewNotificationRepository(db)

	if _, err := repo.ExistsRecent(1, "level_up", time.Now()); err != nil {
		t.Fatalf("ExistsRecent: %v", err)
	}
	sql, _, _ := tap.last()
	if !strings.Contains(sql, `"type"`) {
		t.Errorf(`kolom type tidak dikutip: %q`, sql)
	}
}
