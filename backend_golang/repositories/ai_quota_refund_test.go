package repositories

import (
	"aureader/backend/models"
	"context"
	"database/sql/driver"
	"errors"
	"testing"
	"time"
)

func TestAIFailureRefundUsesStoredReservationAndSameTransaction(t *testing.T) {
	day := time.Date(2026, 11, 21, 0, 0, 0, 0, time.UTC)
	for _, failedRefund := range []bool{false, true} {
		refund := episodeSQLStep{pattern: `^UPDATE "ai_usage_daily" SET "used"=GREATEST\(used - 1, 0\) WHERE author_id = .*day = .*bucket =`, check: func(args []driver.NamedValue) {
			if len(args) != 3 || args[0].Value != int64(7) || args[2].Value != "digest" {
				t.Errorf("caller spoofed reservation identity: %+v", args)
			}
		}}
		last := "^COMMIT$"
		if failedRefund {
			refund.err = errors.New("owned quota storage failure")
			last = "^ROLLBACK$"
		}
		db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"},
			episodeSQLStep{pattern: `^SELECT .* FROM "ai_generation_logs" WHERE .*status = .*FOR UPDATE$`, columns: []string{"id", "author_id", "quota_day", "bucket", "status"}, values: [][]driver.Value{{"job", int64(7), day, "digest", "running"}}},
			episodeSQLStep{pattern: `^UPDATE "ai_generation_logs" SET .*WHERE id = .*status =`}, refund, episodeSQLStep{pattern: last})
		err := NewAIStudioRepository(db).Finish(context.Background(), &models.AIJob{ID: "job", AuthorID: 999, Bucket: "apply", Status: "failed"})
		if (err != nil) != failedRefund {
			t.Fatalf("refund/transition not atomic: %v", err)
		}
	}
}

func TestAIFailureRefundRejectsRepeatedTerminalTransition(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, episodeSQLStep{pattern: `^SELECT .* FROM "ai_generation_logs" WHERE .*FOR UPDATE$`, columns: []string{"id"}}, episodeSQLStep{pattern: "^ROLLBACK$"})
	if err := NewAIStudioRepository(db).Finish(context.Background(), &models.AIJob{ID: "finished", Status: "failed"}); !errors.Is(err, ErrAIConflict) {
		t.Fatalf("duplicate finish refunded twice: %v", err)
	}
}
