package aiauthor

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"sort"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

type routingFixtureStore struct {
	mu           sync.Mutex
	managed      bool
	keys         []RouteCandidate
	acquired     []uint64
	outcomes     []RouteOutcome
	finishErr    error
	configureErr error
}

func (s *routingFixtureStore) Configured(context.Context) (bool, bool, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.managed, len(s.keys) > 0, s.configureErr
}
func (s *routingFixtureStore) Acquire(_ context.Context, req RouteRequirements) (RouteLease, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	keys := append([]RouteCandidate(nil), s.keys...)
	sort.SliceStable(keys, func(i, j int) bool {
		return !hasRoutingID(req.DeprioritizeProviders, keys[i].ProviderID) && hasRoutingID(req.DeprioritizeProviders, keys[j].ProviderID)
	})
	for _, k := range keys {
		if req.Vision && !k.SupportsVision || k.MaxOutputTokens < 64 {
			continue
		}
		skip := false
		skip = hasRoutingID(req.ExcludeProviders, k.ProviderID)
		for _, id := range req.ExcludeKeys {
			skip = skip || id == k.ID
		}
		if skip {
			continue
		}
		s.acquired = append(s.acquired, k.ID)
		return RouteLease{Token: "lease", Candidate: k}, nil
	}
	return RouteLease{}, ErrNoRoute
}
func hasRoutingID(values []uint64, id uint64) bool {
	for _, v := range values {
		if id == v {
			return true
		}
	}
	return false
}
func (s *routingFixtureStore) Finish(_ context.Context, _ RouteLease, out RouteOutcome) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.outcomes = append(s.outcomes, out)
	return s.finishErr
}

type fixtureRoutingProvider struct {
	fn func(context.Context, GenerateRequest) (GenerateResult, error)
}

func (p fixtureRoutingProvider) Ready() bool  { return true }
func (p fixtureRoutingProvider) Name() string { return "fixture" }
func (p fixtureRoutingProvider) Generate(c context.Context, r GenerateRequest) (GenerateResult, error) {
	return p.fn(c, r)
}
func routingRequest() GenerateRequest {
	return GenerateRequest{RequestID: "owned-qc-request", InputJSON: json.RawMessage(`{}`), Schema: json.RawMessage(`{"type":"object"}`), MaxOutputTokens: 100}
}
func routingKey(id uint64, endpoint string) RouteCandidate {
	return RouteCandidate{ID: id, ProviderID: id, Kind: "openai_compatible", Endpoint: endpoint, Model: "fixture-model", Secret: "secret-fixture-never-log", MaxOutputTokens: 4000, SupportsVision: true, Timeout: time.Second}
}

const routingSuccess = `{"model":"fixture-model","choices":[{"finish_reason":"stop","message":{"content":"{\"reply_text\":\"baik\"}"}}],"usage":{"prompt_tokens":3,"completion_tokens":2}}`

func TestRouterFailoverUsesDistinctKeysAndPreservesRequest(t *testing.T) {
	var ids []string
	bad := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		ids = append(ids, r.Header.Get("X-Client-Request-Id"))
		w.Header().Set("Retry-After", "120")
		w.WriteHeader(429)
		_, _ = w.Write([]byte(`{"error":{"message":"secret-fixture-never-log","code":"rate_limit_exceeded"}}`))
	}))
	defer bad.Close()
	good := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		ids = append(ids, r.Header.Get("X-Client-Request-Id"))
		_, _ = w.Write([]byte(routingSuccess))
	}))
	defer good.Close()
	s := &routingFixtureStore{managed: true, keys: []RouteCandidate{routingKey(1, bad.URL), routingKey(2, good.URL)}}
	router := NewRouter(s, nil, RouterConfig{AllowLocalEndpoint: true})
	res, err := router.Generate(context.Background(), routingRequest())
	if err != nil {
		t.Fatal(err)
	}
	if res.InputTokens != 3 || len(ids) != 2 || ids[0] != ids[1] || ids[0] != "owned-qc-request" {
		t.Fatal("lost request identity or usage")
	}
	if len(s.acquired) != 2 || s.acquired[0] != 1 || s.acquired[1] != 2 || s.outcomes[0].State != "rate_limited" || time.Until(s.outcomes[0].RetryAt) < 115*time.Second || s.outcomes[1].State != "ready" {
		t.Fatal("incorrect failover/cooldown", s.outcomes)
	}
}

