package services

import (
	"errors"
	"sync"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"
)

// level_up hanya boleh berbunyi saat level user BENAR-BENAR naik. Semua kasus di
// bawah menjaga itu tanpa database: repositori XP dipalsukan, dan diff-nya
// sendiri diuji sebagai fungsi murni (LevelUpEvent).

// ─── fake ───────────────────────────────────────────────────────────────────

type lvRepo struct {
	repositories.GamificationRepository

	// persistedLevel = current_level yang tersimpan sebelum grant.
	persistedLevel int
	// granted adalah XP yang benar-benar diberikan GrantDailyXP (0 = cap habis).
	granted int
	// newTotal adalah total XP setelah grant, dikembalikan AddUserXP.
	newTotal int

	mu        sync.Mutex
	setLevel  []int
	readLevel int
}

func (f *lvRepo) GrantDailyXP(userID uint64, source string, amount, dailyCap int, date time.Time) (int, error) {
	return f.granted, nil
}

func (f *lvRepo) GetUserXP(userID uint64) (*models.UserXP, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.readLevel++
	lvl := f.persistedLevel
	if lvl == 0 {
		lvl = 1
	}
	return &models.UserXP{UserID: userID, TotalXP: f.newTotal - f.granted, CurrentLevel: lvl}, nil
}

func (f *lvRepo) AddUserXP(userID uint64, delta int) (int, error) {
	return f.newTotal, nil
}

func (f *lvRepo) SetUserLevel(userID uint64, level, totalXP int) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.setLevel = append(f.setLevel, level)
	return nil
}

func (f *lvRepo) GetActiveSeason() (*models.Season, error) {
	return nil, errors.New("no active season")
}

func (f *lvRepo) writtenLevels() []int {
	f.mu.Lock()
	defer f.mu.Unlock()
	out := make([]int, len(f.setLevel))
	copy(out, f.setLevel)
	return out
}

// levelNotif meniru NotificationService dan menyimpan apa yang dikirim.
type levelNotif struct {
	NotificationService

	mu     sync.Mutex
	inputs []CreateNotificationInput
	err    error
}

func (f *levelNotif) Create(in CreateNotificationInput) (*models.Notification, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.inputs = append(f.inputs, in)
	if f.err != nil {
		return nil, f.err
	}
	return &models.Notification{UserID: in.UserID, Type: in.Type}, nil
}

func (f *levelNotif) calls() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.inputs)
}

func (f *levelNotif) last() CreateNotificationInput {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.inputs[len(f.inputs)-1]
}

// ─── aturan diff: fungsi murni ──────────────────────────────────────────────

func TestLevelUpEventTable(t *testing.T) {
	cases := []struct {
		name     string
		old, new int
		want     bool
	}{
		{"1 ke 2 naik", 1, 2, true},
		{"9 ke 10 naik", 9, 10, true},
		{"2 ke 2 tetap", 2, 2, false},
		{"turun bukan level_up", 5, 4, false},
		{"level maksimum tetap", 20, 20, false},
		{"user baru 1 ke 1", 1, 1, false},
	}
	for _, c := range cases {
		if got := LevelUpEvent(c.old, c.new); got != c.want {
			t.Errorf("%s: LevelUpEvent(%d,%d) = %v, mau %v", c.name, c.old, c.new, got, c.want)
		}
	}
}

// ─── AwardXP ────────────────────────────────────────────────────────────────

// calculateLevel memakai threshold paket, jadi angka di bawah dipilih agar
// cocok: 150 XP = level 2, 300 XP = level 3.
func TestAwardXPFiresLevelUpWhenLevelIncreases(t *testing.T) {
	repo := &lvRepo{persistedLevel: 1, granted: 50, newTotal: 150}
	notif := &levelNotif{}
	svc := NewXPService(repo, notif)

	xpEarned, newLevel, err := svc.AwardXP(7, "read_episode", 0)
	if err != nil {
		t.Fatalf("AwardXP: %v", err)
	}
	if xpEarned != 50 || newLevel != 2 {
		t.Fatalf("AwardXP = (%d,%d), mau (50,2)", xpEarned, newLevel)
	}

	if notif.calls() != 1 {
		t.Fatalf("level_up = %d, mau 1", notif.calls())
	}
	in := notif.last()
	if in.UserID != 7 || in.Type != "level_up" {
		t.Errorf("recipient/tipe = %d/%q, mau 7/level_up", in.UserID, in.Type)
	}
	if in.Title == "" || in.Body == "" {
		t.Errorf("Title/Body kosong: %+v", in)
	}
	if in.Data["old_level"] != 1 || in.Data["new_level"] != 2 ||
		in.Data["total_xp"] != 150 || in.Data["source"] != "read_episode" {
		t.Errorf("data = %+v, mau {old_level,new_level,total_xp,source}", in.Data)
	}
	// Level harus sudah tertulis sebelum notifikasi dikirim.
	if got := repo.writtenLevels(); len(got) != 1 || got[0] != 2 {
		t.Errorf("SetUserLevel = %v, mau [2]", got)
	}
}

// XP bertambah tapi belum melewati ambang: 2→2, diam.
func TestAwardXPSilentWhenLevelUnchanged(t *testing.T) {
	repo := &lvRepo{persistedLevel: 2, granted: 5, newTotal: 150}
	notif := &levelNotif{}
	svc := NewXPService(repo, notif)

	if _, newLevel, err := svc.AwardXP(7, "read_episode", 0); err != nil || newLevel != 2 {
		t.Fatalf("AwardXP = (%d,%v), mau (2,nil)", newLevel, err)
	}
	if notif.calls() != 0 {
		t.Errorf("level_up = %d, mau 0 untuk 2→2: %+v", notif.calls(), notif.inputs)
	}
}

