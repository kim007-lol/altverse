// Package aiauthor contains bounded, independently testable AI boundaries. It
// deliberately has no database or permission to mutate author/reader content.
package aiauthor

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptrace"
	"regexp"
	"strings"
	"sync/atomic"
	"time"
)

var (
	ErrUnavailable   = errors.New("Penyedia AI belum dikonfigurasi.")
	ErrProvider      = errors.New("Layanan AI belum dapat merespons. Silakan coba lagi.")
	ErrTimeout       = errors.New("Waktu pemrosesan AI habis. Draf kamu tetap aman.")
	ErrRefused       = errors.New("AI belum dapat membantu permintaan ini. Coba ubah instruksinya.")
	ErrIncomplete    = errors.New("Hasil AI belum lengkap. Coba kurangi jumlah adegan.")
	ErrInvalidOutput = errors.New("Hasil AI belum sesuai format yang aman. Draf tidak diubah.")
	ErrRateLimited   = errors.New("Penyedia AI sedang membatasi permintaan. Coba lagi nanti.")
)

type ImageInput struct {
	MIME string
	Data []byte
}
type GenerateRequest struct {
	Action, Instructions, RequestID string
	InputJSON, Schema               json.RawMessage
	Images                          []ImageInput
	MaxOutputTokens                 int
	// ValidateOutput checks the action contract before a route is marked healthy.
	// It must not persist proposals or modify the author's draft.
	ValidateOutput func(json.RawMessage) error `json:"-"`
}

// ProviderAvailability separates installed configuration from current routing
// eligibility. It never contains provider names, endpoints, or credentials.
type ProviderAvailability struct {
	Configured bool       `json:"configured"`
	Available  bool       `json:"available"`
	State      string     `json:"state"`
	RetryAt    *time.Time `json:"retry_at,omitempty"`
}
type GenerateResult struct {
	JSON                      json.RawMessage
	InputTokens, OutputTokens int
	ProviderRequestID, Model  string
}
type Provider interface {
	Ready() bool
	Name() string
	Generate(context.Context, GenerateRequest) (GenerateResult, error)
}
type Config struct {
	APIKey, Model, Endpoint string
	Timeout                 time.Duration
	HTTPClient              *http.Client
	// UseSystemRole is selected only by an explicit legacy routing protocol.
	// Modern OpenAI-compatible requests keep the developer instruction role.
	UseSystemRole bool
	// Only an explicit development/test configuration can use local HTTP.
	AllowLocalEndpoint bool
}
type OpenAIProvider struct {
	config Config
	client *http.Client
	ready  bool
}

func NewOpenAIProvider(cfg Config) *OpenAIProvider {
	cfg.APIKey = strings.TrimSpace(cfg.APIKey)
	cfg.Model = strings.TrimSpace(cfg.Model)
	if cfg.Endpoint == "" {
		cfg.Endpoint = "https://api.openai.com/v1/chat/completions"
	}
	if cfg.Timeout <= 0 || cfg.Timeout > 2*time.Minute {
		cfg.Timeout = 90 * time.Second
	}
	valid := ValidateRoutingEndpoint("openai_compatible", cfg.Endpoint, cfg.AllowLocalEndpoint) == nil
	client := *routingHTTPClient(cfg.Timeout, cfg.AllowLocalEndpoint)
	if cfg.HTTPClient != nil {
		client = *cfg.HTTPClient
		client.Timeout = cfg.Timeout
	}
	// Never forward a provider credential to a redirected endpoint.
	client.CheckRedirect = func(_ *http.Request, _ []*http.Request) error { return http.ErrUseLastResponse }
	return &OpenAIProvider{config: cfg, client: &client, ready: valid && cfg.APIKey != "" && cfg.Model != ""}
}
func (p *OpenAIProvider) Ready() bool  { return p != nil && p.ready }
func (p *OpenAIProvider) Name() string { return "openai" }

var requestIDPattern = regexp.MustCompile(`^[A-Za-z0-9:_-]{1,128}$`)

