package reader

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

// daily_reward adalah notifikasi "hadiahnya tersedia", dan level_up jalur klaim
// harian. Keduanya lahir di WalletController, jadi dijaga di sini tanpa Postgres:
// dependensinya dipalsukan dan, untuk endpoint, DB-nya sesi DryRun dengan
// ConnPool yang selalu gagal - statement disusun, tidak ada yang dieksekusi.

// ─── DB DryRun ──────────────────────────────────────────────────────────────

var errDryRunPool = errors.New("reader: test DryRun tidak boleh menyentuh ConnPool")

type dryRunPool struct{}

func (dryRunPool) PrepareContext(context.Context, string) (*sql.Stmt, error) {
	return nil, errDryRunPool
}
func (dryRunPool) ExecContext(context.Context, string, ...any) (sql.Result, error) {
	return nil, errDryRunPool
}
func (dryRunPool) QueryContext(context.Context, string, ...any) (*sql.Rows, error) {
	return nil, errDryRunPool
}
func (dryRunPool) QueryRowContext(context.Context, string, ...any) *sql.Row { return nil }

// newDryRunDB: GORM menyusun SQL tanpa koneksi. Count di jalur status harian
// menghasilkan 0 baris → claimedCount 0 → canClaim true, keadaan "belum klaim".
func newDryRunDB(t *testing.T) *gorm.DB {
	t.Helper()

	db, err := gorm.Open(postgres.New(postgres.Config{Conn: dryRunPool{}}), &gorm.Config{
		DryRun:                 true,
		DisableAutomaticPing:   true,
		SkipDefaultTransaction: true,
	})
	if err != nil {
		t.Fatalf("gorm.Open DryRun: %v", err)
	}
	return db
}

// ─── fakes ──────────────────────────────────────────────────────────────────

// dnNotif merekam notifikasi yang dikirim. Bila `err` diisi, Create gagal -
// persis kondisi produksi saat store/redis bermasalah.
type dnNotif struct {
	services.NotificationService

	mu     sync.Mutex
	inputs []services.CreateNotificationInput
	err    error

	// repo dipakai untuk menandai "sudah terkirim hari ini" supaya dedupe
	// berperilaku seperti tulisan nyata ke ntf_notifications.
	repo *dnNotifRepo
}

func (f *dnNotif) Create(in services.CreateNotificationInput) (*models.Notification, error) {
	f.mu.Lock()
	f.inputs = append(f.inputs, in)
	sendErr := f.err
	f.mu.Unlock()

	if sendErr == nil && f.repo != nil {
		f.repo.mark(in.UserID, in.Type)
	}
	if sendErr != nil {
		return nil, sendErr
	}
	return &models.Notification{UserID: in.UserID, Type: in.Type, Title: in.Title, Body: in.Body}, nil
}

func (f *dnNotif) ofType(notifType string) []services.CreateNotificationInput {
	f.mu.Lock()
	defer f.mu.Unlock()
	var out []services.CreateNotificationInput
	for _, in := range f.inputs {
		if in.Type == notifType {
			out = append(out, in)
		}
	}
	return out
}

func (f *dnNotif) calls() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.inputs)
}

func (f *dnNotif) last() services.CreateNotificationInput {
	f.mu.Lock()
	defer f.mu.Unlock()
	if len(f.inputs) == 0 {
		return services.CreateNotificationInput{}
	}
	return f.inputs[len(f.inputs)-1]
}

// dnNotifRepo meniru ExistsRecent: jawaban "sudah ada" hanya berubah setelah
// sebuah notifikasi benar-benar tercatat (lewat mark).
type dnNotifRepo struct {
	repositories.NotificationRepository

	mu      sync.Mutex
	seen    map[string]bool
	checks  int
	since   []time.Time
	failErr error
}

func newDnNotifRepo() *dnNotifRepo {
	return &dnNotifRepo{seen: map[string]bool{}}
}

