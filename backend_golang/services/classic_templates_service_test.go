package services

import (
	"aureader/backend/models"
	"context"
	"encoding/json"
	"errors"
	"strings"
	"testing"
)

type templateSeriesRepo struct {
	*secFakeSeriesRepo
	fail bool
}

func (r *templateSeriesRepo) SaveClassicTemplates(_ context.Context, id, author uint64, ref string) error {
	if r.fail {
		return errors.New("db failed")
	}
	if r.series.ID != id || r.series.AuthorID != author {
		return errors.New("ownership")
	}
	r.series.ClassicTemplates = &ref
	return nil
}
func templateFixture() (*classicStudioService, *templateSeriesRepo, *studioStore) {
	repo := &templateSeriesRepo{secFakeSeriesRepo: &secFakeSeriesRepo{series: &models.Series{ID: 5, AuthorID: 42, AuType: "classic"}}}
	svc := NewClassicStudioService(nil, repo, nil, nil, nil).(*classicStudioService)
	store := &studioStore{docs: map[string]string{}}
	svc.templateStorage = store
	return svc, repo, store
}

const validTemplate = `{"id":"tpl-1","name":"A chat","mode":"chat","skin":"whatsapp","theme":"dark","aspect_ratio":"4:5","doc_json":{"messages":[{"text":"Hello","sender":"A"}]},"saved_at":"2026-11-17"}`

func TestClassicTemplatesRoundTripScopedToSeries(t *testing.T) {
	svc, repo, _ := templateFixture()
	empty, err := svc.GetClassicTemplates(context.Background(), 5, 42)
	if err != nil || len(empty.Templates) != 0 {
		t.Fatal("initial templates")
	}
	saved, err := svc.SaveClassicTemplates(context.Background(), 5, 42, []json.RawMessage{json.RawMessage(validTemplate)})
	if err != nil {
		t.Fatal(err)
	}
	if len(saved.Templates) != 1 || repo.series.ClassicTemplates == nil || !strings.Contains(*repo.series.ClassicTemplates, "r2://") {
		t.Fatal("templates not offloaded")
	}
	loaded, err := svc.GetClassicTemplates(context.Background(), 5, 42)
	if err != nil || string(loaded.Templates[0]) != string(saved.Templates[0]) {
		t.Fatalf("roundtrip: %v", err)
	}
	if _, err = svc.GetClassicTemplates(context.Background(), 5, 99); err == nil {
		t.Fatal("other author read templates")
	}
	if _, err = svc.SaveClassicTemplates(context.Background(), 5, 99, []json.RawMessage{}); err == nil {
		t.Fatal("other author wrote templates")
	}
	if _, err = svc.SaveClassicTemplates(context.Background(), 5, 42, []json.RawMessage{}); err != nil {
		t.Fatal(err)
	}
	cleared, _ := svc.GetClassicTemplates(context.Background(), 5, 42)
	if len(cleared.Templates) != 0 {
		t.Fatal("empty replacement failed")
	}
}
func TestClassicTemplatesRejectUnsafeInvalidAndOversizedData(t *testing.T) {
	cases := [][]json.RawMessage{{json.RawMessage("null")}, {json.RawMessage(`{"id":"1","name":"Invalid","mode":"chat","skin":"whatsapp","doc_json":{"imageUrl":"javascript:bad"}}`)}, {json.RawMessage(validTemplate), json.RawMessage(validTemplate)}}
	many := make([]json.RawMessage, 13)
	for i := range many {
		many[i] = json.RawMessage(validTemplate)
	}
	cases = append(cases, many, []json.RawMessage{json.RawMessage(strings.Replace(validTemplate, "Hello", strings.Repeat("a", 65536), 1))})
	for i, templates := range cases {
		svc, repo, store := templateFixture()
		if _, err := svc.SaveClassicTemplates(context.Background(), 5, 42, templates); err == nil {
			t.Fatalf("case%d accepted", i)
		}
		if repo.series.ClassicTemplates != nil || store.writes != 0 {
			t.Fatalf("case%d persisted rejected data", i)
		}
	}
}
func TestClassicTemplateFailureRetainsPreviousPointer(t *testing.T) {
	svc, repo, store := templateFixture()
	if _, err := svc.SaveClassicTemplates(context.Background(), 5, 42, []json.RawMessage{json.RawMessage(validTemplate)}); err != nil {
		t.Fatal(err)
	}
	before := *repo.series.ClassicTemplates
	repo.fail = true
	if _, err := svc.SaveClassicTemplates(context.Background(), 5, 42, []json.RawMessage{}); err == nil {
		t.Fatal("db failure hidden")
	}
	if *repo.series.ClassicTemplates != before {
		t.Fatal("failed save replaced pointer")
	}
	repo.fail = false
	store.fail = true
	if _, err := svc.SaveClassicTemplates(context.Background(), 5, 42, []json.RawMessage{}); err == nil {
		t.Fatal("storage failure hidden")
	}
	if *repo.series.ClassicTemplates != before {
		t.Fatal("storage failure replaced pointer")
	}
}
