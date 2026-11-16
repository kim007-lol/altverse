package services

import (
	"errors"
	"strings"
	"testing"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/repositories"
)

type secFakeSeriesRepo struct {
	repositories.SeriesRepository
	series *models.Series
}

func (f *secFakeSeriesRepo) FindByID(id uint64) (*models.Series, error) {
	if f.series == nil || f.series.ID != id {
		return nil, errors.New("not found")
	}
	copied := *f.series
	return &copied, nil
}

func (f *secFakeSeriesRepo) FindBySlug(slug string) (*models.Series, error) {
	if f.series != nil && f.series.Slug == slug {
		copied := *f.series
		return &copied, nil
	}
	return nil, errors.New("not found")
}

func (f *secFakeSeriesRepo) Create(s *models.Series) error {
	s.ID = 99
	f.series = s
	return nil
}

func (f *secFakeSeriesRepo) Update(s *models.Series) error {
	f.series = s
	return nil
}

func TestEpisodeCreateAndUpdateRejectsUnsafeMediaURLs(t *testing.T) {
	epRepo := &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{
		11: {ID: 11, SeriesID: 5, Title: "Ep 1", Status: "draft"},
	}}
	seriesRepo := &epFakeSeriesRepo{series: &models.Series{
		ID:       5,
		AuthorID: 42,
		AuType:   "classic",
		Status:   "ongoing",
	}}
	svc := NewEpisodeService(epRepo, seriesRepo, nil, nil)

	_, err := svc.Create(5, 42, CreateEpisodeInput{
		Title:     "Bad Page",
		ImageURLs: []string{"javascript:alert(1)"},
	})
	if err == nil {
		t.Fatal("Create must reject javascript: in ImageURLs")
	}

	badMusic := "data:image/svg+xml,<svg onload=alert(1)>"
	if _, err := svc.Update(11, 42, UpdateEpisodeInput{MusicPath: &badMusic}); err == nil {
		t.Fatal("Update must reject unsafe MusicPath")
	}
}

func TestClassicEpisodeAuScriptMustBeValidJSON(t *testing.T) {
	epRepo := &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{
		11: {ID: 11, SeriesID: 5, Title: "Ep 1", Status: "draft"},
	}}
	seriesRepo := &epFakeSeriesRepo{series: &models.Series{
		ID:       5,
		AuthorID: 42,
		AuType:   "classic",
		Status:   "ongoing",
	}}
	svc := NewEpisodeService(epRepo, seriesRepo, nil, nil)

	badJSON := "{not valid json"
	_, err := svc.Create(5, 42, CreateEpisodeInput{
		Title:    "Classic Ep",
		AuScript: &badJSON,
	})
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) || appErr.Code != 422 {
		t.Fatalf("Create on classic series must reject malformed JSON AuScript with 422, got err=%v", err)
	}
}

func TestVerifySeriesPasscodeRejectsDraftAndOverlongPin(t *testing.T) {
	cfg := `{"passcode":"1234"}`
	epRepo := &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{}}

	draftRepo := &epFakeSeriesRepo{series: &models.Series{
		ID:          5,
		AuthorID:    42,
		AuType:      "modern",
		Status:      "draft",
		PhoneConfig: &cfg,
	}}
	svcDraft := NewEpisodeService(epRepo, draftRepo, nil, nil)
	if ok, err := svcDraft.VerifySeriesPasscode(5, "1234"); ok || err == nil {
		t.Fatalf("draft series passcode check must fail cleanly, got ok=%v err=%v", ok, err)
	}

	pubRepo := &epFakeSeriesRepo{series: &models.Series{
		ID:          6,
		AuthorID:    42,
		AuType:      "modern",
		Status:      "ongoing",
		PhoneConfig: &cfg,
	}}
	svcPub := NewEpisodeService(epRepo, pubRepo, nil, nil)
	overlong := strings.Repeat("1", 40)
	ok, err := svcPub.VerifySeriesPasscode(6, overlong)
	if ok {
		t.Fatal("overlong pin must not succeed")
	}
	var appErr *errorhandler.AppError
	if err != nil && !errors.As(err, &appErr) {
		t.Fatalf("expected AppError or nil false, got %v", err)
	}
}

