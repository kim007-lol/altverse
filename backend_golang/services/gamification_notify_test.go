package services

import (
	"errors"
	"strings"
	"sync"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

// Test ini menjaga produser gamifikasi tetap hidup dan tidak dobel:
// mission_complete dan badge_earned (level_up dijaga xp_service_level_test.go,
// daily_reward dijaga controllers/reader/wallet_daily_notify_test.go).
//
// Palsu di bawah meng-embed interface aslinya dan hanya meng-override metode yang
// benar-benar dipanggil jalur produksi — metode lain panic lewat nil interface,
// yang sekaligus membuktikan produser tidak menyelinap ke query yang tidak perlu.

// ─── fakes ──────────────────────────────────────────────────────────────────

// gnNotif merekam setiap CreateNotificationInput yang dikirim produser.
type gnNotif struct {
	NotificationService

	mu     sync.Mutex
	inputs []CreateNotificationInput
	err    error
}

func (f *gnNotif) Create(in CreateNotificationInput) (*models.Notification, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.inputs = append(f.inputs, in)
	if f.err != nil {
		return nil, f.err
	}
	return &models.Notification{UserID: in.UserID, Type: in.Type, Title: in.Title, Body: in.Body}, nil
}

// ofType menyaring hasil per tipe, dalam urutan pengiriman.
func (f *gnNotif) ofType(notifType string) []CreateNotificationInput {
	f.mu.Lock()
	defer f.mu.Unlock()
	var out []CreateNotificationInput
	for _, in := range f.inputs {
		if in.Type == notifType {
			out = append(out, in)
		}
	}
	return out
}

func (f *gnNotif) totalCalls() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.inputs)
}

// gnMissionRepo menyimpan satu misi + satu baris progres dan mensimulasikan
// flip atomik ClaimMissionReward: klaim pertama menang, klaim berikutnya kalah —
// persis seperti klaim ulangan atau dua request bersamaan di produksi.
type gnMissionRepo struct {
	repositories.GamificationRepository

	mission models.Mission
	row     models.UserMission

	mu     sync.Mutex
	flips  int
	flipEr error
}

func (f *gnMissionRepo) GetActiveMissions() ([]models.Mission, error) {
	return []models.Mission{f.mission}, nil
}

func (f *gnMissionRepo) GetAllBadges() ([]models.Badge, error) { return nil, nil }

func (f *gnMissionRepo) GetUserMission(userID, missionID uint64) (*models.UserMission, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.row.UserID != userID || f.row.MissionID != missionID {
		return nil, gorm.ErrRecordNotFound
	}
	um := f.row
	return &um, nil
}

func (f *gnMissionRepo) ClaimMissionReward(userID, missionID uint64) (bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.flips++
	if f.flipEr != nil {
		return false, f.flipEr
	}
	// Baris di atas sengaja tetap ClaimedAt == nil (meniru race): satu-satunya
	// penjaga duplikasi adalah flip atomik ini.
	return f.flips == 1, nil
}

func (f *gnMissionRepo) flipCount() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.flips
}

type gnUserRepo struct {
	repositories.UserRepository

	mu    sync.Mutex
	coins []int
}

func (f *gnUserRepo) AddCoins(userID uint64, delta int) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.coins = append(f.coins, delta)
	return nil
}

func (f *gnUserRepo) addCoinsCalls() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.coins)
}

// gnXP mencatat panggilan AwardXP tanpa menyentuh database.
type gnXP struct {
	XPService

	mu     sync.Mutex
	awards []string
}

func (f *gnXP) AwardXP(userID uint64, source string, customAmount int) (int, int, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.awards = append(f.awards, source)
	return customAmount, 1, nil
}

func (f *gnXP) awardCount() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.awards)
}

// gnBadgeSvc mengembalikan slice badge "baru" yang sudah diatur test.
type gnBadgeSvc struct {
	BadgeService

	mu    sync.Mutex
	calls int
	given []models.Badge
}

func (f *gnBadgeSvc) CheckAndAwardBadges(userID uint64) []models.Badge {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls++
	return f.given
}

func (f *gnBadgeSvc) callCount() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.calls
}

// ─── mission_complete ───────────────────────────────────────────────────────

func completedMissionRepo() *gnMissionRepo {
	done := time.Now()
	return &gnMissionRepo{
		mission: models.Mission{
			ID: 11, Title: "Baca 5 episode", Type: "daily",
			ConditionType: "daily_read_5", ConditionValue: 5, XPReward: 30, CoinReward: 15,
		},
		row: models.UserMission{UserID: 7, MissionID: 11, Status: "completed", Progress: 5, CompletedAt: &done},
	}
}

