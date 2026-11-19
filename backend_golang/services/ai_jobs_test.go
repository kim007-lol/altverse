package services

import (
	"aureader/backend/errorhandler"
	"context"
	"errors"
	"strings"
	"testing"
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

func TestAIContextBudgetRejectsRatherThanTruncatingPinnedFacts(t *testing.T) {
	_, err := aiContextPacket(map[string]any{"story_bible": map[string]string{"pinned_notes": strings.Repeat("fakta", 7000)}})
	if err == nil {
		t.Fatal("oversized required context silently accepted")
	}
}
