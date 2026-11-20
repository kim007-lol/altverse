package aiauthor

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestNativeProtocolStructuredVisionAndUsage(t *testing.T) {
	for _, kind := range []string{"anthropic", "gemini"} {
		t.Run(kind, func(t *testing.T) {
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if r.URL.RawQuery != "" {
					t.Error("credential query forbidden")
				}
				var body map[string]any
				if json.NewDecoder(r.Body).Decode(&body) != nil {
					t.Fatal("invalid native body")
				}
				if kind == "anthropic" {
					if r.Header.Get("Authorization") != "Bearer secret-fixture-never-log" || r.Header.Get("anthropic-version") != "2026-10-21" {
						t.Error("missing native authentication/version")
					}
					format := body["output_config"].(map[string]any)["format"].(map[string]any)
					if format["type"] != "json_schema" {
						t.Fatal("strict schema missing")
					}
					if _, ok := body["output_format"]; ok {
						t.Fatal("deprecated output format used")
					}
					messages := body["messages"].([]any)
					content := messages[0].(map[string]any)["content"].([]any)
					if content[1].(map[string]any)["source"].(map[string]any)["type"] != "base64" {
						t.Fatal("image not inline bytes")
					}
					_, _ = w.Write([]byte(`{"id":"msg_fixture","content":[{"type":"text","text":"{\"reply_text\":\"baik\"}"}],"stop_reason":"end_turn","usage":{"input_tokens":3,"cache_creation_input_tokens":4,"cache_read_input_tokens":5,"output_tokens":2}}`))
				} else {
					if r.Header.Get("x-goog-api-key") != "secret-fixture-never-log" {
						t.Error("missing native Google authentication")
					}
					cfg := body["generationConfig"].(map[string]any)
					if cfg["responseMimeType"] != "application/json" || cfg["responseJsonSchema"] == nil {
						t.Fatal("native structured output missing")
					}
					contents := body["contents"].([]any)
					parts := contents[0].(map[string]any)["parts"].([]any)
					if parts[1].(map[string]any)["inlineData"].(map[string]any)["mimeType"] != "image/png" {
						t.Fatal("native image missing")
					}
					_, _ = w.Write([]byte(`{"responseId":"gemini_fixture","candidates":[{"finishReason":"STOP","content":{"parts":[{"thought":true,"text":"do not expose reasoning"},{"text":"{\"reply_text\":\"baik\"}"}]}}],"usageMetadata":{"promptTokenCount":3,"candidatesTokenCount":2,"thoughtsTokenCount":4,"totalTokenCount":9}}`))
				}
			}))
			defer srv.Close()
			key := routingKey(1, srv.URL)
			key.Kind = kind
			p := NewRoutingProvider(key, true)
			in := routingRequest()
			in.Instructions = "Story assistance"
			in.Images = []ImageInput{{MIME: "image/png", Data: []byte("fixture")}}
			res, err := p.Generate(context.Background(), in)
			if err != nil {
				t.Fatal(err)
			}
			if !strings.Contains(string(res.JSON), "baik") || strings.Contains(string(res.JSON), "reasoning") {
				t.Fatal("unexpected native result")
			}
			if kind == "anthropic" && (res.InputTokens != 12 || res.OutputTokens != 2) {
				t.Fatal("native cache tokens missing", res)
			}
			if kind == "gemini" && (res.InputTokens != 3 || res.OutputTokens != 6) {
				t.Fatal("native thought tokens missing", res)
			}
		})
	}
}

func TestProtocolNeverReturnsCredentialEvenWhenUpstreamReflectsIt(t *testing.T) {
	for _, kind := range []string{"openai_compatible", "anthropic", "gemini"} {
		t.Run(kind, func(t *testing.T) {
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				switch kind {
				case "openai_compatible":
					_, _ = w.Write([]byte(`{"choices":[{"finish_reason":"stop","message":{"content":"{\"reply_text\":\"secret-fixture-never-log\"}"}}]}`))
				case "anthropic":
					_, _ = w.Write([]byte(`{"content":[{"type":"text","text":"{\"reply_text\":\"secret-fixture-never-log\"}"}],"stop_reason":"end_turn"}`))
				case "gemini":
					_, _ = w.Write([]byte(`{"candidates":[{"finishReason":"STOP","content":{"parts":[{"text":"{\"reply_text\":\"secret-fixture-never-log\"}"}]}}]}`))
				}
			}))
			defer srv.Close()
			key := routingKey(1, srv.URL)
			key.Kind = kind
			res, err := NewRoutingProvider(key, true).Generate(context.Background(), routingRequest())
			if err == nil || len(res.JSON) > 0 || strings.Contains(err.Error(), key.Secret) {
				t.Fatal("reflected credential escaped transport boundary")
			}
		})
	}
}

