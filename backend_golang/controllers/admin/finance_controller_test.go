package admin

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"reflect"
	"regexp"
	"strings"
	"testing"
	"time"

	"aureader/backend/pkg/r2"
	"github.com/gin-gonic/gin"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

func TestProcessTopUpRequiresExplicitApprovalDecision(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, body := range []string{`{}`, `{"approved":null}`, `{"approved":"yes"}`} {
		t.Run(body, func(t *testing.T) {
			db, tap := newDryRunDB(t)
			h := NewCoinController(db, nil)
			w := httptest.NewRecorder()
			c, _ := gin.CreateTestContext(w)
			c.Params = gin.Params{{Key: "id", Value: "1"}}
			c.Request = httptest.NewRequest(http.MethodPost, "/admin/topups/1/process", strings.NewReader(body))
			c.Request.Header.Set("Content-Type", "application/json")
			h.ProcessTopUp(c)
			if w.Code != http.StatusUnprocessableEntity {
				t.Fatalf("missing/invalid decision must return 422, got %d", w.Code)
			}
			if len(tap.snapshot()) != 0 {
				t.Fatal("invalid decision must not access database")
			}
		})
	}
}

// topUpSQL is a strict, package-local database/sql script. It executes the real
// controller and GORM transaction callbacks, but does not emulate PostgreSQL
// persistence, constraints, or concurrent transactions. No DSN/network is used.
type topUpSQLStep struct {
	kind     string
	sql      string
	args     []any
	columns  []string
	values   [][]driver.Value
	affected int64
	err      error
}

type topUpSQL struct {
	t     *testing.T
	steps []topUpSQLStep
}

func (s *topUpSQL) take(kind, query string, args []driver.NamedValue) topUpSQLStep {
	s.t.Helper()
	if len(s.steps) == 0 {
		s.t.Fatalf("unexpected %s: %s", kind, query)
	}
	step := s.steps[0]
	s.steps = s.steps[1:]
	if kind != step.kind || strings.Join(strings.Fields(query), " ") != step.sql {
		s.t.Fatalf("got %s %s; want %s %s", kind, query, step.kind, step.sql)
	}
	if len(args) != len(step.args) {
		s.t.Fatalf("%s: got %d arguments, want %d", query, len(args), len(step.args))
	}
	for i, want := range step.args {
		if pattern, ok := want.(*regexp.Regexp); ok {
			value, ok := args[i].Value.(string)
			if !ok || !pattern.MatchString(value) {
				s.t.Fatalf("argument %d = %v; want %s", i, args[i].Value, pattern)
			}
		} else if !reflect.DeepEqual(args[i].Value, want) {
			s.t.Fatalf("argument %d = %#v; want %#v", i, args[i].Value, want)
		}
	}
	return step
}

func (s *topUpSQL) Connect(context.Context) (driver.Conn, error) { return &topUpSQLConn{s}, nil }
func (*topUpSQL) Driver() driver.Driver                          { return topUpSQLDriver{} }

type topUpSQLDriver struct{}

func (topUpSQLDriver) Open(string) (driver.Conn, error) {
	return nil, errors.New("network forbidden in top-up tests")
}

type topUpSQLConn struct{ script *topUpSQL }

func (*topUpSQLConn) Prepare(string) (driver.Stmt, error) {
	return nil, errors.New("unexpected prepared statement")
}
func (*topUpSQLConn) Close() error { return nil }
func (c *topUpSQLConn) Begin() (driver.Tx, error) {
	step := c.script.take("BEGIN", "", nil)
	return c, step.err
}
func (c *topUpSQLConn) Commit() error   { return c.script.take("COMMIT", "", nil).err }
func (c *topUpSQLConn) Rollback() error { return c.script.take("ROLLBACK", "", nil).err }
func (c *topUpSQLConn) ExecContext(_ context.Context, query string, args []driver.NamedValue) (driver.Result, error) {
	step := c.script.take("EXEC", query, args)
	return driver.RowsAffected(step.affected), step.err
}
func (c *topUpSQLConn) QueryContext(_ context.Context, query string, args []driver.NamedValue) (driver.Rows, error) {
	step := c.script.take("QUERY", query, args)
	if step.err != nil {
		return nil, step.err
	}
	return &topUpSQLRows{columns: step.columns, values: step.values}, nil
}

type topUpSQLRows struct {
	columns []string
	values  [][]driver.Value
}

