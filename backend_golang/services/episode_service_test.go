package services

import (
	"errors"
	"strings"
	"sync"
	"testing"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/repositories"
)

// ─── fakes ──────────────────────────────────────────────────────────────────
//
// Pola house-style: embed interface aslinya, override hanya yang dipakai.
// Notifikasi dibuat asinkron lewat helper.SafeGo, jadi fake menyalurkan setiap
// Create ke kanal ber-buffer dan test menunggu dengan timeout, bukan sleep.

type epRecordedNotif struct {
	userID uint64
	ntype  string
	title  string
	body   string
	data   map[string]any
}

type epFakeNotifSvc struct {
	NotificationService

	mu      sync.Mutex
	created []epRecordedNotif
	fired   chan epRecordedNotif
	err     error
}

func newEPFakeNotifSvc() *epFakeNotifSvc {
	return &epFakeNotifSvc{fired: make(chan epRecordedNotif, 64)}
}

func (f *epFakeNotifSvc) Create(in CreateNotificationInput) (*models.Notification, error) {
	rec := epRecordedNotif{
		userID: in.UserID,
		ntype:  in.Type,
		title:  in.Title,
		body:   in.Body,
		data:   in.Data,
	}
	f.mu.Lock()
	f.created = append(f.created, rec)
	f.mu.Unlock()
	f.fired <- rec
	return nil, f.err
}

func (f *epFakeNotifSvc) snapshot() []epRecordedNotif {
	f.mu.Lock()
	defer f.mu.Unlock()
	return append([]epRecordedNotif(nil), f.created...)
}

// waitFor menuntut n Create tiba dalam batas waktu; lebih dari itu = gagal.
func (f *epFakeNotifSvc) waitFor(t *testing.T, n int) {
	t.Helper()
	for i := 0; i < n; i++ {
		select {
		case <-f.fired:
		case <-time.After(2 * time.Second):
			t.Fatalf("hanya %d/%d notifikasi tiba tepat waktu", i, n)
		}
	}
}

// expectSilence memastikan TIDAK ada Create tambahan yang menyusul.
func (f *epFakeNotifSvc) expectSilence(t *testing.T) {
	t.Helper()
	select {
	case rec := <-f.fired:
		t.Fatalf("notifikasi tak terduga: user %d tipe %q", rec.userID, rec.ntype)
	case <-time.After(150 * time.Millisecond):
	}
}

type epFakeEpisodeRepo struct {
	repositories.EpisodeRepository
	mu              sync.Mutex
	eps             map[uint64]*models.Episode
	listErr         error
	listTotal       int64
	createCalls     int
	modernQuotaErr  error
	modernQuotaFree *bool
}

func (f *epFakeEpisodeRepo) FindByID(id uint64) (*models.Episode, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	ep, ok := f.eps[id]
	if !ok {
		return nil, errors.New("episode tidak ada")
	}
	copied := *ep
	return &copied, nil
}

func (f *epFakeEpisodeRepo) FindPagesByEpisodeID(id uint64) ([]models.Page, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if ep, ok := f.eps[id]; ok {
		return ep.Pages, nil
	}
	return nil, nil
}

func (f *epFakeEpisodeRepo) FindBySeriesID(seriesID uint64, page, perPage int) ([]models.Episode, int64, error) {
	return nil, f.listTotal, f.listErr
}

func (f *epFakeEpisodeRepo) CreateWithNumber(ep *models.Episode, number *float64) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.createCalls++
	if ep.ID == 0 {
		ep.ID = 12
	}
	stored := *ep
	f.eps[ep.ID] = &stored
	return nil
}

func (f *epFakeEpisodeRepo) CreateModernEpisodeWithQuota(ep *models.Episode, number *float64, free bool) error {
	f.modernQuotaFree = &free
	if f.modernQuotaErr != nil {
		return f.modernQuotaErr
	}
	return f.CreateWithNumber(ep, number)
}

func (f *epFakeEpisodeRepo) Update(ep *models.Episode) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	stored := *ep
	f.eps[ep.ID] = &stored
	return nil
}

