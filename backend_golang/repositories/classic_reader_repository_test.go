package repositories

import (
	"os"
	"strings"
	"testing"
)

// Query komentar panel klasik tidak boleh memilih kolom virtual model usr_users
// seperti is_author_pro yang tidak ada di tabel SQL.
func TestClassicPanelCommentsDoNotSelectVirtualIsAuthorProColumn(t *testing.T) {
	raw, err := os.ReadFile("classic_reader_repository.go")
	if err != nil {
		t.Fatalf("baca classic_reader_repository.go: %v", err)
	}
	source := string(raw)
	if strings.Contains(source, "is_author_pro") {
		t.Fatal("classic_reader_repository.go masih memilih kolom SQL is_author_pro yang tidak ada di usr_users")
	}
	if !strings.Contains(source, "author_pro_until") {
		t.Fatal("classic_reader_repository.go kehilangan kolom author_pro_until untuk menghitung status Pro")
	}
}
