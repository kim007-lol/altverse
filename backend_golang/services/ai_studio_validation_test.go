package services

import (
	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/repositories"
	"encoding/json"
	"errors"
	"strings"
	"testing"
)

func TestAIRequestRequiresExplicitSnapshotAndBoundedIdentity(t *testing.T) {
	rev := int64(1)
	good := AIStartInput{RequestID: "req-1", ExpectedSessionRevision: &rev, ExpectedMemoryRevision: &rev, ExpectedCanvasFingerprint: strings.Repeat("a", 64), Message: "lanjut"}
	if err := validateAIStart(good, "chat", 1500); err != nil {
		t.Fatal(err)
	}
	for _, change := range []func(*AIStartInput){func(i *AIStartInput) { i.ExpectedMemoryRevision = nil }, func(i *AIStartInput) { i.RequestID = "../invalid" }, func(i *AIStartInput) { i.Message = strings.Repeat("a", 1501) }, func(i *AIStartInput) { i.AttachmentIDs = make([]string, 6) }} {
		input := good
		change(&input)
		if validateAIStart(input, "chat", 1500) == nil {
			t.Fatal("invalid request accepted")
		}
	}
}
func TestAIBlueprintApprovalRequiresNonemptyUniqueBeats(t *testing.T) {
	b := AIBlueprint{Approved: true, Beats: []AIBeat{{ID: "a", Title: "Pembuka", Description: "Laras menjawab", Type: "chat"}}}
	if validateAIBlueprint(&b) != nil {
		t.Fatal("valid blueprint rejected")
	}
	b.Beats = append(b.Beats, b.Beats[0])
	if validateAIBlueprint(&b) == nil {
		t.Fatal("duplicate beat IDs accepted")
	}
	b.Beats = nil
	if validateAIBlueprint(&b) == nil {
		t.Fatal("empty blueprint approved")
	}
}

func TestAILegacyInlinePlacementAllowsOnlyEquivalentAppendMode(t *testing.T) {
	p := &AIProposal{InsertMode: "", AnchorSceneID: "scene-a"}
	matcher, ok := any(p).(interface {
		matchesPlacement(AIApplyInput, string) bool
	})
	if !ok {
		t.Fatal("legacy inline placement has no compatibility guard")
	}
	for _, tc := range []struct {
		mode, target string
		want         bool
	}{{"append", "target", true}, {"", "target", true}, {"replace_empty", "target", false}, {"append", "", false}} {
		if matcher.matchesPlacement(AIApplyInput{InsertMode: tc.mode, AnchorSceneID: "scene-a"}, tc.target) != tc.want {
			t.Fatalf("mode=%q target=%q", tc.mode, tc.target)
		}
	}
	if matcher.matchesPlacement(AIApplyInput{InsertMode: "append", AnchorSceneID: "other"}, "target") {
		t.Fatal("inline compatibility changed the anchor")
	}
	choice := 1
	if matcher.matchesPlacement(AIApplyInput{InsertMode: "append", AnchorSceneID: "scene-a", AnchorChoiceIndex: &choice}, "target") {
		t.Fatal("inline compatibility changed branch choice")
	}
}

