package repositories

import (
	"context"
	"errors"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"github.com/google/uuid"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
	"gorm.io/gorm/logger"
)

var (
	ErrAIRoutingConflict      = errors.New("AI routing revision conflict")
	ErrAIRoutingLimit         = errors.New("AI routing configuration limit")
	ErrAIRoutingEndpointBound = errors.New("AI routing endpoint has bound credentials")
)

type AIRoutingRepository struct{ db *gorm.DB }

func NewAIRoutingRepository(db *gorm.DB) *AIRoutingRepository {
	// Credentials must not enter SQL diagnostics, including encrypted payloads
	// from duplicate-key errors. Admin audit records safe operation metadata.
	return &AIRoutingRepository{db: db.Session(&gorm.Session{Logger: db.Logger.LogMode(logger.Silent)})}
}

func (r *AIRoutingRepository) Configured(ctx context.Context) (bool, bool, error) {
	var settings models.AIRoutingSettings
	if err := r.db.WithContext(ctx).Where("id = 1").First(&settings).Error; err != nil {
		return false, false, err
	}
	var count int64
	err := r.db.WithContext(ctx).Table("ai_provider_credentials k").Joins("JOIN ai_provider_configs p ON p.id=k.provider_id AND p.deleted_at IS NULL").Where("k.deleted_at IS NULL AND k.enabled AND p.enabled AND k.ciphertext <> ''").Count(&count).Error
	return settings.Managed, count > 0, err
}

func (r *AIRoutingRepository) List(ctx context.Context) ([]models.AIProviderConfig, []models.AIProviderCredential, map[uint64]int, error) {
	providers := []models.AIProviderConfig{}
	keys := []models.AIProviderCredential{}
	if err := r.db.WithContext(ctx).Where("deleted_at IS NULL").Order("id ASC").Find(&providers).Error; err != nil {
		return nil, nil, nil, err
	}
	if err := r.db.WithContext(ctx).Select("id", "provider_id", "label", "masked_key", "enabled", "max_concurrent", "revision", "status", "last_code", "cooldown_until", "last_used_at", "last_success_at", "last_failure_at", "consecutive_failures", "total_requests", "successes", "failures", "input_tokens", "output_tokens").Where("deleted_at IS NULL").Order("id ASC").Find(&keys).Error; err != nil {
		return nil, nil, nil, err
	}
	counts := []struct {
		KeyID uint64
		Count int
	}{}
	if err := r.db.WithContext(ctx).Model(&models.AIRoutingLease{}).Select("key_id, COUNT(*) AS count").Where("finished_at IS NULL AND expires_at > ?", time.Now().UTC()).Group("key_id").Scan(&counts).Error; err != nil {
		return nil, nil, nil, err
	}
	active := map[uint64]int{}
	for _, row := range counts {
		active[row.KeyID] = row.Count
	}
	return providers, keys, active, nil
}

