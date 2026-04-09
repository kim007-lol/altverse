package reader

import (
	"bytes"
	"context"
	"database/sql"
	"database/sql/driver"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

type colStubDriver struct {
	queryFn func(query string, args []driver.NamedValue) (driver.Rows, error)
	execFn  func(query string, args []driver.NamedValue) (driver.Result, error)
}

func (d *colStubDriver) Open(name string) (driver.Conn, error) {
	return &colStubConn{d: d}, nil
}

type colStubConn struct{ d *colStubDriver }

func (c *colStubConn) Prepare(query string) (driver.Stmt, error) { return nil, driver.ErrSkip }
func (c *colStubConn) Close() error                              { return nil }
func (c *colStubConn) Begin() (driver.Tx, error)                 { return &colStubTx{}, nil }
func (c *colStubConn) ExecContext(_ context.Context, query string, args []driver.NamedValue) (driver.Result, error) {
	if c.d.execFn != nil {
		return c.d.execFn(query, args)
	}
	return driver.RowsAffected(1), nil
}
func (c *colStubConn) QueryContext(_ context.Context, query string, args []driver.NamedValue) (driver.Rows, error) {
	if c.d.queryFn != nil {
		return c.d.queryFn(query, args)
	}
	return &colStubRows{}, nil
}

type colStubTx struct{}

func (t *colStubTx) Commit() error   { return nil }
func (t *colStubTx) Rollback() error { return nil }

type colStubRows struct {
	cols []string
	data [][]driver.Value
	idx  int
}

func (r *colStubRows) Columns() []string { return r.cols }
func (r *colStubRows) Close() error      { return nil }
func (r *colStubRows) Next(dest []driver.Value) error {
	if r.idx >= len(r.data) {
		return io.EOF
	}
	copy(dest, r.data[r.idx])
	r.idx++
	return nil
}

var colStubSeq = 0

func openCollectionStubDB(t *testing.T, drv *colStubDriver) *gorm.DB {
	t.Helper()
	colStubSeq++
	name := "col_stub_" + string(rune('a'+colStubSeq))
	sql.Register(name, drv)
	sqlDB, err := sql.Open(name, "")
	if err != nil {
		t.Fatalf("sql.Open: %v", err)
	}
	t.Cleanup(func() { _ = sqlDB.Close() })
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: sqlDB}), &gorm.Config{
		SkipDefaultTransaction: true,
	})
	if err != nil {
		t.Fatalf("gorm.Open: %v", err)
	}
	return db
}

