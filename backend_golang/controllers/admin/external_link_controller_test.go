package admin

import (
	"context"
	"database/sql"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/services"
	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type adminExternalCheck struct {
	err    error
	called bool
}

func (s *adminExternalCheck) Check(context.Context, string) (*services.ExternalLinkResult, error) {
	s.called = true
	if s.err != nil {
		return nil, s.err
	}
	return &services.ExternalLinkResult{NormalizedURL: "https://story.pages.dev/part", Domain: "story.pages.dev", Embeddable: true}, nil
}

type externalAdminPool struct{ failingConnPool }

func (p externalAdminPool) BeginTx(context.Context, *sql.TxOptions) (gorm.ConnPool, error) {
	return p, nil
}
func (externalAdminPool) Commit() error   { return nil }
func (externalAdminPool) Rollback() error { return nil }

func TestExternalAdminReviewRequiresDecisionAndRevision(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, body := range []string{`{}`, `{"approved":true}`, `{"expected_external_revision":3}`, `{"approved":null,"expected_external_revision":3}`} {
		w := httptest.NewRecorder()
		c, _ := gin.CreateTestContext(w)
		c.Params = gin.Params{{Key: "id", Value: "11"}}
		c.Request = httptest.NewRequest("POST", "/admin/episodes/11/external-link/review", strings.NewReader(body))
		c.Request.Header.Set("Content-Type", "application/json")
		NewExternalLinkController(nil, &adminExternalCheck{}).Review(c)
		if w.Code != 422 {
			t.Fatalf("invalid review body got %d: %s", w.Code, w.Body.String())
		}
	}
}

func TestExternalAdminReviewRejectsStaleSourcesAndDuplicates(t *testing.T) {
	for _, tc := range []struct {
		name             string
		stale, duplicate bool
		ack              bool
		probeErr         error
		want             int
	}{
		{"approve", false, false, false, nil, 200},
		{"URL changes during probe", true, false, false, nil, 409},
		{"duplicate needs manual acknowledgement", false, true, false, nil, 409},
		{"duplicate ownership manually reviewed", false, true, true, nil, 200},
		{"blocked probe", false, false, false, errorhandler.NewValidation("Tautan tidak diizinkan."), 422},
	} {
		t.Run(tc.name, func(t *testing.T) {
			db, _ := newDryRunDB(t)
			pool := externalAdminPool{}
			db.Config.ConnPool = pool
			db.Statement.ConnPool = pool
			calls, updates := 0, 0
			source := "https://story.pages.dev/part"
			checker := &adminExternalCheck{err: tc.probeErr}
			if err := db.Callback().Query().After("gorm:query").Register("test:external_review", func(tx *gorm.DB) {
				switch dest := tx.Statement.Dest.(type) {
				case *models.Episode:
					calls++
					*dest = models.Episode{ID: 11, SeriesID: 1, Status: "published", ModernSourceType: "external_link", ExternalURL: &source, ExternalURLNormalized: &source, ExternalRevision: 3, ExternalReviewStatus: "pending_review"}
					if calls > 1 {
						if !strings.Contains(tx.Statement.SQL.String(), "FOR UPDATE") {
							t.Error("review must lock source snapshot")
						}
						if tc.stale {
							dest.ExternalRevision = 4
						}
					}
					tx.RowsAffected = 1
				case *models.Series:
					*dest = models.Series{ID: 1, AuthorID: 42, AuType: "modern"}
					tx.RowsAffected = 1
				case *int64:
					if tc.duplicate {
						*dest = 1
					}
					tx.RowsAffected = 1
				}
			}); err != nil {
				t.Fatal(err)
			}
			if err := db.Callback().Update().After("gorm:update").Register("test:external_decision", func(tx *gorm.DB) {
				updates++
				if !strings.Contains(tx.Statement.SQL.String(), "external_revision") || !strings.Contains(tx.Statement.SQL.String(), "external_url_normalized") {
					t.Error("review update lost URL/version CAS")
				}
				tx.RowsAffected = 1
			}); err != nil {
				t.Fatal(err)
			}
			w := httptest.NewRecorder()
			c, _ := gin.CreateTestContext(w)
			c.Params = gin.Params{{Key: "id", Value: "11"}}
			body := `{"approved":true,"expected_external_revision":3}`
			if tc.ack {
				body = `{"approved":true,"expected_external_revision":3,"duplicate_acknowledged":true}`
			}
			c.Request = httptest.NewRequest("POST", "/admin/episodes/11/external-link/review", strings.NewReader(body))
			c.Request.Header.Set("Content-Type", "application/json")
			NewExternalLinkController(db, checker).Review(c)
			if w.Code != tc.want {
				t.Fatalf("got %d want %d: %s", w.Code, tc.want, w.Body.String())
			}
			if (updates > 0) != (tc.want == 200) {
				t.Fatalf("unsafe decision write count=%d", updates)
			}
		})
	}
}

func TestExternalAdminRejectDoesNotRequireNetworkProbe(t *testing.T) {
	db, _ := newDryRunDB(t)
	pool := externalAdminPool{}
	db.Config.ConnPool = pool
	db.Statement.ConnPool = pool
	source := "https://story.pages.dev/part"
	checker := &adminExternalCheck{err: errors.New("must not be called")}
	db.Callback().Query().After("gorm:query").Register("test:reject_source", func(tx *gorm.DB) {
		if dest, ok := tx.Statement.Dest.(*models.Episode); ok {
			*dest = models.Episode{ID: 11, SeriesID: 1, ModernSourceType: "external_link", ExternalURL: &source, ExternalURLNormalized: &source, ExternalRevision: 3}
			tx.RowsAffected = 1
		}
	})
	db.Callback().Update().After("gorm:update").Register("test:reject_update", func(tx *gorm.DB) { tx.RowsAffected = 1 })
	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Params = gin.Params{{Key: "id", Value: "11"}}
	c.Request = httptest.NewRequest(http.MethodPost, "/admin/episodes/11/external-link/review", strings.NewReader(`{"approved":false,"reason":"Sumber belum dapat diverifikasi.","expected_external_revision":3}`))
	c.Request.Header.Set("Content-Type", "application/json")
	NewExternalLinkController(db, checker).Review(c)
	if w.Code != 200 || checker.called {
		t.Fatalf("reject must remain available without external fetch: status=%d called=%v body=%s", w.Code, checker.called, w.Body.String())
	}
}