func TestProviderLongCooldownAndQuotaClassification(t *testing.T) {
	for _, tc := range []struct {
		status              int
		body, header, state string
	}{{429, `{"error":{"code":"rate_limit_exceeded"}}`, "864000", "rate_limited"}, {429, `{"error":{"code":"insufficient_quota","message":"secret-fixture-never-log"}}`, "", "quota_exhausted"}, {402, `{"error":{}}`, "", "quota_exhausted"}} {
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			w.Header().Set("Retry-After", tc.header)
			w.WriteHeader(tc.status)
			_, _ = w.Write([]byte(tc.body))
		}))
		_, err := NewRoutingProvider(routingKey(1, srv.URL), true).Generate(context.Background(), routingRequest())
		srv.Close()
		out := RoutingOutcome(GenerateResult{}, err)
		if out.State != tc.state {
			t.Fatal("incorrect provider health", out)
		}
		if tc.header != "" && out.RetryAt.Before(time.Now().Add(9*24*time.Hour)) {
			t.Fatal("provider minimum Retry-After capped early", out.RetryAt)
		}
	}
}

func TestProviderExplicitRecoveryHintReplacesDefaultCooldown(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Retry-After", "3600")
		w.WriteHeader(429)
		_, _ = w.Write([]byte(`{"error":{"code":"insufficient_quota"}}`))
	}))
	defer srv.Close()
	_, err := NewRoutingProvider(routingKey(1, srv.URL), true).Generate(context.Background(), routingRequest())
	out := RoutingOutcome(GenerateResult{}, err)
	if time.Until(out.RetryAt) < 59*time.Minute || time.Until(out.RetryAt) > 61*time.Minute {
		t.Fatal("explicit recovery ignored for default", out.RetryAt)
	}
}

func TestProtocolObjectRejectsEscapedAndDuplicateCredentialValues(t *testing.T) {
	for _, content := range []string{`{"reply_text":"s\u0065cret-fixture-never-log"}`, `{"reply_text":"s\u0065cret-fixture-never-log","reply_text":"safe"}`} {
		if validProviderObject(content, "secret-fixture-never-log") {
			t.Fatal("escaped/duplicate credential accepted")
		}
	}
}

func TestExplicitProviderPolicyRejectionIsNotRoutedAround(t *testing.T) {
	calls := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		calls++
		w.WriteHeader(403)
		_, _ = w.Write([]byte(`{"error":{"code":"content_policy_violation"}}`))
	}))
	defer srv.Close()
	store := &routingFixtureStore{managed: true, keys: []RouteCandidate{routingKey(1, srv.URL), routingKey(2, srv.URL)}}
	_, err := NewRouter(store, nil, RouterConfig{AllowLocalEndpoint: true}).Generate(context.Background(), routingRequest())
	if !errors.Is(err, ErrRefused) || calls != 1 || store.outcomes[0].State != "ready" {
		t.Fatal("policy rejection bypassed or key mislabeled", err, calls, store.outcomes)
	}
}

func TestProtocolTimeoutWhileReadingIsAmbiguousNotMalformedJSON(t *testing.T) {
	for _, kind := range []string{"openai_compatible", "anthropic", "gemini"} {
		t.Run(kind, func(t *testing.T) {
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				w.WriteHeader(200)
				w.(http.Flusher).Flush()
				time.Sleep(80 * time.Millisecond)
			}))
			defer srv.Close()
			key := routingKey(1, srv.URL)
			key.Kind = kind
			key.Timeout = 10 * time.Millisecond
			_, err := NewRoutingProvider(key, true).Generate(context.Background(), routingRequest())
			if !errors.Is(err, ErrTimeout) || RoutingOutcome(GenerateResult{}, err).State != "unknown_result" {
				t.Fatal("response read timeout misclassified", err)
			}
		})
	}
}