func (r *topUpSQLRows) Columns() []string { return r.columns }
func (*topUpSQLRows) Close() error        { return nil }
func (r *topUpSQLRows) Next(dest []driver.Value) error {
	if len(r.values) == 0 {
		return io.EOF
	}
	copy(dest, r.values[0])
	r.values = r.values[1:]
	return nil
}

var topUpSQLTime = time.Date(2026, time.January, 2, 3, 4, 5, 0, time.UTC)

func topUpTestDB(t *testing.T, steps ...topUpSQLStep) *gorm.DB {
	t.Helper()
	script := &topUpSQL{t: t, steps: steps}
	pool := sql.OpenDB(script)
	t.Cleanup(func() {
		if err := pool.Close(); err != nil {
			t.Error(err)
		}
		if len(script.steps) != 0 {
			t.Errorf("%d unconsumed SQL steps; next: %s %s", len(script.steps), script.steps[0].kind, script.steps[0].sql)
		}
	})
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: pool}), &gorm.Config{
		DisableAutomaticPing: true,
		Logger:               logger.Default.LogMode(logger.Silent),
		NowFunc:              func() time.Time { return topUpSQLTime },
	})
	if err != nil {
		t.Fatal(err)
	}
	return db
}

func topUpSelectStep(status, order string, coins int64) topUpSQLStep {
	return topUpSQLStep{
		kind:    "QUERY",
		sql:     `SELECT * FROM "trx_top_ups" WHERE id = $1 ORDER BY "trx_top_ups"."id" LIMIT $2 FOR UPDATE`,
		args:    []any{int64(17), int64(1)},
		columns: []string{"id", "user_id", "coins_requested", "amount_idr", "midtrans_order_id", "status", "payment_url"},
		values:  [][]driver.Value{{int64(17), int64(42), coins, float64(15000), order, status, "proofs/receipt.webp"}},
	}
}

func topUpProofStorage(t *testing.T, missing bool) *r2.Client {
	status := http.StatusOK
	if missing {
		status = http.StatusNotFound
	}
	return topUpProofStorageReply(t, status, "image/webp", "100")
}

func topUpProofStorageReply(t *testing.T, status int, contentType, size string) *r2.Client {
	t.Helper()
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		if req.Method != http.MethodHead || req.URL.Path != "/test/proofs/receipt.webp" {
			t.Errorf("unexpected object verification request: %s %s", req.Method, req.URL.Path)
			w.WriteHeader(http.StatusBadRequest)
			return
		}
		w.Header().Set("Content-Type", contentType)
		w.Header().Set("Content-Length", size)
		w.WriteHeader(status)
	}))
	t.Cleanup(server.Close)
	client, err := r2.New(r2.Config{Endpoint: server.URL, AccessKey: "local-test", SecretKey: "local-test", Bucket: "test", PublicURL: "https://cdn.example.test"})
	if err != nil {
		t.Fatal(err)
	}
	return client
}

func topUpDecisionStep(approved bool) topUpSQLStep {
	if !approved {
		return topUpSQLStep{kind: "EXEC", affected: 1,
			sql:  `UPDATE "trx_top_ups" SET "status"=$1,"updated_at"=$2 WHERE id = $3 AND status = 'pending'`,
			args: []any{"failed", topUpSQLTime, int64(17)}}
	}
	return topUpSQLStep{kind: "EXEC", affected: 1,
		sql:  `UPDATE "trx_top_ups" SET "midtrans_transaction_id"=$1,"paid_at"=NOW(),"status"=$2,"updated_at"=$3 WHERE id = $4 AND status = 'pending'`,
		args: []any{regexp.MustCompile(`^QRIS-ADM-9-[0-9]+$`), "success", topUpSQLTime, int64(17)}}
}

func topUpCoinStep() topUpSQLStep {
	return topUpSQLStep{kind: "EXEC", affected: 1,
		sql:  `UPDATE "usr_users" SET "coins"=coins + $1 WHERE id = $2`,
		args: []any{int64(150), int64(42)}}
}

func topUpLedgerStep(order string, coins int64, description string) topUpSQLStep {
	return topUpSQLStep{kind: "QUERY",
		sql:     `INSERT INTO "trx_transactions" ("user_id","type","coins","amount_idr","reference_id","description","created_at") VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING "id"`,
		args:    []any{int64(42), "topup", coins, float64(15000), order, description, topUpSQLTime},
		columns: []string{"id"}, values: [][]driver.Value{{int64(81)}}}
}

func runTopUpDecision(t *testing.T, db *gorm.DB, approved bool, wantCode int, wantStatus string) {
	runTopUpDecisionWithStorage(t, db, approved, wantCode, wantStatus, topUpProofStorage(t, false))
}

