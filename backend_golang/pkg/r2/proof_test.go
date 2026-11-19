package r2

import "testing"

func TestTrustedProofKeyOnlyAcceptsLocalProofNamespace(t *testing.T) {
	c := &Client{publicURL: "https://cdn.example.test"}
	for _, raw := range []string{"proofs/u7/o17/receipt.png", "r2://proofs/u7/o17/receipt.png", "https://cdn.example.test/proofs/u7/o17/receipt.png"} {
		if got := c.TrustedProofKey(raw); got != "proofs/u7/o17/receipt.png" {
			t.Errorf("%q -> %q", raw, got)
		}
	}
	for _, raw := range []string{"https://other.example.test/proofs/u7/o17/receipt.png", "proofs/../image.png", "proofs/%2e%2e/image.png", "proofs/x.png?download=1", "avatars/x.png", "proofs/", "proofs/a\\b.png"} {
		if got := c.TrustedProofKey(raw); got != "" {
			t.Errorf("unsafe %q -> %q", raw, got)
		}
	}
}