func TestValidateAIModernAnchorRejectsMissingOrAmbiguousAnchorBeforeLLM(t *testing.T) {
	snap := &repositories.AICanvasSnapshot{Series: models.Series{AuType: "modern"}}
	nonEmpty := json.RawMessage(`{"phone":{},"script":{"flow":{"start":"s1","scenes":[{"id":"s1","type":"choice","choices":[{"text":"A","to":"end"},{"text":"B","to":"end"}]},{"id":"end","type":"ending","text":"Selesai"}]}}}`)
	empty := json.RawMessage(`{"phone":{},"script":{"flow":{"scenes":[]}}}`)

	if err := validateAIModernAnchor(snap, empty, AIStartInput{InsertMode: "append"}, "generate"); err != nil {
		t.Fatalf("empty modern episode should allow append without anchor: %v", err)
	}
	var app *errorhandler.AppError
	if err := validateAIModernAnchor(snap, nonEmpty, AIStartInput{InsertMode: "append"}, "generate"); !errors.As(err, &app) || app.Code != 422 || app.ErrorCode != "ambiguous_anchor" {
		t.Fatalf("missing anchor on non-empty modern episode should fail upfront 422, got %v", err)
	}
	if err := validateAIModernAnchor(snap, nonEmpty, AIStartInput{InsertMode: "append", AnchorSceneID: "s1"}, "generate"); !errors.As(err, &app) || app.ErrorCode != "ambiguous_anchor" {
		t.Fatalf("choice anchor without branch index should fail upfront 422, got %v", err)
	}
	branch := 1
	if err := validateAIModernAnchor(snap, nonEmpty, AIStartInput{InsertMode: "append", AnchorSceneID: "s1", AnchorChoiceIndex: &branch}, "generate"); err != nil {
		t.Fatalf("valid choice branch anchor rejected: %v", err)
	}
	if err := validateAIModernAnchor(snap, nonEmpty, AIStartInput{InsertMode: "append", AnchorSceneID: "end", AnchorChoiceIndex: &branch}, "generate"); !errors.As(err, &app) || app.ErrorCode != "ambiguous_anchor" {
		t.Fatalf("non-choice anchor with branch index should fail upfront 422, got %v", err)
	}
	if err := validateAIModernAnchor(snap, nonEmpty, AIStartInput{InsertMode: "append", AnchorSceneID: "end"}, "generate"); err != nil {
		t.Fatalf("valid ending anchor rejected: %v", err)
	}
	if code, msg := aiProviderFailure(aiauthor.ErrAmbiguousAnchor); code != "invalid_output" || msg != aiauthor.ErrAmbiguousAnchor.Error() {
		t.Fatalf("ambiguous anchor error masked: code=%s msg=%s", code, msg)
	}
}

func TestAIClassicEmptyCastPromptRestrictsSendersToMeOrThem(t *testing.T) {
	packet := map[string]any{}
	snap := &repositories.AICanvasSnapshot{Series: models.Series{AuType: "classic"}}
	if err := aiPromptDetails(packet, snap, nil, aiauthor.CompileOptions{}, AIStartInput{InsertMode: "replace_empty"}, "generate"); err != nil {
		t.Fatal(err)
	}
	task, _ := packet["task"].(string)
	if !strings.Contains(task, "live_characters kosong") || !strings.Contains(task, `"me"`) || !strings.Contains(task, `"them"`) {
		t.Fatalf("classic empty-cast prompt missing me/them restriction: %q", task)
	}
}

func TestValidateAIModernAnchorRejectsOrphanEndingAfterBlackoutAndFiltersTypes(t *testing.T) {
	snap := &repositories.AICanvasSnapshot{Series: models.Series{AuType: "modern"}}
	withOrphan := json.RawMessage(`{"phone":{},"script":{"flow":{"start":"s1","scenes":[{"id":"s1","type":"narasi","text":"Mulai","next":"blk"},{"id":"blk","type":"blackout","text":"Padam"},{"id":"orphan_end","type":"ending","text":"Tamat"}]}}}`)
	var app *errorhandler.AppError
	if err := validateAIModernAnchor(snap, withOrphan, AIStartInput{InsertMode: "append", AnchorSceneID: "orphan_end"}, "generate"); !errors.As(err, &app) || app.ErrorCode != "ambiguous_anchor" {
		t.Fatalf("orphan ending after blackout should fail upfront 422, got %v", err)
	}

	packet := map[string]any{}
	if err := aiPromptDetails(packet, snap, withOrphan, aiauthor.CompileOptions{}, AIStartInput{InsertMode: "append", AnchorSceneID: "s1"}, "generate"); err != nil {
		t.Fatal(err)
	}
	types, _ := packet["valid_scene_types"].([]string)
	for _, forbidden := range []string{"photo", "image", "send_photo", "note_unlock", "ending", "blackout"} {
		for _, got := range types {
			if got == forbidden {
				t.Fatalf("unexpected scene type %q when media/notes empty or appending: %v", forbidden, types)
			}
		}
	}
}
