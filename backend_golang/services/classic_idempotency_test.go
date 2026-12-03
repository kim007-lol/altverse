package services

import (
	"aureader/backend/models"
	"aureader/backend/repositories"
	"context"
	"encoding/json"
	"errors"
	"testing"
)

type failedClassicReadiness struct{}

func (failedClassicReadiness) FindUnrenderedPanels(context.Context, uint64) ([]repositories.UnrenderedPanelInfo, error) {
	return nil, errors.New("read failed")
}
func TestClassicCreateIdempotencySurvivesResponseRetry(t *testing.T) {
	repo := repositories.NewInMemoryClassicStudioRepository()
	eps := &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{1: {ID: 1, SeriesID: 5, Status: "draft"}}}
	series := &epFakeSeriesRepo{series: &models.Series{ID: 5, AuthorID: 42, AuType: "classic"}}
	svc := NewClassicStudioService(repo, series, eps, nil, nil)
	input := ClassicPanelCreateInput{ClientUID: "stable-client-id", Mode: "chat", Skin: "whatsapp", DocJSON: json.RawMessage(`{"messages":[{"text":"Hello","sender":"A","isMe":false}]}`)}
	first, err := svc.CreatePanel(context.Background(), 1, 42, input)
	if err != nil {
		t.Fatal(err)
	}
	second, err := svc.CreatePanel(context.Background(), 1, 42, input)
	if err != nil {
		t.Fatal(err)
	}
	if first.PanelUID != second.PanelUID || second.ClientUID == nil || *second.ClientUID != input.ClientUID {
		t.Fatal("lost response retry duplicated panel")
	}
	input.ClientUID = "bad key!"
	if _, err := svc.CreatePanel(context.Background(), 1, 42, input); err == nil {
		t.Fatal("invalid key accepted")
	}
}
func TestClassicReadinessFailureBlocksPublication(t *testing.T) {
	eps := &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{1: {ID: 1, SeriesID: 5, Status: "draft", Pages: []models.Page{{ImageURL: "https://example.com/a.png"}}}}}
	series := &epFakeSeriesRepo{series: &models.Series{ID: 5, AuthorID: 42, AuType: "classic"}}
	svc := NewEpisodeService(eps, series, nil, nil).(*episodeService)
	svc.classicChecker = failedClassicReadiness{}
	if err := svc.Publish(1, 42); err == nil {
		t.Fatal("readiness error failed open")
	}
	ep, _ := eps.FindByID(1)
	if ep.Status != "draft" {
		t.Fatal("failed readiness published episode")
	}
}
