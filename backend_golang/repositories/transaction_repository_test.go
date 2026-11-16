package repositories

import (
	"errors"
	"reflect"
	"testing"

	"gorm.io/gorm"
)

func TestFailTopUpSQLIsPendingOnlyAndUpdatesOnlyFailureColumns(t *testing.T) {
	db, _ := newDryRunDB(t)
	repo := NewTransactionRepository(db)
	var statements []string
	var args []any
	if err := db.Callback().Update().After("gorm:update").Register("test:capture_fail_topup", func(tx *gorm.DB) {
		statements = append(statements, tx.Statement.SQL.String())
		args = append([]any(nil), tx.Statement.Vars...)
	}); err != nil {
		t.Fatal(err)
	}
	// DryRun reports zero affected rows, which is an idempotent no-op, not an error.
	if err := repo.FailTopUp("order-1", "failed-tx"); err != nil {
		t.Fatal(err)
	}
	wantSQL := `UPDATE "trx_top_ups" SET "midtrans_transaction_id"=$1,"status"=$2 WHERE midtrans_order_id = $3 AND status = 'pending'`
	if !reflect.DeepEqual(statements, []string{wantSQL}) {
		t.Fatalf("failure must be one conditional, column-limited UPDATE: got %q, want %q", statements, wantSQL)
	}
	if want := []any{"failed-tx", "failed", "order-1"}; !reflect.DeepEqual(args, want) {
		t.Fatalf("SQL arguments = %v, want %v", args, want)
	}
}

func TestFailTopUpPropagatesDatabaseError(t *testing.T) {
	db, _ := newDryRunDB(t)
	// Execute against the existing rejecting ConnPool, never a real database.
	db.DryRun = false
	err := NewTransactionRepository(db).FailTopUp("order-1", "failed-tx")
	if !errors.Is(err, errNoPool) {
		t.Fatalf("got %v, want database error %v", err, errNoPool)
	}
}
