package modernau

import (
	"encoding/json"
	"strings"

	"aureader/backend/errorhandler"
)

// ProjectToV1View mengubah dokumen AU Modern v2 menjadi bentuk datar yang
// dibaca player pembaca versi lama (phone_config['wallpaper_url'], dan
// seterusnya). Ini menjaga kompatibilitas selama player dimigrasikan, tanpa
// memaksa player berubah lebih dulu.
//
// Keamanan: untuk dokumen phone v2, PIN tidak pernah diteruskan. Pembaca hanya
// menerima has_passcode, passcode_length, dan passcode_clue yang aman dibaca.
// Kontrak ini sama dengan sanitizePhoneConfig di
// controllers/reader/reading_controller.go; verifikasi PIN tetap di server
// lewat VerifyPasscode.
//
// Dokumen yang bukan v2 (dokumen v1 datar atau JSON lain) dikembalikan apa
// adanya supaya cerita lama tetap terbaca. Jalur passthrough ini tidak
// menyaring apa pun, karena bentuk lama tidak bisa dibedakan dari data lain
// dengan aman.
func ProjectToV1View(raw string, kind string) (string, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return "{}", nil
	}
	switch kind {
	case KindPhone:
		return projectPhone(trimmed)
	case KindScript:
		return projectScript(trimmed)
	default:
		return "", errorhandler.NewValidation("Jenis dokumen AU Modern tidak dikenal.")
	}
}

// projectPhone memproyeksikan PhoneDoc v2 ke map datar. Key yang kosong tidak
// ditulis, karena player memperlakukan key yang tidak ada sebagai "pakai
// default".
func projectPhone(raw string) (string, error) {
	var source map[string]any
	if json.Unmarshal([]byte(raw), &source) != nil || toInt(source["format_version"]) != CurrentFormatVersion {
		return raw, nil
	}
	out := SanitizePhone(raw)
	if d, ok := out["device"].(map[string]any); ok {
		for from, to := range map[string]string{"name": "device_name", "owner": "phone_owner", "start_date": "story_date", "city": "city", "page_title": "page_title", "frame": "frame", "font_family": "font_family", "appearance": "appearance", "chat_app": "chat_app", "secondary_chat_app": "secondary_chat_app", "allow_reader_name": "allow_reader_name", "weather_temp": "weather_temp", "weather_cond": "weather_cond", "home_screen": "home_screen", "unread": "unread", "passcode_clue": "passcode_clue"} {
			if value, exists := d[from]; exists {
				out[to] = value
			}
		}
		if minute, exists := d["start_minute"]; exists {
			out["story_clock"] = MinuteToClock(toInt(minute))
		}
		if walls, ok := d["wallpapers"].([]any); ok && len(walls) > 0 {
			out["wallpaper_url"] = walls[0]
		}
		if _, exists := out["passcode_clue"]; !exists {
			if hint, ok := d["passcode_hint"]; ok {
				out["passcode_clue"] = hint
			}
		}
	}
	if apps, ok := out["apps"].(map[string]any); ok {
		for key, value := range apps {
			if _, exists := out[key]; !exists {
				out[key] = value
			}
		}
		if instagram, ok := apps["instagram"].(map[string]any); ok {
			if value, exists := instagram["posts"]; exists {
				out["instagram_posts"] = value
			}
		}
		if social, ok := apps["social"].(map[string]any); ok {
			if value, exists := social["posts"]; exists {
				out["x_posts"] = value
			}
		}
		if photos, ok := apps["photos"].(map[string]any); ok {
			if value, exists := photos["sections"]; exists {
				out["photos"] = value
			}
		}
	}
	return marshalFlat(out)
}

// projectScript memproyeksikan ScriptDoc v2 ke map datar. Player membutuhkan
// checkpoints dan flow secara bersamaan selama masa transisi.
func projectScript(raw string) (string, error) {
	// The reader understands both flow and checkpoints. Retain optional and future
	// scene/message/ending data rather than round-tripping through typed structs.
	return raw, nil
}

// putText menulis pasangan key/nilai hanya bila nilainya bermakna. Nilai yang
// kosong atau hanya spasi tidak ditulis supaya player memakai defaultnya.
func putText(out map[string]any, key, value string) {
	if strings.TrimSpace(value) == "" {
		return
	}
	out[key] = value
}

// marshalFlat menyerialisasi map datar hasil proyeksi.
func marshalFlat(out map[string]any) (string, error) {
	b, err := json.Marshal(out)
	if err != nil {
		return "", err
	}
	return string(b), nil
}
