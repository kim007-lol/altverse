package services

import (
	"aureader/backend/models"
	"aureader/backend/repositories"
	"context"
	"encoding/json"
	"testing"
)

func TestAIDigestIdentityBindsSourceOrderedScreenshotsAndPolicy(t *testing.T) {
	base := aiDigestIdentity(1, "content", []string{"a", "b"}, 15)
	for _, changed := range []string{
		aiDigestIdentity(2, "content", []string{"a", "b"}, 15),
		aiDigestIdentity(1, "edited", []string{"a", "b"}, 15),
		aiDigestIdentity(1, "content", []string{"b", "a"}, 15),
		aiDigestIdentity(1, "content", []string{"a", "b"}, 5),
	} {
		if changed == base {
			t.Fatal("digest cache reused a different source or image policy")
		}
	}
	if base != aiDigestIdentity(1, "content", []string{"a", "b"}, 15) {
		t.Fatal("request-independent digest identity is unstable")
	}
}

func TestAIDigestCacheUsesActualVisionSamplingLimit(t *testing.T) {
	if aiDigestImageLimit(0) != 15 || aiDigestImageLimit(1) != 1 || aiDigestImageLimit(30) != 15 {
		t.Fatal("digest identity and image sampling disagree about effective policy")
	}
}

func TestAICompileOptionsNeverPromotesDialogueURLIntoMedia(t *testing.T) {
	svc := NewAIStudioService(nil, nil, nil, nil, nil)
	doc := json.RawMessage(`{"phone":{"characters":{}},"script":{"scenes":[{"text":"https://untrusted.example/story.png","image_url":"images/allowed.png"}]}}`)
	opts, err := svc.compileOptions(context.Background(), &repositories.AICanvasSnapshot{Series: models.Series{AuType: "modern"}}, doc, AIStartInput{}, "test")
	if err != nil || opts.AllowedMedia["https://untrusted.example/story.png"] || !opts.AllowedMedia["images/allowed.png"] {
		t.Fatalf("media permission escaped its document slots: %+v %v", opts.AllowedMedia, err)
	}
}

func TestAIPriorSourceHashDetectsEditMembershipAndOrder(t *testing.T) {
	base := aiStateSourceHash([]map[string]any{{"episode_id": uint64(1), "source_hash": "a"}, {"episode_id": uint64(2), "source_hash": "b"}})
	for _, entries := range [][]map[string]any{
		{{"episode_id": uint64(1), "source_hash": "changed"}, {"episode_id": uint64(2), "source_hash": "b"}},
		{{"episode_id": uint64(2), "source_hash": "b"}, {"episode_id": uint64(1), "source_hash": "a"}},
		{{"episode_id": uint64(1), "source_hash": "a"}},
	} {
		if aiStateSourceHash(entries) == base {
			t.Fatal("earlier context source drift remained invisible")
		}
	}
}
