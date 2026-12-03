package services

import (
	"context"
	"errors"
	"strings"
	"testing"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
)

func TestClassicStudioRejectsModernSeriesWithHelpfulMessage(t *testing.T) {
	repo := &secFakeSeriesRepo{series: &models.Series{ID: 15, AuthorID: 7, AuType: "modern"}}
	svc := NewClassicStudioService(nil, repo, nil, nil, nil)
	_, err := svc.ListCharacters(context.Background(), 15, 7)
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) || appErr.Code != 422 || !strings.Contains(appErr.Message, "AU Modern Studio") {
		t.Fatalf("wrong-format Classic access must return actionable 422, got %v", err)
	}
}

func TestClassicStudioAllowsClassicSeries(t *testing.T) {
	repo := &secFakeSeriesRepo{series: &models.Series{ID: 15, AuthorID: 7, AuType: "classic"}}
	svc := NewClassicStudioService(nil, repo, nil, nil, nil).(*classicStudioService)
	series, err := svc.verifySeriesOwner(15, 7)
	if err != nil || series == nil || series.AuType != "classic" {
		t.Fatalf("Classic series should pass format check: series=%+v err=%v", series, err)
	}
}
