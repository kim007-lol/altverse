package repositories

import (
	"context"
	"database/sql"
	"errors"
	"os"
	"regexp"
	"sort"
	"strings"
	"testing"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// ─── Penangkap ORDER BY tanpa database ───────────────────────────────────────
//
// Verifikasi yang bermakna bukan "konstantanya berbunyi apa", melainkan
// "repository benar-benar memasang ORDER BY + OFFSET/LIMIT pada query tabel
// ini". Karena itu dipakai sesi DryRun dengan ConnPool yang selalu gagal: GORM
// menyusun statement tanpa pernah menyentuh koneksi, jadi test ini jalan tanpa
// database dan tidak bisa menulis apa pun.
//
// Catatan teknis: di mode DryRun GORM tidak mereset buffer SQL setelah setiap
// statement, sehingga pola repository `q.Count(...)` lalu `q.Find(...)`
// meninggalkan SQL lama di statement yang sama. Karena itu yang dibaca di sini
// adalah clause ORDER BY / LIMIT / OFFSET pada statement, bukan string SQL
// mentah - clause-lah yang menentukan urutan hasil di produksi.

var errNoPool = errors.New("repositories: test DryRun tidak boleh menyentuh ConnPool")

type deadConnPool struct{}

func (deadConnPool) PrepareContext(context.Context, string) (*sql.Stmt, error) { return nil, errNoPool }
func (deadConnPool) ExecContext(context.Context, string, ...any) (sql.Result, error) {
	return nil, errNoPool
}
func (deadConnPool) QueryContext(context.Context, string, ...any) (*sql.Rows, error) {
	return nil, errNoPool
}
func (deadConnPool) QueryRowContext(context.Context, string, ...any) *sql.Row { return nil }

type capturedOrder struct {
	table     string
	orderBy   string
	paginated bool
}

// orderTap menyimpan ORDER BY + status paginasi setiap statement yang DISUSUN
// (bukan yang dieksekusi) sejak terakhir kali disapu. Batasannya penting: di
// mode DryRun tidak pernah ada baris hasil, jadi relasi yang dimuat terpisah
// lewat Preload tidak disusun sama sekali dan tidak tertangkap di sini - jalur
// itu dijaga TestRepliesPreloadCarriesExplicitOrder.
type orderTap struct{ orders []capturedOrder }

func newDryRunDB(t *testing.T) (*gorm.DB, *orderTap) {
	t.Helper()

	tap := &orderTap{}
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: deadConnPool{}}), &gorm.Config{
		DryRun:                 true,
		DisableAutomaticPing:   true,
		SkipDefaultTransaction: true,
	})
	if err != nil {
		t.Fatalf("gorm.Open DryRun: %v", err)
	}

	err = db.Callback().Query().After("gorm:query").Register("test:capture_order", func(tx *gorm.DB) {
		c, ok := tx.Statement.Clauses["ORDER BY"]
		if !ok {
			return
		}
		orderBy, ok := c.Expression.(clause.OrderBy)
		if !ok {
			return
		}
		table := tx.Statement.Table
		if table == "" && tx.Statement.Schema != nil {
			table = tx.Statement.Schema.Table
		}
		// GORM menyimpan LIMIT dan OFFSET dalam SATU clause bernama "LIMIT"
		// (clause.Limit{Limit, Offset}) - tidak ada clause "OFFSET" tersendiri,
		// jadi "berpaginasi" berarti keduanya ada di clause itu.
		paginated := false
		if c, ok := tx.Statement.Clauses["LIMIT"]; ok {
			if l, ok := c.Expression.(clause.Limit); ok {
				paginated = l.Limit != nil && *l.Limit > 0 && l.Offset > 0
			}
		}
		tap.orders = append(tap.orders, capturedOrder{
			table:     table,
			orderBy:   renderOrderBy(orderBy),
			paginated: paginated,
		})
	})
	if err != nil {
		t.Fatalf("register callback penangkap ORDER BY: %v", err)
	}
	return db, tap
}

// renderOrderBy menormalkan clause jadi satu baris. Kolom raw dari
// DB.Order("a DESC, b ASC") dipertahankan apa adanya, sehingga string yang
// dibandingkan test di bawah persis sama dengan yang dikirim ke Postgres.
func renderOrderBy(orderBy clause.OrderBy) string {
	parts := make([]string, 0, len(orderBy.Columns))
	for _, col := range orderBy.Columns {
		name := col.Column.Name
		if col.Column.Table != "" {
			name = col.Column.Table + "." + name
		}
		if !col.Column.Raw && col.Desc {
			name += " DESC"
		}
		parts = append(parts, name)
	}
	return normalizeOrder(strings.Join(parts, ", "))
}

