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

func TestManualQRISDeadlinePreservesCreationPrecision(t *testing.T) {
	for _, nanos := range []int{123456000, 123456499, 123456789, 999999999} {
		created := time.Date(2026, 11, 21, 8, 0, 0, nanos, time.UTC)
		deadline := ManualQRISExpiresAt(created)
		if deadline.Sub(created) != ManualQRISPaymentWindow || deadline.Nanosecond() != nanos {
			t.Fatalf("deadline must remain creation plus exactly 24 hours: created=%v deadline=%v", created, deadline)
		}
	}
}
