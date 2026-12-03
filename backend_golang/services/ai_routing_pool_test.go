package services

import (
	"encoding/json"
	"reflect"
	"strings"
	"testing"
	"time"

	"aureader/backend/models"
)

func TestAIRoutingPublicKeyRetainsPausedHealth(t *testing.T) {
	for _, status := range []string{"ready", "rate_limited", "quota_exhausted", "invalid", "forbidden", "unsupported", "provider_error", "unknown_result", "cancelled", "unknown"} {
		t.Run(status, func(t *testing.T) {
			key := publicAIRoutingKey(models.AIProviderCredential{Enabled: false, Status: status}, 0)
			if key.Status != "disabled" || key.HealthStatus != status {
				t.Fatalf("paused key status=%q health=%q, want disabled/%s", key.Status, key.HealthStatus, status)
			}
		})
	}
}

func TestAIRoutingPublicKeySanitizesHealthBeforePause(t *testing.T) {
	const untrusted = "fictional-secret-provider-payload"
	for _, enabled := range []bool{false, true} {
		key := publicAIRoutingKey(models.AIProviderCredential{Enabled: enabled, Status: untrusted, LastCode: untrusted}, 0)
		if key.HealthStatus != "provider_error" {
			t.Fatalf("health=%q, want provider_error", key.HealthStatus)
		}
		raw, err := json.Marshal(key)
		if err != nil || strings.Contains(string(raw), untrusted) {
			t.Fatal("public health exposed raw stored diagnostics")
		}
	}
}

func TestAIRoutingPublicKeyKeepsSafeOutcomeSeparateFromReadyHealth(t *testing.T) {
	for _, code := range []string{"incomplete_output", "provider_refused"} {
		key := publicAIRoutingKey(models.AIProviderCredential{Enabled: true, Status: "ready", LastCode: code}, 0)
		if key.Status != "ready" || key.HealthStatus != "ready" || key.LastCode != code || strings.Contains(key.StatusMessage, "Berhasil") {
			t.Fatalf("last nonusable outcome misrepresented: %+v", key)
		}
	}
	key := publicAIRoutingKey(models.AIProviderCredential{Enabled: true, Status: "ready", LastCode: "secret-provider-detail"}, 0)
	if key.LastCode != "" {
		t.Fatal("unknown stored diagnostics entered the Admin projection")
	}
}

func TestAIRoutingPublicKeyTreatsStoredDisabledAsUnverifiedHealth(t *testing.T) {
	for _, enabled := range []bool{false, true} {
		key := publicAIRoutingKey(models.AIProviderCredential{Enabled: enabled, Status: "disabled", MaxConcurrent: 1}, 0)
		if key.HealthStatus != "provider_error" {
			t.Errorf("enabled=%t: health=%q, want provider_error", enabled, key.HealthStatus)
		}
		wantStatus := "disabled"
		if enabled {
			wantStatus = "provider_error"
		}
		if key.Status != wantStatus {
			t.Errorf("enabled=%t: status=%q, want %q", enabled, key.Status, wantStatus)
		}
	}
}

