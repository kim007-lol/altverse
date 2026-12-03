package aiauthor

import (
	"aureader/backend/pkg/classic"
	"encoding/json"
	"strings"
	"testing"
)

func TestCompilerRejectsTrailingJSONAndLegacyAppend(t *testing.T) {
	proposal := json.RawMessage(`{"panels":[{"skin":"imessage_glass","doc":{"text":"halo"}}]} {"extra":true}`)
	if _, err := CompileClassic(proposal, CompileOptions{}); err == nil {
		t.Fatal("trailing document accepted")
	}
	legacy := json.RawMessage(`{"phone":{},"script":{"checkpoints":[{"id":1,"scenes":[{"type":"narasi","text":"lama"}]}]}}`)
	if _, err := CompileModern(legacy, json.RawMessage(`{"scenes":[{"id":"a","type":"narasi","text":"baru"}]}`), CompileOptions{InsertMode: "append", IDPrefix: "j"}); err == nil {
		t.Fatal("legacy content hidden by new flow")
	}
}

func TestInlineModernOnlyChangesSelectedTextAndKeepsMetadata(t *testing.T) {
	current := json.RawMessage(`{"phone":{"extra":"keep"},"script":{"flow":{"start":"a","scenes":[{"id":"a","type":"chat","contact":"b","custom":"keep","next":"b","messages":[{"id":"m","sender":"b","text":"lama","media_url":"episodes/image.png","reaction":"love"}]},{"id":"b","type":"ending","text":"akhir"}]}}}`)
	result, err := CompileInlineModern(current, json.RawMessage(`{"scenes":[{"id":"a","type":"chat","messages":[{"text":"teks baru"}]}]}`), "a", CompileOptions{})
	if err != nil {
		t.Fatal(err)
	}
	var doc map[string]any
	_ = json.Unmarshal(result.Document, &doc)
	scenes := array(object(object(doc["script"])["flow"])["scenes"])
	first := object(scenes[0])
	msg := object(array(first["messages"])[0])
	if first["id"] != "a" || first["next"] != "b" || first["custom"] != "keep" || msg["reaction"] != "love" || msg["media_url"] != "episodes/image.png" || msg["text"] != "teks baru" || object(scenes[1])["text"] != "akhir" {
		t.Fatalf("collateral change: %s", result.Document)
	}
	for _, bad := range []string{`{"scenes":[{"next":"evil","text":"baru"}]}`, `{"scenes":[{"messages":[]}]}`, `{"scenes":[{"messages":[{"sender":"evil","text":"baru"}]}]}`, `{"scenes":[{"type":"ending","text":"baru"}]}`} {
		if _, err := CompileInlineModern(current, json.RawMessage(bad), "a", CompileOptions{}); err == nil {
			t.Fatalf("unsafe inline accepted: %s", bad)
		}
	}
}

func TestInlineClassicPreservesCastSkinAndNontextMetadata(t *testing.T) {
	original := classic.PanelInput{Mode: "chat", Skin: "imessage_glass", SourceKind: "studio", DocJSON: json.RawMessage(`{"theme":"dark","messages":[{"id":"m","senderId":"b","text":"lama","imageUrl":"episodes/a.png","reaction":"love"}],"custom":"keep"}`)}
	result, err := CompileInlineClassic(original, json.RawMessage(`{"panels":[{"skin":"imessage_glass","doc":{"messages":[{"text":"baru"}]}}]}`), CompileOptions{})
	if err != nil {
		t.Fatal(err)
	}
	var doc map[string]any
	_ = json.Unmarshal(result.DocJSON, &doc)
	msg := object(array(doc["messages"])[0])
	if doc["theme"] != "dark" || doc["custom"] != "keep" || msg["senderId"] != "b" || msg["imageUrl"] != "episodes/a.png" || msg["reaction"] != "love" || msg["text"] != "baru" {
		t.Fatalf("collateral edit %s", result.DocJSON)
	}
	if _, err = CompileInlineClassic(original, json.RawMessage(`{"panels":[{"skin":"whatsapp","doc":{"messages":[{"text":"baru"}]}}]}`), CompileOptions{}); err == nil {
		t.Fatal("inline changed skin")
	}
}