func TestRouterNoFallbackAfterAdminPoolWasManaged(t *testing.T) {
	calls := 0
	fallback := fixtureRoutingProvider{fn: func(context.Context, GenerateRequest) (GenerateResult, error) {
		calls++
		return GenerateResult{JSON: json.RawMessage(`{}`)}, nil
	}}
	s := &routingFixtureStore{managed: true}
	r := NewRouter(s, fallback, RouterConfig{})
	if r.Ready() {
		t.Fatal("empty managed pool fell back to environment")
	}
	if _, err := r.Generate(context.Background(), routingRequest()); err == nil || calls != 0 {
		t.Fatal("disabled pool bypassed", err, calls)
	}
	s.managed = false
	if !r.Ready() {
		t.Fatal("legacy configuration unavailable before pool use")
	}
	if _, err := r.Generate(context.Background(), routingRequest()); err != nil || calls != 1 {
		t.Fatal("legacy fallback broken")
	}
}

func TestRouterFiltersVisionAndBoundsKnownRejectionAttempts(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(401)
		_, _ = w.Write([]byte(`{"error":{"message":"secret-fixture-never-log"}}`))
	}))
	defer srv.Close()
	keys := []RouteCandidate{routingKey(1, srv.URL), routingKey(2, srv.URL), routingKey(3, srv.URL), routingKey(4, srv.URL), routingKey(5, srv.URL)}
	keys[0].SupportsVision = false
	s := &routingFixtureStore{managed: true, keys: keys}
	r := NewRouter(s, nil, RouterConfig{AllowLocalEndpoint: true, MaxAttempts: 99})
	in := routingRequest()
	in.Images = []ImageInput{{MIME: "image/png", Data: []byte("fixture")}}
	_, err := r.Generate(context.Background(), in)
	if err == nil || len(s.acquired) != 3 || s.acquired[0] != 2 {
		t.Fatal("capability filter or attempt bound broken", s.acquired)
	}
	if strings.Contains(err.Error(), "secret-fixture") {
		t.Fatal("provider detail leaked")
	}
	for _, out := range s.outcomes {
		if out.State != "invalid" {
			t.Fatal("invalid credential not quarantined", out)
		}
	}
}

func TestRouterDoesNotRepeatAmbiguousTimeoutOrServerError(t *testing.T) {
	for _, kind := range []string{"timeout", "server"} {
		t.Run(kind, func(t *testing.T) {
			calls := 0
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				calls++
				if kind == "timeout" {
					time.Sleep(100 * time.Millisecond)
				} else {
					w.WriteHeader(503)
				}
				_, _ = w.Write([]byte("private provider message"))
			}))
			defer srv.Close()
			first := routingKey(1, srv.URL)
			first.Timeout = 20 * time.Millisecond
			s := &routingFixtureStore{managed: true, keys: []RouteCandidate{first, routingKey(2, srv.URL)}}
			r := NewRouter(s, nil, RouterConfig{AllowLocalEndpoint: true})
			_, err := r.Generate(context.Background(), routingRequest())
			if err == nil || calls != 1 || len(s.acquired) != 1 {
				t.Fatal("ambiguous paid request retried", err, calls, s.acquired)
			}
			if strings.Contains(err.Error(), "private provider") {
				t.Fatal("raw provider body leaked")
			}
		})
	}
}