func (f *epFakeEpisodeRepo) UpdateFields(id, seriesID uint64, fields map[string]interface{}, pages []models.Page) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	ep := f.eps[id]
	if v, ok := fields["title"].(string); ok {
		ep.Title = v
	}
	if v, ok := fields["status"].(string); ok {
		ep.Status = v
		if v == "published" && ep.PublishedAt == nil {
			now := time.Now()
			ep.PublishedAt = &now
		}
	}
	if v, ok := fields["price_coins"].(int); ok {
		ep.PriceCoins = v
	}
	if v, ok := fields["episode_number"].(float64); ok {
		ep.EpisodeNumber = v
	}
	if v, ok := fields["au_script"].(*string); ok {
		ep.AuScript = v
	}
	if pages != nil {
		ep.Pages = pages
	}
	return nil
}

func TestModernEpisodeQuotaFailsClosedWhenCountUnavailable(t *testing.T) {
	repo := &epFakeEpisodeRepo{
		eps:     map[uint64]*models.Episode{},
		listErr: errors.New("count unavailable"),
	}
	seriesRepo := &epFakeSeriesRepo{series: &models.Series{ID: 5, AuthorID: 42, AuType: "modern"}}
	svc := NewEpisodeService(repo, seriesRepo, nil, nil)
	if _, err := svc.Create(5, 42, CreateEpisodeInput{Title: "Episode baru"}); err == nil {
		t.Fatal("quota count error must block creation instead of bypassing the free limit")
	}
	if repo.createCalls != 0 {
		t.Fatalf("episode created despite quota count failure: calls=%d", repo.createCalls)
	}
}

func TestModernEpisodeCreateAtomicQuotaRejectsRaceAndUsesExpiredProAsFree(t *testing.T) {
	repo := &epFakeEpisodeRepo{
		eps:            map[uint64]*models.Episode{},
		listTotal:      2, // preflight passes; the locked write catches a concurrent third episode.
		modernQuotaErr: repositories.ErrModernEpisodeQuota,
	}
	seriesRepo := &epFakeSeriesRepo{series: &models.Series{ID: 5, AuthorID: 42, AuType: "modern"}}
	svc := NewEpisodeService(repo, seriesRepo, nil, nil)
	_, err := svc.Create(5, 42, CreateEpisodeInput{Title: "Race"})
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) || appErr.Code != 403 || !strings.Contains(appErr.Message, "3 episode") || !strings.Contains(appErr.Message, "Author Pro") {
		t.Fatalf("quota race should return a clear 403 upgrade message, got %v", err)
	}
	if repo.createCalls != 0 || repo.modernQuotaFree == nil || !*repo.modernQuotaFree {
		t.Fatalf("race must not insert, atomic writer free flag=%v creates=%d", repo.modernQuotaFree, repo.createCalls)
	}

	expired := time.Now().Add(-time.Hour)
	proRepo := &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{}, listTotal: 2, modernQuotaErr: repositories.ErrModernEpisodeQuota}
	proSeriesRepo := &epFakeSeriesRepo{series: &models.Series{ID: 5, AuthorID: 42, AuType: "modern", Author: models.User{AuthorProUntil: &expired}}}
	proSvc := NewEpisodeService(proRepo, proSeriesRepo, nil, nil)
	if _, err := proSvc.Create(5, 42, CreateEpisodeInput{Title: "Expired Pro"}); err == nil {
		t.Fatal("expired Author Pro should be treated as Free")
	}
	if proRepo.modernQuotaFree == nil || !*proRepo.modernQuotaFree || proRepo.createCalls != 0 {
		t.Fatalf("expired Pro bypassed Free quota: free=%v creates=%d", proRepo.modernQuotaFree, proRepo.createCalls)
	}
}

func TestModernEpisodeRejectsClassicPagePayloads(t *testing.T) {
	image := "episodes/series-5/page.webp"
	repo := &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{11: {ID: 11, SeriesID: 5, Status: "draft"}}}
	seriesRepo := &epFakeSeriesRepo{series: &models.Series{ID: 5, AuthorID: 42, AuType: "modern"}}
	svc := NewEpisodeService(repo, seriesRepo, nil, nil)
	if _, err := svc.Create(5, 42, CreateEpisodeInput{Title: "Page-only", ImageURLs: []string{image}}); err == nil {
		t.Fatal("AU Modern must not accept Classic page payloads")
	} else {
		var appErr *errorhandler.AppError
		if !errors.As(err, &appErr) || appErr.Code != 422 || !strings.Contains(appErr.Message, "AU Classic") {
			t.Fatalf("expected actionable 422 format error, got %v", err)
		}
	}
	if repo.createCalls != 0 {
		t.Fatal("Modern page-only episode was created")
	}
	if _, err := svc.Update(11, 42, UpdateEpisodeInput{ImageURLs: []string{image}}); err == nil {
		t.Fatal("AU Modern update must not accept Classic page payloads")
	}
}

