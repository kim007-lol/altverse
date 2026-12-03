package middleware

import (
	"testing"
	"time"

	"github.com/ulule/limiter/v3"
)

func TestOutageLimiterCountsPerSubjectAndExpires(t *testing.T) {
	f := newLocalRateFallback()
	now := time.Unix(100, 0)
	rate := limiter.Rate{Period: time.Minute, Limit: 2}
	if !f.allow("a", rate, now) || !f.allow("a", rate, now) || f.allow("a", rate, now) {
		t.Fatal("outage request limit was not enforced")
	}
	if !f.allow("b", rate, now) || !f.allow("a", rate, now.Add(time.Minute)) {
		t.Fatal("an unrelated subject or new window was blocked")
	}
	for i := 0; i < 8192; i++ {
		f.windows[time.Unix(int64(i), 0).String()] = localRateWindow{until: now.Add(time.Minute)}
	}
	if f.allow("new-subject", rate, now) {
		t.Fatal("outage limiter exceeded bounded capacity")
	}
}
