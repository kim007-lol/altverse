package services

import (
	"aureader/backend/errorhandler"
	"encoding/json"
	"errors"
	"fmt"
	"gorm.io/gorm"
	"strings"
	"testing"
)

func TestAIRoutingTranslatedDuplicateKeyRemainsConflict(t *testing.T) {
	for _, input := range []error{gorm.ErrDuplicatedKey, fmt.Errorf("wrapped driver duplicate: %w", gorm.ErrDuplicatedKey)} {
		mapped := routingServiceError(input)
		var app *errorhandler.AppError
		if !errors.As(mapped, &app) || app.Code != 409 {
			t.Fatalf("duplicate mapped to %v, want409", mapped)
		}
		if strings.Contains(app.Message, "driver") || strings.Contains(app.Message, "duplicated key not allowed") {
			t.Fatal("driver error exposed to admin")
		}
	}
}

func TestAIRoutingSecretCipherAuthenticatesScopeAndNeverMarshalsPlaintext(t *testing.T) {
	box, err := newAIRoutingCipher(strings.Repeat("a", 32))
	if err != nil {
		t.Fatal(err)
	}
	secret := "test-provider-secret-never-public-1234"
	a, err := box.seal(5, "key-1", secret)
	if err != nil {
		t.Fatal(err)
	}
	b, err := box.seal(5, "key-1", secret)
	if err != nil || a == b || strings.Contains(a, secret) {
		t.Fatal("cipher must use fresh nonce")
	}
	plain, err := box.open(5, "key-1", a)
	if err != nil || plain != secret {
		t.Fatal("roundtrip failed")
	}
	if _, err = box.open(6, "key-1", a); err == nil {
		t.Fatal("cross-provider substitution accepted")
	}
	if _, err = box.open(5, "key-2", a); err == nil {
		t.Fatal("cross-key substitution accepted")
	}
	if _, err = newAIRoutingCipher("short"); err == nil {
		t.Fatal("short server secret accepted")
	}
	key := AIRoutingKeyView{ID: 1, MaskedKey: maskAIRoutingKey(secret), Status: "unknown"}
	raw, _ := json.Marshal(key)
	if strings.Contains(string(raw), secret) || strings.Contains(string(raw), "cipher") || strings.Contains(string(raw), "key_hash") {
		t.Fatal("public view exposed secret metadata")
	}
	if key.MaskedKey != "••••1234" {
		t.Fatalf("unsafe mask: %q", key.MaskedKey)
	}
	otherBox, _ := newAIRoutingCipher(strings.Repeat("b", 32))
	if box.fingerprint(secret) == otherBox.fingerprint(secret) || box.fingerprint(secret) == secret {
		t.Fatal("dedup fingerprint is not secret-keyed")
	}
	if _, err = otherBox.open(5, "key-1", a); err == nil {
		t.Fatal("wrong server key decrypted credentials")
	}
}

func TestAIRoutingInputValidationBoundsAndSecretNotEchoed(t *testing.T) {
	in := AIRoutingProviderInput{Name: "Test", Kind: "openai_compatible", Endpoint: "https://api.example.com/v1/chat/completions", Model: "chat-model", Enabled: true, MaxOutputTokens: 6000, TimeoutSeconds: 90}
	if err := normalizeAIRoutingProvider(&in, false); err != nil {
		t.Fatal(err)
	}
	for _, endpoint := range []string{"http://api.example.com/v1", "https://name:secret@api.example.com/v1", "https://api.example.com/v1?api_key=very-secret", "https://127.0.0.1/v1"} {
		bad := in
		bad.Endpoint = endpoint
		if err := normalizeAIRoutingProvider(&bad, false); err == nil || strings.Contains(err.Error(), "very-secret") {
			t.Fatal("unsafe endpoint accepted or echoed")
		}
	}
	for _, secret := range []string{"", strings.Repeat("a", 4097), "secret\nheader"} {
		if err := validateAIRoutingSecret(secret); err == nil {
			t.Fatal("invalid secret accepted")
		}
	}
	if err := validateAIRoutingSecret("valid-key-12345678"); err != nil {
		t.Fatal(err)
	}
}

func TestAIRoutingProbeRequiresActualStructuredSuccess(t *testing.T) {
	for _, raw := range []string{`{}`, `{"ok":false}`, `{"ok":"true"}`, `{"ok":true,"extra":1}`, `null`, `[]`, `bad`} {
		if validAIRoutingProbe(json.RawMessage(raw)) {
			t.Fatalf("invalid probe response accepted: %s", raw)
		}
	}
	if !validAIRoutingProbe(json.RawMessage(`{"ok":true}`)) {
		t.Fatal("valid structured probe rejected")
	}
}

func TestAIRoutingMetadataNeverReflectsKnownProviderCredential(t *testing.T) {
	secret := "fake-api-key-must-not-be-metadata"
	for _, fields := range [][]string{{secret, "model", "https://api.example.com"}, {"name", "model-" + secret, "https://api.example.com"}, {"name", "model", "https://api.example.com/" + secret}} {
		err := validateAIRoutingMetadata(secret, fields...)
		if err == nil || strings.Contains(err.Error(), secret) {
			t.Fatal("metadata accepted or echoed credential")
		}
	}
	if validateAIRoutingMetadata(secret, "Named provider", "model", "https://api.example.com") != nil {
		t.Fatal("valid metadata rejected")
	}
	service := &AIRoutingService{}
	if _, err := service.CreateKey(nil, 5, AIRoutingKeyInput{APIKey: secret}); err == nil {
		t.Fatal("key creation accepted without provider revision")
	}
}
