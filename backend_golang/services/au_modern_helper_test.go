package services

import (
	"encoding/json"
	"strings"
	"testing"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
)

// TestNormalizeAndValidatePhoneUpgradesLegacy mengunci bahwa dokumen v1 yang
// dikirim Studio naik ke formatVersion 2 sebelum disimpan. Tanpa ini, dokumen
// lama akan tersimpan apa adanya dan normalizer tidak pernah dipakai.
func TestNormalizeAndValidatePhoneUpgradesLegacy(t *testing.T) {
	v1 := `{"passcode":"1212","story_clock":"23:15","wallpaper_url":"assets/w.svg","phone_owner":"Laras","city":"Jakarta"}`
	out, err := normalizeAndValidatePhone(&v1)
	if err != nil {
		t.Fatal(err)
	}
	if out == nil {
		t.Fatal("expected non-nil output")
	}
	var doc map[string]any
	if err := json.Unmarshal([]byte(*out), &doc); err != nil {
		t.Fatal(err)
	}
	if doc["format_version"] != float64(2) {
		t.Fatalf("format_version = %v, want 2", doc["format_version"])
	}
	device, ok := doc["device"].(map[string]any)
	if !ok {
		t.Fatalf("device missing: %s", *out)
	}
	if device["passcode"] != "1212" {
		t.Fatalf("passcode lost: %v", device)
	}
	if device["start_minute"] != float64(1395) {
		t.Fatalf("start_minute = %v, want 1395", device["start_minute"])
	}
	if device["owner"] != "Laras" {
		t.Fatalf("owner lost: %v", device["owner"])
	}
	if device["city"] != "Jakarta" {
		t.Fatalf("city lost: %v", device["city"])
	}
}

func TestNormalizeAndValidatePhoneRejectsInvalid(t *testing.T) {
	cases := []string{
		`{"format_version":2,"device":{"passcode":"abcd"}}`,
		`{"format_version":2,"device":{"passcode":"12"}}`,
		`{"format_version":2,"device":{"start_minute":9999}}`,
		`{"format_version":2,"device":{"frame":"nokia"}}`,
		`{"format_version":2,"device":{"home_screen":{"apps":["teleport"]}}}`,
	}
	for _, bad := range cases {
		bad := bad
		if _, err := normalizeAndValidatePhone(&bad); err == nil {
			t.Fatalf("expected validation error for %s", bad)
		}
	}
}

// TestNormalizeAndValidatePhonePassesNilAndEmpty mengunci bahwa tidak ada
// dokumen berarti tidak ada yang berubah. Ini jalur yang dipakai saat author
// membuat cerita baru dan belum mengisi apa pun.
func TestNormalizeAndValidatePhonePassesNilAndEmpty(t *testing.T) {
	if out, err := normalizeAndValidatePhone(nil); err != nil || out != nil {
		t.Fatalf("nil should pass through: out=%v err=%v", out, err)
	}
	empty := ""
	out, err := normalizeAndValidatePhone(&empty)
	if err != nil {
		t.Fatal(err)
	}
	if out == nil || *out != "" {
		t.Fatalf("empty should pass through unchanged, got %v", out)
	}
	spaces := "   "
	out, err = normalizeAndValidatePhone(&spaces)
	if err != nil {
		t.Fatal(err)
	}
	if out == nil || *out != spaces {
		t.Fatalf("whitespace should pass through unchanged, got %v", out)
	}
}

func TestNormalizeAndValidateScriptUpgradesLegacy(t *testing.T) {
	v1 := `{"checkpoints":[{"id":1,"title":"CP1","scenes":[{"id":"s1","type":"chat"}]}]}`
	out, err := normalizeAndValidateScript(&v1)
	if err != nil {
		t.Fatal(err)
	}
	if out == nil || *out == "" {
		t.Fatal("expected non-empty output")
	}
	if !strings.Contains(*out, `"format_version":2`) {
		t.Fatalf("format_version missing: %s", *out)
	}
	if !strings.Contains(*out, `"CP1"`) {
		t.Fatalf("checkpoint title lost: %s", *out)
	}
}

