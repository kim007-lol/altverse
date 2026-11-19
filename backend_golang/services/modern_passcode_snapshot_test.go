package services

import (
	"errors"
	"strings"
	"testing"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/modernau"
)

type publishedSnapshotVerifier interface {
	VerifyPublishedModernPasscode(*models.Episode, string) (modernau.Document, bool, error)
}

func TestPublishedModernPasscodeVerifiesReturnedSnapshotWithoutRefetch(t *testing.T) {
	svc, repo, _ := studioFixture()
	verifier, ok := any(svc).(publishedSnapshotVerifier)
	if !ok {
		t.Fatal("service must verify and return the exact published snapshot together")
	}
	old := studioNewDoc
	newer := strings.ReplaceAll(studioNewDoc, "9876", "4567")
	newer = strings.ReplaceAll(newer, "Hello", "New snapshot")
	snapshot := &models.Episode{ID: 12, SeriesID: 5, ModernPublished: &old, ModernPublishedRevision: 3}
	repo.eps[12].ModernPublished = &newer
	repo.eps[12].ModernPublishedRevision = 4
	doc, valid, err := verifier.VerifyPublishedModernPasscode(snapshot, "9876")
	if err != nil || !valid {
		t.Fatalf("old snapshot's PIN should unlock exactly the old snapshot: valid=%v err=%v", valid, err)
	}
	if strings.Contains(string(doc["script"]), "New snapshot") || modernau.Passcode(string(doc["phone"])) != "9876" {
		t.Fatalf("verification used a re-fetched document: %+v", doc)
	}
	doc, valid, err = verifier.VerifyPublishedModernPasscode(snapshot, "4567")
	if err != nil || valid || doc != nil {
		t.Fatalf("newer snapshot's PIN must not unlock the old snapshot: doc=%+v valid=%v err=%v", doc, valid, err)
	}
}

func TestPublishedModernPasscodePreservesRateLimitAndRejectsMalformedDocument(t *testing.T) {
	ResetSeriesPasscodeLockoutForTest()
	t.Cleanup(ResetSeriesPasscodeLockoutForTest)
	svc, _, _ := studioFixture()
	verifier, ok := any(svc).(publishedSnapshotVerifier)
	if !ok {
		t.Fatal("service must verify and return the exact published snapshot together")
	}
	raw := studioNewDoc
	snapshot := &models.Episode{ID: 12, SeriesID: 55, ModernPublished: &raw, ModernPublishedRevision: 3}
	for i := 0; i < seriesPinMaxFailedAttempts; i++ {
		doc, valid, err := verifier.VerifyPublishedModernPasscode(snapshot, "0000")
		if err != nil || valid || doc != nil {
			t.Fatalf("failed attempt %d returned content or unexpected error: %v %v %v", i+1, doc, valid, err)
		}
	}
	doc, valid, err := verifier.VerifyPublishedModernPasscode(snapshot, "9876")
	var appErr *errorhandler.AppError
	if valid || doc != nil || !errors.As(err, &appErr) || appErr.Code != 429 {
		t.Fatalf("correct PIN bypassed lockout: doc=%v valid=%v err=%v", doc, valid, err)
	}

	bad := `{"phone":null,"script":{}}`
	snapshot.SeriesID = 56
	snapshot.ModernPublished = &bad
	doc, valid, err = verifier.VerifyPublishedModernPasscode(snapshot, "9876")
	if err == nil || valid || doc != nil {
		t.Fatalf("malformed snapshot returned content: doc=%v valid=%v err=%v", doc, valid, err)
	}
}
