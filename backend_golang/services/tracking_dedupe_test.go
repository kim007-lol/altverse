package services

import (
	"aureader/backend/models"
	"sync"
	"testing"
	"time"
)

func TestTrackingCollapsesConcurrentReloadAndPageEvents(t *testing.T) {
	svc := &trackingService{viewQueue: make(chan models.ViewLog, 100), pendingViews: map[uint64]int{}}
	var wg sync.WaitGroup
	for range 32 {
		wg.Go(func() { _ = svc.LogView(1, nil, "203.0.113.7") })
	}
	wg.Wait()
	if svc.pendingViews[1] != 1 || len(svc.viewQueue) != 1 {
		t.Fatalf("duplicate guest views: %v", svc.pendingViews)
	}
	uid := uint64(4)
	_ = svc.LogView(1, &uid, "203.0.113.7")
	_ = svc.LogView(1, &uid, "203.0.113.8")
	if svc.pendingViews[1] != 2 {
		t.Fatal("logged viewer not deduplicated independently")
	}
	svc.viewSeen["1:ip:203.0.113.7"] = time.Now().Add(-time.Second)
	_ = svc.LogView(1, nil, "203.0.113.7")
	if svc.pendingViews[1] != 3 {
		t.Fatal("expired guest visit was not counted")
	}
	_ = svc.LogView(2, nil, "203.0.113.7")
	if svc.pendingViews[2] != 1 {
		t.Fatal("different episode suppressed")
	}
}
