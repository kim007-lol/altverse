package services

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"
)

// ─── Fakes ───────────────────────────────────────────────────────────────────
//
// Mengikuti gaya services/gamification_batch_test.go: fake meng-embed interface
// aslinya dan hanya meng-override method yang benar-benar dipanggil jalur yang
// diuji. Method lain memanggil interface nil → panic, dan itu bukti yang dicari:
// Create tidak boleh memanggil apa pun di luar ListPreferences/Create, dan
// noopPush tidak boleh membaca store token sama sekali.

type fakeNotifRepo struct {
	repositories.NotificationRepository

	created  []models.Notification
	prefs    []models.NotificationPreference
	prefsErr error
	saveErr  error
}

func (f *fakeNotifRepo) ListPreferences(uint64) ([]models.NotificationPreference, error) {
	return f.prefs, f.prefsErr
}

func (f *fakeNotifRepo) Create(n *models.Notification) error {
	if f.saveErr != nil {
		return f.saveErr
	}
	n.ID = uint64(len(f.created) + 1)
	n.CreatedAt = time.Unix(1700000000, 0).UTC()
	f.created = append(f.created, *n)
	return nil
}

type pushCall struct {
	userID      uint64
	payload     map[string]any
	hadDeadline bool
}

type recordingPush struct {
	calls     []pushCall
	attempted int
}

func (p *recordingPush) Send(ctx context.Context, userID uint64, payload map[string]any) int {
	_, hadDeadline := ctx.Deadline()
	p.calls = append(p.calls, pushCall{userID: userID, payload: payload, hadDeadline: hadDeadline})
	return p.attempted
}

type panicPush struct{}

func (panicPush) Send(context.Context, uint64, map[string]any) int {
	panic("sender rusak")
}

// silentPush mewakili sender yang gagal total: interface hanya mengembalikan
// jumlah perangkat, jadi "error" terlihat sebagai 0 tanpa efek lain.
type silentPush struct{}

func (silentPush) Send(context.Context, uint64, map[string]any) int { return 0 }

// panickingTokenStore membuktikan noopPush tidak menyentuh penyimpanan: satu
// panggilan ListByUser akan langsung panic (interface nil di-embed, tidak
// ada override).
type panickingTokenStore struct{ deviceTokenStore }

// ─── Katalog tipe ─────────────────────────────────────────────────────────────

func TestNotificationCatalogContainsAnnouncement(t *testing.T) {
	// Katalog naik dari 13 menjadi 14 tipe: announcement dulu tidak terdaftar,
	// padahal controllers/admin/broadcast_controller.go:53 mengirim type itu,
	// sehingga user tidak bisa membisukan broadcast.
	//
	// Naik lagi ke 15 saat series_like_milestone ditambahkan (notifikasi
	// selamat ke author ketika serial menembus ambang suka), lalu ke 16
	// saat new_series ditambahkan (notifikasi series baru untuk pengikut).
	if len(DefaultNotificationTypes) != 16 {
		t.Fatalf("katalog = %d tipe, ingin 16: %#v", len(DefaultNotificationTypes), DefaultNotificationTypes)
	}
	hasMilestone := false
	for _, def := range DefaultNotificationTypes {
		if def.Type == "series_like_milestone" {
			hasMilestone = true
			break
		}
	}
	if !hasMilestone {
		t.Error("series_like_milestone tidak ada di katalog preferensi")
	}

	seen := map[string]bool{}
	for _, def := range DefaultNotificationTypes {
		if def.Type == "" {
			t.Fatal("ada tipe kosong di katalog")
		}
		if seen[def.Type] {
			t.Errorf("tipe %q terdaftar dua kali", def.Type)
		}
		seen[def.Type] = true
		if strings.TrimSpace(def.Description) == "" {
			t.Errorf("tipe %q tidak punya deskripsi", def.Type)
		}
	}
	if !seen["announcement"] {
		t.Error("announcement tidak ada di katalog preferensi")
	}
}

func TestIsKnownNotificationTypeAcceptsAnnouncementRejectsForeignKeys(t *testing.T) {
	// Guard ini yang membuat user bisa opt-out: tipe asing DITOLAK supaya tidak
	// tersimpan sebagai preferensi hantu; konsekuensinya, tipe yang belum
	// terdaftar tidak bisa dimatikan.
	if !IsKnownNotificationType("announcement") {
		t.Error("announcement seharusnya tipe yang dikenal")
	}
	for _, foreign := range []string{"", "Announcement", "announcement ", "broadcast", "new_follower ", "system_broadcast"} {
		if IsKnownNotificationType(foreign) {
			t.Errorf("key asing %q lolos sebagai tipe yang dikenal", foreign)
		}
	}
}

