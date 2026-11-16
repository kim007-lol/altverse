package dto

import "testing"

func TestNormalizeAgeRating(t *testing.T) {
	cases := []struct {
		in   string
		want string
		ok   bool
	}{
		{"all", "all", true},
		{"Semuanya (0+)", "all", true},
		{"13+", "13+", true},
		{"Remaja (13+)", "13+", true},
		{"17+", "17+", true},
		{"Dewasa (17+)", "17+", true},
		{"18+", "18+", true},
		{"mature", "18+", true},
		{"invalid-rating", "", false},
	}
	for _, tc := range cases {
		got, ok := NormalizeAgeRating(tc.in)
		if got != tc.want || ok != tc.ok {
			t.Errorf("NormalizeAgeRating(%q) = (%q, %v), want (%q, %v)", tc.in, got, ok, tc.want, tc.ok)
		}
	}
}
