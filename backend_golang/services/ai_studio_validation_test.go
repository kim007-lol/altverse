package services

import (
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
