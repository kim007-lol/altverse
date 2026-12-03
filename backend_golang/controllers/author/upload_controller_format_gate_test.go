package author

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

// This narrow SQL driver lets the handler tests exercise the generated owner
// and AU-format predicates without requiring a live database or a new test
// dependency.
type classicGateConnector struct {
	ownerCount   int64
	classicCount int64
	queries      []string
	queryErr     error
}

func (c *classicGateConnector) Connect(context.Context) (driver.Conn, error) {
	return &classicGateConn{connector: c}, nil
}
func (*classicGateConnector) Driver() driver.Driver { return classicGateDriver{} }

type classicGateDriver struct{}

func (classicGateDriver) Open(string) (driver.Conn, error) {
	return nil, fmt.Errorf("unexpected Open; tests use Connector")
}

type classicGateConn struct{ connector *classicGateConnector }

func (*classicGateConn) Prepare(string) (driver.Stmt, error) {
	return nil, fmt.Errorf("unexpected Prepare")
}
func (*classicGateConn) Close() error              { return nil }
func (*classicGateConn) Begin() (driver.Tx, error) { return nil, fmt.Errorf("unexpected transaction") }
func (c *classicGateConn) QueryContext(_ context.Context, query string, _ []driver.NamedValue) (driver.Rows, error) {
	s := c.connector
	s.queries = append(s.queries, query)
	lower := strings.ToLower(query)
	switch {
	case strings.Contains(lower, "count(*)") && strings.Contains(lower, "from cnt_episodes e"):
		if !strings.Contains(lower, "join cnt_series s") || !strings.Contains(lower, "s.author_id") {
			s.queryErr = fmt.Errorf("episode ownership query omitted the series owner join: %s", query)
			return nil, s.queryErr
		}
		count := s.ownerCount
		if strings.Contains(lower, "s.au_type = 'classic'") {
			count = s.classicCount
		}
		return &classicGateRows{columns: []string{"count"}, values: [][]driver.Value{{count}}}, nil
	case strings.Contains(lower, "count(*)") && strings.Contains(lower, "from cnt_pages p"):
		if !strings.Contains(lower, "s.author_id") || !strings.Contains(lower, "s.au_type = 'classic'") {
			s.queryErr = fmt.Errorf("page deletion ownership query omitted author or Classic predicate: %s", query)
			return nil, s.queryErr
		}
		return &classicGateRows{columns: []string{"count"}, values: [][]driver.Value{{s.classicCount}}}, nil
	case strings.Contains(lower, "cnt_pages") && strings.Contains(lower, "image_path"):
		return &classicGateRows{columns: []string{"id", "image_path", "page_order"}}, nil
	default:
		s.queryErr = fmt.Errorf("unexpected SQL in format-gate test: %s", query)
		return nil, s.queryErr
	}
}

type classicGateRows struct {
	columns []string
	values  [][]driver.Value
}

func (r *classicGateRows) Columns() []string { return r.columns }
func (*classicGateRows) Close() error        { return nil }
func (r *classicGateRows) Next(dest []driver.Value) error {
	if len(r.values) == 0 {
		return io.EOF
	}
	copy(dest, r.values[0])
	r.values = r.values[1:]
	return nil
}

func classicGateTestDB(t *testing.T, ownerCount, classicCount int64) (*gorm.DB, *classicGateConnector) {
	t.Helper()
	connector := &classicGateConnector{ownerCount: ownerCount, classicCount: classicCount}
	pool := sql.OpenDB(connector)
	pool.SetMaxOpenConns(1)
	t.Cleanup(func() { _ = pool.Close() })
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: pool}), &gorm.Config{
		DisableAutomaticPing: true,
		Logger:               logger.Default.LogMode(logger.Silent),
	})
	if err != nil {
		t.Fatal(err)
	}
	return db, connector
}

func classicGateRequest(t *testing.T, h *UploadController, method, path, body string) *httptest.ResponseRecorder {
	t.Helper()
	gin.SetMode(gin.TestMode)
	recorder := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(recorder)
	c.Request = httptest.NewRequest(method, path, strings.NewReader(body))
	c.Set("user_id", uint(42))
	c.Params = gin.Params{{Key: "id", Value: "11"}}
	switch method {
	case http.MethodGet:
		h.ListPages(c)
	case http.MethodPost:
		h.CreatePage(c)
	case http.MethodPatch:
		h.ReorderPages(c)
	case http.MethodDelete:
		h.DeletePage(c)
	default:
		t.Fatalf("unsupported test method %s", method)
	}
	return recorder
}

func TestClassicPageEndpointsRequireOwnedClassicSeries(t *testing.T) {
	t.Run("owned Classic episode can list pages", func(t *testing.T) {
		db, script := classicGateTestDB(t, 1, 1)
		h := NewUploadController(nil, db)
		response := classicGateRequest(t, h, http.MethodGet, "/author/episodes/11/pages", "")
		if response.Code != http.StatusOK {
			t.Fatalf("status = %d, want %d: %s", response.Code, http.StatusOK, response.Body.String())
		}
		if script.queryErr != nil {
			t.Fatal(script.queryErr)
		}
		if len(script.queries) != 3 {
			t.Fatalf("queries = %d, want ownership, format, and page lookup", len(script.queries))
		}
	})

	t.Run("Modern episodes cannot use visual-page endpoints", func(t *testing.T) {
		cases := []struct {
			name, method, path, body string
			wantStatus               int
		}{
			{"list", http.MethodGet, "/author/episodes/11/pages", "", http.StatusUnprocessableEntity},
			{"create", http.MethodPost, "/author/episodes/11/pages", `{"image_path":"episodes/11/p1.webp"}`, http.StatusUnprocessableEntity},
			{"reorder", http.MethodPatch, "/author/episodes/11/reorder", `{"pages":[]}`, http.StatusUnprocessableEntity},
			{"delete", http.MethodDelete, "/author/pages/99", "", http.StatusForbidden},
		}
		for _, tc := range cases {
			t.Run(tc.name, func(t *testing.T) {
				db, script := classicGateTestDB(t, 1, 0)
				h := NewUploadController(nil, db)
				response := classicGateRequest(t, h, tc.method, tc.path, tc.body)
				if response.Code != tc.wantStatus {
					t.Fatalf("status = %d, want %d: %s", response.Code, tc.wantStatus, response.Body.String())
				}
				if script.queryErr != nil {
					t.Fatal(script.queryErr)
				}
				if tc.method != http.MethodDelete && !strings.Contains(response.Body.String(), "AU Classic") {
					t.Fatalf("response should explain the Classic-only page editor: %s", response.Body.String())
				}
				if tc.method == http.MethodDelete && !strings.Contains(strings.ToLower(script.queries[0]), "s.au_type = 'classic'") {
					t.Fatalf("delete query did not constrain the series format: %v", script.queries)
				}
				if len(script.queries) > 2 {
					t.Fatalf("request continued past the format gate: %v", script.queries)
				}
			})
		}
	})

	t.Run("episode belonging to another author is forbidden", func(t *testing.T) {
		db, script := classicGateTestDB(t, 0, 0)
		h := NewUploadController(nil, db)
		response := classicGateRequest(t, h, http.MethodGet, "/author/episodes/11/pages", "")
		if response.Code != http.StatusForbidden {
			t.Fatalf("status = %d, want %d: %s", response.Code, http.StatusForbidden, response.Body.String())
		}
		if script.queryErr != nil {
			t.Fatal(script.queryErr)
		}
		if len(script.queries) != 1 {
			t.Fatalf("queries = %d, want only the author ownership check", len(script.queries))
		}
	})
}
