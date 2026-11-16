package main

import (
	"context"
	"flag"
	"log"
	"os/signal"
	"syscall"
	"time"

	"aureader/backend/config"
	"aureader/backend/internal/database"
	"aureader/backend/pkg/r2"
	"aureader/backend/pkg/r2gc"
	"aureader/backend/repositories"

	"github.com/joho/godotenv"
)

func runGCPass(
	ctx context.Context,
	repo repositories.MediaObjectRepository,
	deleter r2gc.ObjectDeleter,
	checker r2gc.ActiveRefChecker,
	sweeper r2gc.ExpiredEpisodeSweeper,
	before time.Time,
	batchSize int,
	dryRun bool,
) (r2gc.Stats, error) {
	return r2gc.RunGCPass(ctx, repo, deleter, checker, sweeper, before, batchSize, dryRun)
}

func main() {
	once := flag.Bool("once", true, "Run a single GC pass and exit")
	interval := flag.Duration("interval", time.Hour, "Ticker interval when running with -once=false")
	batch := flag.Int("batch", 200, "Max objects to process per pass")
	dryRun := flag.Bool("dry-run", false, "List due objects without deleting from R2")
	flag.Parse()

	for _, p := range []string{".env", "../../.env"} {
		if err := godotenv.Load(p); err == nil {
			break
		}
	}

	cfg := config.Load()
	db := database.Connect(cfg)
	storage, err := r2.New(r2.Config{
		Endpoint:  cfg.R2Endpoint,
		Bucket:    cfg.R2BucketName,
		AccessKey: cfg.R2AccessKeyID,
		SecretKey: cfg.R2SecretAccessKey,
		Region:    "auto",
		PublicURL: cfg.R2PublicURL,
	})
	if err != nil {
		log.Fatalf("[r2gc] init R2: %v", err)
	}

	repo := repositories.NewMediaObjectRepository(db)
	inspector := r2gc.NewGormInspector(db, repo)
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	execute := func() {
		stats, err := runGCPass(ctx, repo, storage, inspector, inspector, time.Now().UTC(), *batch, *dryRun)
		if err != nil {
			log.Printf("[r2gc] pass error: %v", err)
			return
		}
		log.Printf("[r2gc] pass done scanned=%d deleted=%d reactivated=%d swept=%d failed=%d bytes_freed=%d dry_run=%v",
			stats.Scanned, stats.Deleted, stats.Reactivated, stats.SweptKeys, stats.Failed, stats.BytesFreed, *dryRun)
	}

	execute()
	if *once {
		return
	}

	ticker := time.NewTicker(*interval)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			log.Println("[r2gc] shutdown requested")
			return
		case <-ticker.C:
			execute()
		}
	}
}
