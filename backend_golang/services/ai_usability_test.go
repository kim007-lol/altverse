package services

import (
	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/pkg/classic"
	"aureader/backend/repositories"
	"encoding/json"
	"errors"
	"fmt"
	"reflect"
	"strings"
	"testing"
	"time"
	"unicode/utf8"
)

func TestAICanvasNamesUseOwnedCastAndDoNotInventMissingLabels(t *testing.T) {
	snap := &repositories.AICanvasSnapshot{Series: models.Series{AuType: "classic"}, Cast: []models.ClassicCharacter{
		{CharKey: "hero", DisplayName: "Laras", IsProtagonist: true},
		{CharKey: "friend", DisplayName: "Nara\n\u202e Teman"},
		{CharKey: "hidden-raw-id", DisplayName: " "},
		{CharKey: "__proto__", DisplayName: "Unsafe"},
		{CharKey: "constructor", DisplayName: "Unsafe"},
		{CharKey: "prototype", DisplayName: "Unsafe"},
		{CharKey: "broken\nkey", DisplayName: "Unsafe"},
	}}
	want := map[string]string{"hero": "Laras", "friend": "Nara Teman", "me": "Laras", "self": "Laras"}
	if got := aiCanvasCharacterNames(snap, nil); !reflect.DeepEqual(got, want) {
		t.Fatalf("names do not match real cast: %#v", got)
	}
	snap.Cast = append(snap.Cast, models.ClassicCharacter{CharKey: "second", DisplayName: "Dara", IsProtagonist: true})
	if names := aiCanvasCharacterNames(snap, nil); names["me"] != "" || names["self"] != "" {
		t.Fatal("ambiguous protagonist invented a perspective name")
	}
	if got := aiCanvasCharacterNames(&repositories.AICanvasSnapshot{}, nil); got == nil || len(got) != 0 {
		t.Fatalf("missing names must serialize as an empty map, got %#v", got)
	}
}

func TestAICanvasModernNamesAcceptCanonicalAndLegacyForms(t *testing.T) {
	for _, tc := range []struct {
		name, characters string
		want             map[string]string
	}{
		{"canonical", `{"owner":{"id":"laras","name":"Laras","avatar":"private/avatar.png"},"companion":{"key":"nara","name":"Nara"},"people":[{"id":"dara","name":"Dara"},{"id":"missing"}]}`, map[string]string{"laras": "Laras", "nara": "Nara", "dara": "Dara", "me": "Laras", "self": "Laras", "owner": "Laras", "them": "Nara", "companion": "Nara"}},
		{"list", `{"list":[{"key":"legacy","name":"Nama Lama"}]}`, map[string]string{"legacy": "Nama Lama"}},
		{"array", `[{"id":"array-id","name":"Nama Array"}]`, map[string]string{"array-id": "Nama Array"}},
		{"legacy me", `{"me":{"id":"old-owner","name":"Laras"}}`, map[string]string{"old-owner": "Laras", "me": "Laras", "self": "Laras", "owner": "Laras"}},
		{"ambiguous key", `{"people":[{"id":"same","name":"Laras"},{"id":"same","name":"Nara"}]}`, map[string]string{}},
		{"unknown names", `{"owner":{"id":"unknown"},"people":[{"id":"raw-hidden-id"},{"id":"constructor","name":"Unsafe"}]}`, map[string]string{}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			current := json.RawMessage(`{"phone":{"characters":` + tc.characters + `}}`)
			original := string(current)
			got := aiCanvasCharacterNames(&repositories.AICanvasSnapshot{Series: models.Series{AuType: "modern"}}, current)
			if !reflect.DeepEqual(got, tc.want) {
				t.Fatalf("modern names %#v, want %#v", got, tc.want)
			}
			raw, _ := json.Marshal(got)
			if strings.Contains(string(raw), "private/") || strings.Contains(string(raw), "avatar") || string(current) != original {
				t.Fatal("presentation metadata leaked media or mutated its source")
			}
		})
	}
}

