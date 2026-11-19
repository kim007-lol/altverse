package services

import (
	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"context"
	"errors"
	"strings"
	"testing"
)

type externalCheckerFunc func(context.Context, string) (*ExternalLinkResult, error)

func (f externalCheckerFunc) Check(ctx context.Context, raw string) (*ExternalLinkResult, error) {
	return f(ctx, raw)
}

type externalEpisodeRepoFake struct {
	*epFakeEpisodeRepo
	duplicate bool
	last      map[string]interface{}
}

func (f *externalEpisodeRepoFake) HasOtherAuthorExternalURL(string, uint64, uint64) (bool, error) {
	return f.duplicate, nil
}
func (f *externalEpisodeRepoFake) UpdateFields(id, seriesID uint64, fields map[string]interface{}, pages []models.Page) error {
	f.last = fields
	if err := f.epFakeEpisodeRepo.UpdateFields(id, seriesID, fields, pages); err != nil {
		return err
	}
	ep := f.eps[id]
	if v, ok := fields["modern_source_type"].(string); ok {
		ep.ModernSourceType = v
		ep.ExternalURL, _ = fields["external_url"].(*string)
		ep.ExternalURLNormalized, _ = fields["external_url_normalized"].(*string)
		ep.ExternalReviewReason, _ = fields["external_review_reason"].(*string)
		ep.ExternalReviewStatus, _ = fields["external_review_status"].(string)
		ep.ExternalEmbeddable, _ = fields["external_embeddable"].(bool)
		ep.ExternalRevision, _ = fields["external_revision"].(int64)
	}
	return nil
}
func newExternalEpisodeFixture() (*episodeService, *externalEpisodeRepoFake, *models.Series) {
	repo := &externalEpisodeRepoFake{epFakeEpisodeRepo: &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{}}}
	series := &models.Series{ID: 5, AuthorID: 42, AuType: "modern", Status: "published"}
	svc := NewEpisodeService(repo, &epFakeSeriesRepo{series: series}, nil, nil).(*episodeService)
	svc.SetExternalLinkChecker(externalCheckerFunc(func(_ context.Context, raw string) (*ExternalLinkResult, error) {
		u, err := NormalizeExternalURL(raw)
		if err != nil {
			return nil, err
		}
		return &ExternalLinkResult{NormalizedURL: u.String(), Domain: u.Hostname(), ReviewStatus: "approved", TrustTier: "trusted", Embeddable: true, ReviewReason: "Isi perlu diperiksa."}, nil
	}))
	return svc, repo, series
}
func TestExternalEpisodeCreateRetainsModernQuotaAndNeedsReview(t *testing.T) {
	svc, repo, _ := newExternalEpisodeFixture()
	raw := "https://story.pages.dev/one"
	music := "music/song.mp3"
	ep, err := svc.Create(5, 42, CreateEpisodeInput{Title: "External", ModernSourceType: "external_link", ExternalURL: &raw, MusicPath: &music, PriceCoins: 10})
	if err != nil {
		t.Fatal(err)
	}
	if !ep.IsExternalLink() || ep.ExternalReviewStatus != "pending_review" || ep.ExternalRevision != 1 || ep.Status != "draft" || ep.AuScript != nil || ep.MusicURL == nil {
		t.Fatalf("%+v", ep)
	}
	if repo.modernQuotaFree == nil || !*repo.modernQuotaFree {
		t.Fatal("external skipped atomic Modern quota")
	}
	if err := svc.Publish(ep.ID, 42); err == nil {
		t.Fatal("pending external published")
	}
	repo.eps[ep.ID].ExternalReviewStatus = "approved"
	if err := svc.Publish(ep.ID, 42); err != nil {
		t.Fatalf("approved source should satisfy content guard: %v", err)
	}
	if _, err := svc.GetModernStudio(ep.ID, 42); err == nil {
		t.Fatal("native studio opened external episode")
	}
}
func TestExternalSourceChangeWithdrawsPublishedApprovalAndIsRevisionGuarded(t *testing.T) {
	svc, repo, _ := newExternalEpisodeFixture()
	old := "https://story.pages.dev/old"
	newURL := "https://story.pages.dev/new"
	repo.eps[11] = &models.Episode{ID: 11, SeriesID: 5, ModernSourceType: "external_link", ExternalURL: &old, ExternalURLNormalized: &old, ExternalReviewStatus: "approved", ExternalRevision: 7, Status: "published"}
	updated, err := svc.Update(11, 42, UpdateEpisodeInput{ExternalURL: &newURL})
	if err != nil {
		t.Fatal(err)
	}
	if updated.ExternalReviewStatus != "pending_review" || updated.Status != "draft" || updated.ExternalRevision != 8 || *updated.ExternalURL != newURL || repo.last["_external_expected_revision"] != int64(7) {
		t.Fatalf("%+v fields%v", updated, repo.last)
	}
	stale := int64(7)
	if _, err := svc.Update(11, 42, UpdateEpisodeInput{ExpectedExternalRevision: &stale, ExternalURL: &old}); err == nil {
		t.Fatal("stale editor overwrote new source")
	} else {
		var app *errorhandler.AppError
		if !errors.As(err, &app) || app.Code != 409 {
			t.Fatal(err)
		}
	}
}
func TestExternalDuplicateIsManualReviewNotAutomaticBan(t *testing.T) {
	svc, repo, _ := newExternalEpisodeFixture()
	repo.duplicate = true
	result, err := svc.CheckExternalURL(context.Background(), 42, 0, "https://story.pages.dev/one")
	if err != nil || result.ReviewStatus != "pending_review" || !strings.Contains(result.ReviewReason, "author lain") {
		t.Fatalf("%+v %v", result, err)
	}
}
func TestExternalModeOnlyModernAndNativeSwitchClearsSource(t *testing.T) {
	svc, repo, series := newExternalEpisodeFixture()
	series.AuType = "classic"
	raw := "https://story.pages.dev/one"
	if _, err := svc.Create(5, 42, CreateEpisodeInput{Title: "Classic", ModernSourceType: "external_link", ExternalURL: &raw}); err == nil {
		t.Fatal("Classic accepted external")
	}
	series.AuType = "modern"
	repo.eps[11] = &models.Episode{ID: 11, SeriesID: 5, ModernSourceType: "external_link", ExternalURL: &raw, ExternalURLNormalized: &raw, ExternalReviewStatus: "approved", ExternalRevision: 1, Status: "published"}
	studio := "studio"
	ep, err := svc.Update(11, 42, UpdateEpisodeInput{ModernSourceType: &studio})
	if err != nil {
		t.Fatal(err)
	}
	if ep.IsExternalLink() || ep.ExternalURL != nil || ep.ExternalURLNormalized != nil || ep.Status != "draft" || ep.ExternalRevision != 2 {
		t.Fatalf("%+v", ep)
	}
}
