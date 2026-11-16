package services

import (
	"fmt"

	"aureader/backend/models"
	"aureader/backend/repositories"
)

// optionalNotifier mengambil dependency notifikasi dari daftar variadic.
//
// Semua produser gamifikasi memakai pola "NotificationService opsional": kalau
// tidak dikirim, produsernya diam saja (nil-guard di tiap emit). Variadic
// dipakai - bukan parameter wajib - karena pemanggil lama (cmd/main.go dan test
// tetangga di package ini) masih mengirim daftar argumen lama dan harus tetap
// bisa dikompilasi; wiring yang benar-benar mengirim notifSvc menyusul di main.
func optionalNotifier(list []NotificationService) NotificationService {
	if len(list) > 0 {
		return list[0]
	}
	return nil
}

// XP per source - caps prevent daily farming.
var xpSourceConfig = map[string]struct {
	Amount   int
	DailyCap int // 0 = unlimited
}{
	"login":            {Amount: 10, DailyCap: 10},
	"read_episode":     {Amount: 5, DailyCap: 50},
	"comment":          {Amount: 5, DailyCap: 25},
	"follow":           {Amount: 3, DailyCap: 15},
	"bookmark":         {Amount: 2, DailyCap: 10},
	"like_episode":     {Amount: 1, DailyCap: 10},
	"mission_complete": {Amount: 0, DailyCap: 0}, // XP set by mission itself
}

// XP thresholds per level (level = index+1).
var levelThresholds = []int{
	0, 100, 250, 500, 900, 1400, 2100, 3000, 4200, 5700,
	7500, 10000, 13000, 16500, 20500, 25000, 30000, 36000, 43000, 51000,
}

func CalculateLevel(totalXP int) int {
	level := 1
	for i, threshold := range levelThresholds {
		if totalXP >= threshold {
			level = i + 1
		} else {
			break
		}
	}
	return level
}

type XPService interface {
	AwardXP(userID uint64, source string, customAmount int) (xpEarned int, newLevel int, err error)
	GetUserXP(userID uint64) (*models.UserXP, error)
}

type xpService struct {
	gamRepo  repositories.GamificationRepository
	notifSvc NotificationService
}

// NewXPService membangun pemberi XP. notifSvc opsional: dikirim lewat argumen
// kelima (lihat optionalNotifier) dan menaikkan notifikasi level_up setiap kali
// level user benar-benar naik.
func NewXPService(gamRepo repositories.GamificationRepository, notifSvc ...NotificationService) XPService {
	return &xpService{gamRepo: gamRepo, notifSvc: optionalNotifier(notifSvc)}
}

// LevelUpEvent adalah satu-satunya aturan "kapan sebuah transisi level layak
// diberitahu": hanya kenaikan sesungguhnya. 2→2 (XP masuk tapi belum melewati
// ambang) dan jalur cap tanpa perubahan sama-sama diam. Fungsi murni, jadi
// bisa diuji tanpa database dan dipakai juga oleh jalur klaim harian di
// controller wallet.
func LevelUpEvent(oldLevel, newLevel int) bool { return newLevel > oldLevel }

// LevelUpNotification adalah satu sumber kalimat untuk notifikasi level_up.
// Dua tempat menulis level (XPService.AwardXP dan klaim hadiah harian) wajib
// menampilkan kata-kata yang sama, jadi input-nya dibangun di sini.
func LevelUpNotification(userID uint64, source string, oldLevel, newLevel, totalXP int) CreateNotificationInput {
	return CreateNotificationInput{
		UserID: userID,
		Type:   "level_up",
		Title:  fmt.Sprintf("Kamu naik ke Level %d!", newLevel),
		Body:   fmt.Sprintf("Selamat, level kamu naik dari %d ke %d dengan total %d XP.", oldLevel, newLevel, totalXP),
		Data: map[string]any{
			"old_level": oldLevel,
			"new_level": newLevel,
			"total_xp":  totalXP,
			"source":    source,
		},
	}
}

