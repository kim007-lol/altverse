package services

import (
	"context"
	"encoding/json"
	"errors"
	"testing"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/repositories"
)

type multiFakeSeriesRepo struct {
	epFakeSeriesRepo
	byID map[uint64]*models.Series
}

func (m *multiFakeSeriesRepo) FindByID(id uint64) (*models.Series, error) {
	if s, ok := m.byID[id]; ok {
		return s, nil
	}
	return nil, errors.New("not found")
}

func (m *multiFakeSeriesRepo) FindByAuthorID(authorID uint64, _, _ int) ([]models.Series, int64, error) {
	var out []models.Series
	for _, s := range m.byID {
		if s.AuthorID == authorID {
			out = append(out, *s)
		}
	}
	return out, int64(len(out)), nil
}

func TestUnifiedCastConversionRoundtripLossless(t *testing.T) {
	fullName := "Kaluna Anwesha"
	handle := "kaluna.a"
	avatar := "avatars/kalu.webp"
	role := "Protagonis"
	orig := models.ClassicCharacter{
		CharKey:        "c_kalu",
		DisplayName:    "Kalu",
		FullName:       &fullName,
		Handle:         &handle,
		AvatarR2Key:    &avatar,
		AvatarColor:    "#D97706",
		RoleTag:        &role,
		VerifiedTier:   "blue",
		IsProtagonist:  true,
		Gender:         "female",
		DefaultTheme:   "dark",
		ContactAliases: json.RawMessage(`{"c_aru":"Bu Kaluna"}`),
	}

	mod := ClassicCharacterToModernCharacter(orig)
	if mod["id"] != "c_kalu" || mod["name"] != "Kalu" || mod["full_name"] != "Kaluna Anwesha" ||
		mod["handle"] != "kaluna.a" || mod["avatar_url"] != "avatars/kalu.webp" ||
		mod["color"] != "#D97706" || mod["role"] != "Protagonis" ||
		mod["is_owner"] != true || mod["gender"] != "female" ||
		mod["default_theme"] != "dark" || mod["verified_tier"] != "blue" {
		t.Fatalf("ClassicCharacterToModernCharacter mismatch: %+v", mod)
	}

	back := ModernCharacterToClassicInput(mod)
	if back.CharKey != "c_kalu" || back.DisplayName != "Kalu" ||
		back.FullName == nil || *back.FullName != "Kaluna Anwesha" ||
		back.Handle == nil || *back.Handle != "kaluna.a" ||
		back.AvatarR2Key == nil || *back.AvatarR2Key != "avatars/kalu.webp" ||
		back.AvatarColor != "#D97706" || back.RoleTag == nil || *back.RoleTag != "Protagonis" ||
		!back.IsProtagonist || back.Gender != "female" || back.DefaultTheme != "dark" || back.VerifiedTier != "blue" {
		t.Fatalf("ModernCharacterToClassicInput roundtrip loss: %+v", back)
	}
	var aliases map[string]string
	if err := json.Unmarshal(back.ContactAliases, &aliases); err != nil || aliases["c_aru"] != "Bu Kaluna" {
		t.Fatalf("contact_aliases lost in roundtrip: %s", string(back.ContactAliases))
	}
}

func TestUnifiedCastNonDestructiveMerges(t *testing.T) {
	existingClassic := []models.ClassicCharacter{
		{CharKey: "c_jeno", DisplayName: "Jeno Existing"},
	}
	incomingClassic := []ClassicCharacterInput{
		{CharKey: "c_jeno", DisplayName: "Jeno Overwrite Attempt"},
		{CharKey: "c_jaemin", DisplayName: "Jaemin"},
		{CharKey: "c_jaemin", DisplayName: "Jaemin Duplicate"},
	}
	toUpsert, skipped := MergeClassicCharactersNonDestructive(existingClassic, incomingClassic)
	if len(toUpsert) != 1 || toUpsert[0].CharKey != "c_jaemin" || skipped != 2 {
		t.Fatalf("unexpected classic merge: toUpsert=%+v skipped=%d", toUpsert, skipped)
	}

	existingModern := []map[string]interface{}{
		{"id": "c_jeno", "name": "Jeno Existing", "custom_field": "keep"},
	}
	incomingModern := []map[string]interface{}{
		{"id": "c_jeno", "name": "Jeno New"},
		{"id": "c_renjun", "name": "Renjun"},
	}
	merged, added := MergeModernCharactersNonDestructive(existingModern, incomingModern)
	if added != 1 || len(merged) != 2 {
		t.Fatalf("unexpected modern merge: len=%d added=%d", len(merged), added)
	}
	if merged[0]["name"] != "Jeno Existing" || merged[0]["custom_field"] != "keep" {
		t.Fatalf("existing modern character was mutated: %+v", merged[0])
	}
	if merged[1]["id"] != "c_renjun" {
		t.Fatalf("expected c_renjun appended, got %+v", merged[1])
	}
}

