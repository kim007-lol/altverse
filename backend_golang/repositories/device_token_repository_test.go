package repositories

import (
	"context"
	"database/sql"
	"fmt"
	"os"
	"regexp"
	"sort"
	"strings"
	"sync"
	"testing"

	"aureader/backend/models"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
	"gorm.io/gorm/schema"
)

// ─── Penangkap SQL tanpa database ────────────────────────────────────────────
//
// Sama seperti newDryRunDB di list_order_test.go: sesi DryRun dengan ConnPool
// yang selalu gagal membuat GORM MENYUSUN statement tanpa pernah menyentuh
// koneksi. errNoPool membuktikan klaim "test ini tidak butuh Postgres" - satu
// panggilan ke pool akan langsung menggagalkan test.
//
// Yang diuji di sini adalah bentuk SQL (tabel + target ON CONFLICT + predikat
// scoped per user), karena itulah yang menentukan apakah registrasi perangkat
// benar-benar idempoten dan apakah penghapusan token bisa menyinggung akun lain.

type statementTap struct {
	sqls     []string
	conflict *clause.OnConflict
}

type statementTapConn struct{ deadConnPool }

func (conn statementTapConn) BeginTx(context.Context, *sql.TxOptions) (gorm.ConnPool, error) {
	return conn, nil
}
func (statementTapConn) Commit() error   { return nil }
func (statementTapConn) Rollback() error { return nil }

func newStatementTapDB(t *testing.T) (*gorm.DB, *statementTap) {
	t.Helper()

	tap := &statementTap{}
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: statementTapConn{}}), &gorm.Config{
		DryRun:                 true,
		DisableAutomaticPing:   true,
		SkipDefaultTransaction: true,
	})
	if err != nil {
		t.Fatalf("gorm.Open DryRun: %v", err)
	}

	capture := func(tx *gorm.DB) {
		tap.sqls = append(tap.sqls, tx.Statement.SQL.String())
		if c, ok := tx.Statement.Clauses["ON CONFLICT"]; ok {
			if oc, ok := c.Expression.(clause.OnConflict); ok {
				clone := oc
				tap.conflict = &clone
			}
		}
	}

	// Setelah setiap callback pembentuk statement, baca SQL-nya. Ketiganya
	// dipasang karena repository ini punya satu metode per kategori (insert,
	// select, delete). Tipe processor/callbacks GORM tidak ter-ekspor, jadi
	// pendaftarannya ditulis eksplisit dan bukan lewat tabel.
	if err := db.Callback().Create().After("gorm:create").Register("test:ndt_capture_create", capture); err != nil {
		t.Fatalf("register penangkap create: %v", err)
	}
	if err := db.Callback().Query().After("gorm:query").Register("test:ndt_capture_query", capture); err != nil {
		t.Fatalf("register penangkap query: %v", err)
	}
	if err := db.Callback().Delete().After("gorm:delete").Register("test:ndt_capture_delete", capture); err != nil {
		t.Fatalf("register penangkap delete: %v", err)
	}
	return db, tap
}

// find mengembalikan statement pertama yang mengandung want; gagal bila tidak ada.
func (tap *statementTap) find(t *testing.T, want string) string {
	t.Helper()

	for _, s := range tap.sqls {
		if strings.Contains(s, want) {
			return s
		}
	}
	t.Fatalf("tidak ada statement mengandung %q; tertangkap: %v", want, tap.sqls)
	return ""
}

// ─── Upsert ───────────────────────────────────────────────────────────────────