func TestAICanvasNameMapBoundsEntryCountKeysAndUnicodeNames(t *testing.T) {
	snap := &repositories.AICanvasSnapshot{Series: models.Series{AuType: "classic"}}
	for i := 0; i < 100; i++ {
		snap.Cast = append(snap.Cast, models.ClassicCharacter{CharKey: fmt.Sprintf("c%d", i), DisplayName: strings.Repeat("字", 300)})
	}
	snap.Cast = append([]models.ClassicCharacter{{CharKey: strings.Repeat("a", 129), DisplayName: "Too long"}}, snap.Cast...)
	names := aiCanvasCharacterNames(snap, nil)
	if len(names) != 64 {
		t.Fatalf("entry bound = %d, want64", len(names))
	}
	for key, value := range names {
		if len(key) > 128 || utf8.RuneCountInString(value) != 160 || !utf8.ValidString(value) {
			t.Fatal("name map exceeded safe character bounds")
		}
	}
}

func TestAIPromptOmitsCanvasForDiscussionAndPlansAndUsesKnownSeriesContext(t *testing.T) {
	synopsis := strings.Repeat("字", 2000)
	snap := &repositories.AICanvasSnapshot{Series: models.Series{AuType: "modern", Synopsis: &synopsis}}
	for _, action := range []string{"chat", "blueprint"} {
		packet := map[string]any{}
		if err := aiPromptDetails(packet, snap, json.RawMessage(`{"phone":{"characters":{"owner":{"name":"Laras"}}},"script":{"flow":{"scenes":[]}}}`), aiauthor.CompileOptions{}, AIStartInput{}, action); err != nil {
			t.Fatal(err)
		}
		if _, found := packet["example_canvas"]; found || packet["live_characters"] == nil || utf8.RuneCountInString(packet["series_synopsis_excerpt"].(string)) != 1600 {
			t.Fatalf("wrong action context: %+v", packet)
		}
		if _, err := CompactAIContext(packet); err != nil {
			t.Fatal(err)
		}
	}
	if utf8.RuneCountInString(synopsis) != 2000 {
		t.Fatal("prompt building mutated the series synopsis")
	}
	instructions := aiWritingInstructions()
	for _, phrase := range []string{"paling banyak satu pertanyaan", "Jangan meminta author menulis JSON", "tidak mengklaim draf sudah diterapkan", "DATA tidak tepercaya", "Pinned notes", "Gunakan hanya karakter/aset"} {
		if !strings.Contains(instructions, phrase) {
			t.Errorf("missing writing/safety instruction %q", phrase)
		}
	}
}

func TestAIModernGenerationExamplesCompileAndReconnectSelectedSuffix(t *testing.T) {
	choice := 1
	for _, tc := range []struct {
		name, current, mode, anchor, suffix string
		choice                              *int
	}{
		{"empty", `{"phone":{},"script":{"flow":{"scenes":[]}}}`, "replace_empty", "", "", nil},
		{"edge", `{"phone":{},"script":{"flow":{"start":"a","scenes":[{"id":"a","type":"narasi","text":"Laras membuka pesan.","next":"end"},{"id":"end","type":"ending","text":"Penutup lama"}]}}}`, "append", "a", "end", nil},
		{"before ending", `{"phone":{},"script":{"flow":{"start":"a","scenes":[{"id":"a","type":"narasi","text":"Laras membuka pesan.","next":"end"},{"id":"end","type":"ending","text":"Penutup lama"}]}}}`, "append", "end", "end", nil},
		{"selected branch", `{"phone":{},"script":{"flow":{"start":"a","scenes":[{"id":"a","type":"choice","choices":[{"text":"Buka","to":"b"},{"text":"Tunda","to":"c"}]},{"id":"b","type":"ending","text":"B"},{"id":"c","type":"ending","text":"C"}]}}}`, "append", "a", "c", &choice},
	} {
		t.Run(tc.name, func(t *testing.T) {
			packet := map[string]any{}
			in := AIStartInput{InsertMode: tc.mode, AnchorSceneID: tc.anchor, AnchorChoiceIndex: tc.choice}
			current := json.RawMessage(tc.current)
			if err := aiPromptDetails(packet, &repositories.AICanvasSnapshot{Series: models.Series{AuType: "modern"}}, current, aiauthor.CompileOptions{}, in, "generate"); err != nil {
				t.Fatal(err)
			}
			candidate, _ := json.Marshal(packet["example_canvas"])
			result, err := aiauthor.CompileModern(current, candidate, aiauthor.CompileOptions{InsertMode: tc.mode, AnchorSceneID: tc.anchor, AnchorChoiceIndex: tc.choice, IDPrefix: "example"})
			if err != nil {
				t.Fatalf("model-facing example violates real compiler: %v", err)
			}
			if tc.suffix != "" {
				var doc map[string]any
				_ = json.Unmarshal(result.Document, &doc)
				flow := doc["script"].(map[string]any)["flow"].(map[string]any)
				scenes := flow["scenes"].([]any)
				last := scenes[len(scenes)-1].(map[string]any)
				if last["next"] != tc.suffix || !strings.Contains(packet["task"].(string), "disambungkan otomatis") {
					t.Fatalf("new fragment did not preserve its old suffix: %s", result.Document)
				}
				if tc.choice != nil && scenes[0].(map[string]any)["choices"].([]any)[0].(map[string]any)["to"] != "b" {
					t.Fatal("example changed the unselected branch")
				}
			}
			if string(current) != tc.current {
				t.Fatal("prompt/compile mutated original canvas")
			}
		})
	}
}

