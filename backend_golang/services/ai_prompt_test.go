package services

import (
	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/repositories"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestAIProviderReceivesExplicitTaskAndOriginalInlineStructure(t *testing.T) {
	current := json.RawMessage(`{"format_version":2,"phone":{"characters":{"owner":{"id":"laras","name":"Laras"}},"apps":{"notes":[{"id":" n_string ","title":"Catatan Phone"},{"id":42,"title":"Angka"},{"title":"Fallback"}]}},"script":{"notes":[{"id":"n_script","title":"Catatan Script"}],"flow":{"start":"a","scenes":[{"id":"a","type":"chat","next":"end","messages":[{"id":"m1","sender":"me","text":"Teks asli","custom_extension":"preserve"}]},{"id":"end","type":"ending","text":"Akhir"}]}}}`)
	snap := &repositories.AICanvasSnapshot{Series: models.Series{ID: 1, AuType: "modern"}, Episode: models.Episode{ID: 2}}
	packet := map[string]any{"story_bible": map[string]string{"pinned_notes": "Tetap fiksi"}}
	if err := aiPromptDetails(packet, snap, current, aiauthor.CompileOptions{AllowedMedia: map[string]bool{"uploads/chosen.png": true}}, AIStartInput{TargetID: "a"}, "inline"); err != nil {
		t.Fatal(err)
	}
	raw, err := aiContextPacket(packet)
	if err != nil {
		t.Fatal(err)
	}
	captured := 0
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var request map[string]any
		if json.NewDecoder(r.Body).Decode(&request) != nil {
			t.Error("bad fixture request")
			return
		}
		messages := request["messages"].([]any)
		text := messages[1].(map[string]any)["content"].([]any)[0].(map[string]any)["text"].(string)
		var actual map[string]any
		_ = json.Unmarshal([]byte(text), &actual)
		if actual["task"] == "" || actual["live_characters"] == nil || actual["valid_scene_types"] == nil || actual["permitted_media"] == nil {
			t.Errorf("critical model context absent: %s", text)
		}
		notes, _ := actual["permitted_notes"].([]any)
		ids := map[string]string{}
		for _, item := range notes {
			row, _ := item.(map[string]any)
			id, _ := row["id"].(string)
			title, _ := row["title"].(string)
			ids[id] = title
		}
		if ids["n_string"] != "Catatan Phone" || ids["42"] != "Angka" || ids["3"] != "Fallback" || ids["n_script"] != "Catatan Script" {
			t.Errorf("note IDs/title absent or disagree with compiler: %+v", ids)
		}
		if actual["action"] == "inline" {
			if actual["target_original"] == nil || actual["anchor_original"] != nil {
				t.Error("inline original scope changed")
			}
			example, _ := actual["example_canvas"].(map[string]any)
			scenes, _ := example["scenes"].([]any)
			if len(scenes) != 1 {
				t.Fatal("inline example must contain exactly the selected scene, without a generated ending")
			}
			exampleRaw, _ := json.Marshal(scenes[0])
			targetRaw, _ := json.Marshal(actual["target_original"])
			if string(exampleRaw) != string(targetRaw) || !strings.Contains(actual["task"].(string), "tepat satu") {
				t.Error("inline example or instructions disagree with the compiler target contract")
			}
		} else if actual["action"] == "generate" {
			if actual["anchor_original"] == nil || actual["target_original"] != nil || actual["anchor_choice_index"] != float64(0) {
				t.Error("selected-edge continuity source absent")
			}
		} else {
			t.Errorf("unexpected task: %v", actual["action"])
		}
		if !strings.Contains(text, "custom_extension") || !strings.Contains(text, "Teks asli") {
			t.Error("inline model did not receive real message structure")
		}
		captured++
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"choices":[{"finish_reason":"stop","message":{"content":"{\"reply_text\":\"fixture only\"}"}}]}`))
	}))
	defer server.Close()
	provider := aiauthor.NewOpenAIProvider(aiauthor.Config{APIKey: "local-test-key", Model: "fixture-only", Endpoint: server.URL, AllowLocalEndpoint: true})
	if _, err := provider.Generate(context.Background(), aiauthor.GenerateRequest{Action: "inline", Instructions: "Fixture only", RequestID: "qc-1", InputJSON: raw, Schema: aiOutputSchema(), MaxOutputTokens: 1000}); err != nil {
		t.Fatal(err)
	}
	anchorChoice := 0
	packet = map[string]any{}
	if err := aiPromptDetails(packet, snap, current, aiauthor.CompileOptions{}, AIStartInput{AnchorSceneID: "a", AnchorChoiceIndex: &anchorChoice}, "generate"); err != nil {
		t.Fatal(err)
	}
	raw, err = aiContextPacket(packet)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := provider.Generate(context.Background(), aiauthor.GenerateRequest{Action: "generate", Instructions: "Fixture only", RequestID: "qc-2", InputJSON: raw, Schema: aiOutputSchema(), MaxOutputTokens: 1000}); err != nil {
		t.Fatal(err)
	}
	if captured != 2 {
		t.Fatal("provider fixture did not capture both inline and selected-edge generation")
	}
}

func TestAIInlineExampleCanCompileTextChangeWithoutChangingFlow(t *testing.T) {
	current := json.RawMessage(`{"format_version":2,"phone":{"format_version":2,"characters":{"owner":{"id":"me","name":"Laras"}}},"script":{"format_version":2,"flow":{"start":"selected","scenes":[{"id":"selected","type":"chat","next":"end","custom":"keep","messages":[{"id":"message-1","sender":"me","text":"Teks lama","reaction":"love"}]},{"id":"end","type":"ending","text":"Penutup tetap"}]}}}`)
	packet := map[string]any{}
	snap := &repositories.AICanvasSnapshot{Series: models.Series{AuType: "modern"}}
	if err := aiPromptDetails(packet, snap, current, aiauthor.CompileOptions{}, AIStartInput{TargetID: "selected"}, "inline"); err != nil {
		t.Fatal(err)
	}
	raw, _ := json.Marshal(packet["example_canvas"])
	var proposal map[string]any
	if err := json.Unmarshal(raw, &proposal); err != nil {
		t.Fatal(err)
	}
	scenes := proposal["scenes"].([]any)
	scenes[0].(map[string]any)["messages"].([]any)[0].(map[string]any)["text"] = "Teks diperbaiki."
	raw, _ = json.Marshal(proposal)
	result, err := aiauthor.CompileInlineModern(current, raw, "selected", aiauthor.CompileOptions{})
	if err != nil {
		t.Fatalf("model-facing inline example cannot satisfy the real compiler: %v", err)
	}
	if !strings.Contains(string(result.Document), "Teks diperbaiki.") || !strings.Contains(string(result.Document), "Penutup tetap") || !strings.Contains(string(result.Document), `"reaction":"love"`) {
		t.Fatal("inline example changed content outside the selected text")
	}
}

func TestAITimelineNeverPromotesStaleOrUnconfirmedSummary(t *testing.T) {
	for _, flags := range [][2]bool{{false, false}, {true, true}} {
		entry := aiTimelineEntry(map[string]any{"summary": "untrusted assertion", "confirmed": flags[0], "stale": flags[1], "quality": "partial", "source_hash": "hash"})
		if entry["summary"] != "" || entry["quality"] != "partial" || entry["source_hash"] != "hash" {
			t.Fatal("uncertain source lost provenance or entered canon")
		}
	}
}

func TestAISourceFingerprintIncludesActualModernDocumentHash(t *testing.T) {
	pointer := `{"r2_key":"au-modern/immutable.json"}`
	snap := &repositories.AICanvasSnapshot{Series: models.Series{ID: 1, AuType: "modern"}, Episode: models.Episode{ID: 2, ModernDraft: &pointer, ModernRevision: 1}}
	first := aiSourceFingerprint(snap, aiauthor.Extraction{SourceHash: "actual-content-A"})
	second := aiSourceFingerprint(snap, aiauthor.Extraction{SourceHash: "actual-content-B"})
	if first == second {
		t.Fatal("same DB pointer hid changed actual document content")
	}
}

func TestAIProviderReceivesClassicProtagonistPerspective(t *testing.T) {
	snap := &repositories.AICanvasSnapshot{
		Series: models.Series{AuType: "classic"},
		Cast: []models.ClassicCharacter{
			{CharKey: "hero", DisplayName: "Laras", IsProtagonist: true},
			{CharKey: "friend", DisplayName: "Nara", IsProtagonist: false},
		},
	}
	packet := map[string]any{}
	if err := aiPromptDetails(packet, snap, nil, aiauthor.CompileOptions{}, AIStartInput{}, "generate"); err != nil {
		t.Fatal(err)
	}
	raw, err := CompactAIContext(packet)
	if err != nil {
		t.Fatal(err)
	}
	captured := make(chan struct{})
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var request map[string]any
		if err := json.NewDecoder(r.Body).Decode(&request); err != nil {
			t.Error(err)
			return
		}
		messages := request["messages"].([]any)
		text := messages[1].(map[string]any)["content"].([]any)[0].(map[string]any)["text"].(string)
		var actual map[string]any
		if err := json.Unmarshal([]byte(text), &actual); err != nil {
			t.Error(err)
			return
		}
		cast := actual["live_characters"].([]any)
		hero, friend := cast[0].(map[string]any), cast[1].(map[string]any)
		if hero["is_protagonist"] != true || hero["role"] != "protagonist" || friend["is_protagonist"] != false || friend["role"] != "supporting" {
			t.Errorf("live cast perspective absent: %+v", cast)
		}
		example := actual["example_canvas"].(map[string]any)["panels"].([]any)[0].(map[string]any)["doc"].(map[string]any)["messages"].([]any)[0].(map[string]any)
		if example["senderId"] != "me" || example["isMe"] != true {
			t.Errorf("Classic own-message example would render as incoming: %+v", example)
		}
		close(captured)
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"choices":[{"finish_reason":"stop","message":{"content":"{\"reply_text\":\"fixture only\"}"}}]}`))
	}))
	defer server.Close()
	provider := aiauthor.NewOpenAIProvider(aiauthor.Config{APIKey: "local-test-key", Model: "fixture-only", Endpoint: server.URL, AllowLocalEndpoint: true})
	if _, err := provider.Generate(context.Background(), aiauthor.GenerateRequest{Action: "generate", Instructions: "Fixture only", RequestID: "qc-classic-perspective", InputJSON: raw, Schema: aiOutputSchema(), MaxOutputTokens: 1000}); err != nil {
		t.Fatal(err)
	}
	select {
	case <-captured:
	default:
		t.Fatal("Classic provider context was not captured")
	}
}