func TestMissionClaimNotifiesExactlyOnce(t *testing.T) {
	gam := completedMissionRepo()
	notif := &gnNotif{}
	xp := &gnXP{}
	users := &gnUserRepo{}
	svc := NewMissionService(gam, users, xp, NewDefinitionsCache(gam), notif)

	res, err := svc.ClaimReward(7, 11)
	if err != nil {
		t.Fatalf("ClaimReward: %v", err)
	}
	if res.XPReward != 30 || res.CoinReward != 15 {
		t.Errorf("hadiah = %+v, mau 30 XP / 15 coin", res)
	}

	got := notif.ofType("mission_complete")
	if len(got) != 1 {
		t.Fatalf("mission_complete = %d, mau 1 (inputs=%+v)", len(got), got)
	}
	in := got[0]
	if in.UserID != 7 {
		t.Errorf("recipient = %d, mau 7 (yang mengklaim, bukan orang lain)", in.UserID)
	}
	if in.Title == "" || in.Body == "" {
		t.Errorf("Title/Body kosong: %+v", in)
	}
	// Judul & body harus menyebut nama misi dan hadiahnya, dalam Bahasa Indonesia.
	if !strings.Contains(in.Title, "Baca 5 episode") ||
		!strings.Contains(in.Body, "30 XP") || !strings.Contains(in.Body, "15 koin") {
		t.Errorf("kalimat tidak menyebut misi/hadiah: title=%q body=%q", in.Title, in.Body)
	}
	if in.Data["mission_id"] != uint64(11) || in.Data["title"] != "Baca 5 episode" ||
		in.Data["coins"] != 15 || in.Data["xp"] != 30 {
		t.Errorf("data = %+v, mau {mission_id,title,coins,xp}", in.Data)
	}
}

// Klaim kedua atas misi yang sama harus 409 dan TIDAK menambah notifikasi —
// inilah alasan produsernya duduk setelah flip atomik, bukan sebelumnya.
func TestRepeatMissionClaimDoesNotNotifyAgain(t *testing.T) {
	gam := completedMissionRepo()
	notif := &gnNotif{}
	xp := &gnXP{}
	users := &gnUserRepo{}
	svc := NewMissionService(gam, users, xp, NewDefinitionsCache(gam), notif)

	if _, err := svc.ClaimReward(7, 11); err != nil {
		t.Fatalf("klaim pertama: %v", err)
	}
	if _, err := svc.ClaimReward(7, 11); err == nil {
		t.Fatal("klaim kedua harus ditolak (sudah diklaim)")
	}

	if got := len(notif.ofType("mission_complete")); got != 1 {
		t.Errorf("mission_complete = %d, mau tetap 1 setelah klaim ulangan", got)
	}
	if gam.flipCount() != 2 {
		t.Errorf("flip atomik = %d, mau 2 (klaim kedua harus sampai ke flip)", gam.flipCount())
	}
	// Hadiahnya juga hanya sekali: XP satu panggilan, satu kredit coin.
	if xp.awardCount() != 1 {
		t.Errorf("AwardXP = %d, mau 1", xp.awardCount())
	}
	if users.addCoinsCalls() != 1 {
		t.Errorf("AddCoins = %d, mau 1", users.addCoinsCalls())
	}
}

func TestMissionClaimWithoutCoinKeepsBodyHonest(t *testing.T) {
	gam := completedMissionRepo()
	gam.mission.CoinReward = 0
	notif := &gnNotif{}
	svc := NewMissionService(gam, &gnUserRepo{}, &gnXP{}, NewDefinitionsCache(gam), notif)

	if _, err := svc.ClaimReward(7, 11); err != nil {
		t.Fatalf("ClaimReward: %v", err)
	}
	got := notif.ofType("mission_complete")
	if len(got) != 1 {
		t.Fatalf("mission_complete = %d, mau 1", len(got))
	}
	if strings.Contains(got[0].Body, "0 koin") {
		t.Errorf("body menyebut hadiah kosong: %q", got[0].Body)
	}
}

// Misi yang belum selesai tidak boleh menyentuh notifikasi sama sekali.
func TestUnfinishedMissionNeverNotifies(t *testing.T) {
	gam := completedMissionRepo()
	gam.row.CompletedAt = nil
	notif := &gnNotif{}
	svc := NewMissionService(gam, &gnUserRepo{}, &gnXP{}, NewDefinitionsCache(gam), notif)

	if _, err := svc.ClaimReward(7, 11); err == nil {
		t.Fatal("klaim misi belum selesai harus gagal")
	}
	if notif.totalCalls() != 0 {
		t.Errorf("Create = %d, mau 0: %+v", notif.totalCalls(), notif.inputs)
	}
	if gam.flipCount() != 0 {
		t.Errorf("flip atomik = %d, mau 0", gam.flipCount())
	}
}

// Notifikasi gagal (preferensi dimatikan, store error) tidak boleh mengubah
// hasil klaim maupun mempanic-kan pemanggil.
func TestMissionClaimResultUnchangedWhenNotifierFails(t *testing.T) {
	gam := completedMissionRepo()
	notif := &gnNotif{err: errors.New("notification store unavailable")}
	svc := NewMissionService(gam, &gnUserRepo{}, &gnXP{}, NewDefinitionsCache(gam), notif)

	res, err := svc.ClaimReward(7, 11)
	if err != nil {
		t.Fatalf("klaim gagal karena notifikasi: %v", err)
	}
	if res == nil || res.XPReward != 30 || res.CoinReward != 15 {
		t.Errorf("hasil = %+v, mau 30/15", res)
	}
	if notif.totalCalls() != 1 {
		t.Errorf("produser mencoba mengirim %d kali, mau 1", notif.totalCalls())
	}
}