func (p *OpenAIProvider) Generate(ctx context.Context, in GenerateRequest) (GenerateResult, error) {
	var result GenerateResult
	if !p.Ready() {
		return result, ErrUnavailable
	}
	_, schema, inputErr := validateGenerateInput(in)
	if inputErr != nil {
		return result, inputErr
	}
	if in.MaxOutputTokens <= 0 {
		in.MaxOutputTokens = 4000
	}
	if in.MaxOutputTokens > 16000 || in.MaxOutputTokens < 64 {
		return result, ErrInvalidOutput
	}
	if len(in.Instructions) > 16000 {
		return result, ErrInvalidOutput
	}
	content := []any{map[string]any{"type": "text", "text": string(in.InputJSON)}}
	totalImageBytes := 0
	for _, image := range in.Images {
		totalImageBytes += len(image.Data)
		if len(image.Data) == 0 || len(image.Data) > 5<<20 || totalImageBytes > 24<<20 || (image.MIME != "image/jpeg" && image.MIME != "image/png" && image.MIME != "image/webp") {
			return result, ErrInvalidOutput
		}
		content = append(content, map[string]any{"type": "image_url", "image_url": map[string]any{"url": "data:" + image.MIME + ";base64," + base64.StdEncoding.EncodeToString(image.Data), "detail": "high"}})
	}
	instructionRole := "developer"
	if p.config.UseSystemRole {
		instructionRole = "system"
	}
	body := map[string]any{
		"model": p.config.Model, "store": false, "max_completion_tokens": in.MaxOutputTokens,
		"messages":        []any{map[string]any{"role": instructionRole, "content": in.Instructions}, map[string]any{"role": "user", "content": content}},
		"response_format": map[string]any{"type": "json_schema", "json_schema": map[string]any{"name": "altverse_author_result", "strict": true, "schema": schema}},
	}
	raw, err := json.Marshal(body)
	if err != nil {
		return result, ErrInvalidOutput
	}
	ctx, cancel := context.WithTimeout(ctx, p.config.Timeout)
	defer cancel()
	var wrote atomic.Bool
	ctx = httptrace.WithClientTrace(ctx, &httptrace.ClientTrace{WroteHeaders: func() { wrote.Store(true) }})
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, p.config.Endpoint, bytes.NewReader(raw))
	if err != nil {
		return result, ErrProvider
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")
	req.Header.Set("Authorization", "Bearer "+p.config.APIKey)
	if requestIDPattern.MatchString(in.RequestID) {
		req.Header.Set("X-Client-Request-Id", in.RequestID)
	}
	response, err := p.client.Do(req)
	if err != nil {
		return result, routingNetworkFailure(ctx, wrote.Load())
	}
	defer response.Body.Close()
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		return result, routingHTTPFailure(response)
	}
	data, err := io.ReadAll(io.LimitReader(response.Body, (512<<10)+1))
	if err != nil {
		return result, routingNetworkFailure(ctx, true)
	}
	if len(data) > 512<<10 {
		return result, invalidCompletedOutput()
	}
	var out struct {
		Model   string `json:"model"`
		Choices []struct {
			FinishReason string `json:"finish_reason"`
			Message      struct {
				Content string `json:"content"`
				Refusal string `json:"refusal"`
			} `json:"message"`
		} `json:"choices"`
		Usage struct {
			Input  int `json:"prompt_tokens"`
			Output int `json:"completion_tokens"`
		} `json:"usage"`
	}
	if json.Unmarshal(data, &out) != nil || len(out.Choices) != 1 {
		return result, invalidCompletedOutput()
	}
	result = GenerateResult{InputTokens: max(0, out.Usage.Input), OutputTokens: max(0, out.Usage.Output), ProviderRequestID: safeProviderRequestID(response.Header.Get("x-request-id"), p.config.APIKey), Model: p.config.Model}
	choice := out.Choices[0]
	if choice.Message.Refusal != "" || choice.FinishReason == "content_filter" {
		return result, ErrRefused
	}
	if choice.FinishReason == "length" {
		return result, ErrIncomplete
	}
	if choice.FinishReason != "stop" {
		return result, invalidCompletedOutput()
	}
	if !validProviderObject(choice.Message.Content, p.config.APIKey) {
		return result, invalidCompletedOutput()
	}
	result.JSON = json.RawMessage(choice.Message.Content)
	return result, nil
}

func validateGenerateInput(in GenerateRequest) (map[string]any, map[string]any, error) {
	var input, schema map[string]any
	if len(in.InputJSON) == 0 || len(in.InputJSON) > 256<<10 || len(in.Schema) > 128<<10 || json.Unmarshal(in.InputJSON, &input) != nil || input == nil || json.Unmarshal(in.Schema, &schema) != nil || schema == nil || len(in.Images) > 15 || len(in.Instructions) > 16000 {
		return nil, nil, ErrInvalidOutput
	}
	if in.MaxOutputTokens != 0 && (in.MaxOutputTokens < 64 || in.MaxOutputTokens > 16000) {
		return nil, nil, ErrInvalidOutput
	}
	total := 0
	for _, image := range in.Images {
		total += len(image.Data)
		if len(image.Data) == 0 || len(image.Data) > 5<<20 || total > 24<<20 || (image.MIME != "image/jpeg" && image.MIME != "image/png" && image.MIME != "image/webp") {
			return nil, nil, ErrInvalidOutput
		}
	}
	return input, schema, nil
}
