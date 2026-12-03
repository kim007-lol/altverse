package aiauthor

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptrace"
	"net/url"
	"strings"
	"sync/atomic"
	"time"
)

// NewRoutingProvider creates one server-only transport snapshot for a leased
// credential revision. Config changes affect subsequent leases immediately.
func NewRoutingProvider(candidate RouteCandidate, allowLocal bool) Provider {
	endpoint, err := NormalizeRoutingEndpoint(candidate.Kind, candidate.Endpoint, candidate.Model)
	if err != nil || ValidateRoutingEndpoint(candidate.Kind, endpoint, allowLocal) != nil || candidate.Secret == "" || candidate.Model == "" {
		return unavailableRouteProvider{}
	}
	if candidate.Kind == "gemini" {
		endpoint = strings.ReplaceAll(endpoint, "{model}", url.PathEscape(candidate.Model))
	}
	if candidate.Timeout <= 0 || candidate.Timeout > 2*time.Minute {
		candidate.Timeout = 90 * time.Second
	}
	candidate.Endpoint = endpoint
	var inner Provider
	var client *http.Client
	if candidate.Kind == "openai_compatible" || candidate.Kind == "openai_compatible_system" {
		p := NewOpenAIProvider(Config{APIKey: candidate.Secret, Model: candidate.Model, Endpoint: endpoint, Timeout: candidate.Timeout, AllowLocalEndpoint: allowLocal, UseSystemRole: candidate.Kind == "openai_compatible_system"})
		inner, client = p, p.client
	} else {
		client = routingHTTPClient(candidate.Timeout, allowLocal)
		if candidate.Kind == "openai_responses" {
			inner = &responsesProtocolProvider{candidate: candidate, client: client}
		} else {
			inner = &nativeProtocolProvider{candidate: candidate, client: client}
		}
	}
	return &boundedRouteProvider{inner: inner, client: client, vision: candidate.SupportsVision, maxTokens: candidate.MaxOutputTokens}
}

type unavailableRouteProvider struct{}

func (unavailableRouteProvider) Ready() bool  { return false }
func (unavailableRouteProvider) Name() string { return "unavailable" }
func (unavailableRouteProvider) Generate(context.Context, GenerateRequest) (GenerateResult, error) {
	return GenerateResult{}, &routingFailure{cause: ErrUnavailable, retry: true, outcome: RouteOutcome{State: "unsupported", Code: "invalid_configuration"}}
}

type boundedRouteProvider struct {
	inner     Provider
	client    *http.Client
	vision    bool
	maxTokens int
}

func (p *boundedRouteProvider) Ready() bool  { return p.inner.Ready() }
func (p *boundedRouteProvider) Name() string { return p.inner.Name() }
func (p *boundedRouteProvider) Generate(ctx context.Context, in GenerateRequest) (GenerateResult, error) {
	defer p.client.CloseIdleConnections()
	budget := in.MaxOutputTokens
	if budget == 0 {
		budget = 4000
	}
	if len(in.Images) > 0 && !p.vision || p.maxTokens > 0 && p.maxTokens < 64 {
		return GenerateResult{}, &routingFailure{cause: ErrUnavailable, retry: true, outcome: RouteOutcome{State: "unsupported", Code: "capability_mismatch"}}
	}
	if p.maxTokens > 0 {
		in.MaxOutputTokens = min(budget, p.maxTokens)
	}
	return p.inner.Generate(ctx, in)
}

type nativeProtocolProvider struct {
	candidate RouteCandidate
	client    *http.Client
}

func (p *nativeProtocolProvider) Ready() bool  { return p != nil && p.client != nil }
func (p *nativeProtocolProvider) Name() string { return p.candidate.Kind }
func (p *nativeProtocolProvider) Generate(ctx context.Context, in GenerateRequest) (GenerateResult, error) {
	var empty GenerateResult
	_, schema, err := validateGenerateInput(in)
	if err != nil {
		return empty, err
	}
	budget := in.MaxOutputTokens
	if budget == 0 {
		budget = 4000
	}
	var body map[string]any
	if p.candidate.Kind == "anthropic" {
		content := []any{map[string]any{"type": "text", "text": string(in.InputJSON)}}
		for _, image := range in.Images {
			content = append(content, map[string]any{"type": "image", "source": map[string]any{"type": "base64", "media_type": image.MIME, "data": base64.StdEncoding.EncodeToString(image.Data)}})
		}
		body = map[string]any{"model": p.candidate.Model, "max_tokens": budget, "system": in.Instructions, "messages": []any{map[string]any{"role": "user", "content": content}}, "output_config": map[string]any{"format": map[string]any{"type": "json_schema", "schema": schema}}}
	} else {
		parts := []any{map[string]any{"text": string(in.InputJSON)}}
		for _, image := range in.Images {
			parts = append(parts, map[string]any{"inlineData": map[string]any{"mimeType": image.MIME, "data": base64.StdEncoding.EncodeToString(image.Data)}})
		}
		body = map[string]any{"systemInstruction": map[string]any{"parts": []any{map[string]any{"text": in.Instructions}}}, "contents": []any{map[string]any{"role": "user", "parts": parts}}, "generationConfig": map[string]any{"maxOutputTokens": budget, "responseMimeType": "application/json", "responseJsonSchema": schema}}
	}
	raw, err := json.Marshal(body)
	if err != nil {
		return empty, ErrInvalidOutput
	}
	ctx, cancel := context.WithTimeout(ctx, p.candidate.Timeout)
	defer cancel()
	var wrote atomic.Bool
	ctx = httptrace.WithClientTrace(ctx, &httptrace.ClientTrace{WroteHeaders: func() { wrote.Store(true) }})
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, p.candidate.Endpoint, bytes.NewReader(raw))
	if err != nil {
		return empty, ErrProvider
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")
	if requestIDPattern.MatchString(in.RequestID) {
		req.Header.Set("X-Client-Request-Id", in.RequestID)
	}
	if p.candidate.Kind == "anthropic" {
		req.Header.Set("Authorization", "Bearer "+p.candidate.Secret)
		req.Header.Set("anthropic-version", "2026-10-21")
	} else {
		req.Header.Set("x-goog-api-key", p.candidate.Secret)
	}
	response, err := p.client.Do(req)
	if err != nil {
		return empty, routingNetworkFailure(ctx, wrote.Load())
	}
	defer response.Body.Close()
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		return empty, routingHTTPFailure(response)
	}
	data, err := io.ReadAll(io.LimitReader(response.Body, (512<<10)+1))
	if err != nil {
		return empty, routingNetworkFailure(ctx, true)
	}
	if len(data) > 512<<10 {
		return empty, invalidCompletedOutput()
	}
	if p.candidate.Kind == "anthropic" {
		return decodeAnthropic(data, p.candidate)
	}
	return decodeGemini(data, p.candidate, response.Header.Get("x-request-id"))
}

