package aiauthor

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestRouterRetriesDefinitiveInvalidActionOnDifferentProvider(t *testing.T) {
	bad := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		// Transport succeeds, but an empty digest cannot be shown to the author.
		_, _ = w.Write([]byte(`{"choices":[{"finish_reason":"stop","message":{"content":"{\"summary\":\"\"}"}}]}`))
	}))
	defer bad.Close()
	good := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte(`{"choices":[{"finish_reason":"stop","message":{"content":"{\"summary\":\"Ringkasan yang lengkap\"}"}}]}`))
	}))
	defer good.Close()
	sameProvider := routingKey(2, bad.URL)
	sameProvider.ProviderID = 1
	store := &routingFixtureStore{managed: true, keys: []RouteCandidate{routingKey(1, bad.URL), sameProvider, routingKey(3, good.URL)}}
	request := routingRequest()
	request.ValidateOutput = func(raw json.RawMessage) error {
		var v struct {
			Summary string `json:"summary"`
		}
		if json.Unmarshal(raw, &v) != nil || v.Summary == "" {
			return ErrInvalidOutput
		}
		return nil
	}
	result, err := NewRouter(store, nil, RouterConfig{AllowLocalEndpoint: true}).Generate(context.Background(), request)
	if err != nil || string(result.JSON) != `{"summary":"Ringkasan yang lengkap"}` {
		t.Fatalf("action contract fallback failed: %v", err)
	}
	if len(store.acquired) != 2 || store.acquired[0] != 1 || store.acquired[1] != 3 {
		t.Fatalf("repeated broken provider: %v", store.acquired)
	}
	if store.outcomes[0].State != "provider_error" || store.outcomes[0].Code != "invalid_output" || store.outcomes[0].RetryAt.IsZero() || store.outcomes[1].State != "ready" {
		t.Fatalf("invalid output reported healthy: %+v", store.outcomes)
	}
}

func TestRouterNeverRetriesActionModerationRefusal(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { _, _ = w.Write([]byte(routingSuccess)) }))
	defer server.Close()
	store := &routingFixtureStore{managed: true, keys: []RouteCandidate{routingKey(1, server.URL), routingKey(2, server.URL)}}
	request := routingRequest()
	request.ValidateOutput = func(json.RawMessage) error { return ErrRefused }
	_, err := NewRouter(store, nil, RouterConfig{AllowLocalEndpoint: true}).Generate(context.Background(), request)
	if !errors.Is(err, ErrRefused) || len(store.acquired) != 1 {
		t.Fatalf("refusal replayed: %v %v", err, store.acquired)
	}
}

func TestRouterFailsOverAfterCompletedProviderReturnsInvalidJSON(t *testing.T) {
	bad := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte(`{"id":"resp-done","status":"completed","output":[{"type":"message","role":"assistant","status":"completed","content":[{"type":"output_text","text":"not-json"}]}]}`))
	}))
	defer bad.Close()
	good := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { _, _ = w.Write([]byte(routingSuccess)) }))
	defer good.Close()
	first := routingKey(1, bad.URL)
	first.Kind = "openai_responses"
	first.Model = "fixture-model"
	second := routingKey(2, good.URL)
	store := &routingFixtureStore{managed: true, keys: []RouteCandidate{first, second}}
	result, err := NewRouter(store, nil, RouterConfig{AllowLocalEndpoint: true}).Generate(context.Background(), routingRequest())
	if err != nil || string(result.JSON) != `{"reply_text":"baik"}` {
		t.Fatalf("completed invalid result did not fail over: %s %v", result.JSON, err)
	}
	if len(store.acquired) != 2 || store.acquired[0] != 1 || store.acquired[1] != 2 || len(store.outcomes) != 2 || store.outcomes[0].State != "provider_error" || store.outcomes[1].State != "ready" {
		t.Fatalf("bad failover health/accounting: keys=%v outcomes=%+v", store.acquired, store.outcomes)
	}
}

type availabilityStore struct {
	routingFixtureStore
	view ProviderAvailability
	err  error
}

func (s *availabilityStore) RoutingAvailability(context.Context) (ProviderAvailability, bool, error) {
	return s.view, true, s.err
}
func TestRouterAvailabilitySeparatesConfigurationAndHealth(t *testing.T) {
	store := &availabilityStore{view: ProviderAvailability{Configured: true, Available: false, State: "exhausted"}}
	router := NewRouter(store, nil, RouterConfig{})
	state, err := router.Availability(context.Background())
	if err != nil || !state.Configured || state.Available || state.State != "exhausted" {
		t.Fatalf("health conflated with config: %+v %v", state, err)
	}
	store.err = context.DeadlineExceeded
	if _, err = router.Availability(context.Background()); !errors.Is(err, context.DeadlineExceeded) {
		t.Fatal("database timeout hidden as missing configuration")
	}
}
