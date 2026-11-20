package services

import (
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/pkg/classic"
	"aureader/backend/pkg/modernau"
	"aureader/backend/repositories"
	"encoding/json"
	"sort"
	"strconv"
	"strings"
)

func aiPromptNotes(envelope map[string]any) []map[string]string {
	phone, _ := envelope["phone"].(map[string]any)
	apps, _ := phone["apps"].(map[string]any)
	script, _ := envelope["script"].(map[string]any)
	result, seen := []map[string]string{}, map[string]bool{}
	for _, value := range []any{apps["notes"], script["notes"]} {
		notes, _ := value.([]any)
		for index, item := range notes {
			note, _ := item.(map[string]any)
			id := ""
			switch value := note["id"].(type) {
			case string:
				id = strings.TrimSpace(value)
			case float64:
				id = strconv.FormatFloat(value, 'f', 0, 64)
			}
			if id == "" {
				id = strconv.Itoa(index + 1)
			}
			if seen[id] {
				continue
			}
			seen[id] = true
			title, _ := note["title"].(string)
			result = append(result, map[string]string{"id": id, "title": aiClip(title, 200)})
		}
	}
	return result
}

func aiPromptScene(envelope map[string]any, id string) any {
	script, _ := envelope["script"].(map[string]any)
	flow, _ := script["flow"].(map[string]any)
	scenes, _ := flow["scenes"].([]any)
	for _, item := range scenes {
		scene, _ := item.(map[string]any)
		key, _ := scene["id"].(string)
		if strings.TrimSpace(key) == id {
			return scene
		}
	}
	return nil
}

// Provider prompts carry an explicit task and the real permitted vocabulary;
// GenerateRequest.Action is operational metadata, not model-visible context.
func aiPromptDetails(packet map[string]any, snap *repositories.AICanvasSnapshot, current json.RawMessage, options aiauthor.CompileOptions, in AIStartInput, action string) error {
	packet["action"] = action
	packet["au_type"] = snap.Series.AuType
	tasks := map[string]string{"chat": "Diskusikan ide; tanyakan konteks yang belum jelas. Jangan membuat canvas_json.", "blueprint": "Susun blueprint_json bahasa manusia, bukan kanvas. Blueprint belum disetujui author.", "generate": "Buat canvas_json dari blueprint yang sudah disetujui author; jangan mengubah karya lama.", "inline": "Poles teks pada target_original saja; pertahankan jumlah/urutan pesan dan seluruh ID, pembicara, media serta tujuan alur.", "digest": "Ekstrak ringkasan dan adegan penutup dari sumber yang terlihat; jangan melengkapi bagian yang tidak tersedia."}
	packet["task"] = tasks[action]
	if action == "digest" {
		return nil
	}
	characters := []map[string]any{}
	for _, c := range snap.Cast {
		handle := ""
		if c.Handle != nil {
			handle = *c.Handle
		}
		role := "supporting"
		if c.IsProtagonist {
			role = "protagonist"
		}
		characters = append(characters, map[string]any{"key": c.CharKey, "name": c.DisplayName, "handle": handle, "role": role, "is_protagonist": c.IsProtagonist})
	}
	packet["live_characters"] = characters
	var envelope map[string]any
	_ = json.Unmarshal(current, &envelope)
	if phone, ok := envelope["phone"].(map[string]any); ok {
		packet["live_characters"] = phone["characters"]
	}
	if snap.Series.AuType == "classic" {
		if action == "generate" || action == "inline" {
			packet["valid_skins"] = classic.Skins
			packet["example_canvas"] = map[string]any{"panels": []any{map[string]any{"skin": "imessage_glass", "mode": "chat", "doc": map[string]any{"messages": []any{map[string]any{"id": "m1", "senderId": "me", "isMe": true, "text": "contoh dialog"}}}}}}
		} else {
			packet["valid_beat_types"] = classic.PanelModes
		}
	} else {
		packet["valid_scene_types"] = modernau.AuthorSceneTypes
		packet["valid_apps"] = modernau.KnownApps
		packet["permitted_notes"] = aiPromptNotes(envelope)
		packet["example_canvas"] = map[string]any{"scenes": []any{map[string]any{"id": "new_opening", "type": "chat", "title": "Pembuka", "messages": []any{map[string]any{"sender": "me", "text": "contoh dialog"}}, "next": "new_ending"}, map[string]any{"id": "new_ending", "type": "ending", "text": "Penutup"}}}
	}
	media := make([]string, 0, len(options.AllowedMedia))
	for key := range options.AllowedMedia {
		media = append(media, key)
	}
	sort.Strings(media)
	if len(media) > 20 {
		media = media[:20]
	}
	packet["permitted_media"] = media
	packet["anchor_scene_id"] = in.AnchorSceneID
	packet["anchor_choice_index"] = in.AnchorChoiceIndex
	if snap.Series.AuType == "modern" && action != "inline" && in.AnchorSceneID != "" {
		anchor := aiPromptScene(envelope, in.AnchorSceneID)
		if anchor == nil {
			return aiError(422, "source_changed", "Adegan sambungan yang dipilih sudah tidak ada. Muat ulang studio.")
		}
		packet["anchor_original"] = anchor
	}
	if in.TargetID != "" {
		var target any
		if snap.Series.AuType == "classic" {
			for _, p := range snap.Panels {
				if p.PanelUID == in.TargetID {
					target = map[string]any{"skin": p.Skin, "mode": p.Mode, "doc": p.DocJSON}
				}
			}
		} else {
			target = aiPromptScene(envelope, in.TargetID)
		}
		if target == nil {
			return aiError(422, "source_changed", "Panel atau adegan yang dipilih sudah tidak ada. Muat ulang studio.")
		}
		packet["target_original"] = target
		if action == "inline" {
			if snap.Series.AuType == "classic" {
				packet["example_canvas"] = map[string]any{"panels": []any{target}}
				packet["task"] = "Poles teks pada target_original saja. canvas_json harus string JSON {panels:[tepat satu panel target]}. Jangan menambah panel; pertahankan mode, skin, jumlah/urutan pesan, ID, pembicara, media, dan metadata. Ubah tulisan yang diminta saja."
			} else {
				packet["example_canvas"] = map[string]any{"scenes": []any{target}}
				packet["task"] = "Poles teks pada target_original saja. canvas_json harus string JSON {scenes:[tepat satu adegan target]}; tanpa phone, script, flow, atau adegan penutup tambahan. Pertahankan jumlah/urutan pesan, ID, pembicara, media, next, dan metadata. Ubah tulisan yang diminta saja."
			}
		}
	}
	return nil
}

// A helper used by tests and all callers to keep stale or unconfirmed source
// observations out of the canonical timeline sent to the model.
func aiTimelineEntry(entry map[string]any) map[string]any {
	summary := ""
	if entry["confirmed"] == true && entry["stale"] == false {
		summary = aiClip(entry["summary"].(string), 120)
	}
	return map[string]any{"episode_id": entry["episode_id"], "episode_number": entry["episode_number"], "summary": summary, "source_hash": entry["source_hash"], "confirmed": entry["confirmed"], "stale": entry["stale"], "quality": entry["quality"]}
}