func lockAIRoutingSettings(tx *gorm.DB) error {
	var s models.AIRoutingSettings
	return tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = 1").First(&s).Error
}
func (r *AIRoutingRepository) CreateProvider(ctx context.Context, p *models.AIProviderConfig) error {
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := lockAIRoutingSettings(tx); err != nil {
			return err
		}
		var count int64
		if err := tx.Model(&models.AIProviderConfig{}).Where("deleted_at IS NULL").Count(&count).Error; err != nil {
			return err
		}
		if count >= 50 {
			return ErrAIRoutingLimit
		}
		if err := tx.Create(p).Error; err != nil {
			return err
		}
		return nil
	})
}
func (r *AIRoutingRepository) UpdateProvider(ctx context.Context, id uint64, revision int64, updates map[string]any, checks ...func([]models.AIProviderCredential) error) error {
	updates["revision"] = gorm.Expr("revision + 1")
	updates["updated_at"] = time.Now().UTC()
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var before models.AIProviderConfig
		if err := tx.Clauses(clause.Locking{Strength: "NO KEY UPDATE"}).Where("id = ? AND revision = ? AND deleted_at IS NULL", id, revision).First(&before).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrAIRoutingConflict
			}
			return err
		}
		beforeEndpoint := before.Endpoint
		if normalized, err := aiauthor.NormalizeRoutingEndpoint(before.Kind, before.Endpoint, before.Model); err == nil {
			beforeEndpoint = normalized
		}
		if before.Kind != updates["kind"] || beforeEndpoint != updates["endpoint"] {
			var bound int64
			if err := tx.Model(&models.AIProviderCredential{}).Where("provider_id = ? AND deleted_at IS NULL AND ciphertext <> ''", id).Count(&bound).Error; err != nil {
				return err
			}
			if bound > 0 {
				return ErrAIRoutingEndpointBound
			}
		}
		if len(checks) > 0 {
			var credentials []models.AIProviderCredential
			if err := tx.Select("provider_id", "uid", "ciphertext").Where("provider_id = ? AND deleted_at IS NULL AND ciphertext <> ''", id).Find(&credentials).Error; err != nil {
				return err
			}
			for _, check := range checks {
				if err := check(credentials); err != nil {
					return err
				}
			}
		}
		res := tx.Model(&models.AIProviderConfig{}).Where("id = ? AND revision = ? AND deleted_at IS NULL", id, revision).Updates(updates)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected != 1 {
			return ErrAIRoutingConflict
		}
		if before.Kind != updates["kind"] || before.Model != updates["model"] || before.Endpoint != updates["endpoint"] || before.SupportsVision != updates["supports_vision"] || before.MaxOutputTokens != updates["max_output_tokens"] {
			// A corrected model/schema must become eligible without replacing valid
			// secrets. Authentication and account quota failures remain quarantined.
			return tx.Model(&models.AIProviderCredential{}).Where("provider_id = ? AND deleted_at IS NULL AND status = ?", id, "unsupported").Updates(map[string]any{"status": "unknown", "last_code": "", "cooldown_until": nil, "updated_at": time.Now().UTC()}).Error
		}
		return nil
	})
}
func (r *AIRoutingRepository) DeleteProvider(ctx context.Context, id uint64, revision int64) error {
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		now := time.Now().UTC()
		res := tx.Model(&models.AIProviderConfig{}).Where("id = ? AND revision = ? AND deleted_at IS NULL", id, revision).Updates(map[string]any{"enabled": false, "revision": gorm.Expr("revision + 1"), "deleted_at": now, "updated_at": now})
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected != 1 {
			return ErrAIRoutingConflict
		}
		return tx.Model(&models.AIProviderCredential{}).Where("provider_id = ? AND deleted_at IS NULL", id).Updates(map[string]any{"enabled": false, "ciphertext": "", "key_hash": "", "revision": gorm.Expr("revision + 1"), "deleted_at": now, "updated_at": now}).Error
	})
}
func (r *AIRoutingRepository) Provider(ctx context.Context, id uint64) (models.AIProviderConfig, error) {
	var p models.AIProviderConfig
	err := r.db.WithContext(ctx).Where("id = ? AND deleted_at IS NULL", id).First(&p).Error
	return p, err
}
func (r *AIRoutingRepository) Key(ctx context.Context, id uint64) (models.AIProviderCredential, error) {
	var k models.AIProviderCredential
	err := r.db.WithContext(ctx).Where("id = ? AND deleted_at IS NULL", id).First(&k).Error
	return k, err
}
func (r *AIRoutingRepository) CreateKey(ctx context.Context, k *models.AIProviderCredential, checks ...func(models.AIProviderConfig) error) error {
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := lockAIRoutingSettings(tx); err != nil {
			return err
		}
		var p models.AIProviderConfig
		if err := tx.Clauses(clause.Locking{Strength: "NO KEY UPDATE"}).Where("id = ? AND deleted_at IS NULL", k.ProviderID).First(&p).Error; err != nil {
			return err
		}
		for _, check := range checks {
			if err := check(p); err != nil {
				return err
			}
		}
		var count int64
		if err := tx.Model(&models.AIProviderCredential{}).Where("deleted_at IS NULL").Count(&count).Error; err != nil {
			return err
		}
		if count >= 200 {
			return ErrAIRoutingLimit
		}
		if err := tx.Create(k).Error; err != nil {
			return err
		}
		return tx.Model(&models.AIRoutingSettings{}).Where("id = 1").Updates(map[string]any{"managed": true, "updated_at": time.Now().UTC()}).Error
	})
}
func (r *AIRoutingRepository) UpdateKey(ctx context.Context, id uint64, revision int64, updates map[string]any, checks ...func(models.AIProviderConfig) error) error {
	updates["revision"] = gorm.Expr("revision + 1")
	updates["updated_at"] = time.Now().UTC()
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var key models.AIProviderCredential
		if err := tx.Select("id", "provider_id").Where("id = ? AND revision = ? AND deleted_at IS NULL", id, revision).First(&key).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrAIRoutingConflict
			}
			return err
		}
		var provider models.AIProviderConfig
		if err := tx.Clauses(clause.Locking{Strength: "NO KEY UPDATE"}).Where("id = ? AND deleted_at IS NULL", key.ProviderID).First(&provider).Error; err != nil {
			return err
		}
		for _, check := range checks {
			if err := check(provider); err != nil {
				return err
			}
		}
		res := tx.Model(&models.AIProviderCredential{}).Where("id = ? AND revision = ? AND deleted_at IS NULL", id, revision).Updates(updates)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected != 1 {
			return ErrAIRoutingConflict
		}
		return nil
	})
}
func (r *AIRoutingRepository) DeleteKey(ctx context.Context, id uint64, revision int64) error {
	return r.UpdateKey(ctx, id, revision, map[string]any{"enabled": false, "deleted_at": time.Now().UTC(), "ciphertext": "", "key_hash": ""})
}

