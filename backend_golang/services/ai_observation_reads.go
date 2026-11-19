package services

import (
	"context"
	"sync"

	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/repositories"
)

type aiPriorObservation struct {
	Episode    models.Episode
	Snapshot   *repositories.AICanvasSnapshot
	Extraction aiauthor.Extraction
}

// Four concurrent read-only operations bound connection/object-store pressure.
// Results retain the repository's numeric chronological order, not completion
// order. Nothing is cached across authors or revisions.
func aiParallelRead[T any, R any](ctx context.Context, items []T, read func(context.Context, T) (R, error)) ([]R, error) {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	results := make([]R, len(items))
	indices := make(chan int, len(items))
	for i := range items {
		indices <- i
	}
	close(indices)
	var wg sync.WaitGroup
	var first error
	var once sync.Once
	for worker := 0; worker < min(4, len(items)); worker++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for index := range indices {
				if ctx.Err() != nil {
					return
				}
				value, err := read(ctx, items[index])
				if err != nil {
					once.Do(func() { first = err; cancel() })
					return
				}
				results[index] = value
			}
		}()
	}
	wg.Wait()
	if first != nil {
		return nil, first
	}
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	return results, nil
}

func (s *AIStudioService) earlierObservations(ctx context.Context, author, series uint64, number float64) ([]aiPriorObservation, error) {
	episodes, err := s.repo.Earlier(ctx, series, number)
	if err != nil {
		return nil, err
	}
	return aiParallelRead(ctx, episodes, func(ctx context.Context, ep models.Episode) (aiPriorObservation, error) {
		snap, err := s.owned(ctx, author, ep.ID)
		if err != nil {
			return aiPriorObservation{}, err
		}
		if snap.Series.ID != series || snap.Episode.EpisodeNumber >= number {
			return aiPriorObservation{}, aiConflict()
		}
		ex, _, err := s.native(ctx, snap)
		if err != nil {
			return aiPriorObservation{}, err
		}
		return aiPriorObservation{Episode: ep, Snapshot: snap, Extraction: ex}, nil
	})
}