func runTopUpDecisionWithStorage(t *testing.T, db *gorm.DB, approved bool, wantCode int, wantStatus string, storage *r2.Client) {
	t.Helper()
	gin.SetMode(gin.TestMode)
	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Params = gin.Params{{Key: "id", Value: "17"}}
	c.Set("user_id", uint(9))
	c.Request = httptest.NewRequest(http.MethodPost, "/admin/topups/17/process", strings.NewReader(fmt.Sprintf(`{"approved":%t}`, approved)))
	c.Request.Header.Set("Content-Type", "application/json")
	// A nil notification service prevents asynchronous external side effects.
	NewCoinController(db, nil).WithStorage(storage).ProcessTopUp(c)
	if w.Code != wantCode {
		t.Fatalf("HTTP %d, want %d: %s", w.Code, wantCode, w.Body.String())
	}
	var response struct {
		Success bool `json:"success"`
		Data    struct {
			TopUpID uint64 `json:"topup_id"`
			Status  string `json:"status"`
		} `json:"data"`
	}
	if err := json.Unmarshal(w.Body.Bytes(), &response); err != nil {
		t.Fatal(err)
	}
	if response.Success != (wantCode == http.StatusOK) || response.Data.Status != wantStatus {
		t.Fatalf("unexpected response: %s", w.Body.String())
	}
	if wantCode == http.StatusOK && response.Data.TopUpID != 17 {
		t.Fatalf("wrong top-up ID: %s", w.Body.String())
	}
}

func TestProcessTopUpRequiresUploadedProofBeforeCoinOrProMutation(t *testing.T) {
	for _, order := range []string{"COIN-17", "PRO-17"} {
		for _, proof := range []any{nil, "", "https://checkout.example.test/order/17", "https://untrusted.example.test/proofs/receipt.webp", "r2://proofs/../receipt.webp"} {
			t.Run(fmt.Sprintf("%s/%v", order, proof), func(t *testing.T) {
				selected := topUpSelectStep("pending", order, 150)
				selected.values[0][6] = proof
				db := topUpTestDB(t, topUpSQLStep{kind: "BEGIN"}, selected, topUpSQLStep{kind: "ROLLBACK"})
				// Any success transition, coin/Pro mutation, or ledger insert is
				// unexpected SQL and fails this test before returning success.
				runTopUpDecision(t, db, true, http.StatusUnprocessableEntity, "")
			})
		}
	}
}

func TestProcessTopUpRejectionDoesNotRequireProof(t *testing.T) {
	selected := topUpSelectStep("pending", "COIN-17", 150)
	selected.values[0][6] = nil
	db := topUpTestDB(t, topUpSQLStep{kind: "BEGIN"}, selected, topUpDecisionStep(false), topUpSQLStep{kind: "COMMIT"})
	runTopUpDecision(t, db, false, http.StatusOK, "failed")
}

func TestProcessTopUpAcceptsTrustedUploadedProofNamespace(t *testing.T) {
	for _, proof := range []string{"proofs/receipt.webp", "r2://proofs/receipt.webp", "https://cdn.example.test/proofs/receipt.webp"} {
		t.Run(proof, func(t *testing.T) {
			selected := topUpSelectStep("pending", "COIN-17", 150)
			selected.values[0][6] = proof
			db := topUpTestDB(t, topUpSQLStep{kind: "BEGIN"}, selected, topUpDecisionStep(true), topUpCoinStep(), topUpLedgerStep("COIN-17", 150, "Top-up QRIS disetujui admin (#COIN-17)"), topUpSQLStep{kind: "COMMIT"})
			runTopUpDecision(t, db, true, http.StatusOK, "success")
		})
	}
}

func TestProcessTopUpRequiresExistingImageProof(t *testing.T) {
	for _, tc := range []struct {
		name              string
		status            int
		contentType, size string
		want              int
	}{
		{"missing object", http.StatusNotFound, "image/webp", "0", http.StatusUnprocessableEntity},
		{"empty image", http.StatusOK, "image/webp", "0", http.StatusUnprocessableEntity},
		{"not an image", http.StatusOK, "text/html", "100", http.StatusUnprocessableEntity},
		{"storage unavailable", http.StatusForbidden, "text/plain", "0", http.StatusServiceUnavailable},
	} {
		t.Run(tc.name, func(t *testing.T) {
			db := topUpTestDB(t, topUpSQLStep{kind: "BEGIN"}, topUpSelectStep("pending", "PRO-17", 30), topUpSQLStep{kind: "ROLLBACK"})
			runTopUpDecisionWithStorage(t, db, true, tc.want, "", topUpProofStorageReply(t, tc.status, tc.contentType, tc.size))
		})
	}
}

