package services

import "time"

// AIRoutingPoolView describes current managed routing eligibility, not a
// guarantee that a provider will accept the next request or has token balance.
type AIRoutingPoolView struct {
	State              string     `json:"state"`
	Reason             string     `json:"reason"`
	EligibleKeys       int        `json:"eligible_keys"`
	WaitingKeys        int        `json:"waiting_keys"`
	BusyKeys           int        `json:"busy_keys"`
	InvalidKeys        int        `json:"invalid_keys"`
	DisabledKeys       int        `json:"disabled_keys"`
	UnsupportedKeys    int        `json:"unsupported_keys"`
	TextEligibleKeys   int        `json:"text_eligible_keys"`
	VisionEligibleKeys int        `json:"vision_eligible_keys"`
	NextRetryAt        *time.Time `json:"next_retry_at"`
}

func aiRoutingPool(providers []AIRoutingProviderView, managed bool, now time.Time) AIRoutingPoolView {
	pool := AIRoutingPoolView{State: "unconfigured", Reason: "legacy_unmanaged"}
	if !managed {
		return pool
	}
	totalKeys, rateLimited, quotaExhausted := 0, 0, 0
	for _, provider := range providers {
		for _, key := range provider.Keys {
			totalKeys++
			if !provider.Enabled || !key.Enabled {
				pool.DisabledKeys++
				continue
			}
			switch key.HealthStatus {
			case "invalid", "forbidden":
				pool.InvalidKeys++
				continue
			case "unsupported":
				pool.UnsupportedKeys++
				continue
			}
			// Match the router's configured output-capability gate without
			// claiming that every request's token budget or model is supported.
			if provider.MaxOutputTokens < 64 {
				pool.UnsupportedKeys++
				continue
			}
			waiting := key.CooldownUntil != nil && key.CooldownUntil.After(now)
			if waiting {
				retryAt := key.CooldownUntil.UTC()
				if pool.NextRetryAt == nil || retryAt.Before(*pool.NextRetryAt) {
					pool.NextRetryAt = &retryAt
				}
			}
			// A stored billing/limit rejection without a retry timestamp is
			// not evidence that it has recovered. Leave the retry time absent.
			if (key.HealthStatus == "rate_limited" || key.HealthStatus == "quota_exhausted") && (key.CooldownUntil == nil || key.CooldownUntil.IsZero()) {
				waiting = true
			}
			if waiting {
				pool.WaitingKeys++
				switch key.HealthStatus {
				case "rate_limited":
					rateLimited++
				case "quota_exhausted":
					quotaExhausted++
				}
				continue
			}
			if key.InFlight >= key.MaxConcurrent {
				pool.BusyKeys++
				continue
			}
			pool.EligibleKeys++
			pool.TextEligibleKeys++
			if provider.SupportsVision {
				pool.VisionEligibleKeys++
			}
		}
	}
	viableKeys := pool.EligibleKeys + pool.WaitingKeys + pool.BusyKeys
	switch {
	case totalKeys == 0:
		pool.State, pool.Reason = "unconfigured", "no_keys"
	case pool.DisabledKeys == totalKeys:
		pool.State, pool.Reason = "paused", "operator_paused"
	case pool.EligibleKeys > 0:
		pool.State, pool.Reason = "ready", "eligible_keys"
		if pool.WaitingKeys+pool.BusyKeys+pool.InvalidKeys+pool.UnsupportedKeys > 0 {
			pool.State, pool.Reason = "degraded", "partial_availability"
		}
	case pool.BusyKeys > 0:
		pool.State, pool.Reason = "busy", "concurrency_limit"
	case viableKeys > 0 && rateLimited == viableKeys:
		pool.State, pool.Reason = "limited", "rate_limited"
	case viableKeys > 0 && quotaExhausted == viableKeys:
		pool.State, pool.Reason = "exhausted", "quota_exhausted"
	default:
		pool.State, pool.Reason = "unavailable", "mixed_unavailable"
	}
	return pool
}
