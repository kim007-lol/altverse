package services

import (
	"aureader/backend/errorhandler"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"testing"
	"unicode/utf8"
)

func TestAIUnconfiguredNeverFabricatesAJobOrReply(t *testing.T) {
	rev := int64(1)
	svc := NewAIStudioService(nil, nil, nil, nil, nil)
	_, err := svc.Start(context.Background(), 7, 12, "chat", AIStartInput{RequestID: "r1", ExpectedSessionRevision: &rev, ExpectedMemoryRevision: &rev, ExpectedCanvasFingerprint: strings.Repeat("a", 64), Message: "Ide"})
	var app *errorhandler.AppError
	if !errors.As(err, &app) || app.Code != 503 || app.ErrorCode != "provider_unconfigured" {
		t.Fatalf("unconfigured provider response: %v", err)
	}
}

func TestAIRequestRecoveryRejectsMalformedIdentityBeforeAccessingStorage(t *testing.T) {
	for _, id := range []string{"", "../other", "user?request", strings.Repeat("a", 129)} {
		_, err := NewAIStudioService(nil, nil, nil, nil, nil).JobByRequest(context.Background(), 7, 12, id)
		var app *errorhandler.AppError
		if !errors.As(err, &app) || app.Code != 422 {
			t.Fatalf("invalid request id %q: %v", id, err)
		}
	}
}

func TestAIModelOutputBoundsAuxiliaryListsBeforeReturningToClients(t *testing.T) {
	var values []string
	values = append(values, "  ", "   Nama   ", "Nama")
	for i := 0; i < 10000; i++ {
		values = append(values, fmt.Sprintf("%d %s", i, strings.Repeat("字", 600)))
	}
	raw, err := json.Marshal(map[string]any{"quick_chips": values, "clarifying_questions": values, "detected_characters": values, "reply_text": "Cerita tetap utuh"})
	if err != nil {
		t.Fatal(err)
	}
	var parsed aiModelOutput
	if err := json.Unmarshal(raw, &parsed); err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct {
		name         string
		got          []string
		count, chars int
	}{{"chips", parsed.QuickChips, 5, 120}, {"questions", parsed.ClarifyingQuestions, 1, 500}, {"characters", parsed.DetectedCharacters, 40, 160}} {
		if len(tc.got) != tc.count {
			t.Fatalf("%s count = %d; want %d", tc.name, len(tc.got), tc.count)
		}
		if tc.got[0] != "Nama" {
			t.Fatalf("%s contains blank or duplicate suggestions: %q", tc.name, tc.got[0])
		}
		for _, item := range tc.got {
			if !utf8.ValidString(item) || utf8.RuneCountInString(item) > tc.chars {
				t.Fatalf("%s has invalid or oversized item", tc.name)
			}
		}
	}
	if parsed.ReplyText != "Cerita tetap utuh" {
		t.Fatal("normalizing suggestions changed the reply")
	}
}

func TestAIContextBudgetRejectsRatherThanTruncatingPinnedFacts(t *testing.T) {
	_, err := aiContextPacket(map[string]any{"story_bible": map[string]string{"pinned_notes": strings.Repeat("fakta", 7000)}})
	if err == nil {
		t.Fatal("oversized required context silently accepted")
	}
}

func TestAIChatIgnoresUnsolicitedBlueprintAndPreservesApprovedPlan(t *testing.T) {
	previous := &AIBlueprint{Title: "Rencana author", Approved: true, Revision: 7, Beats: []AIBeat{{ID: "author-beat", Title: "Bagian author"}}}
	for _, raw := range []string{
		`{"title":`,
		`{"title":"Rencana yang tidak diminta","approved":false,"beats":[{"id":"unwanted","title":"Bagian baru"}]}`,
	} {
		proposal, err := aiBlueprintForAction("chat", raw, previous)
		if err != nil || proposal != nil {
			t.Fatalf("ordinary chat processed unsolicited blueprint: %v", err)
		}
		if previous.Title != "Rencana author" || !previous.Approved || previous.Revision != 7 || len(previous.Beats) != 1 || previous.Beats[0].ID != "author-beat" {
			t.Fatal("ignoring a chat blueprint changed the author's approved plan")
		}
	}
}

func TestAIExplicitBlueprintStillRejectsMalformedOrInvalidPlan(t *testing.T) {
	for _, tc := range []struct{ raw, message string }{
		{`{"title":`, "Blueprint AI belum dapat dibaca."},
		{`{"beats":[{"id":"duplicate","title":"Satu"},{"id":"duplicate","title":"Dua"}]}`, "Blueprint AI belum sesuai batas studio."},
	} {
		proposal, err := aiBlueprintForAction("blueprint", tc.raw, nil)
		var app *errorhandler.AppError
		if proposal != nil || !errors.As(err, &app) || app.ErrorCode != "invalid_output" || app.Message != tc.message {
			t.Fatalf("explicit blueprint validation changed: %v", err)
		}
	}
}

func TestAIExplicitBlueprintRemainsUnapprovedAndAdvancesRevision(t *testing.T) {
	for _, previous := range []*AIBlueprint{nil, {Revision: 4, Approved: true}} {
		proposal, err := aiBlueprintForAction("blueprint", `{"title":"Rencana baru","summary":"Laras menemui Nara untuk memeriksa pesan yang baru ditemukan.","approved":true,"beats":[{"id":"beat-1","title":"Pertemuan","description":"Laras mengajak Nara memeriksa pesan lama di perpustakaan."}]}`, previous)
		if err != nil || proposal == nil || proposal.Approved || proposal.Title != "Rencana baru" || len(proposal.Beats) != 1 {
			t.Fatalf("explicit blueprint did not preserve review semantics: %v", err)
		}
		wantRevision := int64(1)
		if previous != nil {
			wantRevision = previous.Revision + 1
		}
		if proposal.Revision != wantRevision {
			t.Fatalf("blueprint revision = %d, want %d", proposal.Revision, wantRevision)
		}
	}
}
