package services

import (
	"errors"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

// ─── fakes ──────────────────────────────────────────────────────────────────
//
// Tiap fake meng-embed interface aslinya. Method yang TIDAK di-override akan
// memanggil nil interface dan membuat panic - dan itu justru bukti yang dicari:
// evaluator badge tidak boleh lagi memanggil HasBadge satu-per-satu, dan
// evaluator misi tidak boleh memanggil GetUserMission per misi.

type callLog struct {
	mu sync.Mutex
	n  map[string]int
}

func newCallLog() *callLog { return &callLog{n: map[string]int{}} }

func (c *callLog) hit(name string) {
	c.mu.Lock()
	c.n[name]++
	c.mu.Unlock()
}

func (c *callLog) count(name string) int {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.n[name]
}

type supportCall struct {
	readerID    uint64
	authorID    uint64
	coinsSpent  int
	authorCoins int
}

type fakeGamRepo struct {
	repositories.GamificationRepository
	log *callLog

	missions []models.Mission
	badges   []models.Badge
	rows     []models.UserMission
	owned    map[uint64]bool
	spent    int64

	mu       sync.Mutex
	awarded  []uint64
	upserted []models.UserMission
	updated  []models.UserMission
	claims   []uint64
	supports []supportCall
}

func (f *fakeGamRepo) GetActiveMissions() ([]models.Mission, error) {
	f.log.hit("GetActiveMissions")
	return f.missions, nil
}

func (f *fakeGamRepo) GetAllBadges() ([]models.Badge, error) {
	f.log.hit("GetAllBadges")
	return f.badges, nil
}

func (f *fakeGamRepo) GetUserBadgeIDs(userID uint64) (map[uint64]bool, error) {
	f.log.hit("GetUserBadgeIDs")
	f.mu.Lock()
	defer f.mu.Unlock()
	out := make(map[uint64]bool, len(f.owned))
	for id, ok := range f.owned {
		out[id] = ok
	}
	return out, nil
}

func (f *fakeGamRepo) GetCoinsSpent(userID uint64) (int64, error) {
	f.log.hit("GetCoinsSpent")
	return f.spent, nil
}

func (f *fakeGamRepo) AwardBadge(userID, badgeID uint64) error {
	f.log.hit("AwardBadge")
	f.mu.Lock()
	defer f.mu.Unlock()
	f.awarded = append(f.awarded, badgeID)
	if f.owned == nil {
		f.owned = map[uint64]bool{}
	}
	f.owned[badgeID] = true
	return nil
}

func (f *fakeGamRepo) GetUserMissionRows(userID uint64) ([]models.UserMission, error) {
	f.log.hit("GetUserMissionRows")
	f.mu.Lock()
	defer f.mu.Unlock()
	out := make([]models.UserMission, len(f.rows))
	copy(out, f.rows)
	return out, nil
}

func (f *fakeGamRepo) GetUserMission(userID, missionID uint64) (*models.UserMission, error) {
	f.log.hit("GetUserMission")
	f.mu.Lock()
	defer f.mu.Unlock()
	for i := range f.rows {
		if f.rows[i].UserID == userID && f.rows[i].MissionID == missionID {
			um := f.rows[i]
			return &um, nil
		}
	}
	return nil, gorm.ErrRecordNotFound
}

// UpsertUserMission menyimpan baris seperti Postgres + GORM: baris lama diganti
// dan updated_at dimajukan, supaya pemanggil berikutnya melihat progres yang
// benar-benar menumpuk (bukan selalu baris kosong).
func (f *fakeGamRepo) UpsertUserMission(um *models.UserMission) error {
	f.log.hit("UpsertUserMission")
	f.mu.Lock()
	defer f.mu.Unlock()
	cp := *um
	cp.UpdatedAt = time.Now()
	f.upserted = append(f.upserted, cp)
	for i := range f.rows {
		if f.rows[i].UserID == cp.UserID && f.rows[i].MissionID == cp.MissionID {
			f.rows[i] = cp
			return nil
		}
	}
	f.rows = append(f.rows, cp)
	return nil
}

func (f *fakeGamRepo) UpdateUserMission(um *models.UserMission) error {
	f.log.hit("UpdateUserMission")
	f.mu.Lock()
	defer f.mu.Unlock()
	f.updated = append(f.updated, *um)
	return nil
}

func (f *fakeGamRepo) ClaimMissionReward(userID, missionID uint64) (bool, error) {
	f.log.hit("ClaimMissionReward")
	f.mu.Lock()
	defer f.mu.Unlock()
	f.claims = append(f.claims, missionID)
	return true, nil
}

func (f *fakeGamRepo) AddSeasonSupport(userID, authorID uint64, coins int) error {
	f.log.hit("AddSeasonSupport")
	f.mu.Lock()
	defer f.mu.Unlock()
	f.supports = append(f.supports, supportCall{readerID: userID, authorID: authorID, coinsSpent: coins})
	return nil
}

func (f *fakeGamRepo) AddSeasonAuthorEarnings(authorID uint64, coins int) error {
	f.log.hit("AddSeasonAuthorEarnings")
	f.mu.Lock()
	defer f.mu.Unlock()
	f.supports = append(f.supports, supportCall{authorID: authorID, authorCoins: coins})
	return nil
}

type fakeSocialRepo struct {
	repositories.SocialRepository
	log       *callLog
	followers int64
	following int64
}

func (f *fakeSocialRepo) CountFollowers(userID uint64) (int64, error) {
	f.log.hit("CountFollowers")
	return f.followers, nil
}

func (f *fakeSocialRepo) CountFollowing(userID uint64) (int64, error) {
	f.log.hit("CountFollowing")
	return f.following, nil
}

// GetFollowers/GetFollowing sengaja tidak di-override: jalur lama memakai
// keduanya hanya untuk mengambil total, dan panggilan akan panic.

type fakeTrackRepo struct {
	repositories.TrackingRepository
	log   *callLog
	reads int64
}

func (f *fakeTrackRepo) CountReadEpisodes(userID uint64) (int64, error) {
	f.log.hit("CountReadEpisodes")
	return f.reads, nil
}

func (f *fakeTrackRepo) FindReadingHistoriesByUser(userID uint64, page, perPage int) ([]models.ReadingHistory, int64, error) {
	f.log.hit("FindReadingHistoriesByUser")
	return nil, f.reads, nil
}

type fakeUserRepo struct {
	repositories.UserRepository
	log   *callLog
	mu    sync.Mutex
	coins []int
}

func (f *fakeUserRepo) AddCoins(userID uint64, delta int) error {
	f.log.hit("AddCoins")
	f.mu.Lock()
	defer f.mu.Unlock()
	f.coins = append(f.coins, delta)
	return nil
}

type fakeXPService struct {
	log    *callLog
	mu     sync.Mutex
	awards []int
}

func (f *fakeXPService) AwardXP(userID uint64, source string, customAmount int) (int, int, error) {
	f.log.hit("AwardXP:" + source)
	f.mu.Lock()
	defer f.mu.Unlock()
	f.awards = append(f.awards, customAmount)
	return customAmount, 1, nil
}

func (f *fakeXPService) GetUserXP(userID uint64) (*models.UserXP, error) {
	return &models.UserXP{UserID: userID}, nil
}

type fakeBadgeService struct {
	log *callLog
	mu  sync.Mutex

	refresh []uint64
}

func (f *fakeBadgeService) CheckAndAwardBadges(userID uint64) []models.Badge {
	f.log.hit("CheckAndAwardBadges")
	f.mu.Lock()
	defer f.mu.Unlock()
	f.refresh = append(f.refresh, userID)
	return nil
}

func (f *fakeBadgeService) AwardBadge(userID uint64, slug string) error { return nil }

func (f *fakeBadgeService) GetUserBadges(userID uint64) ([]models.UserBadge, error) { return nil, nil }

func (f *fakeBadgeService) GetAllBadges() ([]models.Badge, error) { return nil, nil }

// gateMissionSvc menahan worker di dalam TrackActivity sampai test membuka
// gerbangnya - dipakai untuk membuktikan Record() tidak menunggu.
type gateMissionSvc struct {
	entered chan uint64
	release chan struct{}
	ran     atomic.Int64
}

func newGate() *gateMissionSvc {
	return &gateMissionSvc{entered: make(chan uint64, 4096), release: make(chan struct{})}
}

func (g *gateMissionSvc) TrackActivity(userID uint64, activity string) {
	g.ran.Add(1)
	g.entered <- userID
	<-g.release
}

func (g *gateMissionSvc) GetUserMissions(userID uint64) ([]MissionStatus, error) { return nil, nil }

func (g *gateMissionSvc) ClaimReward(userID, missionID uint64) (*ClaimResult, error) {
	return nil, errors.New("tidak dipakai")
}

// serialMissionSvc mencatat bila dua pekerjaan pernah berjalan bersamaan.
type serialMissionSvc struct {
	mu       sync.Mutex
	inFlight int
	overlaps int
	seen     map[uint64]int
}

func (s *serialMissionSvc) TrackActivity(userID uint64, activity string) {
	s.mu.Lock()
	s.inFlight++
	if s.inFlight > 1 {
		s.overlaps++
	}
	if s.seen == nil {
		s.seen = map[uint64]int{}
	}
	s.seen[userID]++
	s.mu.Unlock()

	time.Sleep(200 * time.Microsecond)

	s.mu.Lock()
	s.inFlight--
	s.mu.Unlock()
}

func (s *serialMissionSvc) GetUserMissions(userID uint64) ([]MissionStatus, error) { return nil, nil }

func (s *serialMissionSvc) ClaimReward(userID, missionID uint64) (*ClaimResult, error) {
	return nil, nil
}

// panicMissionSvc panic pada pekerjaan pertama, seperti definisi misi rusak.
type panicMissionSvc struct {
	mu    sync.Mutex
	calls int
}

func (p *panicMissionSvc) TrackActivity(userID uint64, activity string) {
	p.mu.Lock()
	p.calls++
	first := p.calls == 1
	p.mu.Unlock()
	if first {
		panic("misi rusak")
	}
}

func (p *panicMissionSvc) GetUserMissions(userID uint64) ([]MissionStatus, error) { return nil, nil }

func (p *panicMissionSvc) ClaimReward(userID, missionID uint64) (*ClaimResult, error) {
	return nil, nil
}

// ─── cache definisi ─────────────────────────────────────────────────────────

func TestDefinitionsCacheServesRepeatedLookupsWithOneQuery(t *testing.T) {
	log := newCallLog()
	gam := &fakeGamRepo{log: log, missions: []models.Mission{
		{ID: 1, Title: "Baca 5 episode", Type: "daily", ConditionType: "daily_read_5", ConditionValue: 5},
	}, badges: []models.Badge{{ID: 7, Name: "Ribu Satu", ConditionType: BadgeCondReads, ConditionValue: 5000}}}

	defs := NewDefinitionsCache(gam)

	for i := 0; i < 25; i++ {
		if _, ok := defs.missionByCode("daily_read_5"); !ok {
			t.Fatalf("misi tidak ditemukan pada iterasi %d", i)
		}
		if _, ok := defs.missionByID(1); !ok {
			t.Fatalf("misi per id tidak ditemukan pada iterasi %d", i)
		}
		if _, err := defs.allBadges(); err != nil {
			t.Fatalf("allBadges: %v", err)
		}
	}

	if got := log.count("GetActiveMissions"); got != 1 {
		t.Errorf("GetActiveMissions = %d, mau 1 (25 lookup tidak boleh menambah query)", got)
	}
	if got := log.count("GetAllBadges"); got != 1 {
		t.Errorf("GetAllBadges = %d, mau 1", got)
	}

	// Kode yang memang tidak ada adalah kasus normal: tidak boleh memaksa reload,
	// kalau dipaksa SETIAP aksi user membayar dua query lagi.
	if _, ok := defs.missionByCode("kode_asing"); ok {
		t.Error("missionByCode harus false untuk kode asing")
	}
	if got := log.count("GetActiveMissions"); got != 1 {
		t.Errorf("miss pada kode asing menyegarkan cache: GetActiveMissions = %d", got)
	}
}

func TestDefinitionsCacheExpires(t *testing.T) {
	log := newCallLog()
	gam := &fakeGamRepo{log: log}
	defs := NewDefinitionsCache(gam)

	if _, err := defs.activeMissions(); err != nil {
		t.Fatal(err)
	}
	defs.mu.Lock()
	defs.loadedAt = time.Now().Add(-definitionsTTL - time.Second)
	defs.mu.Unlock()

	if _, err := defs.activeMissions(); err != nil {
		t.Fatal(err)
	}
	if got := log.count("GetActiveMissions"); got != 2 {
		t.Errorf("GetActiveMissions = %d, mau 2 (cache kedaluwarsa harus dimuat ulang)", got)
	}
}

// ─── badge: satu query kepemilikan + statistik malas ─────────────────────────

func ownedBadgeTier(count uint64, nextID uint64) ([]models.Badge, map[uint64]bool) {
	var badges []models.Badge
	owned := map[uint64]bool{}
	for i := uint64(1); i <= count; i++ {
		badges = append(badges, models.Badge{
			ID: i, Name: "lama", Slug: "lama", ConditionType: BadgeCondFollowers, ConditionValue: 1,
		})
		owned[i] = true
	}
	badges = append(badges,
		models.Badge{ID: nextID, Name: "Follower 5", Slug: "f5", ConditionType: BadgeCondFollowers, ConditionValue: 5},
		models.Badge{ID: nextID + 1, Name: "Baca 50", Slug: "r50", ConditionType: BadgeCondReads, ConditionValue: 50},
	)
	return badges, owned
}

func TestBadgeEvaluatorReadsOwnershipOnceAndOnlyNeededStats(t *testing.T) {
	log := newCallLog()
	badges, owned := ownedBadgeTier(12, 100)

	gam := &fakeGamRepo{log: log, badges: badges, owned: owned}
	social := &fakeSocialRepo{log: log, followers: 5, following: 9}
	track := &fakeTrackRepo{log: log, reads: 3}
	svc := NewBadgeService(gam, social, track, NewDefinitionsCache(gam))

	got := svc.CheckAndAwardBadges(1)

	if len(got) != 1 || got[0].ID != 100 {
		t.Fatalf("newlyAwarded = %+v, mau hanya badge 100", got)
	}
	if log.count("GetUserBadgeIDs") != 1 {
		t.Errorf("GetUserBadgeIDs = %d, mau 1", log.count("GetUserBadgeIDs"))
	}
	if log.count("GetAllBadges") != 1 {
		t.Errorf("GetAllBadges = %d, mau 1", log.count("GetAllBadges"))
	}
	if log.count("CountFollowers") != 1 {
		t.Errorf("CountFollowers = %d, mau 1", log.count("CountFollowers"))
	}
	if log.count("CountReadEpisodes") != 1 {
		t.Errorf("CountReadEpisodes = %d, mau 1", log.count("CountReadEpisodes"))
	}
	// Tidak ada badge follows_count/coins_spent → statistiknya tidak ditanya.
	if log.count("CountFollowing") != 0 {
		t.Error("CountFollowing dibaca padahal tidak ada badge yang membutuhkannya")
	}
	if log.count("GetCoinsSpent") != 0 {
		t.Error("GetCoinsSpent dibaca padahal tidak ada badge coins_spent")
	}
	// Jalur lama (halaman penuh yang buang isinya) tidak dipakai lagi.
	if log.count("FindReadingHistoriesByUser") != 0 {
		t.Error("FindReadingHistoriesByUser masih dipakai evaluator badge")
	}

	// Panggilan kedua: badge 100 sudah tercatat dimiliki, jadi hanya statistik
	// yang masih dibutuhkan yang dibaca ulang.
	got = svc.CheckAndAwardBadges(1)
	if len(got) != 0 {
		t.Errorf("badge 101 belum tercapai, dapat %+v", got)
	}
	if log.count("GetAllBadges") != 1 {
		t.Errorf("definisi badge harus tetap ter-cache, GetAllBadges = %d", log.count("GetAllBadges"))
	}
	if log.count("GetUserBadgeIDs") != 2 {
		t.Errorf("kepemilikan badge harus dibaca ulang, GetUserBadgeIDs = %d", log.count("GetUserBadgeIDs"))
	}
	if log.count("CountFollowers") != 1 {
		t.Errorf("followers tidak diperlukan lagi, CountFollowers = %d", log.count("CountFollowers"))
	}
	if log.count("CountReadEpisodes") != 2 {
		t.Errorf("CountReadEpisodes = %d, mau 2", log.count("CountReadEpisodes"))
	}
}

func TestBadgeEvaluatorCoinsSpentFromLedger(t *testing.T) {
	log := newCallLog()
	gam := &fakeGamRepo{log: log, owned: map[uint64]bool{}, spent: 150,
		badges: []models.Badge{{ID: 200, Name: "Derma", Slug: "derma", ConditionType: BadgeCondCoinsSpent, ConditionValue: 100}}}
	social := &fakeSocialRepo{log: log, followers: 999}
	svc := NewBadgeService(gam, social, &fakeTrackRepo{log: log, reads: 999}, NewDefinitionsCache(gam))

	got := svc.CheckAndAwardBadges(1)
	if len(got) != 1 || got[0].ID != 200 {
		t.Fatalf("badge coins_spent tidak diberikan: %+v (spent=%d)", got, gam.spent)
	}
	if social.log.count("CountFollowers") != 0 {
		t.Error("hanya coins_spent yang dibutuhkan")
	}
}

func TestBadgeEvaluatorSkipsUnknownCondition(t *testing.T) {
	log := newCallLog()
	gam := &fakeGamRepo{log: log, owned: map[uint64]bool{},
		badges: []models.Badge{{ID: 300, Name: "Komentar", Slug: "komen", ConditionType: "comments_count", ConditionValue: 1}}}
	social := &fakeSocialRepo{log: log, followers: 999}
	track := &fakeTrackRepo{log: log, reads: 999}
	svc := NewBadgeService(gam, social, track, NewDefinitionsCache(gam))

	if got := svc.CheckAndAwardBadges(1); len(got) != 0 {
		t.Errorf("kondisi tak dikenal tidak boleh dimenangkan: %+v", got)
	}
	if len(gam.awarded) != 0 {
		t.Errorf("AwardBadge terpanggil: %v", gam.awarded)
	}
	// Tidak ada kondisi yang dievaluasi → tidak ada statistik yang ditanya sama sekali.
	if social.log.count("CountFollowers") != 0 || track.log.count("CountReadEpisodes") != 0 {
		t.Error("statistik dibaca padahal tidak ada badge yang bisa dimenangkan")
	}
}

// ─── misi: satu baca bulk, nol query definisi per aksi ───────────────────────

func TestGetUserMissionsReadsProgressInOneQuery(t *testing.T) {
	log := newCallLog()

	var missions []models.Mission
	for i := 0; i < 8; i++ {
		missions = append(missions, models.Mission{
			ID: uint64(100 + i), Title: "misi", Type: "daily",
			ConditionType: "daily_read_5", ConditionValue: 5, XPReward: 10, CoinReward: 20, IsActive: true,
		})
	}

	now := time.Now()
	yesterday := now.AddDate(0, 0, -1)
	done := now
	rows := []models.UserMission{
		{UserID: 1, MissionID: 100, Status: "in_progress", Progress: 3, UpdatedAt: now},
		{UserID: 1, MissionID: 101, Status: "completed", Progress: 5, CompletedAt: &done, UpdatedAt: now},
		// Progres kemarin: harus direset, bukan ditampilkan.
		{UserID: 1, MissionID: 102, Status: "completed", Progress: 5, CompletedAt: &done, UpdatedAt: yesterday},
	}

	gam := &fakeGamRepo{log: log, missions: missions, rows: rows}
	svc := NewMissionService(gam, &fakeUserRepo{log: log}, &fakeXPService{log: log}, NewDefinitionsCache(gam))

	got, err := svc.GetUserMissions(1)
	if err != nil {
		t.Fatalf("GetUserMissions: %v", err)
	}
	if len(got) != 8 {
		t.Fatalf("panjang = %d, mau 8", len(got))
	}
	if log.count("GetUserMissionRows") != 1 {
		t.Errorf("GetUserMissionRows = %d, mau 1", log.count("GetUserMissionRows"))
	}
	if log.count("GetUserMission") != 0 {
		t.Errorf("GetUserMission per misi masih dipakai: %d", log.count("GetUserMission"))
	}
	if log.count("GetActiveMissions") != 1 {
		t.Errorf("GetActiveMissions = %d, mau 1", log.count("GetActiveMissions"))
	}
	if log.count("UpdateUserMission") != 1 {
		t.Errorf("reset stale harus satu tulis, UpdateUserMission = %d", log.count("UpdateUserMission"))
	}

	byID := map[uint64]MissionStatus{}
	for _, m := range got {
		byID[m.ID] = m
	}
	if byID[100].Progress != 3 || byID[100].CanClaim {
		t.Errorf("misi berjalan salah: %+v", byID[100])
	}
	if !byID[101].CanClaim || !byID[101].IsCompleted {
		t.Errorf("misi selesai harus bisa diklaim: %+v", byID[101])
	}
	if byID[102].Progress != 0 || byID[102].IsCompleted || byID[102].CanClaim {
		t.Errorf("misi kemarin tidak direset: %+v", byID[102])
	}
	// Misi tanpa baris progres: nol, bukan error.
	if byID[105].Progress != 0 || byID[105].IsCompleted {
		t.Errorf("misi tanpa progres salah: %+v", byID[105])
	}
}

func TestTrackActivityUsesCachedDefinitions(t *testing.T) {
	log := newCallLog()
	gam := &fakeGamRepo{log: log, missions: []models.Mission{
		{ID: 1, Title: "Baca 5", Type: "daily", ConditionType: "daily_read_5", ConditionValue: 5},
		{ID: 2, Title: "Baca 25", Type: "weekly", ConditionType: "weekly_read_25", ConditionValue: 25},
	}}
	svc := NewMissionService(gam, &fakeUserRepo{log: log}, &fakeXPService{log: log}, NewDefinitionsCache(gam))

	// read_episode memicu dua kode misi.
	for i := 0; i < 30; i++ {
		svc.TrackActivity(1, "read_episode")
	}

	if got := log.count("GetActiveMissions"); got != 1 {
		t.Errorf("GetActiveMissions = %d, mau 1 (dulu 60 untuk 30 aksi)", got)
	}
	if got := log.count("UpsertUserMission"); got != 60 {
		t.Errorf("UpsertUserMission = %d, mau 60", got)
	}
	if got := log.count("GetUserMission"); got != 60 {
		t.Errorf("GetUserMission = %d, mau 60", got)
	}

	// Progres menumpuk dan dijepit pada target masing-masing misi.
	best := map[uint64]int{}
	for _, um := range gam.upserted {
		if um.Progress > best[um.MissionID] {
			best[um.MissionID] = um.Progress
		}
	}
	if best[1] != 5 {
		t.Errorf("progres daily_read_5 = %d, mau dijepit di 5", best[1])
	}
	if best[2] != 25 {
		t.Errorf("progres weekly_read_25 = %d, mau dijepit di 25", best[2])
	}

	// Aktivitas yang tidak punya misi tidak memicu query apa pun.
	before := log.count("GetUserMission")
	svc.TrackActivity(1, "tidak_ada")
	if log.count("GetUserMission") != before {
		t.Error("activity tak dikenal tetap menyentuh database")
	}
}

func TestClaimRewardUsesCachedDefinitions(t *testing.T) {
	log := newCallLog()
	done := time.Now()
	gam := &fakeGamRepo{log: log,
		missions: []models.Mission{{ID: 1, Title: "Baca 5", Type: "daily", ConditionType: "daily_read_5", ConditionValue: 5, XPReward: 10, CoinReward: 0}},
		rows:     []models.UserMission{{UserID: 1, MissionID: 1, Status: "completed", Progress: 5, CompletedAt: &done}},
	}
	xp := &fakeXPService{log: log}
	users := &fakeUserRepo{log: log}
	svc := NewMissionService(gam, users, xp, NewDefinitionsCache(gam))

	res, err := svc.ClaimReward(1, 1)
	if err != nil {
		t.Fatalf("ClaimReward: %v", err)
	}
	if res.XPReward != 10 || res.CoinReward != 0 {
		t.Errorf("hasil = %+v", res)
	}
	if log.count("GetActiveMissions") != 1 {
		t.Errorf("definisi misi dibaca %d kali, mau 1", log.count("GetActiveMissions"))
	}
	if log.count("AwardXP:mission_complete") != 1 {
		t.Errorf("XP misi = %d, mau 1", log.count("AwardXP:mission_complete"))
	}
	if len(users.coins) != 0 {
		t.Errorf("coin = %v, mau kosong (misi tidak memberi koin)", users.coins)
	}

	// Misi tanpa baris progres tetap NotFound.
	if _, err := svc.ClaimReward(1, 999); err == nil {
		t.Error("klaim misi tak dikenal harus gagal")
	}

	// Belum selesai → ditolak sebelum menyentuh definisi.
	gam.rows = append(gam.rows, models.UserMission{UserID: 1, MissionID: 2, Progress: 1})
	if _, err := svc.ClaimReward(1, 2); err == nil {
		t.Error("klaim misi belum selesai harus gagal")
	}
}

// ─── antrean: jalur request tidak menunggu gamifikasi ───────────────────────

func TestActivityRecordDoesNotBlockRequest(t *testing.T) {
	gate := newGate()
	svc := NewActivityService(gate, nil, nil, nil).(*activityService)

	start := time.Now()
	svc.Record(7, "login")
	if d := time.Since(start); d > 100*time.Millisecond {
		t.Fatalf("Record memblokir %v; pekerjaan gamifikasi harus masuk antrean", d)
	}

	select {
	case uid := <-gate.entered:
		if uid != 7 {
			t.Errorf("userID = %d, mau 7", uid)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("pekerjaan tidak pernah dijalankan worker")
	}

	close(gate.release)
	svc.Close()

	if gate.ran.Load() != 1 {
		t.Errorf("TrackActivity = %d, mau 1", gate.ran.Load())
	}
	if ran, dropped, pending := svc.queue.stats(); dropped != 0 || pending != 0 || ran != 1 {
		t.Errorf("stats = ran %d dropped %d pending %d, mau 1/0/0", ran, dropped, pending)
	}
}

func TestActivityIgnoresInvalidInput(t *testing.T) {
	gate := newGate()
	close(gate.release)
	svc := NewActivityService(gate, nil, nil, nil)

	svc.Record(0, "login")
	svc.Record(1, "")
	svc.RefreshBadges(0)
	svc.RecordSupport(0, 2, 10, 10)
	svc.RecordSupport(1, 0, 10, 10)

	svc.Close()
	if gate.ran.Load() != 0 {
		t.Errorf("input tidak tetap diantreakan: %d", gate.ran.Load())
	}
}

func TestSameUserJobsNeverOverlap(t *testing.T) {
	serial := &serialMissionSvc{}
	svc := NewActivityService(serial, nil, nil, nil)

	for i := 0; i < 100; i++ {
		svc.Record(42, "read_episode")
	}
	svc.Close()

	serial.mu.Lock()
	defer serial.mu.Unlock()
	if serial.overlaps != 0 {
		t.Errorf("dua pekerjaan untuk user yang sama berjalan bersamaan %d kali", serial.overlaps)
	}
	if serial.seen[42] != 100 {
		t.Errorf("pekerjaan tersimpan = %d, mau 100", serial.seen[42])
	}
}

func TestQueueDropsWhenFullInsteadOfStalling(t *testing.T) {
	gate := newGate()
	svc := NewActivityService(gate, nil, nil, nil).(*activityService)

	total := activityShardBuffer*2 + 100
	for i := 0; i < total; i++ {
		svc.Record(5, "login") // satu user → satu shard
	}

	ran, dropped, pending := svc.queue.stats()
	if dropped == 0 {
		t.Fatalf("antrean penuh harus membuang pekerjaan (ran=%d pending=%d)", ran, pending)
	}
	if pending > activityShardBuffer {
		t.Errorf("pending = %d, tidak boleh melebihi buffer satu shard (%d)", pending, activityShardBuffer)
	}

	close(gate.release)
	svc.Close()

	ran, dropped, _ = svc.queue.stats()
	if ran+dropped != int64(total) {
		t.Errorf("ran=%d + dropped=%d != total=%d", ran, dropped, total)
	}
}

func TestWorkerSurvivesPanicAndCloseDrains(t *testing.T) {
	log := newCallLog()
	gam := &fakeGamRepo{log: log, owned: map[uint64]bool{},
		badges: []models.Badge{{ID: 9, Name: "Suka", Slug: "suka", ConditionType: BadgeCondFollowers, ConditionValue: 1}}}
	panicky := &panicMissionSvc{}
	badge := &fakeBadgeService{log: log}
	xp := &fakeXPService{log: log}
	svc := NewActivityService(panicky, xp, badge, gam).(*activityService)

	// Pekerjaan pertama panic di TrackActivity; sisanya harus tetap jalan.
	for i := 0; i < 20; i++ {
		svc.Record(uint64(i+1), "like_episode")
	}
	svc.RefreshBadges(9)
	svc.RecordSupport(3, 4, 50, 40)
	svc.Close()

	panicky.mu.Lock()
	calls := panicky.calls
	panicky.mu.Unlock()
	if calls != 20 {
		t.Errorf("TrackActivity = %d, mau 20 (worker mati bila < 20)", calls)
	}
	// Job yang panic berhenti sebelum XP & badge; 19 sisanya jalan.
	if got := xp.log.count("AwardXP:like_episode"); got != 19 {
		t.Errorf("AwardXP = %d, mau 19", got)
	}
	if got := badge.log.count("CheckAndAwardBadges"); got != 21 {
		t.Errorf("CheckAndAwardBadges = %d, mau 21 (19 record + 1 refresh + 1 support)", got)
	}

	supports := gam.supports
	if len(supports) != 2 {
		t.Fatalf("support = %+v, mau 2 catatan (reader + author)", supports)
	}
	if supports[0].coinsSpent != 50 || supports[1].authorCoins != 40 {
		t.Errorf("nilai support salah: %+v", supports)
	}
	// ran hanya menghitung pekerjaan yang selesai tanpa panic: 22 antrean - 1 panic.
	if ran, dropped, pending := svc.queue.stats(); dropped != 0 || pending != 0 || ran != 21 {
		t.Errorf("setelah Close: ran=%d dropped=%d pending=%d, mau 21/0/0", ran, dropped, pending)
	}
}

func TestCloseIsIdempotentAndRejectsLateJobs(t *testing.T) {
	gate := newGate()
	close(gate.release)
	svc := NewActivityService(gate, nil, nil, nil).(*activityService)

	svc.Record(1, "login")
	svc.Close()
	svc.Close()

	// Submit setelah close dibuang diam-diam; mengirim ke channel yang sudah
	// ditutup akan membuat panic.
	svc.Record(1, "login")
	svc.RefreshBadges(2)
	svc.Close()

	if ran, _, pending := svc.queue.stats(); ran != 1 || pending != 0 {
		t.Errorf("ran = %d pending = %d, mau 1/0", ran, pending)
	}
}

func TestRecordSupportRunsSeasonWritesAndReaderBadges(t *testing.T) {
	log := newCallLog()
	gam := &fakeGamRepo{log: log}
	badge := &fakeBadgeService{log: log}
	svc := NewActivityService(nil, nil, badge, gam)

	svc.RecordSupport(11, 22, 100, 80)
	svc.Close()

	if len(gam.supports) != 2 {
		t.Fatalf("support = %+v", gam.supports)
	}
	if gam.supports[0].readerID != 11 || gam.supports[0].authorID != 22 || gam.supports[0].coinsSpent != 100 {
		t.Errorf("support reader salah: %+v", gam.supports[0])
	}
	// Badge hanya direfresh untuk reader yang membelanjakan coin.
	if len(badge.refresh) != 1 || badge.refresh[0] != 11 {
		t.Errorf("badge refresh = %v, mau [11]", badge.refresh)
	}
}