func TestAnnouncementVisibleToBothRoles(t *testing.T) {
	// Broadcast admin menargetkan "all" | "reader" | "author", jadi kedua
	// daftar peran harus memuat announcement atau filter ?role= akan
	// menyembunyikannya dari inbox.
	for _, role := range []string{"author", "reader"} {
		types := TypesForRole(role)
		found := false
		for _, ty := range types {
			if ty == "announcement" {
				found = true
				break
			}
			// Regresi umum: daftar peran menyebut tipe yang tidak ada di
			// katalog → filter role menyaringnya dan layar preferensi bingung.
			if !IsKnownNotificationType(ty) {
				t.Errorf("role %q menyebut tipe %q yang tidak ada di katalog", role, ty)
			}
		}
		if !found {
			t.Errorf("role %q tidak memuat announcement: %v", role, types)
		}
	}
	if got := TypesForRole(""); got != nil {
		t.Errorf("role kosong harus tanpa filter, dapat %v", got)
	}
	if got := TypesForRole("moderator"); got != nil {
		t.Errorf("role tak dikenal harus tanpa filter, dapat %v", got)
	}
}

func TestPreferenceViewIncludesAnnouncement(t *testing.T) {
	// GetPreferences dibangun dari katalog, jadi layar pengaturan klien otomatis
	// menampilkan toggle baru tanpa perubahan di Flutter.
	svc := NewNotificationService(&fakeNotifRepo{}, nil, NewNoopPushSender(nil))
	views, err := svc.GetPreferences(7)
	if err != nil {
		t.Fatalf("GetPreferences: %v", err)
	}
	if len(views) != len(DefaultNotificationTypes) {
		t.Fatalf("views = %d, ingin %d", len(views), len(DefaultNotificationTypes))
	}
	var announcement *PreferenceView
	for i := range views {
		if views[i].Type == "announcement" {
			announcement = &views[i]
		}
	}
	if announcement == nil {
		t.Fatal("announcement tidak dikembalikan ke klien")
	}
	if !announcement.Enabled || !announcement.PushEnabled {
		t.Errorf("default announcement = %+v, ingin aktif+push", announcement)
	}
}

// ─── Hook push perangkat di Create ────────────────────────────────────────────

func newPref(notifType string, enabled, pushEnabled bool) []models.NotificationPreference {
	return []models.NotificationPreference{{
		UserID:           7,
		NotificationType: notifType,
		Enabled:          enabled,
		PushEnabled:      pushEnabled,
	}}
}

func TestCreateSendsDevicePushWhenPushEnabled(t *testing.T) {
	push := &recordingPush{attempted: 3}
	repo := &fakeNotifRepo{prefs: newPref("announcement", true, true)}
	svc := NewNotificationService(repo, nil, push)

	n, err := svc.Create(CreateNotificationInput{
		UserID: 7, Type: "announcement", Title: "Judul", Body: "Isi",
		Data: map[string]any{"series_id": 42},
	})
	if err != nil {
		t.Fatalf("Create: %v", err)
	}
	if n == nil || len(repo.created) != 1 {
		t.Fatalf("notifikasi tidak tersimpan: %#v", n)
	}
	if len(push.calls) != 1 {
		t.Fatalf("push dipanggil %d kali, ingin 1", len(push.calls))
	}

	call := push.calls[0]
	if call.userID != 7 {
		t.Errorf("push untuk user %d, ingin 7", call.userID)
	}
	// Kontrak best-effort: ctx selalu punya deadline agar sender yang macet
	// tidak menggantung request.
	if !call.hadDeadline {
		t.Error("Send diterima tanpa deadline context")
	}
	if call.payload["type"] != "announcement" || call.payload["title"] != "Judul" || call.payload["body"] != "Isi" {
		t.Errorf("payload = %#v", call.payload)
	}
	if call.payload["notification_id"] != n.ID {
		t.Errorf("notification_id = %#v, ingin %d", call.payload["notification_id"], n.ID)
	}
	if _, ok := call.payload["data"]; !ok {
		t.Errorf("payload tanpa field data: %#v", call.payload)
	}
	// user_id tidak dikirim di payload (sender sudah tahu tujuannya) dan token
	// perangkat tidak pernah lewat jalur ini.
	if _, ok := call.payload["user_id"]; ok {
		t.Errorf("payload membawa user_id: %#v", call.payload)
	}
}