func normalizeOrder(s string) string { return strings.Join(strings.Fields(s), " ") }

// assert menuntut ada query berpaginasi pada table yang dimaksud, dengan ORDER
// BY persis seperti yang diharapkan.
func (tap *orderTap) assert(t *testing.T, table, want string) {
	t.Helper()

	want = normalizeOrder(want)
	for _, o := range tap.orders {
		if o.table != table || !o.paginated {
			continue
		}
		if o.orderBy != want {
			t.Errorf("%s: ORDER BY ingin %q, dapat %q", table, want, o.orderBy)
		}
		return
	}
	t.Fatalf("%s: tidak ada query berpaginasi (OFFSET+LIMIT) dengan ORDER BY yang tertangkap: %#v", table, tap.orders)
}

// TestPaginatedQueriesCarryDeterministicOrder membuktikan ORDER BY ber-tiebreaker
// unik benar-benar terpasang pada setiap daftar berpaginasi.
func TestPaginatedQueriesCarryDeterministicOrder(t *testing.T) {
	db, tap := newDryRunDB(t)
	reader := uint64(1)

	gamification := NewGamificationRepository(db)
	if _, _, err := gamification.GetSeasonLeaderboard(1, 2, 20); err != nil {
		t.Fatalf("GetSeasonLeaderboard: %v", err)
	}
	tap.assert(t, "gam_season_xp", seasonLeaderboardOrder)

	social := NewSocialRepository(db)

	tap.orders = nil
	if _, _, err := social.GetFollowers(reader, 2, 20); err != nil {
		t.Fatalf("GetFollowers: %v", err)
	}
	tap.assert(t, "soc_follows", followerListOrder)

	tap.orders = nil
	if _, _, err := social.GetFollowing(reader, 2, 20); err != nil {
		t.Fatalf("GetFollowing: %v", err)
	}
	tap.assert(t, "soc_follows", followingListOrder)

	tap.orders = nil
	if _, _, err := social.GetBookmarks(reader, 2, 20); err != nil {
		t.Fatalf("GetBookmarks: %v", err)
	}
	tap.assert(t, "soc_bookmarks", bookmarkListOrder)

	tap.orders = nil
	if _, _, err := social.FindCommentsByEpisodeID(3, 2, 20, 0); err != nil {
		t.Fatalf("FindCommentsByEpisodeID: %v", err)
	}
	tap.assert(t, "soc_comments", commentListOrder)

	transactions := NewTransactionRepository(db)

	tap.orders = nil
	if _, _, err := transactions.FindTransactionsByUserID(reader, 2, 20); err != nil {
		t.Fatalf("FindTransactionsByUserID: %v", err)
	}
	tap.assert(t, "trx_transactions", ledgerNewestFirstOrder)

	tap.orders = nil
	if _, _, err := transactions.FindWithdrawalsByUserID(reader, 2, 20); err != nil {
		t.Fatalf("FindWithdrawalsByUserID: %v", err)
	}
	tap.assert(t, "trx_withdrawals", ledgerNewestFirstOrder)

	tap.orders = nil
	if _, _, err := transactions.FindPendingWithdrawals(2, 20); err != nil {
		t.Fatalf("FindPendingWithdrawals: %v", err)
	}
	tap.assert(t, "trx_withdrawals", queueOldestFirstOrder)

	unlocks := NewEpisodeUnlockRepository(db)
	tap.orders = nil
	if _, _, err := unlocks.ListByUser(reader, 2, 20); err != nil {
		t.Fatalf("ListByUser unlocks: %v", err)
	}
	tap.assert(t, "trx_episode_unlocks", ledgerNewestFirstOrder)

	notifications := NewNotificationRepository(db)
	tap.orders = nil
	if _, _, err := notifications.ListByUser(reader, nil, 2, 20); err != nil {
		t.Fatalf("ListByUser notifications: %v", err)
	}
	tap.assert(t, "ntf_notifications", ledgerNewestFirstOrder)

	tracking := NewTrackingRepository(db)
	tap.orders = nil
	if _, _, err := tracking.FindReadingHistoriesByUser(reader, 2, 20); err != nil {
		t.Fatalf("FindReadingHistoriesByUser: %v", err)
	}
	tap.assert(t, "trc_reading_histories", readingHistoryListOrder)
}

