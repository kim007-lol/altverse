package services

import (
	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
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
		raw, _ := json.Marshal(map[string]any{"canvas_json": value, "summary": "Usulan memperjelas dialog author pada panel yang dipilih."})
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
	for _, tc := range []struct{ action, raw string }{{"chat", `{"reply_text":"Ide cerita yang jelas"}`}, {"digest", `{"summary":"Pertemuan di perpustakaan","detected_characters":["Rani"]}`}, {"blueprint", `{"reply_text":"Rencana awal","blueprint_json":{"title":"Pertemuan","summary":"Rani menemukan pengirim pesan saat mengembalikan buku.","beats":[{"id":"first","title":"Di perpustakaan","description":"Rani mencocokkan tulisan pada pesan dengan catatan peminjam buku."}]}}`}, {"blueprint", `{"reply_text":"","blueprint_json":"` + "```json\\n{\\\"title\\\":\\\"Pertemuan\\\",\\\"summary\\\":\\\"Rani menemukan pengirim pesan.\\\",\\\"beats\\\":[{\\\"id\\\":1,\\\"title\\\":\\\"\\\",\\\"description\\\":\\\"Rani mencocokkan tulisan pada pesan.\\\"}]}\\n```" + `"}`}, {"generate", `{"reply_text":"Menambahkan adegan percakapan di perpustakaan.","summary":"","canvas_json":"` + "```json\\n{\\\"scenes\\\":[{\\\"id\\\":\\\"a\\\",\\\"type\\\":\\\"narasi\\\",\\\"text\\\":\\\"Rani masuk.\\\"}]}\\n```" + `"}`}} {
		if _, err := aiDecodeActionOutput(tc.action, json.RawMessage(tc.raw)); err != nil {
			t.Fatalf("valid %s rejected: %v", tc.action, err)
		}
	}
}

func TestAIInlineEndingContractPreservesOrderedCallTranscriptAcrossBothCompiles(t *testing.T) {
	current := json.RawMessage(`{"format_version":2,"phone":{"format_version":2},"script":{"format_version":2,"flow":{"start":"qc_call","scenes":[{"id":"qc_call","type":"call","title":"Panggilan privat QC","transcript":[{"sender":"Arka","text":"Halo, bukunya ada di perpustakaan?"},{"sender":"Rani","text":"Ada, aku sedang menunggumu di sini."}],"next":"qc_end"},{"id":"qc_end","type":"ending","text":"Mereka sepakat bertemu di perpustakaan."}],"endings":{}}}}`)
	original := string(current)
	ex, err := aiauthor.ExtractModern(current)
	if err != nil {
		t.Fatal(err)
	}
	snap := &repositories.AICanvasSnapshot{Series: models.Series{AuType: "modern"}}
	command := AIStartInput{InsertMode: "append", TargetID: "qc_end", Instruction: "Poles hanya teks adegan penutup."}
	packet := map[string]any{}
	if err := aiPromptDetails(packet, snap, current, aiauthor.CompileOptions{}, command, "inline"); err != nil {
		t.Fatal(err)
	}
	canvas := map[string]any{"scenes": []any{map[string]any{"id": "qc_end", "type": "ending", "text": "Arka menutup panggilan sambil tersenyum. Rani menunggunya di perpustakaan."}}}
	encoded, _ := json.Marshal(canvas)
	for _, value := range []any{string(encoded), canvas} {
		raw, _ := json.Marshal(map[string]any{"canvas_json": value, "summary": "Penutup diperhalus."})
		parsed, err := aiDecodeActionOutput("inline", raw)
		if err != nil {
			t.Fatal(err)
		}
		var first json.RawMessage
		for pass := 0; pass < 2; pass++ {
			_, compiled, err := compileAIProposal(snap, json.RawMessage(parsed.CanvasJSON), command, aiauthor.CompileOptions{}, ex, current)
			if err != nil {
				t.Fatalf("inline validation pass %d rejected safe ending rewrite: %v", pass+1, err)
			}
			if first != nil && string(first) != string(compiled) {
				t.Fatal("router validation and final proposal validation disagree")
			}
			first = compiled
			var doc map[string]any
			if err := json.Unmarshal(compiled, &doc); err != nil {
				t.Fatal(err)
			}
			scenes := doc["script"].(map[string]any)["flow"].(map[string]any)["scenes"].([]any)
			transcript, ok := scenes[0].(map[string]any)["transcript"].([]any)
			if len(scenes) != 2 || !ok || len(transcript) != 2 || transcript[0].(map[string]any)["sender"] != "Arka" ||
				transcript[1].(map[string]any)["text"] != "Ada, aku sedang menunggumu di sini." ||
				scenes[1].(map[string]any)["text"] != "Arka menutup panggilan sambil tersenyum. Rani menunggunya di perpustakaan." {
				t.Fatal("inline ending rewrite changed the call transcript or flow")
			}
		}
		if string(current) != original {
			t.Fatal("validation mutated the original native document")
		}
	}
}
