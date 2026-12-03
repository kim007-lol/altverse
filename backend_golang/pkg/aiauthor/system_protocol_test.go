package aiauthor

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestChatProtocolUsesExplicitInstructionRoleWithoutDowngrading(t *testing.T) {
	for _, tc := range []struct{ kind, role string }{
		{"openai_compatible", "developer"},
		{"openai_compatible_system", "system"},
	} {
		t.Run(tc.kind, func(t *testing.T) {
			calls := 0
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				calls++
				var body struct {
					Messages []struct {
						Role    string `json:"role"`
						Content any    `json:"content"`
					} `json:"messages"`
					Store  *bool          `json:"store"`
					Format map[string]any `json:"response_format"`
				}
				if json.NewDecoder(r.Body).Decode(&body) != nil || len(body.Messages) != 2 {
					t.Error("invalid chat request")
					return
				}
				if body.Messages[0].Role != tc.role || body.Messages[0].Content != "Author instructions" || body.Messages[1].Role != "user" || body.Store == nil || *body.Store || body.Format["type"] != "json_schema" {
					t.Error("instruction role, isolation, privacy or strict output changed")
				}
				if r.Header.Get("Authorization") != "Bearer secret-fixture-never-log" {
					t.Error("provider authentication missing")
				}
				_, _ = w.Write([]byte(`{"choices":[{"finish_reason":"stop","message":{"content":"{\"reply_text\":\"baik\"}"}}]}`))
			}))
			defer srv.Close()
			key := routingKey(1, srv.URL)
			key.Kind = tc.kind
			in := routingRequest()
			in.Instructions = "Author instructions"
			out, err := NewRoutingProvider(key, true).Generate(context.Background(), in)
			if err != nil || string(out.JSON) != `{"reply_text":"baik"}` || calls != 1 {
				t.Fatal("explicit chat protocol failed or issued another request", err, calls)
			}
		})
	}
}

func TestChatDeveloperRoleIsNeverAutomaticallyDowngraded(t *testing.T) {
	calls := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		calls++
		w.WriteHeader(http.StatusBadRequest)
		_, _ = w.Write([]byte(`{"error":{"code":"invalid_role","message":"Unexpected message role"}}`))
	}))
	defer srv.Close()
	_, err := NewRoutingProvider(routingKey(1, srv.URL), true).Generate(context.Background(), routingRequest())
	if err == nil || calls != 1 || RoutingOutcome(GenerateResult{}, err).State != "unsupported" {
		t.Fatal("developer protocol silently downgraded instruction role", err, calls)
	}
}

func TestChatSystemProtocolUsesSafeChatEndpointDefault(t *testing.T) {
	endpoint, err := NormalizeRoutingEndpoint("openai_compatible_system", "", "fixture-model")
	if err != nil || endpoint != "https://api.openai.com/v1/chat/completions" || ValidateRoutingEndpoint("openai_compatible_system", endpoint, false) != nil {
		t.Fatal("explicit system protocol endpoint rejected", endpoint, err)
	}
	if ValidateRoutingEndpoint("openai_compatible_system", "https://127.0.0.1/v1/chat/completions", false) == nil {
		t.Fatal("system protocol bypassed endpoint protections")
	}
}
