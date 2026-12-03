package aiauthor

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

const responsesFixture = `{"id":"resp_fixture","status":"completed","model":"untrusted-gateway-label","output":[{"type":"reasoning","summary":[]},{"type":"message","role":"assistant","status":"completed","content":[{"type":"output_text","text":"{\"reply_text\":"},{"type":"output_text","text":"\"baik\"}"}]}],"usage":{"input_tokens":13,"output_tokens":9,"output_tokens_details":{"reasoning_tokens":6}}}`

func responsesKey(endpoint string) RouteCandidate {
	key := routingKey(1, endpoint)
	key.Kind = "openai_responses"
	return key
}

func TestResponsesStrictStructuredVisionRequestAndUsage(t *testing.T) {
	calls := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		calls++
		if r.Method != http.MethodPost || r.URL.Path != "/v1/responses" || r.URL.RawQuery != "" {
			t.Errorf("invalid request target: %s %s", r.Method, r.URL.Path)
		}
		if r.Header.Get("Authorization") != "Bearer secret-fixture-never-log" || r.Header.Get("X-Client-Request-Id") != "owned-qc-request" || r.Header.Get("Content-Type") != "application/json" || r.Header.Get("Accept") != "application/json" {
			t.Error("missing Responses request headers")
		}
		var body map[string]any
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
			t.Error("invalid request JSON")
			return
		}
		if body["model"] != "fixture-model" || body["store"] != false || body["background"] != false || body["stream"] != false || body["max_output_tokens"] != float64(80) {
			t.Error("missing privacy, synchronous generation, model or bounded output settings")
		}
		format := body["text"].(map[string]any)["format"].(map[string]any)
		if format["type"] != "json_schema" || format["strict"] != true || format["name"] != "altverse_author_result" || format["schema"].(map[string]any)["type"] != "object" {
			t.Error("strict Responses JSON schema missing")
		}
		messages := body["input"].([]any)
		if len(messages) != 2 || messages[0].(map[string]any)["role"] != "developer" || messages[0].(map[string]any)["content"] != "Instruksi author" || messages[1].(map[string]any)["role"] != "user" {
			t.Error("developer and user input separation lost")
		}
		content := messages[1].(map[string]any)["content"].([]any)
		if content[0].(map[string]any)["type"] != "input_text" || content[0].(map[string]any)["text"] != `{"prompt":"halo"}` {
			t.Error("user JSON input changed")
		}
		image := content[1].(map[string]any)
		if image["type"] != "input_image" || image["image_url"] != "data:image/png;base64,AQID" || image["detail"] != "high" {
			t.Error("Responses inline image is invalid")
		}
		for _, legacy := range []string{"messages", "response_format", "max_completion_tokens", "tools"} {
			if _, ok := body[legacy]; ok {
				t.Errorf("unexpected request property %s", legacy)
			}
		}
		_, _ = w.Write([]byte(responsesFixture))
	}))
	defer srv.Close()
	key := responsesKey(srv.URL + "/v1/responses")
	key.MaxOutputTokens = 80
	in := routingRequest()
	in.InputJSON = json.RawMessage(`{"prompt":"halo"}`)
	in.Instructions = "Instruksi author"
	in.Images = []ImageInput{{MIME: "image/png", Data: []byte{1, 2, 3}}}
	provider := NewRoutingProvider(key, true)
	if !provider.Ready() || provider.Name() != "openai_responses" {
		t.Fatal("Responses protocol is not available")
	}
	out, err := provider.Generate(context.Background(), in)
	if err != nil || string(out.JSON) != `{"reply_text":"baik"}` || calls != 1 {
		t.Fatal("Responses output was not decoded", err, calls)
	}
	if out.Model != key.Model || out.ProviderRequestID != "resp_fixture" || out.InputTokens != 13 || out.OutputTokens != 9 {
		t.Fatal("configured model, response ID, or nonduplicated usage changed", out)
	}
}