type AIRoutingAcquisition struct {
	Lease    models.AIRoutingLease
	Key      models.AIProviderCredential
	Provider models.AIProviderConfig
}

// Acquire serializes only the selected credential, so different keys can run in
// parallel. Persistent expiring leases bound concurrency across server instances.
func (r *AIRoutingRepository) Acquire(ctx context.Context, req aiauthor.RouteRequirements, specific uint64, revision int64) (AIRoutingAcquisition, error) {
	var out AIRoutingAcquisition
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		now := time.Now().UTC()
		q := tx.Table("ai_provider_credentials AS k").Select("k.*").Joins("JOIN ai_provider_configs p ON p.id=k.provider_id AND p.deleted_at IS NULL").Where("k.deleted_at IS NULL AND k.ciphertext <> ''").
			Where("(SELECT COUNT(*) FROM ai_routing_leases l WHERE l.key_id=k.id AND l.finished_at IS NULL AND l.expires_at > ?) < k.max_concurrent", now)
		if specific > 0 {
			q = q.Where("k.id = ? AND k.revision = ?", specific, revision)
			// A test cannot race itself into expensive unbounded probe traffic.
			q = q.Where("k.last_used_at IS NULL OR k.last_used_at < ?", now.Add(-5*time.Second))
		} else {
			q = q.Where("k.enabled AND p.enabled AND k.status NOT IN ?", []string{"invalid", "forbidden", "unsupported"}).Where("k.cooldown_until IS NULL OR k.cooldown_until <= ?", now)
			if req.Vision {
				q = q.Where("p.supports_vision")
			}
			q = q.Where("p.max_output_tokens >= ?", 64)
			if len(req.ExcludeKeys) > 0 {
				q = q.Where("k.id NOT IN ?", req.ExcludeKeys)
			}
			if len(req.ExcludeProviders) > 0 {
				q = q.Where("p.id NOT IN ?", req.ExcludeProviders)
			}
		}
		if len(req.DeprioritizeProviders) > 0 {
			q = q.Clauses(clause.OrderBy{Expression: clause.Expr{SQL: "CASE WHEN p.id IN ? THEN 1 ELSE 0 END, k.last_used_at ASC NULLS FIRST, k.id ASC", Vars: []any{req.DeprioritizeProviders}}})
		} else {
			q = q.Order("k.last_used_at ASC NULLS FIRST, k.id ASC")
		}
		if err := q.Clauses(clause.Locking{Strength: "UPDATE", Table: clause.Table{Name: "k"}, Options: "SKIP LOCKED"}).Take(&out.Key).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return aiauthor.ErrNoRoute
			}
			return err
		}
		// Recheck in a fresh READ COMMITTED statement after acquiring the row lock.
		// A lease committed during candidate selection must count toward the cap.
		var active int64
		if err := tx.Model(&models.AIRoutingLease{}).Where("key_id = ? AND finished_at IS NULL AND expires_at > ?", out.Key.ID, now).Count(&active).Error; err != nil {
			return err
		}
		if active >= int64(out.Key.MaxConcurrent) {
			return aiauthor.ErrNoRoute
		}
		if err := tx.Where("id = ? AND deleted_at IS NULL", out.Key.ProviderID).First(&out.Provider).Error; err != nil {
			return err
		}
		if specific == 0 && !out.Provider.Enabled {
			return aiauthor.ErrNoRoute
		}
		if specific == 0 && ((req.Vision && !out.Provider.SupportsVision) || out.Provider.MaxOutputTokens < 64) {
			return aiauthor.ErrNoRoute
		}
		out.Lease = models.AIRoutingLease{Token: uuid.NewString(), KeyID: out.Key.ID, ProviderID: out.Provider.ID, KeyRevision: out.Key.Revision, ProviderRevision: out.Provider.Revision, StartedAt: now, ExpiresAt: now.Add(3 * time.Minute), Status: "running"}
		if err := tx.Create(&out.Lease).Error; err != nil {
			return err
		}
		return tx.Model(&models.AIProviderCredential{}).Where("id = ? AND revision = ?", out.Key.ID, out.Key.Revision).Updates(map[string]any{"last_used_at": now, "total_requests": gorm.Expr("total_requests + 1"), "updated_at": now}).Error
	})
	return out, err
}

