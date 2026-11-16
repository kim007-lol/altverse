package media

import (
	"strings"
	"testing"
)

func TestIsSafeMediaKey(t *testing.T) {
	valid := []string{
		"episodes/1/page-01.webp",
		"avatars/u42.png",
		"banners/b1.jpg",
		"covers/s9.webp",
		"classic/panel-1.webp",
		"music/bgm.mp3",
		"assets/bg.png",
		"wallpapers/bg-midnight.webp",
	}
	for _, k := range valid {
		if !IsSafeMediaKey(k) {
			t.Errorf("IsSafeMediaKey(%q) = false, want true", k)
		}
	}

	invalid := []string{
		"",
		"/episodes/1/page.png",
		"proofs/topup-99.jpg",
		"private/export.csv",
		"au-modern/episodes/secret.json",
		"episodes/../proofs/secret.png",
		"../etc/passwd",
		"episodes/a\\b.png",
		"episodes/a?x=1",
		"episodes/a#frag",
		"episodes/a\nb.png",
		"episodes/" + strings.Repeat("x", 520) + ".png",
	}
	for _, k := range invalid {
		if IsSafeMediaKey(k) {
			t.Errorf("IsSafeMediaKey(%q) = true, want false", k)
		}
	}
}

func TestValidateSafeMediaRef(t *testing.T) {
	valid := []string{
		"",
		"   ",
		"episodes/1/page-01.webp",
		"classic/s-10.webp",
		"/images/covers/c.jpg",
		"/api/images/episodes/1/page-01.webp",
		"/api/v1/images/episodes/1/page-01.webp?v=2",
		"r2://episodes/1/page.webp",
		"https://cdn.example.com/img/cover.png",
		"http://localhost:8080/api/v1/images/avatars/1.png",
	}
	for _, ref := range valid {
		if err := ValidateSafeMediaRef(ref); err != nil {
			t.Errorf("ValidateSafeMediaRef(%q) failed unexpectedly: %v", ref, err)
		}
	}

	invalid := []string{
		"javascript:alert(1)",
		"JAVASCRIPT:alert(1)",
		"vbscript:msgbox(1)",
		"data:text/html,<script>alert(1)</script>",
		"data:image/svg+xml,<svg onload=alert(1)>",
		"file:///etc/passwd",
		"//evil.com/payload.png",
		"proofs/receipt-1.jpg",
		"/images/proofs/receipt-1.jpg",
		"/api/images/proofs/receipt-1.jpg",
		"/api/images/../proofs/receipt.png",
		"/api/v1/images/../../proofs/receipt.png",
		"r2://proofs/receipt.jpg",
		`https://cdn.example.com/a.png)" onclick="alert(1)`,
		"https://cdn.example.com/a.png\r\nSet-Cookie: a=1",
		"https://cdn.example.com/" + strings.Repeat("a", 2050),
	}
	for _, ref := range invalid {
		if err := ValidateSafeMediaRef(ref); err == nil {
			t.Errorf("ValidateSafeMediaRef(%q) accepted dangerous/invalid ref, want error", ref)
		}
	}
}

