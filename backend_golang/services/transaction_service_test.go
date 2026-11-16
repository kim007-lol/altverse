package services

import (
	"errors"
	"reflect"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"
)

// A copied read plus an after-read hook reproduces the interleaving without
// goroutine timing or a database: another settlement commits before failure writes.
type callbackTopUpRepo struct {
	repositories.TransactionRepository
	topup     models.TopUp
	afterRead func()
	writeErr  error
	credits   int
	saves     int
}

func (r *callbackTopUpRepo) FindTopUpByOrderID(string) (*models.TopUp, error) {
	snapshot := r.topup
	if r.afterRead != nil {
		hook := r.afterRead
		r.afterRead = nil
		hook()
	}
	return &snapshot, nil
}

func (r *callbackTopUpRepo) UpdateTopUp(topup *models.TopUp) error {
	r.saves++
	if r.writeErr != nil {
		return r.writeErr
	}
	r.topup = *topup
	return nil
}

func (r *callbackTopUpRepo) FailTopUp(orderID, transactionID string) error {
	if r.writeErr != nil {
		return r.writeErr
	}
	if r.topup.MidtransOrderID == orderID && r.topup.Status == "pending" {
		r.topup.Status = "failed"
		r.topup.MidtransTransactionID = &transactionID
	}
	return nil
}

func (r *callbackTopUpRepo) SettleTopUp(orderID, transactionID string) (bool, error) {
	if r.topup.MidtransOrderID != orderID || r.topup.Status == "success" {
		return false, nil
	}
	r.topup.Status = "success"
	r.topup.MidtransTransactionID = &transactionID
	paidAt := time.Unix(1234, 0)
	r.topup.PaidAt = &paidAt
	r.credits++
	return true, nil
}

var failureCallbacks = []struct{ status, fraud string }{
	{"cancel", ""}, {"deny", ""}, {"expire", ""},
	{"capture", "deny"}, {"capture", "failure"},
}

func pendingCallbackRepo() *callbackTopUpRepo {
	return &callbackTopUpRepo{topup: models.TopUp{
		ID: 1, UserID: 7, MidtransOrderID: "order-1", Status: "pending",
		CoinsRequested: 100, AmountIDR: 10000,
	}}
}

func TestMidtransFailureDoesNotDowngradeConcurrentSettlement(t *testing.T) {
	for _, callback := range failureCallbacks {
		t.Run(callback.status+"/"+callback.fraud, func(t *testing.T) {
			repo := pendingCallbackRepo()
			var settled models.TopUp
			repo.afterRead = func() {
				_, _ = repo.SettleTopUp("order-1", "settled-tx")
				settled = repo.topup
			}
			svc := NewTransactionService(repo, nil, nil)
			if err := svc.HandleMidtransCallback("order-1", "failed-tx", callback.status, callback.fraud); err != nil {
				t.Fatal(err)
			}
			if !reflect.DeepEqual(repo.topup, settled) {
				t.Errorf("stale failure changed settled top-up: got %+v, want %+v", repo.topup, settled)
			}
			if err := svc.HandleMidtransCallback("order-1", "settled-tx", "settlement", ""); err != nil {
				t.Fatal(err)
			}
			if repo.credits != 1 {
				t.Errorf("credited %d times, want exactly once", repo.credits)
			}
			if repo.saves != 0 {
				t.Errorf("failure used unconditional Save %d times", repo.saves)
			}
		})
	}
}

func TestMidtransFailureTransitionsPendingOnly(t *testing.T) {
	for _, callback := range failureCallbacks {
		t.Run(callback.status+"/"+callback.fraud, func(t *testing.T) {
			repo := pendingCallbackRepo()
			want := repo.topup
			txID := "failed-tx"
			want.Status, want.MidtransTransactionID = "failed", &txID
			svc := NewTransactionService(repo, nil, nil)
			for _, transactionID := range []string{txID, "duplicate-failure-tx"} {
				if err := svc.HandleMidtransCallback("order-1", transactionID, callback.status, callback.fraud); err != nil {
					t.Fatal(err)
				}
				if !reflect.DeepEqual(repo.topup, want) {
					t.Errorf("failure must change only pending status/transaction ID: got %+v, want %+v", repo.topup, want)
				}
			}
			if repo.credits != 0 || repo.saves != 0 {
				t.Errorf("failure credited %d times and used Save %d times", repo.credits, repo.saves)
			}
			// A genuine delayed settlement may still credit an earlier failed order.
			if err := svc.HandleMidtransCallback("order-1", "delayed-tx", "settlement", ""); err != nil {
				t.Fatal(err)
			}
			if repo.topup.Status != "success" || repo.credits != 1 {
				t.Fatalf("delayed settlement lost: status=%s credits=%d", repo.topup.Status, repo.credits)
			}
		})
	}
}

func TestMidtransFailurePropagatesWriteError(t *testing.T) {
	for _, callback := range failureCallbacks {
		t.Run(callback.status+"/"+callback.fraud, func(t *testing.T) {
			repo := pendingCallbackRepo()
			repo.writeErr = errors.New("failure update unavailable")
			before := repo.topup
			svc := NewTransactionService(repo, nil, nil)
			err := svc.HandleMidtransCallback("order-1", "failed-tx", callback.status, callback.fraud)
			if !errors.Is(err, repo.writeErr) {
				t.Fatalf("got %v, want failure write error %v", err, repo.writeErr)
			}
			if !reflect.DeepEqual(repo.topup, before) {
				t.Fatal("failed write changed persisted top-up")
			}
		})
	}
}
