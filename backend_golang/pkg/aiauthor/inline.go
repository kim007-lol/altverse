package aiauthor

import (
	"context"
	"encoding/json"
	"errors"

	"aureader/backend/pkg/classic"
	"aureader/backend/pkg/modernau"
)

var errInlineStructure = errors.New("Bantuan teks hanya boleh mengubah tulisan pada bagian yang dipilih. Tokoh, media, urutan, dan cabang cerita tetap dipertahankan.")

// mergeInlineText overlays text edits onto a fresh decoded original. Absent
// fields are preserved. Existing arrays remain in the same order and length;
// IDs, media, speakers, timings and extension metadata cannot be replaced.
func mergeInlineText(original, proposed map[string]any) (bool, error) {
	changed := false
	for key, candidate := range proposed {
		if key == "__proto__" || key == "prototype" || key == "constructor" {
			return false, ErrInvalidOutput
		}
		before, exists := original[key]
		if storyFields[key] || key == "title_text" {
			if s, ok := candidate.(string); ok {
				if exists {
					if _, ok := before.(string); !ok {
						return false, errInlineStructure
					}
				}
				if !exists || before != s {
					original[key] = s
					changed = true
				}
				continue
			}
		}
		if nested, ok := candidate.(map[string]any); ok {
			base, valid := before.(map[string]any)
			if !valid {
				return false, errInlineStructure
			}
			did, err := mergeInlineText(base, nested)
			if err != nil {
				return false, err
			}
			changed = changed || did
			continue
		}
		if rows, ok := candidate.([]any); ok {
			base, valid := before.([]any)
			if !valid || len(base) != len(rows) {
				return false, errInlineStructure
			}
			for index, row := range rows {
				if nested, ok := row.(map[string]any); ok {
					previous, valid := base[index].(map[string]any)
					if !valid {
						return false, errInlineStructure
					}
					did, err := mergeInlineText(previous, nested)
					if err != nil {
						return false, err
					}
					changed = changed || did
				} else if key == "drafts" || key == "options" {
					s, ok := row.(string)
					if !ok {
						return false, errInlineStructure
					}
					if base[index] != s {
						base[index] = s
						changed = true
					}
				} else if !sameJSON(base[index], row) {
					return false, errInlineStructure
				}
			}
			continue
		}
		if !exists || !sameJSON(before, candidate) {
			return false, errInlineStructure
		}
	}
	return changed, nil
}

func sameJSON(a, b any) bool {
	x, e := json.Marshal(a)
	y, f := json.Marshal(b)
	return e == nil && f == nil && string(x) == string(y)
}

func CompileInlineClassic(original classic.PanelInput, proposal json.RawMessage, _ CompileOptions) (*classic.NormalizedPanel, error) {
	if original.SourceKind != "" && original.SourceKind != "studio" && original.SourceKind != "composer" {
		return nil, errInlineStructure
	}
	var candidate struct {
		Panels []struct {
			ID      string          `json:"id"`
			Title   string          `json:"title"`
			Mode    string          `json:"mode"`
			Skin    string          `json:"skin"`
			Doc     json.RawMessage `json:"doc"`
			DocJSON json.RawMessage `json:"doc_json"`
		} `json:"panels"`
	}
	if err := decodeProposal(proposal, &candidate); err != nil || len(candidate.Panels) != 1 {
		return nil, ErrInvalidOutput
	}
	panel := candidate.Panels[0]
	if (panel.Mode != "" && panel.Mode != original.Mode) || (panel.Skin != "" && panel.Skin != original.Skin) {
		return nil, errInlineStructure
	}
	if len(panel.Doc) == 0 {
		panel.Doc = panel.DocJSON
	}
	var base, edit map[string]any
	if json.Unmarshal(original.DocJSON, &base) != nil || base == nil || json.Unmarshal(panel.Doc, &edit) != nil || edit == nil {
		return nil, ErrInvalidOutput
	}
	changed, err := mergeInlineText(base, edit)
	if err != nil {
		return nil, err
	}
	if !changed {
		return nil, errors.New("Belum ada perubahan teks pada hasil AI.")
	}
	raw, err := json.Marshal(base)
	if err != nil {
		return nil, err
	}
	original.DocJSON = raw
	return classic.ValidateAndNormalizePanel(context.Background(), original, nil)
}

func CompileInlineModern(current, proposal json.RawMessage, targetID string, _ CompileOptions) (*CompileResult, error) {
	var doc map[string]any
	if json.Unmarshal(current, &doc) != nil || doc == nil || targetID == "" {
		return nil, ErrInvalidOutput
	}
	var candidate struct {
		Scenes []map[string]any `json:"scenes"`
	}
	if err := decodeProposal(proposal, &candidate); err != nil || len(candidate.Scenes) != 1 {
		return nil, ErrInvalidOutput
	}
	var target map[string]any
	for _, row := range array(object(object(doc["script"])["flow"])["scenes"]) {
		if text(object(row)["id"]) == targetID {
			if target != nil {
				return nil, ErrInvalidOutput
			}
			target = object(row)
		}
	}
	if target == nil {
		return nil, errors.New("Adegan yang dipilih sudah berubah atau dihapus. Buka kembali Studio.")
	}
	changed, err := mergeInlineText(target, candidate.Scenes[0])
	if err != nil {
		return nil, err
	}
	if !changed {
		return nil, errors.New("Belum ada perubahan teks pada hasil AI.")
	}
	raw, err := json.Marshal(doc)
	if err != nil {
		return nil, err
	}
	normalized, err := modernau.NormalizeDocument(raw)
	if err != nil {
		return nil, err
	}
	if err = modernau.ValidateDraft(string(normalized["phone"]), modernau.KindPhone); err != nil {
		return nil, err
	}
	if err = modernau.ValidateDraft(string(normalized["script"]), modernau.KindScript); err != nil {
		return nil, err
	}
	raw, err = json.Marshal(normalized)
	if err != nil {
		return nil, err
	}
	return &CompileResult{Document: raw, AddedSceneIDs: []string{}}, nil
}