func TestAIRoutingPoolClassifiesAvailability(t *testing.T) {
	now := time.Date(2026, time.November, 20, 12, 0, 0, 0, time.UTC)
	future, later, past, zero := now.Add(time.Minute), now.Add(2*time.Minute), now.Add(-time.Second), time.Time{}
	key := func(health string, cooldown *time.Time) AIRoutingKeyView {
		return AIRoutingKeyView{Enabled: true, Status: health, HealthStatus: health, MaxConcurrent: 2, CooldownUntil: cooldown}
	}
	provider := func(vision bool, keys ...AIRoutingKeyView) AIRoutingProviderView {
		return AIRoutingProviderView{Enabled: true, SupportsVision: vision, MaxOutputTokens: 6000, Keys: keys}
	}
	disabledKey := key("invalid", &future)
	disabledKey.Enabled = false
	disabledKey.Status = "disabled"
	busyKey := key("ready", nil)
	busyKey.InFlight = 2
	pausedProvider := provider(true, key("ready", nil), key("rate_limited", &future))
	pausedProvider.Enabled = false
	tooSmall := provider(true, key("ready", nil))
	tooSmall.MaxOutputTokens = 63
	tests := []struct {
		name      string
		managed   bool
		providers []AIRoutingProviderView
		want      AIRoutingPoolView
	}{
		{name: "legacy availability is unknown", providers: []AIRoutingProviderView{provider(true, key("ready", nil))}, want: AIRoutingPoolView{State: "unconfigured", Reason: "legacy_unmanaged"}},
		{name: "no providers", managed: true, want: AIRoutingPoolView{State: "unconfigured", Reason: "no_keys"}},
		{name: "provider without keys", managed: true, providers: []AIRoutingProviderView{provider(true)}, want: AIRoutingPoolView{State: "unconfigured", Reason: "no_keys"}},
		{name: "all temporary limits", managed: true, providers: []AIRoutingProviderView{provider(true, key("rate_limited", &later), key("rate_limited", &future))}, want: AIRoutingPoolView{State: "limited", Reason: "rate_limited", WaitingKeys: 2, NextRetryAt: &future}},
		{name: "all quota exhausted", managed: true, providers: []AIRoutingProviderView{provider(true, key("quota_exhausted", &future), key("quota_exhausted", nil))}, want: AIRoutingPoolView{State: "exhausted", Reason: "quota_exhausted", WaitingKeys: 2, NextRetryAt: &future}},
		{name: "limit without retry evidence", managed: true, providers: []AIRoutingProviderView{provider(false, key("rate_limited", nil))}, want: AIRoutingPoolView{State: "limited", Reason: "rate_limited", WaitingKeys: 1}},
		{name: "zero cooldown is not retry evidence", managed: true, providers: []AIRoutingProviderView{provider(false, key("quota_exhausted", &zero))}, want: AIRoutingPoolView{State: "exhausted", Reason: "quota_exhausted", WaitingKeys: 1}},
		{name: "ready with invalid and forbidden", managed: true, providers: []AIRoutingProviderView{provider(true, key("ready", nil), key("invalid", &future), key("forbidden", &past))}, want: AIRoutingPoolView{State: "degraded", Reason: "partial_availability", EligibleKeys: 1, InvalidKeys: 2, TextEligibleKeys: 1, VisionEligibleKeys: 1}},
		{name: "all busy", managed: true, providers: []AIRoutingProviderView{provider(true, busyKey)}, want: AIRoutingPoolView{State: "busy", Reason: "concurrency_limit", BusyKeys: 1}},
		{name: "busy alongside limited", managed: true, providers: []AIRoutingProviderView{provider(true, busyKey, key("rate_limited", &future))}, want: AIRoutingPoolView{State: "busy", Reason: "concurrency_limit", WaitingKeys: 1, BusyKeys: 1, NextRetryAt: &future}},
		{name: "disabled provider excludes all keys", managed: true, providers: []AIRoutingProviderView{pausedProvider}, want: AIRoutingPoolView{State: "paused", Reason: "operator_paused", DisabledKeys: 2}},
		{name: "disabled key preserves health but excludes retry", managed: true, providers: []AIRoutingProviderView{provider(true, disabledKey)}, want: AIRoutingPoolView{State: "paused", Reason: "operator_paused", DisabledKeys: 1}},
		{name: "disabled peers do not degrade ready pool", managed: true, providers: []AIRoutingProviderView{provider(false, key("ready", nil), disabledKey), pausedProvider}, want: AIRoutingPoolView{State: "ready", Reason: "eligible_keys", EligibleKeys: 1, DisabledKeys: 3, TextEligibleKeys: 1}},
		{name: "expired rate limit permits attempt", managed: true, providers: []AIRoutingProviderView{provider(false, key("rate_limited", &past))}, want: AIRoutingPoolView{State: "ready", Reason: "eligible_keys", EligibleKeys: 1, TextEligibleKeys: 1}},
		{name: "cooldown boundary permits attempt", managed: true, providers: []AIRoutingProviderView{provider(true, key("quota_exhausted", &now))}, want: AIRoutingPoolView{State: "ready", Reason: "eligible_keys", EligibleKeys: 1, TextEligibleKeys: 1, VisionEligibleKeys: 1}},
		{name: "unknown and cancelled can be attempted", managed: true, providers: []AIRoutingProviderView{provider(false, key("unknown", nil), key("cancelled", nil))}, want: AIRoutingPoolView{State: "ready", Reason: "eligible_keys", EligibleKeys: 2, TextEligibleKeys: 2}},
		{name: "retryable provider errors after cooldown", managed: true, providers: []AIRoutingProviderView{provider(true, key("provider_error", &past), key("unknown_result", &past))}, want: AIRoutingPoolView{State: "ready", Reason: "eligible_keys", EligibleKeys: 2, TextEligibleKeys: 2, VisionEligibleKeys: 2}},
		{name: "retryable error waits until future cooldown", managed: true, providers: []AIRoutingProviderView{provider(true, key("provider_error", &future))}, want: AIRoutingPoolView{State: "unavailable", Reason: "mixed_unavailable", WaitingKeys: 1, NextRetryAt: &future}},
		{name: "mixed quota and rate waiting", managed: true, providers: []AIRoutingProviderView{provider(true, key("quota_exhausted", &future), key("rate_limited", &later))}, want: AIRoutingPoolView{State: "unavailable", Reason: "mixed_unavailable", WaitingKeys: 2, NextRetryAt: &future}},
		{name: "all terminal and unsupported", managed: true, providers: []AIRoutingProviderView{provider(true, key("invalid", &future), key("unsupported", &later))}, want: AIRoutingPoolView{State: "unavailable", Reason: "mixed_unavailable", InvalidKeys: 1, UnsupportedKeys: 1}},
		{name: "limit reason reflects remaining viable keys", managed: true, providers: []AIRoutingProviderView{provider(true, key("invalid", &future), key("rate_limited", &later))}, want: AIRoutingPoolView{State: "limited", Reason: "rate_limited", WaitingKeys: 1, InvalidKeys: 1, NextRetryAt: &later}},
		{name: "configured capability counters", managed: true, providers: []AIRoutingProviderView{provider(false, key("ready", nil)), provider(true, key("unknown", nil))}, want: AIRoutingPoolView{State: "ready", Reason: "eligible_keys", EligibleKeys: 2, TextEligibleKeys: 2, VisionEligibleKeys: 1}},
		{name: "provider token cap cannot route", managed: true, providers: []AIRoutingProviderView{tooSmall}, want: AIRoutingPoolView{State: "unavailable", Reason: "mixed_unavailable", UnsupportedKeys: 1}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got := aiRoutingPool(tt.providers, tt.managed, now)
			if !reflect.DeepEqual(got, tt.want) {
				t.Fatalf("pool=%+v, want %+v", got, tt.want)
			}
		})
	}
}

