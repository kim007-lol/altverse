package repositories

import (
	"os"
	"regexp"
	"strings"
	"testing"
)

// Filter status/type harus selalu sinkron dengan enum di migrasi. Kalau tidak,
// query bocor ke Postgres dengan nilai asing dan endpoint balas 500 (22P02).
func TestSeriesEnumWhitelistMatchesMigration(t *testing.T) {
	sql, err := os.ReadFile("../migrations/000002_create_cnt_tables.up.sql")
	if err != nil {
		t.Fatalf("baca migrasi: %v", err)
	}

	for _, tc := range []struct {
		enum    string
		allowed map[string]bool
	}{
		{"cnt_series_status", seriesStatuses},
		{"cnt_series_type", seriesTypes},
	} {
		re := regexp.MustCompile(`CREATE TYPE\s+` + tc.enum + `\s+AS ENUM \(([^)]*)\)`)
		m := re.FindSubmatch(sql)
		if m == nil {
			t.Fatalf("%s tidak ditemukan di migrasi", tc.enum)
		}
		values := map[string]bool{}
		for _, raw := range strings.Split(string(m[1]), ",") {
			values[strings.Trim(strings.TrimSpace(raw), "'")] = true
		}
		for v := range values {
			if !tc.allowed[v] {
				t.Errorf("%s: nilai enum %q tidak ada di whitelist", tc.enum, v)
			}
		}
		for v := range tc.allowed {
			if !values[v] {
				t.Errorf("%s: whitelist punya %q yang bukan nilai enum", tc.enum, v)
			}
		}
	}

	if seriesStatuses[SeriesVisibleStatus] {
		t.Errorf("%q ternyata nilai enum valid - cabang terjemahan status <> 'draft' jadi mati", SeriesVisibleStatus)
	}
}
