package services

import (
	"context"
	"encoding/json"
	"log"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/repositories"

	"github.com/redis/go-redis/v9"
)

// notificationTypeDefault describes a notification type plus its human label,
// used to render the preferences screen even before a user has saved anything.
type notificationTypeDefault struct {
	Type        string `json:"type"`
	Description string `json:"description"`
}

// DefaultNotificationTypes is the catalog of notification types the app knows about.
// Descriptions are in Indonesian to match the app's locale.
// Isinya 16 tipe; klien merender layar preferensi langsung dari daftar ini,
// jadi tipe baru wajib ditambahkan di sini, bukan hanya di produsen pesannya.
var DefaultNotificationTypes = []notificationTypeDefault{
	{"new_follower", "Seseorang mulai mengikuti kamu"},
	{"new_comment", "Komentar baru di episode kamu"},
	{"comment_reply", "Balasan untuk komentar kamu"},
	{"comment_like", "Seseorang menyukai komentar kamu"},
	{"episode_like", "Seseorang menyukai episode kamu"},
	{"series_like", "Seseorang menyukai serial kamu"},
	{"series_like_milestone", "Serial kamu menembus jumlah suka tertentu"},
	{"new_series", "Series baru dari penulis yang kamu ikuti"},
	{"new_episode", "Episode baru dari penulis yang kamu ikuti"},
	{"episode_unlock", "Episode kamu di-unlock oleh pembaca"},
	{"tip_received", "Kamu menerima tip koin"},
	{"mission_complete", "Misi berhasil diselesaikan"},
	{"badge_earned", "Kamu memperoleh badge baru"},
	{"level_up", "Kamu naik level"},
	{"daily_reward", "Hadiah harian tersedia untuk diklaim"},
	// Pengumuman admin (controllers/admin/broadcast_controller.go mengirim type
	// ini). Harus ada di katalog: IsKnownNotificationType menolak key asing,
	// jadi tipe yang tidak terdaftar tidak bisa dimatikan user lewat layar
	// preferensi (broadcast yang tidak bisa dibisukan).
	{"announcement", "Pengumuman resmi dari tim Altverse"},
}

// Pembagian tipe notifikasi per peran, dipakai filter ?role= di layar
// notifikasi. Author melihat notifikasi tentang karyanya yang berinteraksi
// dengan pembaca; reader melihat notifikasi tentang aktivitasnya sendiri.
// "announcement" ada di dua daftar karena broadcast admin menargetkan kedua
// peran (target: "all" | "reader" | "author").
var (
	authorNotificationTypes = []string{
		"new_follower", "new_comment", "episode_like",
		"series_like", "series_like_milestone", "episode_unlock", "tip_received",
		"badge_earned", "announcement",
	}
	readerNotificationTypes = []string{
		"comment_reply", "comment_like", "new_series", "new_episode",
		"mission_complete", "badge_earned", "level_up", "daily_reward",
		"announcement",
	}
)

// TypesForRole mengembalikan daftar tipe untuk peran yang diminta. Nil berarti
// tanpa filter (peran kosong atau tidak dikenal).
func TypesForRole(role string) []string {
	switch role {
	case "author":
		return authorNotificationTypes
	case "reader":
		return readerNotificationTypes
	default:
		return nil
	}
}

// IsKnownNotificationType true bila tipe ada di daftar kanonik. Dipakai untuk
// menolak key asing dari klien supaya tidak tersimpan sebagai preferensi hantu.
func IsKnownNotificationType(t string) bool {
	for _, def := range DefaultNotificationTypes {
		if def.Type == t {
			return true
		}
	}
	return false
}

// CreateNotificationInput is what other services pass to raise a notification.
type CreateNotificationInput struct {
	UserID uint64
	Type   string
	Title  string
	Body   string
	Data   map[string]any
}

// PreferenceView is the merged (defaults + stored) preference entry returned to the client.
type PreferenceView struct {
	Type         string `json:"type"`
	Description  string `json:"description"`
	Enabled      bool   `json:"enabled"`
	PushEnabled  bool   `json:"push_enabled"`
	EmailEnabled bool   `json:"email_enabled"`
}

// PreferenceUpdate is a single preference change coming from the client.
type PreferenceUpdate struct {
	Type         string
	Enabled      bool
	PushEnabled  bool
	EmailEnabled bool
}

type NotificationService interface {
	Create(input CreateNotificationInput) (*models.Notification, error)
	List(userID uint64, role string, page, perPage int) (items []models.Notification, unread int64, total int64, err error)
	UnreadCount(userID uint64) (int64, error)
	MarkRead(id, userID uint64) error
	MarkAllRead(userID uint64) error
	GetPreferences(userID uint64) ([]PreferenceView, error)
	UpdatePreferences(userID uint64, updates []PreferenceUpdate) error
	Cleanup(userID uint64, days int) (int64, error)
}

