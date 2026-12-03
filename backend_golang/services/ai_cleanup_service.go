package services

import (
	"context"
	"errors"
	"strings"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"gorm.io/gorm/clause"
)

// Registry writes precede pointer publication. A 24h grace period protects
// in-flight writes; the live-reference query protects durable jobs and undo.
type aiPrivateObject struct {
	PayloadRef                    string `gorm:"primaryKey"`
	AuthorID, SeriesID, EpisodeID uint64
	CreatedAt                     time.Time
}

func (aiPrivateObject) TableName() string { return "ai_private_objects" }

func (s *AIStudioService) putTrackedPrivate(ctx context.Context, scope aiauthor.Scope, data []byte) (string, error) {
	if tracked, ok := s.private.(interface {
		PutTracked(context.Context, aiauthor.Scope, []byte, func(string) error) (string, error)
	}); ok {
		return tracked.PutTracked(ctx, scope, data, func(ref string) error { return s.trackPrivateObject(ctx, scope, ref) })
	}
	ref, err := s.private.Put(ctx, scope, data)
	if err == nil {
		err = s.trackPrivateObject(ctx, scope, ref)
	}
	return ref, err
}

func (s *AIStudioService) trackPrivateObject(ctx context.Context, scope aiauthor.Scope, ref string) error {
	if s == nil || s.repo == nil || !validAICleanupRef(scope, ref) {
		return aiauthor.ErrPrivateObject
	}
	return s.repo.DB().WithContext(ctx).Clauses(clause.OnConflict{DoNothing: true}).Create(&aiPrivateObject{PayloadRef: ref, AuthorID: scope.AuthorID, SeriesID: scope.SeriesID, EpisodeID: scope.EpisodeID, CreatedAt: time.Now().UTC()}).Error
}
func validAICleanupRef(scope aiauthor.Scope, ref string) bool {
	return scope.AuthorID > 0 && scope.SeriesID > 0 && strings.HasPrefix(ref, scope.Prefix()) && strings.HasSuffix(ref, ".bin") && !strings.Contains(ref, "..") && !strings.ContainsAny(ref, "%\\?#:\x00\r\n")
}

func cleanupAIPrivateObjects(ctx context.Context, store AIPrivateObjectStore, rows []aiPrivateObject, now time.Time, referenced func(context.Context, string) (bool, error), mark func(context.Context, aiPrivateObject) error) (int, error) {
	deleted := 0
	var failures []error
	for _, row := range rows {
		if ctx.Err() != nil {
			return deleted, ctx.Err()
		}
		scope := aiScope(row.AuthorID, row.SeriesID, row.EpisodeID)
		if row.CreatedAt.After(now.Add(-24*time.Hour)) || !validAICleanupRef(scope, row.PayloadRef) {
			continue
		}
		live, err := referenced(ctx, row.PayloadRef)
		if err != nil {
			failures = append(failures, err)
			continue
		}
		if live {
			continue
		}
		if err = store.Delete(ctx, scope, row.PayloadRef); err != nil {
			failures = append(failures, err)
			continue
		}
		if err = mark(ctx, row); err != nil {
			failures = append(failures, err)
			continue
		}
		deleted++
	}
	return deleted, errors.Join(failures...)
}

// CleanupExpiredAttachments clears one exact row only after object deletion
// succeeds. Failed deletes retain their pointer for the next bounded pass. It
// runs independently of provider readiness and the generative kill switch.
func (s *AIStudioService) CleanupExpiredAttachments(ctx context.Context) error {
	if s == nil || s.repo == nil || s.private == nil {
		return nil
	}
	ctx, cancel := context.WithTimeout(ctx, 20*time.Second)
	defer cancel()
	now := time.Now().UTC()
	var expired []models.AIAttachment
	if err := s.repo.DB().WithContext(ctx).Where("expires_at <= ?", now).Order("expires_at ASC").Limit(50).Find(&expired).Error; err != nil {
		return err
	}
	var failures []error
	for _, row := range expired {
		if row.PayloadRef == "" {
			// Expired admission placeholders have no object. Delete only this
			// exact expired ID; failed/crashed upload capacity is reclaimed.
			q := s.repo.DB().WithContext(ctx).Where("id = ? AND author_id = ? AND payload_ref = '' AND expires_at <= ?", row.ID, row.AuthorID, now).Delete(&models.AIAttachment{})
			if q.Error != nil {
				failures = append(failures, q.Error)
			}
			continue
		}
		if err := s.private.Delete(ctx, aiScope(row.AuthorID, row.SeriesID, row.EpisodeID), row.PayloadRef); err != nil {
			failures = append(failures, err)
			continue
		}
		q := s.repo.DB().WithContext(ctx).Model(&models.AIAttachment{}).Where("id = ? AND author_id = ? AND payload_ref = ? AND expires_at <= ?", row.ID, row.AuthorID, row.PayloadRef, now).Update("payload_ref", "")
		if q.Error != nil {
			failures = append(failures, q.Error)
		}
	}
	var objects []aiPrivateObject
	// Filter live objects before LIMIT, so a batch of old permanent memories
	// cannot starve cleanup of later orphaned snapshots.
	const orphanFilter = `created_at <= ? AND NOT EXISTS(SELECT 1 FROM ai_series_memories WHERE payload_ref=ai_private_objects.payload_ref) AND NOT EXISTS(SELECT 1 FROM ai_episode_memories WHERE payload_ref=ai_private_objects.payload_ref) AND NOT EXISTS(SELECT 1 FROM ai_episode_sessions WHERE payload_ref=ai_private_objects.payload_ref) AND NOT EXISTS(SELECT 1 FROM ai_generation_logs WHERE input_ref=ai_private_objects.payload_ref OR result_ref=ai_private_objects.payload_ref) AND NOT EXISTS(SELECT 1 FROM ai_draft_applies WHERE before_ref=ai_private_objects.payload_ref) AND NOT EXISTS(SELECT 1 FROM ai_private_attachments WHERE payload_ref=ai_private_objects.payload_ref)`
	if err := s.repo.DB().WithContext(ctx).Where(orphanFilter, now.Add(-24*time.Hour)).Order("created_at ASC, payload_ref ASC").Limit(100).Find(&objects).Error; err != nil {
		return errors.Join(append(failures, err)...)
	}
	referenced := func(ctx context.Context, ref string) (bool, error) {
		var live bool
		err := s.repo.DB().WithContext(ctx).Raw(`SELECT EXISTS(SELECT 1 FROM ai_series_memories WHERE payload_ref=?) OR EXISTS(SELECT 1 FROM ai_episode_memories WHERE payload_ref=?) OR EXISTS(SELECT 1 FROM ai_episode_sessions WHERE payload_ref=?) OR EXISTS(SELECT 1 FROM ai_generation_logs WHERE input_ref=? OR result_ref=?) OR EXISTS(SELECT 1 FROM ai_draft_applies WHERE before_ref=?) OR EXISTS(SELECT 1 FROM ai_private_attachments WHERE payload_ref=?)`, ref, ref, ref, ref, ref, ref, ref).Scan(&live).Error
		return live, err
	}
	mark := func(ctx context.Context, row aiPrivateObject) error {
		return s.repo.DB().WithContext(ctx).Where("payload_ref = ? AND author_id = ? AND series_id = ? AND episode_id = ?", row.PayloadRef, row.AuthorID, row.SeriesID, row.EpisodeID).Delete(&aiPrivateObject{}).Error
	}
	_, err := cleanupAIPrivateObjects(ctx, s.private, objects, now, referenced, mark)
	return errors.Join(append(failures, err)...)
}