func TestUnifiedCastImportEndpointsAndOwnership(t *testing.T) {
	ctx := context.Background()
	uRepo := repositories.NewInMemoryUniverseRepository()
	cRepo := repositories.NewInMemoryClassicStudioRepository()

	u1, _ := uRepo.Create(ctx, &models.Universe{AuthorID: 10, Name: "Shared World"})
	uOther, _ := uRepo.Create(ctx, &models.Universe{AuthorID: 99, Name: "Stranger World"})

	_, _ = uRepo.UpsertCharacter(ctx, &models.UniverseCharacter{
		UniverseID:  u1.ID,
		CharKey:     "c_naka",
		DisplayName: "Naka",
		AvatarColor: "#D97706",
	})
	_, _ = uRepo.UpsertCharacter(ctx, &models.UniverseCharacter{
		UniverseID:  u1.ID,
		CharKey:     "c_raka",
		DisplayName: "Raka",
		AvatarColor: "#38BDF8",
	})
	_, _ = uRepo.UpsertCharacter(ctx, &models.UniverseCharacter{
		UniverseID:  uOther.ID,
		CharKey:     "c_secret",
		DisplayName: "Secret",
		AvatarColor: "#000000",
	})

	// Seed existing character in classic target series 100
	_, _, _ = cRepo.UpsertCharacter(ctx, &models.ClassicCharacter{
		SeriesID:    100,
		CharKey:     "c_naka",
		DisplayName: "Naka Original",
		AvatarColor: "#111111",
	})

	modCharsJSON := `[{"id":"c_sena","name":"Sena","color":"#EF4444","is_owner":true}]`
	sRepo := &multiFakeSeriesRepo{
		byID: map[uint64]*models.Series{
			100: {ID: 100, AuthorID: 10, Title: "Classic Series", AuType: "classic"},
			200: {ID: 200, AuthorID: 10, Title: "Modern Series", AuType: "modern", Characters: &modCharsJSON},
			300: {ID: 300, AuthorID: 99, Title: "Stranger Series", AuType: "classic"},
		},
	}

	svc := NewUnifiedCastService(uRepo, sRepo, cRepo, nil)

	// 1. Cross-author universe import must fail with 403
	_, err := svc.ImportClassicCharacters(ctx, 100, 10, ImportCastInput{
		SourceType: "universe",
		SourceID:   uOther.ID,
	})
	if err == nil {
		t.Fatal("expected forbidden for non-owned source universe")
	}
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) || appErr.Code != 403 {
		t.Fatalf("expected 403, got %v", err)
	}

	// 2. Import from owned universe into classic series: skips existing c_naka, imports c_raka
	res, err := svc.ImportClassicCharacters(ctx, 100, 10, ImportCastInput{
		SourceType: "universe",
		SourceID:   u1.ID,
	})
	if err != nil {
		t.Fatalf("ImportClassicCharacters failed: %v", err)
	}
	if res.ImportedCount != 1 || res.SkippedCount != 1 || len(res.Characters) != 2 {
		t.Fatalf("unexpected import result: imported=%d skipped=%d len=%d", res.ImportedCount, res.SkippedCount, len(res.Characters))
	}
	for _, ch := range res.Characters {
		if ch.CharKey == "c_naka" && ch.DisplayName != "Naka Original" {
			t.Fatalf("existing c_naka was overwritten: %+v", ch)
		}
	}

	// 3. Import from modern series into classic series
	resFromMod, err := svc.ImportClassicCharacters(ctx, 100, 10, ImportCastInput{
		SourceType: "series",
		SourceID:   200,
	})
	if err != nil {
		t.Fatalf("ImportClassicCharacters from modern failed: %v", err)
	}
	if resFromMod.ImportedCount != 1 || len(resFromMod.Characters) != 3 {
		t.Fatalf("expected c_sena imported into classic series, got %+v", resFromMod)
	}

	// 4. Import from universe into modern series non-destructively
	modRes, err := svc.ImportModernCharacters(ctx, 200, 10, ImportModernCastInput{
		SourceType: "universe",
		SourceID:   u1.ID,
		ExistingCharacters: []map[string]interface{}{
			{"id": "c_sena", "name": "Sena"},
			{"id": "c_naka", "name": "Naka Custom"},
		},
	})
	if err != nil {
		t.Fatalf("ImportModernCharacters failed: %v", err)
	}
	if modRes.ImportedCount != 1 || modRes.SkippedCount != 1 || len(modRes.Characters) != 3 {
		t.Fatalf("unexpected modern import result: %+v", modRes)
	}

	// 5. ListCastSources returns both universes and series with counts
	sources, err := svc.ListCastSources(ctx, 10)
	if err != nil {
		t.Fatalf("ListCastSources failed: %v", err)
	}
	if len(sources.Universes) != 1 || len(sources.Series) != 2 {
		t.Fatalf("unexpected cast sources: universes=%d series=%d", len(sources.Universes), len(sources.Series))
	}
}
