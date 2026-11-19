package services

import (
	"encoding/json"
	"unicode/utf8"
)

// CompactAIContext bounds optional conversational/episodic context while never
// clipping author Bible, explicit instructions, blueprint or selected unit.
// It works on a copy and reports omissions as data visible to the model/client.
func CompactAIContext(packet map[string]any) (json.RawMessage, error) {
	raw, err := json.Marshal(packet)
	if err != nil {
		return nil, err
	}
	var value map[string]any
	if err = json.Unmarshal(raw, &value); err != nil {
		return nil, err
	}
	rows := func(key string) []any { a, _ := value[key].([]any); return a }
	originalMessages, originalEpisodes := len(rows("messages")), len(rows("timeline"))
	flags := map[string]bool{}
	coverage := func() {
		warnings := []string{}
		if len(rows("messages")) < originalMessages {
			warnings = append(warnings, "Hanya percakapan terbaru disertakan; catatan paten dan Blueprint tetap utuh.")
		}
		if len(rows("timeline")) < originalEpisodes {
			warnings = append(warnings, "Sebagian ringkasan episode lama tidak dimasukkan karena batas konteks. Jangan menganggap bagian yang tidak disertakan sudah diketahui.")
		}
		if flags["text"] {
			warnings = append(warnings, "Teks sumber yang disertakan berupa cuplikan; gunakan akhir cerita dan fakta author sebagai batas, jangan mengarang bagian yang tidak terbaca.")
		}
		if flags["branches"] {
			warnings = append(warnings, "Sebagian rincian cabang dipadatkan atau tidak disertakan. Akhir yang tersedia bukan akhir universal seluruh cerita.")
		}
		if flags["missing"] {
			warnings = append(warnings, "Daftar episode yang perlu ringkasan ditampilkan sebagian; sumber yang belum terkonfirmasi tidak menjadi kanon.")
		}
		value["context_coverage"] = map[string]any{"recent_messages_included": len(rows("messages")), "older_messages_omitted": originalMessages - len(rows("messages")), "earlier_episodes_included": len(rows("timeline")), "earlier_episodes_omitted": originalEpisodes - len(rows("timeline")), "warnings": warnings}
	}
	// Metadata-heavy skin labels are unnecessary for the model; preserve the
	// entire real vocabulary and mode mapping rather than dropping skin IDs.
	if skins, ok := value["valid_skins"].([]any); ok {
		for i, row := range skins {
			if skin, ok := row.(map[string]any); ok {
				skins[i] = map[string]any{"id": skin["id"], "mode": skin["mode"]}
			}
		}
	}
	if len(rows("messages")) > 12 {
		value["messages"] = rows("messages")[originalMessages-12:]
	}
	if len(rows("timeline")) > 60 {
		value["timeline"] = rows("timeline")[originalEpisodes-60:]
	}
	shrink := func(m map[string]any, key string, min int) bool {
		s, ok := m[key].(string)
		if !ok {
			return false
		}
		n := utf8.RuneCountInString(s)
		if n <= min {
			return false
		}
		size := n / 2
		if size < min {
			size = min
		}
		m[key] = aiClip(s, size)
		flags["text"] = true
		return true
	}
	for {
		coverage()
		raw, err = json.Marshal(value)
		if err != nil {
			return nil, err
		}
		if utf8.RuneCount(raw) <= 24000 {
			return raw, nil
		}
		if messages := rows("messages"); len(messages) > 2 {
			value["messages"] = messages[2:]
			continue
		}
		if shrink(value, "current_text", 400) || shrink(value, "source_text", 1000) || shrink(value, "current_tail", 800) {
			continue
		}
		if context, ok := value["context"].(map[string]any); ok {
			if missing, ok := context["missing_episodes"].([]any); ok && len(missing) > 5 {
				context["missing_episodes"] = missing[:5]
				flags["missing"] = true
				continue
			}
			if branches, ok := context["branches"].([]any); ok {
				changed := false
				for _, item := range branches {
					if branch, ok := item.(map[string]any); ok && shrink(branch, "tail_text", 400) {
						changed = true
					}
				}
				if changed {
					flags["branches"] = true
					continue
				}
				if len(branches) > 2 {
					context["branches"] = branches[:len(branches)/2]
					flags["branches"] = true
					continue
				}
			}
			if shrink(context, "previous_summary", 300) || shrink(context, "previous_tail", 800) {
				continue
			}
		}
		// Last two turns may still individually exceed the whole remaining
		// budget. Their omission is explicit; pinned facts never share this path.
		if messages := rows("messages"); len(messages) > 0 {
			value["messages"] = messages[1:]
			continue
		}
		// Earlier episode summaries are the continuity ledger. Prefer removing
		// duplicate source excerpts and conversational turns before dropping it.
		if timeline := rows("timeline"); len(timeline) > 2 {
			drop := len(timeline) / 4
			if drop < 1 {
				drop = 1
			}
			value["timeline"] = timeline[drop:]
			continue
		}
		return nil, aiError(422, "context_too_large", "Ingatan, Blueprint, atau bagian yang dipilih terlalu panjang. Ringkas bagian tersebut sebelum melanjutkan; catatan paten tidak dipotong otomatis.")
	}
}