// Tanpa notifSvc (wiring lama) klaim tetap jalan dan diam.
func TestMissionClaimWorksWithoutNotifier(t *testing.T) {
	gam := completedMissionRepo()
	svc := NewMissionService(gam, &gnUserRepo{}, &gnXP{}, NewDefinitionsCache(gam))

	res, err := svc.ClaimReward(7, 11)
	if err != nil {
		t.Fatalf("ClaimReward tanpa notifSvc: %v", err)
	}
	if res.XPReward != 30 {
		t.Errorf("hasil = %+v", res)
	}
}

// ─── badge_earned ───────────────────────────────────────────────────────────

func TestBadgeAwardNotifiesOnlyNewBadges(t *testing.T) {
	notif := &gnNotif{}
	badge := &gnBadgeSvc{given: []models.Badge{
		{ID: 5, Name: "Follower 100", Slug: "follower_100"},
		{ID: 9, Name: "Baca 50", Slug: "read_50"},
	}}
	svc := NewActivityService(nil, nil, badge, nil, notif)

	svc.RefreshBadges(7)
	svc.Close()

	got := notif.ofType("badge_earned")
	if len(got) != 2 {
		t.Fatalf("badge_earned = %d, mau 2", len(got))
	}
	for i, in := range got {
		if in.UserID != 7 {
			t.Errorf("[%d] recipient = %d, mau 7", i, in.UserID)
		}
		if in.Title == "" || in.Body == "" {
			t.Errorf("[%d] Title/Body kosong: %+v", i, in)
		}
	}
	if got[0].Data["badge_id"] != uint64(5) || got[0].Data["slug"] != "follower_100" ||
		got[0].Data["name"] != "Follower 100" {
		t.Errorf("data badge pertama = %+v", got[0].Data)
	}
	if got[1].Data["badge_id"] != uint64(9) {
		t.Errorf("data badge kedua = %+v", got[1].Data)
	}
}

// Slice kosong adalah kasus paling umum (tidak ada badge baru) dan harus nol
// notifikasi — hasil inilah yang dulu dibuang begitu saja oleh refreshBadges.
func TestNoNewBadgesMeansNoNotifications(t *testing.T) {
	notif := &gnNotif{}
	svc := NewActivityService(nil, nil, &gnBadgeSvc{}, nil, notif)

	svc.RefreshBadges(7)
	svc.Record(7, "login")
	svc.Close()

	if notif.totalCalls() != 0 {
		t.Errorf("Create = %d, mau 0 untuk badge baru kosong: %+v", notif.totalCalls(), notif.inputs)
	}
}

// Semua jalur pemicu badge berhimpit di refreshBadges, jadi Record (aksi reader)
// dan RecordSupport (pembelanjaan coin) ikut menotifikasi — tepat satu kali per
// badge, dan tanpa memanggil evaluator dua kali.
func TestBadgeNotifyFiresFromRecordAndSupportPaths(t *testing.T) {
	notif := &gnNotif{}
	badge := &gnBadgeSvc{given: []models.Badge{{ID: 3, Name: "Derma", Slug: "derma"}}}
	svc := NewActivityService(nil, nil, badge, nil, notif)

	svc.Record(4, "read_episode")
	svc.RecordSupport(9, 10, 50, 40)
	svc.Close()

	if got := badge.callCount(); got != 2 {
		t.Fatalf("CheckAndAwardBadges = %d, mau 2 (record + support)", got)
	}
	if got := len(notif.ofType("badge_earned")); got != 2 {
		t.Errorf("badge_earned = %d, mau 2", got)
	}
}

func TestBadgeNotifySurvivesNotifierError(t *testing.T) {
	notif := &gnNotif{err: errors.New("redis down")}
	badge := &gnBadgeSvc{given: []models.Badge{{ID: 3, Name: "Derma", Slug: "derma"}}}
	svc := NewActivityService(nil, nil, badge, nil, notif)

	svc.RefreshBadges(7)
	svc.Close()

	if notif.totalCalls() != 1 {
		t.Errorf("Create = %d, mau 1", notif.totalCalls())
	}
}

// Tanpa notifSvc, badge tetap diberikan dan worker tidak panic.
func TestActivityWorksWithoutNotifier(t *testing.T) {
	badge := &gnBadgeSvc{given: []models.Badge{{ID: 3, Name: "Derma", Slug: "derma"}}}
	svc := NewActivityService(nil, nil, badge, nil)

	svc.RefreshBadges(7)
	svc.Close()

	if got := badge.callCount(); got != 1 {
		t.Errorf("CheckAndAwardBadges = %d, mau 1", got)
	}
}