// TestSeriesOrderPresetsAreDeterministic menutup jalur series_repository yang
// merangkai ORDER BY dari peta preset, bukan dari satu konstanta.
func TestSeriesOrderPresetsAreDeterministic(t *testing.T) {
	db, tap := newDryRunDB(t)
	series := NewSeriesRepository(db)

	for _, tc := range []struct {
		orderBy string
		want    string
	}{
		{"views", "total_views DESC, id DESC"},
		{"likes", "total_likes DESC, id DESC"},
		{"newest", "created_at DESC, id DESC"},
		{"updated", "updated_at DESC, id DESC"},
		{"", "updated_at DESC, id DESC"},      // tanpa order_by: default
		{"bogus", "updated_at DESC, id DESC"}, // nilai asing diabaikan, bukan di-interpolasi
	} {
		tap.orders = nil
		if _, _, err := series.FindAll(SeriesFilter{
			Status:  SeriesVisibleStatus,
			OrderBy: tc.orderBy,
			Page:    2,
			PerPage: 20,
		}); err != nil {
			t.Fatalf("FindAll(order_by=%q): %v", tc.orderBy, err)
		}
		// FindAll joins the author table, so the ordering must be qualified.
		qualified := "cnt_series." + strings.ReplaceAll(tc.want, ", id DESC", ", cnt_series.id DESC")
		tap.assert(t, "cnt_series", qualified)

		mapped, known := seriesOrderPresets[tc.orderBy]
		switch {
		case known && normalizeOrder(mapped) != normalizeOrder(tc.want):
			t.Errorf("preset %q = %q, ingin %q", tc.orderBy, mapped, tc.want)
		case !known && tc.orderBy != "" && tc.orderBy != "bogus":
			t.Errorf("preset %q tidak ada di seriesOrderPresets", tc.orderBy)
		}
		if !known && normalizeOrder(seriesDefaultOrder) != normalizeOrder(tc.want) {
			t.Errorf("order_by %q jatuh ke default %q, ingin %q", tc.orderBy, seriesDefaultOrder, tc.want)
		}
	}
}

// ─── Penjaga statis ──────────────────────────────────────────────────────────

// Rantai method sebelum .Order (mis. .Where("deleted_at IS NULL") untuk
// soft delete) diperbolehkan: yang dijaga adalah ORDER BY eksplisit yang
// ditutup kolom unik, bukan bentuk tunggal return db.Order(...).
var preloadRepliesRE = regexp.MustCompile(
	`Preload\("Replies", func\(db \*gorm\.DB\) \*gorm\.DB \{\s*return db(?:\.\w+\("[^"]*"\))*\.Order\("([^"]*)"\)`)

// TestRepliesPreloadCarriesExplicitOrder menjaga ORDER BY pada preload balasan.
// Kueri ini tidak bisa ditangkap lewat DryRun: tanpa baris hasil, relasi tidak
// pernah dimuat dan tidak ada statement yang disusun - jadi yang diperiksa
// adalah sumbernya. Alasannya nyata: balasan tanpa ORDER BY kembali dalam urutan
// serah Postgres, sehingga thread komentar berpindah posisi setiap reload.
func TestRepliesPreloadCarriesExplicitOrder(t *testing.T) {
	src, err := os.ReadFile("social_repository.go")
	if err != nil {
		t.Fatalf("baca social_repository.go: %v", err)
	}
	m := preloadRepliesRE.FindSubmatch(src)
	if m == nil {
		t.Fatal(`Preload("Replies") dengan db.Order(...) eksplisit tidak ditemukan`)
	}
	order := normalizeOrder(string(m[1]))
	if order != "created_at ASC, id ASC" {
		t.Errorf("order balasan = %q, mau \"created_at ASC, id ASC\"", order)
	}
	if !uniqueOrderColumns[lastOrderColumn(order)] {
		t.Errorf("order balasan tidak ditutup kolom unik: %q", order)
	}
}