func TestProcessTopUpCoinApprovalAndDuplicate(t *testing.T) {
	// The scripted second UPDATE affects zero rows. Any second balance update
	// or ledger insert is unexpected SQL and fails, even if HTTP remains 409.
	db := topUpTestDB(t,
		topUpSQLStep{kind: "BEGIN"}, topUpSelectStep("pending", "COIN-17", 150), topUpDecisionStep(true),
		topUpCoinStep(), topUpLedgerStep("COIN-17", 150, "Top-up QRIS disetujui admin (#COIN-17)"), topUpSQLStep{kind: "COMMIT"},
		topUpSQLStep{kind: "BEGIN"}, topUpSelectStep("success", "COIN-17", 150), topUpSQLStep{kind: "ROLLBACK"})
	runTopUpDecision(t, db, true, http.StatusOK, "success")
	runTopUpDecision(t, db, true, http.StatusConflict, "")
}

func TestProcessTopUpExplicitRejection(t *testing.T) {
	db := topUpTestDB(t, topUpSQLStep{kind: "BEGIN"}, topUpSelectStep("pending", "COIN-17", 150),
		topUpDecisionStep(false), topUpSQLStep{kind: "COMMIT"})
	runTopUpDecision(t, db, false, http.StatusOK, "failed")
}

func TestProcessTopUpPendingTransitionConflict(t *testing.T) {
	for _, approved := range []bool{true, false} {
		t.Run(fmt.Sprintf("approved=%t", approved), func(t *testing.T) {
			decision := topUpDecisionStep(approved)
			decision.affected = 0
			// Models a stale pending SELECT followed by a lost transition, not
			// actual concurrent PostgreSQL sessions or locking behavior.
			db := topUpTestDB(t, topUpSQLStep{kind: "BEGIN"}, topUpSelectStep("pending", "COIN-17", 150),
				decision, topUpSQLStep{kind: "ROLLBACK"})
			runTopUpDecision(t, db, approved, http.StatusConflict, "")
		})
	}
}

func TestProcessTopUpFailureRollsBack(t *testing.T) {
	for _, stage := range []string{"approval_update", "coin_update", "ledger_insert", "rejection_update"} {
		t.Run(stage, func(t *testing.T) {
			approved := stage != "rejection_update"
			steps := []topUpSQLStep{{kind: "BEGIN"}, topUpSelectStep("pending", "COIN-17", 150), topUpDecisionStep(approved)}
			if stage == "coin_update" || stage == "ledger_insert" {
				steps = append(steps, topUpCoinStep())
			}
			if stage == "ledger_insert" {
				steps = append(steps, topUpLedgerStep("COIN-17", 150, "Top-up QRIS disetujui admin (#COIN-17)"))
			}
			steps[len(steps)-1].err = errors.New("injected " + stage + " failure")
			steps = append(steps, topUpSQLStep{kind: "ROLLBACK"})
			runTopUpDecision(t, topUpTestDB(t, steps...), approved, http.StatusInternalServerError, "")
		})
	}
}

func TestProcessTopUpProApproval(t *testing.T) {
	for _, requested := range []int64{90, 0} {
		t.Run(fmt.Sprintf("requested_days=%d", requested), func(t *testing.T) {
			days := requested
			if days == 0 {
				days = 30
			}
			proUpdate := topUpSQLStep{kind: "EXEC", affected: 1,
				sql:  `UPDATE usr_users SET author_pro_until = CASE WHEN author_pro_until IS NOT NULL AND author_pro_until > NOW() THEN author_pro_until + ($1 * INTERVAL '1 day') ELSE NOW() + ($2 * INTERVAL '1 day') END WHERE id = $3`,
				args: []any{days, days, int64(42)}}
			db := topUpTestDB(t, topUpSQLStep{kind: "BEGIN"}, topUpSelectStep("pending", "PRO-17", requested),
				topUpDecisionStep(true), proUpdate,
				topUpLedgerStep("PRO-17", 0, fmt.Sprintf("Langganan Author Pro (%d hari) disetujui admin (#PRO-17)", days)),
				topUpSQLStep{kind: "COMMIT"})
			runTopUpDecision(t, db, true, http.StatusOK, "success")
		})
	}
}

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