func TestCreateSkipsDevicePushWhenPushDisabledForType(t *testing.T) {
	// push_enabled = false: kotak masuk tetap dapat isinya, tapi tidak ada
	// realtime publish dan tidak ada push perangkat.
	push := &recordingPush{attempted: 1}
	repo := &fakeNotifRepo{prefs: newPref("announcement", true, false)}
	svc := NewNotificationService(repo, nil, push)

	n, err := svc.Create(CreateNotificationInput{UserID: 7, Type: "announcement", Title: "T", Body: "B"})
	if err != nil {
		t.Fatalf("Create: %v", err)
	}
	if n == nil || len(repo.created) != 1 {
		t.Fatal("notifikasi seharusnya tetap tersimpan")
	}
	if len(push.calls) != 0 {
		t.Errorf("push dipanggil padahal push_enabled=false: %#v", push.calls)
	}
}

func TestCreateSkipsEverythingWhenTypeDisabled(t *testing.T) {
	push := &recordingPush{}
	repo := &fakeNotifRepo{prefs: newPref("announcement", false, true)}
	svc := NewNotificationService(repo, nil, push)

	n, err := svc.Create(CreateNotificationInput{UserID: 7, Type: "announcement"})
	if err != nil {
		t.Fatalf("Create: %v", err)
	}
	if n != nil || len(repo.created) != 0 {
		t.Errorf("tipe mati tetap menyimpan notifikasi: %#v", n)
	}
	if len(push.calls) != 0 {
		t.Errorf("tipe mati tetap mengirim push: %d panggilan", len(push.calls))
	}
}

func TestCreateFailsOpenOnPreferenceError(t *testing.T) {
	// Kegagalan baca preferensi tidak boleh menghilangkan notifikasi penting
	// (perilaku yang sudah ada), dan push ikut terpasang di gerbang yang sama.
	push := &recordingPush{}
	repo := &fakeNotifRepo{prefsErr: errors.New("db blip")}
	svc := NewNotificationService(repo, nil, push)

	if _, err := svc.Create(CreateNotificationInput{UserID: 7, Type: "announcement"}); err != nil {
		t.Fatalf("Create: %v", err)
	}
	if len(repo.created) != 1 || len(push.calls) != 1 {
		t.Errorf("fail-open hilang: created=%d push=%d", len(repo.created), len(push.calls))
	}
}

func TestPushSenderPanicCannotFailCreate(t *testing.T) {
	repo := &fakeNotifRepo{}
	svc := NewNotificationService(repo, nil, panicPush{})

	n, err := svc.Create(CreateNotificationInput{UserID: 7, Type: "tip_received", Title: "T", Body: "B"})
	if err != nil {
		t.Fatalf("panic sender merembes ke Create: %v", err)
	}
	if n == nil || len(repo.created) != 1 {
		t.Fatal("notifikasi hilang karena sender panic")
	}
}

func TestPushSenderFailureCannotFailCreate(t *testing.T) {
	repo := &fakeNotifRepo{}
	svc := NewNotificationService(repo, nil, silentPush{})

	n, err := svc.Create(CreateNotificationInput{UserID: 7, Type: "announcement"})
	if err != nil {
		t.Fatalf("Create: %v", err)
	}
	if n == nil {
		t.Fatal("sender yang tidak mengirim apa pun membuat Create mengembalikan nil")
	}
}

func TestNilPushSenderKeepsLegacyBehaviour(t *testing.T) {
	// Push tidak dipasang (mis. perakitan lama / test): inbox tetap jalan.
	repo := &fakeNotifRepo{}
	svc := NewNotificationService(repo, nil, nil)

	n, err := svc.Create(CreateNotificationInput{UserID: 7, Type: "announcement"})
	if err != nil {
		t.Fatalf("Create: %v", err)
	}
	if n == nil || len(repo.created) != 1 {
		t.Errorf("created = %d, n = %#v", len(repo.created), n)
	}
}

func TestPushSenderNotCalledWhenWriteFailed(t *testing.T) {
	// Urutan penting: push hanya untuk notifikasi yang benar-benar tersimpan.
	push := &recordingPush{}
	repo := &fakeNotifRepo{saveErr: errors.New("insert gagal")}
	svc := NewNotificationService(repo, nil, push)

	if _, err := svc.Create(CreateNotificationInput{UserID: 7, Type: "announcement"}); err == nil {
		t.Fatal("error penyimpanan seharusnya diteruskan")
	}
	if len(push.calls) != 0 {
		t.Errorf("push dikirim padahal notifikasi tidak tersimpan: %#v", push.calls)
	}
}

