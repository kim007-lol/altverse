package models

import (
	"testing"
	"time"
)

func TestIsAuthorPro(t *testing.T) {
	future := time.Now().Add(time.Hour)
	past := time.Now().Add(-time.Hour)

	cases := []struct {
		name  string
		until *time.Time
		want  bool
	}{
		{"never subscribed", nil, false},
		{"expired", &past, false},
		{"active", &future, true},
	}
	for _, c := range cases {
		if got := (User{AuthorProUntil: c.until}).IsAuthorPro(); got != c.want {
			t.Errorf("%s: IsAuthorPro() = %v, want %v", c.name, got, c.want)
		}
	}
}

