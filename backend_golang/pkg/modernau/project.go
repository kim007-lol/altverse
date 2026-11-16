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
	var doc PhoneDoc
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		// Bukan bentuk v2. Teruskan apa adanya supaya dokumen lama tetap jalan.
		return raw, nil
	}
	if doc.FormatVersion != CurrentFormatVersion {
		return raw, nil
	}

	out := map[string]any{}
	if d := doc.Device; d != nil {
		putText(out, "device_name", d.Name)
		putText(out, "phone_owner", d.Owner)
		putText(out, "city", d.City)
		putText(out, "page_title", d.PageTitle)
		putText(out, "story_date", d.StartDate)
		if d.StartMinute > 0 {
			out["story_clock"] = MinuteToClock(d.StartMinute)
		}
		if len(d.Wallpapers) > 0 && strings.TrimSpace(d.Wallpapers[0]) != "" {
			out["wallpaper_url"] = d.Wallpapers[0]
		}
		// PIN tidak pernah ikut. Yang dikirim hanya flag, panjang digit, dan
		// petunjuk yang memang aman dibaca.
		if pin := strings.TrimSpace(d.Passcode); pin != "" {
			out["has_passcode"] = true
			out["passcode_length"] = len(pin)
		}
		// passcode_clue kanonik; jatuh ke alias passcode_hint bila clue kosong
		// supaya petunjuk yang disimpan klien dengan key lama tetap terbaca.
		clue := d.PasscodeClue
		if strings.TrimSpace(clue) == "" {
			clue = d.PasscodeHint
		}
		putText(out, "passcode_clue", clue)
		putText(out, "appearance", d.Appearance)
		putText(out, "chat_app", d.ChatApp)
		putText(out, "secondary_chat_app", d.SecondaryChatApp)
		if d.AllowReaderName {
			out["allow_reader_name"] = true
		}
		putText(out, "weather_temp", d.WeatherTemp)
		putText(out, "weather_cond", d.WeatherCond)
		if d.HomeScreen != nil {
			out["home_screen"] = d.HomeScreen
		}
		if len(d.Unread) > 0 {
			out["unread"] = d.Unread
		}
	}
	if doc.Characters != nil {
		out["characters"] = doc.Characters
	}
	if a := doc.Apps; a != nil {
		if a.Chat != nil {
			out["app_status"] = map[string]string{"chat": defaultStr(a.Chat.App, "whatsapp")}
			if len(a.Chat.Conversations) > 0 || len(a.Chat.Today) > 0 {
				out["chat"] = a.Chat
			}
		}
		if len(a.Notes) > 0 {
			out["notes"] = a.Notes
		}
		if a.Photos != nil && len(a.Photos.Sections) > 0 {
			out["photos"] = a.Photos.Sections
		}
		if a.Instagram != nil && len(a.Instagram.Posts) > 0 {
			out["instagram_posts"] = a.Instagram.Posts
		}
		if a.Social != nil && len(a.Social.Posts) > 0 {
			out["x_posts"] = a.Social.Posts
		}
	}
	if doc.Meta != nil {
		out["meta"] = doc.Meta
	}

	return marshalFlat(out)
}

// projectScript memproyeksikan ScriptDoc v2 ke map datar. Player membutuhkan
// checkpoints dan flow secara bersamaan selama masa transisi.
func projectScript(raw string) (string, error) {
	var doc ScriptDoc
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		// Bukan bentuk v2. Teruskan apa adanya supaya dokumen lama tetap jalan.
		return raw, nil
	}
	if doc.FormatVersion != CurrentFormatVersion {
		return raw, nil
	}

	out := map[string]any{}
	if len(doc.Checkpoints) > 0 {
		out["checkpoints"] = doc.Checkpoints
	}
	if doc.Flow != nil {
		out["flow"] = doc.Flow
	}
	if len(doc.InstagramPosts) > 0 {
		out["instagram_posts"] = doc.InstagramPosts
	}
	if len(doc.XPosts) > 0 {
		out["x_posts"] = doc.XPosts
	}
	if len(doc.Notes) > 0 {
		out["notes"] = doc.Notes
	}
	if len(doc.Photos) > 0 {
		out["photos"] = doc.Photos
	}

	return marshalFlat(out)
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
