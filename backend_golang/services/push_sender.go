package services

import (
	"context"
	"log"
	"sync/atomic"

	"aureader/backend/models"
)

// ─── Push perangkat: antar-muka, bukan implementasi ──────────────────────────
//
// PushSender adalah "seam" antara jalur notifikasi dan penyedia push perangkat
// sungguhan (FCM untuk Android/iOS, web-push untuk browser). Hari ini backend
// BELUM punya kredensial Firebase - tidak ada google-services.json, tidak ada
// service account, dan repo ini tidak punya dependensi apa pun yang bisa
// berbicara ke Google (cek: `golang.org/x/oauth2` pun tidak ada di go.sum).
// Karena itu yang dipasang sekarang adalah noopPush: nol jaringan, nol biaya,
// dan tidak pernah berpura-pura mengirim.
//
// Yang berubah nanti, ketika owner sudah menyiapkan Firebase - dan hanya itu:
//
//  1. Buat services/fcm_push_sender.go dengan tipe fcmPush yang memenuhi
//     PushSender dan memegang deviceTokenStore (interface kecil di bawah,
//     sudah diimplementasikan oleh repositories.DeviceTokenRepository lewat
//     ListByUser).
//  2. Kredensial: baca service account JSON dari env (mis. FIREBASE_PROJECT_ID
//     + FIREBASE_CREDENTIALS_JSON / path-nya) lewat config.Config - file config
//     bukan milik fitur ini, jadi menambah field di sana adalah pekerjaan
//     terpisah.
//  3. OAuth2: tukar service account menjadi access token dengan scope
//     "https://www.googleapis.com/auth/firebase.messaging", cache, dan refresh
//     ~5 menit sebelum kedaluwarsa. Ini tetap bisa dicapai tanpa dependensi
//     baru: RS256 dari crypto/rsa + encoding/base64 stdlib dan POST ke
//     https://oauth2.googleapis.com/token dengan net/http. Alternatif yang lebih
//     sedikit kode: firebase-admin-go atau google.golang.org/api/fcm/v1 - tapi
//     itu menambah go.mod, jadi keputusannya di owner.
//  4. Kirim: POST https://fcm.googleapis.com/v1/projects/{project_id}/messages:send
//     dengan body
//     {"message":{"token":"<device token>",
//       "android":{"notification":{"title":...,"body":...,"channel_id":"..."},
//                  "data":{...string-string...}}}.
//     Catatan bentuk: nilai "data" di FCM v1 wajib string→string, jadi payload
//     map[string]any di bawah harus diratakan sendiri oleh implementasi (boolean
//     dan angka dikirim sebagai string). Notifikasi high-priority diperlukan
//     supaya perangkat bangun dari background.
//  5. Fan-out: satu request per token dari store.ListByUser - FCM v1 tidak lagi
//     punya API multicast. Batasi konkurensi (worker pool berukuran tetap atau
//     errgroup dengan semaphore) dan hormati ctx. Alternatifnya: topic message
//     ("projects/{id}/topics/{name}", field "topic" menggantikan "token"), yang
//     mengubah satu-notifikasi-satu-request menjadi broadcast, tapi
//     menghilangkan gerbang preferensi per user - jadi pakai hanya untuk
//     broadcast admin.
//  6. Housekeeping: respons FCM berisi error "UNREGISTERED" / "INVALID_ARGUMENT"
//     → hapus barisnya (repository sudah punya DeleteByToken(userID, token));
//     token yang LastSeenAt-nya lebih tua dari beberapa bulan dianggap mati dan
//     disaring dari ListByUser.
//  7. Perakitan: satu-satunya baris yang berubah adalah argumen push di
//     cmd/main.go:87 - services.NewNoopPushSender(tokenRepo) menjadi
//     services.NewFCMPushSender(tokenRepo, fcmCfg). Tidak ada endpoint, service,
//     preference, maupun migrasi yang perlu diubah: registrasi token dan gerbang
//     push_enabled sudah hidup dan sudah diuji hari ini.
//
// Kontrak yang tidak boleh dilanggar implementasi apa pun: Send dipanggil di
// jalur tulis notifikasi secara best-effort. Tidak ada error yang boleh membuat
// Create gagal (services/notification_service.go pushToDevice juga memulihkan
// panic), dan ctx selalu punya deadline - jadi sender tidak boleh menahan
// request lebih lama dari itu.

// PushSender mengirim satu notifikasi ke perangkat milik satu user.
type PushSender interface {
	// Send mencoba mengirim payload ke perangkat terdaftar milik userID dan
	// MENGEMBALIKAN JUMLAH PERANGKAT YANG DICOBA (bukan jumlah yang berhasil -
	// kegagalan per-token dicatat sendiri oleh implementasi, karena pengiriman
	// bersifat best-effort dan tidak pernah menggagalkan tulis notifikasi).
	// Nilai 0 berarti tidak ada yang disentuh, misalnya noopPush atau user tanpa
	// perangkat terdaftar.
	//
	// payload berisi isi notifikasi itu juga, dengan kunci
	// notification_id, type, title, body, data (json.RawMessage), created_at.
	// Bentuknya mengikuti pesan Redis "notifications" minus field internal
	// (user_id sudah diketahui dari tujuan kirim, is_read tidak relevan di HP).
	// Implementasi FCM bertanggung jawab meratakannya menjadi string.
	Send(ctx context.Context, userID uint64, payload map[string]any) int
}

// deviceTokenStore adalah bagian kecil dari DeviceTokenRepository yang dibaca
// pengirim push. Sengaja interface sempit di sisi konsumen: implementasi push
// tidak butuh apa pun selain membaca daftar perangkat, jadi ia tetap bisa
// diuji dengan fake tanpa menyentuh database.
type deviceTokenStore interface {
	ListByUser(userID uint64) ([]models.DeviceToken, error)
}

// noopPush adalah PushSender default: Firebase belum dikonfigurasi.
type noopPush struct {
	// tokens disimpan supaya bentuk konstruktor identik dengan implementasi
	// FCM nanti. Hari ini TIDAK pernah dibaca - mengirim nol query ke DB dan
	// nol request ke jaringan.
	tokens deviceTokenStore

	// skipped mencatat berapa kali push dilewati; hanya dipakai untuk satu
	// baris log pertama supaya debug "kok HP tidak bunyi" tidak butuh strace.
	skipped atomic.Int64
	logged  atomic.Bool
}

// NewNoopPushSender mengembalikan PushSender yang tidak melakukan apa-apa.
// Argumen tokens diterima agar swap ke FCM hanya mengganti nama konstruktor dan
// menambah kredensial - bukan mengubah bentuk wiring di cmd/main.go. Boleh nil.
func NewNoopPushSender(tokens deviceTokenStore) PushSender {
	return &noopPush{tokens: tokens}
}

// Send selalu mengembalikan 0 dan tidak pernah menyentuh jaringan/database.
func (p *noopPush) Send(_ context.Context, userID uint64, _ map[string]any) int {
	n := p.skipped.Add(1)
	if p.logged.CompareAndSwap(false, true) {
		log.Printf("[PUSH] push perangkat dilewati untuk user %d: Firebase belum dikonfigurasi. "+
			"Normal selama kredensial belum diisi; registrasi token tetap tersimpan.", userID)
	} else if n%1000 == 0 {
		// Rate yang murah: satu baris per 1000 lewatan, bukan per notifikasi.
		log.Printf("[PUSH] %d push perangkat dilewati (Firebase belum dikonfigurasi)", n)
	}
	return 0
}

// Compile-time guard: noopPush benar-benar memenuhi kontrak.
var _ PushSender = (*noopPush)(nil)
