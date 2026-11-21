package config

import "testing"

func TestProductionOriginsRequireExactHTTPSOrigins(t *testing.T) {
	for _, value := range []string{"", "*", "https://altverse.web.id,*", "https://*.example.test", "http://altverse.web.id", "https://altverse.web.id/path", "https://user@altverse.web.id", "https://altverse.web.id?"} {
		if productionAllowedOriginsError(value) == nil {
			t.Errorf("accepted invalid origin configuration %q", value)
		}
	}
	if err := productionAllowedOriginsError("https://altverse.web.id, https://admin.altverse.web.id"); err != nil {
		t.Fatal(err)
	}
}
