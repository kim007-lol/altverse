package repositories

import (
	"context"
	"database/sql/driver"
	"strings"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
)

func TestAIRoutingEmptyProviderDoesNotDisableLegacyFallback(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"},
		episodeSQLStep{pattern: `SELECT .* FROM "ai_routing_settings" WHERE id = 1.*FOR UPDATE$`, columns: []string{"id", "managed"}, values: [][]driver.Value{{int64(1), false}}},
		episodeSQLStep{pattern: `SELECT count\(\*\) FROM "ai_provider_configs" WHERE deleted_at IS NULL`, columns: []string{"count"}, values: [][]driver.Value{{int64(0)}}},
		episodeSQLStep{pattern: `INSERT INTO "ai_provider_configs" .*RETURNING "id"$`, columns: []string{"id"}, values: [][]driver.Value{{int64(5)}}},
		episodeSQLStep{pattern: "^COMMIT$"})
	if err := NewAIRoutingRepository(db).CreateProvider(context.Background(), &models.AIProviderConfig{Name: "Empty", Kind: "openai_compatible", Model: "model"}); err != nil {
		t.Fatal(err)
	}
}
func TestAIRoutingFirstKeyActivatesStickyManagedPoolAtomically(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"},
		episodeSQLStep{pattern: `SELECT .* FROM "ai_routing_settings" WHERE id = 1.*FOR UPDATE$`, columns: []string{"id", "managed"}, values: [][]driver.Value{{int64(1), false}}},
		episodeSQLStep{pattern: `SELECT .* FROM "ai_provider_configs" WHERE id = .*deleted_at IS NULL.*FOR NO KEY UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(5)}}},
		episodeSQLStep{pattern: `SELECT count\(\*\) FROM "ai_provider_credentials" WHERE deleted_at IS NULL`, columns: []string{"count"}, values: [][]driver.Value{{int64(0)}}},
		episodeSQLStep{pattern: `INSERT INTO "ai_provider_credentials" .*RETURNING "id"$`, columns: []string{"id"}, values: [][]driver.Value{{int64(12)}}},
		episodeSQLStep{pattern: `UPDATE "ai_routing_settings" SET "managed"=.* WHERE id = 1`, check: func(args []driver.NamedValue) {
			if args[0].Value != true {
				t.Error("managed flag not activated")
			}
		}},
		episodeSQLStep{pattern: "^COMMIT$"})
	if err := NewAIRoutingRepository(db).CreateKey(context.Background(), &models.AIProviderCredential{ProviderID: 5, UID: "fixture", Ciphertext: "encrypted-test", KeyHash: "opaque-hmac"}); err != nil {
		t.Fatal(err)
	}
}

func TestAIRoutingAcquireRechecksConcurrencyAfterCredentialLock(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"},
		episodeSQLStep{pattern: `SELECT k\.\* FROM ai_provider_credentials AS k .*FOR UPDATE OF "k" SKIP LOCKED$`, columns: []string{"id", "provider_id", "max_concurrent", "revision"}, values: [][]driver.Value{{int64(12), int64(5), int64(1), int64(1)}}},
		episodeSQLStep{pattern: `SELECT count\(\*\) FROM "ai_routing_leases" WHERE key_id = .*finished_at IS NULL AND expires_at >`, columns: []string{"count"}, values: [][]driver.Value{{int64(1)}}},
		episodeSQLStep{pattern: "^ROLLBACK$"})
	_, err := NewAIRoutingRepository(db).Acquire(context.Background(), aiauthor.RouteRequirements{}, 0, 0)
	if err != aiauthor.ErrNoRoute {
		t.Fatalf("freshly committed lease exceeded key cap: %v", err)
	}
}

func TestAIRoutingAcquirePrefersAnotherProviderWithoutExcludingHealthySiblingKeys(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, episodeSQLStep{pattern: `SELECT k\.\* FROM ai_provider_credentials AS k .*ORDER BY CASE WHEN p.id IN \(\$[0-9]+,\$[0-9]+\) THEN 1 ELSE 0 END, k.last_used_at ASC NULLS FIRST, k.id ASC .*FOR UPDATE OF "k" SKIP LOCKED$`, columns: []string{"id"}, check: func(args []driver.NamedValue) {
		seen := 0
		for _, arg := range args {
			if arg.Value == int64(15) || arg.Value == int64(16) {
				seen++
			}
		}
		if seen != 2 {
			t.Error("provider preference was not parameterized")
		}
	}}, episodeSQLStep{pattern: "^ROLLBACK$"})
	_, err := NewAIRoutingRepository(db).Acquire(context.Background(), aiauthor.RouteRequirements{DeprioritizeProviders: []uint64{15, 16}}, 0, 0)
	if err != aiauthor.ErrNoRoute {
		t.Fatal(err)
	}
}

func routingLeaseRead(finished *time.Time) episodeSQLStep {
	return episodeSQLStep{pattern: `SELECT .* FROM "ai_routing_leases" WHERE token = .*FOR UPDATE$`, columns: []string{"token", "key_id", "provider_id", "key_revision", "provider_revision", "finished_at"}, values: [][]driver.Value{{"lease-1", int64(12), int64(5), int64(1), int64(2), finished}}}
}
func TestAIRoutingFinishStaleProviderCannotPoisonNewConfiguration(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, routingLeaseRead(nil),
		episodeSQLStep{pattern: `UPDATE "ai_routing_leases" SET .* WHERE token = .*finished_at IS NULL`},
		episodeSQLStep{pattern: `SELECT .* FROM "ai_provider_configs" WHERE id = .*revision = .*deleted_at IS NULL.*FOR NO KEY UPDATE$`, columns: []string{"id"}},
		episodeSQLStep{pattern: "^COMMIT$"})
	lease := aiauthor.RouteLease{Token: "lease-1", Candidate: aiauthor.RouteCandidate{ID: 12, ProviderID: 5, Revision: 1, ProviderRevision: 2}}
	if err := NewAIRoutingRepository(db).Finish(context.Background(), lease, aiauthor.RouteOutcome{State: "invalid"}); err != nil {
		t.Fatal(err)
	}
}
func TestAIRoutingFinishPreservesReplacementKeyAndIsIdempotent(t *testing.T) {
	now := time.Now().UTC()
	for _, finished := range []*time.Time{nil, &now} {
		steps := []episodeSQLStep{{pattern: "^BEGIN$"}, routingLeaseRead(finished)}
		if finished == nil {
			steps = append(steps,
				episodeSQLStep{pattern: `UPDATE "ai_routing_leases" SET .* WHERE token = .*finished_at IS NULL`},
				episodeSQLStep{pattern: `SELECT .* FROM "ai_provider_configs" WHERE id = .*revision = .*deleted_at IS NULL.*FOR NO KEY UPDATE$`, columns: []string{"id", "revision"}, values: [][]driver.Value{{int64(5), int64(2)}}},
				episodeSQLStep{pattern: `SELECT .* FROM "ai_provider_credentials" WHERE id = .*provider_id = .*revision = .*deleted_at IS NULL.*FOR UPDATE$`, columns: []string{"id", "revision"}, values: [][]driver.Value{{int64(12), int64(1)}}},
				episodeSQLStep{pattern: `UPDATE "ai_provider_credentials" SET .* WHERE id = .*provider_id = .*revision = .*deleted_at IS NULL`, check: func(args []driver.NamedValue) {
					if args[len(args)-1].Value != int64(1) {
						t.Error("old outcome was not guarded by original key revision")
					}
				}})
		}
		steps = append(steps, episodeSQLStep{pattern: "^COMMIT$"})
		db := episodeTestDB(t, steps...)
		lease := aiauthor.RouteLease{Token: "lease-1", Candidate: aiauthor.RouteCandidate{ID: 12, ProviderID: 5, Revision: 1, ProviderRevision: 2}}
		if err := NewAIRoutingRepository(db).Finish(context.Background(), lease, aiauthor.RouteOutcome{State: "invalid"}); err != nil {
			t.Fatal(err)
		}
	}
}

func TestAIRoutingProviderCannotRetargetStoredCredentials(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"},
		episodeSQLStep{pattern: `SELECT .* FROM "ai_provider_configs" WHERE .*FOR NO KEY UPDATE$`, columns: []string{"id", "kind", "endpoint", "model", "revision"}, values: [][]driver.Value{{int64(5), "openai_compatible", "https://api.example.com/v1/chat/completions", "model", int64(1)}}},
		episodeSQLStep{pattern: `SELECT count\(\*\) FROM "ai_provider_credentials" WHERE provider_id = .*deleted_at IS NULL AND ciphertext <> ''`, columns: []string{"count"}, values: [][]driver.Value{{int64(1)}}}, episodeSQLStep{pattern: "^ROLLBACK$"})
	err := NewAIRoutingRepository(db).UpdateProvider(context.Background(), 5, 1, map[string]any{"kind": "openai_compatible", "endpoint": "https://other.example.com/v1/chat/completions", "model": "model"})
	if err != ErrAIRoutingEndpointBound {
		t.Fatalf("stored keys were allowed to followchangedendpoint: %v", err)
	}
}

func TestAIRoutingParallelSuccessAndCancelCannotClearNewerCooldown(t *testing.T) {
	now := time.Now().UTC()
	failure := now.Add(-time.Second)
	cooldown := now.Add(2 * time.Minute)
	key := models.AIProviderCredential{Status: "rate_limited", LastCode: "rate_limited", LastFailureAt: &failure, CooldownUntil: &cooldown, ConsecutiveFailures: 1}
	for _, state := range []string{"ready", "cancelled"} {
		updates := airoutingFinishUpdates(aiauthor.RouteOutcome{State: state}, now, now.Add(-2*time.Second), key)
		if updates["status"] != "rate_limited" || updates["last_code"] != "rate_limited" || updates["cooldown_until"] != key.CooldownUntil {
			t.Fatal("older outcome cleared newer cooldown")
		}
		if _, ok := updates["consecutive_failures"]; ok {
			t.Fatal("older success resetfailurecount")
		}
	}
	fresh := airoutingFinishUpdates(aiauthor.RouteOutcome{State: "ready"}, now, now, key)
	if fresh["status"] != "ready" || fresh["cooldown_until"] != nil {
		t.Fatal("fresh probe cannotrestorekeyhealth")
	}
}

func TestAIRoutingOldAuthFailureCannotQuarantineNewerSuccessfulKey(t *testing.T) {
	now := time.Now().UTC()
	success := now.Add(-time.Second)
	key := models.AIProviderCredential{Status: "ready", LastCode: "ready", LastSuccessAt: &success}
	updates := airoutingFinishUpdates(aiauthor.RouteOutcome{State: "invalid"}, now, now.Add(-2*time.Second), key)
	if updates["status"] != "ready" {
		t.Fatal("old401poisonednewersuccess")
	}
	if _, ok := updates["last_failure_at"]; ok {
		t.Fatal("oldfailureoverwrotehealthtimestamp")
	}
	if _, ok := updates["failures"]; !ok {
		t.Fatal("oldattemptstatisticslost")
	}
}

func TestAIRoutingCreateKeyRejectsChangedProviderBeforeRegisteringSecret(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"},
		episodeSQLStep{pattern: `SELECT .* FROM "ai_routing_settings" WHERE .*FOR UPDATE$`, columns: []string{"id", "managed"}, values: [][]driver.Value{{int64(1), false}}},
		episodeSQLStep{pattern: `SELECT .* FROM "ai_provider_configs" WHERE .*FOR NO KEY UPDATE$`, columns: []string{"id", "revision"}, values: [][]driver.Value{{int64(5), int64(2)}}}, episodeSQLStep{pattern: "^ROLLBACK$"})
	err := NewAIRoutingRepository(db).CreateKey(context.Background(), &models.AIProviderCredential{ProviderID: 5}, func(p models.AIProviderConfig) error {
		if p.Revision != 1 {
			return ErrAIRoutingConflict
		}
		return nil
	})
	if err != ErrAIRoutingConflict {
		t.Fatal("changedprovideracceptednewcredential")
	}
}

func TestAIRoutingGeminiModelChangeDoesNotRetargetBoundEndpoint(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"},
		episodeSQLStep{pattern: `SELECT .* FROM "ai_provider_configs" WHERE .*FOR NO KEY UPDATE$`, columns: []string{"id", "kind", "endpoint", "model", "revision"}, values: [][]driver.Value{{int64(5), "gemini", "https://generativelanguage.googleapis.com/v1beta/models/old-model:generateContent", "old-model", int64(1)}}},
		episodeSQLStep{pattern: `UPDATE "ai_provider_configs" SET .* WHERE .*revision = .*deleted_at IS NULL`},
		episodeSQLStep{pattern: `UPDATE "ai_provider_credentials" SET .* WHERE provider_id = .*status =`}, episodeSQLStep{pattern: "^COMMIT$"})
	err := NewAIRoutingRepository(db).UpdateProvider(context.Background(), 5, 1, map[string]any{"kind": "gemini", "endpoint": "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent", "model": "new-model"})
	if err != nil {
		t.Fatal(err)
	}
}

func TestAIRoutingAcquireRechecksFreshProviderVisionAfterConcurrentEdit(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"},
		episodeSQLStep{pattern: `SELECT k\.\* FROM ai_provider_credentials AS k .*FOR UPDATE OF "k" SKIP LOCKED$`, columns: []string{"id", "provider_id", "max_concurrent", "revision"}, values: [][]driver.Value{{int64(12), int64(5), int64(2), int64(1)}}},
		episodeSQLStep{pattern: `SELECT count\(\*\) FROM "ai_routing_leases" WHERE .*`, columns: []string{"count"}, values: [][]driver.Value{{int64(0)}}},
		episodeSQLStep{pattern: `SELECT .* FROM "ai_provider_configs" WHERE id = .*deleted_at IS NULL`, columns: []string{"id", "enabled", "supports_vision", "max_output_tokens"}, values: [][]driver.Value{{int64(5), true, false, int64(512)}}}, episodeSQLStep{pattern: "^ROLLBACK$"})
	_, err := NewAIRoutingRepository(db).Acquire(context.Background(), aiauthor.RouteRequirements{Vision: true, MaxOutputTokens: 6000}, 0, 0)
	if err != aiauthor.ErrNoRoute {
		t.Fatal("freshproviderbecameincompatiblebutleasestillcreated")
	}
}

func TestAIRoutingConfiguredDoesNotFallBackAfterManagedPoolEmpties(t *testing.T) {
	db := episodeTestDB(t,
		episodeSQLStep{pattern: `SELECT .* FROM "ai_routing_settings" WHERE`, columns: []string{"id", "managed"}, values: [][]driver.Value{{int64(1), true}}},
		episodeSQLStep{pattern: `SELECT count\(\*\) FROM ai_provider_credentials k JOIN ai_provider_configs p .*k.deleted_at IS NULL AND k.enabled AND p.enabled AND k.ciphertext <>`, columns: []string{"count"}, values: [][]driver.Value{{int64(0)}}},
	)
	managed, configured, err := NewAIRoutingRepository(db).Configured(context.Background())
	if err != nil || !managed || configured {
		t.Fatalf("empty managed pool changed fallback policy: %t %t %v", managed, configured, err)
	}
}

func TestAIRoutingAcquireIsBoundedPrivateCapabilityAwareAndSkipsLockedKeys(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, episodeSQLStep{pattern: `SELECT k\.\* FROM ai_provider_credentials AS k JOIN ai_provider_configs p .*FOR UPDATE OF "k" SKIP LOCKED$`, columns: []string{"id"}, check: func(args []driver.NamedValue) {
		values := ""
		for _, arg := range args {
			if s, ok := arg.Value.(string); ok {
				values += s + " "
			}
		}
		if !strings.Contains(values, "invalid") || !strings.Contains(values, "forbidden") || !strings.Contains(values, "unsupported") {
			t.Error("unusable credentials not excluded")
		}
	}}, episodeSQLStep{pattern: "^ROLLBACK$"})
	_, err := NewAIRoutingRepository(db).Acquire(context.Background(), aiauthor.RouteRequirements{Vision: true, MaxOutputTokens: 6000, ExcludeKeys: []uint64{2}, ExcludeProviders: []uint64{3}}, 0, 0)
	if err != aiauthor.ErrNoRoute {
		t.Fatalf("empty pool not signaled: %v", err)
	}
}

func TestAIRoutingHealthOutcomeDoesNotPersistArbitraryProviderErrorOrShortenRetryAfter(t *testing.T) {
	now := time.Now().UTC()
	long := now.Add(30 * 24 * time.Hour)
	update := airoutingOutcomeUpdates(aiauthor.RouteOutcome{State: "rate_limited", Code: "fake-secret-provider-error", RetryAt: long}, now)
	if update["last_code"] != "rate_limited" || update["cooldown_until"] != long {
		t.Fatal("unsafe error persisted or cooldown shortened")
	}
	unknown := airoutingOutcomeUpdates(aiauthor.RouteOutcome{State: "fake-secret-error"}, now)
	if unknown["status"] != "provider_error" || unknown["last_code"] != "provider_error" {
		t.Fatal("unknown provider result leaked")
	}
	cancelled := airoutingOutcomeUpdates(aiauthor.RouteOutcome{State: "cancelled"}, now)
	if _, ok := cancelled["failures"]; ok {
		t.Fatal("cancellation damaged key failure count")
	}
}