func TestDeviceTokenUpsertTargetsUniquePair(t *testing.T) {
	db, tap := newStatementTapDB(t)

	err := NewDeviceTokenRepository(db).Upsert(&models.DeviceToken{
		UserID:   7,
		Token:    "token-fcm-xyz",
		Platform: "android",
	})
	if err != nil {
		t.Fatalf("Upsert menyusun statement: %v", err)
	}

	sql := tap.find(t, `INSERT INTO "ntf_device_tokens"`)
	ownerLock := tap.find(t, `FROM "usr_users"`)
	if !strings.Contains(ownerLock, "deleted_at IS NULL") || !strings.Contains(ownerLock, "FOR UPDATE") {
		t.Fatalf("device registration did not lock active owner: %s", ownerLock)
	}
	if tap.conflict == nil {
		t.Fatal("Upsert tidak memakai clause ON CONFLICT")
	}

	// Target conflict harus PERSIS kunci unik (user_id, token). ON CONFLICT pada
	// kolom tanpa unique index ditolak Postgres dengan 42P10, jadi assertion
	// nama indeks di TestDeviceTokenIndexesMatchMigration bukan formalitas.
	var cols []string
	for _, c := range tap.conflict.Columns {
		cols = append(cols, c.Name)
	}
	if got := strings.Join(cols, ","); got != "user_id,token" {
		t.Errorf("ON CONFLICT (%s), ingin (user_id,token)", got)
	}
	if tap.conflict.DoNothing {
		t.Error("ON CONFLICT DO NOTHING: pendaftaran ulang tidak akan menyegarkan perangkat")
	}

	updated := map[string]bool{}
	for _, a := range tap.conflict.DoUpdates {
		updated[a.Column.Name] = true
	}
	// Persis empat kolom: platform boleh berubah (user mengganti HP jadi iOS),
	// device_name boleh diganti, last_seen_at harus disegarkan, updated_at ikut.
	for _, want := range []string{"platform", "device_name", "last_seen_at", "updated_at"} {
		if !updated[want] {
			t.Errorf("DO UPDATE SET tidak menyentuh %q: %v", want, sortedKeys(updated))
		}
	}
	// Kolom identitas adalah kunci conflict - menimpanya berarti memindahkan
	// perangkat ke akun lain.
	for _, forbidden := range []string{"user_id", "token", "id", "created_at"} {
		if updated[forbidden] {
			t.Errorf("upsert menimpa kolom kunci %q: %v", forbidden, sortedKeys(updated))
		}
	}

	// Bentuk SQL akhir juga dilihat sekilas: GORM menyusunnya dari clause di
	// atas, jadi ini jaring pengaman kalau ada yang memindah ke Assignments raw.
	if !strings.Contains(strings.ToUpper(sql), "ON CONFLICT") ||
		!strings.Contains(strings.ToUpper(sql), "DO UPDATE SET") {
		t.Errorf("SQL tanpa ON CONFLICT DO UPDATE SET: %s", sql)
	}
}

// TestDeviceTokenUpsertSetsLastSeen memastikan repository mengisi last_seen_at
// walau pemanggil lupa: kolomnya NOT NULL, dan zero time akan membuat daftar
// perangkat terlihat mati sejak hari pertama.
func TestDeviceTokenUpsertSetsLastSeen(t *testing.T) {
	db, _ := newStatementTapDB(t)

	tok := &models.DeviceToken{UserID: 7, Token: "t", Platform: "ios"}
	if err := NewDeviceTokenRepository(db).Upsert(tok); err != nil {
		t.Fatalf("Upsert: %v", err)
	}
	if tok.LastSeenAt.IsZero() {
		t.Error("last_seen_at tidak diisi")
	}
}

// ─── List & Delete ────────────────────────────────────────────────────────────

