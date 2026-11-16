package shared

import (
	"context"
	"net/http"
	"runtime"
	"time"

	"github.com/gin-gonic/gin"
)

// DependencyProbe adalah satu pemeriksaan eksternal (Postgres, Redis, ...).
// Bentuknya fungsi, bukan objek konkret, supaya unit test bisa menyuntik tiruan
// tanpa perlu koneksi apa pun.
type DependencyProbe struct {
	Name  string
	Check func(ctx context.Context) error
}

// Readiness menjawab GET /health/ready: bolehkah trafik masuk saat ini.
//
// /health sengaja TIDAK ikut diubah. Monitor yang sudah terpasang membacanya
// sebagai "proses masih hidup", dan bila endpoint itu ikut jatuh setiap kali
// Postgres blip, seluruh instance dianggap mati padahal masih bisa melayani
// pembaca. Keduannya menjawab pertanyaan berbeda:
//   - /health       → proses hidup (selalu 200 selama gin jalan)
//   - /health/ready → semua dependensi bisa disentuh
type Readiness struct {
	probes    []DependencyProbe
	timeout   time.Duration
	queue     func() any
	startedAt time.Time
}

// NewReadiness membangun handler. timeout membatasi SATU pemeriksaan supaya
// database yang tidak menjawab tidak menahan request health selamanya (default
// driver bisa puluhan detik). queue boleh nil - dipakai untuk melaporkan
// antrean gamifikasi tanpa ikut menentukan ready/tidaknya.
func NewReadiness(probes []DependencyProbe, timeout time.Duration, queue func() any) *Readiness {
	if timeout <= 0 {
		timeout = 1500 * time.Millisecond
	}
	return &Readiness{probes: probes, timeout: timeout, queue: queue, startedAt: time.Now()}
}

func (h *Readiness) Handle(c *gin.Context) {
	checks := make(map[string]string, len(h.probes))
	degraded := false

	for _, p := range h.probes {
		// context dibuat per probe: probe pertama yang timeout tidak boleh
		// membuat probe berikutnya berjalan tanpa batas.
		ctx, cancel := context.WithTimeout(c.Request.Context(), h.timeout)
		err := p.Check(ctx)
		cancel()
		if err != nil {
			checks[p.Name] = "fail: " + err.Error()
			degraded = true
			continue
		}
		checks[p.Name] = "ok"
	}

	status, outcome := http.StatusOK, "ready"
	if degraded {
		status, outcome = http.StatusServiceUnavailable, "degraded"
	}

	body := gin.H{
		"status":         outcome,
		"checks":         checks,
		"uptime_seconds": int(time.Since(h.startedAt).Seconds()),
		"goroutines":     runtime.NumGoroutine(),
	}
	if h.queue != nil {
		body["gamification_queue"] = h.queue()
	}

	c.JSON(status, body)
}