type notificationService struct {
	repo repositories.NotificationRepository
	rdb  *redis.Client

	// push adalah jalur kirim ke perangkat (notifikasi yang bisa membangunkan
	// HP dari background). Nil berarti fitur push tidak dipasang sama sekali -
	// sama seperti rdb nil.
	push PushSender
}

// NewNotificationService merakit service notifikasi.
//
// Argumen ketiga adalah tambahan baru: PushSender. Pasang
// services.NewNoopPushSender(tokenRepo) selama Firebase belum punya
// kredensial (pengiriman dinonaktifkan, nol jaringan), dan ganti menjadi
// implementasi FCM ketika sudah - tidak ada lagi yang berubah di jalur ini.
// Lihat services/push_sender.go.
func NewNotificationService(repo repositories.NotificationRepository, rdb *redis.Client, push PushSender) NotificationService {
	return &notificationService{repo: repo, rdb: rdb, push: push}
}

// Create persists a notification and publishes it to the Redis "notifications"
// channel so the WebSocket hub can push it to the connected user in realtime,
// lalu mencoba push perangkat (yang bisa membangunkan HP dari background).
// Keduanya best-effort dan memakai gerbang preferensi yang sama (push_enabled).
func (s *notificationService) Create(input CreateNotificationInput) (*models.Notification, error) {
	// Hormati preferensi user: tipe yang dimatikan tidak disimpan sama sekali,
	// dan push realtime hanya dikirim bila push_enabled. Gagal membaca
	// preferensi bersifat fail-open supaya notifikasi penting tidak hilang.
	enabled, pushEnabled := true, true
	if prefs, err := s.repo.ListPreferences(input.UserID); err == nil {
		for _, p := range prefs {
			if p.NotificationType == input.Type {
				enabled, pushEnabled = p.Enabled, p.PushEnabled
				break
			}
		}
	}
	if !enabled {
		return nil, nil
	}

	var raw json.RawMessage
	if input.Data != nil {
		if b, err := json.Marshal(input.Data); err == nil {
			raw = b
		}
	}

	n := &models.Notification{
		UserID: input.UserID,
		Type:   input.Type,
		Title:  input.Title,
		Body:   input.Body,
		Data:   raw,
	}
	if err := s.repo.Create(n); err != nil {
		return nil, errorhandler.NewInternalError("failed to create notification")
	}

	if pushEnabled {
		s.publish(n)
		s.pushToDevice(n)
	}
	return n, nil
}

// PublishPersistedNotification delivers an already-committed notification row
// over Redis WebSocket pub/sub and device push (FCM) while respecting the
// recipient's push_enabled preference. Best-effort: safe when svc is nil.
func PublishPersistedNotification(svc NotificationService, n *models.Notification) {
	ns, ok := svc.(*notificationService)
	if !ok || ns == nil || n == nil || n.UserID == 0 {
		return
	}
	pushEnabled := true
	if ns.repo != nil {
		if prefs, err := ns.repo.ListPreferences(n.UserID); err == nil {
			for _, p := range prefs {
				if p.NotificationType == n.Type {
					pushEnabled = p.Enabled && p.PushEnabled
					break
				}
			}
		}
	}
	if !pushEnabled {
		return
	}
	ns.publish(n)
	ns.pushToDevice(n)
}

// PublishBroadcast sends a real-time broadcast event to Redis "notifications"
// (user_id=0) so all connected WebSocket clients receive the pop-up banner.
func PublishBroadcast(svc NotificationService, notifType, title, body, target string) {
	ns, ok := svc.(*notificationService)
	if !ok || ns == nil || ns.rdb == nil {
		return
	}
	payload, err := json.Marshal(map[string]any{
		"id":         time.Now().UnixNano(),
		"user_id":    0,
		"type":       "announcement",
		"category":   notifType,
		"title":      title,
		"body":       body,
		"target":     target,
		"created_at": time.Now().Format(time.RFC3339),
	})
	if err == nil {
		ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
		defer cancel()
		_ = ns.rdb.Publish(ctx, "notifications", payload).Err()
	}
}