// uniqueOrderColumns: kolom yang dijamin unik dalam satu hasil query (primary
// key atau salah satu anggotanya).
var uniqueOrderColumns = map[string]bool{
	"id":          true,
	"user_id":     true,
	"author_id":   true,
	"follower_id": true,
	"followed_id": true,
	"series_id":   true,
	"episode_id":  true,
	"comment_id":  true,
	"season_id":   true,
}

// orderWithoutTiebreakerReasons: ORDER BY yang sengaja dibiarkan tanpa
// tiebreaker, beserta alasannya.
var orderWithoutTiebreakerReasons = map[string]string{
	"episode_number ASC": "UNIQUE (series_id, episode_number) - urutannya sudah unik",
	"page_number ASC":    "UNIQUE (episode_id, page_number) - daftar halaman, tidak di-offset",
	"name ASC":           "gam_badges.name / cnt_genres.name UNIQUE - daftar kecil tanpa paginasi",
}

var orderCallRE = regexp.MustCompile(`Order\((?:"([^"]*)"|([A-Za-z_][A-Za-z0-9_]*))\)`)

// TestEveryRepositoryOrderByIsStable memindai seluruh repositories/*.go dan
// menuntut setiap Order(...) berakhir dengan kolom unik - atau tercatat di
// orderWithoutTiebreakerReasons beserta alasannya. Penjaga murah supaya query
// baru tidak diam-diam mengembalikan perilaku ORDER BY lama.
func TestEveryRepositoryOrderByIsStable(t *testing.T) {
	// Identifier yang dipakai sebagai argumen Order() dipecah ke nilainya,
	// supaya yang dinilai tetap string ORDER BY final.
	orderIdents := map[string]string{
		"seasonLeaderboardOrder":  seasonLeaderboardOrder,
		"followerListOrder":       followerListOrder,
		"followingListOrder":      followingListOrder,
		"bookmarkListOrder":       bookmarkListOrder,
		"commentListOrder":        commentListOrder,
		"ledgerNewestFirstOrder":  ledgerNewestFirstOrder,
		"queueOldestFirstOrder":   queueOldestFirstOrder,
		"readingHistoryListOrder": readingHistoryListOrder,
		"order":                   "", // series_repository: variabel preset, diuji terpisah
	}

	files, err := os.ReadDir(".")
	if err != nil {
		t.Fatalf("baca direktori repositories: %v", err)
	}

	names := make([]string, 0, len(files))
	for _, f := range files {
		if f.IsDir() || !strings.HasSuffix(f.Name(), ".go") || strings.HasSuffix(f.Name(), "_test.go") {
			continue
		}
		names = append(names, f.Name())
	}
	sort.Strings(names)

	checked := 0
	for _, name := range names {
		src, err := os.ReadFile(name)
		if err != nil {
			t.Fatalf("baca %s: %v", name, err)
		}
		for _, m := range orderCallRE.FindAllStringSubmatch(string(src), -1) {
			order, ident := m[1], m[2]
			if order == "" {
				value, ok := orderIdents[ident]
				if !ok {
					t.Errorf("%s: Order(%s) memakai ekspresi yang tidak dikenal test; tambahkan ke orderIdents", name, ident)
					continue
				}
				if ident == "order" {
					continue // preset series diuji TestSeriesOrderPresetsAreDeterministic
				}
				order = value
			}

			checked++
			last := lastOrderColumn(order)
			if uniqueOrderColumns[last] {
				continue
			}
			if _, documented := orderWithoutTiebreakerReasons[order]; documented {
				continue
			}
			t.Errorf("%s: ORDER BY %q tidak deterministik (kolom terakhir %q); tutup dengan kolom unik atau catat alasannya", name, order, last)
		}
	}

	if checked < 10 {
		t.Fatalf("hanya %d Order(...) yang terscan - regex pemindaian kemungkinan rusak", checked)
	}
}

// lastOrderColumn mengambil kolom pada term ORDER BY paling belakang, tanpa
// prefix tabel dan tanpa arah (ASC/DESC).
func lastOrderColumn(order string) string {
	terms := strings.Split(order, ",")
	last := strings.ToUpper(strings.TrimSpace(terms[len(terms)-1]))
	last = strings.TrimSpace(strings.TrimSuffix(last, " DESC"))
	last = strings.TrimSpace(strings.TrimSuffix(last, " ASC"))
	if idx := strings.LastIndex(last, "."); idx >= 0 {
		last = last[idx+1:]
	}
	return strings.ToLower(last)
}
