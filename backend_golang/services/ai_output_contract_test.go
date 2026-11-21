package services

import (
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/pkg/r2"
	"context"
	"encoding/json"
	"errors"
	"testing"
)

type aiAvailabilityFixture struct {
	readyCalls int
	view       aiauthor.ProviderAvailability
	err        error
}

func (p *aiAvailabilityFixture) Name() string { return "fixture" }
func (p *aiAvailabilityFixture) Ready() bool  { p.readyCalls++; return false }
func (p *aiAvailabilityFixture) Generate(context.Context, aiauthor.GenerateRequest) (aiauthor.GenerateResult, error) {
	return aiauthor.GenerateResult{}, aiauthor.ErrProvider
}
func (p *aiAvailabilityFixture) Availability(context.Context) (aiauthor.ProviderAvailability, error) {
	return p.view, p.err
}
func TestAIAvailabilityUsesLiveHealthWithoutOneSecondReadyProbe(t *testing.T) {
	p := &aiAvailabilityFixture{view: aiauthor.ProviderAvailability{Configured: true, Available: false, State: "exhausted"}}
	svc := NewAIStudioService(nil, p, &aiCleanupStore{}, &r2.Client{}, nil)
	view := svc.availability(context.Background())
	if p.readyCalls != 0 || !view.Configured || view.Available || view.State != "exhausted" {
		t.Fatalf("configuration/availability conflated: %+v readyCalls=%d", view, p.readyCalls)
	}
	p.err = context.DeadlineExceeded
	p.view = aiauthor.ProviderAvailability{}
	view = svc.availability(context.Background())
	if view.State != "unavailable" || aiAvailabilityReason(view) == aiAvailabilityReason(aiauthor.ProviderAvailability{State: "unconfigured"}) {
		t.Fatal("temporary read failure mislabeled missing config")
	}
}

func TestAIActionOutputNormalizesOnlyKnownStructuredFields(t *testing.T) {
	for _, value := range []any{`{"panels":[{"doc":{"text":"Dialog author"}}]}`, map[string]any{"panels": []any{map[string]any{"doc": map[string]any{"text": "Dialog author"}}}}} {
		raw, _ := json.Marshal(map[string]any{"canvas_json": value})
		out, err := aiDecodeActionOutput("inline", raw)
		if err != nil || !json.Valid([]byte(out.CanvasJSON)) {
			t.Fatalf("equivalent structured output rejected: %v", err)
		}
	}
	for _, raw := range []string{`{"reply_text":{"text":"bad type"}}`, `{"canvas_json":[]}`, `{"canvas_json":"bad json"}`} {
		if _, err := aiDecodeActionOutput("inline", json.RawMessage(raw)); !errors.Is(err, aiauthor.ErrInvalidOutput) {
			t.Fatalf("unsafe output accepted: %s %v", raw, err)
		}
	}
}
func TestAIActionOutputRejectsMissingActionContent(t *testing.T) {
	for _, action := range []string{"chat", "blueprint", "digest", "generate", "inline"} {
		if _, err := aiDecodeActionOutput(action, json.RawMessage(`{}`)); !errors.Is(err, aiauthor.ErrInvalidOutput) {
			t.Fatalf("empty %s accepted: %v", action, err)
		}
	}
	for _, tc := range []struct{ action, raw string }{{"chat", `{"reply_text":"Ide cerita yang jelas"}`}, {"digest", `{"summary":"Pertemuan di perpustakaan","detected_characters":["Rani"]}`}, {"blueprint", `{"reply_text":"Rencana awal","blueprint_json":{"title":"Pertemuan","beats":[{"id":"first","title":"Di perpustakaan"}]}}`}} {
		if _, err := aiDecodeActionOutput(tc.action, json.RawMessage(tc.raw)); err != nil {
			t.Fatalf("valid %s rejected: %v", tc.action, err)
		}
	}
}
