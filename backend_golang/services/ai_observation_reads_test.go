package services

import (
	"context"
	"errors"
	"sync/atomic"
	"testing"
	"time"
)

func TestAIParallelReadsStayBoundedAndChronological(t *testing.T) {
	var active, peak atomic.Int32
	items := make([]int, 40)
	for i := range items {
		items[i] = i
	}
	rows, err := aiParallelRead(context.Background(), items, func(_ context.Context, n int) (int, error) {
		count := active.Add(1)
		defer active.Add(-1)
		for old := peak.Load(); count > old; old = peak.Load() {
			if peak.CompareAndSwap(old, count) {
				break
			}
		}
		time.Sleep(time.Duration(4-n%4) * time.Millisecond)
		return n * 2, nil
	})
	if err != nil || len(rows) != len(items) || peak.Load() > 4 {
		t.Fatal("unbounded or failed reads", err, peak.Load())
	}
	for i, v := range rows {
		if v != i*2 {
			t.Fatal("completion order changed chronology")
		}
	}
}

func TestAIParallelReadsPropagateCancellationAndSourceFailure(t *testing.T) {
	sentinel := errors.New("source unavailable")
	_, err := aiParallelRead(context.Background(), []int{1, 2, 3, 4, 5, 6}, func(ctx context.Context, n int) (int, error) {
		if n == 1 {
			return 0, sentinel
		}
		select {
		case <-ctx.Done():
			return 0, ctx.Err()
		case <-time.After(time.Millisecond):
			return n, nil
		}
	})
	if !errors.Is(err, sentinel) {
		t.Fatal("lost source error", err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	_, err = aiParallelRead(ctx, []int{1}, func(context.Context, int) (int, error) { t.Fatal("read after cancellation"); return 0, nil })
	if !errors.Is(err, context.Canceled) {
		t.Fatal("lost cancellation", err)
	}
}
