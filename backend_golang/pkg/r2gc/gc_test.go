package r2gc

import (
	"context"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"
)

type stubDeleter struct {
	deleted []string
}

func (s *stubDeleter) Delete(_ context.Context, key string) error {
	s.deleted = append(s.deleted, key)
	return nil
}

type stubRefChecker struct {
	active map[string]bool
}

func (s *stubRefChecker) IsKeyStillReferenced(_ context.Context, key string) (bool, error) {
	return s.active[key], nil
}

type stubSweeper struct {
	swept int
}

func (s *stubSweeper) SweepExpiredDeletedEpisodes(_ context.Context, _ time.Time, _ time.Duration) (int, error) {
	return s.swept, nil
}

func TestRunGCPassProtectsActiveRefsTracksBytesAndSweeps(t *testing.T) {
	ctx := context.Background()
	repo := repositories.NewInMemoryMediaObjectRepository()

	objLive, _ := repo.RegisterOrIncrement(ctx, &models.SysMediaObject{
		R2Key: "classic/still-live.webp", SHA256: "111", ByteSize: 2048,
	})
	objDead, _ := repo.RegisterOrIncrement(ctx, &models.SysMediaObject{
		R2Key: "classic/orphan.webp", SHA256: "222", ByteSize: 4096,
	})

	_, _, _ = repo.ReleaseRef(ctx, objLive.R2Key, 24*time.Hour)
	_, _, _ = repo.ReleaseRef(ctx, objDead.R2Key, 24*time.Hour)

	deleter := &stubDeleter{}
	checker := &stubRefChecker{active: map[string]bool{objLive.R2Key: true}}
	sweeper := &stubSweeper{swept: 3}

	stats, err := RunGCPass(ctx, repo, deleter, checker, sweeper, time.Now().UTC().Add(25*time.Hour), 50, false)
	if err != nil {
		t.Fatalf("RunGCPass error: %v", err)
	}
	if stats.SweptKeys != 3 {
		t.Fatalf("SweptKeys = %d, want 3", stats.SweptKeys)
	}
	if stats.Reactivated != 1 || stats.Deleted != 1 || stats.BytesFreed != 4096 {
		t.Fatalf("unexpected stats: %+v", stats)
	}
	if len(deleter.deleted) != 1 || deleter.deleted[0] != objDead.R2Key {
		t.Fatalf("deleted = %v, want [%s]", deleter.deleted, objDead.R2Key)
	}
	reactivated, _ := repo.FindByKey(ctx, objLive.R2Key)
	if reactivated == nil || reactivated.Status != models.MediaStatusActive || reactivated.RefCount < 1 {
		t.Fatalf("expected active reactivated object, got %+v", reactivated)
	}
}

func TestExtractAuDocKeyAndJsonPointerLikePattern(t *testing.T) {
	if got := extractAuDocKey(`{"r2_key":"au-modern/episodes/series-1-ep-abc.json","public_url":"https://img.example/au-modern/episodes/series-1-ep-abc.json"}`); got != "au-modern/episodes/series-1-ep-abc.json" {
		t.Fatalf("extractAuDocKey JSON pointer = %q", got)
	}
	if got := extractAuDocKey("r2://au-modern/episodes/series-1-ep-abc.json"); got != "au-modern/episodes/series-1-ep-abc.json" {
		t.Fatalf("extractAuDocKey r2:// = %q", got)
	}
	if got := extractAuDocKey(`{"checkpoints":[]}`); got != "" {
		t.Fatalf("extractAuDocKey non-pointer = %q, want empty", got)
	}
	pat := jsonPointerLikePattern("au-modern/series/series-5-phone-123.json")
	if pat != `%"r2_key":"au-modern/series/series-5-phone-123.json"%` {
		t.Fatalf("jsonPointerLikePattern = %q", pat)
	}
}


