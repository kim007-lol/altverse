package services

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"sync"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/models"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
)

type CreateEpisodeInput struct {
	Title            string
	EpisodeNumber    *float64
	PriceCoins       int
	ImageURLs        []string
	AuScript         *string
	ModernSourceType string
	ExternalURL      *string
	MusicPath        *string
	MusicTitle       *string
}

type UpdateEpisodeInput struct {
	ExpectedExternalRevision *int64
	Title                    *string
	EpisodeNumber            *float64
	PriceCoins               *int
	Status                   *string
	ImageURLs                []string
	MusicPath                *string
	MusicTitle               *string
	AuScript                 *string
	ModernSourceType         *string
	ExternalURL              *string
}

type EpisodeService interface {
	SetStorage(storage *r2.Client)
	GetByID(id uint64) (*models.Episode, error)
	GetBySeriesAndIdentifier(seriesID uint64, identifier string) (*models.Episode, error)
	GetSeriesByID(id uint64) (*models.Series, error)
	GetSeriesByIdentifier(identifier string) (*models.Series, error)
	VerifySeriesPasscode(seriesID uint64, pin string) (bool, error)
	GetOwned(id, authorID uint64) (*models.Episode, error)
	ListBySeries(seriesID uint64, onlyPublished bool, page, perPage int) ([]models.Episode, int64, error)
	GetPages(episodeID uint64) ([]models.Page, error)
	Create(seriesID, authorID uint64, input CreateEpisodeInput) (*models.Episode, error)
	Update(id, authorID uint64, input UpdateEpisodeInput) (*models.Episode, error)
	Publish(id, authorID uint64) error
	PublishRevision(id, authorID uint64, expectedRevision int64) error
	Delete(id, authorID uint64) error
}

// FollowerIDLister adalah sisi repositories.SocialRepository yang dibutuhkan
// episode service untuk fan-out notifikasi new_episode. Interface kecil supaya
// test cukup menaruh satu fake, tanpa membawa seluruh permukaan social repo.
type FollowerIDLister interface {
	ListFollowerIDs(followedID uint64) ([]uint64, error)
}

type episodeService struct {
	episodeRepo           repositories.EpisodeRepository
	seriesRepo            repositories.SeriesRepository
	notifSvc              NotificationService
	followers             FollowerIDLister
	userRepo              repositories.UserRepository
	roleProfiles          repositories.RoleProfileRepository
	storage               *r2.Client
	modernStorage         modernDocumentStore
	classicChecker        repositories.ClassicPanelChecker
	masterlistInvalidator func(seriesID uint64)
	authorMilestoneHook   func(authorID uint64)
	externalChecker       ExternalLinkChecker
}

// AuthorMilestoneWirer attaches an author milestone callback (e.g. RefreshBadges +
// author tier promotion) invoked after publishing episodes or completing a series.
type AuthorMilestoneWirer interface {
	SetAuthorMilestoneHook(fn func(authorID uint64))
}

func (s *episodeService) SetAuthorMilestoneHook(fn func(authorID uint64)) {
	s.authorMilestoneHook = fn
}

func (s *episodeService) triggerAuthorMilestone(authorID uint64) {
	if s.authorMilestoneHook != nil && authorID > 0 {
		s.authorMilestoneHook(authorID)
	}
}

// EpisodeActorWirer attaches user/role-profile lookups so new_episode notifications
// include the author's pen name.
type EpisodeActorWirer interface {
	SetActorRepos(userRepo repositories.UserRepository, roleProfiles repositories.RoleProfileRepository)
}

func (s *episodeService) SetActorRepos(userRepo repositories.UserRepository, roleProfiles repositories.RoleProfileRepository) {
	s.userRepo = userRepo
	s.roleProfiles = roleProfiles
}

// ClassicReadinessWirer lets main/tests attach the Classic Studio repository
// for pre-publish panel readiness validation without changing NewEpisodeService.
type ClassicReadinessWirer interface {
	SetClassicPanelChecker(checker repositories.ClassicPanelChecker)
}

// MasterlistInvalidatorWirer lets main/tests attach a cache invalidation hook
// for the Series Masterlist without changing service constructors.
type MasterlistInvalidatorWirer interface {
	SetMasterlistInvalidator(fn func(seriesID uint64))
}

func (s *episodeService) SetClassicPanelChecker(checker repositories.ClassicPanelChecker) {
	s.classicChecker = checker
}