func TestCompileClassicUsesRealValidatorAndKnownCast(t *testing.T) {
	raw := json.RawMessage(`{"panels":[{"skin":"imessage_glass","doc":{"messages":[{"senderId":"laras","text":"halo"}]}}]}`)
	out, err := CompileClassic(raw, CompileOptions{AllowedCast: map[string]bool{"laras": true}, DefaultRatio: "4:5"})
	if err != nil || len(out) != 1 || out[0].SourceKind != "studio" || len(out[0].CastRefs) != 1 {
		t.Fatalf("compile %#v %v", out, err)
	}
	if _, err := CompileClassic(raw, CompileOptions{}); err == nil {
		t.Fatal("unapproved cast accepted")
	}
	if _, err := CompileClassic(json.RawMessage(`{"panels":[{"skin":"bca_transfer","doc":{}}]}`), CompileOptions{}); err == nil {
		t.Fatal("banned skin accepted")
	}
	if _, err := CompileClassic(json.RawMessage(`{"panels":[{"skin":"imessage_glass","doc":{"imageUrl":"https://evil.example/photo.png"}}]}`), CompileOptions{}); err == nil {
		t.Fatal("model-invented asset accepted")
	}
	if _, err := CompileClassic(json.RawMessage(`{"panels":[{"skin":"imessage_glass","mode":"image","doc":{"text":"tidak selaras"}}]}`), CompileOptions{}); err == nil {
		t.Fatal("AI skin/mode mismatch accepted")
	}
}

func TestCompileClassicDefaultsMissingChatPerspectiveAndPreservesExplicitSide(t *testing.T) {
	proposal := json.RawMessage(`{"panels":[{"skin":"imessage_glass","doc":{"messages":[{"senderId":"me","text":"keluar"},{"sender":"them","text":"masuk"},{"senderId":"me","text":"pilihan eksplisit","isMe":false}]}}]}`)
	panels, err := CompileClassic(proposal, CompileOptions{})
	if err != nil {
		t.Fatal(err)
	}
	var doc map[string]any
	_ = json.Unmarshal(panels[0].DocJSON, &doc)
	messages := array(doc["messages"])
	if object(messages[0])["isMe"] != true || object(messages[1])["isMe"] != false || object(messages[2])["isMe"] != false {
		t.Fatalf("wrong bubble perspective: %s", panels[0].DocJSON)
	}
	for _, bad := range []string{`{"panels":[{"skin":"imessage_glass","doc":{"messages":[{"sender":"unknown-cast","text":"x"}]}}]}`, `{"panels":[{"skin":"imessage_glass","doc":{"messages":[{"senderId":"me","text":"x","isMe":"true"}]}}]}`} {
		if _, err := CompileClassic(json.RawMessage(bad), CompileOptions{}); err == nil {
			t.Fatal("malformed perspective or unknown cast accepted")
		}
	}
}

func TestCompileModernInsertsOnOneEdgeAndPreservesExtensions(t *testing.T) {
	current := json.RawMessage(`{"format_version":2,"extension":{"keep":true},"phone":{"extension":{"keep":true},"characters":{"list":[]}},"script":{"extension":"keep","flow":{"start":"a","extension":"keep","scenes":[{"id":"a","type":"narasi","text":"sebelum","next":"b","custom":"keep"},{"id":"b","type":"ending","text":"penutup"}]}}}`)
	candidate := json.RawMessage(`{"scenes":[{"id":"x","type":"narasi","text":"baru","next":"y"},{"id":"y","type":"narasi","text":"baru lagi"}]}`)
	result, err := CompileModern(current, candidate, CompileOptions{InsertMode: "append", AnchorSceneID: "a", IDPrefix: "job1"})
	if err != nil {
		t.Fatal(err)
	}
	var doc map[string]any
	_ = json.Unmarshal(result.Document, &doc)
	flow := object(object(doc["script"])["flow"])
	scenes := array(flow["scenes"])
	if len(scenes) != 4 || text(object(scenes[0])["next"]) != "ai_job1_x" || text(object(scenes[3])["next"]) != "b" || object(scenes[0])["custom"] != "keep" || doc["extension"] == nil || object(doc["script"])["extension"] != "keep" {
		t.Fatalf("lost structure %s", result.Document)
	}
	if strings.Contains(string(current), "ai_job1") {
		t.Fatal("mutated original")
	}
}

