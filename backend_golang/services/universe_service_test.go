package services

import (
	"context"
	"errors"
	"strings"
	"testing"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/repositories"
)

func TestUniverseServiceCRUDValidationOwnershipAndDetach(t *testing.T) {
	ctx := context.Background()
	repo := repositories.NewInMemoryUniverseRepository()
	svc := NewUniverseService(repo)

	// 1. Validation: empty name rejected
	if _, err := svc.Create(ctx, 10, UniverseInput{Name: "   "}); err == nil {
		t.Fatal("expected empty name to fail validation")
	}
	// Validation: > 160 chars name rejected
	if _, err := svc.Create(ctx, 10, UniverseInput{Name: strings.Repeat("a", 161)}); err == nil {
		t.Fatal("expected >160 rune name to fail validation")
	}
	// Validation: > 2000 chars premise rejected
	if _, err := svc.Create(ctx, 10, UniverseInput{Name: "Valid", Premise: strings.Repeat("p", 2001)}); err == nil {
		t.Fatal("expected >2000 rune premise to fail validation")
	}
	// Validation: unsafe cover_url rejected
	if _, err := svc.Create(ctx, 10, UniverseInput{Name: "Valid", CoverURL: "javascript:alert(1)"}); err == nil {
		t.Fatal("expected javascript: cover_url to fail validation")
	}

	// 2. Create valid universe
	created, err := svc.Create(ctx, 10, UniverseInput{
		Name:     "Semesta Kampus Jakarta",
		Premise:  "Cerita lintas fakultas",
		CoverURL: "covers/semesta-1.webp",
	})
	if err != nil {
		t.Fatalf("Create failed: %v", err)
	}
	if created.ID == 0 || created.Name != "Semesta Kampus Jakarta" {
		t.Fatalf("unexpected created universe: %+v", created)
	}

	// 3. Seed attached series & add universe character
	uid := created.ID
	attachedSeries := &models.Series{ID: 55, AuthorID: 10, UniverseID: &uid, Title: "AU Pertama"}
	repo.SeedSeries(attachedSeries)
	if _, err := svc.UpsertCharacter(ctx, created.ID, 10, ClassicCharacterInput{
		CharKey:     "c_naka",
		DisplayName: "Naka",
		Gender:      "male",
	}); err != nil {
		t.Fatalf("UpsertCharacter failed: %v", err)
	}

	// 4. ListByAuthor returns series_count and character_count
	list, err := svc.ListByAuthor(ctx, 10)
	if err != nil || len(list) != 1 {
		t.Fatalf("ListByAuthor got len=%d err=%v", len(list), err)
	}
	if list[0].SeriesCount != 1 || list[0].CharacterCount != 1 {
		t.Fatalf("expected series_count=1 character_count=1, got %+v", list[0])
	}

	// 5. Ownership guard: another author gets 403 Forbidden
	if _, err := svc.GetDetail(ctx, created.ID, 999); err == nil {
		t.Fatal("expected forbidden for non-owner GetDetail")
	} else {
		var appErr *errorhandler.AppError
		if !errors.As(err, &appErr) || appErr.Code != 403 {
			t.Fatalf("expected 403, got %v", err)
		}
	}

	// 6. GetDetail returns series list + counts
	detail, err := svc.GetDetail(ctx, created.ID, 10)
	if err != nil {
		t.Fatalf("GetDetail failed: %v", err)
	}
	if len(detail.Series) != 1 || detail.Series[0].ID != 55 || detail.CharacterCount != 1 {
		t.Fatalf("unexpected detail: %+v", detail)
	}

	// 7. Update universe
	updated, err := svc.Update(ctx, created.ID, 10, UniverseInput{
		Name:     "Semesta Kampus Revamp",
		Premise:  "Premis baru",
		CoverURL: "covers/semesta-2.webp",
	})
	if err != nil || updated.Name != "Semesta Kampus Revamp" {
		t.Fatalf("Update failed: updated=%+v err=%v", updated, err)
	}

	// 8. Delete universe soft-deletes & detaches series.universe_id = nil
	if err := svc.Delete(ctx, created.ID, 10); err != nil {
		t.Fatalf("Delete failed: %v", err)
	}
	if attachedSeries.UniverseID != nil {
		t.Fatalf("expected series.UniverseID detached to nil, got %v", *attachedSeries.UniverseID)
	}
	afterList, _ := svc.ListByAuthor(ctx, 10)
	if len(afterList) != 0 {
		t.Fatalf("expected 0 universes after delete, got %d", len(afterList))
	}
}

