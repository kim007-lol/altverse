package main

import (
	"context"
	"errors"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"
)

type fakeObjectDeleter struct {
	failKey string
	deleted []string
}

func (f *fakeObjectDeleter) Delete(_ context.Context, key string) error {
	if key == f.failKey {
		return errors.New("simulated s3 timeout")
	}
	f.deleted = append(f.deleted, key)
	return nil
}

func TestRunGCPassDeletesOnlyDuePastGraceAndMarksDeleted(t *testing.T) {
	ctx := context.Background()
	repo := repositories.NewInMemoryMediaObjectRepository()

	objA, _ := repo.RegisterOrIncrement(ctx, &models.SysMediaObject{R2Key: "classic/a.webp", SHA256: "aaa"})
	objB, _ := repo.RegisterOrIncrement(ctx, &models.SysMediaObject{R2Key: "classic/b.webp", SHA256: "bbb"})

	_, _, _ = repo.ReleaseRef(ctx, objA.R2Key, 24*time.Hour)
	_, _, _ = repo.ReleaseRef(ctx, objB.R2Key, 24*time.Hour)

	future := time.Now().UTC().Add(25 * time.Hour)
	deleter := &fakeObjectDeleter{failKey: objB.R2Key}

	stats, err := runGCPass(ctx, repo, deleter, nil, nil, future, 100, false)
	if err != nil {
		t.Fatalf("runGCPass unexpected error: %v", err)
	}
	if stats.Deleted != 1 || stats.Failed != 1 {
		t.Fatalf("expected Deleted=1 Failed=1, got %+v", stats)
	}
	if len(deleter.deleted) != 1 || deleter.deleted[0] != objA.R2Key {
		t.Fatalf("deleted keys = %v, want [%s]", deleter.deleted, objA.R2Key)
	}

	// objA should no longer appear due; objB must remain pending_gc for retry.
	remaining, _ := repo.ListDueGC(ctx, future, 100)
	if len(remaining) != 1 || remaining[0].R2Key != objB.R2Key {
		t.Fatalf("expected only %s remaining for retry, got %+v", objB.R2Key, remaining)
	}
}

