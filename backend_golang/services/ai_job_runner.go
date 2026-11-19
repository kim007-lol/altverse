package services

import (
	"aureader/backend/helper"
	"aureader/backend/models"
	"context"
	"time"
)

const aiJobWorkerLimit = 4

// Claim remains database-authoritative (FOR UPDATE SKIP LOCKED). The local
// semaphore bounds expensive provider work without serializing all authors.
type aiJobRunner struct {
	poll, cleanupTicks <-chan time.Time
	enabled            func() bool
	claim              func(context.Context, time.Time) (*models.AIJob, error)
	process            func(context.Context, *models.AIJob)
	panicked           func(*models.AIJob)
	cleanup            func(context.Context) error
}

func (r aiJobRunner) run(parent context.Context) {
	ctx, cancel := context.WithCancel(parent)
	defer cancel()
	slots := make(chan struct{}, aiJobWorkerLimit)
	// Cleanup has its own scheduler and one in-flight operation. Neither a
	// slow provider nor a slow claim can delay its next periodic opportunity.
	helper.SafeGo("ai-studio-cleanup-runner", func() {
		cleanupSlot := make(chan struct{}, 1)
		for {
			select {
			case <-ctx.Done():
				return
			case _, ok := <-r.cleanupTicks:
				if !ok {
					return
				}
				select {
				case cleanupSlot <- struct{}{}:
					helper.SafeGo("ai-studio-cleanup", func() {
						defer func() { <-cleanupSlot }()
						_ = r.cleanup(ctx)
					})
				default:
				}
			}
		}
	})
	for {
		select {
		case <-ctx.Done():
			return
		case now, ok := <-r.poll:
			if !ok || ctx.Err() != nil {
				return
			}
			if !r.enabled() {
				continue
			}
		fill:
			for attempt := 0; attempt < aiJobWorkerLimit; attempt++ {
				if ctx.Err() != nil || !r.enabled() {
					break fill
				}
				select {
				case slots <- struct{}{}:
				default:
					break fill
				}
				job, err := r.claim(ctx, now.UTC())
				if err != nil || job == nil || ctx.Err() != nil {
					<-slots
					break fill
				}
				helper.SafeGo("ai-studio-job", func() {
					defer func() { <-slots }()
					defer func() {
						if failure := recover(); failure != nil {
							if r.panicked != nil {
								r.panicked(job)
							}
							// SafeGo logs the unexpected fault after deferred slot
							// release; a failed DB finalizer leaves lease expiry.
							panic(failure)
						}
					}()
					r.process(ctx, job)
				})
			}
		}
	}
}

func (s *AIStudioService) failPanickedJob(job *models.AIJob) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	job.Status = "failed"
	job.ErrorCode = "invalid_output"
	job.Message = "Proses AI terhenti sebelum hasil selesai. Draf tidak diubah. Muat ulang lalu coba lagi bila diperlukan."
	_ = s.repo.Finish(ctx, job)
}