func TestDevicePushPayloadMarshals(t *testing.T) {
	// Payload harus selalu JSON-able: sender nanti meng-marsh-nya untuk body
	// HTTP, dan data notifikasi sudah berupa json.RawMessage.
	push := &recordingPush{}
	raw, _ := json.Marshal(map[string]any{"k": "v"})
	svc := NewNotificationService(&fakeNotifRepo{}, nil, push)

	n := &models.Notification{UserID: 7, Type: "announcement", Data: raw}
	svc.(*notificationService).pushToDevice(n)

	if len(push.calls) != 1 {
		t.Fatalf("calls = %d", len(push.calls))
	}
	if _, err := json.Marshal(push.calls[0].payload); err != nil {
		t.Errorf("payload tidak bisa di-marshal: %v", err)
	}
}

// ─── noopPush ─────────────────────────────────────────────────────────────────

func TestNoopPushSenderNeverTouchesTokenStoreOrNetwork(t *testing.T) {
	// panickingTokenStore tidak punya implementasi ListByUser (interface nil),
	// jadi satu-satunya cara test ini lolos adalah kalau Send benar-benar tidak
	// membaca penyimpanan token. Tidak ada jaringan, tidak ada query.
	s := NewNoopPushSender(panickingTokenStore{})
	for i := 0; i < 25; i++ {
		if got := s.Send(context.Background(), 7, map[string]any{"type": "announcement"}); got != 0 {
			t.Fatalf("noop mengirim %d perangkat, ingin 0", got)
		}
	}
	if s2 := NewNoopPushSender(nil); s2.Send(context.Background(), 7, nil) != 0 {
		t.Error("noop dengan store nil harus tetap mengembalikan 0")
	}
}

func TestNoopPushSenderIsPushSender(t *testing.T) {
	// Jaminan compile-time + perilaku: swap ke FCM nanti cukup mengganti
	// konstruktor karena keduanya memenuhi interface yang sama.
	var svc PushSender = NewNoopPushSender(nil)
	if got := svc.Send(context.Background(), 7, nil); got != 0 {
		t.Fatalf("noop mengirim %d perangkat, ingin 0", got)
	}
}

type fakeFCMTokenStore struct {
	tokens  []models.DeviceToken
	deleted []string
}

func (f *fakeFCMTokenStore) ListByUser(uint64) ([]models.DeviceToken, error) {
	return f.tokens, nil
}

func (f *fakeFCMTokenStore) DeleteByToken(_ uint64, token string) (int64, error) {
	f.deleted = append(f.deleted, token)
	return 1, nil
}

func TestFCMPushSenderParsesServiceAccountAndSends(t *testing.T) {
	b, err := os.ReadFile("../firebase-service-account.json")
	if err != nil {
		t.Skip("firebase-service-account.json tidak ditemukan di test env")
	}

	var sentTokens []string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/token" {
			w.Header().Set("Content-Type", "application/json")
			_, _ = w.Write([]byte(`{"access_token":"ya29.test-token","expires_in":3600}`))
			return
		}
		var body struct {
			Message struct {
				Token string `json:"token"`
			} `json:"message"`
		}
		_ = json.NewDecoder(r.Body).Decode(&body)
		sentTokens = append(sentTokens, body.Message.Token)
		if body.Message.Token == "dead-token" {
			w.WriteHeader(http.StatusNotFound)
			_, _ = w.Write([]byte(`{"error":{"status":"UNREGISTERED"}}`))
			return
		}
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"name":"projects/altverse-b07f9/messages/1"}`))
	}))
	defer srv.Close()

	store := &fakeFCMTokenStore{
		tokens: []models.DeviceToken{
			{UserID: 7, Token: "live-token", LastSeenAt: time.Now()},
			{UserID: 7, Token: "dead-token", LastSeenAt: time.Now()},
		},
	}

	sender, err := NewFCMPushSenderFromJSON(store, string(b), "altverse-b07f9")
	if err != nil {
		t.Fatalf("NewFCMPushSenderFromJSON gagal: %v", err)
	}
	sender.tokenURI = srv.URL + "/token"
	sender.fcmEndpoint = srv.URL + "/v1/projects/altverse-b07f9/messages:send"

	attempted := sender.Send(context.Background(), 7, map[string]any{
		"type":  "announcement",
		"title": "Test Push",
		"body":  "Isi Pesan",
	})
	if attempted != 2 {
		t.Fatalf("attempted = %d, ingin 2", attempted)
	}
	if len(sentTokens) != 2 {
		t.Fatalf("sentTokens = %v, ingin 2", sentTokens)
	}
	if len(store.deleted) != 1 || store.deleted[0] != "dead-token" {
		t.Fatalf("dead-token seharusnya dihapus otomatis, deleted = %v", store.deleted)
	}
}
