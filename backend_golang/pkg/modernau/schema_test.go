package modernau

import (
	"encoding/json"
	"strings"
	"testing"
)

// TestCurrentFormatVersion mengunci versi skema. Menaikkannya butuh migrasi
// dan penyesuaian normalizer, jadi jangan berubah tanpa sengaja.
func TestCurrentFormatVersion(t *testing.T) {
	if CurrentFormatVersion != 2 {
		t.Fatalf("CurrentFormatVersion = %d, want 2", CurrentFormatVersion)
	}
}

func TestDocKinds(t *testing.T) {
	if KindScript != "script" || KindPhone != "phone" {
		t.Fatalf("unexpected kinds: %q %q", KindScript, KindPhone)
	}
}

// TestSceneTypesAreUnique memastikan katalog tipe adegan tidak punya duplikat.
// Duplikat akan membuat UI menampilkan pilihan ganda.
func TestSceneTypesAreUnique(t *testing.T) {
	seen := map[string]bool{}
	for _, s := range SceneTypes {
		if seen[s] {
			t.Fatalf("duplicate scene type %q", s)
		}
		seen[s] = true
	}
}

// TestSceneTypesCoverLegacyPlayerTypes mengunci bahwa semua tipe yang sudah
// dirender player lama tetap terdaftar. Menghapus salah satu akan mematahkan
// cerita yang sudah terbit.
func TestSceneTypesCoverLegacyPlayerTypes(t *testing.T) {
	legacy := []string{SceneChat, SceneTweet, SceneNarrative, SceneImage}
	for _, want := range legacy {
		found := false
		for _, s := range SceneTypes {
			if s == want {
				found = true
				break
			}
		}
		if !found {
			t.Fatalf("legacy scene type %q missing from SceneTypes", want)
		}
	}
}

func TestSceneTypesCoverStudioTypes(t *testing.T) {
	studio := []string{SceneCall, SceneEnding, SceneChoice, ScenePhoto}
	for _, want := range studio {
		found := false
		for _, s := range SceneTypes {
			if s == want {
				found = true
				break
			}
		}
		if !found {
			t.Fatalf("studio scene type %q missing from SceneTypes", want)
		}
	}
}

func TestIsKnownSceneType(t *testing.T) {
	// String kosong sah karena dokumen lama sering tidak mengisi tipe.
	if !IsKnownSceneType("") {
		t.Fatal("empty type must be accepted for legacy docs")
	}
	for _, s := range SceneTypes {
		if !IsKnownSceneType(s) {
			t.Fatalf("%q should be known", s)
		}
	}
	if IsKnownSceneType("teleport") {
		t.Fatal("unknown type must be rejected")
	}
}

// TestKnownAppsCatalog menetapkan jumlah aplikasi yang dikenali studio.
// Menambah aplikasi berarti menambah editor di kedua UI, jadi perubahan
// harus disengaja.
func TestKnownAppsCatalog(t *testing.T) {
	want := []string{
		"chat", "mail", "maps", "clock", "music", "notes", "phone", "camera",
		"photos", "social", "browser", "weather", "calendar", "instagram",
		"whatsapp", "line", "kakao", "imessage", "tiktok", "youtube", "shopee",
		"bank", "facetime", "wallet", "voice", "journal",
	}
	if len(KnownApps) != len(want) {
		t.Fatalf("KnownApps has %d entries, want %d", len(KnownApps), len(want))
	}
	for _, k := range want {
		if _, ok := KnownApps[k]; !ok {
			t.Fatalf("app %q missing from KnownApps", k)
		}
	}
}

func TestDeviceOmitsEmptyFields(t *testing.T) {
	d := Device{Name: "HP Minji", StartMinute: 1007}
	b, err := json.Marshal(d)
	if err != nil {
		t.Fatal(err)
	}
	s := string(b)
	if !strings.Contains(s, `"name":"HP Minji"`) {
		t.Fatalf("name missing: %s", s)
	}
	if !strings.Contains(s, `"start_minute":1007`) {
		t.Fatalf("start_minute missing: %s", s)
	}
	if strings.Contains(s, `"passcode"`) {
		t.Fatalf("empty passcode should be omitted: %s", s)
	}
}