func (s *episodeService) SetMasterlistInvalidator(fn func(seriesID uint64)) {
	s.masterlistInvalidator = fn
}

func (s *episodeService) invalidateMasterlist(seriesID uint64) {
	if s.masterlistInvalidator != nil && seriesID > 0 {
		s.masterlistInvalidator(seriesID)
	}
}

func NewEpisodeService(
	episodeRepo repositories.EpisodeRepository,
	seriesRepo repositories.SeriesRepository,
	notifSvc NotificationService,
	followers FollowerIDLister,
) EpisodeService {
	return &episodeService{
		episodeRepo: episodeRepo,
		seriesRepo:  seriesRepo,
		notifSvc:    notifSvc,
		followers:   followers,
	}
}

func (s *episodeService) SetStorage(storage *r2.Client) {
	s.storage = storage
	s.modernStorage = storage
}

func resolveOrClearR2Doc(storage *r2.Client, raw *string) *string {
	if raw == nil || *raw == "" {
		return raw
	}
	if !r2.IsR2Ref(*raw) {
		return raw
	}
	if storage == nil {
		return nil
	}
	resolved, err := storage.ResolveAuDocument(context.Background(), *raw)
	if err != nil || strings.TrimSpace(resolved) == "" || r2.IsR2Ref(resolved) {
		return nil
	}
	return &resolved
}

func (s *episodeService) hydrateEpisode(ep *models.Episode) *models.Episode {
	if ep == nil {
		return ep
	}
	ep.AuScript = resolveOrClearR2Doc(s.storage, ep.AuScript)
	return ep
}

func (s *episodeService) hydrateSeries(series *models.Series) *models.Series {
	if series == nil {
		return series
	}
	series.PhoneConfig = resolveOrClearR2Doc(s.storage, series.PhoneConfig)
	series.Characters = resolveOrClearR2Doc(s.storage, series.Characters)
	return series
}

func (s *episodeService) storeScriptToR2(seriesID uint64, rawScript *string, prevRef *string) (*string, error) {
	if rawScript == nil || strings.TrimSpace(*rawScript) == "" {
		return nil, nil
	}
	if s.storage == nil {
		return nil, errorhandler.NewServiceUnavailable("Penyimpanan R2 belum tersedia. Naskah belum disimpan.")
	}
	policy := platformsettings.Current().Media()
	ref, _, err := s.storage.StoreAuDocument(
		context.Background(),
		"au-modern/episodes",
		fmt.Sprintf("series-%d-ep", seriesID),
		*rawScript,
		policy,
	)
	if err != nil {
		return nil, errorhandler.NewValidation(fmt.Sprintf("Gagal menyimpan output AU ke Cloud R2: %v", err))
	}
	// Retain previous objects: the DB write may fail, and another revision may
	// still reference them. Garbage collection must verify references separately.
	return emptyToNil(ref), nil
}

func (s *episodeService) GetByID(id uint64) (*models.Episode, error) {
	ep, err := s.episodeRepo.FindByID(id)
	if err != nil {
		return nil, errorhandler.NewNotFound("Episode tidak ditemukan.")
	}
	return s.hydrateEpisode(ep), nil
}

func (s *episodeService) GetBySeriesAndIdentifier(seriesID uint64, identifier string) (*models.Episode, error) {
	ep, err := s.episodeRepo.FindBySeriesAndIdentifier(seriesID, identifier)
	if err != nil {
		return nil, errorhandler.NewNotFound("Episode tidak ditemukan.")
	}
	return s.hydrateEpisode(ep), nil
}

func (s *episodeService) GetSeriesByID(id uint64) (*models.Series, error) {
	series, err := s.seriesRepo.FindByID(id)
	if err != nil {
		return nil, err
	}
	return s.hydrateSeries(series), nil
}

