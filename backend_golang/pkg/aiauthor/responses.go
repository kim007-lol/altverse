package aiauthor

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptrace"
	"strings"
	"sync/atomic"
)

// responsesProtocolProvider uses the Responses wire format without server-side
// conversation storage or tools. It shares the router's bounded safe transport.
type responsesProtocolProvider struct {
	candidate RouteCandidate
	client    *http.Client
}

func (p *responsesProtocolProvider) Ready() bool  { return p != nil && p.client != nil }
func (p *responsesProtocolProvider) Name() string { return "openai_responses" }
func (p *responsesProtocolProvider) Generate(ctx context.Context, in GenerateRequest) (GenerateResult, error) {
	var empty GenerateResult
	_, schema, err := validateGenerateInput(in)
	if err != nil {
		return empty, err
	}
	budget := in.MaxOutputTokens
	if budget == 0 {
		budget = 4000
	}
	content := []any{map[string]any{"type": "input_text", "text": string(in.InputJSON)}}
	for _, image := range in.Images {
		content = append(content, map[string]any{"type": "input_image", "image_url": "data:" + image.MIME + ";base64," + base64.StdEncoding.EncodeToString(image.Data), "detail": "high"})
	}
	body := map[string]any{
		"model": p.candidate.Model, "store": false, "background": false, "stream": false, "max_output_tokens": budget,
		"input": []any{map[string]any{"role": "developer", "content": in.Instructions}, map[string]any{"role": "user", "content": content}},
		"text":  map[string]any{"format": map[string]any{"type": "json_schema", "name": "altverse_author_result", "strict": true, "schema": schema}},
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
	req.Header.Set("Authorization", "Bearer "+p.candidate.Secret)
	if requestIDPattern.MatchString(in.RequestID) {
		req.Header.Set("X-Client-Request-Id", in.RequestID)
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
	return decodeResponses(data, p.candidate)
}

func decodeResponses(data []byte, candidate RouteCandidate) (GenerateResult, error) {
	var response struct {
		ID, Status string
		Error      *struct{ Code string } `json:"error"`
		Incomplete struct {
			Reason string `json:"reason"`
		} `json:"incomplete_details"`
		Output []struct {
			Type, Role, Status string
			Content            []struct{ Type, Text, Refusal string } `json:"content"`
		} `json:"output"`
		Usage struct {
			Input  int `json:"input_tokens"`
			Output int `json:"output_tokens"`
		} `json:"usage"`
	}
	if json.Unmarshal(data, &response) != nil {
		return GenerateResult{}, invalidCompletedOutput()
	}
	out := GenerateResult{Model: candidate.Model, ProviderRequestID: safeProviderRequestID(response.ID, candidate.Secret), InputTokens: safeTokenSum(response.Usage.Input), OutputTokens: safeTokenSum(response.Usage.Output)}
	for _, item := range response.Output {
		for _, part := range item.Content {
			if part.Type == "refusal" || part.Refusal != "" {
				return out, ErrRefused
			}
		}
	}
	if response.Incomplete.Reason == "content_filter" || response.Error != nil && (response.Error.Code == "content_policy_violation" || response.Error.Code == "content_filter" || response.Error.Code == "safety_violation") {
		return out, ErrRefused
	}
	switch response.Status {
	case "completed":
		if response.Error != nil {
			return out, ErrInvalidOutput
		}
	case "incomplete":
		if response.Incomplete.Reason == "max_output_tokens" {
			return out, ErrIncomplete
		}
		return out, ErrInvalidOutput
	case "failed":
		// A failed generation is terminal. Retrying paid work is not justified
		// merely because the synchronous response contains a provider error.
		return out, &routingFailure{cause: ErrProvider, outcome: RouteOutcome{State: "provider_error", Code: "provider_error"}}
	case "queued", "in_progress", "cancelled":
		return out, routingNetworkFailure(context.Background(), true)
	default:
		return out, ambiguousInvalidOutput()
	}
	var text strings.Builder
	for _, item := range response.Output {
		if item.Type == "reasoning" {
			continue
		}
		if item.Type != "message" || item.Role != "assistant" || item.Status != "completed" {
			return out, invalidCompletedOutput()
		}
		for _, part := range item.Content {
			if part.Type != "output_text" {
				return out, invalidCompletedOutput()
			}
			text.WriteString(part.Text)
		}
	}
	if !validProviderObject(text.String(), candidate.Secret) {
		return out, invalidCompletedOutput()
	}
	out.JSON = json.RawMessage(text.String())
	return out, nil
}