func (f *dnNotifRepo) ExistsRecent(userID uint64, notifType string, since time.Time) (bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.checks++
	f.since = append(f.since, since)
	if f.failErr != nil {
		return false, f.failErr
	}
	return f.seen[dedupeKey(userID, notifType)], nil
}

func (f *dnNotifRepo) mark(userID uint64, notifType string) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.seen == nil {
		f.seen = map[string]bool{}
	}
	f.seen[dedupeKey(userID, notifType)] = true
}

func dedupeKey(userID uint64, notifType string) string {
	return notifType + "/" + strconv.FormatUint(userID, 10)
}

func (f *dnNotifRepo) checkCount() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.checks
}

func (f *dnNotifRepo) lastSince() time.Time {
	f.mu.Lock()
	defer f.mu.Unlock()
	if len(f.since) == 0 {
		return time.Time{}
	}
	return f.since[len(f.since)-1]
}

type dnUserRepo struct {
	repositories.UserRepository

	user *models.User
}

func (f *dnUserRepo) FindByID(id uint64) (*models.User, error) {
	if f.user == nil {
		return nil, errors.New("user tidak ada")
	}
	return f.user, nil
}

// ─── helper ─────────────────────────────────────────────────────────────────

func waitFor(t *testing.T, desc string, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(3 * time.Second)
	for time.Now().Before(deadline) {
		if cond() {
			return
		}
		time.Sleep(2 * time.Millisecond)
	}
	t.Fatalf("timeout menunggu %s", desc)
}

// dayStart adalah awal hari WIB - jendela yang sama dengan claimedCount di
// GetDailyStatus, dan nilai yang harus diterima ExistsRecent.
func dayStart() time.Time { return jakartaToday(time.Now()) }

// ─── daily_reward (ketersediaan) ────────────────────────────────────────────

// Inti fitur: satu pengingat per hari, bukan satu per muat layar.
func TestDailyAvailableFiresOncePerDayAcrossFiftyRefreshes(t *testing.T) {
	repo := newDnNotifRepo()
	notif := &dnNotif{repo: repo}
	h := &WalletController{notifSvc: notif, notifRepo: repo}

	for i := 0; i < 50; i++ {
		h.notifyDailyAvailable(7, dayStart(), 3)
	}

	if got := notif.calls(); got != 1 {
		t.Fatalf("Create = %d, mau 1 untuk 50 refresh (inputs=%+v)", got, notif.inputs)
	}
	in := notif.last()
	if in.UserID != 7 || in.Type != "daily_reward" {
		t.Errorf("recipient/tipe = %d/%q, mau 7/daily_reward", in.UserID, in.Type)
	}
	if in.Title == "" || in.Body == "" {
		t.Errorf("Title/Body kosong: %+v", in)
	}
	if !strings.Contains(strings.ToLower(in.Body), "streak 3") {
		t.Errorf("body tidak menyebut streak: %q", in.Body)
	}
	if in.Data["date"] != dayStart().Format("2006-01-02") || in.Data["streak"] != 3 {
		t.Errorf("data = %+v, mau {date,streak}", in.Data)
	}
	// Dedupe harus ditanya setiap kali, bukan sekali lalu di-cache.
	if repo.checkCount() != 50 {
		t.Errorf("ExistsRecent = %d, mau 50", repo.checkCount())
	}
}

// Sudah ada pengingat hari ini → nol tulisan, dan jendela `since` yang dipakai
// adalah awal hari WIB (bukan 24 jam terakhir, yang bisa menembus tengah malam).
func TestDailyAvailableSuppressedByExistsRecent(t *testing.T) {
	repo := newDnNotifRepo()
	repo.mark(7, "daily_reward")
	notif := &dnNotif{repo: repo}
	h := &WalletController{notifSvc: notif, notifRepo: repo}

	start := dayStart()
	h.notifyDailyAvailable(7, start, 0)

	if notif.calls() != 0 {
		t.Fatalf("Create = %d, mau 0 saat ExistsRecent=true: %+v", notif.calls(), notif.inputs)
	}
	if got := repo.lastSince(); !got.Equal(start) {
		t.Errorf("since = %v, mau %v (awal hari WIB)", got, start)
	}
}

