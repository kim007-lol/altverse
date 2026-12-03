package repositories

import (
	"aureader/backend/models"
	"context"
	"database/sql/driver"
	"errors"
	"testing"
	"time"
)

func aiAttachmentIdentityLockSteps() []episodeSQLStep {
	return []episodeSQLStep{
		{pattern: "^BEGIN$"},
		{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(7)}}},
		{pattern: `^SELECT .* FROM "cnt_series" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(1)}}},
		{pattern: `^SELECT .* FROM "cnt_episodes" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(12)}}},
		{pattern: `^SELECT .* FROM "usr_users" WHERE .*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(7)}}},
	}
}

func TestAIAttachmentRetryReusesOpaqueIDBeforeCountingSlots(t *testing.T) {
	steps := aiAttachmentIdentityLockSteps()
	steps = append(steps, episodeSQLStep{pattern: `^SELECT .* FROM "ai_private_attachments" WHERE`, columns: []string{"id", "series_id", "episode_id", "content_hash", "payload_ref", "expires_at"}, values: [][]driver.Value{{"same-opaque-id", int64(1), int64(12), "bytes", "private-ref", time.Now().Add(time.Hour)}}}, episodeSQLStep{pattern: "^COMMIT$"})
	a := &models.AIAttachment{ID: "new-unused-id", AuthorID: 7, SeriesID: 1, EpisodeID: 12, RequestID: "same-upload", ContentHash: "bytes"}
	if err := NewAIStudioRepository(episodeTestDB(t, steps...)).ReserveAttachment(context.Background(), a); err != nil || a.ID != "same-opaque-id" || a.PayloadRef != "private-ref" {
		t.Fatalf("retry consumed a new slot: %+v %v", a, err)
	}
}

func TestAIAttachmentRetryRejectsDifferentBytesAndExpiredReservation(t *testing.T) {
	for _, expired := range []bool{false, true} {
		hash, until, expected := "other-bytes", time.Now().Add(time.Hour), ErrAIConflict
		if expired {
			hash, until, expected = "bytes", time.Now().Add(-time.Second), ErrAIAttachmentExpired
		}
		steps := aiAttachmentIdentityLockSteps()
		steps = append(steps, episodeSQLStep{pattern: `^SELECT .* FROM "ai_private_attachments" WHERE`, columns: []string{"id", "series_id", "episode_id", "content_hash", "expires_at"}, values: [][]driver.Value{{"same-id", int64(1), int64(12), hash, until}}}, episodeSQLStep{pattern: "^ROLLBACK$"})
		err := NewAIStudioRepository(episodeTestDB(t, steps...)).ReserveAttachment(context.Background(), &models.AIAttachment{AuthorID: 7, SeriesID: 1, EpisodeID: 12, RequestID: "same-upload", ContentHash: "bytes"})
		if !errors.Is(err, expected) {
			t.Fatalf("expired=%v upload identity accepted: %v", expired, err)
		}
	}
}

func TestAIAttachmentConcurrentAdmissionChecksAccountAndEpisodeSlots(t *testing.T) {
	for _, counts := range [][2]int64{{20, 0}, {0, 5}} {
		steps := aiAttachmentIdentityLockSteps()
		steps = append(steps,
			episodeSQLStep{pattern: `^SELECT count\(\*\) FROM "ai_private_attachments" WHERE`, columns: []string{"count"}, values: [][]driver.Value{{counts[0]}}},
			episodeSQLStep{pattern: `^SELECT count\(\*\) FROM "ai_private_attachments" WHERE`, columns: []string{"count"}, values: [][]driver.Value{{counts[1]}}},
			episodeSQLStep{pattern: "^ROLLBACK$"},
		)
		err := NewAIStudioRepository(episodeTestDB(t, steps...)).ReserveAttachment(context.Background(), &models.AIAttachment{AuthorID: 7, SeriesID: 1, EpisodeID: 12})
		if !errors.Is(err, ErrAIQuota) {
			t.Fatalf("screenshot slot limit escaped: %v", err)
		}
	}
}
