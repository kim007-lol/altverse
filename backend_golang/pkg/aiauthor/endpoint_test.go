package aiauthor

import (
	"net/netip"
	"testing"
)

func TestRoutingEndpointRejectsCredentialAndInternalDestinations(t *testing.T) {
	for _, endpoint := range []string{"http://api.openai.com/v1/chat/completions", "https://user:password@api.example.com/path", "https://api.example.com/path?key=secret", "https://api.example.com/path#secret", "https://127.0.0.1:443/chat", "https://[::1]/chat", "https://10.0.0.1/chat", "https://169.254.169.254/latest/meta-data", "https://metadata.google.internal/chat", "https://foo.local/chat", "https://api.example.com/{model}"} {
		if err := ValidateRoutingEndpoint("openai_compatible", endpoint, false); err == nil {
			t.Fatal("unsafe endpoint accepted", endpoint)
		}
	}
	if ValidateRoutingEndpoint("gemini", "https://{model}.example.com/generate", false) == nil {
		t.Fatal("model placeholder changes credential destination")
	}
	if err := ValidateRoutingEndpoint("openai_compatible", "http://127.0.0.1:12345/chat", true); err != nil {
		t.Fatal("explicit owned loopback test rejected", err)
	}
	if err := ValidateRoutingEndpoint("openai_compatible", "http://10.0.0.1/chat", true); err == nil {
		t.Fatal("development flag opened entire private network")
	}
}
func TestRoutingEndpointNormalizesNativeDefaultsWithoutKeyInURL(t *testing.T) {
	for _, kind := range []string{"openai_compatible", "anthropic", "gemini"} {
		endpoint, err := NormalizeRoutingEndpoint(kind, "", "model-name")
		if err != nil || ValidateRoutingEndpoint(kind, endpoint, false) != nil {
			t.Fatal(kind, endpoint, err)
		}
	}
	endpoint, err := NormalizeRoutingEndpoint("gemini", "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent", "gemini-example")
	if err != nil || endpoint != "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent" {
		t.Fatal(endpoint, err)
	}
	old, err := NormalizeRoutingEndpoint("gemini", "https://generativelanguage.googleapis.com/v1beta/models/old-model:generateContent", "new-model")
	if err != nil || old != endpoint {
		t.Fatal("concrete Gemini endpoint did not become canonical template", old, err)
	}
	if _, err := NormalizeRoutingEndpoint("gemini", "", "../../metadata"); err == nil {
		t.Fatal("model escaped native endpoint path")
	}
}
func TestRoutingDNSGuardRejectsNonPublicAddresses(t *testing.T) {
	for _, address := range []string{"127.0.0.1", "::1", "10.0.0.1", "169.254.169.254", "0.0.0.0", "100.100.100.200", "192.168.1.1", "fc00::1", "fe80::1", "::ffff:127.0.0.1", "192.0.0.1", "198.18.0.1", "224.0.0.1", "::127.0.0.1", "fec0::1", "100::1", "192.88.99.1"} {
		if routingPublicIP(netip.MustParseAddr(address)) {
			t.Fatal("nonpublic destination accepted", address)
		}
	}
	if !routingPublicIP(netip.MustParseAddr("8.8.8.8")) || !routingPublicIP(netip.MustParseAddr("2606:4700:4700::1111")) {
		t.Fatal("ordinary public destination rejected")
	}
}