func TestSeriesServiceRejectsUnsafeMediaURLsAndMalformedCharacters(t *testing.T) {
	repo := &secFakeSeriesRepo{}
	svc := NewSeriesService(repo)

	badCover := "javascript:alert(1)"
	if _, err := svc.Create(7, CreateSeriesInput{
		Title:    "Seri Uji",
		CoverURL: &badCover,
	}); err == nil {
		t.Fatal("Series Create must reject dangerous CoverURL")
	}

	badChars := "{broken-json"
	if _, err := svc.Create(7, CreateSeriesInput{
		Title:      "Seri Uji",
		Characters: &badChars,
	}); err == nil {
		t.Fatal("Series Create must reject invalid JSON Characters")
	}

	validCover := "/api/v1/images/covers/ok.webp"
	repo.series = &models.Series{ID: 8, AuthorID: 7, Title: "Seri Uji", Status: "draft"}
	badBanner := "r2://proofs/leak.png"
	if _, err := svc.Update(8, 7, UpdateSeriesInput{
		CoverURL:  &validCover,
		BannerURL: &badBanner,
	}); err == nil {
		t.Fatal("Series Update must reject protected proofs/ BannerURL")
	}
}

func TestHydrationStripsUnresolvedR2PointersOnFailure(t *testing.T) {
	rawPtr := `{"r2_key":"au-modern/episodes/secret.json","public_url":"https://cdn.example/au-modern/episodes/secret.json"}`
	phonePtr := `{"r2_key":"au-modern/series/phone.json","public_url":"https://cdn.example/au-modern/series/phone.json"}`
	charsPtr := `r2://au-modern/series/chars.json`

	epRepo := &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{
		21: {ID: 21, SeriesID: 9, Title: "Ep R2", Status: "published", AuScript: &rawPtr},
	}}
	seriesRepo := &epFakeSeriesRepo{series: &models.Series{
		ID:          9,
		AuthorID:    42,
		AuType:      "modern",
		Status:      "ongoing",
		PhoneConfig: &phonePtr,
		Characters:  &charsPtr,
	}}
	// Without storage configured (or on R2 failure), raw R2 pointer strings must NEVER leak
	epSvc := NewEpisodeService(epRepo, seriesRepo, nil, nil)
	ep, err := epSvc.GetByID(21)
	if err != nil {
		t.Fatalf("GetByID failed: %v", err)
	}
	if ep.AuScript != nil && *ep.AuScript != "" {
		t.Fatalf("expected unresolved R2 pointer to be stripped from ep.AuScript, got: %s", *ep.AuScript)
	}

	s, err := epSvc.GetSeriesByID(9)
	if err != nil {
		t.Fatalf("GetSeriesByID failed: %v", err)
	}
	if s.PhoneConfig != nil && *s.PhoneConfig != "" {
		t.Fatalf("expected unresolved R2 pointer to be stripped from series.PhoneConfig, got: %s", *s.PhoneConfig)
	}
	if s.Characters != nil && *s.Characters != "" {
		t.Fatalf("expected unresolved R2 pointer to be stripped from series.Characters, got: %s", *s.Characters)
	}
}

func TestVerifySeriesPasscodeLocksOutAfterRepeatedFailures(t *testing.T) {
	ResetSeriesPasscodeLockoutForTest()
	defer ResetSeriesPasscodeLockoutForTest()

	cfg := `{"passcode":"9876"}`
	epRepo := &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{}}
	pubRepo := &epFakeSeriesRepo{series: &models.Series{
		ID:          77,
		AuthorID:    42,
		AuType:      "modern",
		Status:      "ongoing",
		PhoneConfig: &cfg,
	}}
	svc := NewEpisodeService(epRepo, pubRepo, nil, nil)

	for i := 0; i < 10; i++ {
		ok, err := svc.VerifySeriesPasscode(77, "0000")
		if ok || err != nil {
			t.Fatalf("attempt %d: expected ok=false err=nil, got ok=%v err=%v", i+1, ok, err)
		}
	}

	// 11th attempt must be locked out with 429 even if PIN is right
	ok, err := svc.VerifySeriesPasscode(77, "9876")
	if ok || err == nil {
		t.Fatalf("expected per-series brute-force lockout error on 11th attempt, got ok=%v err=%v", ok, err)
	}
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) || appErr.Code != 429 {
		t.Fatalf("expected 429 TooManyRequests AppError, got %v", err)
	}
}

func strPtr(s string) *string {
	return &s
}

func TestSeriesServiceEnforcesSecondChatAppProQuota(t *testing.T) {
	repo := &secFakeSeriesRepo{
		series: &models.Series{
			ID:       15,
			AuthorID: 7,
			Title:    "Modern Free",
			AuType:   "modern",
			Status:   "draft",
			Author:   models.User{ID: 7},
		},
	}
	svc := NewSeriesService(repo)
	twoChats := `{"chat_app":"whatsapp","secondary_chat_app":"line"}`
	if _, err := svc.Update(15, 7, UpdateSeriesInput{
		AuType:      strPtr("modern"),
		PhoneConfig: &twoChats,
	}); err == nil {
		t.Fatal("expected Free Author to be rejected when setting secondary_chat_app")
	}
}

