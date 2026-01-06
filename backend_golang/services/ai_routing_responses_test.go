package services

import "testing"

func TestAIRoutingResponsesProviderConfiguration(t *testing.T) {
	in := AIRoutingProviderInput{Name: "Responses provider", Kind: "openai_responses", Model: "configured-model", Enabled: true}
	if err := normalizeAIRoutingProvider(&in, false); err != nil {
		t.Fatal("Responses protocol rejected", err)
	}
	if in.Endpoint != "https://api.openai.com/v1/responses" || in.MaxOutputTokens != 12000 || in.TimeoutSeconds != 90 {
		t.Fatal("Responses defaults changed", in)
	}
	for _, endpoint := range []string{"http://provider.example/responses", "https://user:secret@provider.example/responses", "https://provider.example/responses?token=secret", "https://127.0.0.1/responses"} {
		bad := in
		bad.Endpoint = endpoint
		if normalizeAIRoutingProvider(&bad, false) == nil {
			t.Fatal("unsafe Responses destination accepted")
		}
	}
}

func TestAIRoutingExplicitSystemProtocolConfiguration(t *testing.T) {
	in := AIRoutingProviderInput{Name: "Legacy system role", Kind: "openai_compatible_system", Model: "configured-model", Enabled: true}
	if err := normalizeAIRoutingProvider(&in, false); err != nil {
		t.Fatal("explicit system protocol rejected", err)
	}
	if in.Kind != "openai_compatible_system" || in.Endpoint != "https://api.openai.com/v1/chat/completions" {
		t.Fatal("explicit system role changed protocol or endpoint", in)
	}
}
