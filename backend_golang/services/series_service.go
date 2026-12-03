package services

import (
	"context"
	"encoding/json"
	"fmt"
	"net"
	"net/url"
	"strings"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/models"
	"aureader/backend/pkg/classic"
	"aureader/backend/pkg/moderation"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
)

type CreateSeriesInput struct {
	Title           string
	Synopsis        *string
	Type            string
	AuType          string
	AgeRating       string
	UniverseID      *uint64
	PenName         *string
	PhoneConfig     *string
	Characters      *string
	AuPublishedSlug *string
	CoverURL        *string
	SourceURL       *string
	GenreIDs        []uint64
	// GenreNames dipakai klien Flutter yang mengirim nama genre, bukan id.
	GenreNames []string
}

type UpdateSeriesInput struct {
	Title           *string
	Synopsis        *string
	CoverURL        *string
	BannerURL       *string
	SourceURL       *string
	Status          *string
	Type            *string
	AuType          *string
	AgeRating       *string
	UniverseIDSet   bool
	UniverseID      *uint64
	PenName         *string
	PhoneConfig     *string
	Characters      *string
	AuPublishedSlug *string
	GenreIDs        []uint64
}

type SeriesService interface {
	SetStorage(storage *r2.Client)
	GetByID(id uint64) (*models.Series, error)
	GetBySlug(slug string) (*models.Series, error)
	List(filter repositories.SeriesFilter) ([]models.Series, int64, error)
	ListByAuthor(authorID uint64, page, perPage int) ([]models.Series, int64, error)
	Create(authorID uint64, input CreateSeriesInput) (*models.Series, error)
	Update(id, authorID uint64, input UpdateSeriesInput) (*models.Series, error)
	Delete(id, authorID uint64) error
	ListGenres() ([]models.Genre, error)
}

type SeriesSummaryBatchLister interface {
	GetSummariesByIDs(ids []uint64) ([]models.Series, error)
}

// SeriesUniverseLister is optionally implemented to filter author series by universe_id.
type SeriesUniverseLister interface {
	ListByAuthorInUniverse(authorID uint64, universeID *uint64, page, perPage int) ([]models.Series, int64, error)
}

// SeriesUniverseWirer attaches universe ownership verification to SeriesService.
type SeriesUniverseWirer interface {
	SetUniverseRepository(repo repositories.UniverseRepository)
}

type seriesService struct {
	seriesRepo            repositories.SeriesRepository
	universeRepo          repositories.UniverseRepository
	storage               *r2.Client
	masterlistInvalidator func(seriesID uint64)
	authorMilestoneHook   func(authorID uint64)
	notifSvc              NotificationService
	followers             FollowerIDLister
	userRepo              repositories.UserRepository
	roleProfiles          repositories.RoleProfileRepository
}

func (s *seriesService) SetUniverseRepository(repo repositories.UniverseRepository) {
	s.universeRepo = repo
}

func (s *seriesService) SetAuthorMilestoneHook(fn func(authorID uint64)) {
	s.authorMilestoneHook = fn
}

// SeriesNotificationWirer attaches follower fan-out dependencies for series publish events.
type SeriesNotificationWirer interface {
	SetNotificationFanout(
		notifSvc NotificationService,
		followers FollowerIDLister,
		userRepo repositories.UserRepository,
		roleProfiles repositories.RoleProfileRepository,
	)
}

func (s *seriesService) SetNotificationFanout(
	notifSvc NotificationService,
	followers FollowerIDLister,
	userRepo repositories.UserRepository,
	roleProfiles repositories.RoleProfileRepository,
) {
	s.notifSvc = notifSvc
	s.followers = followers
	s.userRepo = userRepo
	s.roleProfiles = roleProfiles
}

func isPublicSeriesStatus(status string) bool {
	switch strings.ToLower(strings.TrimSpace(status)) {
	case "ongoing", "published", "completed", "hiatus":
		return true
	default:
		return false
	}
}

func (s *seriesService) SetMasterlistInvalidator(fn func(seriesID uint64)) {
	s.masterlistInvalidator = fn
}

func (s *seriesService) invalidateMasterlist(seriesID uint64) {
	if s.masterlistInvalidator != nil && seriesID > 0 {
		s.masterlistInvalidator(seriesID)
	}
}

func NewSeriesService(seriesRepo repositories.SeriesRepository) SeriesService {
	return &seriesService{seriesRepo: seriesRepo}
}