func TestEpisodeScriptRequiresObjectStorage(t *testing.T) {
	svc, _, repo, _ := epFixture("draft", nil)
	raw := `{"scenes":[]}`
	if _, err := svc.Update(11, 42, UpdateEpisodeInput{AuScript: &raw}); err == nil {
		t.Fatal("raw document must not be stored in database without R2")
	}
	if repo.eps[11].AuScript != nil {
		t.Fatal("failed update changed the script")
	}
}

func TestEpisodePublishRejectsEmptyClassicEpisode(t *testing.T) {
	svc, _, repo, _ := epFixture("draft", nil)
	repo.eps[11].Pages = nil
	if err := svc.Publish(11, 42); err == nil {
		t.Fatal("episode tanpa halaman tidak boleh terbit")
	}
	if repo.eps[11].Status == "published" {
		t.Fatal("status berubah padahal publish ditolak")
	}
}

func TestEpisodePublishSetsTimestamp(t *testing.T) {
	svc, _, repo, _ := epFixture("draft", nil)
	repo.eps[11].Pages = []models.Page{{ID: 1}}
	if err := svc.Publish(11, 42); err != nil {
		t.Fatal(err)
	}
	if repo.eps[11].PublishedAt == nil {
		t.Fatal("published timestamp missing")
	}
}

func TestEpisodeUpdateCanClearPages(t *testing.T) {
	svc, _, repo, _ := epFixture("draft", nil)
	repo.eps[11].Pages = []models.Page{{ID: 9}}
	if _, err := svc.Update(11, 42, UpdateEpisodeInput{ImageURLs: []string{}}); err != nil {
		t.Fatal(err)
	}
	if len(repo.eps[11].Pages) != 0 {
		t.Fatal("empty replacement left old pages")
	}
}

type epFakeSeriesRepo struct {
	repositories.SeriesRepository
	series *models.Series
}

func (f *epFakeSeriesRepo) FindByID(id uint64) (*models.Series, error) {
	if f.series == nil || f.series.ID != id {
		return nil, errors.New("series tidak ada")
	}
	return f.series, nil
}

type epFakeFollowers struct {
	mu    sync.Mutex
	ids   []uint64
	err   error
	calls []uint64
}

func (f *epFakeFollowers) ListFollowerIDs(followedID uint64) ([]uint64, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls = append(f.calls, followedID)
	if f.err != nil {
		return nil, f.err
	}
	return append([]uint64(nil), f.ids...), nil
}

func epFixture(status string, followerIDs []uint64) (EpisodeService, *epFakeNotifSvc, *epFakeEpisodeRepo, *epFakeFollowers) {
	epRepo := &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{
		11: {ID: 11, SeriesID: 5, Title: "Babak Kedua", Status: status, Pages: []models.Page{{ID: 1}}},
	}}
	seriesRepo := &epFakeSeriesRepo{series: &models.Series{ID: 5, AuthorID: 42, Title: "Senja Digital"}}
	notif := newEPFakeNotifSvc()
	followers := &epFakeFollowers{ids: followerIDs}
	return NewEpisodeService(epRepo, seriesRepo, notif, followers), notif, epRepo, followers
}

// ─── Publish ─────────────────────────────────────────────────────────────────

