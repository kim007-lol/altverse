package reader

import (
	"encoding/json"
	"strings"
	"testing"
)

// TestSanitizePhoneConfigV2ProjectsToFlatShape mengunci bahwa dokumen
// formatVersion 2 sampai ke player dalam bentuk datar yang ia baca, dan
// passcode tidak pernah ikut.
func TestSanitizePhoneConfigV2ProjectsToFlatShape(t *testing.T) {
	raw := `{
		"format_version": 2,
		"device": {
			"name": "HP Minji",
			"passcode": "1212",
			"passcode_clue": "lihat bio",
			"start_minute": 1395,
			"wallpapers": ["assets/w.svg"]
		},
		"apps": {"notes": [{"title": "Foto pertama"}]}
	}`

	got := sanitizePhoneConfig(raw)
	if got == nil {
		t.Fatal("expected a map")
	}
	if _, leaked := got["passcode"]; leaked {
		t.Fatal("passcode must never reach the reader")
	}
	if got["has_passcode"] != true {
		t.Fatalf("has_passcode = %v, want true", got["has_passcode"])
	}
	if n, ok := toNumber(got["passcode_length"]); !ok || n != 4 {
		t.Fatalf("passcode_length = %v, want 4", got["passcode_length"])
	}
	if got["passcode_clue"] != "lihat bio" {
		t.Fatalf("passcode_clue = %v", got["passcode_clue"])
	}
	// Player lama membaca key datar ini.
	if got["wallpaper_url"] != "assets/w.svg" {
		t.Fatalf("wallpaper_url = %v", got["wallpaper_url"])
	}
	if got["story_clock"] != "23:15" {
		t.Fatalf("story_clock = %v", got["story_clock"])
	}
	if got["device_name"] != "HP Minji" {
		t.Fatalf("device_name = %v", got["device_name"])
	}
	if _, ok := got["notes"]; !ok {
		t.Fatal("notes missing from projected payload")
	}
}

// TestSanitizePhoneConfigV2WithoutPasscode memastikan dokumen v2 tanpa PIN
// tetap mengirim has_passcode=false, supaya player tidak meminta PIN.
func TestSanitizePhoneConfigV2WithoutPasscode(t *testing.T) {
	raw := `{"format_version":2,"device":{"name":"HP Minji","wallpaper_url":""}}`
	got := sanitizePhoneConfig(raw)
	if got["has_passcode"] != false {
		t.Fatalf("has_passcode = %v, want false", got["has_passcode"])
	}
	if _, leaked := got["passcode"]; leaked {
		t.Fatal("passcode key must not exist")
	}
}

// TestSanitizePhoneConfigLegacyStillWorks mengunci bahwa dokumen v1 lama
// tetap mendapat metadata passcode yang sama seperti sebelumnya. Ini jalur
// yang dipakai semua cerita yang sudah terbit.
func TestSanitizePhoneConfigLegacyStillWorks(t *testing.T) {
	raw := `{"wallpaper_url":"https://img/w.png","passcode":"0412","passcode_clue":"Tanggal jadian"}`
	got := sanitizePhoneConfig(raw)
	if _, leaked := got["passcode"]; leaked {
		t.Fatal("passcode must be stripped")
	}
	if got["has_passcode"] != true || got["passcode_length"] != 4 {
		t.Fatalf("legacy metadata lost: %+v", got)
	}
	if got["wallpaper_url"] != "https://img/w.png" {
		t.Fatalf("legacy wallpaper lost: %v", got["wallpaper_url"])
	}
}

// TestSanitizePhoneConfigNeverLeaksPasscode is a belt-and-braces test over
// several shapes: the serialized output must not contain the literal PIN.
func TestSanitizePhoneConfigNeverLeaksPasscode(t *testing.T) {
	cases := []string{
		`{"passcode":"9911"}`,
		`{"format_version":2,"device":{"passcode":"9911"}}`,
		`{"format_version":2,"device":{"passcode":"9911"},"apps":{}}`,
	}
	for _, raw := range cases {
		got := sanitizePhoneConfig(raw)
		b, err := json.Marshal(got)
		if err != nil {
			t.Fatal(err)
		}
		if strings.Contains(string(b), "9911") {
			t.Fatalf("PIN leaked in output for %s: %s", raw, b)
		}
	}
}

// toNumber menerima nilai numerik dari map hasil JSON (float64) maupun dari
// nilai yang dibuat langsung di Go (int), supaya test tidak rapuh terhadap
// jalur mana yang menghasilkan nilai tersebut.
func toNumber(v any) (int, bool) {
	switch n := v.(type) {
	case int:
		return n, true
	case int64:
		return int(n), true
	case float64:
		return int(n), true
	}
	return 0, false
}

func TestSanitizePhoneConfigHandlesGarbage(t *testing.T) {
	for _, raw := range []string{"", "not json", "[]", "null"} {
		// Tidak boleh panic. Nil boleh, asal tidak meledak.
		_ = sanitizePhoneConfig(raw)
	}
}

func TestIsV2PhoneDoc(t *testing.T) {
	if isV2PhoneDoc(`{"wallpaper_url":"x","passcode":"1212"}`) {
		t.Fatal("legacy doc must not be detected as v2")
	}
	if !isV2PhoneDoc(`{"format_version":2,"device":{}}`) {
		t.Fatal("v2 doc must be detected")
	}
	if isV2PhoneDoc(`{"format_version":1}`) {
		t.Fatal("v1 doc must not be detected as v2")
	}
	if isV2PhoneDoc("garbage") {
		t.Fatal("garbage must not be detected as v2")
	}
}
