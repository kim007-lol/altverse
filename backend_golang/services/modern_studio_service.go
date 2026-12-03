package services

import (
	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/modernau"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
	"context"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"
)

type modernDocumentStore interface {
	StoreAuDocument(context.Context, string, string, string, media.Policy) (string, string, error)
	ResolveAuDocument(context.Context, string) (string, error)
}
type ModernStudioView struct {
	Document          modernau.Document `json:"document"`
	Revision          int64             `json:"revision"`
	PublishedRevision int64             `json:"published_revision"`
}
type ModernStudioService interface {
	GetModernStudio(id, authorID uint64) (*ModernStudioView, error)
	SaveModernStudio(id, authorID uint64, raw json.RawMessage, expected int64) (*ModernStudioView, error)
	PublishedModern(ep *models.Episode) (modernau.Document, error)
	VerifyEpisodePasscode(seriesID, episodeID uint64, pin string) (bool, error)
}

// ModernPublishedPasscodeService verifies and returns one immutable published
// snapshot, so publishing a new revision cannot change content between the PIN
// check and the reader response.
type ModernPublishedPasscodeService interface {
	VerifyPublishedModernPasscode(ep *models.Episode, pin string) (modernau.Document, bool, error)
}

func (s *episodeService) modernOwned(id, authorID uint64) (*models.Episode, *models.Series, error) {
	ep, err := s.episodeRepo.FindByID(id)
	if err != nil {
		return nil, nil, errorhandler.NewNotFound("Episode tidak ditemukan.")
	}
	series, err := s.seriesRepo.FindByID(ep.SeriesID)
	if err != nil || series.AuthorID != authorID {
		return nil, nil, errorhandler.NewForbidden("")
	}
	if series.AuType != "modern" {
		return nil, nil, errorhandler.NewValidation("Studio ini hanya untuk AU Modern.")
	}
	if ep.IsExternalLink() {
		return nil, nil, errorhandler.NewValidation("Episode ini memakai tautan eksternal. Edit melalui pengaturan episode, atau pilih Modern Studio terlebih dahulu.")
	}
	return ep, series, nil
}
func (s *episodeService) resolveModern(raw *string) (string, error) {
	if raw == nil || strings.TrimSpace(*raw) == "" {
		return "{}", nil
	}
	if !r2.IsR2Ref(*raw) {
		return *raw, nil
	}
	if s.modernStorage == nil {
		return "", errorhandler.NewServiceUnavailable("Penyimpanan dokumen belum tersedia.")
	}
	resolved, err := s.modernStorage.ResolveAuDocument(context.Background(), *raw)
	if err != nil || strings.TrimSpace(resolved) == "" || r2.IsR2Ref(resolved) {
		return "", errorhandler.NewServiceUnavailable("Dokumen studio belum bisa dimuat. Silakan coba lagi.")
	}
	return resolved, nil
}
func (s *episodeService) decodeModern(ref *string) (modernau.Document, error) {
	raw, err := s.resolveModern(ref)
	if err != nil {
		return nil, err
	}
	return modernau.NormalizeDocument(json.RawMessage(raw))
}
func (s *episodeService) legacyModern(series *models.Series, ep *models.Episode) (modernau.Document, error) {
	phone, err := s.resolveModern(series.PhoneConfig)
	if err != nil {
		return nil, err
	}
	script, err := s.resolveModern(ep.AuScript)
	if err != nil {
		return nil, err
	}
	var phoneObject map[string]any
	if json.Unmarshal([]byte(phone), &phoneObject) != nil || phoneObject == nil {
		return nil, errorhandler.NewValidation("Konfigurasi ponsel tidak terbaca.")
	}
	if _, exists := phoneObject["characters"]; !exists && series.Characters != nil {
		characters, e := s.resolveModern(series.Characters)
		if e != nil {
			return nil, e
		}
		var cast any
		if json.Unmarshal([]byte(characters), &cast) != nil {
			return nil, errorhandler.NewValidation("Karakter tidak terbaca.")
		}
		phoneObject["characters"] = cast
	}
	pb, _ := json.Marshal(phoneObject)
	envelope, _ := json.Marshal(modernau.Document{"format_version": json.RawMessage("2"), "phone": pb, "script": json.RawMessage(script)})
	return modernau.NormalizeDocument(envelope)
}
func (s *episodeService) GetModernStudio(id, authorID uint64) (*ModernStudioView, error) {
	ep, series, err := s.modernOwned(id, authorID)
	if err != nil {
		return nil, err
	}
	var doc modernau.Document
	if ep.ModernDraft != nil {
		doc, err = s.decodeModern(ep.ModernDraft)
	} else if ep.ModernPublished != nil {
		doc, err = s.decodeModern(ep.ModernPublished)
	} else {
		doc, err = s.legacyModern(series, ep)
	}
	if err != nil {
		return nil, err
	}
	return &ModernStudioView{Document: doc, Revision: ep.ModernRevision, PublishedRevision: ep.ModernPublishedRevision}, nil
}
func (s *episodeService) storeModern(id uint64, doc modernau.Document) (string, error) {
	if s.modernStorage == nil {
		return "", errorhandler.NewServiceUnavailable("Penyimpanan R2 belum tersedia. Draf belum disimpan.")
	}
	raw, err := json.Marshal(doc)
	if err != nil {
		return "", errorhandler.NewValidation("Dokumen studio tidak valid.")
	}
	ref, _, err := s.modernStorage.StoreAuDocument(context.Background(), "au-modern/studio", fmt.Sprintf("episode-%d", id), string(raw), platformsettings.Current().Media())
	if err != nil || !r2.IsR2Ref(ref) {
		return "", errorhandler.NewServiceUnavailable("Draf belum berhasil disimpan di R2. Silakan coba lagi.")
	}
	return ref, nil
}
func (s *episodeService) validateModernDocument(series *models.Series, doc modernau.Document) error {
	if err := modernau.Validate(string(doc["phone"]), modernau.KindPhone); err != nil {
		return modernFieldError(err, "phone", "Pengaturan ponsel belum siap diterbitkan")
	}
	if err := modernau.ValidatePublishScript(string(doc["script"])); err != nil {
		return modernFieldError(err, "script", "Alur cerita belum siap diterbitkan")
	}
	phone, script := string(doc["phone"]), string(doc["script"])
	if err := validateModernSeriesQuota(&series.Author, &phone); err != nil {
		return err
	}
	return validateModernQuota(series, &script)
}
func modernRevisionError(err error) error {
	if errors.Is(err, repositories.ErrModernRevisionConflict) {
		conflict := errorhandler.NewConflict("Draf sudah berubah di perangkat lain. Muat ulang sebelum melanjutkan.")
		conflict.Details = map[string]any{"field": "expected_revision", "action": "reload"}
		return conflict
	}
	return errorhandler.NewInternalError("Perubahan studio belum berhasil disimpan.")
}
func (s *episodeService) SaveModernStudio(id, authorID uint64, raw json.RawMessage, expected int64) (*ModernStudioView, error) {
	if expected < 0 {
		return nil, errorhandler.NewValidationWithDetails("Versi draf tidak valid. Muat ulang studio sebelum menyimpan.", map[string]any{"field": "expected_revision"})
	}
	ep, series, err := s.modernOwned(id, authorID)
	if err != nil {
		return nil, err
	}
	if ep.ModernRevision != expected {
		return nil, modernRevisionError(repositories.ErrModernRevisionConflict)
	}
	writer, ok := s.episodeRepo.(repositories.ModernEpisodeRepository)
	if !ok {
		return nil, errorhandler.NewServiceUnavailable("Penyimpanan studio belum tersedia.")
	}
	doc, err := modernau.NormalizeDocument(raw)
	if err != nil {
		return nil, modernFieldError(err, "document", "Draf belum dapat dibaca. Periksa struktur cerita")
	}
	if err = s.validateModernDraft(series, doc); err != nil {
		return nil, err
	}
	var baseline *string
	if ep.Status == "published" && ep.ModernPublished == nil {
		legacy, e := s.legacyModern(series, ep)
		if e != nil {
			return nil, e
		}
		ref, e := s.storeModern(id, legacy)
		if e != nil {
			return nil, e
		}
		baseline = &ref
	}
	draftRef, err := s.storeModern(id, doc)
	if err != nil {
		return nil, err
	}
	// Resolve before the DB commit so storage failures never masquerade as a failed save after commit.
	saved, err := s.decodeModern(&draftRef)
	if err != nil {
		return nil, err
	}
	if err = writer.SaveModernDraft(id, ep.SeriesID, authorID, expected, draftRef, baseline); err != nil {
		return nil, modernRevisionError(err)
	}
	s.invalidateMasterlist(ep.SeriesID)
	return &ModernStudioView{Document: saved, Revision: expected + 1, PublishedRevision: ep.ModernPublishedRevision}, nil
}
func (s *episodeService) publishModern(ep *models.Episode, series *models.Series, authorID uint64) error {
	doc, err := s.decodeModern(ep.ModernDraft)
	if err != nil {
		return err
	}
	if err = s.validateModernDocument(series, doc); err != nil {
		return err
	}
	if scriptSceneCount(string(doc["script"])) == 0 {
		return errorhandler.NewValidation("Isi minimal satu adegan sebelum menerbitkan.")
	}
	writer, ok := s.episodeRepo.(repositories.ModernEpisodeRepository)
	if !ok {
		return errorhandler.NewServiceUnavailable("Penyimpanan studio belum tersedia.")
	}
	if err = writer.PublishModernDraft(ep.ID, ep.SeriesID, authorID, ep.ModernRevision); err != nil {
		return modernRevisionError(err)
	}
	s.invalidateMasterlist(ep.SeriesID)
	if ep.Status != "published" {
		s.notifyNewEpisode(series, ep)
	}
	return nil
}
func (s *episodeService) PublishedModern(ep *models.Episode) (modernau.Document, error) {
	if ep == nil || ep.ModernPublished == nil {
		return nil, nil
	}
	return s.decodeModern(ep.ModernPublished)
}
func (s *episodeService) VerifyEpisodePasscode(seriesID, episodeID uint64, pin string) (bool, error) {
	if len(pin) > 32 {
		return false, errorhandler.NewValidation("Passcode tidak valid.")
	}
	ep, err := s.episodeRepo.FindByID(episodeID)
	if err != nil || ep.SeriesID != seriesID {
		return false, errorhandler.NewNotFound("Episode tidak ditemukan.")
	}
	if ep.ModernPublished == nil {
		return s.VerifySeriesPasscode(seriesID, pin)
	}
	_, matched, err := s.VerifyPublishedModernPasscode(ep, pin)
	return matched, err
}

