package services

import (
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/repositories"
	"context"
)

type aiSourceIdentity struct {
	EpisodeID  uint64
	SourceHash string
}

func aiStateSourceHash(entries []map[string]any) string {
	sources := []aiSourceIdentity{}
	for _, entry := range entries {
		id, ok := entry["episode_id"].(uint64)
		hash, valid := entry["source_hash"].(string)
		if !ok || !valid {
			return ""
		}
		sources = append(sources, aiSourceIdentity{id, hash})
	}
	hash, _ := aiauthor.Fingerprint(sources)
	return hash
}

// Context identity includes every earlier actual source, not just the current
// episode or a cached memory revision. Storage reads happen outside DB locks;
// transactional DB guards subsequently protect the immutable source pointers.
func (s *AIStudioService) contextSources(ctx context.Context, author, series uint64, number float64) (string, []repositories.AISourceGuard, error) {
	observations, err := s.earlierObservations(ctx, author, series, number)
	if err != nil {
		return "", nil, err
	}
	sources := []aiSourceIdentity{}
	guards := []repositories.AISourceGuard{}
	for _, observed := range observations {
		sources = append(sources, aiSourceIdentity{observed.Episode.ID, aiSourceFingerprint(observed.Snapshot, observed.Extraction)})
		guards = append(guards, repositories.AISourceGuard{EpisodeID: observed.Episode.ID, DatabaseFingerprint: observed.Snapshot.Fingerprint()})
	}
	hash, err := aiauthor.Fingerprint(sources)
	return hash, guards, err
}
