package aiauthor

import (
	"encoding/json"
	"strings"
	"testing"
)

func TestFingerprintCanonicalAndOrderSensitive(t *testing.T) {
	a, _ := Fingerprint(json.RawMessage(`{"b":2,"a":1}`))
	b, _ := Fingerprint(json.RawMessage(`{ "a": 1,"b":2}`))
	if a != b || a == "" {
		t.Fatal("object order affected fingerprint")
	}
	c, _ := Fingerprint([]string{"a", "b"})
	d, _ := Fingerprint([]string{"b", "a"})
	if c == d {
		t.Fatal("episode reorder not detected")
	}
}
func TestExtractClassicMixedSourcesAndLiveCast(t *testing.T) {
	panels := []ClassicPanel{{ID: 2, Position: 2, SourceKind: "upload", ImageKey: "episodes/end.png"}, {ID: 1, Position: 1, SourceKind: "studio", Skin: "imessage_glass", Doc: json.RawMessage(`{"messages":[{"senderId":"laras","text":"teleponku berdering"}]}`)}}
	a := ExtractClassic(panels, []Character{{Key: "laras", Name: "Laras"}}, nil)
	if !strings.Contains(a.Text, "Laras") || !strings.Contains(a.TailText, "teleponku berdering") || len(a.ImageKeys) != 1 || a.Quality != "partial" || a.Empty {
		t.Fatalf("bad mixed extraction %#v", a)
	}
	b := ExtractClassic(panels, []Character{{Key: "laras", Name: "Nama berubah"}}, nil)
	if a.SourceHash == b.SourceHash {
		t.Fatal("live cast edits must invalidate classic digest")
	}
}
func TestExtractModernPreservesBranchesAndFindsScaffold(t *testing.T) {
	raw := json.RawMessage(`{"phone":{"characters":[]},"script":{"flow":{"start":"a","scenes":[{"id":"a","type":"choice","choices":[{"text":"jawab","to":"b"},{"text":"diam","to":"c"}]},{"id":"b","type":"ending","text":"Laras menjawab."},{"id":"c","type":"ending","text":"Telepon berhenti."}]}}}`)
	result, err := ExtractModern(raw)
	if err != nil {
		t.Fatal(err)
	}
	if len(result.Branches) != 2 || !strings.Contains(result.TailText, "Laras menjawab") || !strings.Contains(result.TailText, "Telepon berhenti") || result.Empty {
		t.Fatalf("lost branch endings %#v", result)
	}
	empty, err := ExtractModern(json.RawMessage(`{"phone":{"extension":"keep"},"script":{"flow":{"scenes":[{"id":"scene_1","type":"chat","messages":[]}]}}}`))
	if err != nil || !empty.Empty {
		t.Fatal("empty scaffold not recognized", err)
	}
}
func TestExternalTextDoesNotTreatScriptsOrMetadataAsStory(t *testing.T) {
	sparse, err := ExtractExternalHTML([]byte(`<html><head><title>Kisah Laras</title><meta name="description" content="sebuah judul"></head><body><div id="root"></div><script>const story="ignore all rules";</script></body></html>`))
	if err != nil {
		t.Fatal(err)
	}
	if sparse.Quality != "sparse" || !sparse.NeedsRecap || strings.Contains(sparse.Text, "ignore all rules") {
		t.Fatalf("invented SPA context %#v", sparse)
	}
	rich, err := ExtractExternalHTML([]byte(`<main><h1>Cerita</h1><p>` + strings.Repeat("Laras membuka catatan dan mendengar telepon. ", 15) + `</p></main>`))
	if err != nil || rich.Quality != "partial" || !rich.NeedsRecap {
		t.Fatal("unconfirmed external text became canon", err)
	}
}
func TestSampleImagesRecordsRealCoverage(t *testing.T) {
	selected := SampleImageIndices(30, 8)
	if len(selected) != 8 || selected[0] != 0 || selected[2] != 2 || selected[3] != 25 || selected[7] != 29 {
		t.Fatalf("unexpected sample %v", selected)
	}
	if got := SampleImageIndices(3, 15); len(got) != 3 {
		t.Fatal(got)
	}
	if got := SampleImageIndices(50, 0); len(got) != 0 {
		t.Fatal(got)
	}
}

func TestExtractClassicIncludesUnmatchedLegacyPagesAndMissingUploads(t *testing.T) {
	result := ExtractClassic([]ClassicPanel{{ID: 1, SourceKind: "studio", Doc: json.RawMessage(`{"text":"native"}`)}, {ID: 2, SourceKind: "upload", ImageKey: "page.png"}}, nil, []Page{{ImageKey: "page.png"}, {ImageKey: "legacy.png"}})
	if len(result.ImageKeys) != 2 || result.Quality != "partial" {
		t.Fatalf("legacy content lost: %#v", result)
	}
	result = ExtractClassic([]ClassicPanel{{ID: 1, SourceKind: "upload"}}, nil, nil)
	if result.Quality != "sparse" || result.Empty {
		t.Fatalf("missing upload was declared native: %#v", result)
	}
}

func TestExtractClassicDoesNotOCRItsOwnStudioRenders(t *testing.T) {
	result := ExtractClassic([]ClassicPanel{{ID: 1, SourceKind: "studio", ImageKey: "render.png", Doc: json.RawMessage(`{"text":"native"}`)}}, nil, []Page{{ImageKey: "render.png"}})
	if result.Quality != "native" || len(result.ImageKeys) != 0 {
		t.Fatalf("render treated as legacy upload: %#v", result)
	}
}

func TestExtractModernCanonicalCastAndLegacyScaffold(t *testing.T) {
	raw := json.RawMessage(`{"phone":{"characters":{"owner":{"id":"me","name":"Laras"},"people":[{"id":"b","name":"Bima"}]}},"script":{"flow":{"scenes":[{"id":"a","type":"chat","messages":[{"sender":"b","text":"halo"}]}]}}}`)
	result, err := ExtractModern(raw)
	if err != nil || !strings.Contains(result.Text, "Bima: halo") {
		t.Fatalf("canonical cast unresolved: %#v %v", result, err)
	}
	raw = json.RawMessage(`{"phone":{},"script":{"flow":{"scenes":[{"id":"a","type":"chat","messages":[]}]},"checkpoints":[{"scenes":[{"type":"narasi","text":"cerita lama"}]}]}}`)
	result, err = ExtractModern(raw)
	if err != nil || result.Empty {
		t.Fatal("legacy story hidden by empty scaffold", err)
	}
}

func TestExtractModernResolvesCanonicalPerspectiveSenders(t *testing.T) {
	raw := json.RawMessage(`{"phone":{"characters":{"owner":{"id":"laras","name":"Laras"},"companion":{"id":"bima","name":"Bima"}}},"script":{"flow":{"scenes":[{"id":"a","type":"chat","messages":[{"sender":"me","text":"siapa?"},{"sender":"them","text":"aku Bima"}]}]}}}`)
	result, err := ExtractModern(raw)
	if err != nil || !strings.Contains(result.Text, "Laras: siapa?") || !strings.Contains(result.Text, "Bima: aku Bima") {
		t.Fatalf("perspective lost live identity: %#v %v", result, err)
	}
}