func (s *seriesService) SetStorage(storage *r2.Client) {
	s.storage = storage
}

func (s *seriesService) hydrateSeries(series *models.Series) *models.Series {
	if series == nil {
		return series
	}
	series.PhoneConfig = resolveOrClearR2Doc(s.storage, series.PhoneConfig)
	series.Characters = resolveOrClearR2Doc(s.storage, series.Characters)
	return series
}

func validateModernSeriesQuota(author *models.User, phoneJSON *string) error {
	if phoneJSON == nil || strings.TrimSpace(*phoneJSON) == "" {
		return nil
	}
	if author != nil && author.IsAuthorPro() {
		return nil
	}
	var payload struct {
		SecondaryChatApp string `json:"secondary_chat_app"`
		Device           *struct {
			SecondaryChatApp string `json:"secondary_chat_app"`
		} `json:"device"`
	}
	if err := json.Unmarshal([]byte(*phoneJSON), &payload); err != nil {
		return nil
	}
	sec := strings.TrimSpace(payload.SecondaryChatApp)
	if sec == "" && payload.Device != nil {
		sec = strings.TrimSpace(payload.Device.SecondaryChatApp)
	}
	if sec != "" && sec != "none" {
		return errorhandler.NewForbidden("Aplikasi chat kedua memerlukan akun Author Pro. Lihat paket Author Pro untuk upgrade.")
	}
	return nil
}

func (s *seriesService) storeSeriesDocToR2(name string, raw *string, prevRef *string) (*string, error) {
	if raw == nil {
		return prevRef, nil
	}
	trimmed := strings.TrimSpace(*raw)
	if trimmed == "" {
		if prevRef != nil && s.storage != nil {
			s.storage.DeleteAuDocument(context.Background(), *prevRef)
		}
		empty := ""
		return &empty, nil
	}
	if s.storage == nil {
		return raw, nil
	}
	policy := platformsettings.Current().Media()
	ref, _, err := s.storage.StoreAuDocument(context.Background(), "au-modern/series", name, trimmed, policy)
	if err != nil {
		return nil, errorhandler.NewValidation(fmt.Sprintf("Gagal menyimpan konfigurasi AU ke Cloud R2: %v", err))
	}
	if prevRef != nil && *prevRef != ref {
		s.storage.DeleteAuDocument(context.Background(), *prevRef)
	}
	return &ref, nil
}

