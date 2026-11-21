package modernau

import (
	"aureader/backend/errorhandler"
	"encoding/json"
	"strconv"
	"strings"
)

// Document retains raw extension fields at every level, including the envelope.
type Document map[string]json.RawMessage

func CanonicalSceneType(value string) string {
	switch strings.TrimSpace(value) {
	case "tweet":
		return ScenePostOnX
	case "linear":
		return SceneChat
	case "x":
		return ScenePostOnX
	case "note":
		return SceneWriteNote
	case "instagram":
		return SceneOpenInstagram
	}
	return strings.TrimSpace(value)
}

func NormalizeDocument(raw json.RawMessage) (Document, error) {
	if len(raw) > 8<<20 {
		return nil, errorhandler.NewValidation("Dokumen AU Modern melebihi batas ukuran 8 MB.")
	}
	var doc Document
	if json.Unmarshal(raw, &doc) != nil || doc == nil {
		return nil, errorhandler.NewValidation("Dokumen studio harus berupa objek JSON.")
	}
	for _, key := range []string{"phone", "script"} {
		value, ok := doc[key]
		if !ok || strings.TrimSpace(string(value)) == "null" {
			return nil, errorhandler.NewValidation("Dokumen studio memerlukan phone dan script.")
		}
		normalized, err := NormalizeToV2(string(value), key)
		if err != nil {
			return nil, err
		}
		doc[key] = json.RawMessage(normalized)
	}
	doc["format_version"] = json.RawMessage("2")
	return doc, nil
}

// ValidationView adapts legacy optional representations only for validation.
// The stored document is never serialized through the narrower typed model.
func validationView(raw, kind string) string {
	var obj map[string]any
	if json.Unmarshal([]byte(raw), &obj) != nil || obj == nil {
		return raw
	}
	if kind == KindPhone {
		if chars, ok := obj["characters"].([]any); ok {
			obj["characters"] = normBuildCharacters(chars)
		}
		if dev, ok := obj["device"].(map[string]any); ok {
			for _, key := range []string{"chat_app", "secondary_chat_app"} {
				if v, ok := dev[key].(string); ok {
					switch v {
					case "messages":
						dev[key] = "imessage"
					case "kakaotalk":
						dev[key] = "kakao"
					case "none":
						dev[key] = ""
					}
				}
			}
		}
		if apps, ok := obj["apps"].(map[string]any); ok {
			if mail, ok := apps["mail"].(map[string]any); ok {
				apps["mail"] = mail["messages"]
			}
			if social, ok := apps["social"].(map[string]any); ok {
				if self, ok := social["self"].(map[string]any); ok {
					social["self"] = self["name"]
				}
			}
			if weather, ok := apps["weather"].(map[string]any); ok {
				for _, key := range []string{"temperature", "humidity"} {
					if v, ok := weather[key].(string); ok {
						if strings.TrimSpace(v) == "" {
							delete(weather, key)
						} else if n, e := strconv.Atoi(v); e == nil {
							weather[key] = n
						}
					}
				}
			}
		}
	}
	if kind == KindScript {
		// API clients may send call transcripts as ordered dialogue lines. Keep
		// the original representation in storage, adapting only the typed view.
		adaptScenes := func(value any) {
			for _, item := range normAsSlice(value) {
				scene := normAsMap(item)
				if scene == nil {
					continue
				}
				if lines, ok := scene["transcript"].([]any); ok {
					text := make([]string, 0, len(lines))
					for _, line := range lines {
						if v, ok := line.(string); ok {
							text = append(text, v)
						} else if row := normAsMap(line); row != nil {
							if v := str(row["text"]); strings.TrimSpace(v) != "" {
								text = append(text, v)
							}
						}
					}
					scene["transcript"] = strings.Join(text, "\n")
				}
			}
		}
		if flow, ok := obj["flow"].(map[string]any); ok {
			adaptScenes(flow["scenes"])
			if _, ok := flow["endings"]; !ok {
				flow["endings"] = obj["endings"]
			}
			// Older editors stored presentation metadata for terminal scenes in
			// endings under the same id. It describes that terminal, not a second
			// graph node. Other duplicate scene/ending ids remain invalid.
			endings := normAsMap(flow["endings"])
			for _, item := range normAsSlice(flow["scenes"]) {
				scene := normAsMap(item)
				if scene == nil {
					continue
				}
				if kind := CanonicalSceneType(str(scene["type"])); kind == SceneEnding || kind == SceneBlackout {
					delete(endings, str(scene["id"]))
				}
			}
		}
		for _, item := range normAsSlice(obj["checkpoints"]) {
			if checkpoint := normAsMap(item); checkpoint != nil {
				adaptScenes(checkpoint["scenes"])
			}
		}
	}
	b, err := json.Marshal(obj)
	if err != nil {
		return raw
	}
	return string(b)
}

