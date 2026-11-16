package modernau

import (
	"encoding/json"
	"strings"
	"testing"
)

// v1PhoneDoc adalah contoh dokumen ponsel versi lama dengan seluruh flat key
// yang ditulis studio Flutter maupun web. Dipakai untuk memastikan tidak ada
// field penulis yang hilang saat naik ke v2.
const v1PhoneDoc = `{
  "story_clock": "23:15",
  "story_date": "Sabtu, 4 November",
  "phone_owner": "Laras",
  "city": "Jakarta",
  "weather_temp": "24",
  "weather_cond": "Hujan Ringan",
  "wallpaper_url": "https://example.test/wall.jpg",
  "passcode": "0411",
  "passcode_clue": "Tanggal pertemuan",
  "appearance": "dark",
  "chat_app": "whatsapp",
  "device_name": "HP Laras",
  "page_title": "Pesan",
  "app_status": {"messages": "active", "instagram": "active", "photos": "hidden"},
  "notes": [{"title": "Catatan pertama"}],
  "photos": [{"section": "Galeri malam"}],
  "instagram_posts": [{"handle": "larasati_"}],
  "x_posts": [{"user": "laras"}],
  "characters": [
    {"id": "Laras", "name": "Laras", "role": "owner"},
    {"id": "Ares", "name": "Ares", "role": "companion"},
    {"id": "Bima", "name": "Bima", "role": "contact"}
  ],
  "meta": {"id": "m1", "title": "Cerita Malam"},
  "home_screen": {"apps": ["notes", "photos"], "dock": ["chat", "phone"]},
  "unread": {"chat": 3, "mail": 1},
  "revision": 7
}`

// v1ScriptDoc adalah contoh naskah versi lama dengan checkpoint dan ragam tipe
// adegan, termasuk ending yang tidak boleh hilang.
const v1ScriptDoc = `{
  "revision": 3,
  "checkpoints": [
    {
      "id": 1,
      "title": "Checkpoint 1: Malam Hari",
      "scenes": [
        {
          "id": "s1",
          "type": "chat",
          "contact": "Ares",
          "next": "s2",
          "messages": [
            {"text": "Jangan tidur dulu.", "sender": "them"},
            {"text": "Aku masih bangun.", "sender": "me"}
          ]
        },
        {
          "id": "s2",
          "type": "choice",
          "choices": [
            {"text": "Jemput sekarang", "to": "s3", "point": 2, "responses": [{"text": "Oke.", "sender": "them"}]}
          ]
        },
        {
          "id": "s3",
          "type": "ending",
          "text": "Tamat: kau memilih jujur."
        }
      ]
    }
  ],
  "instagram_posts": [{"handle": "larasati_"}],
  "x_posts": [{"user": "laras"}],
  "notes": [{"title": "Catatan"}],
  "photos": [{"section": "Galeri"}]
}`

func mustNormalize(t *testing.T, raw, kind string) string {
	t.Helper()
	out, err := NormalizeToV2(raw, kind)
	if err != nil {
		t.Fatalf("NormalizeToV2(kind=%s) unexpected error: %v", kind, err)
	}
	return out
}

func decodePhone(t *testing.T, raw string) PhoneDoc {
	t.Helper()
	var doc PhoneDoc
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		t.Fatalf("hasil normalisasi bukan PhoneDoc: %v (%s)", err, raw)
	}
	return doc
}

func decodeScript(t *testing.T, raw string) ScriptDoc {
	t.Helper()
	var doc ScriptDoc
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		t.Fatalf("hasil normalisasi bukan ScriptDoc: %v (%s)", err, raw)
	}
	return doc
}