func (s *episodeService) VerifyPublishedModernPasscode(ep *models.Episode, pin string) (modernau.Document, bool, error) {
	return s.VerifyPublishedModernPasscodeForSubject(ep, pin, "")
}

func (s *episodeService) VerifyPublishedModernPasscodeForSubject(ep *models.Episode, pin, subject string) (modernau.Document, bool, error) {
	if ep == nil || ep.ModernPublished == nil {
		return nil, false, errorhandler.NewNotFound("Dokumen cerita tidak ditemukan.")
	}
	if len(pin) > 32 {
		return nil, false, errorhandler.NewValidation("Passcode tidak valid.")
	}
	now := time.Now()
	scope := seriesPinScope{ep.SeriesID, subject}
	if checkSeriesPinLocked(scope, now) {
		return nil, false, &errorhandler.AppError{Code: 429, Message: "Terlalu banyak percobaan PIN. Silakan tunggu beberapa menit."}
	}
	doc, err := s.PublishedModern(ep)
	if err != nil {
		return nil, false, err
	}
	expected := modernau.Passcode(string(doc["phone"]))
	matched := expected == "" || subtle.ConstantTimeCompare([]byte(strings.TrimSpace(pin)), []byte(expected)) == 1
	recordSeriesPinAttempt(scope, matched, now)
	if !matched {
		return nil, false, nil
	}
	return doc, true, nil
}