func TestPublishDraftFansOutNewEpisodeToEachFollowerExcludingAuthor(t *testing.T) {
	svc, notif, epRepo, followers := epFixture("draft", []uint64{42, 7, 8, 9})

	if err := svc.Publish(11, 42); err != nil {
		t.Fatalf("Publish: %v", err)
	}
	notif.waitFor(t, 3)
	notif.expectSilence(t)

	if got := followers.calls; len(got) != 1 || got[0] != 42 {
		t.Errorf("ListFollowerIDs dipanggil %v, ingin sekali dengan author 42", got)
	}
	if epRepo.eps[11].Status != "published" {
		t.Errorf("status episode = %q, ingin published", epRepo.eps[11].Status)
	}

	want := map[uint64]bool{7: false, 8: false, 9: false}
	for _, rec := range notif.snapshot() {
		if rec.ntype != "new_episode" {
			t.Errorf("tipe = %q, ingin new_episode", rec.ntype)
		}
		if rec.userID == 42 {
			t.Error("author ikut dinotifikasi atas episodenya sendiri")
		}
		if _, ok := want[rec.userID]; !ok {
			t.Errorf("penerima tak terduga: %d", rec.userID)
			continue
		}
		want[rec.userID] = true
		if rec.data["episode_id"] != uint64(11) || rec.data["series_id"] != uint64(5) || rec.data["author_id"] != uint64(42) {
			t.Errorf("data = %v, ingin episode_id/series_id/author_id terisi", rec.data)
		}
	}
	for id, seen := range want {
		if !seen {
			t.Errorf("follower %d tidak menerima notifikasi", id)
		}
	}
}

// Guard transisi: publish kedua pada episode yang sudah published tidak boleh
// menyalakan fan-out lagi (tombol publish bisa ditekn dua kali).
func TestRepublishAlreadyPublishedEpisodeDoesNotReNotify(t *testing.T) {
	svc, notif, _, followers := epFixture("published", []uint64{7, 8})

	if err := svc.Publish(11, 42); err != nil {
		t.Fatalf("Publish kedua: %v", err)
	}
	notif.expectSilence(t)
	if len(followers.calls) != 0 {
		t.Errorf("fan-out tetap jalan (%d panggilan ListFollowerIDs) walau tidak ada transisi", len(followers.calls))
	}
}

func TestPublishWrongAuthorForbiddenAndSilent(t *testing.T) {
	svc, notif, _, followers := epFixture("draft", []uint64{7})

	if err := svc.Publish(11, 999); err == nil {
		t.Fatal("Publish oleh bukan author ingin error")
	}
	notif.expectSilence(t)
	if len(followers.calls) != 0 {
		t.Errorf("fan-out jalan padahal publish ditolak")
	}
}

func TestPublishStillSucceedsWhenNotificationFails(t *testing.T) {
	svc, notif, _, _ := epFixture("draft", []uint64{7})
	notif.err = errors.New("notif svc mati")

	if err := svc.Publish(11, 42); err != nil {
		t.Fatalf("Publish harus tetap sukses: %v", err)
	}
	notif.waitFor(t, 1)
}

func TestPublishFanOutListerErrorIsSoft(t *testing.T) {
	svc, notif, _, followers := epFixture("draft", nil)
	followers.err = errors.New("db mati")

	if err := svc.Publish(11, 42); err != nil {
		t.Fatalf("Publish: %v", err)
	}
	notif.expectSilence(t)
}

func TestPublishWithoutNotificationWiringStillWorks(t *testing.T) {
	epRepo := &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{
		11: {ID: 11, SeriesID: 5, Status: "draft", Pages: []models.Page{{ID: 1}}},
	}}
	seriesRepo := &epFakeSeriesRepo{series: &models.Series{ID: 5, AuthorID: 42}}
	svc := NewEpisodeService(epRepo, seriesRepo, nil, nil)

	if err := svc.Publish(11, 42); err != nil {
		t.Fatalf("Publish dengan notifSvc nil: %v", err)
	}
	if epRepo.eps[11].Status != "published" {
		t.Error("status tidak berubah")
	}
}

// ─── Update: entry point KEDUA menuju published ──────────────────────────────

func TestUpdateStatusTransitionToPublishedNotifiesOnce(t *testing.T) {
	svc, notif, _, _ := epFixture("draft", []uint64{7, 8})
	published := "published"

	if _, err := svc.Update(11, 42, UpdateEpisodeInput{Status: &published}); err != nil {
		t.Fatalf("Update: %v", err)
	}
	notif.waitFor(t, 2)

	// Update kedua dengan status yang sama = tanpa transisi → senyap.
	if _, err := svc.Update(11, 42, UpdateEpisodeInput{Status: &published}); err != nil {
		t.Fatalf("Update kedua: %v", err)
	}
	notif.expectSilence(t)
}

