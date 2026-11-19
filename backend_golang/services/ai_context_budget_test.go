package services

import (
	"encoding/json"
	"strings"
	"testing"
	"unicode/utf8"
)

func TestCompactAIContextKeepsPinnedFactsAndTargetWithinBudget(t *testing.T) {
	messages := []map[string]any{}
	timeline := []map[string]any{}
	for i := 0; i < 30; i++ {
		messages = append(messages, map[string]any{"role": "assistant", "content": strings.Repeat("percakapan", 450)})
	}
	for i := 0; i < 100; i++ {
		timeline = append(timeline, map[string]any{"episode_number": i + 1, "summary": strings.Repeat("ringkasan", 14), "confirmed": true})
	}
	pinned := strings.Repeat("fakta paten. ", 600)
	packet := map[string]any{"action": "generate", "story_bible": map[string]any{"pinned_notes": pinned}, "target_original": map[string]any{"id": "unit", "text": "jangan hilang"}, "messages": messages, "timeline": timeline, "current_text": strings.Repeat("cerita", 2000), "current_tail": strings.Repeat("akhir", 1000)}
	raw, err := CompactAIContext(packet)
	if err != nil || utf8.RuneCount(raw) > 24000 {
		t.Fatalf("budget failed chars=%d err=%v", utf8.RuneCount(raw), err)
	}
	var result map[string]any
	_ = json.Unmarshal(raw, &result)
	if result["story_bible"].(map[string]any)["pinned_notes"] != pinned || result["target_original"].(map[string]any)["text"] != "jangan hilang" {
		t.Fatal("mandatory facts changed")
	}
	coverage := result["context_coverage"].(map[string]any)
	if coverage["older_messages_omitted"].(float64) <= 0 || len(coverage["warnings"].([]any)) == 0 {
		t.Fatal("compaction undisclosed")
	}
	if len(packet["messages"].([]map[string]any)) != 30 {
		t.Fatal("mutated caller history")
	}
}

func TestCompactAIContextNeverClipsMandatoryDataToForceSuccess(t *testing.T) {
	_, err := CompactAIContext(map[string]any{"story_bible": map[string]any{"pinned_notes": strings.Repeat("p", 25000)}})
	if err == nil {
		t.Fatal("oversized pinned notes silently clipped")
	}
	raw, err := CompactAIContext(map[string]any{"action": "chat", "story_bible": map[string]any{"pinned_notes": "Tetap"}, "messages": []any{map[string]any{"role": "user", "content": "halo"}}})
	if err != nil {
		t.Fatal(err)
	}
	var result map[string]any
	_ = json.Unmarshal(raw, &result)
	if result["context_coverage"].(map[string]any)["older_messages_omitted"].(float64) != 0 {
		t.Fatal("small packet incorrectly marked omitted")
	}
}

func TestCompactAIContextKeepsLongSeriesLedgerBeforeDuplicateExcerpts(t *testing.T) {
	timeline := []map[string]any{}
	for i := 0; i < 50; i++ {
		timeline = append(timeline, map[string]any{"episode_number": i + 1, "summary": strings.Repeat("ringkasan ", 12), "confirmed": true})
	}
	raw, err := CompactAIContext(map[string]any{"story_bible": map[string]any{"pinned_notes": strings.Repeat("fakta ", 400)}, "timeline": timeline, "current_text": strings.Repeat("panjang ", 3000), "current_tail": strings.Repeat("akhir ", 1000)})
	if err != nil {
		t.Fatal(err)
	}
	var value map[string]any
	_ = json.Unmarshal(raw, &value)
	if len(value["timeline"].([]any)) != 50 {
		t.Fatal("dropped continuity before shrinking duplicate source excerpts")
	}
}
