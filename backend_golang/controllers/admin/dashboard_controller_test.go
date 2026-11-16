package admin

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/http/httptest"
	"regexp"
	"sort"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

// ─── Database mati-matian: tidak pernah menyentuh DB asli ─────────────────────
//
// Pola ConnPool palsu diambil dari repositories/list_order_test.go: GORM
// menyusun statement lalu kena error dari pool, sehingga jalur query handler
// bisa dijalankan sungguhan tanpa koneksi - dan tanpa kemungkinan menulis ke
// database mana pun.

var errPoolMati = errors.New("admin test: ConnPool palsu tidak boleh menyentuh database")

type failingConnPool struct{}

func (failingConnPool) PrepareContext(context.Context, string) (*sql.Stmt, error) {
	return nil, errPoolMati
}
func (failingConnPool) ExecContext(context.Context, string, ...any) (sql.Result, error) {
	return nil, errPoolMati
}
func (failingConnPool) QueryContext(context.Context, string, ...any) (*sql.Rows, error) {
	return nil, errPoolMati
}
func (failingConnPool) QueryRowContext(context.Context, string, ...any) *sql.Row { return nil }

func newFailingDB(t *testing.T) *gorm.DB {
	t.Helper()

	db, err := gorm.Open(postgres.New(postgres.Config{Conn: failingConnPool{}}), &gorm.Config{
		DisableAutomaticPing:   true,
		SkipDefaultTransaction: true,
		Logger:                 logger.New(log.New(io.Discard, "", 0), logger.Config{LogLevel: logger.Silent}),
	})
	if err != nil {
		t.Fatalf("gorm.Open dengan ConnPool palsu: %v", err)
	}
	return db
}

// ─── Penangkap SQL (DryRun) ───────────────────────────────────────────────────

// bindingRe hitung placeholder final. GORM menerjemahkan "?" di Raw SQL menjadi
// "$1, $2, ..." milik Postgres saat statement disusun, jadi jumlah $N-lah yang
// harus sama dengan jumlah argumen yang dikirim handler.
var bindingRe = regexp.MustCompile(`\$\d+`)

type capturedQuery struct {
	sql      string
	vars     []any
	bindings int
}

type sqlTap struct {
	mu      sync.Mutex
	queries []capturedQuery
}

func (tap *sqlTap) snapshot() []capturedQuery {
	tap.mu.Lock()
	defer tap.mu.Unlock()
	return append([]capturedQuery(nil), tap.queries...)
}

func (tap *sqlTap) reset() {
	tap.mu.Lock()
	defer tap.mu.Unlock()
	tap.queries = nil
}

// newDryRunDB menyusun SQL saja: ConnPool tidak pernah ditanya, jadi test ini
// membuktikan batas tanggal di statement tanpa menjalankan apa pun.
func newDryRunDB(t *testing.T) (*gorm.DB, *sqlTap) {
	t.Helper()

	tap := &sqlTap{}
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: failingConnPool{}}), &gorm.Config{
		DryRun:                 true,
		DisableAutomaticPing:   true,
		SkipDefaultTransaction: true,
		Logger:                 logger.New(log.New(io.Discard, "", 0), logger.Config{LogLevel: logger.Silent}),
	})
	if err != nil {
		t.Fatalf("gorm.Open DryRun: %v", err)
	}

	if err := db.Callback().Row().After("gorm:row").Register("test:capture_row", func(tx *gorm.DB) {
		tap.mu.Lock()
		defer tap.mu.Unlock()
		built := tx.Statement.SQL.String()
		tap.queries = append(tap.queries, capturedQuery{
			sql:      built,
			vars:     append([]any(nil), tx.Statement.Vars...),
			bindings: len(bindingRe.FindAllString(built, -1)),
		})
	}); err != nil {
		t.Fatalf("register callback penangkap SQL: %v", err)
	}
	return db, tap
}

// ─── Bentuk respon ────────────────────────────────────────────────────────────

// dashboardOverviewKeys adalah kontrak ke ../web_admin/app/dashboard/page.tsx.
// Mengubah salah satunya = halaman admin menampilkan 0 diam-diam.
var dashboardOverviewKeys = []string{
	"pending_reports",
	"pending_withdrawals",
	"recent_topups",
	"total_authors",
	"total_episodes",
	"total_revenue_idr",
	"total_series",
	"total_users",
	"user_growth",
}

func assertKeys(t *testing.T, got map[string]any) {
	t.Helper()

	names := make([]string, 0, len(got))
	for k := range got {
		names = append(names, k)
	}
	sort.Strings(names)
	if strings.Join(names, ",") != strings.Join(dashboardOverviewKeys, ",") {
		t.Errorf("kunci respon = %v, ingin %v", names, dashboardOverviewKeys)
	}
}

func TestDashboardOverviewPayloadKeySet(t *testing.T) {
	flat := decodeData(t, dashboardMetrics{}.payload())
	assertKeys(t, flat)
}