// TestDeviceCarriesStudioFields mengunci field yang sudah ditulis Studio.
// Tanpa field ini, normalizer membuang data penulis diam-diam.
func TestDeviceCarriesStudioFields(t *testing.T) {
	d := Device{
		Owner:       "Laras",
		City:        "Jakarta",
		WeatherTemp: "24",
		WeatherCond: "Hujan Ringan",
		ChatApp:     "whatsapp",
	}
	b, _ := json.Marshal(d)
	s := string(b)
	for _, want := range []string{
		`"owner":"Laras"`,
		`"city":"Jakarta"`,
		`"weather_temp":"24"`,
		`"weather_cond":"Hujan Ringan"`,
		`"chat_app":"whatsapp"`,
	} {
		if !strings.Contains(s, want) {
			t.Fatalf("missing %s in %s", want, s)
		}
	}
}

func TestHomeScreenShape(t *testing.T) {
	d := Device{HomeScreen: &HomeScreen{
		Apps:    []string{"notes", "photos"},
		Dock:    []string{"phone", "chat"},
		Widgets: []string{"calendar"},
	}}
	b, _ := json.Marshal(d)
	s := string(b)
	for _, want := range []string{
		`"apps":["notes","photos"]`,
		`"dock":["phone","chat"]`,
		`"widgets":["calendar"]`,
	} {
		if !strings.Contains(s, want) {
			t.Fatalf("missing %s in %s", want, s)
		}
	}
}

func TestSceneShape(t *testing.T) {
	sc := Scene{
		ID:       "home",
		Type:     SceneChoice,
		Title:    "01 - Bukan tamu",
		Contact:  "Hanni",
		Next:     "remember",
		Messages: []Line{{Text: "min", Sender: SenderThem}},
		Choices: []Choice{{
			Text:      "aku jemput sekarang",
			To:        "remember",
			Responses: []Line{{Text: "iya", Sender: SenderThem}},
		}},
	}
	b, _ := json.Marshal(sc)
	s := string(b)
	for _, want := range []string{
		`"type":"choice"`, `"to":"remember"`, `"sender":"them"`, `"choices":[`,
	} {
		if !strings.Contains(s, want) {
			t.Fatalf("missing %s in %s", want, s)
		}
	}
}

func TestScriptDocRoot(t *testing.T) {
	doc := ScriptDoc{
		FormatVersion: CurrentFormatVersion,
		Revision:      1,
		Flow: &Flow{
			Start:  "home",
			Scenes: []Scene{{ID: "home", Type: SceneChoice}},
		},
	}
	b, err := json.Marshal(doc)
	if err != nil {
		t.Fatal(err)
	}
	s := string(b)
	if !strings.Contains(s, `"format_version":2`) {
		t.Fatalf("format_version missing: %s", s)
	}
	if !strings.Contains(s, `"flow":{`) {
		t.Fatalf("flow missing: %s", s)
	}
}

func TestPhoneDocRoot(t *testing.T) {
	doc := PhoneDoc{
		FormatVersion: CurrentFormatVersion,
		Meta:          &Meta{Title: "Easy Template"},
		Device:        &Device{Name: "HP Minji"},
	}
	b, _ := json.Marshal(doc)
	s := string(b)
	for _, want := range []string{`"meta":{`, `"device":{`, `"format_version":2`} {
		if !strings.Contains(s, want) {
			t.Fatalf("missing %s in %s", want, s)
		}
	}
}

func TestAppsShape(t *testing.T) {
	a := Apps{
		Chat: &ChatApp{
			App:         "whatsapp",
			Today:       []Line{{Text: "hai", Sender: SenderThem}},
			MediaLabels: map[string]string{"[Foto pertama]": "assets/a.jpg"},
		},
		Notes: []any{map[string]any{"title": "Foto pertama"}},
	}
	b, _ := json.Marshal(a)
	s := string(b)
	for _, want := range []string{
		`"chat":{`, `"notes":[`, `"[Foto pertama]":"assets/a.jpg"`,
	} {
		if !strings.Contains(s, want) {
			t.Fatalf("missing %s in %s", want, s)
		}
	}
}

func TestClockRoundTrip(t *testing.T) {
	for _, clock := range []string{"00:00", "09:41", "16:47", "23:15", "23:59"} {
		if got := MinuteToClock(ClockToMinute(clock)); got != clock {
			t.Fatalf("%q round tripped to %q", clock, got)
		}
	}
}

func TestClockRejectsGarbage(t *testing.T) {
	for _, bad := range []string{"", "abc", "25:00", "12:99", "12", "12:xx"} {
		if got := ClockToMinute(bad); got != 0 {
			t.Fatalf("ClockToMinute(%q) = %d, want 0", bad, got)
		}
	}
}

func TestMinuteToClockClamps(t *testing.T) {
	for _, bad := range []int{-1, 1440, 99999} {
		if got := MinuteToClock(bad); got != "00:00" {
			t.Fatalf("MinuteToClock(%d) = %q, want 00:00", bad, got)
		}
	}
}
