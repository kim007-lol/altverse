package repositories

import (
	"strings"
	"testing"

	"gorm.io/gorm"
)

// captureCreateSQL mengembalikan SQL yang dibentuk operasi Create terakhir.
// Callback dipasang di After("gorm:create") karena pada Before(...) statement
// SQL belum dibangun.
func captureCreateSQL(t *testing.T, db *gorm.DB) *[]string {
	t.Helper()
	var stmts []string
	if err := db.Callback().Create().After("gorm:create").Register("test:capture_create", func(tx *gorm.DB) {
		stmts = append(stmts, tx.Statement.SQL.String())
	}); err != nil {
		t.Fatal(err)
	}
	return &stmts
}

// TestRoleProfileUpsertEmitsInsertOnConflict mengunci bug yang pernah ada:
// Upsert tidak menghasilkan SQL apa pun karena memanggil Create(map) pada
// Model yang tidak punya nilai. Akibatnya switch-role tidak pernah menyimpan
// profil, dan akun tidak pernah dianggap punya profil author.
func TestRoleProfileUpsertEmitsInsertOnConflict(t *testing.T) {
	db, _ := newStatementTapDB(t)
	stmts := captureCreateSQL(t, db)

	if err := NewRoleProfileRepository(db).Upsert(7, "author", map[string]any{
		"pen_name": "Budi", "display_name": "Budi",
	}); err != nil {
		t.Fatalf("upsert: %v", err)
	}

	if len(*stmts) == 0 {
		t.Fatal("Upsert tidak menghasilkan SQL - profil tidak akan pernah tersimpan")
	}
	sql := (*stmts)[0]
	if !strings.Contains(sql, `INSERT INTO "usr_role_profiles"`) {
		t.Fatalf("bukan INSERT ke usr_role_profiles: %s", sql)
	}
	if !strings.Contains(sql, "ON CONFLICT") {
		t.Fatalf("tidak idempotent (tanpa ON CONFLICT): %s", sql)
	}
	if !strings.Contains(sql, `"pen_name"`) || !strings.Contains(sql, `"user_id"`) {
		t.Fatalf("kolom wajib tidak ikut ditulis: %s", sql)
	}
}

// TestRoleProfileUpsertWithEmptyValuesStillCreatesRow: memanggil switch-role
// tanpa mengisi profil apa pun tetap harus membuat baris, karena keberadaan
// baris itulah yang menandai akun punya profil author.
func TestRoleProfileUpsertWithEmptyValuesStillCreatesRow(t *testing.T) {
	db, _ := newStatementTapDB(t)
	stmts := captureCreateSQL(t, db)

	if err := NewRoleProfileRepository(db).Upsert(8, "reader", map[string]any{}); err != nil {
		t.Fatalf("upsert empty: %v", err)
	}

	if len(*stmts) == 0 {
		t.Fatal("Upsert dengan values kosong tidak menghasilkan SQL")
	}
	sql := (*stmts)[0]
	if !strings.Contains(sql, `"user_id"`) || !strings.Contains(sql, `"role"`) {
		t.Fatalf("kunci (user_id, role) harus selalu ditulis: %s", sql)
	}
	if !strings.Contains(sql, "ON CONFLICT") {
		t.Fatalf("tidak idempotent: %s", sql)
	}
}