// decodeData meneguhkan payload lewat JSON, jadi yang diuji adalah kunci dan
// tipe yang benar-benar dilihat klien, bukan struct Go-nya.
func decodeData(t *testing.T, data any) map[string]any {
	t.Helper()

	raw, err := json.Marshal(data)
	if err != nil {
		t.Fatalf("marshal payload: %v", err)
	}
	var flat map[string]any
	if err := json.Unmarshal(raw, &flat); err != nil {
		t.Fatalf("unmarshal payload: %v", err)
	}
	return flat
}

func decodeOverview(t *testing.T, w *httptest.ResponseRecorder) map[string]any {
	t.Helper()

	var envelope struct {
		Success bool           `json:"success"`
		Message string         `json:"message"`
		Data    map[string]any `json:"data"`
	}
	if err := json.Unmarshal(w.Body.Bytes(), &envelope); err != nil {
		t.Fatalf("body %s bukan envelope JSON: %v", w.Body.String(), err)
	}
	if !envelope.Success {
		t.Errorf("success = false, body = %s", w.Body.String())
	}
	if envelope.Message != "Dashboard overview fetched" {
		t.Errorf("message = %q", envelope.Message)
	}
	return envelope.Data
}

// TestGetOverviewFullShapeWhenEveryQueryFails membiakkan perilaku lama: ketika
// semua agregat gagal, klien tetap terima 200 dengan SEMUA kunci bernilai nol -
// tidak ada kunci yang hilang dan tidak ada 500.
func TestGetOverviewFullShapeWhenEveryQueryFails(t *testing.T) {
	gin.SetMode(gin.TestMode)
	h := NewDashboardController(newFailingDB(t))

	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(http.MethodGet, "/admin/dashboard", nil)

	h.GetOverview(c)

	if w.Code != http.StatusOK {
		t.Fatalf("status = %d, ingin 200", w.Code)
	}
	data := decodeOverview(t, w)
	assertKeys(t, data)

	for _, key := range []string{"total_users", "total_authors", "total_series", "total_episodes", "pending_withdrawals", "pending_reports"} {
		if v, ok := data[key].(float64); !ok || v != 0 {
			t.Errorf("%s = %v, ingin 0 (agregat gagal harus menghasilkan nol, bukan kunci hilang)", key, data[key])
		}
	}
	if v, ok := data["total_revenue_idr"].(float64); !ok || v != 0 {
		t.Errorf("total_revenue_idr = %v, ingin 0", data["total_revenue_idr"])
	}
	for _, key := range []string{"user_growth", "recent_topups"} {
		if data[key] != nil {
			t.Errorf("%s = %v, ingin null seperti sebelumnya", key, data[key])
		}
	}
}

// ─── Fan-out ──────────────────────────────────────────────────────────────────

func staticSession(db *gorm.DB) func(context.Context) *gorm.DB {
	return func(ctx context.Context) *gorm.DB { return db.WithContext(ctx) }
}

func TestFailingAggregateDoesNotWipeTheOthers(t *testing.T) {
	db := newFailingDB(t)

	var m dashboardMetrics
	aggregates := []dashboardAggregate{
		{"total_users", func(*gorm.DB) error { m.totalUsers = 42; return nil }},
		{"total_revenue_idr", func(*gorm.DB) error { return errors.New("revenue mati") }},
		{"total_series", func(*gorm.DB) error { m.totalSeries = 7; return nil }},
		{"recent_topups", func(*gorm.DB) error {
			m.recentTopups = []recentTopup{{OrderID: "AU-1", Coins: 100}}
			return nil
		}},
		{"pending_reports", func(*gorm.DB) error { return errors.New("reports mati") }},
	}

	runDashboardAggregates(context.Background(), staticSession(db), aggregates)

	if m.totalUsers != 42 || m.totalSeries != 7 || len(m.recentTopups) != 1 {
		t.Errorf("agregat yang sukses ikut hilang: users=%d series=%d topups=%d",
			m.totalUsers, m.totalSeries, len(m.recentTopups))
	}
	if m.totalRevenueIDR != 0 || m.pendingReports != 0 {
		t.Errorf("agregat gagal harus tetap nol: revenue=%v reports=%d", m.totalRevenueIDR, m.pendingReports)
	}

	assertKeys(t, decodeData(t, m.payload()))
}

// TestPanicInOneAggregateDoesNotSinkTheRequest: goroutine agregat berada di
// luar middleware recovery Gin - tanpa pemulihan, satu panic mematikan proses.
func TestPanicInOneAggregateDoesNotSinkTheRequest(t *testing.T) {
	db := newFailingDB(t)

	var m dashboardMetrics
	aggregates := []dashboardAggregate{
		{"total_users", func(*gorm.DB) error { m.totalUsers = 5; return nil }},
		{"ledak", func(*gorm.DB) error { panic("statement rusak") }},
		{"total_episodes", func(*gorm.DB) error { m.totalEpisodes = 9; return nil }},
	}

	runDashboardAggregates(context.Background(), staticSession(db), aggregates)

	if m.totalUsers != 5 || m.totalEpisodes != 9 {
		t.Errorf("agregat lain ikut gugur karena panic: users=%d episodes=%d", m.totalUsers, m.totalEpisodes)
	}
}