// Gagal membaca dedupe: jangan mengirim. Tanpa tahu apakah barisnya sudah ada,
// satu layar yang di-refresh berulang akan menuliskan pengingat ganda.
func TestDailyAvailableFailsClosedWhenDedupeReadFails(t *testing.T) {
	repo := newDnNotifRepo()
	repo.failErr = errors.New("ntf_notifications unreadable")
	notif := &dnNotif{repo: repo}
	h := &WalletController{notifSvc: notif, notifRepo: repo}

	h.notifyDailyAvailable(7, dayStart(), 1)

	if notif.calls() != 0 {
		t.Errorf("Create = %d, mau 0 saat dedupe error", notif.calls())
	}
}

func TestDailyAvailableSilentWhenDepsMissing(t *testing.T) {
	repo := newDnNotifRepo()
	notif := &dnNotif{repo: repo}

	(&WalletController{notifSvc: notif}).notifyDailyAvailable(7, dayStart(), 0)
	(&WalletController{notifRepo: repo}).notifyDailyAvailable(7, dayStart(), 0)
	(&WalletController{}).notifyDailyAvailable(7, dayStart(), 0)
	// userID 0 = tidak ada autentikasi; tidak boleh menulis untuk siapa pun.
	(&WalletController{notifSvc: notif, notifRepo: newDnNotifRepo()}).notifyDailyAvailable(0, dayStart(), 0)

	if notif.calls() != 0 {
		t.Errorf("Create = %d, mau 0 tanpa dependensi", notif.calls())
	}
}

// ─── level_up dari klaim harian ─────────────────────────────────────────────

func TestDailyLevelUpFiresOnceOnRealIncrease(t *testing.T) {
	notif := &dnNotif{}
	h := &WalletController{notifSvc: notif}

	// Satu klaim sukses = satu panggilan (insert atomik di ClaimDailyReward
	// menjamin maksimal satu klaim per hari), dan notifikasinya satu baris.
	h.notifyDailyLevelUp(7, 1, 2, 150)

	if got := len(notif.ofType("level_up")); got != 1 {
		t.Fatalf("level_up = %d, mau 1", got)
	}
	in := notif.last()
	if in.UserID != 7 {
		t.Errorf("recipient = %d, mau 7", in.UserID)
	}
	if in.Data["old_level"] != 1 || in.Data["new_level"] != 2 ||
		in.Data["total_xp"] != 150 || in.Data["source"] != "daily_reward" {
		t.Errorf("data = %+v, mau {old_level,new_level,total_xp,daily_reward}", in.Data)
	}
}

func TestDailyLevelUpSilentWhenLevelUnchanged(t *testing.T) {
	cases := []struct {
		name     string
		old, new int
		total    int
	}{
		{"2 ke 2", 2, 2, 150},
		{"turun (data rusak)", 5, 4, 500},
		{"level maksimum", 20, 20, 999999},
	}
	for _, c := range cases {
		notif := &dnNotif{}
		h := &WalletController{notifSvc: notif}
		h.notifyDailyLevelUp(7, c.old, c.new, c.total)
		if notif.calls() != 0 {
			t.Errorf("%s: Create = %d, mau 0", c.name, notif.calls())
		}
	}
}

func TestDailyLevelUpIgnoresNotifierFailure(t *testing.T) {
	notif := &dnNotif{err: errors.New("notification store unavailable")}
	h := &WalletController{notifSvc: notif}

	// Tidak panic, dan klaim yang sudah commit tidak bisa dibatalkan.
	h.notifyDailyLevelUp(7, 1, 2, 150)
	if notif.calls() != 1 {
		t.Errorf("percobaan kirim = %d, mau 1", notif.calls())
	}
}