// Merge canonical additions with original legacy fields, recursively and by
// array index. Unknown fields and attachments survive migration to v2.
func mergeLegacyDocument(original, normalized string, err error) (string, error) {
	if err != nil {
		return "", err
	}
	var old, canonical map[string]any
	if json.Unmarshal([]byte(original), &old) != nil || json.Unmarshal([]byte(normalized), &canonical) != nil {
		return normalized, nil
	}
	merged := mergeValues(old, canonical)
	b, e := json.Marshal(merged)
	return string(b), e
}
func mergeValues(old, new any) any {
	if dst, ok := old.(map[string]any); ok {
		if src, ok := new.(map[string]any); ok {
			for k, v := range src {
				dst[k] = mergeValues(dst[k], v)
			}
			return dst
		}
	}
	if dst, ok := old.([]any); ok {
		if src, ok := new.([]any); ok {
			for i, v := range src {
				if i < len(dst) {
					dst[i] = mergeValues(dst[i], v)
				} else {
					dst = append(dst, v)
				}
			}
			return dst
		}
	}
	return new
}

func Passcode(raw string) string {
	var obj map[string]any
	if json.Unmarshal([]byte(raw), &obj) != nil {
		return ""
	}
	if dev, ok := obj["device"].(map[string]any); ok {
		if pin, ok := dev["passcode"].(string); ok {
			return strings.TrimSpace(pin)
		}
	}
	pin, _ := obj["passcode"].(string)
	return strings.TrimSpace(pin)
}

// SanitizePhone preserves the complete reader model while excluding PIN fields.
func SanitizePhone(raw string) map[string]any {
	var obj map[string]any
	if json.Unmarshal([]byte(raw), &obj) != nil || obj == nil {
		return nil
	}
	pin := Passcode(raw)
	redactPasscodes(obj)
	obj["has_passcode"] = pin != ""
	obj["passcode_length"] = len(pin)
	if dev, ok := obj["device"].(map[string]any); ok {
		dev["has_passcode"] = pin != ""
		dev["passcode_length"] = len(pin)
	}
	return obj
}
func redactPasscodes(v any) {
	switch obj := v.(type) {
	case map[string]any:
		for key, value := range obj {
			if strings.EqualFold(key, "passcode") || strings.EqualFold(key, "pin") {
				delete(obj, key)
			} else {
				redactPasscodes(value)
			}
		}
	case []any:
		for _, value := range obj {
			redactPasscodes(value)
		}
	}
}

func ReaderDocument(doc Document, revision int64) map[string]any {
	var out map[string]any
	b, _ := json.Marshal(doc)
	_ = json.Unmarshal(b, &out)
	out["phone"] = SanitizePhone(string(doc["phone"]))
	if script, ok := out["script"].(map[string]any); ok {
		script["revision"] = revision
	}
	return out
}

// ValidateDraft checks storage safety without requiring unfinished story links
// or choices to be ready for publication.
func ValidateDraft(raw, kind string) error {
	if len(raw) > 8<<20 {
		return errorhandler.NewValidation("Dokumen melebihi batas 8 MB. Kurangi konten atau unggah media lebih dulu.")
	}
	var obj map[string]any
	if json.Unmarshal([]byte(raw), &obj) != nil || obj == nil {
		return errorhandler.NewValidation("Data cerita harus berupa objek JSON yang valid.")
	}
	if err := validateNestedMediaValue(obj); err != nil {
		return err
	}
	if kind == KindPhone {
		if value, exists := obj["device"]; exists && value != nil {
			device, ok := value.(map[string]any)
			if !ok {
				return errorhandler.NewValidation("Pengaturan ponsel harus berupa objek.")
			}
			if value, exists := device["passcode"]; exists && value != nil {
				pin, ok := value.(string)
				if !ok || len(pin) > 8 {
					return errorhandler.NewValidation("Kode buka draf hanya boleh berisi maksimal 8 digit angka.")
				}
				for _, ch := range pin {
					if ch < '0' || ch > '9' {
						return errorhandler.NewValidation("Kode buka hanya boleh berisi angka. Lengkapi 4 sampai 8 digit sebelum terbit.")
					}
				}
			}
		}
	}
	if kind == KindScript {
		if value, exists := obj["flow"]; exists && value != nil {
			flow, ok := value.(map[string]any)
			if !ok {
				return errorhandler.NewValidation("Alur cerita harus berupa objek.")
			}
			if scenes, exists := flow["scenes"]; exists && scenes != nil {
				items, ok := scenes.([]any)
				if !ok || len(items) > 500 {
					return errorhandler.NewValidation("Daftar adegan tidak valid atau melebihi 500 adegan.")
				}
				for _, item := range items {
					if _, ok := item.(map[string]any); !ok {
						return errorhandler.NewValidation("Setiap adegan harus berupa objek.")
					}
				}
			}
		}
	}
	return nil
}
