package services

import "encoding/json"

type AIBeat struct {
	ID            string   `json:"id"`
	Title         string   `json:"title"`
	Description   string   `json:"description"`
	Type          string   `json:"type"`
	CharacterKeys []string `json:"character_keys"`
}
type AIBlueprint struct {
	Revision int64    `json:"revision"`
	Title    string   `json:"title"`
	Summary  string   `json:"summary"`
	Approved bool     `json:"approved"`
	Beats    []AIBeat `json:"beats"`
}
type AIMessage struct {
	Role    string `json:"role"`
	Content string `json:"content"`
}
type AIProposal struct {
	ID                string          `json:"id"`
	Summary           string          `json:"summary"`
	Kind              string          `json:"kind"`
	Content           json.RawMessage `json:"content"`
	InsertMode        string          `json:"insert_mode"`
	TargetID          string          `json:"target_id,omitempty"`
	AnchorSceneID     string          `json:"anchor_scene_id,omitempty"`
	AnchorChoiceIndex *int            `json:"anchor_choice_index,omitempty"`
	CanvasFingerprint string          `json:"-"`
	MemoryRevision    int64           `json:"-"`
	// Persisted again in the encrypted session envelope, whose internal fields
	// are never marshaled as a public response by the controller.
}
type aiSessionPayload struct {
	Messages        []AIMessage  `json:"messages"`
	Blueprint       *AIBlueprint `json:"blueprint"`
	Proposal        *AIProposal  `json:"proposal"`
	ProposalCanvas  string       `json:"proposal_canvas"`
	ProposalMemory  int64        `json:"proposal_memory"`
	ProposalContext string       `json:"proposal_context"`
}
type AIStartInput struct {
	RequestID                 string   `json:"request_id"`
	ExpectedSessionRevision   *int64   `json:"expected_session_revision"`
	ExpectedMemoryRevision    *int64   `json:"expected_memory_revision"`
	ExpectedCanvasFingerprint string   `json:"expected_canvas_fingerprint"`
	Message                   string   `json:"message"`
	Intent                    string   `json:"intent"`
	InsertMode                string   `json:"insert_mode"`
	AnchorSceneID             string   `json:"anchor_scene_id"`
	AnchorChoiceIndex         *int     `json:"anchor_choice_index"`
	TargetID                  string   `json:"target_id"`
	Instruction               string   `json:"instruction"`
	SourceEpisodeID           uint64   `json:"source_episode_id"`
	AttachmentIDs             []string `json:"attachment_ids"`
}
type AIApplyInput struct {
	RequestID                 string `json:"request_id"`
	ProposalID                string `json:"proposal_id"`
	ExpectedSessionRevision   *int64 `json:"expected_session_revision"`
	ExpectedMemoryRevision    *int64 `json:"expected_memory_revision"`
	ExpectedCanvasFingerprint string `json:"expected_canvas_fingerprint"`
	InsertMode                string `json:"insert_mode"`
	AnchorSceneID             string `json:"anchor_scene_id"`
	AnchorChoiceIndex         *int   `json:"anchor_choice_index"`
}
type AIUndoInput struct {
	RequestID                 string `json:"request_id"`
	UndoID                    string `json:"undo_id"`
	ExpectedCanvasFingerprint string `json:"expected_canvas_fingerprint"`
}
type AIRecapInput struct {
	SourceEpisodeID    uint64   `json:"source_episode_id"`
	ExpectedSourceHash string   `json:"expected_source_hash"`
	Summary            string   `json:"summary"`
	TailText           string   `json:"tail_text"`
	Confirmed          bool     `json:"confirmed"`
	Quality            string   `json:"quality"`
	AttachmentIDs      []string `json:"attachment_ids"`
}
type AIBlueprintInput struct {
	ExpectedSessionRevision *int64      `json:"expected_session_revision"`
	Blueprint               AIBlueprint `json:"blueprint"`
}
type AIMemoryInput struct {
	ExpectedMemoryRevision *int64            `json:"expected_memory_revision"`
	StoryBible             map[string]string `json:"story_bible"`
}