func TestUpdateWithoutStatusChangeDoesNotNotify(t *testing.T) {
	svc, notif, _, _ := epFixture("draft", []uint64{7})
	title := "Judul Baru"

	if _, err := svc.Update(11, 42, UpdateEpisodeInput{Title: &title}); err != nil {
		t.Fatalf("Update: %v", err)
	}
	notif.expectSilence(t)
}

// Publish lalu Update-status published harus tetap satu notifikasi per
// pengikut - guard transisi bekerja lintas kedua entry point.
func TestPublishThenUpdatePublishedDoesNotDoubleNotify(t *testing.T) {
	svc, notif, _, _ := epFixture("draft", []uint64{7})
	published := "published"

	if err := svc.Publish(11, 42); err != nil {
		t.Fatalf("Publish: %v", err)
	}
	notif.waitFor(t, 1)
	if _, err := svc.Update(11, 42, UpdateEpisodeInput{Status: &published}); err != nil {
		t.Fatalf("Update: %v", err)
	}
	notif.expectSilence(t)
	if got := len(notif.snapshot()); got != 1 {
		t.Errorf("total notifikasi = %d, ingin tepat 1", got)
	}
}

func TestUpdateScheduledStatusBlockedForFreeAuthorAndAllowedForPro(t *testing.T) {
	epRepo := &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{
		11: {ID: 11, SeriesID: 5, Title: "Babak Kedua", Status: "draft"},
	}}
	freeSeriesRepo := &epFakeSeriesRepo{series: &models.Series{
		ID:       5,
		AuthorID: 42,
		Title:    "Senja Digital",
		Author:   models.User{ID: 42},
	}}
	freeSvc := NewEpisodeService(epRepo, freeSeriesRepo, nil, nil)

	scheduled := "scheduled"
	if _, err := freeSvc.Update(11, 42, UpdateEpisodeInput{Status: &scheduled}); err == nil {
		t.Fatal("Free author seharusnya ditolak (403) saat menjadwalkan episode")
	}

	future := time.Now().Add(72 * time.Hour)
	proSeriesRepo := &epFakeSeriesRepo{series: &models.Series{
		ID:       5,
		AuthorID: 42,
		Title:    "Senja Digital",
		Author:   models.User{ID: 42, AuthorProUntil: &future},
	}}
	proSvc := NewEpisodeService(epRepo, proSeriesRepo, nil, nil)

	updated, err := proSvc.Update(11, 42, UpdateEpisodeInput{Status: &scheduled})
	if err != nil {
		t.Fatalf("Author Pro seharusnya diizinkan menjadwalkan episode: %v", err)
	}
	if updated.Status != "scheduled" {
		t.Errorf("status = %q, ingin scheduled", updated.Status)
	}
}

func TestPublishIncludesAuthorNameAndActionURLInNewEpisodeNotif(t *testing.T) {
	epRepo := &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{
		11: {ID: 11, SeriesID: 5, Title: "Babak Kedua", Status: "draft", Pages: []models.Page{{ID: 1}}},
	}}
	pen := "Sastra Senja"
	seriesRepo := &epFakeSeriesRepo{series: &models.Series{
		ID:       5,
		AuthorID: 42,
		Title:    "Senja Digital",
		Author:   models.User{ID: 42, Name: "Nama Dasar", PenName: &pen},
	}}
	notif := newEPFakeNotifSvc()
	followers := &epFakeFollowers{ids: []uint64{7}}
	svc := NewEpisodeService(epRepo, seriesRepo, notif, followers)

	if err := svc.Publish(11, 42); err != nil {
		t.Fatalf("Publish: %v", err)
	}
	notif.waitFor(t, 1)
	rec := notif.snapshot()[0]

	if !strings.Contains(rec.title, "Sastra Senja") {
		t.Errorf("title = %q, ingin memuat nama pena author", rec.title)
	}
	if !strings.Contains(rec.body, "Babak Kedua") || !strings.Contains(rec.body, "Senja Digital") {
		t.Errorf("body = %q, ingin memuat judul episode dan series", rec.body)
	}
	if rec.data["author_name"] != "Sastra Senja" ||
		rec.data["series_title"] != "Senja Digital" ||
		rec.data["episode_title"] != "Babak Kedua" ||
		rec.data["action_url"] != "/read/5/11" {
		t.Errorf("data = %v, ingin author_name/series_title/episode_title/action_url terisi", rec.data)
	}
}
