package modernau

import (
	"encoding/json"
	"strings"
	"testing"
)

func TestLegacyMigrationPreservesMessagesAppsStatusAndExtensions(t *testing.T) {
	raw := `{"app_status":{"notes":"hidden","instagram":"locked"},"story_clock":"00:00","device":{"future":{"nested":true}},"apps":{"mail":{"messages":[{"id":"m","subject":"Secret"}]},"future":{"data":false}},"extension":42}`
	normalized, err := NormalizeToV2(raw, KindPhone)
	if err != nil {
		t.Fatal(err)
	}
	for _, fragment := range []string{`"notes":"hidden"`, `"extension":42`, `"nested":true`, `"subject":"Secret"`} {
		if !strings.Contains(normalized, fragment) {
			t.Fatalf("lost %s in %s", fragment, normalized)
		}
	}
	view, err := ProjectToV1View(normalized, KindPhone)
	if err != nil {
		t.Fatal(err)
	}
	var projected map[string]any
	_ = json.Unmarshal([]byte(view), &projected)
	if projected["story_clock"] != "00:00" {
		t.Fatalf("midnight lost: %s", view)
	}
	if projected["app_status"].(map[string]any)["notes"] != "hidden" {
		t.Fatal("status lost")
	}
}
func TestValidateRawExtensionsAndEndingTargets(t *testing.T) {
	raw := `{"format_version":2,"flow":{"start":"hello","scenes":[{"id":"hello","type":"linear","next":"mail","messages":[{"sender":"me","text":"hi","media_url":"javascript:bad"}]},{"id":"mail","type":"mail","next":"done"}]},"endings":{"done":{"title":"End","presentation":"notes","lines":[{"text":"done"}]}}}`
	if err := Validate(raw, KindScript); err == nil {
		t.Fatal("unsafe nested media accepted")
	}
	raw = strings.Replace(raw, "javascript:bad", "https://example.com/image.png", 1)
	if err := Validate(raw, KindScript); err != nil {
		t.Fatal(err)
	}
}
func TestReaderDocumentRedactsNestedPinsWithoutLosingUnknownData(t *testing.T) {
	doc, err := NormalizeDocument(json.RawMessage(`{"phone":{"format_version":2,"device":{"passcode":"4321","start_minute":0},"extension":{"pin":"4321","safe":true}},"script":{"format_version":2,"flow":{"scenes":[{"id":"s","type":"mail","messages":[{"text":"Hi","delay_ms":100}]}]}}}`))
	if err != nil {
		t.Fatal(err)
	}
	safe := ReaderDocument(doc, 9)
	raw, _ := json.Marshal(safe)
	if strings.Contains(string(raw), "4321") {
		t.Fatal("PIN leaked")
	}
	if !strings.Contains(string(raw), `"delay_ms":100`) || !strings.Contains(string(raw), `"safe":true`) || !strings.Contains(string(raw), `"revision":9`) {
		t.Fatalf("reader lost fields: %s", raw)
	}
}

func TestLegacyTweetSceneUsesPostOnXBehavior(t *testing.T) {
	if got := CanonicalSceneType("tweet"); got != ScenePostOnX {
		t.Fatalf("CanonicalSceneType(tweet) = %q, want %q", got, ScenePostOnX)
	}
	if !IsKnownSceneType("tweet") {
		t.Fatal("legacy tweet scenes must remain accepted")
	}
	if err := Validate(`{"format_version":2,"flow":{"start":"tweet","scenes":[{"id":"tweet","type":"tweet","text":"Post lama"}]}}`, KindScript); err != nil {
		t.Fatalf("legacy tweet content should remain readable: %v", err)
	}
}
