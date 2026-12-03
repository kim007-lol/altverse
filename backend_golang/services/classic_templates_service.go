package services

import (
	"aureader/backend/errorhandler"
	"aureader/backend/pkg/classic"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
	"context"
	"encoding/json"
	"fmt"
	"strings"
)

type ClassicTemplatesView struct {
	Templates []json.RawMessage `json:"templates"`
}
type ClassicTemplatesService interface {
	GetClassicTemplates(context.Context, uint64, uint64) (*ClassicTemplatesView, error)
	SaveClassicTemplates(context.Context, uint64, uint64, []json.RawMessage) (*ClassicTemplatesView, error)
}

func normalizeClassicTemplates(ctx context.Context, templates []json.RawMessage) ([]json.RawMessage, error) {
	if len(templates) > 12 {
		return nil, errorhandler.NewValidation("Maksimal 12 template panel per seri.")
	}
	raw, err := json.Marshal(templates)
	if err != nil || len(raw) > 65536 {
		return nil, errorhandler.NewValidation("Template panel melebihi batas 64 KB.")
	}
	seen := map[string]bool{}
	out := make([]json.RawMessage, 0, len(templates))
	for _, item := range templates {
		var tpl map[string]json.RawMessage
		if json.Unmarshal(item, &tpl) != nil || tpl == nil {
			return nil, errorhandler.NewValidation("Template panel harus berupa objek JSON.")
		}
		var id, name, mode, skin, ratio string
		_ = json.Unmarshal(tpl["id"], &id)
		_ = json.Unmarshal(tpl["name"], &name)
		_ = json.Unmarshal(tpl["mode"], &mode)
		_ = json.Unmarshal(tpl["skin"], &skin)
		_ = json.Unmarshal(tpl["aspect_ratio"], &ratio)
		if strings.TrimSpace(id) == "" || len(id) > 128 || seen[id] {
			return nil, errorhandler.NewValidation("Identitas template wajib unik.")
		}
		seen[id] = true
		if strings.TrimSpace(name) == "" || len([]rune(name)) > 120 {
			return nil, errorhandler.NewValidation("Nama template wajib diisi, maksimal 120 karakter.")
		}
		if ratio != "" {
			if _, ok := classic.ResolveAspectRatio(ratio); !ok {
				return nil, errorhandler.NewValidation("Rasio template tidak valid.")
			}
		}
		doc := tpl["doc_json"]
		var obj map[string]any
		if len(doc) == 0 || json.Unmarshal(doc, &obj) != nil || obj == nil {
			return nil, errorhandler.NewValidation("Dokumen template wajib berupa objek JSON.")
		}
		norm, err := classic.ValidateAndNormalizePanel(ctx, classic.PanelInput{Mode: mode, Skin: skin, DocJSON: doc}, nil)
		if err != nil {
			return nil, errorhandler.NewValidation(err.Error())
		}
		tpl["doc_json"] = norm.DocJSON
		tpl["mode"], _ = json.Marshal(norm.Mode)
		tpl["skin"], _ = json.Marshal(norm.Skin)
		encoded, _ := json.Marshal(tpl)
		out = append(out, encoded)
	}
	raw, _ = json.Marshal(out)
	if len(raw) > 65536 {
		return nil, errorhandler.NewValidation("Template panel melebihi batas 64 KB.")
	}
	return out, nil
}
func (s *classicStudioService) GetClassicTemplates(ctx context.Context, seriesID, author uint64) (*ClassicTemplatesView, error) {
	series, err := s.verifySeriesOwner(seriesID, author)
	if err != nil {
		return nil, err
	}
	if series.ClassicTemplates == nil {
		return &ClassicTemplatesView{Templates: []json.RawMessage{}}, nil
	}
	ref := *series.ClassicTemplates
	raw := ref
	if r2.IsR2Ref(ref) {
		if s.templateStorage == nil {
			return nil, errorhandler.NewServiceUnavailable("Penyimpanan template belum tersedia.")
		}
		raw, err = s.templateStorage.ResolveAuDocument(ctx, ref)
		if err != nil || r2.IsR2Ref(raw) {
			return nil, errorhandler.NewServiceUnavailable("Template belum bisa dimuat.")
		}
	}
	var view ClassicTemplatesView
	if json.Unmarshal([]byte(raw), &view) != nil {
		return nil, errorhandler.NewServiceUnavailable("Template tersimpan tidak terbaca.")
	}
	if view.Templates == nil {
		view.Templates = []json.RawMessage{}
	}
	return &view, nil
}
func (s *classicStudioService) SaveClassicTemplates(ctx context.Context, seriesID, author uint64, templates []json.RawMessage) (*ClassicTemplatesView, error) {
	if _, err := s.verifySeriesOwner(seriesID, author); err != nil {
		return nil, err
	}
	normalized, err := normalizeClassicTemplates(ctx, templates)
	if err != nil {
		return nil, err
	}
	writer, ok := s.seriesRepo.(repositories.ClassicTemplatesRepository)
	if !ok || s.templateStorage == nil {
		return nil, errorhandler.NewServiceUnavailable("Penyimpanan template belum tersedia.")
	}
	view := &ClassicTemplatesView{Templates: normalized}
	raw, _ := json.Marshal(view)
	ref, _, err := s.templateStorage.StoreAuDocument(ctx, "classic/templates", fmt.Sprintf("series-%d", seriesID), string(raw), platformsettings.Current().Media())
	if err != nil || !r2.IsR2Ref(ref) {
		return nil, errorhandler.NewServiceUnavailable("Template belum berhasil disimpan.")
	}
	if err = writer.SaveClassicTemplates(ctx, seriesID, author, ref); err != nil {
		return nil, errorhandler.NewInternalError("Template belum berhasil disimpan.")
	}
	return view, nil
}