func TestDeviceTokenListByUserOrderAndScope(t *testing.T) {
	db, tap := newStatementTapDB(t)
	if _, err := NewDeviceTokenRepository(db).ListByUser(7); err != nil {
		t.Fatalf("ListByUser: %v", err)
	}

	// WHERE user_id harus ada: tanpa filter itu daftar perangkat jadi milik
	// seluruh user.
	sql := tap.find(t, `FROM "ntf_device_tokens"`)
	lower := strings.ToLower(sql)
	if !strings.Contains(lower, "user_id") {
		t.Errorf("query tanpa filter user_id: %s", sql)
	}

	// ORDER BY dengan tiebreaker unik: penangkapnya dimiliki list_order_test.go
	// dan dipakai ulang di sini supaya hanya ada satu cara mengukur urutan.
	dbOrdered, orderTap := newDryRunDB(t)
	if _, err := NewDeviceTokenRepository(dbOrdered).ListByUser(7); err != nil {
		t.Fatalf("ListByUser (order tap): %v", err)
	}
	found := false
	for _, o := range orderTap.orders {
		if o.table != "ntf_device_tokens" {
			continue
		}
		found = true
		if o.orderBy != normalizeOrder(ledgerNewestFirstOrder) {
			t.Errorf("ORDER BY = %q, ingin %q", o.orderBy, ledgerNewestFirstOrder)
		}
	}
	if !found {
		t.Fatalf("tabel ntf_device_tokens tidak tertangkap: %#v", orderTap.orders)
	}
}

func TestDeviceTokenDeleteIsScopedToOwner(t *testing.T) {
	db, tap := newStatementTapDB(t)

	if _, err := NewDeviceTokenRepository(db).DeleteByToken(7, "token-fcm-xyz"); err != nil {
		t.Fatalf("DeleteByToken: %v", err)
	}

	sql := tap.find(t, `DELETE FROM "ntf_device_tokens"`)
	lower := strings.ToLower(sql)
	for _, want := range []string{"user_id", "token"} {
		if !strings.Contains(lower, want) {
			t.Errorf("DELETE tidak difilter %q: %s", want, sql)
		}
	}
	// Soft delete tidak dipakai di tabel ini (tidak ada deleted_at): baris harus
	// benar-benar hilang supaya token mati tidak terus dikirimi push.
	if strings.Contains(lower, "updated_at") {
		t.Errorf("delete ternyata soft-delete: %s", sql)
	}
}

// ─── Model ↔ migrasi ──────────────────────────────────────────────────────────