func TestNormalizePhoneV1Full(t *testing.T) {
	doc := decodePhone(t, mustNormalize(t, v1PhoneDoc, KindPhone))

	if doc.FormatVersion != CurrentFormatVersion {
		t.Fatalf("format_version = %d, want %d", doc.FormatVersion, CurrentFormatVersion)
	}
	if doc.Revision != 7 {
		t.Fatalf("revision = %d, want 7", doc.Revision)
	}
	if doc.Device == nil {
		t.Fatal("device nil")
	}
	if doc.Device.StartMinute != 1395 {
		t.Fatalf("start_minute = %d, want 1395 for 23:15", doc.Device.StartMinute)
	}
	if doc.Device.StartDate != "Sabtu, 4 November" {
		t.Fatalf("start_date = %q", doc.Device.StartDate)
	}
	if doc.Device.Owner != "Laras" {
		t.Fatalf("owner = %q", doc.Device.Owner)
	}
	if doc.Device.City != "Jakarta" {
		t.Fatalf("city = %q", doc.Device.City)
	}
	if doc.Device.WeatherTemp != "24" {
		t.Fatalf("weather_temp = %q", doc.Device.WeatherTemp)
	}
	if doc.Device.WeatherCond != "Hujan Ringan" {
		t.Fatalf("weather_cond = %q", doc.Device.WeatherCond)
	}
	if doc.Device.Passcode != "0411" {
		t.Fatalf("passcode = %q", doc.Device.Passcode)
	}
	if doc.Device.PasscodeClue != "Tanggal pertemuan" {
		t.Fatalf("passcode_clue = %q", doc.Device.PasscodeClue)
	}
	if doc.Device.Appearance != "dark" {
		t.Fatalf("appearance = %q", doc.Device.Appearance)
	}
	if doc.Device.ChatApp != "whatsapp" {
		t.Fatalf("chat_app = %q", doc.Device.ChatApp)
	}
	if doc.Device.Name != "HP Laras" {
		t.Fatalf("name = %q", doc.Device.Name)
	}
	if doc.Device.PageTitle != "Pesan" {
		t.Fatalf("page_title = %q", doc.Device.PageTitle)
	}
	if len(doc.Device.Wallpapers) != 1 || doc.Device.Wallpapers[0] != "https://example.test/wall.jpg" {
		t.Fatalf("wallpapers = %#v", doc.Device.Wallpapers)
	}
	if doc.Device.Unread["chat"] != 3 || doc.Device.Unread["mail"] != 1 {
		t.Fatalf("unread = %#v", doc.Device.Unread)
	}
	if doc.Device.HomeScreen == nil {
		t.Fatal("home_screen nil")
	}
	if len(doc.Device.HomeScreen.Apps) != 2 || doc.Device.HomeScreen.Apps[0] != "notes" {
		t.Fatalf("home_screen.apps = %#v", doc.Device.HomeScreen.Apps)
	}
	if len(doc.Device.HomeScreen.Dock) != 2 || doc.Device.HomeScreen.Dock[0] != "chat" {
		t.Fatalf("home_screen.dock = %#v", doc.Device.HomeScreen.Dock)
	}

	if doc.Meta == nil || doc.Meta.ID != "m1" || doc.Meta.Title != "Cerita Malam" {
		t.Fatalf("meta = %#v", doc.Meta)
	}

	if doc.Apps == nil {
		t.Fatal("apps nil")
	}
	if doc.Apps.Chat == nil || doc.Apps.Chat.App != "whatsapp" {
		t.Fatalf("apps.chat = %#v", doc.Apps.Chat)
	}
	if len(doc.Apps.Notes) != 1 {
		t.Fatalf("apps.notes = %#v", doc.Apps.Notes)
	}
	if doc.Apps.Photos == nil || len(doc.Apps.Photos.Sections) != 1 {
		t.Fatalf("apps.photos = %#v", doc.Apps.Photos)
	}
	if doc.Apps.Instagram == nil || len(doc.Apps.Instagram.Posts) != 1 {
		t.Fatalf("apps.instagram = %#v", doc.Apps.Instagram)
	}
	if doc.Apps.Social == nil || len(doc.Apps.Social.Posts) != 1 {
		t.Fatalf("apps.social = %#v", doc.Apps.Social)
	}
}

func TestNormalizePhoneCharactersArray(t *testing.T) {
	doc := decodePhone(t, mustNormalize(t, v1PhoneDoc, KindPhone))
	if doc.Characters == nil {
		t.Fatal("characters nil")
	}
	if doc.Characters.Owner == nil || doc.Characters.Owner.ID != "Laras" {
		t.Fatalf("owner = %#v", doc.Characters.Owner)
	}
	if doc.Characters.Companion == nil || doc.Characters.Companion.ID != "Ares" {
		t.Fatalf("companion = %#v", doc.Characters.Companion)
	}
	if len(doc.Characters.People) != 1 || doc.Characters.People[0].ID != "Bima" {
		t.Fatalf("people = %#v", doc.Characters.People)
	}
	if got := doc.Characters.Display["Laras"]; got != "Laras" {
		t.Fatalf("display[Laras] = %q", got)
	}
	if got := doc.Characters.Display["Bima"]; got != "Bima" {
		t.Fatalf("display[Bima] = %q", got)
	}
}

