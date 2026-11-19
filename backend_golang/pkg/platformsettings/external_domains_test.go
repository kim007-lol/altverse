package platformsettings

import (
	"reflect"
	"testing"
)

func TestExternalDomainPolicyDefaultsAndNormalization(t *testing.T) {
	d := Defaults()
	if !d.ExternalAllowCustomDomains || !ExternalDomainMatches("story.pages.dev", d.ExternalTrustedDomains) || !ExternalDomainMatches("bit.ly", d.ExternalShortenerDomains) {
		t.Fatal(d)
	}
	if ExternalDomainMatches("pages.dev.evil.example", d.ExternalTrustedDomains) {
		t.Fatal("substring host matched")
	}
	got := NormalizeExternalDomains([]string{" Pages.DEV ", "pages.dev", "example.org.", "https://evil.example", "*.example.org", "localhost", "127.0.0.1", "proof@example.org", "-bad.example"})
	if !reflect.DeepEqual(got, []string{"pages.dev", "example.org"}) {
		t.Fatal(got)
	}
}