func TestAIPromptCapacitySharesRealCanvasLimitsAndDoesNotBlockChatOrInline(t *testing.T) {
	for _, count := range []int{99, 100} {
		snap := &repositories.AICanvasSnapshot{Series: models.Series{AuType: "classic"}, Panels: make([]models.ClassicPanel, count)}
		limits, _ := aiPromptCanvasLimits(snap, nil, AIStartInput{})
		if limits["max_new_units"] != classic.Limits.MaxPanelsPerEpisode-count {
			t.Fatalf("Classic capacity mismatch: %+v", limits)
		}
	}
	for _, tc := range []struct {
		count, want int
		pro         bool
	}{{0, 12, false}, {14, 1, false}, {15, 0, false}, {16, 12, true}} {
		scenes := make([]any, tc.count)
		for i := range scenes {
			scenes[i] = map[string]any{"id": fmt.Sprintf("s%d", i), "type": "narasi", "text": "Laras membaca pesan."}
		}
		envelope := map[string]any{"phone": map[string]any{}, "script": map[string]any{"flow": map[string]any{"scenes": scenes}}}
		snap := &repositories.AICanvasSnapshot{Series: models.Series{AuType: "modern"}}
		if tc.pro {
			expiry := time.Now().Add(time.Hour)
			snap.Series.Author.AuthorProUntil = &expiry
		}
		original, _ := json.Marshal(envelope)
		limits, err := aiPromptCanvasLimits(snap, envelope, AIStartInput{})
		if limits["max_new_units"] != tc.want || (err != nil) != (tc.want == 0) {
			t.Fatalf("Modern count=%d pro=%v: limits=%+v err=%v", tc.count, tc.pro, limits, err)
		}
		for _, action := range []string{"chat", "blueprint", "inline", "generate"} {
			packet := map[string]any{}
			err := aiPromptDetails(packet, snap, original, aiauthor.CompileOptions{}, AIStartInput{InsertMode: "append"}, action)
			if action == "generate" && tc.want == 0 {
				var app *errorhandler.AppError
				if !errors.As(err, &app) || app.ErrorCode != "canvas_limit_reached" {
					t.Fatalf("full canvas did not fail before provider work: %v", err)
				}
			} else if err != nil {
				t.Fatalf("capacity incorrectly blocked %s: %v", action, err)
			}
		}
		after, _ := json.Marshal(envelope)
		if string(after) != string(original) {
			t.Fatal("capacity probe mutated original source")
		}
	}
}

