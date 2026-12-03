package services

import (
	"context"
	"errors"
	"testing"
	"time"

	"aureader/backend/pkg/aiauthor"
)

type aiCleanupStore struct {
	deleted []string
	fail    bool
}

func (*aiCleanupStore) Put(context.Context, aiauthor.Scope, []byte) (string, error) { return "", nil }
func (*aiCleanupStore) Get(context.Context, aiauthor.Scope, string) ([]byte, error) { return nil, nil }
func (s *aiCleanupStore) Delete(_ context.Context, _ aiauthor.Scope, key string) error {
	if s.fail {
		return errors.New("storage offline")
	}
	s.deleted = append(s.deleted, key)
	return nil
}

func TestAICleanupPreservesReferencedRecentAndWrongScopeObjects(t *testing.T) {
	now := time.Now().UTC()
	scope := aiauthor.Scope{AuthorID: 1, SeriesID: 2, EpisodeID: 3}
	store := &aiCleanupStore{}
	rows := []aiPrivateObject{{PayloadRef: scope.Prefix() + "old.bin", AuthorID: 1, SeriesID: 2, EpisodeID: 3, CreatedAt: now.Add(-48 * time.Hour)}, {PayloadRef: scope.Prefix() + "live.bin", AuthorID: 1, SeriesID: 2, EpisodeID: 3, CreatedAt: now.Add(-48 * time.Hour)}, {PayloadRef: scope.Prefix() + "recent.bin", AuthorID: 1, SeriesID: 2, EpisodeID: 3, CreatedAt: now}, {PayloadRef: "ai-private/u9/s2/e3/wrong.bin", AuthorID: 1, SeriesID: 2, EpisodeID: 3, CreatedAt: now.Add(-48 * time.Hour)}}
	marked := []string{}
	count, err := cleanupAIPrivateObjects(context.Background(), store, rows, now, func(_ context.Context, key string) (bool, error) { return key == scope.Prefix()+"live.bin", nil }, func(_ context.Context, row aiPrivateObject) error {
		marked = append(marked, row.PayloadRef)
		return nil
	})
	if err != nil || count != 1 || len(store.deleted) != 1 || store.deleted[0] != rows[0].PayloadRef || len(marked) != 1 {
		t.Fatalf("cleanup unsafe: deleted=%v marked=%v count=%d err=%v", store.deleted, marked, count, err)
	}
}

func TestAICleanupRetainsRetryMetadataOnDeleteOrReferenceLookupFailure(t *testing.T) {
	now := time.Now().UTC()
	row := aiPrivateObject{AuthorID: 1, SeriesID: 2, EpisodeID: 3, PayloadRef: "ai-private/u1/s2/e3/old.bin", CreatedAt: now.Add(-48 * time.Hour)}
	for _, lookupFailure := range []bool{false, true} {
		store := &aiCleanupStore{fail: !lookupFailure}
		marked := false
		_, err := cleanupAIPrivateObjects(context.Background(), store, []aiPrivateObject{row}, now, func(context.Context, string) (bool, error) {
			if lookupFailure {
				return false, errors.New("database offline")
			}
			return false, nil
		}, func(context.Context, aiPrivateObject) error { marked = true; return nil })
		if err == nil || marked || len(store.deleted) != 0 {
			t.Fatal("cleanup failure lost retry metadata")
		}
	}
}
