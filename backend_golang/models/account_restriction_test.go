package models

import (
	"testing"
	"time"
)

func TestAccountRestrictionSeparatesExpiryAndErasure(t *testing.T) {
	now := time.Now().UTC()
	past, future := now.Add(-time.Minute), now.Add(time.Minute)
	for _, tc := range []struct {
		name    string
		user    User
		blocked bool
	}{
		{"active", User{}, false}, {"temporary", User{BannedUntil: &future}, true},
		{"expired", User{BannedUntil: &past}, false}, {"at expiry", User{BannedUntil: &now}, false},
		{"permanent", User{DeletedAt: &past}, true}, {"erased", User{AccountErasedAt: &past}, true},
		{"erased with expired ban", User{AccountErasedAt: &past, BannedUntil: &past}, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got := tc.user.IsRestricted(now); got != tc.blocked {
				t.Fatalf("restricted=%v want=%v", got, tc.blocked)
			}
		})
	}
}
