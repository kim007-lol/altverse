package services

import (
	"errors"
	"fmt"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

// activityMissionMap mirrors MissionService.php autoTrack().
var activityMissionMap = map[string][]string{
	"login":        {"daily_login"},
	"read_episode": {"daily_read_5", "weekly_read_25"},
	"comment":      {"daily_comment_3", "weekly_comment_15"},
	"like_episode": {"daily_like_5"},
	"follow":       {"weekly_follow_5"},
	"bookmark":     {"weekly_bookmark_5"},
}

// IsKnownMissionCode melaporkan apakah activityMissionMap akan pernah menaikkan
// progres misi dengan condition_type tersebut. Seeder memakai ini agar salah
// ketik kode tidak menghasilkan misi yang mustahil diselesaikan.
func IsKnownMissionCode(code string) bool {
	for _, codes := range activityMissionMap {
		for _, known := range codes {
			if known == code {
				return true
			}
		}
	}
	return false
}

type MissionStatus struct {
	ID          uint64     `json:"id"`
	Title       string     `json:"title"`
	Description *string    `json:"description"`
	Type        string     `json:"type"`
	XPReward    int        `json:"xp_reward"`
	CoinReward  int        `json:"coin_reward"`
	Target      int        `json:"target"`
	Progress    int        `json:"progress"`
	IsCompleted bool       `json:"is_completed"`
	IsClaimed   bool       `json:"is_claimed"`
	CanClaim    bool       `json:"can_claim"`
	CompletedAt *time.Time `json:"completed_at"`
	ClaimedAt   *time.Time `json:"claimed_at"`
}

type ClaimResult struct {
	XPReward   int `json:"xp_reward"`
	CoinReward int `json:"coin_reward"`
}

type MissionService interface {
	GetUserMissions(userID uint64) ([]MissionStatus, error)
	TrackActivity(userID uint64, activity string)
	ClaimReward(userID uint64, missionID uint64) (*ClaimResult, error)
}

type missionService struct {
	gamRepo  repositories.GamificationRepository
	userRepo repositories.UserRepository
	xpSvc    XPService
	defs     *definitionsCache
	notifSvc NotificationService
}

// NewMissionService membangun layanan misi. notifSvc opsional (argumen kelima,
// lihat optionalNotifier) dan menghasilkan notifikasi mission_complete untuk
// setiap klaim yang benar-benar berhasil.
func NewMissionService(
	gamRepo repositories.GamificationRepository,
	userRepo repositories.UserRepository,
	xpSvc XPService,
	defs *definitionsCache,
	notifSvc ...NotificationService,
) MissionService {
	return &missionService{
		gamRepo:  gamRepo,
		userRepo: userRepo,
		xpSvc:    xpSvc,
		defs:     defs,
		notifSvc: optionalNotifier(notifSvc),
	}
}

// GetUserMissions membaca status seluruh misi aktif untuk satu user.
//
// Versi lama memanggil GetUserMission per misi (1 + N query). Sekarang definisi
// misi diambil dari cache dan seluruh baris progres user diambil sekali, lalu
// dipetakan per mission_id — total dua query, dan hanya satu saat cache hangat.
func (s *missionService) GetUserMissions(userID uint64) ([]MissionStatus, error) {
	missions, err := s.defs.activeMissions()
	if err != nil {
		return nil, err
	}

	rows, err := s.gamRepo.GetUserMissionRows(userID)
	if err != nil {
		return nil, err
	}
	byMission := make(map[uint64]*models.UserMission, len(rows))
	for i := range rows {
		byMission[rows[i].MissionID] = &rows[i]
	}

	today := jakartaDate(time.Now())
	weekStart := jakartaWeekStart(time.Now())

	result := make([]MissionStatus, 0, len(missions))
	for _, m := range missions {
		um := byMission[m.ID]

		progress := 0
		var completedAt, claimedAt *time.Time

		if um != nil {
			// Reset stale progress for daily/weekly missions (batas hari WIB).
			needsReset := false
			if m.Type == "daily" && jakartaDate(um.UpdatedAt) != today {
				needsReset = true
			} else if m.Type == "weekly" && jakartaDate(um.UpdatedAt) < weekStart {
				needsReset = true
			}

			if needsReset {
				um.Progress = 0
				um.Status = "in_progress"
				um.CompletedAt = nil
				um.ClaimedAt = nil
				_ = s.gamRepo.UpdateUserMission(um)
			}

			progress = um.Progress
			completedAt = um.CompletedAt
			claimedAt = um.ClaimedAt
		}

		isCompleted := completedAt != nil
		isClaimed := claimedAt != nil

		result = append(result, MissionStatus{
			ID:          m.ID,
			Title:       m.Title,
			Description: m.Description,
			Type:        m.Type,
			XPReward:    m.XPReward,
			CoinReward:  m.CoinReward,
			Target:      m.ConditionValue,
			Progress:    progress,
			IsCompleted: isCompleted,
			IsClaimed:   isClaimed,
			CanClaim:    isCompleted && !isClaimed,
			CompletedAt: completedAt,
			ClaimedAt:   claimedAt,
		})
	}
	return result, nil
}

func (s *missionService) TrackActivity(userID uint64, activity string) {
	codes, ok := activityMissionMap[activity]
	if !ok {
		return
	}
	for _, code := range codes {
		s.trackByCode(userID, code, 1)
	}
}

// trackByCode menaikkan progres satu misi berdasar condition_type.
//
// Definisi misi diambil dari cache (dulu GetActiveMissions per kode, dan satu
// aksi user bisa memicu dua kode), sisanya tetap satu baca + satu tulis supaya
// read-modify-write progres tidak kehilangan kenaikan.
func (s *missionService) trackByCode(userID uint64, code string, increment int) {
	mission, ok := s.defs.missionByCode(code)
	if !ok || mission == nil {
		return
	}

	today := jakartaDate(time.Now())
	weekStart := jakartaWeekStart(time.Now())

	um, err := s.gamRepo.GetUserMission(userID, mission.ID)
	if errors.Is(err, gorm.ErrRecordNotFound) {
		um = &models.UserMission{
			UserID:    userID,
			MissionID: mission.ID,
			Status:    "in_progress",
			Progress:  0,
		}
	} else if err != nil {
		return
	}

	// Once missions: skip if already claimed
	if mission.Type == "onetime" && um.ClaimedAt != nil {
		return
	}

	// Reset if stale (batas hari/minggu WIB)
	if mission.Type == "daily" && jakartaDate(um.UpdatedAt) != today {
		um.Progress = 0
		um.CompletedAt = nil
		um.ClaimedAt = nil
	} else if mission.Type == "weekly" && jakartaDate(um.UpdatedAt) < weekStart {
		um.Progress = 0
		um.CompletedAt = nil
		um.ClaimedAt = nil
	}

	newProgress := um.Progress + increment
	if newProgress > mission.ConditionValue {
		newProgress = mission.ConditionValue
	}
	um.Progress = newProgress

	if newProgress >= mission.ConditionValue && um.CompletedAt == nil {
		now := time.Now()
		um.CompletedAt = &now
		um.Status = "completed"
	}

	_ = s.gamRepo.UpsertUserMission(um)
}

func (s *missionService) ClaimReward(userID uint64, missionID uint64) (*ClaimResult, error) {
	um, err := s.gamRepo.GetUserMission(userID, missionID)
	if err != nil {
		return nil, errorhandler.NewNotFound("Progres misi tidak ditemukan.")
	}
	if um.CompletedAt == nil {
		return nil, errorhandler.NewBadRequest("mission not completed yet")
	}
	if um.ClaimedAt != nil {
		return nil, errorhandler.NewConflict("Hadiah misi ini sudah kamu klaim.")
	}

	mission, ok := s.defs.missionByID(missionID)
	if !ok || mission == nil {
		return nil, errorhandler.NewNotFound("Misi tidak ditemukan.")
	}

	// Atomic claim: only the winner of a double-claim race flips claimed_at,
	// so the reward is granted exactly once.
	claimed, err := s.gamRepo.ClaimMissionReward(userID, missionID)
	if err != nil {
		return nil, errorhandler.NewInternalError("failed to claim reward")
	}
	if !claimed {
		return nil, errorhandler.NewConflict("Hadiah misi ini sudah kamu klaim.")
	}

	if mission.XPReward > 0 {
		_, _, _ = s.xpSvc.AwardXP(userID, "mission_complete", mission.XPReward)
	}
	if mission.CoinReward > 0 {
		// Atomic increment avoids the lost-update race of read-modify-write.
		_ = s.userRepo.AddCoins(userID, mission.CoinReward)
	}

	// mission_complete dikirim hanya di titik ini: flip atomik di atas sudah
	// mengklaim barisnya. Klaim ulangan (atau klaim ganda bersamaan) keluar lewat
	// claimed == false dengan 409 sebelum sampai sini, jadi notifikasinya tepat
	// satu kali per misi yang selesai — termasuk saat ClaimAllMissions mengklaim
	// banyak misi sekaligus (satu notifikasi per misi, sesuai preferensi UI).
	s.notifyMissionComplete(userID, mission)

	return &ClaimResult{XPReward: mission.XPReward, CoinReward: mission.CoinReward}, nil
}

// notifyMissionComplete menaikkan notifikasi mission_complete untuk pemilik misi.
// Best-effort: kegagalan notifikasi tidak boleh membatalkan hadiah yang sudah
// terlanjur diberikan, dan tidak mengubah hasil ClaimReward.
func (s *missionService) notifyMissionComplete(userID uint64, mission *models.Mission) {
	if s.notifSvc == nil || mission == nil {
		return
	}
	_, _ = s.notifSvc.Create(CreateNotificationInput{
		UserID: userID,
		Type:   "mission_complete",
		Title:  fmt.Sprintf("Misi \"%s\" selesai!", mission.Title),
		Body:   fmt.Sprintf("Kamu mendapat %d XP%s dari menyelesaikan misi \"%s\".", mission.XPReward, missionCoinSuffix(mission.CoinReward), mission.Title),
		Data: map[string]any{
			"mission_id": mission.ID,
			"title":      mission.Title,
			"coins":      mission.CoinReward,
			"xp":         mission.XPReward,
		},
	})
}

// missionCoinSuffix menyesuaikan kalimat hadiah saat misi tidak memberi coin,
// supaya body tidak pernah berbunyi "0 koin".
func missionCoinSuffix(coins int) string {
	if coins <= 0 {
		return ""
	}
	return fmt.Sprintf(" dan %d koin", coins)
}
