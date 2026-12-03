package services

import (
	"fmt"

	"aureader/backend/models"
	"aureader/backend/repositories"
)

// ActivityService adalah satu pintu efek gamifikasi setelah aksi user:
// progres misi, XP, badge, dan statistik musim. Semua bersifat best-effort -
// kegagalan gamifikasi tidak boleh menggagalkan aksi utama.
//
// Tiga metodenya asynchronous: pemanggil hanya menaruh pekerjaan di antrean dan
// langsung kembali. Angka yang ditulis baru terlihat pada permintaan berikutnya
// (mis. /gamification/missions), dan UI memang membaca ulang setelah aksi.
type ActivityService interface {
	// Record dipanggil setelah aksi sukses (login, baca, komentar, follow,
	// bookmark, like). Nama activity sama dengan sumber XP & pemicu misi.
	Record(userID uint64, activity string)
	// RefreshBadges mengevaluasi badge tanpa menambah progress/XP - dipakai
	// misalnya untuk pemilik author saat follower-nya bertambah.
	RefreshBadges(userID uint64)
	// RecordSupport mencatat dukungan coin reader ke author pada musim aktif.
	// coinsSpent = coin yang dibayar reader, authorCoins = coin yang diterima author.
	RecordSupport(readerID, authorID uint64, coinsSpent, authorCoins int)
	// Close menunggu pekerjaan yang sudah masuk antrean selesai. Dipanggil saat
	// proses dimatikan supaya XP/badge permintaan terakhir tidak hilang.
	Close()
}

type activityService struct {
	missionSvc     MissionService
	xpSvc          XPService
	badgeSvc       BadgeService
	gamRepo        repositories.GamificationRepository
	notifSvc       NotificationService
	syncAuthorTier func(userID uint64)
	queue          *activityQueue
}

// AuthorTierSyncWirer attaches an author tier evaluation hook to ActivityService
// so follower gains and publishing milestones automatically upgrade author_tier.
type AuthorTierSyncWirer interface {
	SetAuthorTierSync(fn func(userID uint64))
}

func (s *activityService) SetAuthorTierSync(fn func(userID uint64)) {
	s.syncAuthorTier = fn
}

// NewActivityService memasang facade gamifikasi. notifSvc opsional (argumen
// kelima, lihat optionalNotifier) dan dipakai untuk badge_earned.
func NewActivityService(
	missionSvc MissionService,
	xpSvc XPService,
	badgeSvc BadgeService,
	gamRepo repositories.GamificationRepository,
	notifSvc ...NotificationService,
) ActivityService {
	s := &activityService{
		missionSvc: missionSvc,
		xpSvc:      xpSvc,
		badgeSvc:   badgeSvc,
		gamRepo:    gamRepo,
		notifSvc:   optionalNotifier(notifSvc),
	}
	s.queue = newActivityQueue(s.handle)
	return s
}

// handle adalah satu-satunya tempat pekerjaan gamifikasi dijalankan: selalu di
// goroutine worker, tidak pernah di goroutine pemanggil.
func (s *activityService) handle(job activityJob) {
	switch job.kind {
	case activityKindRecord:
		s.record(job.userID, job.activity)
	case activityKindRefreshBadges:
		s.refreshBadges(job.userID)
	case activityKindSupport:
		s.recordSupport(job.userID, job.secondID, job.coins, job.coins2)
	}
}

func (s *activityService) Close() {
	if s.queue != nil {
		s.queue.close()
	}
}

// ActivityQueueStats adalah potret sesaat antrean gamifikasi.
type ActivityQueueStats struct {
	Ran     int64 `json:"ran"`
	Dropped int64 `json:"dropped"`
	Pending int   `json:"pending"`
}

