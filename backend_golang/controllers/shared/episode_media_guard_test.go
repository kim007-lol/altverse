package shared

import (
	"context"
	"net/http"
	"strings"
	"testing"
)

func TestGuardedImageChecksAccessBeforeConditionalAndCachedResponses(t *testing.T) {
	key := "episodes/qc/page.png"
	ctrl, bucket := newProxyTBucket(t, map[string][]byte{key: []byte("\x89PNG\r\n\x1a\n" + strings.Repeat("x", 50))},
		map[string]string{key: "image/png"})
	allowed := true
	ctrl.episodeMediaGuard = func(_ context.Context, got string, _ uint64, _ bool) (bool, error) {
		if got != key {
			t.Fatalf("unexpected media key %q", got)
		}
		return allowed, nil
	}
	first := doGet(ctrl, "/images/"+key, nil)
	if first.Code != http.StatusOK || first.Header().Get("Cache-Control") != "private, no-store" {
		t.Fatalf("allowed image = %d, cache = %s", first.Code, first.Header().Get("Cache-Control"))
	}
	allowed = false
	gets := bucket.gets
	for _, headers := range []map[string]string{nil, {"If-None-Match": first.Header().Get("ETag")}} {
		denied := doGet(ctrl, "/images/"+key, headers)
		if denied.Code != http.StatusNotFound || bucket.gets != gets {
			t.Fatalf("denied request = %d, storage gets = %d", denied.Code, bucket.gets)
		}
	}
}
