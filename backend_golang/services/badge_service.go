package services

import (
	"aureader/backend/models"
	"aureader/backend/repositories"
)

// Badge condition types (match gam_badges.condition_type).
const (
	BadgeCondFollowers  = "followers_count"
	BadgeCondCoinsSpent = "coins_spent"
	BadgeCondReads      = "episodes_read"
	BadgeCondFollows    = "follows_count"
)

// badgeConditionTypes adalah kondisi yang benar-benar dievaluasi
// CheckAndAwardBadges. Badge dengan kondisi lain tidak akan pernah diberikan.
var badgeConditionTypes = map[string]bool{
	BadgeCondFollowers:  true,
	BadgeCondCoinsSpent: true,
	BadgeCondReads:      true,
	BadgeCondFollows:    true,
}

// IsKnownBadgeCondition melaporkan apakah badge dengan condition_type tersebut
// akan dievaluasi badge service.
func IsKnownBadgeCondition(condition string) bool { return badgeConditionTypes[condition] }

type BadgeService interface {
	CheckAndAwardBadges(userID uint64) []models.Badge
	AwardBadge(userID uint64, slug string) error
	GetUserBadges(userID uint64) ([]models.UserBadge, error)
	GetAllBadges() ([]models.Badge, error)
}

type badgeService struct {
	gamRepo    repositories.GamificationRepository
	socialRepo repositories.SocialRepository
	trackRepo  repositories.TrackingRepository
	defs       *definitionsCache
}

func NewBadgeService(
	gamRepo repositories.GamificationRepository,
	socialRepo repositories.SocialRepository,
	trackRepo repositories.TrackingRepository,
	defs *definitionsCache,
) BadgeService {
	return &badgeService{
		gamRepo:    gamRepo,
		socialRepo: socialRepo,
		trackRepo:  trackRepo,
		defs:       defs,
	}
}

func (s *badgeService) GetAllBadges() ([]models.Badge, error) {
	return s.gamRepo.GetAllBadges()
}

func (s *badgeService) GetUserBadges(userID uint64) ([]models.UserBadge, error) {
	return s.gamRepo.GetUserBadges(userID)
}

func (s *badgeService) AwardBadge(userID uint64, slug string) error {
	badge, err := s.gamRepo.GetBadgeBySlug(slug)
	if err != nil {
		return err
	}
	return s.gamRepo.AwardBadge(userID, badge.ID)
}

// statsFor membaca satu statistik kondisi badge. Setiap statistik punya sumber
// sendiri, jadi hanya kolom yang benar-benar dibutuhkan yang ditanya.
func (s *badgeService) statsFor(userID uint64, need map[string]bool) map[string]int64 {
	stats := make(map[string]int64, len(need))
	if need[BadgeCondFollowers] {
		if n, err := s.socialRepo.CountFollowers(userID); err == nil {
			stats[BadgeCondFollowers] = n
		}
	}
	if need[BadgeCondFollows] {
		if n, err := s.socialRepo.CountFollowing(userID); err == nil {
			stats[BadgeCondFollows] = n
		}
	}
	if need[BadgeCondReads] {
		if n, err := s.trackRepo.CountReadEpisodes(userID); err == nil {
			stats[BadgeCondReads] = n
		}
	}
	// coins_spent dibaca dari ledger (unlock + tip), bukan dari saldo yang bisa
	// berubah karena top-up/withdrawal.
	if need[BadgeCondCoinsSpent] {
		if spent, err := s.gamRepo.GetCoinsSpent(userID); err == nil {
			stats[BadgeCondCoinsSpent] = spent
		}
	}
	return stats
}

// CheckAndAwardBadges evaluates all badge conditions for a user and awards
// any newly earned badges. Returns the list of newly awarded badges.
//
// Dulu evaluator ini memanggil GetAllBadges + tiga paginated count + HasBadge
// satu kali per badge, jadi ~15 query per aksi user. Sekarang:
//   - definisi badge dari cache definisi (0 query saat hangat),
//   - satu query untuk seluruh badge yang sudah dimiliki,
//   - statistik dibaca hanya bila masih ada badge yang belum dimiliki dan
//     butuh statistik itu - user yang sudah punya semua badge tier rendah hanya
//     membayar dua query.
func (s *badgeService) CheckAndAwardBadges(userID uint64) []models.Badge {
	allBadges, err := s.defs.allBadges()
	if err != nil {
		return nil
	}

	owned, err := s.gamRepo.GetUserBadgeIDs(userID)
	if err != nil {
		return nil
	}
	if owned == nil {
		owned = map[uint64]bool{}
	}

	// Cari tahu statistik apa yang benar-benar masih dibutuhkan.
	need := make(map[string]bool)
	for _, badge := range allBadges {
		if owned[badge.ID] || !badgeConditionTypes[badge.ConditionType] {
			continue
		}
		need[badge.ConditionType] = true
	}
	if len(need) == 0 {
		return nil
	}
	stats := s.statsFor(userID, need)

	var newlyAwarded []models.Badge
	for _, badge := range allBadges {
		if owned[badge.ID] || !badgeConditionTypes[badge.ConditionType] {
			continue
		}
		stat, ok := stats[badge.ConditionType]
		if !ok {
			continue
		}
		if int64(badge.ConditionValue) > stat {
			continue
		}
		if err := s.gamRepo.AwardBadge(userID, badge.ID); err != nil {
			continue
		}
		owned[badge.ID] = true
		newlyAwarded = append(newlyAwarded, badge)
	}

	return newlyAwarded
}