func TestCompileModernChoiceRequiresExplicitBranch(t *testing.T) {
	current := json.RawMessage(`{"phone":{},"script":{"flow":{"start":"a","scenes":[{"id":"a","type":"choice","choices":[{"text":"ya","to":"b"},{"text":"tidak","to":"c"}]},{"id":"b","type":"ending","text":"B"},{"id":"c","type":"ending","text":"C"}]}}}`)
	candidate := json.RawMessage(`{"scenes":[{"id":"x","type":"narasi","text":"sisipan"}]}`)
	if _, err := CompileModern(current, candidate, CompileOptions{InsertMode: "append", AnchorSceneID: "a", IDPrefix: "j"}); err == nil {
		t.Fatal("ambiguous choice auto selected")
	}
	index := 1
	result, err := CompileModern(current, candidate, CompileOptions{InsertMode: "append", AnchorSceneID: "a", AnchorChoiceIndex: &index, IDPrefix: "j"})
	if err != nil {
		t.Fatal(err)
	}
	var doc map[string]any
	_ = json.Unmarshal(result.Document, &doc)
	scenes := array(object(object(doc["script"])["flow"])["scenes"])
	choices := array(object(scenes[0])["choices"])
	if object(choices[0])["to"] != "b" || object(choices[1])["to"] != "ai_j_x" || object(scenes[3])["next"] != "c" {
		t.Fatalf("wrong branch %s", result.Document)
	}
}
func TestCompileModernProtectsNonemptyDraftAndRejectsOrphans(t *testing.T) {
	current := json.RawMessage(`{"phone":{"extra":"keep"},"script":{"flow":{"start":"a","scenes":[{"id":"a","type":"narasi","text":"jangan hapus"}]}}}`)
	candidate := json.RawMessage(`{"scenes":[{"id":"x","type":"ending","text":"selesai"},{"id":"y","type":"narasi","text":"orphan"}]}`)
	if _, err := CompileModern(current, candidate, CompileOptions{InsertMode: "replace_empty", IDPrefix: "j"}); err == nil {
		t.Fatal("nonempty replaced")
	}
	empty := json.RawMessage(`{"phone":{"extra":"keep"},"script":{"flow":{"scenes":[]}}}`)
	if _, err := CompileModern(empty, candidate, CompileOptions{InsertMode: "replace_empty", IDPrefix: "j"}); err == nil {
		t.Fatal("unreachable generated scene accepted")
	}
	good := json.RawMessage(`{"scenes":[{"id":"x","type":"narasi","text":"mulai"},{"id":"y","type":"ending","text":"selesai"}]}`)
	result, err := CompileModern(empty, good, CompileOptions{InsertMode: "replace_empty", IDPrefix: "j"})
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(result.Document), `"extra":"keep"`) {
		t.Fatal("phone configuration lost")
	}
}

