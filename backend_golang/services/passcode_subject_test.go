package services

import (
	"testing"
	"time"
)

func TestPINLockoutIsScopedToSeriesAndSubject(t *testing.T) {
	ResetSeriesPasscodeLockoutForTest()
	t.Cleanup(ResetSeriesPasscodeLockoutForTest)
	now := time.Now()
	a := seriesPinScope{3, "ip:a"}
	b := seriesPinScope{3, "ip:b"}
	for i := 0; i < seriesPinMaxFailedAttempts; i++ {
		recordSeriesPinAttempt(a, false, now)
	}
	if !checkSeriesPinLocked(a, now) || checkSeriesPinLocked(b, now) {
		t.Fatal("one reader's incorrect PIN locked another reader")
	}
	if checkSeriesPinLocked(a, now.Add(seriesPinLockoutDuration)) {
		t.Fatal("expired lockout remained active")
	}
}
