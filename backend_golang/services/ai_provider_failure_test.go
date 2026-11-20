package services

import (
	"errors"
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
		{errors.New("sensitive-upstream-canary"), "invalid_output"},
	} {
		code, message := aiProviderFailure(tc.err)
		if code != tc.code || strings.Contains(message, "sensitive-upstream-canary") || strings.TrimSpace(message) == "" {
			t.Fatal("incorrect or unsafe provider error", code, message)
		}
	}
}
