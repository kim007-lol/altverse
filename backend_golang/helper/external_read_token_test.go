package helper

import (
	"strings"
	"testing"
	"time"

	"aureader/backend/config"
)

func TestExternalReadTokenEnforcesServerElapsedTimeAndScope(t *testing.T) {
	prior := config.App
	config.App = &config.Config{JWTSecret: strings.Repeat("test-secret-", 4)}
	t.Cleanup(func() { config.App = prior })
	now := time.Now().UTC().Truncate(time.Second)
	peer := ExternalReadPeer("203.0.113.7", "test-agent")
	token, err := GenerateExternalReadToken(7, 1, 11, 3, "https://story.pages.dev/part1", peer, now)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := VerifyExternalReadToken(token, 7, 1, 11, 3, "https://story.pages.dev/part1", peer, now.Add(14*time.Second)); err == nil {
		t.Fatal("accepted client event before 15 server seconds")
	}
	if _, err := VerifyExternalReadToken(token, 7, 1, 11, 3, "https://story.pages.dev/part1", peer, now.Add(15*time.Second)); err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct {
		user, episode uint64
		revision      int64
		source, peer  string
	}{
		{8, 11, 3, "https://story.pages.dev/part1", peer},
		{7, 12, 3, "https://story.pages.dev/part1", peer},
		{7, 11, 4, "https://story.pages.dev/part1", peer},
		{7, 11, 3, "https://story.pages.dev/changed", peer},
		{7, 11, 3, "https://story.pages.dev/part1", ExternalReadPeer("203.0.113.8", "test-agent")},
	} {
		if _, err := VerifyExternalReadToken(token, tc.user, 1, tc.episode, tc.revision, tc.source, tc.peer, now.Add(16*time.Second)); err == nil {
			t.Fatalf("scope mismatch accepted: %+v", tc)
		}
	}
	if _, err := VerifyExternalReadToken(token, 7, 1, 11, 3, "https://story.pages.dev/part1", peer, now.Add(16*time.Minute)); err == nil {
		t.Fatal("expired capability accepted")
	}
	if _, err := VerifyExternalReadToken(token+"tamper", 7, 1, 11, 3, "https://story.pages.dev/part1", peer, now.Add(16*time.Second)); err == nil {
		t.Fatal("tampered capability accepted")
	}
}