func (s *episodeService) GetSeriesByIdentifier(identifier string) (*models.Series, error) {
	if id, err := strconv.ParseUint(identifier, 10, 64); err == nil {
		if series, err := s.seriesRepo.FindByID(id); err == nil && series != nil {
			return s.hydrateSeries(series), nil
		}
	}
	series, err := s.seriesRepo.FindBySlug(identifier)
	if err != nil {
		return nil, errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	return s.hydrateSeries(series), nil
}

type seriesPinEntry struct {
	count       int
	windowStart time.Time
	lockedUntil time.Time
}

type seriesPinScope struct {
	seriesID uint64
	subject  string
}

var (
	seriesPinMu       sync.Mutex
	seriesPinAttempts = map[seriesPinScope]*seriesPinEntry{}
)

const (
	seriesPinMaxFailedAttempts = 10
	seriesPinAttemptWindow     = 2 * time.Minute
	seriesPinLockoutDuration   = 5 * time.Minute
)

// ResetSeriesPasscodeLockoutForTest clears in-memory series PIN lockout counters.
func ResetSeriesPasscodeLockoutForTest() {
	seriesPinMu.Lock()
	seriesPinAttempts = map[seriesPinScope]*seriesPinEntry{}
	seriesPinMu.Unlock()
}

func checkSeriesPinLocked(scope seriesPinScope, now time.Time) bool {
	seriesPinMu.Lock()
	defer seriesPinMu.Unlock()
	entry, ok := seriesPinAttempts[scope]
	if !ok {
		return false
	}
	return now.Before(entry.lockedUntil)
}

func recordSeriesPinAttempt(scope seriesPinScope, success bool, now time.Time) {
	seriesPinMu.Lock()
	defer seriesPinMu.Unlock()
	if success {
		delete(seriesPinAttempts, scope)
		return
	}
	entry, ok := seriesPinAttempts[scope]
	if !ok || now.Sub(entry.windowStart) > seriesPinAttemptWindow {
		if !ok && len(seriesPinAttempts) >= 8192 {
			for key, candidate := range seriesPinAttempts {
				if now.Sub(candidate.windowStart) > seriesPinAttemptWindow && !now.Before(candidate.lockedUntil) {
					delete(seriesPinAttempts, key)
				}
			}
			if len(seriesPinAttempts) >= 8192 {
				return
			}
		}
		entry = &seriesPinEntry{count: 0, windowStart: now}
		seriesPinAttempts[scope] = entry
	}
	entry.count++
	if entry.count >= seriesPinMaxFailedAttempts {
		entry.lockedUntil = now.Add(seriesPinLockoutDuration)
	}
}

func (s *episodeService) VerifySeriesPasscode(seriesID uint64, pin string) (bool, error) {
	return s.VerifySeriesPasscodeForSubject(seriesID, pin, "")
}

func (s *episodeService) VerifySeriesPasscodeForSubject(seriesID uint64, pin, subject string) (bool, error) {
	trimmedPin := strings.TrimSpace(pin)
	if len(trimmedPin) > 32 {
		return false, errorhandler.NewValidation("Passcode tidak valid.")
	}
	now := time.Now()
	scope := seriesPinScope{seriesID, subject}
	if checkSeriesPinLocked(scope, now) {
		return false, &errorhandler.AppError{
			Code:    429,
			Message: "Terlalu banyak percobaan PIN yang gagal. Silakan tunggu beberapa menit.",
		}
	}
	series, err := s.seriesRepo.FindByID(seriesID)
	if err != nil || series.Status == "draft" {
		return false, errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	s.hydrateSeries(series)
	if series.PhoneConfig == nil || *series.PhoneConfig == "" {
		return true, nil
	}
	var rawMap map[string]any
	if err := json.Unmarshal([]byte(*series.PhoneConfig), &rawMap); err != nil {
		return false, nil
	}
	expected := ""
	if p, ok := rawMap["passcode"].(string); ok && p != "" {
		expected = p
	} else if dev, ok := rawMap["device"].(map[string]any); ok {
		if p, ok := dev["passcode"].(string); ok {
			expected = p
		}
	}
	expected = strings.TrimSpace(expected)
	if expected == "" {
		return true, nil
	}
	matched := trimmedPin == expected
	recordSeriesPinAttempt(scope, matched, now)
	return matched, nil
}

func validateOptionalMediaRef(ref *string, label string) error {
	if ref == nil {
		return nil
	}
	if err := media.ValidateSafeMediaRef(*ref); err != nil {
		return errorhandler.NewValidation(fmt.Sprintf("Tautan %s tidak valid.", label))
	}
	return nil
}

func validateMediaRefSlice(refs []string, maxCount int, label string) error {
	if len(refs) > maxCount {
		return errorhandler.NewValidation(fmt.Sprintf("Jumlah %s melebihi batas %d.", label, maxCount))
	}
	for _, ref := range refs {
		if err := media.ValidateSafeMediaRef(ref); err != nil {
			return errorhandler.NewValidation(fmt.Sprintf("Salah satu tautan %s tidak valid.", label))
		}
	}
	return nil
}

func validateClassicScript(raw *string) error {
	if raw == nil || strings.TrimSpace(*raw) == "" {
		return nil
	}
	if len(*raw) > 8<<20 {
		return errorhandler.NewValidation("Dokumen AU Classic melebihi batas ukuran 8 MB.")
	}
	if !json.Valid([]byte(*raw)) {
		return errorhandler.NewValidation("Format JSON dokumen AU Classic tidak valid.")
	}
	return nil
}

// validateModernQuota menegakkan batas akun Free pada AU Modern: maks 3
// checkpoint dan maks 15 adegan per episode. Author Pro bebas batas.
func validateModernQuota(series *models.Series, scriptJSON *string) error {
	if series.AuType != "modern" || scriptJSON == nil || *scriptJSON == "" {
		return nil
	}
	if series.Author.IsAuthorPro() {
		return nil
	}
	var payload struct {
		Checkpoints []struct {
			Scenes []map[string]any `json:"scenes"`
		} `json:"checkpoints"`
		Scenes []map[string]any `json:"scenes"`
		Flow   *struct {
			Scenes []map[string]any `json:"scenes"`
		} `json:"flow"`
	}
	if err := json.Unmarshal([]byte(*scriptJSON), &payload); err != nil {
		return errorhandler.NewValidation("Format au_script bukan JSON yang valid.")
	}
	if len(payload.Checkpoints) > 3 {
		return errorhandler.NewForbidden("Akun gratis dibatasi maksimal 3 checkpoint per episode AU Modern. Aktifkan Author Pro untuk checkpoint tanpa batas; lihat paket Author Pro untuk upgrade.")
	}
	allScenes := append([]map[string]any{}, payload.Scenes...)
	for _, cp := range payload.Checkpoints {
		allScenes = append(allScenes, cp.Scenes...)
	}
	if payload.Flow != nil {
		allScenes = append(allScenes, payload.Flow.Scenes...)
	}
	if len(allScenes) > 15 {
		return errorhandler.NewForbidden("Akun gratis dibatasi maksimal 15 adegan per episode AU Modern. Aktifkan Author Pro untuk adegan tanpa batas; lihat paket Author Pro untuk upgrade.")
	}
	for _, sc := range allScenes {
		typeName, _ := sc["type"].(string)
		if typeName == "" {
			typeName, _ = sc["scene_type"].(string)
		}
		if typeName == "call" || typeName == "incoming_call" || typeName == "facetime" {
			if audio, ok := sc["audio_url"].(string); ok && strings.TrimSpace(audio) != "" {
				return errorhandler.NewForbidden("Audio panggilan telepon kustom memerlukan akun Author Pro. Lihat paket Author Pro untuk upgrade.")
			}
		}
	}
	return nil
}

// validateLegacyModernPublish closes the non-Studio publish path for legacy
// Modern episodes. New drafts are validated by publishModern; older records
// still need their stored script checked when they are first published or
// republished after an Author Pro subscription expires.
func (s *episodeService) validateLegacyModernPublish(series *models.Series, ep *models.Episode, submitted *string) error {
	if ep != nil && ep.IsExternalLink() {
		return nil
	}
	if series == nil || ep == nil || series.AuType != "modern" || ep.ModernDraft != nil {
		return nil
	}
	phone, err := s.resolveModern(series.PhoneConfig)
	if err != nil {
		return err
	}
	if err := validateModernSeriesQuota(&series.Author, &phone); err != nil {
		return err
	}
	script := submitted
	if script == nil {
		resolved, err := s.resolveModern(ep.AuScript)
		if err != nil {
			return err
		}
		script = &resolved
	}
	return validateModernQuota(series, script)
}

// GetOwned mengembalikan episode hanya jika seri induknya milik authorID.
func (s *episodeService) GetOwned(id, authorID uint64) (*models.Episode, error) {
	ep, err := s.episodeRepo.FindByID(id)
	if err != nil {
		return nil, errorhandler.NewNotFound("Episode tidak ditemukan.")
	}
	series, err := s.seriesRepo.FindByID(ep.SeriesID)
	if err != nil || series.AuthorID != authorID {
		return nil, errorhandler.NewForbidden("")
	}
	return s.hydrateEpisode(ep), nil
}

func (s *episodeService) ListBySeries(seriesID uint64, onlyPublished bool, page, perPage int) ([]models.Episode, int64, error) {
	var (
		list  []models.Episode
		total int64
		err   error
	)
	if onlyPublished {
		list, total, err = s.episodeRepo.FindPublishedBySeriesID(seriesID, page, perPage)
	} else {
		list, total, err = s.episodeRepo.FindBySeriesID(seriesID, page, perPage)
	}
	if err != nil {
		return nil, 0, err
	}
	if !onlyPublished {
		for i := range list {
			s.hydrateEpisode(&list[i])
		}
	}
	return list, total, nil
}

func (s *episodeService) GetPages(episodeID uint64) ([]models.Page, error) {
	return s.episodeRepo.FindPagesByEpisodeID(episodeID)
}

func (s *episodeService) Create(seriesID, authorID uint64, input CreateEpisodeInput) (*models.Episode, error) {
	series, err := s.seriesRepo.FindByID(seriesID)
	if err != nil {
		return nil, errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	if series.AuthorID != authorID {
		return nil, errorhandler.NewForbidden("")
	}
	ep := &models.Episode{SeriesID: seriesID, Title: input.Title, PriceCoins: input.PriceCoins, Status: "draft", ModernSourceType: "studio", ExternalReviewStatus: "approved"}
	var source *string
	if input.ModernSourceType != "" {
		source = &input.ModernSourceType
	}
	if _, err := s.prepareExternalEpisode(ep, series, authorID, source, input.ExternalURL); err != nil {
		return nil, err
	}
	if ep.IsExternalLink() && input.AuScript != nil {
		return nil, errorhandler.NewValidation("Mode tautan eksternal tidak memakai naskah Modern Studio.")
	}
	if input.MusicPath != nil {
		music, err := SanitizeEpisodeMusic(context.Background(), *input.MusicPath)
		if err != nil {
			return nil, err
		}
		ep.MusicURL = emptyToNil(music)
	}
	if input.MusicTitle != nil {
		if len(*input.MusicTitle) > 255 {
			return nil, errorhandler.NewValidation("Judul musik maksimal 255 karakter.")
		}
		ep.MusicTitle = emptyToNil(strings.TrimSpace(*input.MusicTitle))
	}
	if series.AuType == "modern" && len(input.ImageURLs) > 0 {
		return nil, errorhandler.NewValidation("Halaman visual hanya tersedia untuk episode AU Classic. Gunakan adegan gambar di AU Modern Studio.")
	}

	if err := validateMediaRefSlice(input.ImageURLs, 100, "halaman"); err != nil {
		return nil, err
	}

	// Naikkan naskah ke skema terkini dan tolak yang rusak sebelum cek kuota,
	// supaya kuota menghitung bentuk dokumen yang sudah seragam.
	if series.AuType == "modern" {
		normalized, err := normalizeAndValidateScript(input.AuScript)
		if err != nil {
			return nil, err
		}
		input.AuScript = normalized
	} else if err := validateClassicScript(input.AuScript); err != nil {
		return nil, err
	}
	if err := validateModernQuota(series, input.AuScript); err != nil {
		return nil, err
	}
	var modernQuotaWriter repositories.ModernEpisodeCreateRepository
	if series.AuType == "modern" {
		var ok bool
		modernQuotaWriter, ok = s.episodeRepo.(repositories.ModernEpisodeCreateRepository)
		if !ok {
			return nil, errorhandler.NewServiceUnavailable("Pemeriksaan kuota AU Modern belum tersedia. Episode belum dibuat; coba lagi nanti.")
		}
	}
	if series.AuType == "modern" && !series.Author.IsAuthorPro() {
		_, existingTotal, countErr := s.episodeRepo.FindBySeriesID(seriesID, 1, 10)
		if countErr != nil {
			return nil, errorhandler.NewInternalError("Gagal memeriksa kuota episode.")
		}
		if existingTotal >= 3 {
			return nil, errorhandler.NewForbidden("Akun gratis dibatasi maksimal 3 episode untuk serial AU Modern. Aktifkan Author Pro untuk episode tanpa batas; lihat paket Author Pro untuk upgrade.")
		}
	}
	scriptRef, err := s.storeScriptToR2(seriesID, input.AuScript, nil)
	if err != nil {
		return nil, err
	}
	ep.AuScript = scriptRef
	for i, url := range input.ImageURLs {
		ep.Pages = append(ep.Pages, models.Page{PageNumber: i + 1, ImageURL: url})
	}
	var createErr error
	if series.AuType == "modern" {
		createErr = modernQuotaWriter.CreateModernEpisodeWithQuota(ep, input.EpisodeNumber, !series.Author.IsAuthorPro())
		if errors.Is(createErr, repositories.ErrModernEpisodeQuota) {
			return nil, errorhandler.NewForbidden("Akun gratis dibatasi maksimal 3 episode untuk serial AU Modern. Aktifkan Author Pro untuk episode tanpa batas; lihat paket Author Pro untuk upgrade.")
		}
	} else {
		createErr = s.episodeRepo.CreateWithNumber(ep, input.EpisodeNumber)
	}
	if createErr != nil {
		return nil, episodeMutationError(createErr, "Gagal membuat episode.")
	}

	created, err := s.episodeRepo.FindByID(ep.ID)
	if err != nil {
		return nil, err
	}
	return s.hydrateEpisode(created), nil
}

func (s *episodeService) Update(id, authorID uint64, input UpdateEpisodeInput) (*models.Episode, error) {
	ep, err := s.episodeRepo.FindByID(id)
	if err != nil {
		return nil, errorhandler.NewNotFound("Episode tidak ditemukan.")
	}

	series, err := s.seriesRepo.FindByID(ep.SeriesID)
	if err != nil || series.AuthorID != authorID {
		return nil, errorhandler.NewForbidden("")
	}
	if series.AuType == "modern" && input.ImageURLs != nil {
		return nil, errorhandler.NewValidation("Halaman visual hanya tersedia untuk episode AU Classic. Gunakan adegan gambar di AU Modern Studio.")
	}
	externalExpected := ep.ExternalRevision
	if input.ExpectedExternalRevision != nil && *input.ExpectedExternalRevision != externalExpected {
		return nil, errorhandler.NewConflict("Tautan sudah berubah. Muat ulang pengaturan episode sebelum menyimpan.")
	}
	sourceChanged := false
	if input.ModernSourceType != nil || input.ExternalURL != nil {
		sourceChanged, err = s.prepareExternalEpisode(ep, series, authorID, input.ModernSourceType, input.ExternalURL)
		if err != nil {
			return nil, err
		}
	}
	if ep.IsExternalLink() && input.AuScript != nil {
		return nil, errorhandler.NewValidation("Gunakan editor tautan eksternal untuk episode ini.")
	}

	if !ep.IsExternalLink() && ep.ModernDraft != nil && (input.AuScript != nil || (input.Status != nil && *input.Status == "published")) {
		return nil, errorhandler.NewConflict("Gunakan Studio Modern untuk menyimpan atau menerbitkan draf ini.")
	}
	if input.MusicPath != nil {
		music, err := SanitizeEpisodeMusic(context.Background(), *input.MusicPath)
		if err != nil {
			return nil, err
		}
		input.MusicPath = &music
	}
	if input.MusicTitle != nil && len(*input.MusicTitle) > 255 {
		return nil, errorhandler.NewValidation("Judul musik maksimal 255 karakter.")
	}
	if err := validateMediaRefSlice(input.ImageURLs, 100, "halaman"); err != nil {
		return nil, err
	}

	// Status sebelum mutation dipakai sebagai guard transisi yang sama dengan
	// Publish: Update dengan input.Status="published" adalah entry point KEDUA
	// menuju published, dan tidak boleh dobel-notify kalau episode sudah
	// published sebelumnya.
	prevStatus := ep.Status

	if input.Title != nil {
		ep.Title = *input.Title
	}
	if input.EpisodeNumber != nil {
		ep.EpisodeNumber = *input.EpisodeNumber
	}
	if input.PriceCoins != nil {
		ep.PriceCoins = *input.PriceCoins
	}
	if input.Status != nil {
		if *input.Status == "published" && ep.IsExternalLink() && !ep.ExternalApproved() {
			return nil, errorhandler.NewValidation("Tautan belum disetujui admin. Simpan sebagai draf dan tunggu hasil review sebelum menerbitkan.")
		}
		if *input.Status == "scheduled" && !series.Author.IsAuthorPro() {
			return nil, errorhandler.NewForbidden("Penjadwalan rilis episode otomatis khusus untuk akun Author Pro. Lihat paket Author Pro untuk mengaktifkannya.")
		}
		if *input.Status == "published" && prevStatus != "published" {
			if err := s.validateLegacyModernPublish(series, ep, input.AuScript); err != nil {
				return nil, err
			}
		}
		if *input.Status == "published" && prevStatus != "published" && input.AuScript == nil && input.ImageURLs == nil {
			if err := s.ensureEpisodeHasContent(series, ep); err != nil {
				return nil, err
			}
		}
		ep.Status = *input.Status
	}
	// Musik: string kosong dari klien berarti "hapus" → simpan nil supaya
	// kolom kembali NULL, bukan string kosong.
	if input.MusicPath != nil {
		ep.MusicURL = emptyToNil(*input.MusicPath)
	}
	if input.MusicTitle != nil {
		ep.MusicTitle = emptyToNil(*input.MusicTitle)
	}
	if input.AuScript != nil {
		if series.AuType == "modern" {
			normalized, err := normalizeAndValidateScript(input.AuScript)
			if err != nil {
				return nil, err
			}
			input.AuScript = normalized
		} else if err := validateClassicScript(input.AuScript); err != nil {
			return nil, err
		}
		if err := validateModernQuota(series, input.AuScript); err != nil {
			return nil, err
		}
		scriptRef, err := s.storeScriptToR2(ep.SeriesID, input.AuScript, ep.AuScript)
		if err != nil {
			return nil, err
		}
		ep.AuScript = scriptRef
	}

	fields := map[string]interface{}{}
	if sourceChanged {
		fields = externalEpisodeFields(ep, externalExpected)
	}
	if input.Title != nil {
		fields["title"] = ep.Title
	}
	if input.EpisodeNumber != nil {
		fields["episode_number"] = ep.EpisodeNumber
	}
	if input.PriceCoins != nil {
		fields["price_coins"] = ep.PriceCoins
	}
	if input.Status != nil {
		fields["status"] = ep.Status
	}
	if input.MusicPath != nil {
		fields["music_url"] = ep.MusicURL
	}
	if input.MusicTitle != nil {
		fields["music_title"] = ep.MusicTitle
	}
	if input.AuScript != nil {
		fields["au_script"] = ep.AuScript
	}
	var pages []models.Page
	if input.ImageURLs != nil {
		pages = make([]models.Page, len(input.ImageURLs))
		for i, url := range input.ImageURLs {
			pages[i] = models.Page{EpisodeID: ep.ID, PageNumber: i + 1, ImageURL: url}
		}
	}
	if err := s.episodeRepo.UpdateFields(ep.ID, ep.SeriesID, fields, pages); err != nil {
		return nil, episodeMutationError(err, "Gagal memperbarui episode.")
	}
	s.invalidateMasterlist(ep.SeriesID)

	// Transisi draft → published lewat jalur Update ikut menyalakan new_episode
	// satu kali; publikasi ulang (status sudah published) tidak.
	if prevStatus != "published" && ep.Status == "published" {
		s.notifyNewEpisode(series, ep)
		s.triggerAuthorMilestone(authorID)
	}

	updated, err := s.episodeRepo.FindByID(ep.ID)
	if err != nil {
		return nil, err
	}
	return s.hydrateEpisode(updated), nil
}

func (s *episodeService) Publish(id, authorID uint64) error {
	return s.publish(id, authorID, nil)
}

func (s *episodeService) PublishRevision(id, authorID uint64, expectedRevision int64) error {
	return s.publish(id, authorID, &expectedRevision)
}

func (s *episodeService) publish(id, authorID uint64, expectedRevision *int64) error {
	ep, err := s.episodeRepo.FindByID(id)
	if err != nil {
		return errorhandler.NewNotFound("Episode tidak ditemukan.")
	}
	series, err := s.seriesRepo.FindByID(ep.SeriesID)
	if err != nil || series.AuthorID != authorID {
		return errorhandler.NewForbidden("")
	}
	if expectedRevision != nil {
		if series.AuType != "modern" || *expectedRevision < 0 {
			return errorhandler.NewValidation("Versi draf tidak valid. Muat ulang studio sebelum menerbitkan.")
		}
		if ep.ModernDraft == nil || ep.ModernRevision != *expectedRevision {
			return modernRevisionError(repositories.ErrModernRevisionConflict)
		}
	}
	if ep.IsExternalLink() && !ep.ExternalApproved() {
		return errorhandler.NewValidation("Tautan belum disetujui admin. Tunggu review sebelum menerbitkan.")
	}
	if series.AuType == "modern" && !ep.IsExternalLink() && ep.ModernDraft != nil {
		if err := s.publishModern(ep, series, authorID); err != nil {
			return err
		}
		s.triggerAuthorMilestone(authorID)
		return nil
	}
	// Guard transisi: Publish pada episode yang sudah published tidak boleh
	// menyalakan notifikasi lagi (tombol publish bisa ditekn dua kali).
	if ep.Status != "published" {
		if err := s.validateLegacyModernPublish(series, ep, nil); err != nil {
			return err
		}
		if err := s.ensureEpisodeHasContent(series, ep); err != nil {
			return err
		}
	}
	wasPublished := ep.Status == "published"
	ep.Status = "published"
	if err := s.episodeRepo.UpdateFields(ep.ID, ep.SeriesID, map[string]interface{}{"status": "published"}, nil); err != nil {
		return episodeMutationError(err, "Gagal menerbitkan episode.")
	}
	s.invalidateMasterlist(ep.SeriesID)
	if !wasPublished {
		s.notifyNewEpisode(series, ep)
		s.triggerAuthorMilestone(authorID)
	}
	return nil
}

func (s *episodeService) Delete(id, authorID uint64) error {
	ep, err := s.episodeRepo.FindByID(id)
	if err != nil {
		return errorhandler.NewNotFound("Episode tidak ditemukan.")
	}
	series, err := s.seriesRepo.FindByID(ep.SeriesID)
	if err != nil || series.AuthorID != authorID {
		return errorhandler.NewForbidden("")
	}
	if err := s.episodeRepo.SoftDelete(id); err != nil {
		return err
	}
	s.invalidateMasterlist(ep.SeriesID)
	return nil
}

func episodeMutationError(err error, message string) error {
	if errors.Is(err, repositories.ErrExternalRevisionConflict) {
		return errorhandler.NewConflict("Tautan sudah berubah. Muat ulang pengaturan episode sebelum menyimpan.")
	}
	if errors.Is(err, repositories.ErrEpisodeNumberConflict) {
		return errorhandler.NewConflict("Nomor episode sudah digunakan. Gunakan nomor lain.")
	}
	return errorhandler.NewInternalError(message)
}

// emptyToNil memetakan string kosong ke nil supaya kolom nullable kembali NULL.
func emptyToNil(s string) *string {
	if s == "" {
		return nil
	}
	return &s
}

// notifyNewEpisode menyebarkan notifikasi "new_episode" ke seluruh pengikut
// author begitu sebuah episode benar-benar bertransisi menjadi published.
//
// Tradeoff skala yang disengaja (bukan kelalaian): satu baris ntf_notifications
// per pengikut, ditulis best-effort dalam satu goroutine di luar request.
// Gating preferensi terjadi DI DALAM NotificationService.Create: pengikut yang
// mematikan tipe new_episode hanya membayar satu baca preferensi dan tidak
// menghasilkan baris. Untuk author dengan pengikut sangat besar, pertimbangkan
// batch insert / queue terpisah; struktur ini sengaja dipertahankan sederhana
// dan sesuai pola produser lain (episode_unlock, tip_received).
func (s *episodeService) notifyNewEpisode(series *models.Series, ep *models.Episode) {
	if s.notifSvc == nil || s.followers == nil || series == nil || ep == nil {
		return
	}
	helper.SafeGo("new-episode-notification", func() {
		followerIDs, err := s.followers.ListFollowerIDs(series.AuthorID)
		if err != nil {
			return // fail-soft: kegagalan fan-out tidak mengubah hasil publish
		}
		authorName := ResolveAuthorDisplayName(s.userRepo, s.roleProfiles, series)
		title := "Episode baru terbit!"
		body := fmt.Sprintf("Serial \"%s\" merilis episode baru: \"%s\"", series.Title, ep.Title)
		if authorName != "" {
			title = fmt.Sprintf("%s merilis episode baru!", authorName)
			body = fmt.Sprintf("Episode baru \"%s\" di serial \"%s\" oleh %s.", ep.Title, series.Title, authorName)
		}
		data := map[string]any{
			"episode_id":    ep.ID,
			"episode_title": ep.Title,
			"series_id":     series.ID,
			"series_title":  series.Title,
			"author_id":     series.AuthorID,
			"action_url":    fmt.Sprintf("/read/%d/%d", series.ID, ep.ID),
		}
		if authorName != "" {
			data["author_name"] = authorName
		}
		for _, followerID := range followerIDs {
			if followerID == series.AuthorID {
				continue // author tidak dinotifikasi atas episode miliknya sendiri
			}
			_, _ = s.notifSvc.Create(CreateNotificationInput{
				UserID: followerID,
				Type:   "new_episode",
				Title:  title,
				Body:   body,
				Data:   data,
			})
		}
	})
}
