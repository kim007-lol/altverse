package modernau

import (
	"encoding/json"
	"errors"
	"sort"
	"strings"
	"testing"

	"aureader/backend/errorhandler"
)

// decodeFlat memastikan hasil proyeksi adalah objek JSON datar yang bisa
// dibaca player lama, lalu mengembalikannya sebagai map.
func decodeFlat(t *testing.T, out string) map[string]any {
	t.Helper()
	var flat map[string]any
	if err := json.Unmarshal([]byte(out), &flat); err != nil {
		t.Fatalf("projection is not a flat object: %v (raw=%s)", err, out)
	}
	return flat
}

// sortedKeys dipakai untuk membandingkan set key secara persis, supaya key
// yang tidak diharapkan (terutama "passcode") tidak lolos tanpa terdeteksi.
func sortedKeys(m map[string]any) []string {
	keys := make([]string, 0, len(m))
	for k := range m {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	return keys
}

// TestProjectPhoneToV1View mengunci seluruh pemetaan v2 -> datar untuk dokumen
// phone, termasuk set key yang persis. Dokumen ini SENGAJA punya passcode
// supaya sekaligus membuktikan PIN tidak bocor.
func TestProjectPhoneToV1View(t *testing.T) {
	v2 := `{
		"format_version": 2,
		"revision": 1,
		"meta": {"title": "Easy Template", "city": "Jakarta"},
		"device": {
			"name": "HP Minji",
			"owner": "Laras",
			"city": "Jakarta",
			"page_title": "Halaman Minji",
			"start_date": "Sabtu, 4 November",
			"start_minute": 1395,
			"passcode": "1212",
			"passcode_clue": "lihat bio",
			"appearance": "dark",
			"chat_app": "whatsapp",
			"weather_temp": "24",
			"weather_cond": "Hujan Ringan",
			"wallpapers": ["assets/w.svg"],
			"unread": {"chat": 3},
			"home_screen": {"apps": ["notes", "photos"], "dock": ["phone", "chat"]}
		},
		"apps": {
			"chat": {
				"app": "whatsapp",
				"today": [{"text": "hai", "sender": "them"}],
				"conversations": {"hanni": [{"text": "min", "sender": "me"}]}
			},
			"notes": [{"title": "Foto pertama"}],
			"photos": {"sections": [{"title": "Album"}]},
			"instagram": {"posts": [{"caption": "halo"}]},
			"social": {"posts": [{"text": "tweet"}]}
		}
	}`

	out, err := ProjectToV1View(v2, KindPhone)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	flat := decodeFlat(t, out)

	if flat["wallpaper_url"] != "assets/w.svg" {
		t.Fatalf("wallpaper_url = %v", flat["wallpaper_url"])
	}
	if flat["passcode_clue"] != "lihat bio" {
		t.Fatalf("passcode_clue = %v", flat["passcode_clue"])
	}
	if flat["story_clock"] != "23:15" {
		t.Fatalf("story_clock = %v, want 23:15", flat["story_clock"])
	}
	if flat["device_name"] != "HP Minji" {
		t.Fatalf("device_name = %v", flat["device_name"])
	}
	if flat["phone_owner"] != "Laras" {
		t.Fatalf("phone_owner = %v", flat["phone_owner"])
	}
	if flat["city"] != "Jakarta" {
		t.Fatalf("city = %v", flat["city"])
	}
	if flat["page_title"] != "Halaman Minji" {
		t.Fatalf("page_title = %v", flat["page_title"])
	}
	if flat["story_date"] != "Sabtu, 4 November" {
		t.Fatalf("story_date = %v", flat["story_date"])
	}
	if flat["appearance"] != "dark" {
		t.Fatalf("appearance = %v", flat["appearance"])
	}
	if flat["chat_app"] != "whatsapp" {
		t.Fatalf("chat_app = %v", flat["chat_app"])
	}
	if flat["weather_temp"] != "24" {
		t.Fatalf("weather_temp = %v", flat["weather_temp"])
	}
	if flat["weather_cond"] != "Hujan Ringan" {
		t.Fatalf("weather_cond = %v", flat["weather_cond"])
	}
	if _, ok := flat["notes"]; !ok {
		t.Fatal("notes not projected back to top level")
	}
	if _, ok := flat["photos"]; !ok {
		t.Fatal("photos not projected to top level")
	}
	if _, ok := flat["instagram_posts"]; !ok {
		t.Fatal("instagram_posts not projected to top level")
	}
	if _, ok := flat["x_posts"]; !ok {
		t.Fatal("x_posts not projected to top level")
	}
	if _, ok := flat["meta"]; !ok {
		t.Fatal("meta not projected to top level")
	}
	appStatus, ok := flat["app_status"].(map[string]any)
	if !ok {
		t.Fatalf("app_status = %T, want object", flat["app_status"])
	}
	if appStatus["chat"] != "whatsapp" {
		t.Fatalf("app_status.chat = %v", appStatus["chat"])
	}
	if _, ok := flat["chat"].(map[string]any); !ok {
		t.Fatalf("chat = %T, want object", flat["chat"])
	}
	if _, ok := flat["home_screen"].(map[string]any); !ok {
		t.Fatalf("home_screen = %T, want object", flat["home_screen"])
	}
	if _, ok := flat["unread"].(map[string]any); !ok {
		t.Fatalf("unread = %T, want object", flat["unread"])
	}

	// Set key harus persis. Key tak terduga (misalnya "passcode") langsung
	// menggagalkan test ini.
	wantKeys := []string{
		"app_status", "appearance", "chat", "chat_app", "city", "device_name",
		"has_passcode", "home_screen", "instagram_posts", "meta", "notes",
		"page_title", "passcode_clue", "passcode_length", "phone_owner", "photos",
		"story_clock", "story_date", "unread", "wallpaper_url", "weather_cond",
		"weather_temp", "x_posts",
	}
	sort.Strings(wantKeys)
	gotKeys := sortedKeys(flat)
	if strings.Join(gotKeys, ",") != strings.Join(wantKeys, ",") {
		t.Fatalf("unexpected key set\n got: %v\nwant: %v", gotKeys, wantKeys)
	}
}

// TestProjectPhoneNeverLeaksPasscode adalah test keamanan yang paling penting:
// dokumen v2 dengan PIN tidak boleh pernah mengirim nilai PIN ke pembaca.
func TestProjectPhoneNeverLeaksPasscode(t *testing.T) {
	v2 := `{"format_version":2,"device":{"passcode":"1212","passcode_clue":"lihat bio"}}`

	out, err := ProjectToV1View(v2, KindPhone)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	flat := decodeFlat(t, out)

	if flat["has_passcode"] != true {
		t.Fatalf("has_passcode = %v, want true", flat["has_passcode"])
	}
	if flat["passcode_length"] != float64(4) {
		t.Fatalf("passcode_length = %v, want 4", flat["passcode_length"])
	}
	if _, leaked := flat["passcode"]; leaked {
		t.Fatal("passcode must never be sent to readers")
	}
	// "passcode_clue" dan "passcode_length" mengandung kata passcode, jadi
	// pencarian dilakukan pada token key yang persis.
	if strings.Contains(out, `"passcode":`) {
		t.Fatalf("raw output contains a passcode key: %s", out)
	}
	if strings.Contains(out, "1212") {
		t.Fatalf("raw output contains the PIN value: %s", out)
	}
}

// TestProjectPhoneWithoutPasscode memastikan dokumen tanpa PIN tidak
// memunculkan flag kunci atau panjang yang menyesatkan.
func TestProjectPhoneWithoutPasscode(t *testing.T) {
	v2 := `{"format_version":2,"device":{"name":"HP Minji","passcode_clue":"tidak ada"}}`

	out, err := ProjectToV1View(v2, KindPhone)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	flat := decodeFlat(t, out)

	if v, ok := flat["has_passcode"]; ok && v != false {
		t.Fatalf("has_passcode = %v, want absent or false", v)
	}
	if _, ok := flat["passcode_length"]; ok {
		t.Fatalf("passcode_length should be absent without a passcode, got %v", flat["passcode_length"])
	}
	if _, leaked := flat["passcode"]; leaked {
		t.Fatal("no passcode key may be emitted")
	}
	if flat["passcode_clue"] != "tidak ada" {
		t.Fatalf("passcode_clue = %v", flat["passcode_clue"])
	}
}

// TestProjectPassesThroughLegacyDocs mengunci perilaku passthrough untuk
// dokumen non-v2 (v1 datar atau JSON aneh).
//
// Catatan penting: dokumen v1 memang berisi "passcode" dan akan lolos apa
// adanya. Ini disengaja dan sama dengan perilaku sanitizePhoneConfig di
// controllers/reader/reading_controller.go: pada jalur v1 kita tidak bisa
// membedakan PIN dari data lain dengan aman, jadi dokumen lama dibiarkan utuh.
// Penyaringan PIN hanya berlaku untuk dokumen v2 yang kita parse.
func TestProjectPassesThroughLegacyDocs(t *testing.T) {
	legacy := `{"passcode":"1212","story_clock":"23:15"}`
	out, err := ProjectToV1View(legacy, KindPhone)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if out != legacy {
		t.Fatalf("legacy doc should pass through verbatim, got %s", out)
	}
	flat := decodeFlat(t, out)
	if flat["story_clock"] != "23:15" {
		t.Fatalf("legacy doc mangled: %s", out)
	}

	// Bukan JSON sama sekali: teruskan apa adanya, jangan panic.
	garbage := `bukan json sama sekali`
	out, err = ProjectToV1View(garbage, KindScript)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if out != garbage {
		t.Fatalf("non-JSON input should pass through verbatim, got %s", out)
	}
}

// TestProjectScriptPreservesCheckpointsAndFlow memastikan kedua bentuk naskah
// tetap sampai ke player: checkpoints (format lama) dan flow (format baru).
func TestProjectScriptPreservesCheckpointsAndFlow(t *testing.T) {
	v2 := `{
		"format_version": 2,
		"checkpoints": [{"id": 1, "title": "Checkpoint 1", "scenes": [{"id": "home", "type": "chat"}]}],
		"flow": {"start": "home", "scenes": [{"id": "home", "type": "chat"}]},
		"notes": [{"title": "catatan"}],
		"photos": [{"url": "a.jpg"}],
		"instagram_posts": [{"caption": "halo"}],
		"x_posts": [{"text": "tweet"}]
	}`

	out, err := ProjectToV1View(v2, KindScript)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	flat := decodeFlat(t, out)

	cps, ok := flat["checkpoints"].([]any)
	if !ok || len(cps) != 1 {
		t.Fatalf("checkpoints = %v, want one checkpoint", flat["checkpoints"])
	}
	flow, ok := flat["flow"].(map[string]any)
	if !ok {
		t.Fatalf("flow = %T, want object", flat["flow"])
	}
	if flow["start"] != "home" {
		t.Fatalf("flow.start = %v", flow["start"])
	}
	for _, key := range []string{"notes", "photos", "instagram_posts", "x_posts"} {
		if _, ok := flat[key]; !ok {
			t.Fatalf("%s missing from projected script", key)
		}
	}
}

// TestProjectEmptyInput mengunci kontrak kosong: string kosong jadi objek kosong
// untuk kedua jenis, bukan error.
func TestProjectEmptyInput(t *testing.T) {
	for _, kind := range []string{KindPhone, KindScript} {
		out, err := ProjectToV1View("   ", kind)
		if err != nil {
			t.Fatalf("%s: unexpected error: %v", kind, err)
		}
		if out != "{}" {
			t.Fatalf("%s: out = %q, want {}", kind, out)
		}
	}
}

// TestProjectUnknownKind memastikan jenis yang tidak dikenal ditolak sebagai
// error validasi, bukan diam-diam diproyeksikan sebagai phone.
func TestProjectUnknownKind(t *testing.T) {
	_, err := ProjectToV1View(`{"format_version":2}`, "video")
	if err == nil {
		t.Fatal("unknown kind must return an error")
	}
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) {
		t.Fatalf("error type = %T, want *errorhandler.AppError", err)
	}
	if appErr.Code != 422 {
		t.Fatalf("error code = %d, want 422", appErr.Code)
	}
	if appErr.Message != "Jenis dokumen AU Modern tidak dikenal." {
		t.Fatalf("error message = %q", appErr.Message)
	}
}

