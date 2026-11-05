package admin

import (
	"net/http"
	"net/http/httptest"
	"regexp"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
)

// earningsWindows: kedua cabang CTE harus dipotong oleh created_at. GORM
// mengubah "?" menjadi "$N" saat statement disusun, jadi yang dicocokkan di
// sini adalah bentuk final yang akan dikirim ke Postgres.
var earningsWindows = []*regexp.Regexp{
	regexp.MustCompile(`u\.created_at >= NOW\(\) - \$\d+::interval`),
	regexp.MustCompile(`t\.created_at >= NOW\(\) - \$\d+::interval`),
}

// TestAuthorEarningsCTEIsDateBounded menjaga CTE penghasilan author tetap
// berjangka waktu: tanpa batas tanggal, kedua query (count + daftar) memindai
// SELURUH riwayat trx_episode_unlocks + trx_transactions dan biayanya tumbuh
// selamanya. DryRun membuktikannya dari statement yang disusun, tanpa ada SQL
// yang benar-benar dijalankan.
func TestAuthorEarningsCTEIsDateBounded(t *testing.T) {
	db, tap := newDryRunDB(t)
	h := NewFinanceController(db)
	gin.SetMode(gin.TestMode)

	for _, tc := range []struct {
		name     string
		query    string
		interval string
	}{
		{"tanpa period: default 30 hari", "", "30 days"},
		{"period=7d dihormati", "?period=7d", "7 days"},
		{"period=90d dihormati", "?period=90d", "90 days"},
		{"period=all tetap all-time", "?period=all", "36500 days"},
	} {
		tap.reset()
		w := httptest.NewRecorder()
		c, _ := gin.CreateTestContext(w)
		c.Request = httptest.NewRequest(http.MethodGet, "/admin/finance/author-earnings"+tc.query, nil)

		h.GetAuthorEarnings(c)

		queries := tap.snapshot()
		if len(queries) != 2 {
			t.Fatalf("%s: ingin 2 query (count + daftar), dapat %d", tc.name, len(queries))
		}

		for i, q := range queries {
			for _, window := range earningsWindows {
				if !window.MatchString(q.sql) {
					t.Errorf("%s query %d: batas waktu %s hilang dari CTE", tc.name, i, window)
				}
			}
			// Jumlah argumen harus sama dengan jumlah placeholder: satu interval
			// yang lupa diteruskan membuat Postgres menolak query, bukan
			// mengembalikan angka yang salah secara diam-diam.
			if q.bindings != len(q.vars) {
				t.Errorf("%s query %d: %d placeholder untuk %d argumen", tc.name, i, q.bindings, len(q.vars))
			}
			counted := 0
			for _, v := range q.vars {
				if s, ok := v.(string); ok && s == tc.interval {
					counted++
				}
			}
			if counted != len(earningsWindows) {
				t.Errorf("%s query %d: interval %q dipakai %d kali, ingin %d",
					tc.name, i, tc.interval, counted, len(earningsWindows))
			}
			if strings.Contains(q.sql, "?") {
				t.Errorf("%s query %d: masih ada placeholder \"?\" yang tidak terikat argumen", tc.name, i)
			}
		}
	}
}

func TestFinanceOverviewUsesCastIntervalSyntax(t *testing.T) {
	db, tap := newDryRunDB(t)
	h := NewFinanceController(db)
	gin.SetMode(gin.TestMode)

	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(http.MethodGet, "/admin/finance?period=30d", nil)
	h.GetOverview(c)

	queries := tap.snapshot()
	if len(queries) != 2 {
		t.Fatalf("GetOverview harus cukup 2 query (daily topups + FILTER withdrawals) agar bebas bottleneck, dapat %d", len(queries))
	}
	for i, q := range queries {
		if strings.Contains(strings.ToUpper(q.sql), "INTERVAL $") {
			t.Errorf("query %d menggunakan sintaks INTERVAL $N yang tidak valid di Postgres extended protocol: %s", i, q.sql)
		}
	}
}

func TestContentListSeriesMapsPublishedAndAUType(t *testing.T) {
	db, tap := newDryRunDB(t)
	h := NewContentController(db)
	gin.SetMode(gin.TestMode)

	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(http.MethodGet, "/admin/content?status=published&au_type=modern", nil)
	h.ListSeries(c)

	queries := tap.snapshot()
	if len(queries) == 0 {
		t.Fatal("diharapkan query dijalankan")
	}
	for i, q := range queries {
		if !strings.Contains(q.sql, "s.status IN ('ongoing', 'completed')") {
			t.Errorf("query %d tidak memetakan status=published ke ongoing/completed: %s", i, q.sql)
		}
		if !strings.Contains(q.sql, "s.au_type =") {
			t.Errorf("query %d tidak menerapkan filter s.au_type: %s", i, q.sql)
		}
		if strings.Contains(strings.ToUpper(q.sql), "GROUP BY") {
			t.Errorf("query %d masih memakai GROUP BY penuh yang memicu full table aggregation: %s", i, q.sql)
		}
		for _, v := range q.vars {
			if s, ok := v.(string); ok && s == "published" {
				t.Errorf("query %d meneruskan literal 'published' ke enum cnt_series_status", i)
			}
		}
	}
}

func TestUserListIncludesAuthorProAndFilter(t *testing.T) {
	db, tap := newDryRunDB(t)
	h := NewUserController(db)
	gin.SetMode(gin.TestMode)

	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(http.MethodGet, "/admin/users?role=author&pro=active", nil)
	h.ListUsers(c)

	queries := tap.snapshot()
	if len(queries) == 0 {
		t.Fatal("diharapkan query select dijalankan")
	}
	selectSQL := queries[0].sql
	if !strings.Contains(selectSQL, "author_pro_until") || !strings.Contains(selectSQL, "is_author_pro") {
		t.Errorf("SELECT tidak menyertakan kolom author_pro_until / is_author_pro: %s", selectSQL)
	}
	if !strings.Contains(selectSQL, "author_pro_until IS NOT NULL AND author_pro_until > NOW()") {
		t.Errorf("WHERE tidak menyertakan filter pro=active: %s", selectSQL)
	}
}

func TestCoinListTopUpsFiltersStatusAndSearch(t *testing.T) {
	db, tap := newDryRunDB(t)
	h := NewCoinController(db, nil)
	gin.SetMode(gin.TestMode)

	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(http.MethodGet, "/admin/topups?status=pending&search=AU-1", nil)
	h.ListTopUps(c)

	queries := tap.snapshot()
	if len(queries) == 0 {
		t.Fatal("diharapkan query select dijalankan")
	}
	selectSQL := queries[0].sql
	if !strings.Contains(selectSQL, "trx_top_ups") || !strings.Contains(selectSQL, "t.status =") || !strings.Contains(selectSQL, "coins_requested") {
		t.Errorf("query ListTopUps tidak memfilter trx_top_ups.status: %s", selectSQL)
	}
}