// Finish is idempotent and cannot let a stale authentication failure disable a
// replacement credential or a provider configuration changed during the call.
func (r *AIRoutingRepository) Finish(ctx context.Context, lease aiauthor.RouteLease, outcome aiauthor.RouteOutcome) error {
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var stored models.AIRoutingLease
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("token = ?", lease.Token).First(&stored).Error; err != nil {
			return err
		}
		if stored.FinishedAt != nil {
			return nil
		}
		if stored.KeyID != lease.Candidate.ID || stored.ProviderID != lease.Candidate.ProviderID || stored.KeyRevision != lease.Candidate.Revision || stored.ProviderRevision != lease.Candidate.ProviderRevision {
			return ErrAIRoutingConflict
		}
		now := time.Now().UTC()
		updates := airoutingOutcomeUpdates(outcome, now)
		if err := tx.Model(&models.AIRoutingLease{}).Where("token = ? AND finished_at IS NULL", stored.Token).Updates(map[string]any{"finished_at": now, "status": updates["status"]}).Error; err != nil {
			return err
		}
		var provider models.AIProviderConfig
		err := tx.Clauses(clause.Locking{Strength: "NO KEY UPDATE"}).Where("id = ? AND revision = ? AND deleted_at IS NULL", stored.ProviderID, stored.ProviderRevision).First(&provider).Error
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return nil
		}
		if err != nil {
			return err
		}
		var key models.AIProviderCredential
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND provider_id = ? AND revision = ? AND deleted_at IS NULL", stored.KeyID, stored.ProviderID, stored.KeyRevision).First(&key).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return nil
			}
			return err
		}
		updates = airoutingFinishUpdates(outcome, now, stored.StartedAt, key)
		return tx.Model(&models.AIProviderCredential{}).Where("id = ? AND provider_id = ? AND revision = ? AND deleted_at IS NULL", stored.KeyID, stored.ProviderID, stored.KeyRevision).Updates(updates).Error
	})
}