// QueueStats dipakai /health/ready. Sengaja TIDAK masuk interface
// ActivityService: yang butuh cukup melakukan type assertion opsional, sehingga
// tiruan di test tidak dipaksa membawa metode yang tidak mereka pakai.
//
// dropped yang naik terus berarti antrean penuh (per-worker macet atau DB lambat)
// - XP/badge user dibuang, bukan ditunda, jadi angka ini yang harus dipantau.
func (s *activityService) QueueStats() ActivityQueueStats {
	ran, dropped, pending := s.queue.stats()
	return ActivityQueueStats{Ran: ran, Dropped: dropped, Pending: pending}
}

func (s *activityService) Record(userID uint64, activity string) {
	if userID == 0 || activity == "" {
		return
	}
	s.queue.submit(activityJob{kind: activityKindRecord, userID: userID, activity: activity})
}

func (s *activityService) RefreshBadges(userID uint64) {
	if userID == 0 {
		return
	}
	s.queue.submit(activityJob{kind: activityKindRefreshBadges, userID: userID})
}

func (s *activityService) RecordSupport(readerID, authorID uint64, coinsSpent, authorCoins int) {
	if readerID == 0 || authorID == 0 {
		return
	}
	s.queue.submit(activityJob{
		kind:     activityKindSupport,
		userID:   readerID,
		secondID: authorID,
		coins:    coinsSpent,
		coins2:   authorCoins,
	})
}

func (s *activityService) record(userID uint64, activity string) {
	if s.missionSvc != nil {
		s.missionSvc.TrackActivity(userID, activity)
	}
	if s.xpSvc != nil {
		if _, known := xpSourceConfig[activity]; known {
			_, _, _ = s.xpSvc.AwardXP(userID, activity, 0)
		}
	}
	s.refreshBadges(userID)
}

// refreshBadges adalah satu-satunya tempat hasil CheckAndAwardBadges dikonsumsi,
// jadi di sinilah badge_earned dikirim - bukan di dalam badgeService.
//
// Alasannya:
//   - Semua jalur pemicu badge (Record, RecordSupport, dan RefreshBadges yang
//     dipanggil controller sosial saat follower bertambah) berhimpit di titik
//     ini, jadi setiap badge baru dinotifikasi tepat satu kali tanpa perlu
//     mengubah setiap call site.
//   - Titik ini sudah berjalan di worker antrean (activity_queue), sehingga
//     dua query notifikasi tambahan per badge tidak pernah menambah latensi
//     request user.
//   - BadgeService tetap murni evaluator dan tidak membawa urusan notifikasi.
func (s *activityService) refreshBadges(userID uint64) {
	if s.badgeSvc != nil {
		newlyAwarded := s.badgeSvc.CheckAndAwardBadges(userID)
		s.notifyBadges(userID, newlyAwarded)
	}
	if s.syncAuthorTier != nil {
		s.syncAuthorTier(userID)
	}
}

// notifyBadges menaikkan satu notifikasi per badge yang BARU diberikan. Slice
// kosong (kasus paling umum) tidak menghasilkan apa pun. Best-effort: error
// notifikasi diabaikan, badge sudah terlanjur tersimpan di DB.
func (s *activityService) notifyBadges(userID uint64, badges []models.Badge) {
	if s.notifSvc == nil || len(badges) == 0 {
		return
	}
	for _, badge := range badges {
		_, _ = s.notifSvc.Create(CreateNotificationInput{
			UserID: userID,
			Type:   "badge_earned",
			Title:  fmt.Sprintf("Badge baru: %s", badge.Name),
			Body:   fmt.Sprintf("Kamu membuka badge \"%s\"! Badge ini sekarang ada di koleksimu.", badge.Name),
			Data: map[string]any{
				"badge_id": badge.ID,
				"slug":     badge.Slug,
				"name":     badge.Name,
			},
		})
	}
}

func (s *activityService) recordSupport(readerID, authorID uint64, coinsSpent, authorCoins int) {
	if s.gamRepo != nil {
		_ = s.gamRepo.AddSeasonSupport(readerID, authorID, coinsSpent)
		_ = s.gamRepo.AddSeasonAuthorEarnings(authorID, authorCoins)
	}
	// Pembelanjaan coin bisa membuka badge coins_spent.
	s.refreshBadges(readerID)
}
