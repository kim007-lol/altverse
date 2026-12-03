package r2gc

import (
	"context"
	"database/sql"
	"errors"
	"strings"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

type proofDryPool struct{}

func (proofDryPool) PrepareContext(context.Context, string) (*sql.Stmt, error) {
	return nil, errors.New("no network")
}
func (proofDryPool) ExecContext(context.Context, string, ...any) (sql.Result, error) {
	return nil, errors.New("no network")
}
func (proofDryPool) QueryContext(context.Context, string, ...any) (*sql.Rows, error) {
	return nil, errors.New("no network")
}
func (proofDryPool) QueryRowContext(context.Context, string, ...any) *sql.Row { return nil }

func TestProofGCReferenceGuardCoversAllOrderStatusesAndPointerForms(t *testing.T) {
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: proofDryPool{}}), &gorm.Config{DryRun: true, DisableAutomaticPing: true, SkipDefaultTransaction: true})
	if err != nil {
		t.Fatal(err)
	}
	seen := false
	if err := db.Callback().Query().After("gorm:query").Register("test:proof_refs", func(tx *gorm.DB) {
		seen = true
		query := tx.Statement.SQL.String()
		if !strings.Contains(query, "trx_top_ups") || !strings.Contains(query, "payment_url LIKE") || strings.Contains(query, "status") {
			t.Errorf("proof GC must check all topups, including approved/rejected: %s", query)
		}
		if len(tx.Statement.Vars) != 3 || tx.Statement.Vars[0] != "proofs/a_b.png" || tx.Statement.Vars[1] != "r2://proofs/a_b.png" || tx.Statement.Vars[2] != `%/proofs/a\_b.png` {
			t.Errorf("unexpected proof reference variants: %#v", tx.Statement.Vars)
		}
		*(tx.Statement.Dest.(*int64)) = 1
		tx.RowsAffected = 1
	}); err != nil {
		t.Fatal(err)
	}
	referenced, err := NewGormInspector(db, nil).IsKeyStillReferenced(context.Background(), "proofs/a_b.png")
	if err != nil || !referenced || !seen {
		t.Fatalf("proof reference lost: ref=%v seen=%v err=%v", referenced, seen, err)
	}
}

type retryProofDeleter struct {
	fail  bool
	calls int
}

func (d *retryProofDeleter) Delete(context.Context, string) error {
	d.calls++
	if d.fail {
		return errors.New("temporarily unavailable")
	}
	return nil
}

func TestProofGCDeletionFailureRemainsDurableUntilRetry(t *testing.T) {
	ctx := context.Background()
	repo := repositories.NewInMemoryMediaObjectRepository()
	key := "proofs/u7/o17/old.webp"
	_, err := repo.RegisterOrIncrement(ctx, &models.SysMediaObject{R2Key: key, SHA256: "proof-scoped-sha", ByteSize: 100})
	if err != nil {
		t.Fatal(err)
	}
	_, _, err = repo.ReleaseRef(ctx, key, time.Second)
	if err != nil {
		t.Fatal(err)
	}
	deleter := &retryProofDeleter{fail: true}
	before := time.Now().Add(2 * time.Second)
	stats, err := RunGCPass(ctx, repo, deleter, &stubRefChecker{}, nil, before, 10, false)
	if err != nil || stats.Failed != 1 {
		t.Fatalf("failed deletion not reported: %+v %v", stats, err)
	}
	row, _ := repo.FindByKey(ctx, key)
	if row.Status != models.MediaStatusPendingGC {
		t.Fatal("failed delete retired the durable intent")
	}
	deleter.fail = false
	stats, err = RunGCPass(ctx, repo, deleter, &stubRefChecker{}, nil, before, 10, false)
	if err != nil || stats.Deleted != 1 || deleter.calls != 2 {
		t.Fatalf("durable retry not executed: %+v calls=%d err=%v", stats, deleter.calls, err)
	}
}
