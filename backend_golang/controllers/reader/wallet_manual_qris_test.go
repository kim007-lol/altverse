package reader

import (
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"aureader/backend/models"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type manualQrisUserRepository struct{ repositories.UserRepository }

func (*manualQrisUserRepository) FindByID(id uint64) (*models.User, error) {
	return &models.User{ID: id, Name: "Payment test", Email: "payment@example.test"}, nil
}

type manualQrisTransactionService struct {
	services.TransactionService
	input services.CreateTopUpInput
	calls int
}

func (s *manualQrisTransactionService) CreateTopUp(userID uint64, input services.CreateTopUpInput) (*models.TopUp, error) {
	s.calls++
	s.input = input
	return &models.TopUp{UserID: userID, MidtransOrderID: input.OrderID, PaymentURL: &input.PaymentURL, CoinsRequested: input.CoinsRequested, AmountIDR: input.AmountIDR, Status: "pending"}, nil
}

type manualQrisTransport func(*http.Request) (*http.Response, error)

func (f manualQrisTransport) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

func TestTopUpAlwaysUsesManualQrisWithConfiguredGateway(t *testing.T) {
	restore := setMidtransServerKey(t, "configured-test-key")
	defer restore()
	oldTransport := http.DefaultTransport
	gatewayCalls := 0
	http.DefaultTransport = manualQrisTransport(func(*http.Request) (*http.Response, error) {
		gatewayCalls++
		return &http.Response{StatusCode: http.StatusCreated, Body: io.NopCloser(strings.NewReader(`{"redirect_url":"https://pay.example.test/order"}`)), Header: http.Header{}}, nil
	})
	defer func() { http.DefaultTransport = oldTransport }()

	for _, tc := range []struct {
		name, method string
		wantStatus   int
		wantGateway  bool
	}{
		{"explicit manual mode", `,"payment_method":"manual_qris"`, http.StatusCreated, false},
		{"omitted method is manual", "", http.StatusCreated, false},
		{"gateway method is rejected", `,"payment_method":"midtrans"`, http.StatusUnprocessableEntity, false},
		{"unknown method is rejected", `,"payment_method":"credit_unverified"`, http.StatusUnprocessableEntity, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			gin.SetMode(gin.TestMode)
			tx := &manualQrisTransactionService{}
			h := NewWalletController(tx, nil, nil, &manualQrisUserRepository{}, nil, nil)
			w := httptest.NewRecorder()
			c, _ := gin.CreateTestContext(w)
			c.Set("user_id", uint(42))
			c.Request = httptest.NewRequest(http.MethodPost, "/reader/topup/create", strings.NewReader(`{"package_id":"pkg_100"`+tc.method+`}`))
			c.Request.Header.Set("Content-Type", "application/json")
			before := gatewayCalls
			h.CreateTopUp(c)
			if w.Code != tc.wantStatus {
				t.Fatalf("status = %d, want %d: %s", w.Code, tc.wantStatus, w.Body.String())
			}
			if (gatewayCalls > before) != tc.wantGateway {
				t.Fatalf("gateway called = %t, want %t", gatewayCalls > before, tc.wantGateway)
			}
			if tc.wantStatus == http.StatusUnprocessableEntity {
				if tx.calls != 0 {
					t.Fatal("invalid payment method must not create an order")
				}
				return
			}
			var response struct {
				Data struct {
					OrderID    string  `json:"order_id"`
					PaymentURL *string `json:"payment_url"`
				} `json:"data"`
			}
			if err := json.Unmarshal(w.Body.Bytes(), &response); err != nil {
				t.Fatal(err)
			}
			if tx.calls != 1 || response.Data.OrderID == "" || tx.input.AmountIDR != 15000 {
				t.Fatalf("expected one server-priced order: calls=%d input=%+v", tx.calls, tx.input)
			}
			if !tc.wantGateway && (tx.input.PaymentURL != "" || response.Data.PaymentURL == nil || *response.Data.PaymentURL != "") {
				t.Fatal("manual QRIS order must not contain a provider redirect URL")
			}
		})
	}
}
