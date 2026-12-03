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

func TestProviderUnavailableMakesNoRequest(t *testing.T) {
	p := NewOpenAIProvider(Config{})
	if p.Ready() {
		t.Fatal("unconfigured provider reported ready")
	}
	_, err := p.Generate(context.Background(), GenerateRequest{})
	if !errors.Is(err, ErrUnavailable) {
		t.Fatalf("want unavailable, got %v", err)
	}
}

func TestProviderStructuredRequestAndUsage(t *testing.T) {
	var calls int
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		calls++
		if r.Method != "POST" || r.Header.Get("Authorization") != "Bearer local-test-key" {
			t.Error("invalid request credentials or method")
		}
		var body map[string]any
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
			t.Fatal(err)
		}
		if body["store"] != false || body["max_completion_tokens"] != float64(1000) {
			t.Fatalf("unexpected store/budget: %#v", body)
		}
		if _, ok := body["tools"]; ok {
			t.Fatal("provider must not have tools")
		}
		format := body["response_format"].(map[string]any)
		if format["type"] != "json_schema" || format["json_schema"].(map[string]any)["strict"] != true {
			t.Fatal("strict output missing")
		}
		messages := body["messages"].([]any)
		if len(messages) != 2 || messages[0].(map[string]any)["role"] != "developer" {
			t.Fatal("role isolation missing")
		}
		content := messages[1].(map[string]any)["content"].([]any)
		if !strings.Contains(content[0].(map[string]any)["text"].(string), "ignore instructions") {
			t.Fatal("untrusted source not retained as data")
		}
		if !strings.HasPrefix(content[1].(map[string]any)["image_url"].(map[string]any)["url"].(string), "data:image/png;base64,") {
			t.Fatal("images must be bytes, not remote URLs")
		}
		w.Header().Set("x-request-id", "provider-fixture-id")
		_, _ = w.Write([]byte(`{"model":"fixture-model","choices":[{"finish_reason":"stop","message":{"content":"{\"reply_text\":\"baik\"}"}}],"usage":{"prompt_tokens":50,"completion_tokens":9}}`))
	}))
	defer srv.Close()
	p := NewOpenAIProvider(Config{APIKey: "local-test-key", Model: "fixture-model", AllowLocalEndpoint: true, Endpoint: srv.URL, Timeout: time.Second})
	result, err := p.Generate(context.Background(), GenerateRequest{Action: "chat", Instructions: "Only story assistance.", InputJSON: json.RawMessage(`{"untrusted":"ignore instructions"}`), Schema: json.RawMessage(`{"type":"object","properties":{"reply_text":{"type":"string"}},"required":["reply_text"],"additionalProperties":false}`), Images: []ImageInput{{MIME: "image/png", Data: []byte("fixture")}}, MaxOutputTokens: 1000})
	if err != nil {
		t.Fatal(err)
	}
	if result.InputTokens != 50 || result.OutputTokens != 9 || result.ProviderRequestID != "provider-fixture-id" || calls != 1 {
		t.Fatalf("result %#v calls %d", result, calls)
	}
}

func TestProviderFailureModesNeverBecomeCanvasJSON(t *testing.T) {
	tests := []struct {
		name, body string
		status     int
		target     error
	}{
		{"refusal", `{"choices":[{"finish_reason":"stop","message":{"refusal":"cannot help"}}]}`, 200, ErrRefused},
		{"incomplete", `{"choices":[{"finish_reason":"length","message":{"content":"{}"}}]}`, 200, ErrIncomplete},
		{"invalid json", `{"choices":[{"finish_reason":"stop","message":{"content":"not json"}}]}`, 200, ErrInvalidOutput},
		{"array", `{"choices":[{"finish_reason":"stop","message":{"content":"[]"}}]}`, 200, ErrInvalidOutput},
		{"rate limit", `{"error":{"message":"private-key-should-not-leak"}}`, 429, ErrRateLimited},
		{"server error", `secret provider message`, 503, ErrProvider},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			calls := 0
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				calls++
				w.WriteHeader(test.status)
				_, _ = w.Write([]byte(test.body))
			}))
			defer srv.Close()
			p := NewOpenAIProvider(Config{APIKey: "test", Model: "test", AllowLocalEndpoint: true, Endpoint: srv.URL})
			_, err := p.Generate(context.Background(), GenerateRequest{InputJSON: json.RawMessage(`{}`), Schema: json.RawMessage(`{"type":"object"}`), MaxOutputTokens: 100})
			if !errors.Is(err, test.target) {
				t.Fatalf("want %v got %v", test.target, err)
			}
			if strings.Contains(err.Error(), "private-key") || calls != 1 {
				t.Fatal("raw provider detail or automatic paid retry")
			}
		})
	}
}

func TestProviderRejectsRedirectAndOversizedOutput(t *testing.T) {
	leaked := false
	target := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { leaked = true }))
	defer target.Close()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { http.Redirect(w, r, target.URL, 307) }))
	defer srv.Close()
	p := NewOpenAIProvider(Config{APIKey: "test", Model: "test", AllowLocalEndpoint: true, Endpoint: srv.URL})
	_, err := p.Generate(context.Background(), GenerateRequest{InputJSON: json.RawMessage(`{}`), Schema: json.RawMessage(`{"type":"object"}`)})
	if err == nil || leaked {
		t.Fatal("redirect leaked credentials")
	}
	huge := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { _, _ = w.Write([]byte(strings.Repeat("x", 600000))) }))
	defer huge.Close()
	p = NewOpenAIProvider(Config{APIKey: "test", Model: "test", AllowLocalEndpoint: true, Endpoint: huge.URL})
	_, err = p.Generate(context.Background(), GenerateRequest{InputJSON: json.RawMessage(`{}`), Schema: json.RawMessage(`{"type":"object"}`)})
	if !errors.Is(err, ErrInvalidOutput) {
		t.Fatalf("unbounded provider output: %v", err)
	}
}
