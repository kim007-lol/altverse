package author

import (
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"aureader/backend/pkg/platformsettings"
	"github.com/gin-gonic/gin"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

func TestFreeAuthorReceivesActionableAnalyticsProGate(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, tc := range []struct {
		name    string
		path    string
		handler func(*DashboardController, *gin.Context)
	}{
		{"long trend", "/author/analytics/trend?range=30d", (*DashboardController).AnalyticsTrend},
		{"CSV export", "/author/analytics/export?range=7d", (*DashboardController).ExportAnalytics},
	} {
		t.Run(tc.name, func(t *testing.T) {
			rec := httptest.NewRecorder()
			c, _ := gin.CreateTestContext(rec)
			c.Set("user_id", uint(7))
			c.Request = httptest.NewRequest(http.MethodGet, tc.path, nil)
			tc.handler(NewDashboardController(nil, nil), c)
			if rec.Code != http.StatusForbidden {
				t.Fatalf("status = %d body %s; want 403", rec.Code, rec.Body.String())
			}
			var payload struct {
				Message string `json:"message"`
			}
			if err := json.Unmarshal(rec.Body.Bytes(), &payload); err != nil {
				t.Fatal(err)
			}
			if !strings.Contains(payload.Message, "Author Pro") {
				t.Fatalf("missing clear Author Pro reason: %s", rec.Body.String())
			}
		})
	}
}

func TestSubscribeAuthorProDoesNotOfferPaymentWithoutPersistedOrder(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db, err := gorm.Open(postgres.New(postgres.Config{DSN: "host=127.0.0.1 port=1 user=test dbname=test sslmode=disable"}), &gorm.Config{DisableAutomaticPing: true, SkipDefaultTransaction: true})
	if err != nil {
		t.Fatal(err)
	}
	// Inject before SQL execution. No database request can reach the connection.
	if err := db.Callback().Create().Before("gorm:create").Register("test:reject_create", func(tx *gorm.DB) { tx.AddError(errors.New("injected insert failure")) }); err != nil {
		t.Fatal(err)
	}
	sqlDB, err := db.DB()
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { sqlDB.Close() })
	pkgs := platformsettings.Current().AuthorProPackages
	if len(pkgs) == 0 {
		t.Fatal("expected Author Pro packages")
	}
	for _, tc := range []struct {
		name string
		db   *gorm.DB
	}{{"unavailable", nil}, {"insert failure", db}} {
		t.Run(tc.name, func(t *testing.T) {
			rec := httptest.NewRecorder()
			c, _ := gin.CreateTestContext(rec)
			c.Set("user_id", uint(7))
			body := fmt.Sprintf(`{"package_id":%q}`, pkgs[0].ID)
			c.Request = httptest.NewRequest(http.MethodPost, "/author/pro/subscribe", strings.NewReader(body))
			c.Request.Header.Set("Content-Type", "application/json")
			NewDashboardController(tc.db, nil).SubscribeAuthorPro(c)
			if rec.Code < 500 {
				t.Fatalf("order failure must not be advertised as created: %d %s", rec.Code, rec.Body.String())
			}
			if strings.Contains(rec.Body.String(), `"order_id"`) {
				t.Fatal("failed order exposed payable reference")
			}
		})
	}
}

func TestSubscribeAuthorProRejectsClientSuppliedProof(t *testing.T) {
	gin.SetMode(gin.TestMode)
	pkgs := platformsettings.Current().AuthorProPackages
	if len(pkgs) == 0 {
		t.Fatal("expected Author Pro packages")
	}
	for _, proof := range []string{"https://untrusted.example.test/proof.png", "r2://proofs/another-order.webp", "proofs/another-order.webp"} {
		t.Run(proof, func(t *testing.T) {
			rec := httptest.NewRecorder()
			c, _ := gin.CreateTestContext(rec)
			c.Set("user_id", uint(7))
			body := fmt.Sprintf(`{"package_id":%q,"proof_url":%q}`, pkgs[0].ID, proof)
			c.Request = httptest.NewRequest(http.MethodPost, "/author/pro/subscribe", strings.NewReader(body))
			c.Request.Header.Set("Content-Type", "application/json")
			// A nil DB is deliberate: validation must reject the untrusted proof
			// before attempting an order write, not rely on storage failure.
			NewDashboardController(nil, nil).SubscribeAuthorPro(c)
			if rec.Code != http.StatusUnprocessableEntity {
				t.Fatalf("status=%d body=%s; want 422", rec.Code, rec.Body.String())
			}
			if !strings.Contains(rec.Body.String(), "bukti") || strings.Contains(rec.Body.String(), `"order_id"`) {
				t.Fatalf("expected upload instruction without payable order: %s", rec.Body.String())
			}
		})
	}
}