type universeTestSeriesRepo struct {
	repositories.SeriesRepository
	seq    uint64
	byID   map[uint64]*models.Series
	bySlug map[string]*models.Series
}

func newUniverseTestSeriesRepo() *universeTestSeriesRepo {
	return &universeTestSeriesRepo{
		byID:   make(map[uint64]*models.Series),
		bySlug: make(map[string]*models.Series),
	}
}

func (r *universeTestSeriesRepo) FindByID(id uint64) (*models.Series, error) {
	s, ok := r.byID[id]
	if !ok {
		return nil, errors.New("not found")
	}
	cp := *s
	return &cp, nil
}

func (r *universeTestSeriesRepo) FindBySlug(slug string) (*models.Series, error) {
	s, ok := r.bySlug[slug]
	if !ok {
		return nil, errors.New("not found")
	}
	cp := *s
	return &cp, nil
}

func (r *universeTestSeriesRepo) Create(s *models.Series) error {
	r.seq++
	s.ID = r.seq
	cp := *s
	r.byID[cp.ID] = &cp
	r.bySlug[cp.Slug] = &cp
	return nil
}

func (r *universeTestSeriesRepo) Update(s *models.Series) error {
	cp := *s
	r.byID[cp.ID] = &cp
	r.bySlug[cp.Slug] = &cp
	return nil
}

func (r *universeTestSeriesRepo) FindByAuthorID(authorID uint64, _, _ int) ([]models.Series, int64, error) {
	var out []models.Series
	for _, s := range r.byID {
		if s.AuthorID == authorID {
			out = append(out, *s)
		}
	}
	return out, int64(len(out)), nil
}

func TestSeriesServicePenNameAndUniverseOwnership(t *testing.T) {
	ctx := context.Background()
	uRepo := repositories.NewInMemoryUniverseRepository()
	uOwned, _ := uRepo.Create(ctx, &models.Universe{AuthorID: 10, Name: "Owned World"})
	uOther, _ := uRepo.Create(ctx, &models.Universe{AuthorID: 20, Name: "Other World"})

	sRepo := newUniverseTestSeriesRepo()
	svc := NewSeriesService(sRepo)
	svc.(SeriesUniverseWirer).SetUniverseRepository(uRepo)

	// PenName > 120 runes rejected
	longPen := strings.Repeat("x", 121)
	if _, err := svc.Create(10, CreateSeriesInput{Title: "Test", PenName: &longPen}); err == nil {
		t.Fatal("expected >120 rune pen_name to fail")
	}

	// Non-owned universe rejected
	if _, err := svc.Create(10, CreateSeriesInput{Title: "Test", UniverseID: &uOther.ID}); err == nil {
		t.Fatal("expected non-owned universe_id to fail")
	}

	// Owned universe + sanitized pen_name accepted
	pen := "  Raka\u202e Writes  "
	created, err := svc.Create(10, CreateSeriesInput{
		Title:      "Cerita Satu",
		UniverseID: &uOwned.ID,
		PenName:    &pen,
	})
	if err != nil {
		t.Fatalf("Create failed: %v", err)
	}
	if created.UniverseID == nil || *created.UniverseID != uOwned.ID {
		t.Fatalf("expected universe_id=%d, got %v", uOwned.ID, created.UniverseID)
	}
	if created.PenName != "Raka Writes" {
		t.Fatalf("expected sanitized pen_name 'Raka Writes', got %q", created.PenName)
	}

	// Create a second series without universe and verify ListByAuthorInUniverse filters cleanly
	if _, err := svc.Create(10, CreateSeriesInput{Title: "Cerita Standalone"}); err != nil {
		t.Fatalf("Create standalone failed: %v", err)
	}
	inUniv, total, err := svc.(SeriesUniverseLister).ListByAuthorInUniverse(10, &uOwned.ID, 1, 20)
	if err != nil || total != 1 || len(inUniv) != 1 || inUniv[0].ID != created.ID {
		t.Fatalf("expected 1 series in universe %d, got total=%d len=%d err=%v", uOwned.ID, total, len(inUniv), err)
	}

	// Update detaching universe via UniverseIDSet=true, UniverseID=nil
	newPen := "Pena Baru"
	updated, err := svc.Update(created.ID, 10, UpdateSeriesInput{
		UniverseIDSet: true,
		UniverseID:    nil,
		PenName:       &newPen,
	})
	if err != nil {
		t.Fatalf("Update failed: %v", err)
	}
	if updated.UniverseID != nil || updated.PenName != "Pena Baru" {
		t.Fatalf("expected detached universe and updated pen_name, got uid=%v pen=%q", updated.UniverseID, updated.PenName)
	}
}
