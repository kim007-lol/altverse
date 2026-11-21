package author

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

func TestManualQRISCreationDeadlineSurvivesPostgresReadback(t *testing.T) {
	dsn := os.Getenv("ALTVERSE_ROUTING_QC_DSN")
	if dsn == "" {
		t.Skip("requires isolated loopback PostgreSQL fixture")
	}
	if dsn != "postgres://qc:local-qc-only@127.0.0.1:55442/altverse_qc?sslmode=disable" {
		t.Fatal("refusing non-fixture database")
	}
	gin.SetMode(gin.TestMode)
	for _, simple := range []bool{true, false} {
		t.Run(fmt.Sprintf("simple_protocol=%t", simple), func(t *testing.T) {
			// A non-UTC, nanosecond GORM clock reproduces the old default-time path.
			db, err := gorm.Open(postgres.New(postgres.Config{DSN: dsn, PreferSimpleProtocol: simple}), &gorm.Config{
				NowFunc: func() time.Time {
					return time.Date(2026, 11, 21, 12, 0, 0, 123456789, time.FixedZone("fixture", 7*60*60))
				},
			})
			if err != nil {
				t.Fatal(err)
			}
			sqlDB, err := db.DB()
			if err != nil {
				t.Fatal(err)
			}
			t.Cleanup(func() { sqlDB.Close() })
			tx := db.Begin()
			if tx.Error != nil {
				t.Fatal(tx.Error)
			}
			defer tx.Rollback() // The owned schema and unpaid fixture orders never persist.
			schema := fmt.Sprintf("qc10_qris_%d", time.Now().UnixNano())
			for _, stmt := range []string{
				"CREATE SCHEMA " + schema, "SET LOCAL search_path TO " + schema, "SET LOCAL TIME ZONE 'UTC'",
				"CREATE TABLE usr_users (id bigint PRIMARY KEY, author_pro_until timestamptz)",
				"INSERT INTO usr_users (id) VALUES (7)",
				`CREATE TABLE trx_top_ups (id bigserial PRIMARY KEY, user_id bigint NOT NULL, coins_requested integer NOT NULL,
				 amount_idr numeric(15,2) NOT NULL, midtrans_order_id text UNIQUE NOT NULL, midtrans_transaction_id text,
				 payment_url text, status text NOT NULL, paid_at timestamptz, created_at timestamptz NOT NULL, updated_at timestamptz NOT NULL)`,
			} {
				if err := tx.Exec(stmt).Error; err != nil {
					t.Fatal(err)
				}
			}

			t.Run("coin_topup", func(t *testing.T) {
				repo := repositories.NewTransactionRepository(tx)
				order, err := services.NewTransactionService(repo, nil, nil).CreateTopUp(7, services.CreateTopUpInput{
					CoinsRequested: 100, AmountIDR: 15000, OrderID: "AU-qc-owned", PaymentURL: "",
				})
				if err != nil {
					t.Fatal(err)
				}
				assertPersistedQRISDeadline(t, tx, order.MidtransOrderID, order.CreatedAt, models.ManualQRISExpiresAt(order.CreatedAt))
			})

			t.Run("author_pro", func(t *testing.T) {
				pkgs := platformsettings.Current().AuthorProPackages
				if len(pkgs) == 0 {
					t.Fatal("expected Author Pro packages")
				}
				rec := httptest.NewRecorder()
				c, _ := gin.CreateTestContext(rec)
				c.Set("user_id", uint(7))
				c.Request = httptest.NewRequest(http.MethodPost, "/author/pro/subscribe", strings.NewReader(fmt.Sprintf(`{"package_id":%q}`, pkgs[0].ID)))
				c.Request.Header.Set("Content-Type", "application/json")
				NewDashboardController(tx, nil).SubscribeAuthorPro(c)
				if rec.Code != http.StatusCreated {
					t.Fatalf("create status=%d body=%s", rec.Code, rec.Body.String())
				}
				var response struct {
					Data struct {
						OrderID   string    `json:"order_id"`
						CreatedAt time.Time `json:"created_at"`
						ExpiresAt time.Time `json:"expires_at"`
					} `json:"data"`
				}
				if err := json.Unmarshal(rec.Body.Bytes(), &response); err != nil {
					t.Fatal(err)
				}
				assertPersistedQRISDeadline(t, tx, response.Data.OrderID, response.Data.CreatedAt, response.Data.ExpiresAt)
				resumed := httptest.NewRecorder()
				c, _ = gin.CreateTestContext(resumed)
				c.Set("user_id", uint(7))
				c.Request = httptest.NewRequest(http.MethodGet, "/author/pro/status", nil)
				NewDashboardController(tx, nil).AuthorProStatus(c)
				var status struct {
					Data struct {
						PendingOrder struct {
							OrderID   string    `json:"order_id"`
							ExpiresAt time.Time `json:"expires_at"`
						} `json:"pending_order"`
					} `json:"data"`
				}
				if err := json.Unmarshal(resumed.Body.Bytes(), &status); err != nil {
					t.Fatal(err)
				}
				if resumed.Code != http.StatusOK || status.Data.PendingOrder.OrderID != response.Data.OrderID ||
					!status.Data.PendingOrder.ExpiresAt.Equal(response.Data.ExpiresAt) ||
					(simple && status.Data.PendingOrder.ExpiresAt.Format(time.RFC3339Nano) != response.Data.ExpiresAt.Format(time.RFC3339Nano)) {
					t.Fatalf("resuming order changed deadline: %s", resumed.Body.String())
				}
			})
		})
	}
}

func assertPersistedQRISDeadline(t *testing.T, db *gorm.DB, orderID string, createdAt, expiresAt time.Time) {
	t.Helper()
	if createdAt.IsZero() || createdAt.Location() != time.UTC || createdAt.Nanosecond()%1000 != 0 {
		t.Fatalf("creation must use UTC microsecond precision: %v", createdAt)
	}
	var stored models.TopUp
	if err := db.Where("midtrans_order_id = ?", orderID).First(&stored).Error; err != nil {
		t.Fatal(err)
	}
	if !expiresAt.Equal(createdAt.Add(24*time.Hour)) ||
		stored.CreatedAt.UTC().Format(time.RFC3339Nano) != createdAt.Format(time.RFC3339Nano) ||
		models.ManualQRISExpiresAt(stored.CreatedAt).UTC().Format(time.RFC3339Nano) != expiresAt.Format(time.RFC3339Nano) {
		t.Fatalf("PostgreSQL round-trip changed deadline: create=%v stored=%v expires=%v", createdAt, stored.CreatedAt, expiresAt)
	}
	if stored.Status != "pending" || stored.PaidAt != nil {
		t.Fatal("creating or reopening unpaid orders must not settle payment")
	}
}