func decodeAnthropic(data []byte, c RouteCandidate) (GenerateResult, error) {
	var response struct {
		ID         string                        `json:"id"`
		Content    []struct{ Type, Text string } `json:"content"`
		StopReason string                        `json:"stop_reason"`
		Usage      struct {
			Input         int `json:"input_tokens"`
			Output        int `json:"output_tokens"`
			CacheCreation int `json:"cache_creation_input_tokens"`
			CacheRead     int `json:"cache_read_input_tokens"`
		} `json:"usage"`
	}
	if json.Unmarshal(data, &response) != nil {
		return GenerateResult{}, invalidCompletedOutput()
	}
	out := GenerateResult{Model: c.Model, ProviderRequestID: safeProviderRequestID(response.ID, c.Secret), InputTokens: safeTokenSum(response.Usage.Input, response.Usage.CacheCreation, response.Usage.CacheRead), OutputTokens: safeTokenSum(response.Usage.Output)}
	if response.StopReason == "max_tokens" {
		return out, ErrIncomplete
	}
	if response.StopReason == "refusal" {
		return out, ErrRefused
	}
	if response.StopReason != "end_turn" {
		return out, invalidCompletedOutput()
	}
	var text strings.Builder
	for _, part := range response.Content {
		if part.Type != "text" {
			return out, invalidCompletedOutput()
		}
		text.WriteString(part.Text)
	}
	if !validProviderObject(text.String(), c.Secret) {
		return out, invalidCompletedOutput()
	}
	out.JSON = json.RawMessage(text.String())
	return out, nil
}
func decodeGemini(data []byte, c RouteCandidate, headerID string) (GenerateResult, error) {
	var response struct {
		ResponseID     string `json:"responseId"`
		PromptFeedback struct {
			BlockReason string `json:"blockReason"`
		} `json:"promptFeedback"`
		Candidates []struct {
			FinishReason string `json:"finishReason"`
			Content      struct {
				Parts []struct {
					Text    string `json:"text"`
					Thought bool   `json:"thought"`
				} `json:"parts"`
			} `json:"content"`
		} `json:"candidates"`
		Usage struct {
			Input    int `json:"promptTokenCount"`
			Output   int `json:"candidatesTokenCount"`
			Thoughts int `json:"thoughtsTokenCount"`
			Total    int `json:"totalTokenCount"`
		} `json:"usageMetadata"`
	}
	if json.Unmarshal(data, &response) != nil {
		return GenerateResult{}, invalidCompletedOutput()
	}
	id := response.ResponseID
	if id == "" {
		id = headerID
	}
	out := GenerateResult{Model: c.Model, ProviderRequestID: safeProviderRequestID(id, c.Secret), InputTokens: safeTokenSum(response.Usage.Input), OutputTokens: safeTokenSum(response.Usage.Output, response.Usage.Thoughts)}
	if total := safeTokenSum(response.Usage.Total); total > out.InputTokens+out.OutputTokens {
		out.OutputTokens = total - out.InputTokens
	}
	if response.PromptFeedback.BlockReason != "" {
		return out, ErrRefused
	}
	if len(response.Candidates) != 1 {
		return out, invalidCompletedOutput()
	}
	candidate := response.Candidates[0]
	switch candidate.FinishReason {
	case "MAX_TOKENS":
		return out, ErrIncomplete
	case "SAFETY", "RECITATION", "BLOCKLIST", "PROHIBITED_CONTENT", "SPII":
		return out, ErrRefused
	case "STOP":
	default:
		return out, invalidCompletedOutput()
	}
	var text strings.Builder
	for _, part := range candidate.Content.Parts {
		if !part.Thought {
			text.WriteString(part.Text)
		}
	}
	if !validProviderObject(text.String(), c.Secret) {
		return out, invalidCompletedOutput()
	}
	out.JSON = json.RawMessage(text.String())
	return out, nil
}

func safeTokenSum(values ...int) int {
	total := 0
	for _, n := range values {
		n = max(0, min(n, 1000000000))
		total = min(1000000000, total+n)
	}
	return total
}
func validProviderObject(content, secret string) bool {
	var object map[string]any
	if json.Unmarshal([]byte(content), &object) != nil || object == nil {
		return false
	}
	// Inspect the token stream, rather than only the resulting map: duplicate
	// properties and Unicode escapes must not conceal a reflected credential.
	decoder := json.NewDecoder(strings.NewReader(content))
	for {
		token, err := decoder.Token()
		if err == io.EOF {
			return true
		}
		if err != nil {
			return false
		}
		if text, ok := token.(string); ok && secret != "" && strings.Contains(text, secret) {
			return false
		}
	}
}
