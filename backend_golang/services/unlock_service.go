package services

import (
	"errors"
	"fmt"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/repositories"
)

// AccessInfo describes a reader's relationship to a single episode, used by the
// reader read endpoint to decide whether to serve full pages or a locked preview.
type AccessInfo struct {
	IsPremium bool   // episode costs coins
	IsOwn     bool   // the requesting user is the series author
	Unlocked  bool   // the reader has already paid for this episode
	Status    string // episode status: published/draft/scheduled
	SeriesID  uint64 // series the episode belongs to
	CoinPrice int
}

// HasAccess reports whether the reader may read the full episode content.
func (a AccessInfo) HasAccess() bool {
	return !a.IsPremium || a.IsOwn || a.Unlocked
}

// UnlockResult is returned to the reader after a successful purchase.
type UnlockResult struct {
	CoinsSpent     int `json:"coins_spent"`
	CoinsRemaining int `json:"coins_remaining"`
}

type UnlockService interface {
	GetAccess(userID, episodeID uint64) (*AccessInfo, error)
	Unlock(userID, episodeID uint64) (*UnlockResult, error)
	ListUnlocked(userID uint64, page, perPage int) ([]models.EpisodeUnlock, int64, error)
}

type unlockService struct {
	unlockRepo   repositories.EpisodeUnlockRepository
	episodeRepo  repositories.EpisodeRepository
	seriesRepo   repositories.SeriesRepository
	userRepo     repositories.UserRepository
	roleProfiles repositories.RoleProfileRepository
	notifSvc     NotificationService
	activitySvc  ActivityService
}

// UnlockIdentityWirer attaches RoleProfileRepository so unlock notifications show reader display name.
type UnlockIdentityWirer interface {
	SetRoleProfiles(roleProfiles repositories.RoleProfileRepository)
}

func (s *unlockService) SetRoleProfiles(roleProfiles repositories.RoleProfileRepository) {
	s.roleProfiles = roleProfiles
}

func NewUnlockService(
	unlockRepo repositories.EpisodeUnlockRepository,
	episodeRepo repositories.EpisodeRepository,
	seriesRepo repositories.SeriesRepository,
	userRepo repositories.UserRepository,
	notifSvc NotificationService,
	activitySvc ActivityService,
) UnlockService {
	return &unlockService{
		unlockRepo:  unlockRepo,
		episodeRepo: episodeRepo,
		seriesRepo:  seriesRepo,
		userRepo:    userRepo,
		notifSvc:    notifSvc,
		activitySvc: activitySvc,
	}
}

func (s *unlockService) GetAccess(userID, episodeID uint64) (*AccessInfo, error) {
	ep, err := s.episodeRepo.FindByID(episodeID)
	if err != nil {
		return nil, errorhandler.NewNotFound("Episode tidak ditemukan.")
	}
	series, err := s.seriesRepo.FindByID(ep.SeriesID)
	if err != nil {
		return nil, errorhandler.NewNotFound("Series tidak ditemukan.")
	}

	info := &AccessInfo{
		IsPremium: ep.PriceCoins > 0,
		IsOwn:     series.AuthorID == userID,
		Status:    ep.Status,
		SeriesID:  ep.SeriesID,
		CoinPrice: ep.PriceCoins,
	}
	// Only a paying reader needs an unlock lookup; owners and free episodes skip it.
	if info.IsPremium && !info.IsOwn {
		unlocked, err := s.unlockRepo.IsUnlocked(userID, episodeID)
		if err != nil {
			return nil, errorhandler.NewInternalError("failed to check unlock status")
		}
		info.Unlocked = unlocked
	}
	return info, nil
}

func (s *unlockService) Unlock(userID, episodeID uint64) (*UnlockResult, error) {
	ep, err := s.episodeRepo.FindByID(episodeID)
	if err != nil || ep == nil || ep.Status != "published" || !ExternalEpisodeReadable(ep) {
		return nil, errorhandler.NewNotFound("Episode tidak ditemukan.")
	}

	series, err := s.seriesRepo.FindByID(ep.SeriesID)
	if err != nil || series == nil || series.Status == "draft" {
		return nil, errorhandler.NewNotFound("Episode tidak ditemukan.")
	}
	if ep.PriceCoins <= 0 {
		return nil, errorhandler.NewBadRequest("Episode ini gratis dan bisa langsung dibaca.")
	}
	if series.AuthorID == userID {
		return nil, errorhandler.NewBadRequest("Kamu bisa langsung membaca episode milikmu.")
	}

	if err := s.unlockRepo.Unlock(userID, episodeID, ep.SeriesID, series.AuthorID, ep.PriceCoins); err != nil {
		switch {
		case errors.Is(err, repositories.ErrEpisodeUnavailable):
			return nil, errorhandler.NewNotFound("Episode tidak ditemukan.")
		case errors.Is(err, repositories.ErrEpisodePriceChanged):
			return nil, errorhandler.NewConflict("Harga episode berubah. Buka ulang episode untuk melihat harga terbaru.")
		case errors.Is(err, repositories.ErrAlreadyUnlocked):
			return nil, errorhandler.NewConflict("Episode ini sudah kamu buka.")
		case errors.Is(err, repositories.ErrInsufficientCoins):
			return nil, errorhandler.NewInsufficientCoin()
		default:
			return nil, errorhandler.NewInternalError("failed to unlock episode")
		}
	}

	s.notifyAuthor(series.AuthorID, userID, ep)
	if s.activitySvc != nil {
		authorCoins := ep.PriceCoins * platformsettings.RoyaltyPercent() / 100
		s.activitySvc.RecordSupport(userID, series.AuthorID, ep.PriceCoins, authorCoins)
	}

	remaining := 0
	if reader, err := s.userRepo.FindByID(userID); err == nil {
		remaining = reader.Coins
	}
	return &UnlockResult{CoinsSpent: ep.PriceCoins, CoinsRemaining: remaining}, nil
}

func (s *unlockService) ListUnlocked(userID uint64, page, perPage int) ([]models.EpisodeUnlock, int64, error) {
	return s.unlockRepo.ListByUser(userID, page, perPage)
}

// notifyAuthor raises an episode_unlock notification for the author. Best-effort:
// a notification failure must never fail the purchase.
func (s *unlockService) notifyAuthor(authorID, readerID uint64, ep *models.Episode) {
	if s.notifSvc == nil {
		return
	}
	readerLabel := "Seseorang"
	if ident := ResolveActorIdentityFromRepos(s.userRepo, s.roleProfiles, readerID, models.RoleReader); ident.FormattedLabel() != "" {
		readerLabel = ident.FormattedLabel()
	}
	_, _ = s.notifSvc.Create(CreateNotificationInput{
		UserID: authorID,
		Type:   "episode_unlock",
		Title:  "Episode di-unlock",
		Body:   fmt.Sprintf("%s membuka episode \"%s\" milikmu", readerLabel, ep.Title),
		Data: map[string]any{
			"episode_id":  ep.ID,
			"series_id":   ep.SeriesID,
			"reader_id":   readerID,
			"user_id":     readerID,
			"reader_name": readerLabel,
			"action_url":  fmt.Sprintf("/series/%d", ep.SeriesID),
		},
	})
}
