package services

import (
	"fmt"
	"sync"
	"time"

	"aureader/backend/helper"
	"aureader/backend/models"
	"aureader/backend/repositories"
)

type UpdateProgressInput struct {
	LastReadPage       int
	ProgressPercentage float64
}

type TrackingService interface {
	UpdateProgress(userID, episodeID uint64, input UpdateProgressInput) error
	GetProgress(userID, episodeID uint64) (*models.ReadingHistory, error)
	GetReadingHistory(userID uint64, page, perPage int) ([]models.ReadingHistory, int64, error)
	LogView(episodeID uint64, userID *uint64, ipAddress string) error
}

// trackingService menggunakan bounded worker queue (kapasitas 4096) untuk
// penulisan view log dan coalescing counter view episode. Dengan pola ini,
// lonjakan 100.000+ pembaca serentak tidak akan memblokir thread HTTP maupun
// menghabiskan connection pool PostgreSQL.
type trackingService struct {
	trackingRepo repositories.TrackingRepository
	episodeRepo  repositories.EpisodeRepository
	viewQueue    chan models.ViewLog
	pendingMu    sync.Mutex
	pendingViews map[uint64]int
	viewSeen     map[string]time.Time
}

func NewTrackingService(trackingRepo repositories.TrackingRepository, episodeRepo repositories.EpisodeRepository) TrackingService {
	svc := &trackingService{
		trackingRepo: trackingRepo,
		episodeRepo:  episodeRepo,
		viewQueue:    make(chan models.ViewLog, 4096),
		pendingViews: make(map[uint64]int),
	}
	for i := 0; i < 4; i++ {
		helper.SafeGo("tracking-view-worker", svc.runViewWorker)
	}
	helper.SafeGo("tracking-view-flusher", svc.runCounterFlusher)
	return svc
}

func (s *trackingService) runViewWorker() {
	for entry := range s.viewQueue {
		item := entry
		if s.trackingRepo != nil {
			_ = s.trackingRepo.LogView(&item)
		}
	}
}

func (s *trackingService) runCounterFlusher() {
	ticker := time.NewTicker(1500 * time.Millisecond)
	defer ticker.Stop()
	for range ticker.C {
		s.flushPendingCounters()
	}
}

func (s *trackingService) flushPendingCounters() {
	s.pendingMu.Lock()
	if len(s.pendingViews) == 0 {
		s.pendingMu.Unlock()
		return
	}
	batch := s.pendingViews
	s.pendingViews = make(map[uint64]int, len(batch))
	s.pendingMu.Unlock()

	if s.episodeRepo == nil {
		return
	}
	for epID, count := range batch {
		for i := 0; i < count; i++ {
			_ = s.episodeRepo.IncrementViews(epID)
		}
	}
}

func (s *trackingService) UpdateProgress(userID, episodeID uint64, input UpdateProgressInput) error {
	history := &models.ReadingHistory{
		UserID:             userID,
		EpisodeID:          episodeID,
		LastReadPage:       input.LastReadPage,
		ProgressPercentage: input.ProgressPercentage,
	}
	return s.trackingRepo.UpsertReadingHistory(history)
}

func (s *trackingService) GetProgress(userID, episodeID uint64) (*models.ReadingHistory, error) {
	return s.trackingRepo.FindReadingHistory(userID, episodeID)
}

func (s *trackingService) GetReadingHistory(userID uint64, page, perPage int) ([]models.ReadingHistory, int64, error) {
	return s.trackingRepo.FindReadingHistoriesByUser(userID, page, perPage)
}

func (s *trackingService) LogView(episodeID uint64, userID *uint64, ipAddress string) error {
	ipCopy := ipAddress
	entry := models.ViewLog{
		EpisodeID: episodeID,
		UserID:    userID,
		IPAddress: &ipCopy,
	}

	s.pendingMu.Lock()
	now := time.Now()
	subject := "ip:" + ipAddress
	if userID != nil && *userID != 0 {
		subject = fmt.Sprintf("user:%d", *userID)
	}
	key := fmt.Sprintf("%d:%s", episodeID, subject)
	if s.viewSeen == nil {
		s.viewSeen = make(map[string]time.Time)
	}
	if until, exists := s.viewSeen[key]; exists && now.Before(until) {
		s.pendingMu.Unlock()
		return nil
	}
	// Bound anonymous traffic memory and collapse reload/page-turn duplicates.
	if len(s.viewSeen) >= 16384 {
		for candidate, until := range s.viewSeen {
			if !now.Before(until) {
				delete(s.viewSeen, candidate)
			}
		}
		if len(s.viewSeen) >= 16384 {
			s.pendingMu.Unlock()
			return nil
		}
	}
	s.viewSeen[key] = now.Add(30 * time.Minute)
	s.pendingViews[episodeID]++
	s.pendingMu.Unlock()

	// Non-blocking enqueue: saat terjadi lonjakan trafik ekstrem, telemetri
	// berlebih dilepas dengan aman tanpa membuat pembaca gagal memuat episode.
	select {
	case s.viewQueue <- entry:
	default:
		if s.trackingRepo != nil {
			_ = s.trackingRepo.LogView(&entry)
		}
	}
	return nil
}
