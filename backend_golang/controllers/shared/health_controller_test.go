package shared

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
)

func runReadiness(t *testing.T, h *Readiness) (int, map[string]any) {
	t.Helper()

	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(http.MethodGet, "/health/ready", nil)
	h.Handle(c)

	var body map[string]any
	if err := json.Unmarshal(w.Body.Bytes(), &body); err != nil {
		t.Fatalf("body /health/ready bukan JSON: %s", w.Body.String())
	}
	return w.Code, body
}

func TestReadinessReadyWhenEveryProbePasses(t *testing.T) {
	h := NewReadiness([]DependencyProbe{
		{Name: "database", Check: func(context.Context) error { return nil }},
		{Name: "redis", Check: func(context.Context) error { return nil }},
	}, time.Second, nil)

	code, body := runReadiness(t, h)
	if code != http.StatusOK {
		t.Fatalf("status = %d, ingin 200: %v", code, body)
	}
	if body["status"] != "ready" {
		t.Errorf("status = %v, ingin ready", body["status"])
	}
	checks := body["checks"].(map[string]any)
	if len(checks) != 2 || checks["database"] != "ok" || checks["redis"] != "ok" {
		t.Errorf("checks = %v", checks)
	}
	if _, ok := body["gamification_queue"]; ok {
		t.Errorf("queue nil tapi ikut terkirim: %v", body)
	}
}

// Satu dependensi yang mati tidak boleh menyembunyikan hasil probe lainnya:
// operator harus melihat database OK dan Redis gagal, bukan keduanya kosong.
func TestReadinessReportsEveryProbeEvenWhenOneFails(t *testing.T) {
	h := NewReadiness([]DependencyProbe{
		{Name: "database", Check: func(context.Context) error { return nil }},
		{Name: "redis", Check: func(context.Context) error { return errors.New("connection refused") }},
	}, time.Second, func() any { return gin.H{"dropped": 3} })

	code, body := runReadiness(t, h)
	if code != http.StatusServiceUnavailable {
		t.Fatalf("status = %d, ingin 503: %v", code, body)
	}
	if body["status"] != "degraded" {
		t.Errorf("status = %v, ingin degraded", body["status"])
	}
	checks := body["checks"].(map[string]any)
	if len(checks) != 2 {
		t.Fatalf("checks = %v, ingin dua nama dependensi", checks)
	}
	if checks["database"] != "ok" {
		t.Errorf("database = %v, ingin ok", checks["database"])
	}
	if msg, _ := checks["redis"].(string); msg != "fail: connection refused" {
		t.Errorf("redis = %q", msg)
	}
	queue, ok := body["gamification_queue"].(map[string]any)
	if !ok || queue["dropped"] != float64(3) {
		t.Errorf("gamification_queue = %v", body["gamification_queue"])
	}
}

// Probe yang tidak pernah menjawab harus dipotong oleh timeout handler, bukan
// oleh driver — kalau tidak, /health/ready justru ikut macet saat database macet.
func TestReadinessTimesOutStuckProbe(t *testing.T) {
	h := NewReadiness([]DependencyProbe{{
		Name: "database",
		Check: func(ctx context.Context) error {
			select {
			case <-time.After(5 * time.Second):
				return nil
			case <-ctx.Done():
				return ctx.Err()
			}
		},
	}}, 20*time.Millisecond, nil)

	started := time.Now()
	code, body := runReadiness(t, h)
	if elapsed := time.Since(started); elapsed > time.Second {
		t.Fatalf("handler menunggu %v, ingin dipotong oleh timeout", elapsed)
	}
	if code != http.StatusServiceUnavailable {
		t.Fatalf("status = %d, ingin 503: %v", code, body)
	}
	checks := body["checks"].(map[string]any)
	msg, _ := checks["database"].(string)
	if msg == "" || msg == "ok" {
		t.Errorf("probe macet tidak dilaporkan gagal: %q", msg)
	}
}

// Timeout <= 0 berarti "tidak diatur"; handler punya batas sendiri supaya
// tidak ada probe yang bebas menggantung.
func TestReadinessAppliesDefaultTimeout(t *testing.T) {
	var sawDeadline bool
	h := NewReadiness([]DependencyProbe{{
		Name: "redis",
		Check: func(ctx context.Context) error {
			_, ok := ctx.Deadline()
			sawDeadline = ok
			return nil
		},
	}}, 0, nil)

	if _, body := runReadiness(t, h); body["status"] != "ready" {
		t.Fatalf("body = %v", body)
	}
	if !sawDeadline {
		t.Error("probe jalan tanpa deadline")
	}
}
