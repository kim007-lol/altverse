package services

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"

	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/models"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
)

type CreateEpisodeInput struct {
	Title         string
	EpisodeNumber *float64
	PriceCoins    int
	ImageURLs     []string
	AuScript      *string
}

type UpdateEpisodeInput struct {
	Title         *string
	EpisodeNumber *float64
	PriceCoins    *int
	Status        *string
	ImageURLs     []string
	MusicPath     *string
	MusicTitle    *string
	AuScript      *string
}

type EpisodeService interface {
	SetStorage(storage *r2.Client)
	GetByID(id uint64) (*models.Episode, error)
	GetSeriesByID(id uint64) (*models.Series, error)
	VerifySeriesPasscode(seriesID uint64, pin string) (bool, error)
	GetOwned(id, authorID uint64) (*models.Episode, error)
	ListBySeries(seriesID uint64, onlyPublished bool, page, perPage int) ([]models.Episode, int64, error)
	GetPages(episodeID uint64) ([]models.Page, error)
	Create(seriesID, authorID uint64, input CreateEpisodeInput) (*models.Episode, error)
	Update(id, authorID uint64, input UpdateEpisodeInput) (*models.Episode, error)
	Publish(id, authorID uint64) error
	Delete(id, authorID uint64) error
}

// FollowerIDLister adalah sisi repositories.SocialRepository yang dibutuhkan
// episode service untuk fan-out notifikasi new_episode. Interface kecil supaya
// test cukup menaruh satu fake, tanpa membawa seluruh permukaan social repo.
type FollowerIDLister interface {
	ListFollowerIDs(followedID uint64) ([]uint64, error)
}

type episodeService struct {
	episodeRepo repositories.EpisodeRepository
	seriesRepo  repositories.SeriesRepository
	notifSvc    NotificationService
	followers   FollowerIDLister
	storage     *r2.Client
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
}

func (s *episodeService) hydrateEpisode(ep *models.Episode) *models.Episode {
	if ep == nil || s.storage == nil || ep.AuScript == nil || *ep.AuScript == "" {
		return ep
	}
	if resolved, err := s.storage.ResolveAuDocument(context.Background(), *ep.AuScript); err == nil && resolved != "" {
		ep.AuScript = &resolved
	}
	return ep
}