// AwardXP grants XP to a user respecting daily caps.
// Pass customAmount=0 to use the source default; pass >0 to override (e.g. mission reward).
func (s *xpService) AwardXP(userID uint64, source string, customAmount int) (int, int, error) {
	cfg, known := xpSourceConfig[source]
	if !known && customAmount == 0 {
		return 0, 0, nil // unknown source, no-op
	}

	amount := cfg.Amount
	if customAmount > 0 {
		amount = customAmount
	}
	if amount == 0 {
		return 0, 0, nil
	}

	// Tanggal kalender WIB, bukan time.Now().Truncate(24h) yang memakai zona
	// server (UTC) dan bisa menggeser hari satu tanggal.
	today := jakartaNow()

	// Atomic, cap-aware grant. `granted` is the XP actually awarded today after
	// honouring the daily cap; concurrent awards on the same key are serialised.
	granted, err := s.gamRepo.GrantDailyXP(userID, source, amount, cfg.DailyCap, today)
	if err != nil {
		return 0, 0, err
	}
	if granted == 0 {
		// Cap already reached - report the current level without changing anything.
		level := 1
		if cur, err := s.gamRepo.GetUserXP(userID); err == nil {
			level = cur.CurrentLevel
		}
		return 0, level, nil
	}

	// Apply the granted delta atomically to the cumulative and season totals.
	newTotal, err := s.gamRepo.AddUserXP(userID, granted)
	if err != nil {
		return 0, 0, err
	}
	newLevel := CalculateLevel(newTotal)

	// Level lama = current_level yang masih tersimpan di baris ini. Dibaca
	// SEBELUM SetUserLevel menuliskan level baru, jadi selisih old-vs-new yang
	// diberitahu benar-benar level terakhir yang dilihat user - bukan level yang
	// hanya tersirat dari total XP. Gagal membaca dianggap level 1: untuk user
	// baru, satu pengingat pertama lebih baik daripada tidak ada sama sekali.
	// Satu baca tambahan per grant hanya di jalur yang memang memberi XP (jalur
	// cap sudah lebih dulu keluar), dan pemanggil utamanya (activity queue) sudah
	// di luar request.
	oldLevel := 1
	if cur, err := s.gamRepo.GetUserXP(userID); err == nil && cur != nil && cur.CurrentLevel > 0 {
		oldLevel = cur.CurrentLevel
	}

	_ = s.gamRepo.SetUserLevel(userID, newLevel, newTotal)

	if season, err := s.gamRepo.GetActiveSeason(); err == nil {
		_ = s.gamRepo.AddSeasonXP(userID, season.ID, granted)
	}

	s.notifyLevelUp(userID, source, oldLevel, newLevel, newTotal)

	return granted, newLevel, nil
}

// notifyLevelUp menaikkan level_up setelah level baru benar-benar dipersist.
// Best-effort: notifikasi gagal tidak boleh mengubah hasil AwardXP (pemanggil
// membuang seluruh tiga nilai kembaliannya hari ini).
func (s *xpService) notifyLevelUp(userID uint64, source string, oldLevel, newLevel, totalXP int) {
	if s.notifSvc == nil || !LevelUpEvent(oldLevel, newLevel) {
		return
	}
	_, _ = s.notifSvc.Create(LevelUpNotification(userID, source, oldLevel, newLevel, totalXP))
}

func (s *xpService) GetUserXP(userID uint64) (*models.UserXP, error) {
	return s.gamRepo.GetUserXP(userID)
}

// LevelProgress memecah total XP menjadi level saat ini, XP yang sudah
// terkumpul di level itu, dan XP yang dibutuhkan untuk naik level.
// Pada level maksimum xpNeeded = xpInLevel supaya progress bar penuh, bukan 0.
func LevelProgress(totalXP int) (level, xpInLevel, xpNeeded int) {
	level = CalculateLevel(totalXP)
	floor := levelThresholds[level-1]
	xpInLevel = totalXP - floor
	if level < len(levelThresholds) {
		xpNeeded = levelThresholds[level] - floor
	} else {
		xpNeeded = xpInLevel
	}
	return level, xpInLevel, xpNeeded
}

// DailySource adalah progres XP harian satu sumber beserta cap-nya.
type DailySource struct {
	Source      string `json:"source"`
	Label       string `json:"label"`
	Icon        string `json:"icon"`
	XPEarned    int    `json:"xp_earned"`
	MaxXP       int    `json:"max_xp"`
	ActionCount int    `json:"action_count"`
	MaxActions  int    `json:"max_actions"`
	IsMaxed     bool   `json:"is_maxed"`
}

// dailySourceDisplay menjaga urutan tampilan tetap stabil di klien; hanya
// sumber ber-cap yang ditampilkan (mission_complete tak punya cap tetap).
var dailySourceDisplay = []struct {
	Source string
	Label  string
	Icon   string
}{
	{"login", "Login Harian", ""},
	{"read_episode", "Baca Episode", ""},
	{"comment", "Komentar", ""},
	{"follow", "Follow Author", ""},
	{"bookmark", "Bookmark Seri", ""},
	{"like_episode", "Like Episode", ""},
}

// DailySources memetakan XP yang sudah didapat hari ini per sumber menjadi
// daftar progres + total, memakai cap yang sama dengan AwardXP.
func DailySources(earnedBySource map[string]int) (list []DailySource, totalEarned, totalMax int) {
	list = make([]DailySource, 0, len(dailySourceDisplay))
	for _, d := range dailySourceDisplay {
		cfg := xpSourceConfig[d.Source]
		if cfg.DailyCap <= 0 || cfg.Amount <= 0 {
			continue
		}
		earned := earnedBySource[d.Source]
		if earned > cfg.DailyCap {
			earned = cfg.DailyCap
		}
		list = append(list, DailySource{
			Source:      d.Source,
			Label:       d.Label,
			Icon:        d.Icon,
			XPEarned:    earned,
			MaxXP:       cfg.DailyCap,
			ActionCount: earned / cfg.Amount,
			MaxActions:  cfg.DailyCap / cfg.Amount,
			IsMaxed:     earned >= cfg.DailyCap,
		})
		totalEarned += earned
		totalMax += cfg.DailyCap
	}
	return list, totalEarned, totalMax
}