func TestResponsesManagedRouterRetriesOnlySafeTerminalFailures(t *testing.T) {
	for _, tc := range []struct {
		name, body, state string
		want              error
		retry             bool
	}{
		{"refusal", `{"status":"completed","output":[{"type":"message","role":"assistant","status":"completed","content":[{"type":"refusal","refusal":"private upstream refusal"}]}]}`, "ready", ErrRefused, false},
		{"token_limit", `{"status":"incomplete","incomplete_details":{"reason":"max_output_tokens"}}`, "ready", ErrIncomplete, true},
		{"content_filter", `{"status":"incomplete","incomplete_details":{"reason":"content_filter"}}`, "ready", ErrRefused, false},
		{"failed", `{"status":"failed","error":{"code":"server_error","message":"private upstream failure"}}`, "provider_error", ErrProvider, false},
		{"queued", `{"status":"queued"}`, "unknown_result", ErrProvider, false},
		{"in_progress", `{"status":"in_progress"}`, "unknown_result", ErrProvider, false},
		{"cancelled", `{"status":"cancelled"}`, "unknown_result", ErrProvider, false},
		{"missing_status", `{"output":[]}`, "unknown_result", ErrInvalidOutput, false},
		{"empty", `{"status":"completed","output":[]}`, "provider_error", ErrInvalidOutput, true},
		{"tool_call", `{"status":"completed","output":[{"type":"function_call","arguments":"{}"}]}`, "provider_error", ErrInvalidOutput, true},
		{"incomplete_message", `{"status":"completed","output":[{"type":"message","role":"assistant","status":"incomplete","content":[{"type":"output_text","text":"{}"}]}]}`, "provider_error", ErrInvalidOutput, true},
		{"user_message", `{"status":"completed","output":[{"type":"message","role":"user","status":"completed","content":[{"type":"output_text","text":"{}"}]}]}`, "provider_error", ErrInvalidOutput, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			calls := 0
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
				calls++
				_, _ = w.Write([]byte(tc.body))
			}))
			defer srv.Close()
			first, second := responsesKey(srv.URL), responsesKey(srv.URL)
			second.ID, second.ProviderID = 2, 2
			store := &routingFixtureStore{managed: true, keys: []RouteCandidate{first, second}}
			out, err := NewRouter(store, nil, RouterConfig{AllowLocalEndpoint: true}).Generate(context.Background(), routingRequest())
			wantCalls := 1
			if tc.retry {
				wantCalls = 2
			}
			if !errors.Is(err, tc.want) || calls != wantCalls || len(out.JSON) != 0 || strings.Contains(err.Error(), "private upstream") {
				t.Fatal("unsafe terminal Responses behavior", err, calls)
			}
			wantOutcomes := 1
			if tc.retry {
				wantOutcomes = 2
			}
			if len(store.outcomes) != wantOutcomes || store.outcomes[0].State != tc.state {
				t.Fatal("incorrect terminal health state", store.outcomes)
			}
		})
	}
}

func TestResponsesRejectsReflectedCredentialAndUnsafeRequestID(t *testing.T) {
	for _, content := range []string{`{"reply_text":"secret-fixture-never-log"}`, `{"reply_text":"s\u0065cret-fixture-never-log"}`, `{"reply_text":"s\u0065cret-fixture-never-log","reply_text":"safe"}`} {
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.Header.Get("X-Client-Request-Id") != "" {
				t.Error("invalid client request identifier forwarded")
			}
			part, _ := json.Marshal(content)
			_, _ = fmt.Fprintf(w, `{"id":"secret-fixture-never-log","status":"completed","output":[{"type":"message","role":"assistant","status":"completed","content":[{"type":"output_text","text":%s}]}]}`, part)
		}))
		in := routingRequest()
		in.RequestID = "invalid request identifier"
		out, err := NewRoutingProvider(responsesKey(srv.URL), true).Generate(context.Background(), in)
		srv.Close()
		if !errors.Is(err, ErrInvalidOutput) || len(out.JSON) != 0 || out.ProviderRequestID != "" || strings.Contains(err.Error(), "secret-fixture-never-log") {
			t.Fatal("reflected credential escaped Responses boundary")
		}
	}
}

