package modernau

import (
	"encoding/json"
	"strings"
	"testing"
)

func TestQC10CallAcceptsTextAndOrderedTranscriptWithoutRewritingStorage(t *testing.T) {
	for _, transcript := range []string{`"Halo"`, `["Halo", "Aku di sini"]`, `[{"sender":"Arka","text":"Halo"},{"sender":"Rani","text":"Aku di sini"}]`} {
		script := `{"format_version":2,"flow":{"start":"call","scenes":[{"id":"call","type":"call","transcript":` + transcript + `}]}}`
		if err := ValidatePublishScript(script); err != nil {
			t.Fatalf("%s: %v", transcript, err)
		}
		doc, err := NormalizeDocument(json.RawMessage(`{"phone":{"format_version":2},"script":` + script + `}`))
		if err != nil {
			t.Fatal(err)
		}
		if !strings.Contains(string(doc["script"]), transcript) {
			t.Fatal("transcript representation lost")
		}
	}
	if err := ValidatePublishScript(`{"flow":{"scenes":[{"id":"call","type":"call","transcript":[{"text":" "}]}]}}`); err == nil {
		t.Fatal("empty transcript must remain invalid")
	}
}

func TestQC10TerminalPresentationAliasIsNotASecondGraphNode(t *testing.T) {
	for _, kind := range []string{"ending", "blackout"} {
		raw := `{"flow":{"scenes":[{"id":"end","type":"` + kind + `","text":"Tamat"}],"endings":{"end":{"title":"Akhir","presentation":"note"}}}}`
		if err := ValidatePublishScript(raw); err != nil {
			t.Fatal(err)
		}
	}
	raw := `{"flow":{"scenes":[{"id":"same","type":"chat","text":"Hallo"}],"endings":{"same":{"title":"Ambigu"}}}}`
	if err := ValidatePublishScript(raw); err == nil {
		t.Fatal("nonterminal duplicate must be rejected")
	}
}

func TestQC10ModernMediaRequiresPublicHTTPSAndRetainsFragments(t *testing.T) {
	for _, address := range []string{"http://example.com/video", "https://altverse.web.id/panduan#bab-3", "https://admin.altverse.web.id/", "https://127.0.0.1/video", "https://10.1.2.3/video", "https://[::1]/video", "https://localhost/video", "https://user:secret@example.com/video"} {
		raw := `{"flow":{"scenes":[{"id":"video","type":"youtube","video_url":"` + address + `"}]}}`
		if err := ValidateDraft(raw, KindScript); err == nil {
			t.Errorf("unsafe media accepted: %s", address)
		}
	}
	for _, address := range []string{"https://example.com/video#bab-3", "https://img.altverse.web.id/assets/video.mp4", "https://api.altverse.web.id/api/v1/images/assets/photo.png", "assets/photo.png"} {
		raw := `{"flow":{"scenes":[{"id":"video","type":"youtube","video_url":"` + address + `"}]}}`
		if err := ValidateDraft(raw, KindScript); err != nil {
			t.Errorf("safe media %s: %v", address, err)
		}
	}
}