func TestDailyLevelUpSilentWithoutNotifier(t *testing.T) {
	h := &WalletController{}
	h.notifyDailyLevelUp(7, 1, 2, 150)
}

// ─── endpoint GET daily-status ──────────────────────────────────────────────

func runDailyStatus(t *testing.T, h *WalletController) (int, map[string]any) {
	t.Helper()

	gin.SetMode(gin.TestMode)
	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(http.MethodGet, "/wallet/daily-status", nil)
	c.Set("user_id", uint(7))
	h.GetDailyStatus(c)

	var body map[string]any
	if err := json.Unmarshal(w.Body.Bytes(), &body); err != nil {
		t.Fatalf("body bukan JSON: %s", w.Body.String())
	}
	return w.Code, body
}

func newStatusController(db *gorm.DB, notif *dnNotif, repo *dnNotifRepo) *WalletController {
	return &WalletController{
		notifSvc:  notif,
		notifRepo: repo,
		userRepo:  &dnUserRepo{user: &models.User{ID: 7, Level: 1, ExpPoints: 40, Coins: 12}},
		db:        db,
	}
}

// Status tetap 200 + can_claim true, dan pengingat hanya satu baris meski
// endpoint dipanggil dua kali.
func TestGetDailyStatusSendsDailyRewardOnce(t *testing.T) {
	db := newDryRunDB(t)
	repo := newDnNotifRepo()
	notif := &dnNotif{repo: repo}
	h := newStatusController(db, notif, repo)

	code, body := runDailyStatus(t, h)
	if code != http.StatusOK {
		t.Fatalf("status = %d, mau 200: %v", code, body)
	}
	if data, _ := body["data"].(map[string]any); data["can_claim"] != true {
		t.Fatalf("can_claim = %v, mau true: %v", data["can_claim"], body)
	}

	// Emit terjadi di luar request (SafeGo): tunggu sampai satuCreate benar-benar
	// selesai, bukan hanya sampai dedupe-nya ditanya.
	waitFor(t, "Create daily_reward pertama", func() bool { return notif.calls() >= 1 })
	if got := notif.ofType("daily_reward"); len(got) != 1 {
		t.Fatalf("daily_reward = %d, mau 1: %+v", len(got), notif.inputs)
	}

	// Muat kedua pada hari yang sama: dedupe menahan, tidak ada baris baru.
	if code, _ := runDailyStatus(t, h); code != http.StatusOK {
		t.Fatalf("status muat kedua = %d", code)
	}
	waitFor(t, "ExistsRecent kedua", func() bool { return repo.checkCount() >= 2 })
	if got := notif.ofType("daily_reward"); len(got) != 1 {
		t.Errorf("daily_reward = %d, mau tetap 1 setelah refresh kedua", len(got))
	}
}

// Notifikasi gagal total (store error) tidak boleh mengubah status maupun
// isi respons layar harian.
func TestGetDailyStatusUnaffectedByNotifierFailure(t *testing.T) {
	db := newDryRunDB(t)
	repo := newDnNotifRepo()
	notif := &dnNotif{repo: repo, err: errors.New("notification store unavailable")}
	h := newStatusController(db, notif, repo)

	code, body := runDailyStatus(t, h)
	if code != http.StatusOK {
		t.Fatalf("status = %d, mau 200: %v", code, body)
	}
	data, _ := body["data"].(map[string]any)
	if data["can_claim"] != true {
		t.Errorf("can_claim = %v, mau true", data["can_claim"])
	}
	if data["level"] != float64(1) || data["coins"] != float64(12) {
		t.Errorf("data saldo/level berubah: %v", data)
	}
	waitFor(t, "percobaan notifikasi", func() bool { return notif.calls() >= 1 })
}