// publish is best-effort: a realtime delivery failure must not fail the write.
func (s *notificationService) publish(n *models.Notification) {
	if s.rdb == nil {
		return
	}
	payload := map[string]any{
		"id":         n.ID,
		"user_id":    n.UserID,
		"type":       n.Type,
		"title":      n.Title,
		"body":       n.Body,
		"data":       n.Data,
		"is_read":    n.IsRead,
		"created_at": n.CreatedAt,
	}
	b, err := json.Marshal(payload)
	if err != nil {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	if err := s.rdb.Publish(ctx, "notifications", b).Err(); err != nil {
		log.Printf("[NOTIF] publish failed for user %d: %v", n.UserID, err)
	}
}

// devicePushTimeout sama dengan batas publish Redis: satu notifikasi tidak
// boleh menahan request lebih lama daripada jalur realtime-nya.
const devicePushTimeout = 2 * time.Second

// pushToDevice adalah hook push perangkat, dipanggil dari titik yang sama
// dengan publish dan dengan kontrak best-effort yang sama:
//   - gerbangnya sudah push_enabled (diputus di Create), jadi tipe yang
//     dimatikan user tidak pernah sampai ke sini;
//   - push == nil berarti fitur tidak dipasang (sama seperti rdb == nil);
//   - ctx diberi deadline supaya sender yang lambat/macet tidak bisa
//     menggantung;
//   - error dan panic sender TIDAK pernah diteruskan ke pemanggil. Push adalah
//     jalur pengiriman tambahan: notifikasinya sudah tersimpan, jadi sender
//     yang buruk tidak boleh membuat aksi user gagal.
func (s *notificationService) pushToDevice(n *models.Notification) {
	if s.push == nil {
		return
	}
	defer func() {
		if r := recover(); r != nil {
			log.Printf("[NOTIF] device push panicked for user %d: %v", n.UserID, r)
		}
	}()

	ctx, cancel := context.WithTimeout(context.Background(), devicePushTimeout)
	defer cancel()

	attempted := s.push.Send(ctx, n.UserID, map[string]any{
		"notification_id": n.ID,
		"type":            n.Type,
		"title":           n.Title,
		"body":            n.Body,
		"data":            n.Data,
		"created_at":      n.CreatedAt,
	})
	if attempted > 0 {
		log.Printf("[NOTIF] device push attempted for user %d: %d devices", n.UserID, attempted)
	}
}

// List mengembalikan notifikasi user. `role` menyaring tipe lewat TypesForRole;
// string kosong atau peran tak dikenal berarti tanpa filter. Angka `unread`
// dihitung dari himpunan yang sama supaya cocok dengan daftar yang ditampilkan.
func (s *notificationService) List(userID uint64, role string, page, perPage int) ([]models.Notification, int64, int64, error) {
	types := TypesForRole(role)

	items, total, err := s.repo.ListByUser(userID, types, page, perPage)
	if err != nil {
		return nil, 0, 0, errorhandler.NewInternalError("failed to fetch notifications")
	}
	unread, err := s.repo.CountUnread(userID, types)
	if err != nil {
		return nil, 0, 0, errorhandler.NewInternalError("failed to count unread")
	}
	return items, unread, total, nil
}

func (s *notificationService) UnreadCount(userID uint64) (int64, error) {
	count, err := s.repo.CountUnread(userID, nil)
	if err != nil {
		return 0, errorhandler.NewInternalError("failed to count unread")
	}
	return count, nil
}

func (s *notificationService) MarkRead(id, userID uint64) error {
	affected, err := s.repo.MarkRead(id, userID)
	if err != nil {
		return errorhandler.NewInternalError("failed to mark notification read")
	}
	if affected == 0 {
		return errorhandler.NewNotFound("Notifikasi tidak ditemukan.")
	}
	return nil
}

func (s *notificationService) MarkAllRead(userID uint64) error {
	if err := s.repo.MarkAllRead(userID); err != nil {
		return errorhandler.NewInternalError("failed to mark all read")
	}
	return nil
}

// GetPreferences returns every known type merged with the user's stored overrides,
// so the client always sees the full list with sensible defaults.
func (s *notificationService) GetPreferences(userID uint64) ([]PreferenceView, error) {
	stored, err := s.repo.ListPreferences(userID)
	if err != nil {
		return nil, errorhandler.NewInternalError("failed to fetch preferences")
	}
	byType := make(map[string]models.NotificationPreference, len(stored))
	for _, p := range stored {
		byType[p.NotificationType] = p
	}

	views := make([]PreferenceView, 0, len(DefaultNotificationTypes))
	for _, def := range DefaultNotificationTypes {
		view := PreferenceView{
			Type:         def.Type,
			Description:  def.Description,
			Enabled:      true,
			PushEnabled:  true,
			EmailEnabled: false,
		}
		if p, ok := byType[def.Type]; ok {
			view.Enabled = p.Enabled
			view.PushEnabled = p.PushEnabled
			view.EmailEnabled = p.EmailEnabled
		}
		views = append(views, view)
	}
	return views, nil
}

func (s *notificationService) UpdatePreferences(userID uint64, updates []PreferenceUpdate) error {
	for _, u := range updates {
		pref := &models.NotificationPreference{
			UserID:           userID,
			NotificationType: u.Type,
			Enabled:          u.Enabled,
			PushEnabled:      u.PushEnabled,
			EmailEnabled:     u.EmailEnabled,
		}
		if err := s.repo.UpsertPreference(pref); err != nil {
			return errorhandler.NewInternalError("failed to update preference")
		}
	}
	return nil
}

func (s *notificationService) Cleanup(userID uint64, days int) (int64, error) {
	if days <= 0 {
		days = 30
	}
	before := time.Now().AddDate(0, 0, -days)
	deleted, err := s.repo.DeleteReadOlderThan(userID, before)
	if err != nil {
		return 0, errorhandler.NewInternalError("failed to cleanup notifications")
	}
	return deleted, nil
}