func TestCollectionUpdateAndListMembership(t *testing.T) {
	gin.SetMode(gin.TestMode)

	updatedName := ""
	drv := &colStubDriver{
		queryFn: func(query string, args []driver.NamedValue) (driver.Rows, error) {
			q := strings.ToLower(query)
			if strings.Contains(q, "from soc_collections c") {
				return &colStubRows{
					cols: []string{"id", "name", "description", "series_count", "cover_url"},
					data: [][]driver.Value{
						{int64(7), "Late Night AUs", nil, int64(2), "covers/metro.webp"},
						{int64(8), "Empty Folder", nil, int64(0), nil},
					},
				}, nil
			}
			if strings.Contains(q, "select count(*)") && strings.Contains(q, "soc_collections") {
				// Collection 7 is owned by user 1; collection 99 is not.
				if len(args) > 0 && args[0].Value == int64(99) {
					return &colStubRows{cols: []string{"count"}, data: [][]driver.Value{{int64(0)}}}, nil
				}
				return &colStubRows{cols: []string{"count"}, data: [][]driver.Value{{int64(1)}}}, nil
			}
			if strings.Contains(q, "from \"soc_collection_series\"") || strings.Contains(q, "from soc_collection_series") {
				if strings.Contains(q, "s.slug") {
					return &colStubRows{
						cols: []string{"id", "slug", "title", "cover_url", "au_type"},
						data: [][]driver.Value{
							{int64(10), "midnight-metro", "Midnight Metro", "covers/metro.webp", "modern"},
						},
					}, nil
				}
				return &colStubRows{
					cols: []string{"collection_id"},
					data: [][]driver.Value{{int64(7)}},
				}, nil
			}
			if strings.Contains(q, "from \"soc_collections\"") {
				return &colStubRows{
					cols: []string{"id", "user_id", "name", "description"},
					data: [][]driver.Value{{int64(7), int64(1), "Late Night AUs", nil}},
				}, nil
			}
			return &colStubRows{}, nil
		},
		execFn: func(query string, args []driver.NamedValue) (driver.Result, error) {
			if strings.Contains(strings.ToLower(query), "update") {
				for _, a := range args {
					if s, ok := a.Value.(string); ok {
						updatedName = s
						break
					}
				}
			}
			return driver.RowsAffected(1), nil
		},
	}

	db := openCollectionStubDB(t, drv)
	ctrl := NewCollectionController(db)

	r := gin.New()
	r.Use(func(c *gin.Context) {
		c.Set("user_id", uint(1))
		c.Next()
	})
	r.GET("/reader/collections", ctrl.List)
	r.GET("/reader/collections/:id", ctrl.Detail)
	r.PUT("/reader/collections/:id", ctrl.Update)

	// 1. Forbidden when user does not own folder 99
	rec := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPut, "/reader/collections/99", bytes.NewBufferString(`{"name":"Hijack"}`))
	req.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(rec, req)
	if rec.Code != http.StatusForbidden {
		t.Fatalf("expected 403 for non-owner, got %d body=%s", rec.Code, rec.Body.String())
	}

	// 2. Rename owned folder 7 succeeds
	rec = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPut, "/reader/collections/7", bytes.NewBufferString(`{"name":"Late Night AUs"}`))
	req.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 on rename, got %d body=%s", rec.Code, rec.Body.String())
	}
	if updatedName != "Late Night AUs" {
		t.Fatalf("expected updated name 'Late Night AUs', got %q", updatedName)
	}

	// 3. List with ?series_id=10 populates contains_series and cover_url
	rec = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodGet, "/reader/collections?series_id=10", nil)
	r.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 on list, got %d body=%s", rec.Code, rec.Body.String())
	}
	var listResp struct {
		Data struct {
			Data []struct {
				ID             uint64  `json:"id"`
				Name           string  `json:"name"`
				CoverURL       *string `json:"cover_url"`
				ContainsSeries bool    `json:"contains_series"`
			} `json:"data"`
		} `json:"data"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &listResp); err != nil {
		t.Fatalf("decode list: %v", err)
	}
	if len(listResp.Data.Data) != 2 {
		t.Fatalf("expected 2 rows, got %d", len(listResp.Data.Data))
	}
	if !listResp.Data.Data[0].ContainsSeries || listResp.Data.Data[0].CoverURL == nil || *listResp.Data.Data[0].CoverURL != "covers/metro.webp" {
		t.Fatalf("unexpected row 0: %+v", listResp.Data.Data[0])
	}
	if listResp.Data.Data[1].ContainsSeries {
		t.Fatalf("expected row 1 contains_series=false")
	}

	// 4. Detail includes slug and au_type
	rec = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodGet, "/reader/collections/7", nil)
	r.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 on detail, got %d body=%s", rec.Code, rec.Body.String())
	}
	var detailResp struct {
		Data struct {
			Series []struct {
				ID     uint64  `json:"id"`
				Slug   *string `json:"slug"`
				AuType string  `json:"au_type"`
			} `json:"series"`
		} `json:"data"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &detailResp); err != nil {
		t.Fatalf("decode detail: %v", err)
	}
	if len(detailResp.Data.Series) != 1 || detailResp.Data.Series[0].Slug == nil || *detailResp.Data.Series[0].Slug != "midnight-metro" || detailResp.Data.Series[0].AuType != "modern" {
		t.Fatalf("unexpected detail series: %+v", detailResp.Data.Series)
	}
}