func TestRouterCancellationAndInvalidRequestDoNotAcquire(t *testing.T) {
	s := &routingFixtureStore{managed: true, keys: []RouteCandidate{routingKey(1, "https://api.example.test/chat")}}
	r := NewRouter(s, nil, RouterConfig{})
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	_, err := r.Generate(ctx, routingRequest())
	if err == nil || len(s.acquired) > 0 {
		t.Fatal("cancelled request acquired key")
	}
	_, err = r.Generate(context.Background(), GenerateRequest{})
	if !errors.Is(err, ErrInvalidOutput) || len(s.acquired) > 0 {
		t.Fatal("invalid request reached pool")
	}
}

func TestRoutingCandidateCannotSerializeSecret(t *testing.T) {
	k := routingKey(1, "https://api.example.test/chat")
	raw, _ := json.Marshal(k)
	if strings.Contains(string(raw), k.Secret) {
		t.Fatal("secret serializes")
	}
	for _, debug := range []string{fmt.Sprintf("%+v", k), fmt.Sprintf("%#v", k), fmt.Sprintf("%+v", RouteLease{Candidate: k}), fmt.Sprintf("%#v", RouteLease{Candidate: k})} {
		if strings.Contains(debug, k.Secret) {
			t.Fatal("secret in debug formatting")
		}
	}
}

func TestRouterHotConfigAndStoreFailureDoNotUseStaleFallback(t *testing.T) {
	s := &routingFixtureStore{}
	fallbackCalls := 0
	fallback := fixtureRoutingProvider{fn: func(context.Context, GenerateRequest) (GenerateResult, error) {
		fallbackCalls++
		return GenerateResult{JSON: json.RawMessage(`{}`)}, nil
	}}
	r := NewRouter(s, fallback, RouterConfig{AllowLocalEndpoint: true})
	if _, err := r.Generate(context.Background(), routingRequest()); err != nil {
		t.Fatal(err)
	}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { _, _ = w.Write([]byte(routingSuccess)) }))
	defer srv.Close()
	s.managed = true
	s.keys = []RouteCandidate{routingKey(1, srv.URL)}
	if _, err := r.Generate(context.Background(), routingRequest()); err != nil || fallbackCalls != 1 {
		t.Fatal("new managed pool not immediately consumed", err)
	}
	s.configureErr = errors.New("database secret-fixture-never-log")
	if r.Ready() {
		t.Fatal("failed store reported ready")
	}
	_, err := r.Generate(context.Background(), routingRequest())
	if err == nil || strings.Contains(err.Error(), "secret-fixture") || fallbackCalls != 1 {
		t.Fatal("store failure leaked/fell back")
	}
}

func TestRouterPrefersDifferentProviderOnKnownFailure(t *testing.T) {
	bad := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { w.WriteHeader(429) }))
	defer bad.Close()
	good := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { _, _ = w.Write([]byte(routingSuccess)) }))
	defer good.Close()
	first, second, third := routingKey(1, bad.URL), routingKey(2, bad.URL), routingKey(3, good.URL)
	second.ProviderID = 1
	s := &routingFixtureStore{managed: true, keys: []RouteCandidate{first, second, third}}
	_, err := NewRouter(s, nil, RouterConfig{AllowLocalEndpoint: true}).Generate(context.Background(), routingRequest())
	if err != nil || len(s.acquired) != 2 || s.acquired[1] != 3 {
		t.Fatal("same-project keys exhausted before healthy alternative", err, s.acquired)
	}
	// Preference remains a fallback when every key belongs to one provider.
	third.ProviderID = 1
	s = &routingFixtureStore{managed: true, keys: []RouteCandidate{first, third}}
	if _, err := NewRouter(s, nil, RouterConfig{AllowLocalEndpoint: true}).Generate(context.Background(), routingRequest()); err != nil {
		t.Fatal("preference excluded only remaining provider", err)
	}
}

func TestRouterPaidSuccessDoesNotRetryIfHealthWriteFails(t *testing.T) {
	calls := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { calls++; _, _ = w.Write([]byte(routingSuccess)) }))
	defer srv.Close()
	s := &routingFixtureStore{managed: true, keys: []RouteCandidate{routingKey(1, srv.URL), routingKey(2, srv.URL)}, finishErr: errors.New("db unavailable")}
	result, err := NewRouter(s, nil, RouterConfig{AllowLocalEndpoint: true}).Generate(context.Background(), routingRequest())
	if err != nil || len(result.JSON) == 0 || calls != 1 {
		t.Fatal("successful paid result lost or retried", err, calls)
	}
}

