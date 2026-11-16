package reader

import (
	"encoding/json"
	"testing"

	"aureader/backend/errorhandler"
)

// TestAuProgressStateRoundTrip mengunci bahwa semua field bertahan melewati
// serialisasi. Kalau satu field hilang di sini, pembaca akan kehilangan
// posisinya saat ganti perangkat.
func TestAuProgressStateRoundTrip(t *testing.T) {
	state := AuProgressState{
		Mode:             "modern",
		CheckpointIdx:    2,
		SceneIdx:         5,
		RevealedMessages: 14,
		PinUnlocked:      true,
		ActiveApp:        "messages",
		PhoneScreen:      "homescreen",
		UnlockedNotes:    []string{"note-1", "note-2"},
		ProgressPercent:  42.5,
	}
	b, err := json.Marshal(state)
	if err != nil {
		t.Fatal(err)
	}
	var back AuProgressState
	if err := json.Unmarshal(b, &back); err != nil {
		t.Fatal(err)
	}
	if back.Mode != "modern" || back.CheckpointIdx != 2 || back.SceneIdx != 5 {
		t.Fatalf("core fields lost: %+v", back)
	}
	if back.RevealedMessages != 14 || !back.PinUnlocked {
		t.Fatalf("modern state lost: %+v", back)
	}
	if back.ActiveApp != "messages" || back.PhoneScreen != "homescreen" {
		t.Fatalf("phone state lost: %+v", back)
	}
	if len(back.UnlockedNotes) != 2 {
		t.Fatalf("unlocked notes lost: %+v", back.UnlockedNotes)
	}
	if back.ProgressPercent != 42.5 {
		t.Fatalf("progress percent lost: %v", back.ProgressPercent)
	}
}

// TestAuProgressClassicState memastikan AU Classic memakai field yang berbeda
// dan tetap bertahan. Ini yang membuat posisi gulir tidak hilang.
func TestAuProgressClassicState(t *testing.T) {
	state := AuProgressState{
		Mode:          "classic",
		LastReadBlock: 7,
		ScrollOffset:  412.5,
	}
	b, err := json.Marshal(state)
	if err != nil {
		t.Fatal(err)
	}
	var back AuProgressState
	if err := json.Unmarshal(b, &back); err != nil {
		t.Fatal(err)
	}
	if back.LastReadBlock != 7 || back.ScrollOffset != 412.5 {
		t.Fatalf("classic fields lost: %+v", back)
	}
}

func TestValidateAuProgressMode(t *testing.T) {
	for _, ok := range []string{"modern", "classic", " modern ", "classic\n"} {
		if err := validateAuProgressMode(ok); err != nil {
			t.Fatalf("%q should be valid: %v", ok, err)
		}
	}
	for _, bad := range []string{"", "teleport", "MODERN", "class", "classic2"} {
		if err := validateAuProgressMode(bad); err == nil {
			t.Fatalf("%q should be rejected", bad)
		}
	}
}

// TestAuProgressModeErrorIsUserFriendly memastikan pesan yang benar-benar
// dikirim ke klien (AppError.Message, bukan Error() yang berisi sentinel)
// tidak membocorkan nama tipe Go atau nama field JSON.
func TestAuProgressModeErrorIsUserFriendly(t *testing.T) {
	appErr, ok := validateAuProgressMode("teleport").(*errorhandler.AppError)
	if !ok {
		t.Fatal("expected an *AppError")
	}
	if appErr.Code != 422 {
		t.Fatalf("code = %d, want 422", appErr.Code)
	}
	msg := appErr.Message
	for _, leak := range []string{"AuProgressState", "mode", "json", "string", "validation failed"} {
		if contains(msg, leak) {
			t.Fatalf("message leaks implementation detail %q: %s", leak, msg)
		}
	}
	if !contains(msg, "tidak dikenali") {
		t.Fatalf("message should explain in plain Indonesian: %s", msg)
	}
}

// TestParseUintParamRejectsGarbage mengunci bahwa alamat episode yang aneh
// ditolak dengan pesan ramah, bukan panic atau nol diam-diam.
func TestParseUintParamRejectsGarbage(t *testing.T) {
	// parseUintParam butuh *gin.Context; helper di bawah menguji logikanya
	// lewat jalur yang sama tanpa merender HTTP.
	for _, s := range []string{"", "abc", "1a", "-1", "1.5"} {
		if _, err := parsePositiveUint(s); err == nil {
			t.Fatalf("%q should be rejected", s)
		}
	}
	for _, s := range []string{"1", "42", "999"} {
		got, err := parsePositiveUint(s)
		if err != nil {
			t.Fatalf("%q should parse: %v", s, err)
		}
		if got == 0 {
			t.Fatalf("%q parsed to zero", s)
		}
	}
}

func contains(haystack, needle string) bool {
	return len(haystack) >= len(needle) && indexOf(haystack, needle) >= 0
}

func indexOf(h, n string) int {
	for i := 0; i+len(n) <= len(h); i++ {
		if h[i:i+len(n)] == n {
			return i
		}
	}
	return -1
}