func TestNormalizeAndValidateScriptRejectsDanglingChoice(t *testing.T) {
	bad := `{"format_version":2,"flow":{"start":"a","scenes":[
		{"id":"a","type":"choice","choices":[{"text":"x","to":"ghost"}]}
	]}}`
	if _, err := normalizeAndValidateScript(&bad); err == nil {
		t.Fatal("expected validation error")
	}
}

func TestNormalizeAndValidateScriptPassesNilAndEmpty(t *testing.T) {
	if out, err := normalizeAndValidateScript(nil); err != nil || out != nil {
		t.Fatalf("nil should pass through: out=%v err=%v", out, err)
	}
	empty := ""
	out, err := normalizeAndValidateScript(&empty)
	if err != nil {
		t.Fatal(err)
	}
	if out == nil || *out != "" {
		t.Fatalf("empty should pass through unchanged, got %v", out)
	}
}

// TestQuotaStillAppliesAfterNormalize adalah test paling penting di file ini.
// Normalizer mengubah bentuk dokumen; kalau bentuknya berubah sedemikian rupa
// sehingga validateModernQuota tidak lagi menghitung checkpoint, kuota Free
// bisa ditembus. Test ini mengunci bahwa empat checkpoint tetap ditolak.
func TestQuotaStillAppliesAfterNormalize(t *testing.T) {
	free := &models.Series{AuType: "modern", Author: models.User{}}
	v1 := `{"checkpoints":[{"id":1,"scenes":[]},{"id":2,"scenes":[]},{"id":3,"scenes":[]},{"id":4,"scenes":[]}]}`
	out, err := normalizeAndValidateScript(&v1)
	if err != nil {
		t.Fatal(err)
	}
	if err := validateModernQuota(free, out); err == nil {
		t.Fatal("quota must still reject 4 checkpoints for Free author after normalize")
	}

	// Tiga checkpoint tetap lolos, supaya test di atas tidak lulus hanya
	// karena semua ditolak.
	three := `{"checkpoints":[{"id":1,"scenes":[]},{"id":2,"scenes":[]},{"id":3,"scenes":[]}]}`
	out3, err := normalizeAndValidateScript(&three)
	if err != nil {
		t.Fatal(err)
	}
	if err := validateModernQuota(free, out3); err != nil {
		t.Fatalf("3 checkpoints must be allowed for Free: %v", err)
	}
}

func TestValidatePublishedSlug(t *testing.T) {
	valid := []string{"kota-lama", "au-2026", "a", "sebelum-kota-ini-lupa"}
	for _, s := range valid {
		if err := validatePublishedSlug(s); err != nil {
			t.Fatalf("%q should be valid: %v", s, err)
		}
	}
	invalid := []string{
		"",
		"Kota-Lama",
		"kota lama",
		"kota_lama",
		"-kota",
		"kota-",
		"a--b",
		"this-slug-is-way-too-long-and-exceeds-the-sixty-three-character-limit",
	}
	for _, s := range invalid {
		if err := validatePublishedSlug(s); err == nil {
			t.Fatalf("%q should be invalid", s)
		}
	}
}

// TestSlugErrorIsUserFriendly memastikan pesan slug tidak membocorkan nama
// field atau tipe Go, karena pesan ini tampil di Studio.
func TestSlugErrorIsUserFriendly(t *testing.T) {
	err := validatePublishedSlug("Kota Lama")
	if err == nil {
		t.Fatal("expected an error")
	}
	appErr, ok := err.(*errorhandler.AppError)
	if !ok {
		t.Fatalf("expected *errorhandler.AppError, got %T", err)
	}
	msg := appErr.Message
	if strings.Contains(msg, "AuPublishedSlug") || strings.Contains(msg, "json") {
		t.Fatalf("message leaks implementation detail: %s", msg)
	}
	if !strings.Contains(msg, "tautan publik") {
		t.Fatalf("message should be about the public link: %s", msg)
	}
	if appErr.Code != 422 {
		t.Fatalf("code = %d, want 422", appErr.Code)
	}
}
