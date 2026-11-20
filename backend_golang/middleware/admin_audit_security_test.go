package middleware

import (
	"io"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestAdminAuditNeverCapturesAIProviderSecrets(t *testing.T) {
	for _, path := range []string{
		"/api/v1/admin/ai/providers",
		"/api/v1/admin/ai/providers/1/keys",
		"/api/v1/admin/ai/keys/2",
		"/api/v1/admin/ai/keys/2/test",
	} {
		for _, body := range []string{
			`{"api_key":"private-canary-never-log"}`,
			`{"api_key":"private-canary-never-log` + strings.Repeat("z", 4096),
		} {
			req := httptest.NewRequest("POST", path, strings.NewReader(body))
			capture := captureAdminAuditBody(req)
			read, err := io.ReadAll(req.Body)
			if err != nil || string(read) != body {
				t.Fatal("audit capture changed the request sent to its handler", err)
			}
			if capture.buf.Len() != 0 {
				t.Fatal("sensitive input entered an audit buffer")
			}
			if detail := adminAuditDetail(capture); detail != `{"payload":"omitted"}` {
				t.Fatal("sensitive audit must only contain omission metadata", detail)
			}
		}
	}
}

func TestAdminAuditRedactsSecretsBeforePersistingOtherJSON(t *testing.T) {
	body := `{"reason":"normal edit","Api_Key":"canary1","nested":{"authorization":"canary2","refresh_token":"canary3"},"rows":[{"client-secret":"canary4"}]}`
	req := httptest.NewRequest("PUT", "/api/v1/admin/settings", strings.NewReader(body))
	capture := captureAdminAuditBody(req)
	_, _ = io.ReadAll(req.Body)
	detail := adminAuditDetail(capture)
	if !strings.Contains(detail, "normal edit") || strings.Contains(detail, "canary") {
		t.Fatal("secret leaked or harmless audit detail was lost", detail)
	}
	if strings.Count(detail, "[redacted]") != 4 {
		t.Fatal("nested and spelling variants must all be redacted", detail)
	}
}

func TestAdminAuditOmitsUnparseableOrTruncatedInput(t *testing.T) {
	for _, body := range []string{
		`{"api_key":"private-canary`,
		strings.Repeat("private-canary", 400),
		`"private-canary"`,
	} {
		req := httptest.NewRequest("POST", "/api/v1/admin/settings", strings.NewReader(body))
		capture := captureAdminAuditBody(req)
		_, _ = io.ReadAll(req.Body)
		if detail := adminAuditDetail(capture); detail != `{"payload":"omitted"}` {
			t.Fatal("unparseable input must never be stored verbatim", detail)
		}
	}
}