func TestResponsesHTTPFailuresRemainSafeForRouting(t *testing.T) {
	for _, tc := range []struct {
		status      int
		code, state string
	}{
		{401, "invalid_api_key", "invalid"},
		{429, "rate_limit_exceeded", "rate_limited"},
		{429, "insufficient_quota", "quota_exhausted"},
		{400, "chat_completions_disabled", "unsupported"},
	} {
		t.Run(tc.code, func(t *testing.T) {
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
				w.WriteHeader(tc.status)
				_, _ = fmt.Fprintf(w, `{"error":{"code":%q,"message":"secret-fixture-never-log"}}`, tc.code)
			}))
			defer srv.Close()
			_, err := NewRoutingProvider(responsesKey(srv.URL), true).Generate(context.Background(), routingRequest())
			var failure *routingFailure
			if !errors.As(err, &failure) || !failure.retry || failure.outcome.State != tc.state || failure.outcome.HTTPStatus != tc.status || strings.Contains(err.Error(), "secret-fixture-never-log") {
				t.Fatal("HTTP rejection was misclassified", err)
			}
			if tc.code == "chat_completions_disabled" && failure.outcome.Code != "unsupported_configuration" {
				t.Fatal("protocol rejection mislabeled as invalid credential")
			}
		})
	}
}

func TestResponsesReadTimeoutIsAmbiguousAndNeverRetried(t *testing.T) {
	calls := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		calls++
		w.WriteHeader(200)
		w.(http.Flusher).Flush()
		time.Sleep(70 * time.Millisecond)
	}))
	defer srv.Close()
	first, second := responsesKey(srv.URL), responsesKey(srv.URL)
	first.Timeout, second.Timeout = 10*time.Millisecond, 10*time.Millisecond
	second.ID, second.ProviderID = 2, 2
	store := &routingFixtureStore{managed: true, keys: []RouteCandidate{first, second}}
	_, err := NewRouter(store, nil, RouterConfig{AllowLocalEndpoint: true}).Generate(context.Background(), routingRequest())
	if !errors.Is(err, ErrTimeout) || calls != 1 || len(store.outcomes) != 1 || store.outcomes[0].State != "unknown_result" {
		t.Fatal("ambiguous Responses read was retried or misclassified", err, calls)
	}
}

func TestResponsesRejectsInvalidInputsBeforeNetwork(t *testing.T) {
	calls := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { calls++ }))
	defer srv.Close()
	for _, mutate := range []func(*GenerateRequest){
		func(in *GenerateRequest) { in.InputJSON = json.RawMessage(`[]`) },
		func(in *GenerateRequest) { in.Schema = json.RawMessage(`null`) },
		func(in *GenerateRequest) { in.MaxOutputTokens = 63 },
		func(in *GenerateRequest) { in.Images = []ImageInput{{MIME: "image/svg+xml", Data: []byte("image")}} },
	} {
		in := routingRequest()
		mutate(&in)
		_, err := NewRoutingProvider(responsesKey(srv.URL), true).Generate(context.Background(), in)
		if !errors.Is(err, ErrInvalidOutput) || calls != 0 {
			t.Fatal("invalid Responses input reached network", err, calls)
		}
	}
}

func TestResponsesEndpointDefaultAndValidation(t *testing.T) {
	endpoint, err := NormalizeRoutingEndpoint("openai_responses", "", "fixture-model")
	if err != nil || endpoint != "https://api.openai.com/v1/responses" || ValidateRoutingEndpoint("openai_responses", endpoint, false) != nil {
		t.Fatal("Responses default endpoint is not supported", endpoint, err)
	}
	for _, endpoint := range []string{"https://127.0.0.1/responses", "https://user:pass@api.example.com/responses", "https://api.example.com/responses?api_key=fixture", "http://api.example.com/responses"} {
		if ValidateRoutingEndpoint("openai_responses", endpoint, false) == nil {
			t.Fatal("unsafe Responses endpoint accepted")
		}
	}
}