// TestPasscodeHintAliasSurvivesNormalizationAndProjection membuktikan bahwa
// petunjuk yang disimpan klien dengan key lama "passcode_hint" tidak hilang:
// normalisasi v1 memetakannya ke passcode_clue kanonik, dan proyeksi v2 yang
// hanya punya passcode_hint tetap mengirim passcode_clue ke pembaca.
func TestPasscodeHintAliasSurvivesNormalizationAndProjection(t *testing.T) {
	// v1 flat: hanya passcode_hint, tanpa passcode_clue.
	v1 := `{"passcode":"0411","passcode_hint":"Tanggal jadian"}`
	normalized := mustNormalize(t, v1, KindPhone)
	doc := decodePhone(t, normalized)
	if doc.Device == nil || doc.Device.PasscodeClue != "Tanggal jadian" {
		t.Fatalf("normalisasi tidak memetakan passcode_hint ke passcode_clue: %#v", doc.Device)
	}
	out, err := ProjectToV1View(normalized, KindPhone)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	flat := decodeFlat(t, out)
	if flat["passcode_clue"] != "Tanggal jadian" {
		t.Fatalf("passcode_clue = %v, want Tanggal jadian", flat["passcode_clue"])
	}
	if _, leaked := flat["passcode"]; leaked {
		t.Fatal("passcode must never reach the reader")
	}

	// v2 nested: hanya passcode_hint di device. Proyeksi harus jatuh ke alias.
	v2 := `{"format_version":2,"device":{"passcode":"0411","passcode_hint":"lihat bio"}}`
	out, err = ProjectToV1View(v2, KindPhone)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	flat = decodeFlat(t, out)
	if flat["passcode_clue"] != "lihat bio" {
		t.Fatalf("passcode_clue = %v, want lihat bio", flat["passcode_clue"])
	}

	// passcode_clue kanonik menang atas alias bila keduanya ada.
	both := `{"passcode_clue":"kanonik","passcode_hint":"alias"}`
	doc = decodePhone(t, mustNormalize(t, both, KindPhone))
	if doc.Device == nil || doc.Device.PasscodeClue != "kanonik" {
		t.Fatalf("passcode_clue harus menang atas passcode_hint: %#v", doc.Device)
	}
}
