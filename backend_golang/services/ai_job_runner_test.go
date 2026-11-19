package services

import (
	"aureader/backend/models"
	"context"
	"errors"
	"sync/atomic"
	"testing"
	"time"
)

func aiRunnerSignal(t *testing.T, signal <-chan struct{}, description string) {
	t.Helper()
	select {
	case <-signal:
	case <-time.After(time.Second):
		t.Fatal(description)
	}
}

func TestAIJobRunnerSlowAuthorDoesNotBlockAnotherAuthorOrCleanup(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	poll, cleanup := make(chan time.Time, 1), make(chan time.Time, 1)
	jobs := make(chan *models.AIJob, 2)
	jobs <- &models.AIJob{AuthorID: 1}
	jobs <- &models.AIJob{AuthorID: 2}
	aStarted, aStopped, bDone, cleaned, stopped := make(chan struct{}), make(chan struct{}), make(chan struct{}), make(chan struct{}), make(chan struct{})
	runner := aiJobRunner{
		poll: poll, cleanupTicks: cleanup, enabled: func() bool { return true },
		claim: func(context.Context, time.Time) (*models.AIJob, error) {
			select {
			case job := <-jobs:
				return job, nil
			default:
				return nil, errors.New("empty")
			}
		},
		process: func(ctx context.Context, job *models.AIJob) {
			if job.AuthorID == 1 {
				close(aStarted)
				<-ctx.Done()
				close(aStopped)
				return
			}
			close(bDone)
		},
		cleanup: func(context.Context) error { close(cleaned); return nil },
	}
	go func() { runner.run(ctx); close(stopped) }()
	poll <- time.Now()
	aiRunnerSignal(t, aStarted, "slow author never started")
	cleanup <- time.Now()
	aiRunnerSignal(t, bDone, "slow author blocked another author's job")
	aiRunnerSignal(t, cleaned, "slow author blocked periodic cleanup")
	cancel()
	aiRunnerSignal(t, stopped, "runner did not exit after cancellation")
	aiRunnerSignal(t, aStopped, "in-flight process did not receive cancellation")
}

func TestAIJobRunnerBoundsConcurrencyAndReleasesErrorOrPanicSlots(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	ticker := time.NewTicker(time.Millisecond)
	defer ticker.Stop()
	var attempts, active, maximum, cancelled atomic.Int32
	started, stopped, allCancelled, panicked := make(chan struct{}, 4), make(chan struct{}), make(chan struct{}), make(chan struct{})
	runner := aiJobRunner{
		poll: ticker.C, cleanupTicks: make(chan time.Time), enabled: func() bool { return true },
		claim: func(context.Context, time.Time) (*models.AIJob, error) {
			n := attempts.Add(1)
			if n == 1 {
				return nil, errors.New("transient claim failure")
			}
			return &models.AIJob{AuthorID: uint64(n)}, nil
		},
		process: func(ctx context.Context, job *models.AIJob) {
			if job.AuthorID == 2 {
				panic("fixture unexpected job panic")
			}
			n := active.Add(1)
			for previous := maximum.Load(); n > previous && !maximum.CompareAndSwap(previous, n); previous = maximum.Load() {
			}
			started <- struct{}{}
			<-ctx.Done()
			active.Add(-1)
			if cancelled.Add(1) == 4 {
				close(allCancelled)
			}
		},
		cleanup:  func(context.Context) error { return nil },
		panicked: func(job *models.AIJob) { job.Status = "failed"; close(panicked) },
	}
	go func() { runner.run(ctx); close(stopped) }()
	for i := 0; i < 4; i++ {
		aiRunnerSignal(t, started, "claim error or job panic leaked a worker slot")
	}
	aiRunnerSignal(t, panicked, "unexpected process panic was not finalized")
	select {
	case <-started:
		t.Fatal("more than four jobs ran concurrently")
	case <-time.After(20 * time.Millisecond):
	}
	if maximum.Load() != 4 || attempts.Load() != 6 {
		t.Fatalf("maximum=%d claims=%d; want4 in-flight after1 claim error and1 panic", maximum.Load(), attempts.Load())
	}
	cancel()
	aiRunnerSignal(t, stopped, "runner cancellation blocked")
	aiRunnerSignal(t, allCancelled, "worker cancellation was not propagated")
	if active.Load() != 0 {
		t.Fatal("in-flight worker survived cancellation")
	}
}

func TestAIJobRunnerCleanupRemainsAvailableWhenGenerationDisabled(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	poll, cleanup := make(chan time.Time, 1), make(chan time.Time, 1)
	var claims atomic.Int32
	cleaned, stopped := make(chan struct{}), make(chan struct{})
	runner := aiJobRunner{
		poll: poll, cleanupTicks: cleanup, enabled: func() bool { return false },
		claim: func(context.Context, time.Time) (*models.AIJob, error) {
			claims.Add(1)
			return nil, errors.New("disabled")
		},
		process: func(context.Context, *models.AIJob) {},
		cleanup: func(context.Context) error { close(cleaned); return nil },
	}
	go func() { runner.run(ctx); close(stopped) }()
	poll <- time.Now()
	cleanup <- time.Now()
	aiRunnerSignal(t, cleaned, "disabled generation also disabled privacy cleanup")
	cancel()
	aiRunnerSignal(t, stopped, "disabled runner did not exit")
	if claims.Load() != 0 {
		t.Fatal("disabled generation still claimed jobs")
	}
}
