package aiauthor

import (
	"context"
	"errors"
	"time"
)

type Router struct {
	store    RoutingStore
	fallback Provider
	config   RouterConfig
}

func NewRouter(store RoutingStore, fallback Provider, cfg RouterConfig) *Router {
	if cfg.TotalTimeout <= 0 || cfg.TotalTimeout > 2*time.Minute {
		cfg.TotalTimeout = 90 * time.Second
	}
	if cfg.MaxAttempts < 1 || cfg.MaxAttempts > 3 {
		cfg.MaxAttempts = 3
	}
	return &Router{store: store, fallback: fallback, config: cfg}
}
func (r *Router) Name() string { return "round_robin" }
func (r *Router) Ready() bool {
	if r == nil {
		return false
	}
	if r.store == nil {
		return r.fallback != nil && r.fallback.Ready()
	}
	ctx, cancel := context.WithTimeout(context.Background(), time.Second)
	defer cancel()
	managed, configured, err := r.store.Configured(ctx)
	if err != nil {
		return false
	}
	if managed {
		return configured
	}
	return r.fallback != nil && r.fallback.Ready()
}
func (r *Router) Generate(ctx context.Context, in GenerateRequest) (GenerateResult, error) {
	var empty GenerateResult
	if err := ctx.Err(); err != nil {
		return empty, ErrTimeout
	}
	if _, _, err := validateGenerateInput(in); err != nil {
		return empty, err
	}
	if r == nil {
		return empty, ErrUnavailable
	}
	ctx, cancel := context.WithTimeout(ctx, r.config.TotalTimeout)
	defer cancel()
	if r.store == nil {
		if r.fallback == nil {
			return empty, ErrUnavailable
		}
		return r.fallback.Generate(ctx, in)
	}
	managed, _, err := r.store.Configured(ctx)
	if err != nil {
		return empty, ErrProvider
	}
	if !managed {
		if r.fallback == nil {
			return empty, ErrUnavailable
		}
		return r.fallback.Generate(ctx, in)
	}
	limit := in.MaxOutputTokens
	if limit <= 0 {
		limit = 4000
	}
	requirements := RouteRequirements{Vision: len(in.Images) > 0, MaxOutputTokens: limit, ExcludeKeys: []uint64{}}
	last := ErrRoutingUnavailable
	for attempts := 0; attempts < r.config.MaxAttempts; attempts++ {
		if ctx.Err() != nil {
			return empty, ErrTimeout
		}
		lease, acquireErr := r.store.Acquire(ctx, requirements)
		if acquireErr != nil {
			if errors.Is(acquireErr, ErrNoRoute) {
				return empty, last
			}
			return empty, ErrProvider
		}
		// A broken store must not cause the same key to be retried in one job.
		for _, id := range requirements.ExcludeKeys {
			if lease.Candidate.ID == id {
				return empty, ErrProvider
			}
		}
		requirements.ExcludeKeys = append(requirements.ExcludeKeys, lease.Candidate.ID)
		provider := NewRoutingProvider(lease.Candidate, r.config.AllowLocalEndpoint)
		result, generateErr := provider.Generate(ctx, in)
		outcome := RoutingOutcome(result, generateErr)
		finishCtx, finishCancel := context.WithTimeout(context.Background(), 3*time.Second)
		finishErr := r.store.Finish(finishCtx, lease, outcome)
		finishCancel()
		if generateErr == nil {
			return result, nil
		}
		last = generateErr
		requirements.DeprioritizeProviders = append(requirements.DeprioritizeProviders, lease.Candidate.ProviderID)
		if outcome.State == "unsupported" {
			requirements.ExcludeProviders = append(requirements.ExcludeProviders, lease.Candidate.ProviderID)
		}
		if finishErr != nil {
			return empty, ErrProvider
		}
		var failure *routingFailure
		if !errors.As(generateErr, &failure) || !failure.retry || ctx.Err() != nil {
			return empty, generateErr
		}
	}
	return empty, last
}

// RoutingOutcome contains only fixed codes and bounded request identifiers,
// never provider error messages, raw responses, endpoints, or credentials.
func RoutingOutcome(result GenerateResult, err error) RouteOutcome {
	out := routingOutcomeForError(err)
	out.InputTokens, out.OutputTokens, out.ProviderRequestID = result.InputTokens, result.OutputTokens, result.ProviderRequestID
	return out
}
func routingOutcomeForError(err error) RouteOutcome {
	if err == nil {
		return RouteOutcome{State: "ready"}
	}
	var failure *routingFailure
	if errors.As(err, &failure) {
		return failure.outcome
	}
	if errors.Is(err, ErrRefused) {
		return RouteOutcome{State: "ready", Code: "provider_refused"}
	}
	if errors.Is(err, ErrIncomplete) {
		return RouteOutcome{State: "ready", Code: "incomplete_output"}
	}
	if errors.Is(err, ErrInvalidOutput) {
		return RouteOutcome{State: "ready", Code: "invalid_output"}
	}
	return RouteOutcome{State: "unknown_result", Code: "ambiguous_result", RetryAt: time.Now().UTC().Add(30 * time.Second)}
}
