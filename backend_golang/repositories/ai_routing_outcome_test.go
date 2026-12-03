package repositories

import (
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"gorm.io/gorm/clause"
)

func requireRoutingCounter(t *testing.T, updates map[string]any, field, sql string, amount any) {
	t.Helper()
	expr, ok := updates[field].(clause.Expr)
	if !ok || expr.SQL != sql || len(expr.Vars) != 1 || expr.Vars[0] != amount {
		t.Fatalf("%s has incorrect counter update: %#v", field, updates[field])
	}
}

func TestAIRoutingReadyWithoutUsableOutputCountsFailureAndConsumedTokens(t *testing.T) {
	now := time.Now().UTC()
	for _, code := range []string{"incomplete_output", "provider_refused"} {
		t.Run(code, func(t *testing.T) {
			updates := airoutingOutcomeUpdates(aiauthor.RouteOutcome{State: "ready", Code: code, InputTokens: 918, OutputTokens: 6000}, now)
			if updates["status"] != "ready" || updates["last_code"] != code || updates["cooldown_until"] != nil {
				t.Fatal("request failure disabled a valid credential or lost its safe cause")
			}
			if updates["last_failure_at"] != now || updates["last_success_at"] != nil || updates["successes"] != nil {
				t.Fatal("unusable output was reported as successful")
			}
			requireRoutingCounter(t, updates, "input_tokens", "input_tokens + ?", 918)
			requireRoutingCounter(t, updates, "output_tokens", "output_tokens + ?", 6000)
			for _, field := range []string{"failures", "consecutive_failures"} {
				expr, ok := updates[field].(clause.Expr)
				if !ok || expr.SQL != field+" + 1" || len(expr.Vars) != 0 {
					t.Fatalf("%s does not count the failed request", field)
				}
			}
		})
	}
	accepted := airoutingOutcomeUpdates(aiauthor.RouteOutcome{State: "ready", InputTokens: 21, OutputTokens: 13}, now)
	if accepted["last_success_at"] != now || accepted["last_failure_at"] != nil || accepted["failures"] != nil || accepted["consecutive_failures"] != 0 {
		t.Fatal("usable output no longer records success")
	}
	if success, ok := accepted["successes"].(clause.Expr); !ok || success.SQL != "successes + 1" {
		t.Fatal("usable output does not increment successes")
	}
}

func TestAIRoutingSafeOutcomeCodesMatchCredentialHealth(t *testing.T) {
	for _, test := range []struct{ state, code string }{
		{"ready", "incomplete_output"}, {"ready", "provider_refused"},
		{"invalid", "invalid_credential"}, {"forbidden", "permission_denied"},
		{"unsupported", "invalid_configuration"}, {"unsupported", "capability_mismatch"},
		{"unsupported", "unsupported_configuration"}, {"unsupported", "redirect_rejected"},
		{"unsupported", "probe_invalid_output"}, {"provider_error", "connection_failed"},
		{"provider_error", "invalid_output"}, {"unknown_result", "ambiguous_result"},
		{"cancelled", "request_cancelled"}, {"rate_limited", "rate_limited"}, {"quota_exhausted", "quota_exhausted"},
	} {
		updates := airoutingOutcomeUpdates(aiauthor.RouteOutcome{State: test.state, Code: test.code}, time.Now().UTC())
		if updates["status"] != test.state || updates["last_code"] != test.code {
			t.Fatalf("safe classification %s/%s was lost", test.state, test.code)
		}
		for _, unsafe := range []string{"untrusted-provider-secret-text", "ready", "provider_refused"} {
			if unsafe == test.state || unsafe == test.code || (test.state == "ready" && unsafe == "provider_refused") {
				continue
			}
			updates := airoutingOutcomeUpdates(aiauthor.RouteOutcome{State: test.state, Code: unsafe}, time.Now().UTC())
			if updates["last_code"] != test.state {
				t.Fatalf("mismatched or arbitrary diagnostic accepted for %s", test.state)
			}
		}
	}
	unknown := airoutingOutcomeUpdates(aiauthor.RouteOutcome{State: "untrusted-state", Code: "invalid_output"}, time.Now().UTC())
	if unknown["status"] != "provider_error" || unknown["last_code"] != "provider_error" {
		t.Fatal("unknown health state was not normalized")
	}
}