func TestRouterProviderOutputBudgetCapsRequestedMaximum(t *testing.T) {
	seen := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var body map[string]any
		if json.NewDecoder(r.Body).Decode(&body) != nil {
			t.Fatal("invalid body")
		}
		seen = int(body["max_completion_tokens"].(float64))
		_, _ = w.Write([]byte(routingSuccess))
	}))
	defer srv.Close()
	key := routingKey(1, srv.URL)
	key.MaxOutputTokens = 512
	store := &routingFixtureStore{managed: true, keys: []RouteCandidate{key}}
	in := routingRequest()
	in.MaxOutputTokens = 6000
	_, err := NewRouter(store, nil, RouterConfig{AllowLocalEndpoint: true}).Generate(context.Background(), in)
	if err != nil || seen != 512 {
		t.Fatal("provider cap excluded rather than limiting desired budget", err, seen)
	}
}

const routingTruncated = `{"choices":[{"finish_reason":"length","message":{"content":"{\"reply_text\":"}}],"usage":{"prompt_tokens":11,"completion_tokens":100}}`

func TestRouterTerminalTruncationUsesDifferentProviderAndSameRequestBudget(t *testing.T) {
	var badCalls, goodCalls atomic.Int32
	requests := make(chan map[string]any, 2)
	requestIDs := make(chan string, 2)
	handler := func(response string, calls *atomic.Int32) http.HandlerFunc {
		return func(w http.ResponseWriter, r *http.Request) {
			calls.Add(1)
			var body map[string]any
			if json.NewDecoder(r.Body).Decode(&body) != nil {
				t.Error("invalid provider request")
			}
			requests <- body
			requestIDs <- r.Header.Get("X-Client-Request-Id")
			_, _ = w.Write([]byte(response))
		}
	}
	bad := httptest.NewServer(handler(routingTruncated, &badCalls))
	defer bad.Close()
	good := httptest.NewServer(handler(routingSuccess, &goodCalls))
	defer good.Close()
	first, sibling, other := routingKey(1, bad.URL), routingKey(2, bad.URL), routingKey(3, good.URL)
	sibling.ProviderID = first.ProviderID
	store := &routingFixtureStore{managed: true, keys: []RouteCandidate{first, sibling, other}}
	in := routingRequest()
	validated := 0
	in.ValidateOutput = func(raw json.RawMessage) error {
		validated++
		if string(raw) != `{"reply_text":"baik"}` {
			t.Error("partial output reached action validation")
		}
		return nil
	}
	result, err := NewRouter(store, nil, RouterConfig{AllowLocalEndpoint: true, MaxAttempts: 2}).Generate(context.Background(), in)
	if err != nil || string(result.JSON) != `{"reply_text":"baik"}` || badCalls.Load() != 1 || goodCalls.Load() != 1 || validated != 1 ||
		len(store.acquired) != 2 || store.acquired[1] != other.ID {
		t.Fatal("terminal truncation did not use exactly one different provider", err, store.acquired)
	}
	for i := 0; i < 2; i++ {
		body := <-requests
		if body["max_completion_tokens"] != float64(in.MaxOutputTokens) || <-requestIDs != in.RequestID {
			t.Fatal("fallback increased the output budget or changed request identity")
		}
		messages := body["messages"].([]any)
		content := messages[1].(map[string]any)["content"].([]any)
		if content[0].(map[string]any)["text"] != string(in.InputJSON) {
			t.Fatal("fallback changed the original request or continued partial output")
		}
	}
	if len(store.outcomes) != 2 || store.outcomes[0].State != "ready" || store.outcomes[0].Code != "incomplete_output" ||
		store.outcomes[0].InputTokens != 11 || store.outcomes[0].OutputTokens != 100 || store.outcomes[1].State != "ready" || store.outcomes[1].Code != "" {
		t.Fatal("truncated and successful route usage were not recorded independently", store.outcomes)
	}
}