// TestDeviceTokenIndexesMatchMigration menjaga dua sumber kebenaran tetap sama:
// tag GORM (dipakai AutoMigrate) dan CONSTRAINT di 000020 (dipakai owner yang
// menerapkan migrasi manual). Nama atau kolom yang bergeser membuat jalur yang
// tidak dipakai owner gagal - ON CONFLICT butuh indeks unik yang benar-benar
// ada di database.
func TestDeviceTokenIndexesMatchMigration(t *testing.T) {
	up, err := os.ReadFile("../migrations/000020_create_ntf_device_tokens.up.sql")
	if err != nil {
		t.Fatalf("baca migrasi: %v", err)
	}
	sql := string(up)

	db, _ := newStatementTapDB(t)
	sch, err := schema.Parse(&models.DeviceToken{}, &sync.Map{}, db.NamingStrategy)
	if err != nil {
		t.Fatalf("parse schema: %v", err)
	}
	if sch.Table != "ntf_device_tokens" {
		t.Fatalf("TableName = %q, ingin ntf_device_tokens", sch.Table)
	}

	const indexName = "uidx_ntf_device_tokens_user_token"
	var unique *schema.Index
	for _, idx := range sch.ParseIndexes() {
		if idx.Name == indexName {
			unique = idx
		}
	}
	if unique == nil {
		t.Fatalf("model tidak punya indeks %s: %#v", indexName, sch.ParseIndexes())
	}
	if unique.Class != "UNIQUE" {
		t.Errorf("indeks %s tidak UNIQUE (class=%q)", indexName, unique.Class)
	}

	var modelCols []string
	for _, f := range unique.Fields {
		modelCols = append(modelCols, f.DBName)
	}
	if got := strings.Join(modelCols, ","); got != "user_id,token" {
		t.Errorf("kolom indeks model = %s, ingin user_id,token", got)
	}

	m := regexp.MustCompile(`CONSTRAINT\s+` + indexName + `\s+UNIQUE\s*\(([^)]*)\)`).FindStringSubmatch(sql)
	if m == nil {
		t.Fatalf("migrasi tidak punya CONSTRAINT %s UNIQUE (...)", indexName)
	}
	var migCols []string
	for _, c := range strings.Split(m[1], ",") {
		migCols = append(migCols, strings.TrimSpace(c))
	}
	if got := strings.Join(migCols, ","); got != strings.Join(modelCols, ",") {
		t.Errorf("kolom unik migrasi = %s, model = %s", got, strings.Join(modelCols, ","))
	}

	// Platform harus lolos di dua lapis. Nilai yang cuma ada di salah satunya
	// menghasilkan error 23514 saat INSERT (pola yang sama dijaga
	// TestSeriesEnumWhitelistMatchesMigration).
	check := regexp.MustCompile(`CHECK\s*\(platform IN \(([^)]*)\)\)`).FindStringSubmatch(sql)
	if check == nil {
		t.Fatal("migrasi tidak punya CHECK (platform IN (...))")
	}
	for _, raw := range strings.Split(check[1], ",") {
		val := strings.Trim(strings.TrimSpace(raw), "'")
		if !models.IsValidDevicePlatform(val) {
			t.Errorf("platform migrasi %q tidak ada di whitelist Go", val)
		}
	}
	for val := range models.DeviceTokenPlatforms {
		if !strings.Contains(check[1], fmt.Sprintf("'%s'", val)) {
			t.Errorf("whitelist Go punya %q yang bukan nilai CHECK migrasi", val)
		}
	}

	// Indeks daftar perangkat: tag GORM dan CREATE INDEX harus menyebut kolom
	// yang sama, karena ListByUser menyaring pada user_id dan mengurutkan
	// created_at/id. Kalau bergeser, AutoMigrate membuat indeks kedua yang tidak
	// dipakai query produksi.
	const listIndex = "idx_ntf_device_tokens_user_created"
	var composite *schema.Index
	for _, idx := range sch.ParseIndexes() {
		if idx.Name == listIndex {
			composite = idx
		}
	}
	if composite == nil {
		t.Fatalf("model tidak punya indeks %s: %#v", listIndex, sch.ParseIndexes())
	}
	var compositeCols []string
	for _, f := range composite.Fields {
		compositeCols = append(compositeCols, f.DBName)
	}
	if got := strings.Join(compositeCols, ","); got != "user_id,created_at,id" {
		t.Errorf("kolom indeks daftar = %s, ingin user_id,created_at,id", got)
	}

	listIdx := regexp.MustCompile(`CREATE INDEX IF NOT EXISTS\s+` + listIndex +
		`\s+ON\s+ntf_device_tokens\s*\(([^)]*)\)`).FindStringSubmatch(sql)
	if listIdx == nil {
		t.Fatalf("migrasi tidak punya CREATE INDEX %s", listIndex)
	}
	var migListCols []string
	for _, part := range strings.Split(listIdx[1], ",") {
		fields := strings.Fields(strings.TrimSpace(part))
		if len(fields) == 0 {
			t.Fatalf("bagian kosong dalam indeks %s", listIndex)
		}
		migListCols = append(migListCols, fields[0])
		// created_at dan id harus DESC: ORDER BY repository DESC, dan indeks ASC
		// tidak bisa dipakai untuk scan terurut (Postgres harus membalik scan).
		if fields[0] != "user_id" && (len(fields) < 2 || !strings.EqualFold(fields[1], "DESC")) {
			t.Errorf("kolom %q dalam indeks migrasi tidak DESC: %q", fields[0], part)
		}
	}
	if got := strings.Join(migListCols, ","); got != strings.Join(compositeCols, ",") {
		t.Errorf("kolom indeks migrasi = %s, model = %s", got, strings.Join(compositeCols, ","))
	}
}

// sortedKeys membuat isi map muncul terurut di pesan gagal, supaya log test
// bisa dibandingkan antar-run.
func sortedKeys(m map[string]bool) []string {
	out := make([]string, 0, len(m))
	for k := range m {
		out = append(out, k)
	}
	sort.Strings(out)
	return out
}
