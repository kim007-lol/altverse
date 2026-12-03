package services

import "testing"

func TestNormalizeAndValidateSourceURL_QC11(t *testing.T) {
	strPtr := func(s string) *string { return &s }

	validCases := []struct {
		in   string
		want string
	}{
		{"https://www.wattpad.com/story/12345", "https://www.wattpad.com/story/12345"},
		{"wattpad.com/story/12345", "https://wattpad.com/story/12345"},
		{"https://x.com/author/status/1", "https://x.com/author/status/1"},
	}
	for _, tc := range validCases {
		got, err := normalizeAndValidateSourceURL(strPtr(tc.in))
		if err != nil {
			t.Fatalf("expected %q to be valid, got err: %v", tc.in, err)
		}
		if got == nil || *got != tc.want {
			t.Fatalf("expected %q -> %q, got %v", tc.in, tc.want, got)
		}
	}

	if got, err := normalizeAndValidateSourceURL(strPtr("   ")); err != nil || got != nil {
		t.Fatalf("expected blank source_url to normalize to nil, got %v, %v", got, err)
	}

	invalidCases := []string{
		"http://example.com",
		"http://www.wattpad.com/story/123",
		"https://admin.altverse.web.id/x",
		"https://altverse.web.id/series/1",
		"https://api.altverse.web.id/api/v1/health",
		"https://localhost/test",
		"https://127.0.0.1/test",
		"https://10.0.0.1/internal",
		"https://192.168.1.1/router",
		"javascript:alert(1)",
		"data:text/html,hi",
		"ftp://example.com/file",
		"https://user:pass@example.com/story",
		"https://intranet/path",
	}
	for _, bad := range invalidCases {
		if _, err := normalizeAndValidateSourceURL(strPtr(bad)); err == nil {
			t.Fatalf("expected %q to be rejected, but got nil error", bad)
		}
	}
}