func TestAIRoutingFailureTokensAreCountedWithoutNegativeUsage(t *testing.T) {
	for _, state := range []string{"provider_error", "unknown_result", "cancelled", "rate_limited"} {
		updates := airoutingOutcomeUpdates(aiauthor.RouteOutcome{State: state, InputTokens: 23, OutputTokens: -7}, time.Now().UTC())
		requireRoutingCounter(t, updates, "input_tokens", "input_tokens + ?", 23)
		requireRoutingCounter(t, updates, "output_tokens", "output_tokens + ?", 0)
	}
}

func TestAIRoutingParallelOutputFailurePreservesNewerObservation(t *testing.T) {
	now := time.Now().UTC()
	observed := now.Add(-time.Second)
	started := now.Add(-2 * time.Second)
	for _, code := range []string{"incomplete_output", "provider_refused"} {
		key := models.AIProviderCredential{Status: "ready", LastCode: code, LastFailureAt: &observed}
		updates := airoutingFinishUpdates(aiauthor.RouteOutcome{State: "invalid", Code: "invalid_credential", InputTokens: 4}, now, started, key)
		if updates["status"] != key.Status || updates["last_code"] != code || updates["last_failure_at"] != nil || updates["consecutive_failures"] != nil {
			t.Fatal("older authentication failure poisoned a newer valid credential response")
		}
		if updates["failures"] == nil {
			t.Fatal("old request accounting was discarded")
		}
		requireRoutingCounter(t, updates, "input_tokens", "input_tokens + ?", 4)

		key = models.AIProviderCredential{Status: "ready", LastCode: "ready", LastSuccessAt: &observed}
		updates = airoutingFinishUpdates(aiauthor.RouteOutcome{State: "ready", Code: code}, now, started, key)
		if updates["status"] != "ready" || updates["last_code"] != "ready" || updates["last_failure_at"] != nil || updates["consecutive_failures"] != nil || updates["failures"] == nil {
			t.Fatal("older unusable output replaced a newer usable result")
		}

		cooldown := now.Add(time.Minute)
		key = models.AIProviderCredential{Status: "rate_limited", LastCode: "rate_limited", LastFailureAt: &observed, CooldownUntil: &cooldown}
		updates = airoutingFinishUpdates(aiauthor.RouteOutcome{State: "ready", Code: code}, now, started, key)
		if updates["status"] != key.Status || updates["last_code"] != key.LastCode || updates["cooldown_until"] != key.CooldownUntil || updates["failures"] == nil {
			t.Fatal("older output failure cleared a newer provider cooldown")
		}
	}
}

func TestAIRoutingPostgresOutputAccountingIsIdempotentAndKeepsValidKeyEligible(t *testing.T) {
	fixture := ownedRoutingPostgres(t)
	input, output := int64(0), int64(0)
	for index, code := range []string{"incomplete_output", "provider_refused", "ready"} {
		lease := routingPGAcquire(t, fixture)
		outcome := aiauthor.RouteOutcome{State: "ready", Code: code, InputTokens: 11 + index, OutputTokens: 6000 + index}
		input += int64(outcome.InputTokens)
		output += int64(outcome.OutputTokens)
		routingPGFinish(t, fixture, lease, outcome)
		// A worker may submit Finish again after an uncertain acknowledgement.
		// The stored lease must protect every statistic, not just key health.
		routingPGFinish(t, fixture, lease, outcome)
		key := routingPGKey(t, fixture)
		expectedSuccess, expectedFailure := int64(0), int64(index+1)
		if code == "ready" {
			expectedSuccess, expectedFailure = 1, 2
		}
		if key.Status != "ready" || key.LastCode != code || key.CooldownUntil != nil || key.TotalRequests != int64(index+1) ||
			key.Successes != expectedSuccess || key.Failures != expectedFailure || key.InputTokens != input || key.OutputTokens != output {
			t.Fatalf("persisted %s request accounting or credential eligibility is incorrect", code)
		}
		if key.LastFailureAt == nil || (code != "ready" && (key.LastSuccessAt != nil || key.ConsecutiveFailures != index+1)) ||
			(code == "ready" && (key.LastSuccessAt == nil || key.ConsecutiveFailures != 0)) {
			t.Fatal("success/failure timestamps or streak misrepresent usable output")
		}
	}
}
