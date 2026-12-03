package services

import (
	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/platformsettings"
	"context"
	"strings"
)

func ExternalEpisodeReadable(ep *models.Episode) bool {
	if ep == nil {
		return false
	}
	if !ep.IsExternalLink() {
		return true
	}
	if !ep.ExternalApproved() {
		return false
	}
	target, err := NormalizeExternalURL(*ep.ExternalURL)
	if err != nil {
		return false
	}
	settings := platformsettings.Current()
	if !settings.ExternalAllowCustomDomains && !platformsettings.ExternalDomainMatches(target.Hostname(), settings.ExternalTrustedDomains) {
		return false
	}
	return !platformsettings.ExternalDomainMatches(target.Hostname(), settings.ExternalBlockedDomains) && !platformsettings.ExternalDomainMatches(target.Hostname(), settings.ExternalShortenerDomains)
}

type ExternalEpisodeService interface {
	CheckExternalURL(context.Context, uint64, uint64, string) (*ExternalLinkResult, error)
}
type ExternalLinkCheckerWirer interface{ SetExternalLinkChecker(ExternalLinkChecker) }
type externalDuplicateFinder interface {
	HasOtherAuthorExternalURL(string, uint64, uint64) (bool, error)
}

func (s *episodeService) SetExternalLinkChecker(checker ExternalLinkChecker) {
	s.externalChecker = checker
}
func (s *episodeService) CheckExternalURL(ctx context.Context, authorID, excludeID uint64, raw string) (*ExternalLinkResult, error) {
	checker := s.externalChecker
	if checker == nil {
		checker = NewExternalLinkValidator()
	}
	result, err := checker.Check(ctx, raw)
	if err != nil {
		return nil, err
	}
	// A hosting reputation is not content approval; every new source is reviewed.
	result.ReviewStatus = "pending_review"
	finder, ok := s.episodeRepo.(externalDuplicateFinder)
	if !ok {
		return nil, errorhandler.NewServiceUnavailable("Pemeriksaan duplikat tautan belum tersedia. Coba lagi.")
	}
	duplicate, err := finder.HasOtherAuthorExternalURL(result.NormalizedURL, authorID, excludeID)
	if err != nil {
		return nil, errorhandler.NewServiceUnavailable("Duplikat tautan belum dapat diperiksa. Coba lagi.")
	}
	if duplicate {
		result.ReviewReason = "Tautan juga digunakan author lain. Admin perlu memeriksa sumber dan kepemilikan; akun tidak diblokir otomatis."
	}
	return result, nil
}
func (s *episodeService) prepareExternalEpisode(ep *models.Episode, series *models.Series, authorID uint64, source *string, raw *string) (bool, error) {
	mode := ep.ModernSourceType
	if mode == "" {
		mode = "studio"
	}
	if source != nil {
		mode = strings.TrimSpace(*source)
	}
	if mode != "studio" && mode != "external_link" {
		return false, errorhandler.NewValidation("Pilih Modern Studio atau tautan eksternal.")
	}
	if series.AuType != "modern" && (mode != "studio" || raw != nil) {
		return false, errorhandler.NewValidation("Tautan eksternal hanya tersedia untuk seri AU Modern.")
	}
	if mode == "studio" {
		if raw != nil && strings.TrimSpace(*raw) != "" {
			return false, errorhandler.NewValidation("Pilih mode tautan eksternal sebelum menempel tautan cerita.")
		}
		changed := ep.IsExternalLink()
		ep.ModernSourceType = "studio"
		ep.ExternalURL = nil
		ep.ExternalURLNormalized = nil
		ep.ExternalEmbeddable = false
		ep.ExternalReviewStatus = "approved"
		ep.ExternalReviewReason = nil
		if changed {
			ep.ExternalRevision++
			ep.Status = "draft"
		}
		return changed, nil
	}
	target := ""
	if ep.ExternalURL != nil {
		target = *ep.ExternalURL
	}
	if raw != nil {
		target = strings.TrimSpace(*raw)
	}
	if target == "" {
		return false, errorhandler.NewValidation("Tempel tautan HTTPS publik cerita terlebih dahulu.")
	}
	if ep.IsExternalLink() && ep.ExternalURL != nil && target == *ep.ExternalURL {
		return false, nil
	}
	result, err := s.CheckExternalURL(context.Background(), authorID, ep.ID, target)
	if err != nil {
		return false, err
	}
	ep.ModernSourceType = "external_link"
	navigation := result.URL
	if navigation == "" {
		navigation = result.NormalizedURL
	}
	ep.ExternalURL = &navigation
	ep.ExternalURLNormalized = &result.NormalizedURL
	ep.ExternalEmbeddable = result.Embeddable
	ep.ExternalReviewStatus = "pending_review"
	ep.ExternalReviewReason = emptyToNil(result.ReviewReason)
	ep.ExternalRevision++
	ep.Status = "draft"
	return true, nil
}
func externalEpisodeFields(ep *models.Episode, expected int64) map[string]interface{} {
	return map[string]interface{}{"modern_source_type": ep.ModernSourceType, "external_url": ep.ExternalURL, "external_url_normalized": ep.ExternalURLNormalized, "external_embeddable": ep.ExternalEmbeddable, "external_review_status": ep.ExternalReviewStatus, "external_review_reason": ep.ExternalReviewReason, "external_revision": ep.ExternalRevision, "status": ep.Status, "_external_expected_revision": expected}
}
