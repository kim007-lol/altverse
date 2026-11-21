package models

import (
	"testing"
	"time"
)

func TestManualQRISDeadlineNeverResetsOnResume(t *testing.T) {
	created := time.Date(2026, 11, 21, 8, 0, 0, 0, time.UTC)
	expected := created.Add(24 * time.Hour)
	if got := ManualQRISExpiresAt(created); !got.Equal(expected) {
		t.Fatalf("deadline=%v", got)
	}
	if got := ManualQRISExpiresAt(created); !got.Equal(expected) {
		t.Fatal("deadline shifted on reopen")
	}
	if !ManualQRISExpiresAt(time.Time{}).IsZero() {
		t.Fatal("missing creation time fabricated a fresh deadline")
	}
}