func TestCompileModernCanonicalThemAndTrappedBranch(t *testing.T) {
	current := json.RawMessage(`{"phone":{},"script":{"flow":{"scenes":[]}}}`)
	chat := json.RawMessage(`{"scenes":[{"id":"a","type":"chat","messages":[{"sender":"them","text":"halo"}]}]}`)
	if _, err := CompileModern(current, chat, CompileOptions{InsertMode: "replace_empty", IDPrefix: "j"}); err != nil {
		t.Fatal("canonical sender rejected", err)
	}
	trapped := json.RawMessage(`{"scenes":[{"id":"a","type":"choice","choices":[{"text":"akhir","to":"b"},{"text":"terjebak","to":"c"}]},{"id":"b","type":"ending","text":"selesai"},{"id":"c","type":"narasi","text":"berputar","next":"c"}]}`)
	if _, err := CompileModern(current, trapped, CompileOptions{InsertMode: "replace_empty", IDPrefix: "j"}); err == nil {
		t.Fatal("trapped generated branch accepted")
	}
}

func TestCompileModernRejectsEmptyDialogueAndUnknownReferences(t *testing.T) {
	current := json.RawMessage(`{"phone":{"apps":{"notes":[{"id":"known","text":"isi"}]}},"script":{"flow":{"scenes":[]}}}`)
	for _, raw := range []string{`{"scenes":[{"id":"a","type":"chat","messages":[{"sender":"me","text":" "}]}]}`, `{"scenes":[{"id":"a","type":"chat","app":"imaginary-app","messages":[{"sender":"me","text":"halo"}]}]}`, `{"scenes":[{"id":"a","type":"note_unlock","note_id":"not-real","text":"buka catatan"}]}`} {
		if _, err := CompileModern(current, json.RawMessage(raw), CompileOptions{InsertMode: "replace_empty", IDPrefix: "j"}); err == nil {
			t.Fatal("empty or dangling result accepted", raw)
		}
	}
	valid := json.RawMessage(`{"scenes":[{"id":"a","type":"note_unlock","note_id":"known","text":"buka catatan"}]}`)
	if _, err := CompileModern(current, valid, CompileOptions{InsertMode: "replace_empty", IDPrefix: "j"}); err != nil {
		t.Fatal("existing note rejected", err)
	}
}

func TestCompileClassicResolvesCastAliasesAndAllowsPanelMetadata(t *testing.T) {
	raw := json.RawMessage(`{"panels":[{"id":"beat_1","title":"Pembuka","skin":"imessage_glass","mode":"chat","doc":{"messages":[{"senderId":"Alya","text":"Halo Reza!"}]}}]}`)
	out, err := CompileClassic(raw, CompileOptions{
		AllowedCast:  map[string]bool{"char_101": true},
		CastAliases:  map[string]string{"alya": "char_101", "@alya": "char_101"},
		DefaultRatio: "4:5",
	})
	if err != nil || len(out) != 1 || len(out[0].CastRefs) != 1 || out[0].CastRefs[0] != "char_101" {
		t.Fatalf("expected cast alias Alya to resolve to char_101, got out=%#v err=%v", out, err)
	}
}

func TestCompileModernSupportsCallArrayTranscriptAndConvertsIntermediateEndingBeforeSuffix(t *testing.T) {
	current := json.RawMessage(`{"format_version":2,"phone":{"characters":{"owner":{"id":"raka","name":"Raka"},"companion":{"id":"dira","name":"Dira"}}},"script":{"flow":{"start":"s1","scenes":[{"id":"s1","type":"narasi","text":"Pembuka","next":"s_end"},{"id":"s_end","type":"ending","text":"Penutup lama"}]}}}`)
	proposal := json.RawMessage(`{"scenes":[{"id":"c1","type":"call","caller":"Dira","transcript":[{"sender":"Dira","text":"Raka, kamu di mana?"}]},{"id":"c2","type":"ending","text":"Raka segera berlari menuju stasiun."}]}`)
	res, err := CompileModern(current, proposal, CompileOptions{InsertMode: "append", AnchorSceneID: "s1", IDPrefix: "job2"})
	if err != nil {
		t.Fatalf("expected call array transcript and trailing ending before suffix to compile cleanly, got: %v", err)
	}
	if !strings.Contains(string(res.Document), `"next":"s_end"`) {
		t.Fatalf("expected converted ending to link to existing suffix s_end: %s", res.Document)
	}
}