func TestAIRoutingPoolJSONUsesOnlySafeSummaryFields(t *testing.T) {
	const payload = "fictional-secret-freeform-diagnostic"
	now := time.Date(2026, time.November, 20, 12, 0, 0, 0, time.UTC)
	pool := aiRoutingPool([]AIRoutingProviderView{{Name: payload, Endpoint: payload, Enabled: true, MaxOutputTokens: 6000, Keys: []AIRoutingKeyView{{Label: payload, MaskedKey: payload, StatusMessage: payload, Enabled: true, MaxConcurrent: 1, HealthStatus: "invalid"}}}}, true, now)
	raw, err := json.Marshal(pool)
	if err != nil || strings.Contains(string(raw), payload) {
		t.Fatal("pool reflected untrusted/freeform metadata")
	}
	var fields map[string]json.RawMessage
	if err := json.Unmarshal(raw, &fields); err != nil {
		t.Fatal(err)
	}
	want := []string{"state", "reason", "eligible_keys", "waiting_keys", "busy_keys", "invalid_keys", "disabled_keys", "unsupported_keys", "text_eligible_keys", "vision_eligible_keys", "next_retry_at"}
	if len(fields) != len(want) {
		t.Fatalf("pool has %d fields, want %d", len(fields), len(want))
	}
	for _, name := range want {
		if _, exists := fields[name]; !exists {
			t.Fatalf("missing summary field %q", name)
		}
	}
	if string(fields["next_retry_at"]) != "null" {
		t.Fatal("absent retry time must remain null")
	}
	listJSON, err := json.Marshal(AIRoutingList{Pool: pool})
	if err != nil || !strings.Contains(string(listJSON), `"pool":{`) {
		t.Fatal("list must expose pool summary")
	}
}