func TestRouterTerminalTruncationStopsAtAttemptLimitOrWithoutDifferentProvider(t *testing.T) {
	for _, sameProvider := range []bool{false, true} {
		t.Run(fmt.Sprintf("same_provider_%t", sameProvider), func(t *testing.T) {
			var calls atomic.Int32
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
				calls.Add(1)
				_, _ = w.Write([]byte(routingTruncated))
			}))
			defer server.Close()
			keys := []RouteCandidate{routingKey(1, server.URL), routingKey(2, server.URL), routingKey(3, server.URL)}
			if sameProvider {
				keys[1].ProviderID, keys[2].ProviderID = 1, 1
			}
			store := &routingFixtureStore{managed: true, keys: keys}
			result, err := NewRouter(store, nil, RouterConfig{AllowLocalEndpoint: true, MaxAttempts: 2}).Generate(context.Background(), routingRequest())
			wantCalls := int32(2)
			if sameProvider {
				wantCalls = 1
			}
			if !errors.Is(err, ErrIncomplete) || len(result.JSON) != 0 || calls.Load() != wantCalls || len(store.outcomes) != int(wantCalls) {
				t.Fatal("truncation exceeded its bound or exposed partial output", err, calls.Load())
			}
		})
	}
}

type routingAfterFinishStore struct {
	*routingFixtureStore
	afterFinish func()
}

func (s routingAfterFinishStore) Finish(ctx context.Context, lease RouteLease, outcome RouteOutcome) error {
	err := s.routingFixtureStore.Finish(ctx, lease, outcome)
	if s.afterFinish != nil {
		s.afterFinish()
	}
	return err
}

func TestRouterTerminalTruncationStopsWhenFinishFailsOrContextEnds(t *testing.T) {
	for _, cancelled := range []bool{false, true} {
		t.Run(fmt.Sprintf("cancelled_%t", cancelled), func(t *testing.T) {
			var calls atomic.Int32
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
				calls.Add(1)
				_, _ = w.Write([]byte(routingTruncated))
			}))
			defer server.Close()
			store := routingAfterFinishStore{routingFixtureStore: &routingFixtureStore{managed: true, keys: []RouteCandidate{routingKey(1, server.URL), routingKey(2, server.URL)}}}
			ctx, cancel := context.WithCancel(context.Background())
			defer cancel()
			if cancelled {
				store.afterFinish = cancel
			} else {
				store.finishErr = errors.New("owned fixture unavailable")
			}
			_, err := NewRouter(store, nil, RouterConfig{AllowLocalEndpoint: true, MaxAttempts: 2}).Generate(ctx, routingRequest())
			if err == nil || calls.Load() != 1 || len(store.acquired) != 1 || len(store.outcomes) != 1 {
				t.Fatal("truncation retried after cancellation or failed outcome persistence", err, calls.Load())
			}
		})
	}
}

func TestRouterTruncationFallbackDoesNotBypassProviderRefusal(t *testing.T) {
	var calls atomic.Int32
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		if calls.Add(1) == 1 {
			_, _ = w.Write([]byte(routingTruncated))
			return
		}
		_, _ = w.Write([]byte(`{"choices":[{"finish_reason":"length","message":{"refusal":"private refusal","content":""}}]}`))
	}))
	defer server.Close()
	store := &routingFixtureStore{managed: true, keys: []RouteCandidate{routingKey(1, server.URL), routingKey(2, server.URL), routingKey(3, server.URL)}}
	_, err := NewRouter(store, nil, RouterConfig{AllowLocalEndpoint: true, MaxAttempts: 3}).Generate(context.Background(), routingRequest())
	if !errors.Is(err, ErrRefused) || calls.Load() != 2 || len(store.outcomes) != 2 || store.outcomes[1].Code != "provider_refused" {
		t.Fatal("terminal truncation fallback bypassed a refusal", err, calls.Load())
	}
}