func (s *episodeService) hydrateSeries(series *models.Series) *models.Series {
	if series == nil || s.storage == nil {
		return series
	}
	if series.PhoneConfig != nil && *series.PhoneConfig != "" {
		if resolved, err := s.storage.ResolveAuDocument(context.Background(), *series.PhoneConfig); err == nil && resolved != "" {
			series.PhoneConfig = &resolved
		}
	}
	if series.Characters != nil && *series.Characters != "" {
		if resolved, err := s.storage.ResolveAuDocument(context.Background(), *series.Characters); err == nil && resolved != "" {
			series.Characters = &resolved
		}
	}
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

func (s *episodeService) GetSeriesByID(id uint64) (*models.Series, error) {
	series, err := s.seriesRepo.FindByID(id)
	if err != nil {
		return nil, err
	}
	return s.hydrateSeries(series), nil
}

func (s *episodeService) VerifySeriesPasscode(seriesID uint64, pin string) (bool, error) {
	series, err := s.seriesRepo.FindByID(seriesID)
	if err != nil {
		return false, errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	s.hydrateSeries(series)
	if series.PhoneConfig == nil || *series.PhoneConfig == "" {
		return true, nil
	}
	var cfg struct {
		Passcode string `json:"passcode"`
	}
	if err := json.Unmarshal([]byte(*series.PhoneConfig), &cfg); err != nil {
		return false, nil
	}
	expected := strings.TrimSpace(cfg.Passcode)
	if expected == "" {
		return true, nil
	}
	return strings.TrimSpace(pin) == expected, nil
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
	}
	if err := json.Unmarshal([]byte(*scriptJSON), &payload); err != nil {
		return errorhandler.NewValidation("Format au_script bukan JSON yang valid.")
	}
	if len(payload.Checkpoints) > 3 {
		return errorhandler.NewForbidden("Akun gratis dibatasi maksimal 3 checkpoint per episode AU Modern. Aktifkan Author Pro untuk checkpoint tanpa batas.")
	}
	allScenes := append([]map[string]any{}, payload.Scenes...)
	for _, cp := range payload.Checkpoints {
		allScenes = append(allScenes, cp.Scenes...)
	}
	if len(allScenes) > 15 {
		return errorhandler.NewForbidden("Akun gratis dibatasi maksimal 15 adegan per episode AU Modern. Aktifkan Author Pro untuk adegan tanpa batas.")
	}
	for _, sc := range allScenes {
		if audio, ok := sc["audio_url"].(string); ok && strings.TrimSpace(audio) != "" {
			return errorhandler.NewForbidden("Audio panggilan telepon kustom memerlukan akun Author Pro.")
		}
	}
	return nil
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
	for i := range list {
		s.hydrateEpisode(&list[i])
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

	if err := validateModernQuota(series, input.AuScript); err != nil {
		return nil, err
	}
	if series.AuType == "modern" && !series.Author.IsAuthorPro() {
		_, existingTotal, countErr := s.episodeRepo.FindBySeriesID(seriesID, 1, 10)
		if countErr != nil {
			return nil, errorhandler.NewInternalError("Gagal memeriksa kuota episode.")
		}
		if existingTotal >= 3 {
			return nil, errorhandler.NewForbidden("Akun gratis dibatasi maksimal 3 episode untuk serial AU Modern. Aktifkan Author Pro untuk episode tanpa batas.")
		}
	}
	scriptRef, err := s.storeScriptToR2(seriesID, input.AuScript, nil)
	if err != nil {
		return nil, err
	}
	ep := &models.Episode{
		SeriesID:   seriesID,
		Title:      input.Title,
		PriceCoins: input.PriceCoins,
		AuScript:   scriptRef,
		Status:     "draft",
	}
	for i, url := range input.ImageURLs {
		ep.Pages = append(ep.Pages, models.Page{PageNumber: i + 1, ImageURL: url})
	}
	if err := s.episodeRepo.CreateWithNumber(ep, input.EpisodeNumber); err != nil {
		return nil, episodeMutationError(err, "Gagal membuat episode.")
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
		if *input.Status == "scheduled" && !series.Author.IsAuthorPro() {
			return nil, errorhandler.NewForbidden("Penjadwalan rilis episode otomatis khusus untuk akun Author Pro.")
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

	// Transisi draft → published lewat jalur Update ikut menyalakan new_episode
	// satu kali; publikasi ulang (status sudah published) tidak.
	if prevStatus != "published" && ep.Status == "published" {
		s.notifyNewEpisode(series, ep)
	}

	updated, err := s.episodeRepo.FindByID(ep.ID)
	if err != nil {
		return nil, err
	}
	return s.hydrateEpisode(updated), nil
}

func (s *episodeService) Publish(id, authorID uint64) error {
	ep, err := s.episodeRepo.FindByID(id)
	if err != nil {
		return errorhandler.NewNotFound("Episode tidak ditemukan.")
	}
	series, err := s.seriesRepo.FindByID(ep.SeriesID)
	if err != nil || series.AuthorID != authorID {
		return errorhandler.NewForbidden("")
	}
	// Guard transisi: Publish pada episode yang sudah published tidak boleh
	// menyalakan notifikasi lagi (tombol publish bisa ditekn dua kali).
	wasPublished := ep.Status == "published"
	ep.Status = "published"
	if err := s.episodeRepo.UpdateFields(ep.ID, ep.SeriesID, map[string]interface{}{"status": "published"}, nil); err != nil {
		return episodeMutationError(err, "Gagal menerbitkan episode.")
	}
	if !wasPublished {
		s.notifyNewEpisode(series, ep)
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
	return s.episodeRepo.SoftDelete(id)
}

func episodeMutationError(err error, message string) error {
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
// Gating preferensi terjadi DI DALAM NotificationService.Create — pengikut yang
// mematikan tipe new_episode hanya membayar satu baca preferensi dan tidak
// menghasilkan baris. Untuk author dengan pengikut sangat besar, pertimbangkan
// batch insert / queue terpisah; struktur ini sengaja dipertahankan sederhana
// dan sesuai pola produser lain (episode_unlock, tip_received).
func (s *episodeService) notifyNewEpisode(series *models.Series, ep *models.Episode) {
	if s.notifSvc == nil || s.followers == nil {
		return
	}
	helper.SafeGo("new-episode-notification", func() {
		followerIDs, err := s.followers.ListFollowerIDs(series.AuthorID)
		if err != nil {
			return // fail-soft: kegagalan fan-out tidak mengubah hasil publish
		}
		for _, followerID := range followerIDs {
			if followerID == series.AuthorID {
				continue // author tidak dinotifikasi atas episode miliknya sendiri
			}
			_, _ = s.notifSvc.Create(CreateNotificationInput{
				UserID: followerID,
				Type:   "new_episode",
				Title:  "Episode baru terbit!",
				Body:   fmt.Sprintf("Serial \"%s\" merilis episode baru: \"%s\"", series.Title, ep.Title),
				Data: map[string]any{
					"episode_id": ep.ID,
					"series_id":  series.ID,
					"author_id":  series.AuthorID,
				},
			})
		}
	})
}
