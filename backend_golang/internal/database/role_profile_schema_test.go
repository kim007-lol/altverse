package database

import (
	"reflect"
	"regexp"
	"strings"
	"testing"

	"aureader/backend/models"
)

// ddlStatements menjalankan EnsureSchema terhadap pool penangkap dan
// mengembalikan seluruh pernyataan yang dieksekusi, sudah dinormalisasi spasinya.
func ddlStatements(t *testing.T) []string {
	t.Helper()
	pool := &indexSQLCapture{}
	EnsureSchema(newIndexCaptureDB(t, pool))
	return pool.statements
}

func findStatement(stmts []string, needle string) string {
	for _, s := range stmts {
		if strings.Contains(s, needle) {
			return s
		}
	}
	return ""
}

// TestEnsureSchemaCreatesRoleProfileTable memastikan tabel profil per-peran
// benar-benar dibuat oleh jalur startup (bukan hanya ada di file migrasi).
func TestEnsureSchemaCreatesRoleProfileTable(t *testing.T) {
	stmts := ddlStatements(t)

	create := findStatement(stmts, "CREATE TABLE IF NOT EXISTS usr_role_profiles")
	if create == "" {
		t.Fatal("EnsureSchema tidak membuat tabel usr_role_profiles")
	}
	if !strings.Contains(create, "uq_usr_role_profiles_user_role UNIQUE (user_id, role)") {
		t.Errorf("tabel harus punya UNIQUE (user_id, role) agar ON CONFLICT bekerja:\n%s", create)
	}
	if !strings.Contains(create, "REFERENCES usr_users(id)") {
		t.Errorf("kolom user_id harus mereferensikan usr_users:\n%s", create)
	}
}

// TestRoleProfileUIDDLMatchesModelColumns menangkap penyimpangan antara DDL dan
// model: kolom yang ada di model tetapi tidak dibuat di DDL akan membuat INSERT
// gagal saat dijalankan, dan itu tidak terlihat oleh test yang memakai fake repo.
func TestRoleProfileUIDDLMatchesModelColumns(t *testing.T) {
	ddl := findStatement(ddlStatements(t), "CREATE TABLE IF NOT EXISTS usr_role_profiles")
	if ddl == "" {
		t.Fatal("DDL usr_role_profiles tidak ditemukan")
	}

	// Nama kolom mengikuti konvensi GORM: nama field Go diubah ke snake_case.
	// Dihitung dari model, bukan daftar manual, supaya menambah field baru di
	// model tanpa menyesuaikan DDL akan langsung ketahuan.
	rt := reflect.TypeOf(models.UserRoleProfile{})
	for i := 0; i < rt.NumField(); i++ {
		f := rt.Field(i)
		// Turunan (gorm:"-") tidak pernah jadi kolom.
		if strings.Contains(f.Tag.Get("gorm"), `"-"`) {
			continue
		}
		col := toSnakeCase(f.Name)
		if !regexp.MustCompile(`\b` + regexp.QuoteMeta(col) + `\b`).MatchString(ddl) {
			t.Errorf("kolom model %q tidak ada di DDL usr_role_profiles", col)
		}
	}
}

// toSnakeCase mengubah CamelCase menjadi snake_case sesuai konvensi GORM.
// Akronim berurutan tetap satu kata: "UserID" -> "user_id", "AvatarURL" ->
// "avatar_url" (bukan "avatar_u_r_l").
func toSnakeCase(s string) string {
	var b strings.Builder
	runes := []rune(s)
	for i, r := range runes {
		if r >= 'A' && r <= 'Z' {
			prevLower := i > 0 && runes[i-1] >= 'a' && runes[i-1] <= 'z'
			nextLower := i+1 < len(runes) && runes[i+1] >= 'a' && runes[i+1] <= 'z'
			// Sisipkan pemisah sebelum huruf besar yang mengawali kata baru:
			// setelah huruf kecil, atau sebelum huruf kecil pada akhir akronim.
			if i > 0 && (prevLower || nextLower) {
				b.WriteByte('_')
			}
			b.WriteRune(r - 'A' + 'a')
			continue
		}
		b.WriteRune(r)
	}
	return b.String()
}

// TestEnsureSchemaRoleProfileBackfillIsAdditive memastikan backfill hanya
// menambah baris dan tidak pernah menghapus data (aturan DATABASE_GUARD).
func TestEnsureSchemaRoleProfileBackfillIsAdditive(t *testing.T) {
	stmts := ddlStatements(t)

	for _, s := range stmts {
		upper := strings.ToUpper(s)
		for _, forbidden := range []string{"DROP ", "TRUNCATE", "DELETE FROM"} {
			if strings.Contains(upper, forbidden) {
				t.Fatalf("EnsureSchema memuat operasi destruktif %q:\n%s", forbidden, s)
			}
		}
	}

	readerBackfill := findStatement(stmts, "'reader'::usr_role")
	if readerBackfill == "" || !strings.Contains(readerBackfill, "INSERT INTO usr_role_profiles") {
		t.Error("backfill profil reader tidak ditemukan")
	}
	authorBackfill := findStatement(stmts, "'author'::usr_role")
	if authorBackfill == "" || !strings.Contains(authorBackfill, "INSERT INTO usr_role_profiles") {
		t.Error("backfill profil author tidak ditemukan")
	}
	// Backfill harus idempoten: hanya menyisipkan bila belum ada.
	if !strings.Contains(authorBackfill, "NOT EXISTS") {
		t.Error("backfill author harus idempoten (NOT EXISTS)")
	}
}
