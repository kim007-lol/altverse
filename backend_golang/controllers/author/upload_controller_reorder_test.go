package author

import (
	"aureader/backend/models"
	"reflect"
	"testing"
)

func TestLegacyPageOrderPreservesPendingNativeSlotsAndRequiresWholeReader(t *testing.T) {
	a, b := uint64(10), uint64(11)
	panels := []models.ClassicPanel{{PanelUID: "a", PageID: &a}, {PanelUID: "pending"}, {PanelUID: "b", PageID: &b}}
	got, err := classicPanelOrderForPages(panels, []reorderPageItem{{ID: 11, Order: 1}, {ID: 10, Order: 2}})
	if err != nil || !reflect.DeepEqual(got, []string{"b", "pending", "a"}) {
		t.Fatalf("order=%v err=%v", got, err)
	}
	for _, input := range [][]reorderPageItem{{{ID: 10, Order: 1}}, {{ID: 10, Order: 1}, {ID: 99, Order: 2}}, {{ID: 10, Order: 1}, {ID: 10, Order: 2}}} {
		if _, err := classicPanelOrderForPages(panels, input); err == nil {
			t.Fatalf("accepted incomplete, foreign or duplicate reader list: %v", input)
		}
	}
}

func TestValidateReorderPagesRequestRejectsInvalidPayloads(t *testing.T) {
	if _, err := validateReorderPagesRequest(reorderRequest{}, maxPagesPerEpisode); err == nil {
		t.Fatal("empty reorder payload should be rejected")
	}

	outOfRange := reorderRequest{
		Pages: []reorderPageItem{{ID: 1, Order: 0}},
	}
	if _, err := validateReorderPagesRequest(outOfRange, maxPagesPerEpisode); err == nil {
		t.Fatal("order <= 0 should be rejected")
	}

	overMax := reorderRequest{
		Pages: []reorderPageItem{{ID: 1, Order: maxPagesPerEpisode + 1}},
	}
	if _, err := validateReorderPagesRequest(overMax, maxPagesPerEpisode); err == nil {
		t.Fatal("order > maxPagesPerEpisode should be rejected")
	}

	dupID := reorderRequest{
		Pages: []reorderPageItem{{ID: 5, Order: 1}, {ID: 5, Order: 2}},
	}
	if _, err := validateReorderPagesRequest(dupID, maxPagesPerEpisode); err == nil {
		t.Fatal("duplicate page ID should be rejected")
	}

	dupOrder := reorderRequest{
		Pages: []reorderPageItem{{ID: 5, Order: 1}, {ID: 6, Order: 1}},
	}
	if _, err := validateReorderPagesRequest(dupOrder, maxPagesPerEpisode); err == nil {
		t.Fatal("duplicate page order should be rejected")
	}

	valid := reorderRequest{
		Pages: []reorderPageItem{{ID: 10, Order: 2}, {ID: 11, Order: 1}},
	}
	ids, err := validateReorderPagesRequest(valid, maxPagesPerEpisode)
	if err != nil || len(ids) != 2 {
		t.Fatalf("expected valid reorder payload, got ids=%v err=%v", ids, err)
	}
}
