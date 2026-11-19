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
	"net/url"
	"regexp"
	"strings"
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
	u, err := url.Parse(cfg.Endpoint)
	valid := err == nil && u.Host != "" && u.User == nil && u.Fragment == "" && (u.Scheme == "https" || (cfg.AllowLocalEndpoint && u.Scheme == "http" && (u.Hostname() == "127.0.0.1" || u.Hostname() == "localhost" || u.Hostname() == "::1")))
	client := http.Client{Timeout: cfg.Timeout}
	if cfg.HTTPClient != nil {
		client = *cfg.HTTPClient
		client.Timeout = cfg.Timeout
	} else {
		transport := http.DefaultTransport.(*http.Transport).Clone()
		transport.Proxy = nil
		client.Transport = transport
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
	var input, schema map[string]any
	if len(in.InputJSON) > 256<<10 || len(in.Schema) > 128<<10 || json.Unmarshal(in.InputJSON, &input) != nil || input == nil || json.Unmarshal(in.Schema, &schema) != nil || schema == nil || len(in.Images) > 15 {
		return result, ErrInvalidOutput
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
	body := map[string]any{
		"model": p.config.Model, "store": false, "max_completion_tokens": in.MaxOutputTokens,
		"messages":        []any{map[string]any{"role": "developer", "content": in.Instructions}, map[string]any{"role": "user", "content": content}},
		"response_format": map[string]any{"type": "json_schema", "json_schema": map[string]any{"name": "altverse_author_result", "strict": true, "schema": schema}},
	}
	raw, err := json.Marshal(body)
	if err != nil {
		return result, ErrInvalidOutput
	}
	ctx, cancel := context.WithTimeout(ctx, p.config.Timeout)
	defer cancel()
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
		if errors.Is(ctx.Err(), context.DeadlineExceeded) {
			return result, ErrTimeout
		}
		return result, ErrProvider
	}
	defer response.Body.Close()
	if response.StatusCode == 429 {
		return result, ErrRateLimited
	}
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		return result, ErrProvider
	}
	data, err := io.ReadAll(io.LimitReader(response.Body, (512<<10)+1))
	if err != nil || len(data) > 512<<10 {
		return result, ErrInvalidOutput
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
		return result, ErrInvalidOutput
	}
	choice := out.Choices[0]
	if choice.Message.Refusal != "" || choice.FinishReason == "content_filter" {
		return result, ErrRefused
	}
	if choice.FinishReason == "length" {
		return result, ErrIncomplete
	}
	if choice.FinishReason != "stop" {
		return result, ErrInvalidOutput
	}
	var object map[string]json.RawMessage
	if json.Unmarshal([]byte(choice.Message.Content), &object) != nil || object == nil {
		return result, ErrInvalidOutput
	}
	result = GenerateResult{JSON: json.RawMessage(choice.Message.Content), InputTokens: out.Usage.Input, OutputTokens: out.Usage.Output, ProviderRequestID: response.Header.Get("x-request-id"), Model: out.Model}
	return result, nil
}