type ctxKey struct{}

// TestEachAggregateGetsOwnSessionAndDeadline menjaga dua hal yang tidak bisa
// dibuktikan tanpa -race: tiap goroutine memegang Statement sendiri (bukan
// *gorm.DB yang sama) dan context-nya turunan request dengan deadline.
func TestEachAggregateGetsOwnSessionAndDeadline(t *testing.T) {
	db := newFailingDB(t)

	var (
		mu         sync.Mutex
		statements = map[*gorm.Statement]string{}
		dupes      []string
	)

	mark := func(name string, sess *gorm.DB) {
		mu.Lock()
		defer mu.Unlock()
		if other, seen := statements[sess.Statement]; seen {
			dupes = append(dupes, fmt.Sprintf("%s dan %s berbagi Statement %p", other, name, sess.Statement))
		}
		statements[sess.Statement] = name
	}

	aggregates := []dashboardAggregate{
		{"total_users", func(sess *gorm.DB) error {
			mark("total_users", sess)
			ctx := sess.Statement.Context
			if ctx == nil {
				return errors.New("sesi tanpa context")
			}
			if ctx.Value(ctxKey{}) != "request" {
				return errors.New("context tidak turunan request gin")
			}
			deadline, ok := ctx.Deadline()
			if !ok {
				return errors.New("context tanpa deadline")
			}
			if left := time.Until(deadline); left <= 0 || left > dashboardQueryTimeout {
				return fmt.Errorf("deadline %v di luar plafon %v", left, dashboardQueryTimeout)
			}
			return nil
		}},
		{"total_series", func(sess *gorm.DB) error {
			mark("total_series", sess)
			if sess.Statement.Context.Value(ctxKey{}) != "request" {
				return errors.New("context tidak turunan request gin")
			}
			return nil
		}},
	}

	parent := context.WithValue(context.Background(), ctxKey{}, "request")
	runDashboardAggregates(parent, staticSession(db), aggregates)

	if len(statements) != len(aggregates) {
		t.Errorf("hanya %d Statement untuk %d agregat", len(statements), len(aggregates))
	}
	if len(dupes) > 0 {
		t.Errorf("Statement dibagikan antar goroutine (data race): %v", dupes)
	}
}

// TestRequestCancellationReachesQuery: context request yang sudah dibatalkan
// harus sampai ke sesi, supaya agregat gagal cepat dan tidak menunggu plafon
// 5 detik utuh.
func TestRequestCancellationReachesQuery(t *testing.T) {
	db := newFailingDB(t)

	parent, cancel := context.WithCancel(context.Background())
	cancel()

	var doneBeforeQuery int32
	aggregates := []dashboardAggregate{
		{"total_users", func(sess *gorm.DB) error {
			if sess.Statement.Context.Err() == nil {
				return errors.New("sesi masih hidup padahal request dibatalkan")
			}
			atomic.AddInt32(&doneBeforeQuery, 1)
			return nil
		}},
	}

	runDashboardAggregates(parent, staticSession(db), aggregates)

	if atomic.LoadInt32(&doneBeforeQuery) != 1 {
		t.Error("agregat tidak menerima context yang sudah dibatalkan")
	}
}

// TestAggregatesRunConcurrentlyWithinWorkerLimit: latensi endpoint harus
// mendekati agregat terlambat, bukan jumlah semuanya - itu alasan utama query
// ini diparalelkan. Batas worker dijaga supaya pool 25 koneksi tidak dimakan
// satu request dashboard.
func TestAggregatesRunConcurrentlyWithinWorkerLimit(t *testing.T) {
	db := newFailingDB(t)

	const (
		perQuery = 100 * time.Millisecond
		total    = 6 // lebih dari dashboardMaxWorkers
	)

	var inFlight, peak int32
	aggregates := make([]dashboardAggregate, total)
	for i := range aggregates {
		aggregates[i] = dashboardAggregate{
			name: fmt.Sprintf("agg-%d", i),
			run: func(*gorm.DB) error {
				cur := atomic.AddInt32(&inFlight, 1)
				for {
					old := atomic.LoadInt32(&peak)
					if cur <= old || atomic.CompareAndSwapInt32(&peak, old, cur) {
						break
					}
				}
				time.Sleep(perQuery)
				atomic.AddInt32(&inFlight, -1)
				return nil
			},
		}
	}

	start := time.Now()
	runDashboardAggregates(context.Background(), staticSession(db), aggregates)
	elapsed := time.Since(start)

	if sequential := time.Duration(total) * perQuery; elapsed >= sequential {
		t.Errorf("agregat jalan berurutan: %v >= %v", elapsed, sequential)
	}
	if peak < 2 {
		t.Errorf("hanya %d agregat berjalan bersamaan, padahal tujuannya paralel", peak)
	}
	if peak > dashboardMaxWorkers {
		t.Errorf("peak %d melewati batas worker %d", peak, dashboardMaxWorkers)
	}
}
