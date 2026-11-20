package aiauthor

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"strconv"
	"strings"
	"time"
)

type routingFailure struct {
	cause   error
	outcome RouteOutcome
	retry   bool
}

func (e *routingFailure) Error() string { return e.cause.Error() }
func (e *routingFailure) Unwrap() error { return e.cause }

func routingNetworkFailure(ctx context.Context, wrote bool) error {
	state, code, cause, retry := "unknown_result", "ambiguous_result", ErrProvider, false
	if ctx.Err() != nil {
		cause = ErrTimeout
		if ctx.Err() == context.Canceled {
			state, code = "cancelled", "request_cancelled"
		}
	}
	if !wrote && ctx.Err() == nil {
		state, code, retry = "provider_error", "connection_failed", true
	}
	return &routingFailure{cause: cause, retry: retry, outcome: RouteOutcome{State: state, Code: code, RetryAt: time.Now().UTC().Add(30 * time.Second)}}
}

func routingHTTPFailure(response *http.Response) error {
	// Upstream error bodies are read only to match known codes. They are never
	// returned, logged, persisted in health, or forwarded to the caller.
	raw, _ := io.ReadAll(io.LimitReader(response.Body, 64<<10))
	var payload struct {
		Error struct {
			Code    any    `json:"code"`
			Type    string `json:"type"`
			Message string `json:"message"`
			Status  string `json:"status"`
			Details []struct {
				RetryDelay string `json:"retryDelay"`
			} `json:"details"`
		} `json:"error"`
	}
	_ = json.Unmarshal(raw, &payload)
	code, _ := payload.Error.Code.(string)
	known := strings.ToLower(code + " " + payload.Error.Type + " " + payload.Error.Status)
	message := strings.ToLower(payload.Error.Message)
	now := time.Now().UTC()
	out := RouteOutcome{State: "provider_error", Code: "provider_error", HTTPStatus: response.StatusCode, RetryAt: now.Add(30 * time.Second)}
	if strings.Contains(known, "content_policy_violation") || strings.Contains(known, "content_filter") || strings.Contains(known, "safety_violation") {
		return &routingFailure{cause: ErrRefused, outcome: RouteOutcome{State: "ready", Code: "provider_refused", HTTPStatus: response.StatusCode}}
	}
	cause, retry := ErrProvider, false
	dailyQuota := strings.EqualFold(strings.TrimSpace(code), "daily_limit_free") || strings.EqualFold(strings.TrimSpace(payload.Error.Type), "daily_limit_free") || strings.EqualFold(strings.TrimSpace(payload.Error.Status), "daily_limit_free")
	// A 5xx response can follow accepted work. Quota-like diagnostics on those
	// responses must not turn an ambiguous request into a paid automatic retry.
	quota := response.StatusCode == 402 || (response.StatusCode >= 400 && response.StatusCode < 500 && (dailyQuota || strings.Contains(known, "insufficient_quota") || strings.Contains(known, "billing_hard_limit") || strings.Contains(known, "credits_exhausted") || strings.Contains(known, "credit_balance") || strings.Contains(message, "credit balance is too low")))
	if quota {
		out.State, out.Code, out.RetryAt = "quota_exhausted", "quota_exhausted", now.Add(24*time.Hour)
		cause, retry = ErrRateLimited, true
	} else {
		switch response.StatusCode {
		case 401:
			out.State, out.Code, out.RetryAt = "invalid", "invalid_credential", time.Time{}
			retry = true
		case 403:
			out.State, out.Code, out.RetryAt = "forbidden", "permission_denied", time.Time{}
			retry = true
		case 429:
			out.State, out.Code, out.RetryAt = "rate_limited", "rate_limited", now.Add(time.Minute)
			cause, retry = ErrRateLimited, true
		case 400, 404, 405, 422:
			out.State, out.Code, out.RetryAt = "unsupported", "unsupported_configuration", time.Time{}
			retry = true
		case 301, 302, 303, 307, 308:
			out.State, out.Code, out.RetryAt = "unsupported", "redirect_rejected", time.Time{}
			retry = true
		}
	}
	var hinted time.Time
	for _, value := range []string{response.Header.Get("Retry-After"), response.Header.Get("x-ratelimit-reset-requests"), response.Header.Get("x-ratelimit-reset-tokens"), response.Header.Get("anthropic-ratelimit-requests-reset"), response.Header.Get("anthropic-ratelimit-tokens-reset")} {
		if at, ok := routingRetryAt(value, now); ok && at.After(hinted) {
			hinted = at
		}
	}
	for _, detail := range payload.Error.Details {
		if at, ok := routingRetryAt(detail.RetryDelay, now); ok && at.After(hinted) {
			hinted = at
		}
	}
	if !hinted.IsZero() && !out.RetryAt.IsZero() {
		out.RetryAt = hinted
		if out.RetryAt.Before(now.Add(time.Second)) {
			out.RetryAt = now.Add(time.Second)
		}
	}
	return &routingFailure{cause: cause, retry: retry, outcome: out}
}

func routingRetryAt(value string, now time.Time) (time.Time, bool) {
	value = strings.TrimSpace(value)
	if value == "" {
		return time.Time{}, false
	}
	if seconds, err := strconv.ParseUint(value, 10, 64); err == nil {
		if seconds > uint64((time.Duration(1<<63-1))/time.Second) {
			return time.Date(9999, 12, 31, 23, 59, 59, 0, time.UTC), true
		}
		return now.Add(time.Duration(seconds) * time.Second), true
	}
	if duration, err := time.ParseDuration(value); err == nil && duration >= 0 {
		return now.Add(duration), true
	}
	if at, err := http.ParseTime(value); err == nil {
		return at, true
	}
	if at, err := time.Parse(time.RFC3339, value); err == nil {
		return at, true
	}
	return time.Time{}, false
}
func safeProviderRequestID(value, secret string) string {
	if value == "" || len(value) > 128 || (secret != "" && strings.Contains(value, secret)) || !requestIDPattern.MatchString(value) {
		return ""
	}
	return value
}
