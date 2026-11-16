package reader

import (
	"sync/atomic"
	"testing"

	"aureader/backend/models"
	"aureader/backend/services"
)

type batchCountingSeriesSvc struct {
	services.SeriesService
	getByIDCalls  atomic.Int32
	batchCalls    atomic.Int32
	itemsBySeries map[uint64]models.Series
}

func (f *batchCountingSeriesSvc) GetByID(id uint64) (*models.Series, error) {
	f.getByIDCalls.Add(1)
	s := f.itemsBySeries[id]
	return &s, nil
}

func (f *batchCountingSeriesSvc) GetSummariesByIDs(ids []uint64) ([]models.Series, error) {
	f.batchCalls.Add(1)
	out := make([]models.Series, 0, len(ids))
	for _, id := range ids {
		if s, ok := f.itemsBySeries[id]; ok {
			out = append(out, s)
		}
	}
	return out, nil
}

func TestFetchSeriesOrderedByIDsAvoidsNPlusOne(t *testing.T) {
	svc := &batchCountingSeriesSvc{
		itemsBySeries: map[uint64]models.Series{
			3: {ID: 3, Title: "Three", Status: "ongoing"},
			1: {ID: 1, Title: "One", Status: "ongoing"},
			2: {ID: 2, Title: "Two", Status: "draft"}, // draft must still be excluded
		},
	}
	ctrl := &DiscoverController{seriesSvc: svc}
	got := ctrl.fetchSeriesOrderedByIDs([]uint64{3, 2, 1, 3})

	if svc.batchCalls.Load() != 1 {
		t.Fatalf("expected exactly 1 batch call, got %d", svc.batchCalls.Load())
	}
	if svc.getByIDCalls.Load() != 0 {
		t.Fatalf("expected 0 N+1 GetByID calls, got %d", svc.getByIDCalls.Load())
	}
	if len(got) != 2 || got[0].ID != 3 || got[1].ID != 1 {
		t.Fatalf("unexpected series result: %+v", got)
	}
}

