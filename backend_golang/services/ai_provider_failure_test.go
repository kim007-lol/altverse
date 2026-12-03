package services

import (
	"errors"
	"fmt"
	"strings"
	"testing"

	"aureader/backend/pkg/aiauthor"
)

func TestAIProviderFailureUsesSafeUserFacingMessages(t *testing.T) {
	for _, tc := range []struct {
		err  error
		code string
	}{
		{aiauthor.ErrRoutingUnavailable, "provider_timeout"},
		{aiauthor.ErrRateLimited, "provider_timeout"},
		{aiauthor.ErrTimeout, "provider_timeout"},
		{aiauthor.ErrRefused, "provider_refused"},
		{aiauthor.ErrUnavailable, "provider_unconfigured"},
		{aiauthor.ErrIncomplete, "incomplete_output"},
		{fmt.Errorf("sensitive-upstream-canary: %w", aiauthor.ErrIncomplete), "incomplete_output"},
		{errors.New("sensitive-upstream-canary"), "invalid_output"},
	} {
		code, message := aiProviderFailure(tc.err)
		if code != tc.code || strings.Contains(message, "sensitive-upstream-canary") || strings.TrimSpace(message) == "" {
			t.Fatal("incorrect or unsafe provider error", code, message)
		}
	}
}

func TestAIIncompleteOutputExplainsUnchangedDraftWithoutInternalDetails(t *testing.T) {
	code, message := aiProviderFailure(aiauthor.ErrIncomplete)
	if code != "incomplete_output" || !strings.Contains(message, "terhenti sebelum selesai") ||
		!strings.Contains(message, "Drafmu belum diubah") || !strings.Contains(message, "lebih singkat") {
		t.Fatal("incomplete output lacks an actionable, safe explanation")
	}
	for _, internal := range []string{"token", "provider", "model", "6000", "API"} {
		if strings.Contains(message, internal) {
			t.Fatal("incomplete output message leaks internal implementation")
		}
	}
}
