package services

import (
	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"context"
	"errors"
	"gorm.io/gorm"
	"time"
)

const aiDigestPromptVersion = "digest-1"

func aiDigestIdentity(sourceID uint64, sourceHash string, attachments []string, imageLimit int) string {
	hash, _ := aiauthor.Fingerprint(struct {
		SourceID                      uint64
		SourceHash, Extractor, Prompt string
		Attachments                   []string
		ImageLimit                    int
	}{sourceID, sourceHash, aiauthor.ExtractorVersion, aiDigestPromptVersion, attachments, imageLimit})
	return hash
}

func (s *AIStudioService) reuseDigest(ctx context.Context, job *models.AIJob, sourceID uint64, sourceHash, sourceDB string) (map[string]any, bool, error) {
	cached, err := s.repo.DigestCache(ctx, job.AuthorID, job.SeriesID, job.DigestHash)
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, false, nil
	}
	if err != nil {
		return nil, false, err
	}
	var result map[string]any
	if err := s.getJSON(ctx, aiScope(job.AuthorID, job.SeriesID, cached.EpisodeID), cached.ResultRef, &result); err != nil {
		return nil, false, err
	}
	if result["source_hash"] != sourceHash {
		return nil, false, aiConflict()
	}
	// Re-read actual immutable content after object-store IO, then guard the
	// source database pointers again inside the insertion transaction.
	fresh, err := s.owned(ctx, job.AuthorID, sourceID)
	if err != nil {
		return nil, false, err
	}
	ex, _, err := s.native(ctx, fresh)
	if err != nil || fresh.Series.ID != job.SeriesID || aiSourceFingerprint(fresh, ex) != sourceHash {
		return nil, false, aiConflict()
	}
	result["cached"] = true
	ref, err := s.putJSON(ctx, aiScope(job.AuthorID, job.SeriesID, job.EpisodeID), result)
	if err != nil {
		return nil, false, err
	}
	now := time.Now().UTC()
	job.Status, job.ResultRef, job.Model, job.FinishedAt = "succeeded", ref, cached.Model, &now
	stored, err := s.repo.ReuseDigest(ctx, job, cached.ID, sourceID, sourceDB)
	if err != nil {
		// An ambiguous commit must never delete a potentially live snapshot.
		return nil, false, aiConflict()
	}
	if stored.ID != job.ID {
		value, err := s.Job(ctx, job.AuthorID, job.EpisodeID, stored.ID)
		return value, true, err
	}
	return map[string]any{"job": aiPublicJob(stored, result)}, true, nil
}