func TestCompileModernQ12DegradesUnavailablePhotoAndNoteUnlockAndMapsReadableTypes(t *testing.T) {
	current := json.RawMessage(`{"format_version":2,"phone":{"characters":{"owner":{"id":"rani","name":"Rani"},"companion":{"id":"dimas","name":"Dimas"}}},"script":{"flow":{"start":"s1","scenes":[{"id":"s1","type":"chat","messages":[{"sender":"dimas","text":"Halo"}],"next":"s_end"},{"id":"s_end","type":"blackout","text":"Gelap"}]}}}`)
	proposal := json.RawMessage(`{"scenes":[
		{"id":"b1","type":"Write a note","title":"Catatan Rani","note_text":"Jangan lupa kunci pintu."},
		{"id":"b2","type":"Unlock note","title":"Buka catatan","passcode":"pesanpertama","text":"Isi catatan rahasia."},
		{"id":"b3","type":"Send photo","title":"Foto stasiun","caption":"Rani memotret papan jadwal stasiun."},
		{"id":"b4","type":"Narration","text":"Langkahnya terhenti di peron."}
	]}`)
	res, err := CompileModern(current, proposal, CompileOptions{InsertMode: "append", AnchorSceneID: "s1", IDPrefix: "q12"})
	if err != nil {
		t.Fatalf("expected readable blueprint types without assets/notes to compile gracefully, got: %v", err)
	}
	if !strings.Contains(string(res.Document), `"type":"write_note"`) || !strings.Contains(string(res.Document), `"Rani memotret papan jadwal stasiun."`) {
		t.Fatalf("expected degraded scenes to preserve authored content: %s", res.Document)
	}
}

func TestCompileModernQ13HandlesAliasesChoicesSceneNoteIDAndExtraMetadata(t *testing.T) {
	current := json.RawMessage(`{"format_version":2,"phone":{"characters":{"owner":{"id":"rani","name":"Rani"},"companion":{"id":"dimas","name":"Dimas"}}},"script":{"flow":{"start":"s1","scenes":[{"id":"s1","type":"note_unlock","note_id":"catatan-pertama","passcode":"1234","text":"Catatan awal","next":"s_end"},{"id":"s_end","type":"blackout","text":"Layar padam"}]}}}`)
	proposal := json.RawMessage(`{"scenes":[
		{"id":"b1","scene_type":"chat","beat_id":"beat_1","mood":"tense","lines":[{"speaker":"Dimas (companion)","content":"Kamu sudah baca catatan itu?"}]},
		{"id":"b2","type":"choice","text":"Pilih langkahmu","choices":[{"label":"Tanya langsung","next":"b3","responses":[{"speaker":"Rani (me)","text":"Siapa yang menulisnya?"}]},{"label":"Diam dulu","target":"s_end"}]},
		{"id":"b3","type":"note_unlock","note_id":"catatan-pertama","note_title":"Catatan kedua","unlocked_text":"Kunci ada di loker.","passcode":"1234"},
		{"id":"b4","type":"ending","text":"Langkah Rani makin cepat."}
	]}`)
	res, err := CompileModern(current, proposal, CompileOptions{InsertMode: "append", AnchorSceneID: "s1", IDPrefix: "q13"})
	if err != nil {
		t.Fatalf("expected Q13 real-world Modern proposal with aliases, scene note_id, choice to suffix, and extra metadata to compile: %v", err)
	}
	if !strings.Contains(string(res.Document), `"note_text":"Kunci ada di loker."`) {
		t.Fatalf("expected unlocked_text alias to populate note_text: %s", res.Document)
	}
	if strings.Contains(string(res.Document), `"beat_id"`) || strings.Contains(string(res.Document), `"mood"`) {
		t.Fatalf("expected auxiliary non-schema metadata keys to be stripped cleanly: %s", res.Document)
	}
	if !strings.Contains(string(res.Document), `"to":"s_end"`) {
		t.Fatalf("expected choice targeting suffix s_end to remain intact: %s", res.Document)
	}
}
