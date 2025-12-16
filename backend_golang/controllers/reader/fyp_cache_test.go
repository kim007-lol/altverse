package reader

import (
	"aureader/backend/models"
	"aureader/backend/repositories"
	"aureader/backend/services"
	"context"
	"github.com/gin-gonic/gin"
	"net/http/httptest"
	"sync"
	"testing"
	"time"
)

type fypSeriesFake struct {
	services.SeriesService
	mu      sync.Mutex
	version uint64
	started chan struct{}
	release chan struct{}
	once    sync.Once
}

func (f *fypSeriesFake) List(_ repositories.SeriesFilter) ([]models.Series, int64, error) {
	f.mu.Lock()
	v := f.version
	f.mu.Unlock()
	if f.started != nil {
		f.once.Do(func() { close(f.started); <-f.release })
	}
	return []models.Series{{ID: v}}, 1, nil
}

type fypUsersFake struct{ repositories.UserRepository }

func (*fypUsersFake) FindPopularAuthors(int) ([]models.User, error) { return nil, nil }
func invalidateFYPTest(t *testing.T, h *DiscoverController) {
	t.Helper()
	inv, ok := interface{}(h).(interface{ InvalidateFYP(context.Context) })
	if !ok {
		t.Fatal("missing publication cache invalidation")
	}
	inv.InvalidateFYP(context.Background())
}
func TestFYPInvalidationRemovesFreshContent(t *testing.T) {
	f := &fypSeriesFake{version: 1}
	h := NewDiscoverController(f, nil, nil, &fypUsersFake{}, nil, nil, nil)
	if h.loadFYPSections(context.Background()).Trending[0].ID != 1 {
		t.Fatal("initial content")
	}
	f.version = 2
	invalidateFYPTest(t, h)
	if h.loadFYPSections(context.Background()).Trending[0].ID != 2 {
		t.Fatal("publication still stale")
	}
}
func TestFYPInvalidationRejectsOlderRebuild(t *testing.T) {
	f := &fypSeriesFake{version: 1, started: make(chan struct{}), release: make(chan struct{})}
	h := NewDiscoverController(f, nil, nil, &fypUsersFake{}, nil, nil, nil)
	done := make(chan fypSections, 1)
	go func() { done <- h.loadFYPSections(context.Background()) }()
	<-f.started
	f.mu.Lock()
	f.version = 2
	f.mu.Unlock()
	inv, ok := interface{}(h).(interface{ InvalidateFYP(context.Context) })
	if !ok {
		close(f.release)
		<-done
		t.Fatal("missing invalidation")
	}
	inv.InvalidateFYP(context.Background())
	close(f.release)
	select {
	case result := <-done:
		if result.Trending[0].ID != 2 {
			t.Fatal("old rebuild survived mutation")
		}
	case <-time.After(time.Second):
		t.Fatal("rebuild stuck")
	}
}
func TestFYPColdWaiterHonorsCancellation(t *testing.T) {
	h := &DiscoverController{fypRebuilding: true}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	done := make(chan struct{})
	go func() { h.loadFYPSections(ctx); close(done) }()
	select {
	case <-done:
	case <-time.After(time.Second):
		h.fypMu.Lock()
		for _, ch := range h.fypWaiters {
			ch <- fypSections{}
		}
		h.fypMu.Unlock()
		<-done
		t.Fatal("waiter ignored cancellation")
	}
}
func TestFYPOnlySuccessfulContentMutationsInvalidate(t *testing.T) {
	for _, tc := range []struct {
		method, path string
		code         int
		invalidate   bool
	}{
		{"PATCH", "/api/v1/author/episodes/1", 200, true}, {"POST", "/api/v1/author/series/1/publish", 204, true},
		{"DELETE", "/api/v1/admin/users/5", 200, true}, {"DELETE", "/api/v1/admin/content/series/4", 200, true}, {"DELETE", "/api/v1/admin/content/episodes/9", 200, true},
		{"DELETE", "/api/v1/admin/users/5", 400, false},
		{"PATCH", "/api/v1/author/episodes/1", 422, false}, {"GET", "/api/v1/author/series", 200, false}, {"POST", "/api/v1/auth/login", 200, false},
	} {
		t.Run(tc.method+tc.path+string(rune(tc.code)), func(t *testing.T) {
			h := &DiscoverController{fypMemExpiry: time.Now().Add(time.Minute)}
			mw, ok := interface{}(h).(interface{ InvalidateContentCache() gin.HandlerFunc })
			if !ok {
				t.Fatal("missing mutation middleware")
			}
			r := gin.New()
			r.Use(mw.InvalidateContentCache())
			r.Handle(tc.method, tc.path, func(c *gin.Context) { c.Status(tc.code) })
			r.ServeHTTP(httptest.NewRecorder(), httptest.NewRequest(tc.method, tc.path, nil))
			if h.fypMemExpiry.IsZero() != tc.invalidate {
				t.Fatal("wrong invalidation")
			}
		})
	}
}
