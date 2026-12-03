package services

import (
	"aureader/backend/models"
	"encoding/json"
	"strings"
	"testing"
)

func TestAIInlineTargetSurvivesEncryptedSessionAndPublicProposal(t *testing.T) {
	var payload aiSessionPayload
	if err := json.Unmarshal([]byte(`{"proposal":{"id":"job-inline","kind":"modern","summary":"Perjelas dialog","content":{"scenes":[]},"insert_mode":"append","target_id":"scene-dialog"},"proposal_canvas":"private-canvas","proposal_context":"private-context","proposal_memory":7}`), &payload); err != nil {
		t.Fatal(err)
	}
	for name, value := range map[string]any{
		"reopened state": aiPublicSession(&models.AIEpisodeSession{Revision: 3}, &payload, nil),
		"completed job":  aiPublicJob(&models.AIJob{ID: "job-inline", Status: "succeeded"}, map[string]any{"proposal": payload.Proposal}),
	} {
		raw, err := json.Marshal(value)
		if err != nil {
			t.Fatal(err)
		}
		if !strings.Contains(string(raw), `"target_id":"scene-dialog"`) {
			t.Fatalf("%s lost inline target: %s", name, raw)
		}
		if strings.Contains(string(raw), "private-canvas") || strings.Contains(string(raw), "private-context") || strings.Contains(string(raw), "proposal_memory") {
			t.Fatalf("%s leaked private guards: %s", name, raw)
		}
	}
}

func TestAIGeneratedAndLegacyProposalDoNotInventInlineTarget(t *testing.T) {
	var proposal AIProposal
	if err := json.Unmarshal([]byte(`{"id":"job-old","insert_mode":"","content":{"panels":[]}}`), &proposal); err != nil {
		t.Fatal(err)
	}
	raw, err := json.Marshal(&proposal)
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(raw), "target_id") {
		t.Fatalf("legacy or generated proposal invented target: %s", raw)
	}
}