type ModernCloneView struct {
	EpisodeID     uint64            `json:"episode_id"`
	SeriesID      uint64            `json:"series_id"`
	EpisodeNumber float64           `json:"episode_number"`
	Studio        *ModernStudioView `json:"studio"`
}
type ModernCloneService interface {
	DuplicateModernStudio(id, authorID uint64, mode, title string) (*ModernCloneView, error)
}

func (s *episodeService) DuplicateModernStudio(id, authorID uint64, mode, title string) (*ModernCloneView, error) {
	if mode != "duplicate" && mode != "continuation" {
		return nil, errorhandler.NewValidation("Mode salinan cerita tidak valid.")
	}
	ep, series, err := s.modernOwned(id, authorID)
	if err != nil {
		return nil, err
	}
	view, err := s.GetModernStudio(id, authorID)
	if err != nil {
		return nil, err
	}
	doc := view.Document
	if mode == "continuation" {
		doc["script"] = json.RawMessage(`{"format_version":2,"flow":{"start":"opening","scenes":[{"id":"opening","type":"chat","title":"Pembuka","messages":[],"next":"ending"},{"id":"ending","type":"ending","title":"Penutup","text":""}]}}`)
	}
	// A new episode has an independent scenario and progress identity.
	var phone map[string]any
	_ = json.Unmarshal(doc["phone"], &phone)
	if meta, ok := phone["meta"].(map[string]any); ok {
		delete(meta, "id")
	}
	delete(phone, "revision")
	doc["phone"], _ = json.Marshal(phone)
	var script map[string]any
	_ = json.Unmarshal(doc["script"], &script)
	delete(script, "revision")
	doc["script"], _ = json.Marshal(script)
	delete(doc, "revision")
	delete(doc, "progress")
	if err = s.validateModernDraft(series, doc); err != nil {
		return nil, err
	}
	title = strings.TrimSpace(title)
	if title == "" {
		if mode == "continuation" {
			title = ep.Title + " - Lanjutan"
		} else {
			title = ep.Title + " - Salinan"
		}
	}
	if len([]rune(title)) > 512 {
		return nil, errorhandler.NewValidation("Judul episode maksimal 512 karakter.")
	}
	writer, ok := s.episodeRepo.(repositories.ModernCloneRepository)
	if !ok {
		return nil, errorhandler.NewServiceUnavailable("Salinan studio belum tersedia.")
	}
	ref, err := s.storeModern(id, doc)
	if err != nil {
		return nil, err
	}
	saved, err := s.decodeModern(&ref)
	if err != nil {
		return nil, err
	}
	clone := &models.Episode{SeriesID: ep.SeriesID, Title: title, Status: "draft", PriceCoins: ep.PriceCoins, ModernDraft: &ref, ModernRevision: 1, AuSchemaVersion: 2, MusicURL: ep.MusicURL, MusicTitle: ep.MusicTitle}
	if err = writer.CreateModernClone(clone, authorID, id, ep.ModernRevision, !series.Author.IsAuthorPro()); err != nil {
		if errors.Is(err, repositories.ErrModernEpisodeQuota) {
			return nil, errorhandler.NewForbidden("Akun gratis dibatasi maksimal 3 episode untuk serial AU Modern. Aktifkan Author Pro untuk episode tanpa batas; lihat paket Author Pro untuk upgrade.")
		}
		return nil, modernRevisionError(err)
	}
	s.invalidateMasterlist(ep.SeriesID)
	return &ModernCloneView{EpisodeID: clone.ID, SeriesID: clone.SeriesID, EpisodeNumber: clone.EpisodeNumber, Studio: &ModernStudioView{Document: saved, Revision: 1, PublishedRevision: 0}}, nil
}

func modernFieldError(err error, field, context string) error {
	var app *errorhandler.AppError
	if errors.As(err, &app) && app.Code == 422 {
		return errorhandler.NewValidationWithDetails(context+". "+app.Message, map[string]any{"field": field, "reason": app.Message})
	}
	return err
}
func (s *episodeService) validateModernDraft(series *models.Series, doc modernau.Document) error {
	for _, kind := range []string{modernau.KindPhone, modernau.KindScript} {
		if err := modernau.ValidateDraft(string(doc[kind]), kind); err != nil {
			return modernFieldError(err, kind, "Draf belum dapat disimpan. Periksa bagian ini")
		}
	}
	phone, script := string(doc["phone"]), string(doc["script"])
	if err := validateModernSeriesQuota(&series.Author, &phone); err != nil {
		return err
	}
	return validateModernQuota(series, &script)
}
