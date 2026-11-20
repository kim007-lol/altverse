package aiauthor

import (
	"errors"
	"io"
	"net/http"
	"strings"
	"testing"
	"time"
)

func TestRoutingHTTPFailureGatewayClassification(t *testing.T) {
	for _, tc := range []struct {
		name, body, state, code string
		status                  int
		retry                   bool
	}{
		{"daily free quota", `{"error":{"code":"daily_limit_free"}}`, "quota_exhausted", "quota_exhausted", 429, true},
		{"daily quota type", `{"error":{"type":"daily_limit_free"}}`, "quota_exhausted", "quota_exhausted", 429, true},
		{"ordinary rate limit", `{"error":{"code":"rate_limit_exceeded"}}`, "rate_limited", "rate_limited", 429, true},
		{"quota named only in message", `{"error":{"code":"rate_limit_exceeded","message":"daily_limit_free"}}`, "rate_limited", "rate_limited", 429, true},
		{"unknown daily suffix", `{"error":{"code":"not_daily_limit_free"}}`, "rate_limited", "rate_limited", 429, true},
		{"client restricted", `{"error":{"code":"client_not_allowed"}}`, "forbidden", "permission_denied", 403, true},
		{"chat protocol disabled", `{"error":{"code":"chat_completions_disabled"}}`, "unsupported", "unsupported_configuration", 400, true},
		{"server busy mentions daily", `{"error":{"code":"models_busy","message":"daily traffic is high"}}`, "provider_error", "provider_error", 503, false},
		{"server failure has quota code", `{"error":{"code":"insufficient_quota"}}`, "provider_error", "provider_error", 503, false},
		{"server failure mentions balance", `{"error":{"message":"credit balance is too low"}}`, "provider_error", "provider_error", 502, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			err := routingHTTPFailure(&http.Response{StatusCode: tc.status, Header: make(http.Header), Body: io.NopCloser(strings.NewReader(tc.body))})
			var failure *routingFailure
			if !errors.As(err, &failure) {
				t.Fatal("routing failure missing")
			}
			if failure.outcome.State != tc.state || failure.outcome.Code != tc.code || failure.retry != tc.retry || failure.outcome.HTTPStatus != tc.status {
				t.Fatalf("classification = %#v, retry=%v; want state=%s code=%s retry=%v", failure.outcome, failure.retry, tc.state, tc.code, tc.retry)
			}
			if strings.Contains(err.Error(), "daily_limit_free") || strings.Contains(err.Error(), "credit balance") || strings.Contains(err.Error(), "client_not_allowed") {
				t.Fatal("provider diagnostic escaped fixed error boundary")
			}
		})
	}
}

func TestRoutingHTTPFailureDailyQuotaRecoveryHint(t *testing.T) {
	before := time.Now().UTC()
	err := routingHTTPFailure(&http.Response{
		StatusCode: 429,
		Header:     http.Header{"Retry-After": []string{"7200"}},
		Body:       io.NopCloser(strings.NewReader(`{"error":{"code":"daily_limit_free","message":"private-fixture-provider-detail"}}`)),
	})
	out := RoutingOutcome(GenerateResult{}, err)
	if out.State != "quota_exhausted" || !errors.Is(err, ErrRateLimited) {
		t.Fatalf("daily quota not separated from temporary rate limit: %#v", out)
	}
	if out.RetryAt.Before(before.Add(2*time.Hour)) || out.RetryAt.After(time.Now().UTC().Add(2*time.Hour)) {
		t.Fatal("provider retry hint ignored")
	}
	if strings.Contains(err.Error(), "private-fixture") {
		t.Fatal("private upstream detail escaped")
	}
}

func TestRoutingHTTPFailureDailyQuotaDefaultIsConservativeBackoff(t *testing.T) {
	before := time.Now().UTC()
	err := routingHTTPFailure(&http.Response{
		StatusCode: 429,
		Header:     make(http.Header),
		Body:       io.NopCloser(strings.NewReader(`{"error":{"code":"daily_limit_free"}}`)),
	})
	out := RoutingOutcome(GenerateResult{}, err)
	if out.RetryAt.Before(before.Add(24*time.Hour)) || out.RetryAt.After(time.Now().UTC().Add(24*time.Hour)) {
		t.Fatal("quota fallback must back off for 24h without guessing the provider reset timezone")
	}
}