func (s *seriesService) GetByID(id uint64) (*models.Series, error) {
	series, err := s.seriesRepo.FindByID(id)
	if err != nil {
		return nil, errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	return s.hydrateSeries(series), nil
}

func (s *seriesService) GetBySlug(slug string) (*models.Series, error) {
	series, err := s.seriesRepo.FindBySlug(slug)
	if err != nil {
		return nil, errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	return s.hydrateSeries(series), nil
}

func (s *seriesService) List(filter repositories.SeriesFilter) ([]models.Series, int64, error) {
	// Skip per-row R2 hydration on feed/catalog lists: reader list payloads omit
	// phone_config and resolving R2 pointers per row adds 2N external reads.
	return s.seriesRepo.FindAll(filter)
}

func (s *seriesService) GetSummariesByIDs(ids []uint64) ([]models.Series, error) {
	if len(ids) == 0 {
		return nil, nil
	}
	if finder, ok := s.seriesRepo.(repositories.SeriesBatchFinder); ok {
		return finder.FindByIDs(ids)
	}
	unique := make([]uint64, 0, len(ids))
	seen := make(map[uint64]bool, len(ids))
	for _, id := range ids {
		if id > 0 && !seen[id] {
			seen[id] = true
			unique = append(unique, id)
		}
	}
	out := make([]models.Series, 0, len(unique))
	for _, id := range unique {
		if series, err := s.seriesRepo.FindByID(id); err == nil && series != nil {
			out = append(out, *series)
		}
	}
	return out, nil
}

func (s *seriesService) ListByAuthor(authorID uint64, page, perPage int) ([]models.Series, int64, error) {
	return s.ListByAuthorInUniverse(authorID, nil, page, perPage)
}

func (s *seriesService) ListByAuthorInUniverse(authorID uint64, universeID *uint64, page, perPage int) ([]models.Series, int64, error) {
	var (
		list  []models.Series
		total int64
		err   error
	)
	if universeID != nil {
		if finder, ok := s.seriesRepo.(repositories.SeriesAuthorUniverseFinder); ok {
			list, total, err = finder.FindByAuthorIDAndUniverse(authorID, universeID, page, perPage)
		} else {
			all, _, fErr := s.seriesRepo.FindByAuthorID(authorID, 1, 200)
			if fErr != nil {
				return nil, 0, fErr
			}
			filtered := make([]models.Series, 0, len(all))
			for _, item := range all {
				if item.UniverseID != nil && *item.UniverseID == *universeID {
					filtered = append(filtered, item)
				}
			}
			total = int64(len(filtered))
			list = filtered
		}
	} else {
		list, total, err = s.seriesRepo.FindByAuthorID(authorID, page, perPage)
	}
	if err != nil {
		return nil, 0, err
	}
	for i := range list {
		s.hydrateSeries(&list[i])
	}
	return list, total, nil
}

func sanitizeSeriesPenName(raw *string) (string, error) {
	if raw == nil {
		return "", nil
	}
	clean := classic.StripUnsafeControl(*raw)
	if len([]rune(clean)) > 120 {
		return "", errorhandler.NewValidation("Nama pena maksimal 120 karakter.")
	}
	return clean, nil
}

func (s *seriesService) verifyOwnedUniverse(authorID uint64, universeID *uint64) (*uint64, error) {
	if universeID == nil || *universeID == 0 {
		return nil, nil
	}
	if s.universeRepo == nil {
		return nil, errorhandler.NewServiceUnavailable("Layanan universe belum tersedia.")
	}
	u, err := s.universeRepo.FindByID(context.Background(), *universeID)
	if err != nil {
		if err == repositories.ErrUniverseNotFound {
			return nil, errorhandler.NewNotFound("Universe tidak ditemukan.")
		}
		return nil, err
	}
	if u.AuthorID != authorID {
		return nil, errorhandler.NewForbidden("Universe ini bukan milik Anda.")
	}
	idCopy := u.ID
	return &idCopy, nil
}

func validateOptionalJSONDoc(raw *string, maxBytes int, label string) error {
	if raw == nil {
		return nil
	}
	trimmed := strings.TrimSpace(*raw)
	if trimmed == "" {
		return nil
	}
	if len(trimmed) > maxBytes {
		return errorhandler.NewValidation(fmt.Sprintf("Dokumen %s melebihi batas ukuran.", label))
	}
	if !json.Valid([]byte(trimmed)) {
		return errorhandler.NewValidation(fmt.Sprintf("Format JSON %s tidak valid.", label))
	}
	return nil
}

func normalizeAndValidateSourceURL(raw *string) (*string, error) {
	if raw == nil {
		return nil, nil
	}
	trimmed := strings.TrimSpace(*raw)
	if trimmed == "" {
		return nil, nil
	}
	if len(trimmed) > 1024 {
		return nil, errorhandler.NewValidation("Link referensi melebihi batas panjang (maksimal 1024 karakter).")
	}
	lower := strings.ToLower(trimmed)
	if strings.HasPrefix(lower, "javascript:") || strings.HasPrefix(lower, "data:") || strings.HasPrefix(lower, "vbscript:") {
		return nil, errorhandler.NewValidation("Format link referensi tidak diizinkan.")
	}
	if strings.HasPrefix(lower, "http://") {
		return nil, errorhandler.NewValidation("Link referensi wajib menggunakan protokol HTTPS (https://).")
	}
	if !strings.HasPrefix(lower, "https://") {
		if strings.Contains(trimmed, "://") {
			return nil, errorhandler.NewValidation("Link referensi wajib menggunakan protokol HTTPS (https://).")
		}
		trimmed = "https://" + trimmed
	}
	parsed, err := url.Parse(trimmed)
	if err != nil || parsed.Scheme != "https" || parsed.User != nil {
		return nil, errorhandler.NewValidation("Link referensi tidak valid. Gunakan tautan HTTPS publik.")
	}
	host := strings.ToLower(strings.TrimSuffix(parsed.Hostname(), "."))
	if host == "" || !strings.Contains(host, ".") {
		return nil, errorhandler.NewValidation("Link referensi harus memiliki domain publik yang valid.")
	}
	if host == "localhost" || strings.HasSuffix(host, ".localhost") || strings.HasSuffix(host, ".local") || strings.HasSuffix(host, ".internal") {
		return nil, errorhandler.NewValidation("Link referensi tidak boleh mengarah ke alamat jaringan internal.")
	}
	if ip := net.ParseIP(host); ip != nil {
		if ip.IsPrivate() || ip.IsLoopback() || ip.IsUnspecified() || ip.IsLinkLocalUnicast() || ip.IsLinkLocalMulticast() {
			return nil, errorhandler.NewValidation("Link referensi tidak boleh mengarah ke alamat IP lokal atau privat.")
		}
	}
	if host == "altverse.web.id" || strings.HasSuffix(host, ".altverse.web.id") {
		return nil, errorhandler.NewValidation("Link referensi tidak boleh mengarah ke domain internal AltVerse.")
	}
	return &trimmed, nil
}

func (s *seriesService) Create(authorID uint64, input CreateSeriesInput) (*models.Series, error) {
	if err := moderation.CheckFields(&input.Title, input.Synopsis); err != nil {
		return nil, errorhandler.NewValidation(err.Error())
	}
	if err := validateOptionalMediaRef(input.CoverURL, "cover"); err != nil {
		return nil, err
	}
	if err := validateOptionalJSONDoc(input.Characters, 1<<20, "karakter"); err != nil {
		return nil, err
	}
	sourceURL, err := normalizeAndValidateSourceURL(input.SourceURL)
	if err != nil {
		return nil, err
	}
	penName, err := sanitizeSeriesPenName(input.PenName)
	if err != nil {
		return nil, err
	}
	universeID, err := s.verifyOwnedUniverse(authorID, input.UniverseID)
	if err != nil {
		return nil, err
	}
	seriesType := input.Type
	if seriesType == "" {
		seriesType = "manga"
	}

	auType := input.AuType
	if auType != "modern" {
		auType = "classic"
	}
	ageRating := strings.TrimSpace(input.AgeRating)
	if ageRating == "" {
		ageRating = "all"
	}
	// Naikkan dokumen ke skema terkini dan tolak yang rusak sebelum disimpan.
	// Hanya berlaku untuk AU Modern; AU Classic tidak memakai phone_config.
	if auType == "modern" {
		normalized, err := normalizeAndValidatePhone(input.PhoneConfig)
		if err != nil {
			return nil, err
		}
		input.PhoneConfig = normalized
	}
	phoneRef, err := s.storeSeriesDocToR2(fmt.Sprintf("author-%d-phone", authorID), input.PhoneConfig, nil)
	if err != nil {
		return nil, err
	}
	charsRef, err := s.storeSeriesDocToR2(fmt.Sprintf("author-%d-chars", authorID), input.Characters, nil)
	if err != nil {
		return nil, err
	}
	series := &models.Series{
		AuthorID:    authorID,
		UniverseID:  universeID,
		PenName:     penName,
		Title:       input.Title,
		Slug:        s.uniqueSlug(slugify(input.Title)),
		Synopsis:    input.Synopsis,
		CoverURL:    input.CoverURL,
		SourceURL:   sourceURL,
		Type:        seriesType,
		AuType:      auType,
		AgeRating:   ageRating,
		PhoneConfig: phoneRef,
		Characters:  charsRef,
		Status:      "draft",
	}

	if err := s.seriesRepo.Create(series); err != nil {
		return nil, errorhandler.NewInternalError("failed to create series")
	}

	genres := s.resolveGenres(input)
	if len(genres) > 0 {
		_ = s.seriesRepo.SyncGenres(series.ID, genres)
	}

	created, err := s.seriesRepo.FindByID(series.ID)
	if err != nil {
		return nil, err
	}
	return s.hydrateSeries(created), nil
}

// resolveGenres menggabungkan genre yang dikirim sebagai id dan sebagai nama,
// lalu mewujudkan nama menjadi baris genre (find-or-create).
func (s *seriesService) resolveGenres(input CreateSeriesInput) []models.Genre {
	genres := make([]models.Genre, 0, len(input.GenreIDs)+len(input.GenreNames))
	seen := make(map[uint64]bool, len(input.GenreIDs))

	for _, id := range input.GenreIDs {
		if id == 0 || seen[id] {
			continue
		}
		seen[id] = true
		genres = append(genres, models.Genre{ID: id})
	}
	for _, name := range input.GenreNames {
		g, err := s.seriesRepo.FindOrCreateGenreByName(name)
		if err != nil || g == nil || seen[g.ID] {
			continue
		}
		seen[g.ID] = true
		genres = append(genres, models.Genre{ID: g.ID})
	}
	return genres
}

// uniqueSlug menghindari bentrok kolom slug yang unik.
func (s *seriesService) uniqueSlug(base string) string {
	if base == "" {
		base = "series"
	}
	for i := 1; i <= 200; i++ {
		slug := base
		if i > 1 {
			slug = fmt.Sprintf("%s-%d", base, i)
		}
		if _, err := s.seriesRepo.FindBySlug(slug); err != nil {
			return slug
		}
	}
	return fmt.Sprintf("%s-%d", base, time.Now().UnixNano())
}

// uniqueSlugForUpdate finds a unique slug on rename without colliding with another series.
func (s *seriesService) uniqueSlugForUpdate(base string, selfID uint64, currentSlug string) string {
	if base == "" {
		base = "series"
	}
	if base == currentSlug {
		return currentSlug
	}
	for i := 1; i <= 200; i++ {
		slug := base
		if i > 1 {
			slug = fmt.Sprintf("%s-%d", base, i)
		}
		existing, err := s.seriesRepo.FindBySlug(slug)
		if err != nil || existing == nil || existing.ID == selfID {
			return slug
		}
	}
	return fmt.Sprintf("%s-%d", base, time.Now().UnixNano())
}

func (s *seriesService) Update(id, authorID uint64, input UpdateSeriesInput) (*models.Series, error) {
	if err := moderation.CheckFields(input.Title, input.Synopsis); err != nil {
		return nil, errorhandler.NewValidation(err.Error())
	}
	if err := validateOptionalMediaRef(input.CoverURL, "cover"); err != nil {
		return nil, err
	}
	if err := validateOptionalMediaRef(input.BannerURL, "banner"); err != nil {
		return nil, err
	}
	if err := validateOptionalJSONDoc(input.Characters, 1<<20, "karakter"); err != nil {
		return nil, err
	}
	series, err := s.seriesRepo.FindByID(id)
	if err != nil {
		return nil, errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	if series.AuthorID != authorID {
		return nil, errorhandler.NewForbidden("")
	}
	prevStatus := series.Status

	if input.Title != nil && *input.Title != "" && *input.Title != series.Title {
		series.Title = *input.Title
		series.Slug = s.uniqueSlugForUpdate(slugify(*input.Title), series.ID, series.Slug)
	}
	if input.Synopsis != nil {
		series.Synopsis = input.Synopsis
	}
	if input.CoverURL != nil {
		series.CoverURL = input.CoverURL
	}
	if input.BannerURL != nil {
		series.BannerURL = input.BannerURL
	}
	if input.SourceURL != nil {
		normalizedSrc, err := normalizeAndValidateSourceURL(input.SourceURL)
		if err != nil {
			return nil, err
		}
		series.SourceURL = normalizedSrc
	}
	if input.Status != nil {
		series.Status = *input.Status
	}
	if input.Type != nil {
		series.Type = *input.Type
	}
	if input.AuType != nil && (*input.AuType == "classic" || *input.AuType == "modern") {
		if *input.AuType != series.AuType {
			return nil, errorhandler.NewValidation("Format AU tidak dapat diubah setelah karya dibuat. Buat karya baru untuk memakai format studio yang berbeda.")
		}
		series.AuType = *input.AuType
	}
	if input.AgeRating != nil && *input.AgeRating != "" {
		series.AgeRating = *input.AgeRating
	}
	if input.PenName != nil {
		penName, err := sanitizeSeriesPenName(input.PenName)
		if err != nil {
			return nil, err
		}
		series.PenName = penName
	}
	if input.UniverseIDSet || input.UniverseID != nil {
		universeID, err := s.verifyOwnedUniverse(authorID, input.UniverseID)
		if err != nil {
			return nil, err
		}
		series.UniverseID = universeID
	}
	if input.PhoneConfig != nil {
		if series.AuType == "modern" {
			normalized, err := normalizeAndValidatePhone(input.PhoneConfig)
			if err != nil {
				return nil, err
			}
			if err := validateModernSeriesQuota(&series.Author, normalized); err != nil {
				return nil, err
			}
			input.PhoneConfig = normalized
		}
		phoneRef, err := s.storeSeriesDocToR2(fmt.Sprintf("series-%d-phone", id), input.PhoneConfig, series.PhoneConfig)
		if err != nil {
			return nil, err
		}
		series.PhoneConfig = phoneRef
	}
	if input.AuPublishedSlug != nil && *input.AuPublishedSlug != "" {
		if err := validatePublishedSlug(*input.AuPublishedSlug); err != nil {
			return nil, err
		}
		series.AuPublishedSlug = input.AuPublishedSlug
	}
	if input.Characters != nil {
		charsRef, err := s.storeSeriesDocToR2(fmt.Sprintf("series-%d-chars", id), input.Characters, series.Characters)
		if err != nil {
			return nil, err
		}
		series.Characters = charsRef
	}

	if input.GenreIDs != nil {
		genres := make([]models.Genre, len(input.GenreIDs))
		for i, gid := range input.GenreIDs {
			genres[i] = models.Genre{ID: gid}
		}
		if updater, ok := s.seriesRepo.(repositories.SeriesGenreUpdater); ok {
			if err := updater.UpdateWithGenres(series, genres); err != nil {
				return nil, errorhandler.NewServiceUnavailable("Perubahan series belum berhasil disimpan. Coba lagi.")
			}
		} else {
			if err := s.seriesRepo.Update(series); err != nil {
				return nil, errorhandler.NewInternalError("Perubahan series belum berhasil disimpan.")
			}
			if err := s.seriesRepo.SyncGenres(series.ID, genres); err != nil {
				return nil, errorhandler.NewServiceUnavailable("Kategori belum berhasil diperbarui. Muat ulang kategori lalu coba lagi.")
			}
		}
	} else if err := s.seriesRepo.Update(series); err != nil {
		return nil, errorhandler.NewInternalError("Perubahan series belum berhasil disimpan.")
	}
	s.invalidateMasterlist(series.ID)

	updated, err := s.seriesRepo.FindByID(series.ID)
	if err != nil {
		return nil, err
	}
	hydrated := s.hydrateSeries(updated)
	if !isPublicSeriesStatus(prevStatus) && isPublicSeriesStatus(hydrated.Status) {
		s.notifyNewSeries(hydrated)
	}
	if prevStatus != "completed" && hydrated.Status == "completed" && s.authorMilestoneHook != nil {
		s.authorMilestoneHook(authorID)
	}
	return hydrated, nil
}

// notifyNewSeries fans out a "new_series" notification to all followers when an author
// publishes a series for the first time (draft -> ongoing/published).
func (s *seriesService) notifyNewSeries(series *models.Series) {
	if s.notifSvc == nil || s.followers == nil || series == nil {
		return
	}
	helper.SafeGo("new-series-notification", func() {
		followerIDs, err := s.followers.ListFollowerIDs(series.AuthorID)
		if err != nil {
			return
		}
		authorName := ResolveAuthorDisplayName(s.userRepo, s.roleProfiles, series)
		title := "Series baru terbit!"
		body := fmt.Sprintf("Serial baru \"%s\" sudah tayang.", series.Title)
		if authorName != "" {
			title = fmt.Sprintf("%s merilis series baru!", authorName)
			body = fmt.Sprintf("Series baru \"%s\" oleh %s sudah tayang. Ketuk untuk mulai membaca.", series.Title, authorName)
		}
		data := map[string]any{
			"series_id":    series.ID,
			"series_title": series.Title,
			"author_id":    series.AuthorID,
			"action_url":   fmt.Sprintf("/series/%d", series.ID),
		}
		if authorName != "" {
			data["author_name"] = authorName
		}
		for _, followerID := range followerIDs {
			if followerID == series.AuthorID {
				continue
			}
			_, _ = s.notifSvc.Create(CreateNotificationInput{
				UserID: followerID,
				Type:   "new_series",
				Title:  title,
				Body:   body,
				Data:   data,
			})
		}
	})
}

func (s *seriesService) Delete(id, authorID uint64) error {
	series, err := s.seriesRepo.FindByID(id)
	if err != nil {
		return errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	if series.AuthorID != authorID {
		return errorhandler.NewForbidden("")
	}
	if err := s.seriesRepo.SoftDelete(id); err != nil {
		return err
	}
	s.invalidateMasterlist(id)
	return nil
}

func (s *seriesService) ListGenres() ([]models.Genre, error) {
	return s.seriesRepo.FindAllGenres()
}

func slugify(s string) string {
	s = strings.ToLower(s)
	s = strings.ReplaceAll(s, " ", "-")
	var b strings.Builder
	for _, r := range s {
		if (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') || r == '-' {
			b.WriteRune(r)
		}
	}
	return strings.Trim(b.String(), "-")
}