func airoutingFinishUpdates(outcome aiauthor.RouteOutcome, now, startedAt time.Time, key models.AIProviderCredential) map[string]any {
	updates := airoutingOutcomeUpdates(outcome, now)
	// An accepted older request may complete after another parallel request has
	// discovered a rate limit. Its success must not clear the newer cooldown.
	// A refusal or truncated response also proves the credential is usable, but
	// is a failed request. Preserve that newer ready observation without relying
	// on LastSuccessAt, which only records usable output.
	newerSuccess := outcome.State != "ready" && key.LastSuccessAt != nil && key.LastSuccessAt.After(startedAt) && (key.LastFailureAt == nil || key.LastSuccessAt.After(*key.LastFailureAt))
	newerReady := key.Status == "ready" && ((key.LastSuccessAt != nil && key.LastSuccessAt.After(startedAt)) || (key.LastFailureAt != nil && key.LastFailureAt.After(startedAt)))
	preserve := outcome.State == "cancelled" || newerSuccess || newerReady || (outcome.State == "ready" && key.LastFailureAt != nil && key.LastFailureAt.After(startedAt))
	if preserve {
		updates["status"] = key.Status
		updates["last_code"] = key.LastCode
		updates["cooldown_until"] = key.CooldownUntil
		delete(updates, "consecutive_failures")
		delete(updates, "last_success_at")
		delete(updates, "last_failure_at")
	} else if key.CooldownUntil != nil && key.CooldownUntil.After(now) && outcome.State != "ready" {
		if incoming, ok := updates["cooldown_until"].(time.Time); !ok || incoming.Before(*key.CooldownUntil) {
			updates["cooldown_until"] = *key.CooldownUntil
		}
	}
	return updates
}

func airoutingOutcomeUpdates(outcome aiauthor.RouteOutcome, now time.Time) map[string]any {
	allowed := map[string]bool{"ready": true, "rate_limited": true, "quota_exhausted": true, "invalid": true, "forbidden": true, "unsupported": true, "provider_error": true, "unknown_result": true, "cancelled": true}
	state := outcome.State
	if !allowed[state] {
		state = "provider_error"
		outcome.Code = ""
	}
	code := airoutingOutcomeCode(state, outcome.Code)
	updates := map[string]any{"status": state, "last_code": code, "updated_at": now,
		"input_tokens":  gorm.Expr("input_tokens + ?", max(0, outcome.InputTokens)),
		"output_tokens": gorm.Expr("output_tokens + ?", max(0, outcome.OutputTokens))}
	if !outcome.RetryAt.IsZero() {
		retry := outcome.RetryAt
		if retry.Before(now) {
			retry = now
		}
		updates["cooldown_until"] = retry
	} else {
		updates["cooldown_until"] = nil
	}
	// Credential eligibility is independent from whether the request produced
	// usable output. Refusals and truncation must not appear as successful jobs
	// or disable otherwise valid credentials. Consumed tokens count either way.
	if state == "ready" && code == "ready" {
		updates["last_success_at"] = now
		updates["consecutive_failures"] = 0
		updates["successes"] = gorm.Expr("successes + 1")
	} else if state != "cancelled" {
		updates["last_failure_at"] = now
		updates["consecutive_failures"] = gorm.Expr("consecutive_failures + 1")
		updates["failures"] = gorm.Expr("failures + 1")
	}
	return updates
}

// Codes are fixed server classifications, never arbitrary upstream text. Match
// the state as well so a mismatched code cannot misclassify a successful call.
func airoutingOutcomeCode(state, code string) string {
	switch state + ":" + code {
	case "ready:incomplete_output", "ready:provider_refused",
		"invalid:invalid_credential", "forbidden:permission_denied",
		"unsupported:invalid_configuration", "unsupported:capability_mismatch",
		"unsupported:unsupported_configuration", "unsupported:redirect_rejected", "unsupported:probe_invalid_output",
		"provider_error:connection_failed", "provider_error:invalid_output",
		"unknown_result:ambiguous_result", "cancelled:request_cancelled":
		return code
	default:
		return state
	}
}