func TestNormalizePhoneCharactersObject(t *testing.T) {
	raw := `{
      "characters": {
        "owner": {"id": "L", "name": "Laras", "role": "owner"},
        "people": [{"id": "B", "name": "Bima"}]
      }
    }`
	doc := decodePhone(t, mustNormalize(t, raw, KindPhone))
	if doc.Characters == nil || doc.Characters.Owner == nil || doc.Characters.Owner.ID != "L" {
		t.Fatalf("owner = %#v", doc.Characters)
	}
	if len(doc.Characters.People) != 1 || doc.Characters.People[0].ID != "B" {
		t.Fatalf("people = %#v", doc.Characters.People)
	}
	if doc.Characters.Display["B"] != "Bima" {
		t.Fatalf("display = %#v", doc.Characters.Display)
	}
}

// TestNormalizePhoneWallpaperOmitted memastikan wallpaper kosong tidak
// menghasilkan array berisi string kosong.
func TestNormalizePhoneWallpaperOmitted(t *testing.T) {
	out := mustNormalize(t, `{"wallpaper_url": ""}`, KindPhone)
	doc := decodePhone(t, out)
	if doc.Device != nil && len(doc.Device.Wallpapers) != 0 {
		t.Fatalf("wallpapers should be empty, got %#v", doc.Device.Wallpapers)
	}
}

func TestNormalizeIdempotent(t *testing.T) {
	for _, tc := range []struct{ raw, kind string }{
		{v1PhoneDoc, KindPhone},
		{v1ScriptDoc, KindScript},
	} {
		once := mustNormalize(t, tc.raw, tc.kind)
		twice, err := NormalizeToV2(once, tc.kind)
		if err != nil {
			t.Fatalf("second normalize error: %v", err)
		}
		if twice != once {
			t.Fatalf("not idempotent for %s:\n first=%s\nsecond=%s", tc.kind, once, twice)
		}
	}
}

func TestNormalizeEmpty(t *testing.T) {
	for _, kind := range []string{KindPhone, KindScript} {
		out, err := NormalizeToV2("", kind)
		if err != nil {
			t.Fatalf("empty %s returned error: %v", kind, err)
		}
		var m map[string]any
		if err := json.Unmarshal([]byte(out), &m); err != nil {
			t.Fatalf("empty %s not valid JSON: %v", kind, err)
		}
		if toInt(m["format_version"]) != CurrentFormatVersion {
			t.Fatalf("empty %s format_version = %v", kind, m["format_version"])
		}
	}
}

func TestNormalizeInvalidJSON(t *testing.T) {
	if _, err := NormalizeToV2("{not json", KindPhone); err == nil {
		t.Fatal("expected error for invalid JSON")
	}
}

func TestNormalizeArrayRejected(t *testing.T) {
	if _, err := NormalizeToV2("[1,2,3]", KindPhone); err == nil {
		t.Fatal("expected error for array input")
	}
}

func TestNormalizeNullRejected(t *testing.T) {
	if _, err := NormalizeToV2("null", KindScript); err == nil {
		t.Fatal("expected error for null input")
	}
}

func TestNormalizeUnknownKind(t *testing.T) {
	if _, err := NormalizeToV2(`{}`, "comic"); err == nil {
		t.Fatal("expected error for unknown kind")
	}
}

func TestNormalizeV2Passthrough(t *testing.T) {
	raw := `{"format_version":2,"revision":1,"device":{"name":"HP","start_minute":1007}}`
	out, err := NormalizeToV2(raw, KindPhone)
	if err != nil {
		t.Fatalf("passthrough error: %v", err)
	}
	if out != raw {
		t.Fatalf("v2 not byte-identical:\n want=%s\n  got=%s", raw, out)
	}
}