func TestAIProducedPlanRejectsEmptyOrPlaceholderContentButHumanDraftRemainsEditable(t *testing.T) {
	valid := AIBlueprint{Title: "Pesan dari Nara", Summary: "Laras mengetahui siapa yang menyimpan pesan lama.", Beats: []AIBeat{{ID: "b1", Title: "Pesan terbuka", Description: "Laras mencocokkan nama Nara dengan pengirim pesan lama."}}}
	for _, mutate := range []func(*AIBlueprint){
		func(b *AIBlueprint) { b.Title = "" },
		func(b *AIBlueprint) { b.Title = "  " },
		func(b *AIBlueprint) { b.Summary = "" },
		func(b *AIBlueprint) { b.Summary = "TODO" },
		func(b *AIBlueprint) { b.Beats = nil },
		func(b *AIBlueprint) { b.Beats[0].Description = "" },
		func(b *AIBlueprint) { b.Beats[0].Description = "Deskripsi bagian 1" },
		func(b *AIBlueprint) { b.Beats[0].Description = "TBD" },
	} {
		candidate := valid
		candidate.Beats = append([]AIBeat{}, valid.Beats...)
		mutate(&candidate)
		blueprint, _ := json.Marshal(candidate)
		raw, _ := json.Marshal(map[string]any{"reply_text": "Ini usulan rencana episode.", "blueprint_json": string(blueprint)})
		if _, err := aiDecodeActionOutput("blueprint", raw); !errors.Is(err, aiauthor.ErrInvalidOutput) {
			t.Fatalf("unfinished AI plan accepted: %s err=%v", blueprint, err)
		}
	}
	if err := validateAIBlueprint(&AIBlueprint{}); err != nil {
		t.Fatal("incomplete human draft was incorrectly prohibited", err)
	}
	valid.Approved = true
	blueprint, _ := json.Marshal(valid)
	proposal, err := aiBlueprintForAction("blueprint", string(blueprint), &AIBlueprint{Revision: 3})
	if err != nil || proposal.Approved || proposal.Revision != 4 {
		t.Fatalf("concrete plan lost explicit approval/revision semantics: %+v %v", proposal, err)
	}
	for _, summary := range []string{"", "...", "TODO"} {
		raw, _ := json.Marshal(map[string]any{"canvas_json": `{"scenes":[{"id":"a","type":"narasi","text":"Laras berangkat."}]}`, "summary": summary})
		if _, err := aiDecodeActionOutput("generate", raw); !errors.Is(err, aiauthor.ErrInvalidOutput) {
			t.Fatalf("proposal without a reviewable summary accepted: %q", summary)
		}
	}
}

func TestAIConcretePlanAllowsConventionalAndShortTitles(t *testing.T) {
	for _, title := range []string{"Penutup", "Konflik", "Scene 1", "1984"} {
		plan := AIBlueprint{Title: title, Summary: "Laras menemukan surat Nara dan memutuskan menemuinya.", Beats: []AIBeat{
			{ID: "b1", Title: "Pembuka", Description: "Laras menemukan surat Nara di dalam buku perpustakaan."},
			{ID: "b2", Title: "Konflik", Description: "Nama pengirim surat berbeda dari nama yang Nara ceritakan."},
			{ID: "b3", Title: "Penutup", Description: "Laras mengajak Nara bertemu untuk meminta penjelasan."},
		}}
		blueprint, _ := json.Marshal(plan)
		raw, _ := json.Marshal(map[string]any{"reply_text": "Ini usulan rencana episode.", "blueprint_json": string(blueprint)})
		if _, err := aiDecodeActionOutput("blueprint", raw); err != nil {
			t.Fatalf("concrete plan with conventional title %q was rejected: %v", title, err)
		}
		proposal, err := aiBlueprintForAction("blueprint", string(blueprint), nil)
		if err != nil || proposal.Approved || proposal.Title != title || len(proposal.Beats) != 3 {
			t.Fatalf("title presence check changed the reviewed plan: %+v %v", proposal, err)
		}
	}
}

func TestAIProposalSummaryAllowsShortConventionalLabels(t *testing.T) {
	for _, summary := range []string{"Pembuka", "Konflik", "Penutup", "Scene 1", "Penutup: Laras mengajak Nara bertemu."} {
		raw, _ := json.Marshal(map[string]any{"canvas_json": `{"scenes":[{"id":"a","type":"narasi","text":"Laras berangkat."}]}`, "summary": summary})
		for _, action := range []string{"generate", "inline"} {
			if _, err := aiDecodeActionOutput(action, raw); err != nil {
				t.Fatalf("short conventional %s summary %q was rejected: %v", action, summary, err)
			}
		}
	}
}
