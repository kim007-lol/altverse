package r2

import (
	"path"
	"strings"
)

// TrustedProofKey accepts only the local private proof namespace, not arbitrary
// remote URLs with a similar path. New proof pointers are attached by the
// authenticated upload endpoint, never by client-supplied URL fields.
func (c *Client) TrustedProofKey(raw string) string {
	if c == nil {
		return ""
	}
	key := strings.TrimSpace(raw)
	if strings.HasPrefix(key, "r2://") {
		key = strings.TrimPrefix(key, "r2://")
	} else if c.publicURL != "" && strings.HasPrefix(key, c.publicURL+"/") {
		key = strings.TrimPrefix(key, c.publicURL+"/")
	}
	if !strings.HasPrefix(key, "proofs/") || len(key) <= len("proofs/") || path.Clean(key) != key || strings.ContainsAny(key, "\\%?#") || strings.Contains(key, "..") {
		return ""
	}
	return key
}