// Cap harian habis: granted == 0, tidak ada tulis level dan tidak ada notifikasi.
func TestAwardXPCappedSourceDoesNotNotify(t *testing.T) {
	repo := &lvRepo{persistedLevel: 2, granted: 0, newTotal: 150}
	notif := &levelNotif{}
	svc := NewXPService(repo, notif)

	xpEarned, newLevel, err := svc.AwardXP(7, "login", 0)
	if err != nil {
		t.Fatalf("AwardXP: %v", err)
	}
	if xpEarned != 0 {
		t.Errorf("xpEarned = %d, mau 0", xpEarned)
	}
	if newLevel != 2 {
		t.Errorf("newLevel = %d, mau level saat ini (2)", newLevel)
	}
	if notif.calls() != 0 {
		t.Errorf("level_up = %d, mau 0 untuk jalur cap", notif.calls())
	}
	if len(repo.writtenLevels()) != 0 {
		t.Errorf("SetUserLevel terpanggil %v, tidak boleh ada tulis level", repo.writtenLevels())
	}
}

// Di ambang level tertinggi tidak ada lagi yang bisa naik.
func TestAwardXPSilentAtMaxLevel(t *testing.T) {
	top := len(levelThresholds)
	repo := &lvRepo{persistedLevel: top, granted: 999999, newTotal: 999999}
	notif := &levelNotif{}
	svc := NewXPService(repo, notif)

	if _, newLevel, _ := svc.AwardXP(7, "mission_complete", 999999); newLevel != top {
		t.Fatalf("newLevel = %d, mau %d", newLevel, top)
	}
	if notif.calls() != 0 {
		t.Errorf("level_up = %d, mau 0 di level maksimum", notif.calls())
	}
}

// Notifikasi gagal tidak boleh mengubah hasil AwardXP - pemanggilnya hari ini
// membuang ketiga nilai kembaliannya, jadi angka yang sama harus tetap keluar.
func TestAwardXPResultUnchangedWhenNotifierFails(t *testing.T) {
	repo := &lvRepo{persistedLevel: 3, granted: 300, newTotal: 1000}
	notif := &levelNotif{err: errors.New("notification store unavailable")}
	svc := NewXPService(repo, notif)

	xpEarned, newLevel, err := svc.AwardXP(7, "mission_complete", 300)
	if err != nil {
		t.Fatalf("AwardXP error karena notifikasi: %v", err)
	}
	// 1000 XP = level 5 (threshold 900), lama 3.
	if xpEarned != 300 || newLevel != 5 {
		t.Errorf("AwardXP = (%d,%d), mau (300,5)", xpEarned, newLevel)
	}
	if notif.calls() != 1 {
		t.Errorf("percobaan kirim = %d, mau 1", notif.calls())
	}
}

// Wiring lama tanpa notifSvc: XP tetap terbit, level tetap tertulis.
func TestAwardXPWorksWithoutNotifier(t *testing.T) {
	repo := &lvRepo{persistedLevel: 1, granted: 50, newTotal: 150}
	svc := NewXPService(repo)

	if _, newLevel, err := svc.AwardXP(7, "read_episode", 0); err != nil || newLevel != 2 {
		t.Fatalf("AwardXP = (%d,%v), mau (2,nil)", newLevel, err)
	}
	if got := repo.writtenLevels(); len(got) != 1 || got[0] != 2 {
		t.Errorf("SetUserLevel = %v, mau [2]", got)
	}
}

// Sumber yang tidak dikenal dengan amount 0 adalah no-op: tidak ada query sama
// sekali, jadi tidak ada juga notifikasi.
func TestAwardXPUnknownSourceIsNoop(t *testing.T) {
	notif := &levelNotif{}
	svc := NewXPService(&lvRepo{persistedLevel: 1, granted: 10, newTotal: 500}, notif)

	xpEarned, newLevel, err := svc.AwardXP(7, "sumber_asing", 0)
	if err != nil || xpEarned != 0 || newLevel != 0 {
		t.Errorf("AwardXP = (%d,%d,%v), mau (0,0,nil)", xpEarned, newLevel, err)
	}
	if notif.calls() != 0 {
		t.Errorf("level_up = %d, mau 0 untuk no-op", notif.calls())
	}
}

// Level lama dibaca sebelum SetUserLevel; kegagalan baca tidak membatalkan XP.
func TestAwardXPTreatsUnreadableLevelAsFirstLevel(t *testing.T) {
	repo := &brokenLevelReader{lvRepo: lvRepo{persistedLevel: 1, granted: 50, newTotal: 150}}
	notif := &levelNotif{}
	svc := NewXPService(repo, notif)

	if _, newLevel, err := svc.AwardXP(7, "read_episode", 0); err != nil || newLevel != 2 {
		t.Fatalf("AwardXP = (%d,%v), mau (2,nil)", newLevel, err)
	}
	// current_level tidak terbaca → dianggap 1, jadi 1→2 tetap terbit sekali.
	if notif.calls() != 1 {
		t.Errorf("level_up = %d, mau 1", notif.calls())
	}
}

type brokenLevelReader struct {
	lvRepo
}

func (b *brokenLevelReader) GetUserXP(userID uint64) (*models.UserXP, error) {
	return nil, errors.New("gam_user_xp unreadable")
}