func TestNormalizeScriptV1Checkpoints(t *testing.T) {
	doc := decodeScript(t, mustNormalize(t, v1ScriptDoc, KindScript))
	if doc.FormatVersion != CurrentFormatVersion {
		t.Fatalf("format_version = %d", doc.FormatVersion)
	}
	if doc.Revision != 3 {
		t.Fatalf("revision = %d", doc.Revision)
	}
	if len(doc.Checkpoints) != 1 {
		t.Fatalf("checkpoints = %#v", doc.Checkpoints)
	}
	cp := doc.Checkpoints[0]
	if cp.ID != 1 || cp.Title != "Checkpoint 1: Malam Hari" {
		t.Fatalf("checkpoint = %#v", cp)
	}
	if len(cp.Scenes) != 3 {
		t.Fatalf("scenes = %d, want 3", len(cp.Scenes))
	}
	if cp.Scenes[0].Type != SceneChat || cp.Scenes[0].Contact != "Ares" || cp.Scenes[0].Next != "s2" {
		t.Fatalf("scene 0 = %#v", cp.Scenes[0])
	}
	if len(cp.Scenes[0].Messages) != 2 || cp.Scenes[0].Messages[0].Sender != SenderThem {
		t.Fatalf("scene 0 messages = %#v", cp.Scenes[0].Messages)
	}
	if cp.Scenes[1].Type != SceneChoice || len(cp.Scenes[1].Choices) != 1 || cp.Scenes[1].Choices[0].Point != 2 {
		t.Fatalf("scene 1 = %#v", cp.Scenes[1])
	}
	if len(cp.Scenes[1].Choices[0].Responses) != 1 {
		t.Fatalf("scene 1 responses = %#v", cp.Scenes[1].Choices[0].Responses)
	}
	if cp.Scenes[2].Type != SceneEnding || cp.Scenes[2].Text != "Tamat: kau memilih jujur." {
		t.Fatalf("scene 2 = %#v", cp.Scenes[2])
	}
	if len(doc.InstagramPosts) != 1 || len(doc.XPosts) != 1 || len(doc.Notes) != 1 || len(doc.Photos) != 1 {
		t.Fatalf("episode payloads lost: %#v", doc)
	}
}

// TestNormalizeScriptDefaultSceneType memastikan adegan tanpa tipe menjadi chat
// supaya player lama tidak menerima adegan bertipe kosong.
func TestNormalizeScriptDefaultSceneType(t *testing.T) {
	raw := `{"checkpoints":[{"id":1,"scenes":[{"id":"a","text":"hai"}]}]}`
	doc := decodeScript(t, mustNormalize(t, raw, KindScript))
	if len(doc.Checkpoints) != 1 || len(doc.Checkpoints[0].Scenes) != 1 {
		t.Fatalf("checkpoints = %#v", doc.Checkpoints)
	}
	if doc.Checkpoints[0].Scenes[0].Type != SceneChat {
		t.Fatalf("type = %q, want chat", doc.Checkpoints[0].Scenes[0].Type)
	}
}

// TestNormalizeScriptFlow memastikan adegan di dalam flow juga dinormalisasi
// (default type) dan endings dipertahankan.
func TestNormalizeScriptFlow(t *testing.T) {
	raw := `{
      "flow": {
        "start": "a",
        "scenes": [{"id": "a", "text": "mulai"}],
        "endings": {"good": {"title": "Baik", "summary": "Akhir bahagia"}}
      }
    }`
	doc := decodeScript(t, mustNormalize(t, raw, KindScript))
	if doc.Flow == nil {
		t.Fatal("flow nil")
	}
	if doc.Flow.Start != "a" {
		t.Fatalf("flow.start = %q", doc.Flow.Start)
	}
	if len(doc.Flow.Scenes) != 1 || doc.Flow.Scenes[0].Type != SceneChat {
		t.Fatalf("flow scenes = %#v", doc.Flow.Scenes)
	}
	if e, ok := doc.Flow.Endings["good"]; !ok || e.Title != "Baik" {
		t.Fatalf("flow endings = %#v", doc.Flow.Endings)
	}
}

func TestNormalizePhoneAppStatusChatNil(t *testing.T) {
	out := mustNormalize(t, `{"app_status": {"instagram": "active"}}`, KindPhone)
	doc := decodePhone(t, out)
	if doc.Apps != nil && doc.Apps.Chat != nil {
		t.Fatalf("chat should be nil when app_status has no chat entry: %#v", doc.Apps.Chat)
	}
}

func TestNormalizeNeverPanicsOnUnexpectedTypes(t *testing.T) {
	raw := `{
      "characters": "bukan array",
      "notes": 42,
      "photos": {"bukan": "array"},
      "home_screen": "x",
      "unread": [1,2,3],
      "checkpoints": "bukan array",
      "flow": 7
    }`
	out := mustNormalize(t, raw, KindScript)
	if strings.TrimSpace(out) == "" {
		t.Fatal("empty output")
	}
}
