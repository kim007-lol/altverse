# Deepdive Codebase - AU Reader (`altverse`)

**Tanggal:** 29 Oktober 2026
**Cakupan:** `backend_golang/` (~12k LOC Go), `frontend/` (~26k LOC Dart, 66 file), `web_admin/` (~3k LOC TS/TSX), migrasi SQL, dan dokumentasi repo.
**Metode:** pembacaan statis seluruh jalur inti + verifikasi silang klaim + `go build ./...` dan `go test ./...` (lulus). Backend tidak dijalankan runtime karena butuh Postgres/Redis/R2.

> **Catatan Status (16 November 2026):** Dokumen ini merupakan snapshot audit awal (29 Okt - 3 Nov 2026); sebagian besar temuan di bagian awal (seperti logout, gamifikasi, dan Google Auth) telah diperbaiki pada fase selanjutnya. Untuk status arsitektur terkini per 16 November 2026 (AU Modern & Classic Studio, `web_app`, paritas Flutter QC-9, dan backlog aktif), lihat [AU_STUDIO_KNOWLEDGE_DAN_STATUS.md](AU_STUDIO_KNOWLEDGE_DAN_STATUS.md) dan [DOKUMENTASI_FINAL_WEB_USER_QC.md](DOKUMENTASI_FINAL_WEB_USER_QC.md).

---

## 0. Ringkasan eksekutif

Ini monorepo produk webtoon/comic "AU Reader" dengan tiga klien:

| Bagian | Teknologi | Peran |
|---|---|---|
| `backend_golang/` | Go 1.25, Gin, GORM, PostgreSQL, Redis, Cloudflare R2, Midtrans | Sumber kebenaran seluruh data & aturan bisnis |
| `frontend/` | Flutter (provider, go_router, http, just_audio) | Aplikasi reader + author studio |
| `web_admin/` | Next.js 16 App Router, React 19, TanStack Query, Zustand, Tailwind v4 | Panel admin |

Hal yang **sudah baik**:

- Alur inti reader berfungsi: auth + refresh token rotation, discovery/FYP, baca episode dengan paywall, unlock koin, bookmark/follow/komentar, notifikasi realtime.
- Alur uang terbaru sudah serius: webhook Midtrans fail-closed + verifikasi signature, settle top-up atomik-idempoten, hold coin saat withdrawal + refund saat ditolak, unlock episode atomik dengan royalty 80%.
- `go build ./...` bersih dan 3 paket test (`helper`, `repositories`, `services`) lulus.

Hal yang **paling perlu diketahui** (detail di §13):

1. **Adjust coin admin mengubah saldo lebih dulu, lalu gagal menulis ledger secara senyap** - saldo berubah tanpa jejak karena kolom/enum yang di-INSERT tidak ada.
2. **Endpoint publik membocorkan data**: series draft bisa diakses, dan objek `author` menyertakan `email` + `coins` user.
3. **Logout adalah no-op**: JTI access token dipakai untuk menghapus refresh token yang JTI-nya berbeda; refresh token sesi tetap valid 7 hari.
4. **Gamifikasi setengah ter-wire**: XP hanya diberikan saat klaim misi; pelacakan aktivitas dan badge tidak pernah dipanggil; tabel misi/badge/season tidak di-seed.
5. **Laporan admin selalu nol**: dashboard/finance men-query kolom `trx_transactions.status` yang tidak ada di skema.
6. **Kontrak Flutter vs backend mismatch** di beberapa titik: komentar kosong (`body` vs `content`), fallback paket top-up tidak dikenal backend, status withdrawal mentah, tombol simpan page editor no-op.

---

## 1. Peta repo & cara menjalankan

```
altverse/
├─ backend_golang/          # Go API
│  ├─ cmd/main.go           # entrypoint + DI manual
│  ├─ cmd/seed/main.go      # seed admin saja
│  ├─ config/               # env loader
│  ├─ internal/{database,redis}
│  ├─ models/               # 9 file model GORM
│  ├─ repositories/         # 10 repo
│  ├─ services/             # 13 service (domain logic)
│  ├─ controllers/{shared,reader,author,gamification,admin}
│  ├─ routes/{api.go,admin_routes.go,router.go*}
│  ├─ middleware/           # auth, role, audit, CORS, rate limit
│  ├─ migrations/           # 14 migrasi SQL (up/down)
│  ├─ scheduler/flusher.go  # flusher tracking (tidak terpakai)
│  ├─ ws/hub.go             # WebSocket + Redis pub/sub
│  └─ pkg/{r2,cache}
├─ frontend/                # Flutter app
│  └─ lib/{core,features,shared}
├─ web_admin/               # Next.js admin
└─ *.md                     # dokumen lama (banyak yang usang)
```

Catatan repo:

- `README.md` masih menyebut **Laravel 12 + PHP 8.3**, padahal backend sekarang Go. Dokumen lama (`BUG_REPORT.md`, `TODO.md`, dll.) adalah artefak era Laravel; jangan dijadikan acuan.
- `go.mod` di root (`module aureader/go-backend`) tidak dipakai proyek; modul sebenarnya ada di `backend_golang/go.mod` (`aureader/backend`).
- `routes/router.go` adalah router lama yang tidak dipanggil (hanya `/health` + group kosong). Entrypoint memakai `routes.Register` di `cmd/main.go:165`.

### Menjalankan

Backend (butuh Postgres + Redis):

```bash
cd backend_golang
cp .env.example .env        # sesuaikan kredensial
# terapkan migrations/*.sql dengan golang-migrate atau psql (tidak ada runner bawaan)
go run ./cmd/main.go
go run ./cmd/seed/main.go   # membuat admin@aureader.com / Admin@1234
```

Flutter:

```bash
cd frontend
flutter pub get
flutter run                 # membaca .env yang ter-track: API 10.0.2.2:8080
```

Admin:

```bash
cd web_admin
npm install
# set NEXT_PUBLIC_API_URL=http://127.0.0.1:8080/api/v1 (fallback kode 8000)
npm run dev
```

Jebakan operasional:

- Tidak ada migration runner. Tabel yang dibuat **hanya lewat AutoMigrate** (`adm_audit_logs`, `soc_collections`, `soc_collection_series`, `trx_withdrawals.coins`, `gam_user_badges.is_pinned`) tidak akan ada bila DB dibangun murni dari SQL.
- `.env.example` memakai port **8000**, `config.go` default **8080**, `frontend/.env` memakai **8080**, fallback admin **8000**. Ini sumber kebingungan login admin.
- `frontend/.env` ikut ter-track git.

---

## 2. Arsitektur backend

### Alur request

```
Flutter / Admin
      │  HTTP /api/v1/... (Bearer access token)
      ▼
Gin engine (main.go:154-163)
  Recovery → Logger → CORS → DefaultRateLimit
      ▼
routes.Register (routes/api.go:46)
  group: public | authed | author (AuthorOnly) | admin (AdminOnly) | gamification
      ▼
Controller (binding DTO, panggil service)
      ▼
Service (aturan bisnis, transaksi domain)
      ▼
Repository (SQL/GORM)
      ▼
PostgreSQL
      │
      ├─ Redis: cache FYP 5 menit, search history, notifikasi pub/sub, WS
      ├─ R2: presigned upload, avatar/banner, image proxy, CSV analytics
      └─ Midtrans: webhook /webhooks/midtrans
```

### Pola & konsistensi

- **Layering tidak seragam.** Jalur reader/author umumnya controller → service → repository, tetapi:
  - `controllers/reader/{social,collection,notification}_controller.go` memakai `*gorm.DB` langsung.
  - Semua controller admin memakai GORM langsung.
  - `services/tracking_service.go` menulis DB tanpa repository.
- **DI manual** di `cmd/main.go:53-148`: 10 repository → 13 service → 26 controller. Tidak ada container; menambah dependensi berarti mengedit main.
- **Response envelope** konsisten: `{success, message, data}` dan `{..., meta}` untuk paginasi (`helper/response.go:16-37,68-85`).
- **Error handling** memakai `errorhandler.AppError` + `controllers.HandleErr` (`controllers/handler.go`), tetapi banyak pemanggilan DB diabaikan (`_ = ...`, `h.db.Exec` tanpa cek `.Error`).
- **Controller** melakukan binding + otorisasi ringan; aturan bisnis di service. Controller `wallet` adalah pengecualian besar: logika top-up, daily reward, tip, dan rate ada di controller.
- **Background**: `wsHub.StartRedisSubscriber` dan `scheduler.NewFlusher(...).Start(ctx)` dijalankan di main; graceful shutdown 10 detik.

### Peta route (`routes/api.go`)

| Grup | Middleware | Isi |
|---|---|---|
| `/api/v1/auth` | publik (+Auth untuk logout/me) | register, login, refresh, logout, logout-all, profile |
| `/api/v1/series`, `/genres` | publik | list/detail series, episode, genre |
| `/api/v1/episodes/:id/comments` | publik (read-only) | daftar komentar |
| `/webhooks/midtrans` | tanpa auth (signature) | callback pembayaran |
| `/api/v1` (authed) | `Auth` | profil, wallet, baca, tracking progress, sosial, bookmark, like, komentar, notifikasi, koleksi, laporan, misi, leaderboard, badge |
| `/api/v1/author` | `Auth + AuthorOnly` | CRUD series/episode, publish, analitik, upload R2, withdrawal, banner |
| `/api/v1/admin` | `Auth + AdminOnly + AdminAudit` | dashboard, user, konten, laporan, finance, withdrawal, settings, broadcast, audit, season |
| `/api/v1/gamification` | `Auth` | XP, misi, badge, leaderboard, season |
| `/track/*` | `Auth` | track read/view (di luar prefix `/api/v1`) |
| `/ws`, `/images/*`, `/health` | publik | realtime, proxy gambar, health |

**Duplikasi disengaja**: hampir semua fitur reader punya dua jalur - path lama dan "Flutter contract alias" (mis. `POST /topup` dan `POST /reader/topup/create`). Ini mempermudah migrasi klien tetapi menggandakan permukaan API dan menyulitkan audit.

---

## 3. Model data

35 tabel SQL dalam 14 migrasi, dikelompokkan per prefix:

| Prefix | Tabel | Inti |
|---|---|---|
| `usr_` | users, refresh_tokens | akun, role (`reader/author/admin`), saldo `coins`, level/XP, refresh JTI |
| `cnt_` | genres, series, series_genres, episodes, pages | konten; series punya status draft/ongoing/completed/hiatus; episode punya `price_coins`; halaman berurutan |
| `soc_` | follows, bookmarks, series_likes, episode_likes, comments, comment_likes, reports, collections, collection_series | interaksi sosial |
| `gam_` | user_xp, daily_xp_logs, badges, user_badges, missions, user_missions, seasons, season_xp, season_supporters, season_author_earnings | gamifikasi |
| `trx_` | transactions (ledger), top_ups, withdrawals, episode_unlocks | ekonomi |
| `ntf_` | notifications, preferences | notifikasi |
| `trc_` | reading_histories, views_log | tracking baca |
| `sys_` | settings | (belum dipakai kode) |
| tambahan | `adm_audit_logs` | hanya via AutoMigrate |

Constraint penting yang benar:

- `cnt_episodes (series_id, episode_number)` unik.
- `cnt_pages (episode_id, page_number)` unik.
- `trx_episode_unlocks (user_id, episode_id)` unik → dasar idempotensi pembelian.
- `gam_daily_xp_logs (user_id, source, log_date)` unik → dasar cap harian.
- `trx_top_ups.midtrans_order_id` unik.

Celah skema:

- `models.Transaction`/migrasi ledger **tidak punya** `status`, `coins_requested`, `midtrans_order_id`, `payment_url`, `notes`; status pembayaran hanya ada di `trx_top_ups`. Tapi controller admin men-query kolom-kolom itu (lihat §13).
- Enum `trx_transaction_type` hanya `topup|purchase|withdrawal|refund|reward`; tidak ada `manual_adjustment` yang dipakai admin.
- Model GORM tidak mendeklarasikan composite unique yang ada di SQL, sehingga AutoMigrate pada DB kosong tidak membentuknya.
- Soft delete memakai `*time.Time` biasa, bukan `gorm.DeletedAt`; filter `deleted_at IS NULL` harus manual dan tidak selalu ada.

---

## 4. Auth & sesi

### Alur

```
register/login ──► issueTokenPair (auth_service.go:192)
                    ├─ access  JWT 15 menit (claims: sub=userID, role, type=access, jti)
                    └─ refresh JWT 7 hari  + baris usr_refresh_tokens(jti)

refresh ──► parse → cek type=refresh → cari JTI di DB → cek expiry
            → hapus JTI lama → terbitkan pasangan baru (rotation)

switch-role ──► update role di DB → terbitkan pasangan token baru

middleware.Auth ──► parse access, tolak type!=access,
                    set user_id, user_role, token_jti
```

### Temuan terverifikasi

| Temuan | Bukti | Dampak |
|---|---|---|
| **Logout tidak menghapus apa pun** | `auth_controller.go:92-96` mengirim JTI *access token*; `auth_service.go:148-150` menghapus refresh token berdasarkan JTI itu | Sesi refresh tetap hidup 7 hari setelah logout. Hanya `logout-all` yang efektif |
| Access token tidak bisa dicabut | Tidak ada denylist; `middleware/auth.go:25-34` hanya verifikasi signature | Ban user (`POST /admin/users/:id/status`) tidak memutus sesi; token valid sampai 15 menit (refresh tetap bisa) |
| JWT secret fallback hardcoded | `config/config.go:89` (`change-this-super-secret-key`) | Token bisa dipalsukan bila produksi lupa set env |
| CORS default `*` + credentials | `config/config.go:112`, `middleware/cors.go` (baris ini historis. Kini `gin-contrib/cors` di `cmd/main.go:159-173`: `AllowCredentials` **otomatis dimatikan** bila allowlist masih memuat `*`, jadi kombinasi berisikunya tidak bisa lagi terjadi tanpa sengaja. Default `ALLOWED_ORIGINS` tetap `*` - production harus mengisi env; lihat §17) | Kombinasi berisiko; browser menolak `*` + credentials, jadi perilaku bergantung konfigurasi |
| Rate limit in-memory & `Throttle` stub | `middleware/rate_limiter.go`: limiter per instance; `Throttle` mengabaikan parameter dan selalu `RateLimit(GET)` | Tidak efektif multi-instance; konfigurasi throttle tidak berfungsi |
| WS memakai `?token=` dan `InsecureSkipVerify: true` | `ws/hub.go:43-60` | Token muncul di URL/log; origin tidak divalidasi (CSWSH) |
| `sub` ganda di Claims | `helper/jwt.go:23-28`: `UserID json:"sub"` + embedded `RegisteredClaims.Subject` | Berfungsi karena field dangkal menang, tetapi `sub` bertipe angka (non-standar JWT); jangan andalkan `GetSubject()` |
| Register sudah langsung login | `auth_service.go:95-100` (commit terbaru) | Baik; klien tidak perlu login ulang |

Catatan positif: refresh rotation benar (hapus JTI lama), middleware menolak refresh token sebagai access token, dan `AdminOnly`/`AuthorOnly` mengecek role dari claim (`middleware/role.go`).

---

## 5. Ekonomi & pembayaran

### 5.1 Harga koin & top-up

Paket kanonik (`controllers/reader/wallet_controller.go:360-371`):

| Paket | Coin | Harga | Efektif/coin |
|---|---:|---:|---:|
| pkg_10 | 10 | Rp15.000 | Rp1.500 |
| pkg_50 | 50 | Rp70.000 | Rp1.400 |
| pkg_100 | 100 | Rp130.000 (+10 bonus) | Rp1.300 |
| pkg_500 | 500 | Rp600.000 (+50 bonus) | Rp1.200 |
| pkg_1000 | 1.000 | Rp1.100.000 (+150 bonus) | Rp1.100 |

Alur top-up:

```
POST /topup {package_id}
  → validasi paket → hitung amount dari map server (coinPriceIDR)
  → buat order AU-xxxx + payment_url = APP_URL/pay/{order}   ← bukan Midtrans Snap
  → simpan trx_top_ups status=pending

Midtrans → POST /webhooks/midtrans
  → verify SHA512(order_id + status_code + gross_amount + server_key), fail-closed
  → cek gross_amount >= amount_idr
  → settlement/capture → SettleTopUp:
       UPDATE trx_top_ups SET status='success' WHERE order_id=? AND status<>'success'
       UPDATE usr_users SET coins = coins + ?
       INSERT ledger type='topup'
     semuanya dalam satu DB transaction; duplikat webhook = no-op
```

Yang sudah benar: signature constant-time, fail-closed bila server key kosong, nominal dicek, kredit idempoten, increment atomik, ledger ditulis.

Yang belum:

- **Tidak ada integrasi Midtrans Snap.** `payment_url` hanya halaman aplikasi; tidak ada pembuatan transaksi ke Midtrans. Secara praktis top-up belum bisa dibayar.
- **Bonus paket diabaikan**: `resolveTopUpCoins` hanya mengambil `coins`, field `bonus` tidak dikreditkan.
- `capture` diperlakukan lunas tanpa cek `fraud_status` (`transaction_service.go:70-74`).
- Ledger `trx_transactions` tidak punya status; laporan admin salah mencarinya di sana (§13).

### 5.2 Withdrawal author

```
POST /withdrawal {amount_coins}
  → server hitung IDR = coins × 80 (klien tidak menentukan kurs)
  → minimal 1000 coin (Rp80.000)
  → HoldAndCreateWithdrawal: UPDATE users SET coins=coins-? WHERE coins>=? + INSERT withdrawal
     (satu transaksi; gagal debit → tidak ada baris)

Admin POST /admin/withdrawals/:id/process {approved}
  → UPDATE hanya WHERE status='pending' (anti double-process)
  → approved: success; rejected: failed + kembalikan coin yang ditahan
```

Verifikasi: klaim bahwa klien bisa menentukan `AmountIDR` seenaknya **tidak benar** - bila klien mengirim `amount_coins`, server menghitung ulang IDR; bila hanya `amount_idr`, coin = ceil(IDR/80) sehingga payout tetap ter-backing coin. Yang tersisa:

- Tidak ada bukti transfer/reversal setelah status `success`.
- `withdrawalView` yang menerjemahkan `success→completed`, `failed→rejected` (`wallet_controller.go:224-267`) **tidak dipakai**; `GetWithdrawals` mengembalikan status enum mentah.
- Flutter mengharapkan `completed/processing/rejected` (`withdrawal_screen.dart:371-383`) → status `success`/`failed` tampil sebagai teks mentah merah.
- Admin web memfilter `rejected`, backend menyimpan `failed` (`admin/withdrawal_controller.go:47`) → filter selalu kosong.

### 5.3 Unlock episode (paywall)

- Preview 3 halaman untuk episode terkunci (`reading_controller.go:43-78`); akses penuh hanya bila gratis / sudah unlock.
- `Unlock` (`repositories/episode_unlock_repository.go:54-95`), satu transaksi:
  1. INSERT unlock (unique user+episode → gagal cepat pada double purchase),
  2. debit kondisional `coins >= price`,
  3. kredit author 80%,
  4. dua baris ledger (`purchase` negatif, `reward` positif).
- Kekurangan: ledger `amount_idr = 0`; `gam_season_author_earnings`/`season_supporters` tidak pernah diisi.

### 5.4 Tip & daily reward

- **Tip** (`wallet_controller.go:477-535`): debit pengirim → kredit penerima → kompensasi best-effort bila kredit gagal. Tidak ada DB transaction, tidak ada ledger, penerima tidak divalidasi harus author. Notifikasi dikirim fire-and-forget.
- **Daily reward** (`wallet_controller.go:407-446`): XP = streak × 10 (cap 200), +10 coin tiap hari ke-7.
  - Check-then-insert: dua request bersamaan sama-sama lolos `COUNT=0`; INSERT kedua gagal karena unique constraint tetapi error diabaikan, lalu `gam_user_xp` tetap ditambah → **XP ganda**.
  - `time.Now().Truncate(24h)` memakai zona server; `log_date` DATE di DB. Bila server UTC, pergantian hari terjadi 07:00 WIB.
  - Menulis `gam_user_xp.total_xp`, bukan `usr_users.level/exp_points`.

### 5.5 Inkonsistensi kurs (penting untuk produk)

| Tempat | Nilai |
|---|---|
| Top-up | Rp1.100–1.500 / coin |
| Withdrawal backend | Rp80 / coin (bagi hasil 80:20), min 1.000 coin |
| Dashboard author Flutter | Rp70 / coin (`dashboard_screen.dart:302`) |
| Settings admin | coin_to_idr_rate 1500, fee 30%, min withdrawal Rp50.000 (`settings_controller.go:14-30`) - **tidak dikonsumsi kode mana pun** |

Settings admin hanya in-memory dan tidak dipakai withdrawal/top-up, jadi angkanya menyesatkan.

---

## 6. Gamifikasi

### Desain XP

- 20 level, threshold 0…51.000 (`services/xp_service.go:25-28`).
- Sumber XP (`xp_service.go:11-22`): login 10 (cap 10), baca 5 (cap 50), komentar 5 (25), follow 3 (15), bookmark 2 (10), like 1 (10), mission sesuai hadiah.
- `AwardXP` bagus: cap harian atomik lewat `gam_daily_xp_logs`, total atomik, update season (`xp_service.go:57-101`).

### Kenyataan wiring

| Fitur | Status |
|---|---|
| `AwardXP` | Hanya dipanggil dari `ClaimReward` (`mission_service.go:232`) |
| `TrackActivity` | Tidak pernah dipanggil dari controller mana pun (grep) → progress misi tidak bergerak |
| `CheckAndAwardBadges` | Tidak pernah dipanggil (`badge_service.go:59`); `coins_spent` tidak dihitung |
| Seed misi/badge/season | Tidak ada; `cmd/seed` hanya membuat admin |
| `GetUserMissions` | Melakukan reset progress saat GET (mutasi di GET, `mission_service.go:61-122`) |
| Claim misi | Flip `claimed_at` atomik (baik), tetapi XP/coin best-effort (`_ =`) |
| Leaderboard | Query Postgres `gam_season_xp`; tidak ada Redis sorted set; `rank` tak terpakai |
| `gam_season_supporters`, `gam_season_author_earnings` | Hanya dibaca, tidak pernah ditulis |
| Level user | `SetUserLevel` mengubah `gam_user_xp.current_level`; `usr_users.level/exp_points` tidak pernah disinkronkan |

Efek praktis:

- Dengan DB hasil seed standar, layar misi kosong, badge kosong, leaderboard kosong.
- Satu-satunya XP yang benar-benar bertambah adalah daily reward (menulis langsung ke `gam_user_xp`) dan klaim misi (bila ada baris misi).
- Profil (dari `usr_users`) dan dashboard gamifikasi (dari `gam_user_xp`) bisa menampilkan level berbeda.

---

## 7. Konten, reading, tracking, realtime

### Konten

- Series punya status `draft|ongoing|completed|hiatus`; filter publik `published` diterjemahkan ke `status <> 'draft'` (`series_repository.go:52-90`).
- **Kebocoran**: `FindByID`/`FindBySlug` tidak memfilter status dan mem-preload `Author` penuh (`series_repository.go:59-71`). `Series.Author` di-serialisasi (`models/content.go:41`) sehingga `email` dan `coins` author ikut di response publik. Series draft juga bisa dibuka via `/series/:id`.
- **Episode**: `episodeService.GetByID` tidak memfilter status; episode draft bisa dibaca bila ID diketahui. Halaman tetap mengikuti aturan paywall (preview/akses).

### Reading

- `GET /episodes/:id/read` dan `GET /reader/series/:id/episodes/:episodeId` mengembalikan metadata + `pages` (bila akses) atau `preview_pages` (3 halaman).
- `LogView` hanya dipanggil saat akses penuh.
- `POST .../progress` dan `/track/read` **tidak memeriksa hak akses**; progress/statistik bisa digelembungkan.
- Flutter memanggil dua request per halaman (tracking + progress) tanpa throttle (`reading_screen.dart:105-127`).

### Tracking & flusher

- `TrackRead`/`TrackView` → `TrackingService` langsung menulis DB (upsert history, log view, increment async).
- `scheduler/flusher.go` dirancang mem-pop list Redis `tracking:reads`/`tracking:views` tiap 30 detik, tetapi **tidak ada kode yang mem-push ke list tersebut** (grep hanya menemukan flusher). Pipeline ini efektif mati.
- `popAll` memakai `LRANGE` + `LTRIM` non-atomik; event bisa hilang bila DB gagal setelah trim. Dedup view per batch membuat undercount.

### Notifikasi & WebSocket

```
NotifService.Create → INSERT ntf_notifications → PUBLISH redis "notifications"
ws.Hub subscriber  → terima event → kirim ke channel user (buffer 64)
GET /ws?token=JWT  → satu koneksi per user; koneksi lama diganti
```

- Pesan di-drop bila buffer penuh (`ws/hub.go:132-146`).
- Flutter connect WS saat login/checkToken, **tidak** saat register; reconnect linear 3 detik × 10, tanpa heartbeat.
- Preferensi notifikasi Flutter hanya tersimpan lokal (`settings_screen.dart:16-17`), tidak disinkronkan ke `PUT /notifications/preferences`.

---

## 8. Media & storage

- Presigned PUT R2 15 menit; nama file disanitasi (`controllers/author/upload_controller.go`).
- Tidak ada batas ukuran/content-type di presign dan tidak ada binding kepemilikan file ke episode; metadata halaman bisa menunjuk URL mana pun.
- Upload avatar/banner via server dibatasi 5 MB.
- Image proxy publik `/images/*` mengambil objek apa pun dari bucket, meneruskan `Content-Type` upstream, cache LRU 256 MB + `immutable`. Risiko cache poisoning/XSS bila objek SVG/HTML bisa diunggah.
- Export analytics menulis CSV ke R2 dan mengembalikan URL publik.
- Musik episode: upload presign + PATCH metadata; Flutter memutar dengan `just_audio` (subscription stream tidak dibersihkan di dispose).

---

## 9. Flutter app (`frontend/`)

### Bootstrap & router

- `main.dart`: load `.env` → 3 provider (`AuthProvider`, `MissionProvider`, `NotificationProvider`) → `MaterialApp.router` dengan theme dinamis dari `AuthProvider`.
- Router statis 9 route (`app_router.dart:14-54`), **tanpa redirect/guard/refreshListenable**. Halaman lain dibuka via `Navigator.push`, jadi tidak ada deep link dan otorisasi rute hanya mengandalkan alur UI.
- Tidak ada lokalisasi (`flutter_localizations` tidak dipakai); teks Indonesia/Inggris campur.

### Lapisan data

- `ApiService` singleton: Bearer token, timeout 30 dtk, decode JSON di isolate, parsing envelope `{success,message,data}`, refresh single-flight saat 401 lalu retry sekali, `onForceLogout` bila gagal.
- Token + refresh disimpan di SharedPreferences **tanpa enkripsi**; `.env` berisi base URL dev dan ikut ter-bundle.
- Dua katalog endpoint duplikat: `api_constants.dart` (6 importer) dan `api_endpoints.dart` (32 importer).
- Model sering berupa `Map<String,dynamic>` dan parsing manual; tidak ada repository/usecase per fitur. Mayoritas layar `StatefulWidget + setState` + panggil `ApiService` langsung.

### Peta fitur

| Area | Layar utama | Endpoint kunci |
|---|---|---|
| Auth | splash, login, register, role choice, onboarding author | `/auth/*`, `/auth/switch-role` |
| Reader home | home (FYP), search, library, following, activity | `/reader/fyp`, `/reader/search*`, `/reader/history`, `/reader/bookmarks`, `/reader/episodes/unlocked` |
| Series & reading | detail series, reading, komentar | `/reader/series/:id`, `.../episodes`, `.../progress`, `/comments` |
| Sosial | profil author, koleksi, laporan | follow/bookmark/like, `/reader/collections`, `/reports` |
| Wallet | wallet, payment webview, daily reward | `/wallet`, `/reader/topup/*`, `/wallet/tip`, `/wallet/daily-*` |
| Gamifikasi | dashboard, misi, leaderboard, badge, tier | `/gamification/*`, `/missions*`, `/leaderboard/*` |
| Author | dashboard, series, episode, page editor, analytics, withdrawal | `/author/*` |
| Notifikasi | activity, notification | `/notifications*`, WS |

### Masalah kontrak terverifikasi

| # | Masalah | Bukti |
|---|---|---|
| 1 | Komentar tampil kosong: UI membaca `body`, backend mengirim `content` | `comment_drawer.dart:361`, `my_comments_screen.dart:205` vs `models/social.go:54` |
| 2 | Fallback paket top-up memakai ID `pkg_basic/pkg_standard/...` yang tidak dikenal backend (`pkg_10...`) → 422 saat API packages gagal | `wallet_screen.dart:30-35` vs `wallet_controller.go:360-366` |
| 3 | Status withdrawal: UI mengharapkan `completed/rejected/processing`, backend mengirim `success/failed/pending` | `withdrawal_screen.dart:371-383`; `withdrawalView` tidak dipakai |
| 4 | Edit profil reader mengirim `social_links`, backend membaca `author_social_links` → tidak tersimpan | `reader_profile_screen.dart:963` vs `profile_controller.go:118` |
| 5 | Tombol "Selesai & Simpan" di page editor hanya snackbar + pop; tidak menyimpan apa pun | `page_editor_screen.dart:358-369` |
| 6 | Dashboard author memakai kurs Rp70/coin vs withdrawal Rp80 | `dashboard_screen.dart:302` vs `withdrawal_screen.dart:19-20` |
| 7 | Router tanpa guard peran/sesi | `app_router.dart` tanpa `redirect` |
| 8 | Register tidak connect WebSocket → notifikasi realtime baru aktif setelah login berikutnya | `auth_provider.dart` (connect hanya di login/checkToken) |
| 9 | Preferensi notifikasi tidak tersinkron ke backend | `settings_screen.dart:16-17` |
| 10 | Fallback base URL hardcoded `10.20.10.52:8000` | `api_constants.dart:5-8` |

### Kualitas state/UX

- Layar besar (600–1.700 baris) dengan parsing manual dan dua katalog endpoint → perubahan kontrak mahal dan rawan regresi.
- Loading/error tidak konsisten: sebagian punya retry, sebagian hanya spinner, sebagian menelan error.
- Beberapa controller dialog/form tidak di-dispose; subscription audio tidak dibatalkan.
- Beberapa layar kemungkinan tidak terjangkau dari navigasi (mis. `BadgesScreen`, `DailyRewardScreen`, `RankingInfoScreen`, `TierBenefitScreen`) - perlu dicek ulang saat refactor.
- `fl_chart` dan `shimmer` ada di pubspec tetapi tidak dipakai; chart analytics dibuat manual.

---

## 10. Admin web (`web_admin/`)

### Arsitektur

- Seluruh halaman adalah client component; tidak ada server fetching, `middleware.ts`, `error.tsx`, atau `loading.tsx`.
- Guard hanya di `app/dashboard/layout.tsx:12-18`: cek `user.role` dari Zustand, bukan validitas token. Sebelum rehydrate → blank screen.
- Token di `localStorage` (`admin_token`), tanpa refresh flow; access token 15 menit → admin logout sendiri tiap 15 menit.
- Interceptor 401 (`lib/api.ts:15-25`) menghapus storage dan `window.location.href="/login"` - juga berlaku untuk request login, sehingga password salah memicu reload dan toast error hilang.
- Logout hanya membersihkan localStorage; tidak memanggil `/auth/logout`, cache React Query tidak dibersihkan.
- Base URL fallback `http://127.0.0.1:8000/api/v1`; backend default 8080; tidak ada `.env.example`.

### Halaman

| Halaman | Fungsi | Catatan |
|---|---|---|
| Dashboard | 7 KPI + recent top-up | Query `status` di ledger yang tidak ada → revenue/top-up nol |
| Users | list, ban/restore, adjust coin, history | Aksi tanpa konfirmasi; history query kolom tidak ada |
| Content | takedown/restore series | Tidak ada publish admin |
| Reports | resolve/dismiss | Tanpa catatan resolusi/export |
| Withdrawals | approve/reject | Tanpa konfirmasi kedua; filter `rejected` tidak cocok dengan `failed` |
| Finance | revenue, author earnings, top spenders | Author earnings dari tabel yang tidak pernah diisi; chart div manual |
| Seasons | list/create/end/leaderboard | Create langsung menonaktifkan season aktif tanpa transaksi; tanpa reward |
| Broadcast | kirim notifikasi massal | Tanpa preview/konfirmasi/history; backend loop per user fire-and-forget |
| Settings | 5 field | In-memory, reset saat restart, tidak dipakai domain lain |
| Audit | daftar audit | Action/target selalu `admin`; detail body tidak ditampilkan |

### Masalah data layer (terverifikasi)

- `coin_controller.go:38-63`: cek user tidak memeriksa `Error`/`RowsAffected`; update saldo lalu INSERT ke `trx_transactions` dengan kolom `status, coins_requested, midtrans_order_id, payment_url, notes` yang tidak ada + enum `manual_adjustment` yang tidak ada. Error diabaikan → **saldo berubah tanpa ledger**.
- `dashboard_controller.go:28-31,56-62` dan `finance_controller.go:28-49`: query `trx_transactions.status` → error diabaikan → angka nol.
- `finance_controller.go:86-95`: `gam_season_author_earnings` tidak pernah ditulis (grep) → daftar author earnings kosong; kurs 1500 hardcoded.
- `middleware/admin_audit.go:30-33`: body dibaca maksimal 1 KB lalu **diganti** dengan potongan itu; request >1 KB (settings, broadcast) bisa gagal parsing. Action diambil dari `parts[2]` path `/api/v1/admin/...` → selalu `"admin"`, jadi tercatat `create_admin`/`update_admin`.

---

## 11. Kontrak API & duplikasi

- Endpoint reader punya dua nama untuk operasi yang sama (legacy + alias Flutter), mis.:
  - `/topup` ≡ `/reader/topup/create`
  - `/user/bookmarks` ≡ `/reader/bookmarks`
  - `/missions` ≡ `/gamification/missions`
- Backend juga menyediakan endpoint yang tidak dipakai klien (mis. `GET /admin/users/:id`).
- Flutter punya dua file konstanta endpoint dengan importer berbeda; sebagian path tanpa leading slash dan dinormalkan di `ApiService`.
- Response publik memakai model GORM langsung (bukan DTO), sehingga field sensitif mudah bocor (kasus `Series.Author`).

Rekomendasi arah jangka panjang: satu katalog endpoint, DTO eksplisit untuk response publik, dan hapus alias setelah klien stabil.

---

## 12. Verifikasi yang dilakukan

| Cek | Hasil |
|---|---|
| `go build ./...` | Lulus |
| `go test ./...` | Lulus: `helper`, `repositories`, `services`; paket lain tanpa test |
| Pembacaan kode | Semua klaim §4–§10 dicek langsung ke file yang dirujuk |
| Runtime API | Tidak dijalankan (butuh Postgres/Redis/R2/Midtrans) |
| Flutter analyze/run | Tidak dijalankan |
| Admin build | Tidak dijalankan |

Catatan: beberapa klaim awal analis otomatis dikoreksi setelah verifikasi, contohnya withdrawal IDR (server menghitung ulang kurs) dan serialisasi `sub` JWT (field dangkal menang, bukan duplikat output).

Tabel di atas adalah kondisi **saat deepdive**. Perbaikan yang dikerjakan setelahnya (Fase 1–9) dan hasil verifikasi akhirnya dicatat di §16.

---

## 13. Daftar masalah prioritas

### P0 - perbaiki sebelum produksi

| # | Masalah | Bukti | Dampak |
|---|---|---|---|
| 1 | Adjust coin admin mengubah saldo lalu gagal menulis ledger secara senyap (kolom/enum tidak ada) | `controllers/admin/coin_controller.go:38-63`; `migrations/000005_create_trx_tables.up.sql` | Saldo berubah tanpa jejak audit; tidak bisa direkonsiliasi |
| 2 | Endpoint publik membocorkan `email` + `coins` author dan series draft | `repositories/series_repository.go:59-71`; `models/content.go:41`; `models/user.go:8,20` | Pelanggaran privasi; konten belum rilis bisa dibaca |
| 3 | Logout no-op; access token tidak bisa dicabut; ban tidak memutus sesi | `auth_controller.go:92-96`; `auth_service.go:148-150`; `middleware/auth.go` | Sesi tetap hidup setelah logout/ban |

### P1 - integritas & fitur inti

| # | Masalah | Bukti |
|---|---|---|
| 4 | Dashboard/finance admin selalu nol karena query kolom `status` di ledger | `dashboard_controller.go:28-31`; `finance_controller.go:28-49` |
| 5 | Audit admin memotong body request + action selalu `admin` | `middleware/admin_audit.go:30-33,66-97` |
| 6 | Gamifikasi tidak ter-wire dan tidak ter-seed; level user tidak sinkron | `mission_service.go:124-195`; `badge_service.go:59`; `xp_service.go:94`; `cmd/seed/main.go` |
| 7 | Komentar Flutter kosong (`body` vs `content`) | `comment_drawer.dart:361`; `models/social.go:54` |
| 8 | Fallback paket top-up invalid → pembelian 422 | `wallet_screen.dart:30-35`; `wallet_controller.go:360-366` |
| 9 | Tip tidak transaksional, tanpa ledger, penerima tidak divalidasi author | `wallet_controller.go:477-535` |
| 10 | Daily reward bisa double-XP saat request bersamaan; batas hari memakai zona server | `wallet_controller.go:407-446` |
| 11 | Tombol simpan page editor no-op; reorder fire-and-forget | `page_editor_screen.dart:358-405` |
| 12 | Status withdrawal mentah vs label UI; filter admin `rejected` tidak cocok | `withdrawal_controller.go:47`; `withdrawal_screen.dart:371-383` |

### P2 - hardening & kualitas

| # | Masalah | Bukti |
|---|---|---|
| 13 | JWT secret fallback, CORS default `*`, rate limiter in-memory/`Throttle` stub | `config/config.go:89,112`; `middleware/rate_limiter.go` |
| 14 | WS token di query + origin check dimatikan | `ws/hub.go:43-60` |
| 15 | Top-up belum memanggil Midtrans Snap; bonus paket diabaikan; `fraud_status` tidak dicek | `wallet_controller.go:138-141`; `transaction_service.go:70-74` |
| 16 | Settings admin in-memory, tidak dipakai, kurs/fee berbeda dari domain | `settings_controller.go:14-30` |
| 17 | Tracking flusher tanpa producer; `LRANGE+LTRIM` non-atomik | `scheduler/flusher.go:68-164` |
| 18 | Upload presign tanpa batas ukuran/tipe/kepemilikan; image proxy meneruskan content-type arbitrer | `upload_controller.go`; `image_proxy_controller.go` |
| 19 | Admin: session 15 menit tanpa refresh, login 401 reload, logout lokal, guard client-only | `login/page.tsx:24-39`; `lib/api.ts:15-25`; `dashboard/layout.tsx:12-18` |
| 20 | Dokumentasi repo usang (Laravel), port 8000/8080 tidak konsisten, `.env` Flutter ter-track | `README.md`; `.env.example`; `frontend/.env` |

---

## 14. Jalur belajar yang disarankan

Urutan membaca agar mental model terbentuk cepat (±1–2 hari):

1. **Kontrak & bootstrap**: `backend_golang/routes/api.go` → `cmd/main.go` → `helper/response.go`.
2. **Auth**: `helper/jwt.go` → `middleware/auth.go` → `services/auth_service.go` → `controllers/shared/auth_controller.go`.
3. **Data**: `migrations/*.up.sql` (kelompok per prefix) → `models/*.go`. Perhatikan mana yang SQL-only vs AutoMigrate.
4. **Konten & paywall**: `repositories/series_repository.go` → `services/episode_service.go` → `services/unlock_service.go` → `repositories/episode_unlock_repository.go` → `controllers/reader/reading_controller.go`.
5. **Uang**: `controllers/reader/wallet_controller.go` → `services/transaction_service.go` → `repositories/transaction_repository.go`. Petakan mana yang transaksional dan mana yang tidak.
6. **Gamifikasi**: `services/xp_service.go` → `services/mission_service.go` → `services/badge_service.go` → `controllers/gamification/*`. Bandingkan dengan pemanggilnya (grep) untuk melihat fitur yang belum ter-wire.
7. **Async**: `scheduler/flusher.go`, `services/notification_service.go`, `ws/hub.go`.
8. **Flutter**: `main.dart` → `core/services/api_service.dart` → `core/services/auth_provider.dart` → `core/routing/app_router.dart` → layar per fitur (`home` → `series_detail` → `reading` → `wallet`; lalu `author/*`).
9. **Admin**: `lib/api.ts` → `app/login/page.tsx` → `app/dashboard/layout.tsx` → halaman per modul → `backend_golang/controllers/admin/*` untuk membandingkan.

Pertanyaan uji pemahaman:

- Mengapa `SettleTopUp` aman terhadap webhook ganda, dan mengapa `SendTip` tidak?
- Di mana `AwardXP` dipanggil, dan mengapa progress misi tidak pernah naik?
- Mengapa `GET /series/:id` bisa membocorkan email author?
- Apa yang terjadi bila `PUT /admin/settings` mengirim body >1 KB?
- Mengapa status withdrawal di Flutter berbeda dari yang disimpan backend?
- Bagian mana yang SQL-migration-only dan akan hilang bila DB dibangun tanpa menjalankan server?

---

## 15. Kesimpulan

Backend Go ini menunjukkan evolusi dari prototipe Laravel ke arsitektur berlapis yang jauh lebih serius, terutama pada alur uang (webhook, idempotensi, row-level conditional update). Namun ada pola yang konsisten: **lapisan domain yang bagus tidak selalu terhubung ke permukaan produk**. Gamifikasi, tracking, finance admin, audit, dan beberapa kontrak Flutter berada di kondisi "kode ada, wiring belum". Prioritas tertinggi bukan menambah fitur, melainkan menutup celah integritas (coin admin, sesi) dan menyambungkan kembali bagian yang sudah setengah jadi.

---

## 16. Eksekusi perbaikan (Fase 1–9), penyelesaian sisa, & verifikasi akhir

Sembilan fase perbaikan dari daftar masalah §13 sudah dikerjakan. Ringkasan per fase:

| Fase | Isi utama |
|---|---|
| 1 Integritas uang | Settle top-up idempoten (update bersyarat + increment atomik), tahan coin saat pengajuan withdrawal, refund di transaksi yang sama, unlock & tip dengan penjaga `coins >= ?`, klaim hadiah misi hanya sekali |
| 2 Keamanan & akses | Verifikasi signature SHA512 webhook, rotasi refresh token per JTI + pencabutan, `logout` tanpa body mencabut semua sesi, rate limit, CORS ketat, tidak ada serialisasi email/field privat |
| 3 Reporting & audit admin | `sys_settings` settings runtime, audit log admin untuk request mengubah data, dashboard/finance/report memakai angka sumber yang sama |
| 4 Gamifikasi | Misi ter-track otomatis (`activity_service`), badge, XP/level, season & leaderboard tersambung ke endpoint |
| 5 Tracking, notifikasi, media | Log view/progress, notifikasi in-app + WS broadcast, upload presigned R2, image proxy dengan allowlist prefix & sniffing tipe |
| 6 Flutter | Kontrak API dirapikan (envelope, `errors`, pagination), auth provider & refresh, layar misi/badge/wallet/author diperbaiki |
| 7 Admin web | Interceptor refresh tunggal, timeout, guard hydrated, dialog konfirmasi, pesan error field dari backend |
| 8 Seed & dokumentasi | Seeder idempoten (admin, 8 misi, 9 badge, season), pelabuhan 8080 diseragamkan, README & skrip `.bat`, Midtrans Snap nyata (503 bila belum dikonfigurasi, tanpa URL palsu) |
| 9 Build, test, audit | Audit Read-only atas file berubah + verifikasi akhir satu putaran |

Yang ditutup pada tahap audit terakhir:

- Enam temuan audit admin web: `deleted_at` dikirim eksplisit (takedown terbaca benar), pesan 422 field-first di toast, konfirmasi withdrawal di-reset saat gagal, `logout` admin tanpa refresh token basi, 401 pasca-retry membersihkan sesi, `queued: 0` konsisten dengan "No recipients found".
- `helper.SafeGo` (baru, dengan test) untuk broadcast, notifikasi tip, penghitung view, dan subscriber Redis WebSocket - panic di pekerjaan latar tidak lagi menjatuhkan proses; subscriber juga memulihkan diri per pesan lalu reconnect.
- Aturan uang tidak lagi di-hardcode di aplikasi: `GET /wallet` mengirim `coin_to_idr_rate`, `min_withdrawal_coins`, `min_withdrawal_idr`, `platform_fee_percent`, `max_tips_per_day`; Flutter membacanya lewat `core/utils/money_rules.dart` dan memakainya di layar penarikan, dashboard author, dan panduan author (teks minimum lama 10.000 coin sudah dibetulkan).
- `TextEditingController` dialog penarikan kini di-dispose saat dialog ditutup.

Penyelesaian sisa Fase 9 (tanpa deploy, tanpa menulis DB):

- **Maintenance mode ditegakkan.** `middleware.Maintenance` membaca cache platform settings per request. Trafik pembaca dibalas 503; `/api/v1/admin`, `/api/v1/auth`, `/api/v1/webhooks`, `/health`, `/ws`, dan `OPTIONS` tetap terbuka agar admin bisa mematikan mode dan pembayaran berjalan tetap settle. Prefix dicocokkan per segmen (`/healthz` tidak lolos).
- **Batas tip harian atomik.** Hitungan dipindah ke dalam `TransferTip` setelah `pg_advisory_xact_lock` per pengirim, sehingga dua request serentak pada tip terakhir tidak bisa sama-sama lolos. Error baru `ErrTipDailyLimit` dipetakan ke pesan 400; pengecekan pre-transaksi di controller dihapus.
- **Seed divalidasi sebelum menyentuh DB.** `services.IsKnownMissionCode` / `IsKnownBadgeCondition` memastikan setiap `condition_type` seed benar-benar dievaluasi; `cmd/seed` gagal cepat dengan pesan jelas bila ada salah ketik. Ada test positif dan negatif.
- **Test webhook signature.** Tiga unit test di `controllers/reader`: signature valid diterima; signature kosong/salah, nominal/status/order diubah ditolak; server key kosong fail-closed.
- **Aturan uang Flutter dapat diuji.** `MoneyRules.fromPayload` dipisah dari `refresh()`, dengan `frontend/test/money_rules_test.dart` (6 test: nilai valid, fallback per field, batas persentase, desimal JSON, payload bukan Map, konversi Rupiah).
- **`frontend/.env` dilepas dari index git** dengan `git rm --cached` (file lokal tetap ada, diabaikan `.gitignore`); belum ada commit.

Hasil verifikasi akhir (satu putaran, tanpa deploy):

| Cek | Hasil |
|---|---|
| `go build ./...` | Lulus |
| `go vet ./...` | Lulus |
| `go test ./...` | Lulus - 7 paket punya test (`cmd/seed`, `controllers/reader`, `helper`, `middleware`, `pkg/midtrans`, `repositories`, `services`), 17 paket tanpa test |
| `gofmt -l .` | Kosong |
| `flutter analyze --no-pub` | `No issues found!` |
| `flutter test` | Lulus - 6 test `money_rules_test.dart` |
| `npm run lint` (admin) | Bersih |
| `npm run build` (admin) | Lulus - Next.js 16.2.9, 15 route statis |
| `git diff --check` | Bersih |
| Cek suntingan silang skema | Seed & settings SQL dicocokkan dengan `migrations/000001`, `000004`, `000008`: kolom, `UNIQUE (email)`, `UNIQUE (slug)`, `UNIQUE (key)`, `gam_mission_type` (`daily|weekly|onetime`), `?::jsonb` |
| Kode misi/badge | Delapan `condition_type` seed = persis `activityMissionMap`; empat tipe badge seed = konstanta `badge_service.go`; kini dijaga test seeder |
| SQL mentah | Tidak ada SQL hasil `Sprintf`/konkatenasi string; semua ter-parameterisasi |
| Rantai admin | `v1.Group("/admin", middleware.Auth(), middleware.AdminOnly())` + `AdminAudit` |
| Jalur uang | `SettleTopUp`, `HoldAndCreateWithdrawal`, `ProcessWithdrawal`, `TransferTip`, `Unlock`, `ClaimReward` dibaca ulang: transaksional, update bersyarat, `TranslateError: true` |

Batasan yang tersisa (dinyatakan jujur, bukan lolos diam-diam):

1. Snap Midtrans belum dipanggil ke layanan sungguhan (kredensial/jaringan tidak tersedia di lingkungan ini); jalur itu hanya diuji dengan unit test berbasis httptest.
2. Semua audit DB bersifat baca-saja: `go run ./cmd/seed` dan `PUT /admin/settings` belum dieksekusi ke Postgres nyata, jadi upsert dan advisory lock tip diverifikasi lewat kompilasi/unit test, bukan runtime Postgres.
3. Maintenance sengaja membuka admin/auth/webhook/health/WebSocket; pembaca yang memegang JWT tetap bisa memanggil endpoint yang di-allowlist (mis. `GET /auth/me`), tetapi seluruh endpoint konten dan uang dibalas 503.
4. `frontend/.env` sudah keluar dari index git tetapi penghapusan itu belum di-commit; file lokal tetap dipakai pengembangan.
5. Tidak ada deploy dan tidak ada commit selama pekerjaan ini.

---

## 17. Eksekusi optimasi (Fase A–G), media pipeline, & verifikasi akhir

Setelah §16, permintaan berikutnya adalah optimasi: "kerjakan semuanya secara bertahap", plus tiga syarat eksplisit untuk media - **semua file (PNG, musik, dll.) terkompresi otomatis sebelum masuk R2**, **hasil kompresi tidak boleh bikin foto jadi burik**, dan **harus ada batas upload lagu & gambar**. Tujuh fase dikerjakan berurutan; fase yang saling bebas dijalankan sebagai agen paralel.

| Fase | Isi utama |
|---|---|
| A Throttle & proxy gambar | `middleware.Limit(Bucket)` menggantikan `Throttle` stub: kuota per user (bukan per IP bersama) dengan Redis + fallback memori, header `X-RateLimit-*`, 12 test di `rate_limiter_test.go`. Image proxy mengirim `ETag`/`Last-Modified` (304 tanpa membaca body), `Accept-Ranges: bytes` + dukungan Range, streaming (bukan buffer penuh), dan cache LRU byte-bounded (`pkg/cache/lru.go`, `IMAGE_CACHE_MB` = 256) |
| B Media pipeline | Paket baru `pkg/media` (`detect`, `image`, `audio`, `policy`, `media`) di belakang semua jalur upload: halaman episode, musik, cover, avatar. Batas & kualitas datang dari `pkg/platformsettings` sehingga admin bisa mengubahnya tanpa deploy. `helper/upload.go` membaca part dengan plafon ingest dan memetakan penolakan ke pesan yang menyebut batasnya |
| C Gamifikasi async | `services/activity_queue.go` + `activity_service.go`: pekerjaan XP/misi/badge/support pindah ke antrean terbatas ber- worker (bukan goroutine per request), dengan counter `ran`/`dropped`/`pending` (`QueueStats`). `xp_service.go` dan `gamification_batch_test.go` menegakkan pembaruan batch alih-alih loop per baris |
| D DTO privat + indeks | `dto/public_user.go` (baru): `PublicUser`, `FollowEntry`, `LeaderboardEntry`, `CommentEntry` - proyeksi datar untuk data user orang lain; test-nya mengunci daftar kunci yang boleh keluar dan melarang `author_tier`, email, dsb. ke klien. Migrasi `000015`–`000018` menambah indeks komposit/partial untuk leaderboard, katalog publik, agregat admin ber-dasar waktu, dan urutan daftar |
| E Flutter reader | Decode gambar dibatasi (`memCacheWidth`/`cacheWidth` di kartu, home, reader, detail seri, avatar komentar) sehingga RAM tidak penuh oleh bitmap 2048px; `compute(jsonDecode, body)` untuk payload besar di `api_service.dart`; `reading_screen.dart` dan `home_screen.dart` dibangun ulang mengikuti token tema 3 preset |
| F Timeout & observabilitas | Timeout koneksi DB lewat DSN (`connect_timeout`, `statement_timeout`, `idle_in_transaction_session_timeout` - `config.DBStatementTimeoutSecs` dkk.), `/health/ready` (baru) memprobe Postgres + Redis dengan deadline per probe dan menampilkan uptime, goroutine, isi antrean gamifikasi; `http.Server` dengan `ReadHeaderTimeout`/`IdleTimeout`/`MaxHeaderBytes`; dashboard admin jadi paralel; admin web: `gcTime`, `refetchOnWindowFocus: false`, input pencarian di-debounce |
| G Verifikasi | Satu putaran build + test + audit silang untuk ketiga surface (bagian bawah §17 ini) |

### Yang ditutup di Fase D dan mengapa bentuknya begitu

- **Bug nyata yang ditemukan bukan soal privasi, tapi bentuk data.** Tab Pengikut/Yang Diikuti di Flutter membaca `avatar_url`, `pen_name`, `name`, `level`, `id` di tingkat atas baris, sementara server memproyeksikan objek bersarang `follower`/`followed`. Akibatnya kedua tab selalu kosong dan tombol unfollow tidak pernah cocok dengan id mana pun. `FollowEntry` sekarang menanamkan `PublicUser` secara anonim (kuncinya flat) sekaligus menyimpan `follower_id`/`followed_id`/`created_at`; baris yang user-nya tidak ikut ter-Preload (akun keras terhapus) dibuang, bukan dikirim sebagai entry tanpa nama.
- **Angka tile Following dikirim.** `followers_count` dan `series_count` tidak pernah ada di respons mana pun, jadi setiap tile tertulis "0 followers 0 series". `SocialController.followCounts` mengambil keduanya dengan **dua query `GROUP BY` per halaman** (bukan 2 query × per_baris), dan definisi "seri" disamakan dengan kartu author di `discover_controller.GetAuthorProfile` (`status <> 'draft' AND deleted_at IS NULL`) supaya dua tempat tidak beda angka. Query best-effort: kalau salah satu gagal, angkanya tampil 0, bukan seluruh layar gagal.
- **Regression yang ditakutkan tidak terjadi.** `GetTopAuthors` memproyeksi manual dan tetap mengirim `author_tier`; `leaderboard_screen.dart` dan `comment_drawer.dart` dibaca ulang dan tidak kehilangan satu field pun yang mereka pakai.

### Media pipeline (Fase B) - aturan "lebih kecil, tidak pernah lebih buruk"

Ini jawaban langsung untuk tiga syarat user, dan peraturannya ada di satu tempat (`pkg/media/policy.go`, `DefaultPolicy`):

| Aturan | Nilai bawaan | Efek |
|---|---|---|
| Batas gambar per upload | 8 MiB | Di atas itu ditolak **sebelum** diproses |
| Batas musik per upload | 12 MiB | Sama; pesan error menyebut angka batasnya |
| Durasi maksimum musik | 600 detik | Ditolak sebelum transcode (ErrTooLong) |
| Sisi terpanjang gambar | 2048 px | Hanya di-downscale bila **lebih besar**; tidak pernah upscale |
| Kualitas JPEG re-encode | 88 | Tinggi; dipakai hanya saat re-encode benar-benar menghemat byte |
| Pass-through di bawah | 350 KiB | File kecil disimpan apa adanya - tidak di-recompress, tidak kehilangan kualitas kedua kalinya |
| Bitrate musik | 128 kbps MP3 | Hanya dipakai saat transcode menghasilkan file lebih kecil |
| Saklar kompresi | `CompressEnabled: true` | Batas tetap ditegakkan walaupun kompresi dimatikan |

Dua penjaga yang membuat "burik" tidak mungkin terjadi secara diam-diam: encoder **menolak output yang lebih besar dari input** (jadi kompresi tidak pernah justru merusak), dan `Report` (`original_bytes`, `stored_bytes`, `encoder`, dimensi, durasi) ikut dikirim ke author sehingga hasilnya terlihat, bukan tebak. PNG yang sudah optimal lolos tanpa re-encode; format di-deteksi dari isi byte (`detect.go`), bukan dari ekstensi atau `Content-Type` yang dideklarasikan klien.

### Keputusan yang diambil sadar, bukan kelalaian

- **`ReadTimeout` dan `WriteTimeout` server sengaja 0.** Diverifikasi dari sumber GOROOT: `ReadHeaderTimeout` deadline-nya dicabut sebelum handler jalan (aman dipasang), tetapi `ReadTimeout` memasang deadline baca-seluruh-request yang tidak pernah dicabut untuk koneksi yang di-`Hijack` - dan `/ws` di-hijack. `WriteTimeout` dipasang lewat defer tepat sebelum handler dan ikut memotong streaming proxy gambar dari R2. Jadi yang dipasang hanya `ReadHeaderTimeout: 10s`, `IdleTimeout: 90s`, `MaxHeaderBytes: 1 MiB`; perlindungan latensinya dipindah ke tempat yang benar: plafon ukuran body per rute, rate limit per user, dan `statement_timeout` di DSN.
- **Timeout SQL lewat DSN, bukan refactor `WithContext` per repository.** Mengubah ~11 repository menjadi context-aware adalah diff besar yang tidak menambah apa pun di atas menyetel `statement_timeout`/`idle_in_transaction_session_timeout` di koneksi: Postgres tetap membatalkan query lambat, dan session yang menggantung tidak menahan pool. Satu-satunya jalur yang memang butuh context per query sudah punya sendiri (`runDashboardAggregates`, probe `/health/ready`).
- **`QueueStats` sengaja tidak masuk interface `ActivityService`.** Test yang ada melakukan assertion tipe `.(*activityService)`; `main.go` membacanya lewat type-assertion opsional, jadi tidak ada kontrak publik yang berubah.

### Dashboard admin paralel - dan bukti keamanan concurreny-nya

Sembilan agregat `GetOverview` dulu jalan berurutan; latensi endpoint = jumlah semuanya, dan salah satunya (`SUM` penuh `trx_top_ups`) tidak bertumbuh kecil. Sekarang satu goroutine per agregat dengan `sync.WaitGroup` + semaphore `dashboardMaxWorkers = 4` dan `context.WithTimeout(c.Request.Context(), 5s)` per query, sehingga latensi endpoint = agregat terlambat, bukan total - dan satu agregat lambat tidak menyeret seluruh halaman.

Dua hal yang diverifikasi ke sumber GORM v1.31.1, bukan diasumsikan: `WithContext` memanggil `Session(&Session{Context: ctx})`, dan `Session` **mencopy `Statement`** (`gorm.go:280-283` → `statement.go:529`: `Clauses` map baru, buffer SQL dan `Vars` disalin) - yang dibagi antar goroutine hanya `ConnPool` (`*sql.DB`, memang safe concurrently). Karena tidak dua goroutine menulis field yang sama dan pembacaan `dashboardMetrics` terjadi setelah `wg.Wait()`, keamanannya datang dari edge happens-before WaitGroup. Test-nya menjaga kontrak yang tidak bisa dijaga oleh kompilasi: tiap agregat memegang `Statement` sendiri (dedup by pointer), context-nya turunan request + punya deadline dalam plafon, panic di satu agregat tidak menjatuhkan proses (goroutine itu di luar jangkauan recovery Gin), dan ketika **semua** query gagal klien tetap menerima 200 dengan **sembilan kunci yang sama** bernilai nol - bentuk respons tidak pernah berubah.

Perbaikan data yang ikut keluar: pendapatan dihitung dari `trx_top_ups` karena ledger `trx_transactions` **tidak punya kolom `status`** - query lama selalu error dan `total_revenue_idr` selalu 0, di dashboard maupun `GetOverview` finance. Jendela waktu juga tidak lagi konkatenasi string: `INTERVAL '<...>'` diganti `?::interval` ter-parameterisasi, dan `GetAuthorEarnings` yang tadinya memindai SELURUH riwayat dua kali (count + halaman) sekarang menghormati `period` dengan default 30 hari, sama seperti `GetOverview`. `finance_controller_test.go` membuktikannya dari statement DryRun: dua cabang CTE harus terpotong `$N::interval`, jumlah placeholder = jumlah argumen, dan tidak ada `?` yang tertinggal. `web_admin/app/dashboard/finance/page.tsx` ikut disambungkan supaya pemilih period benar-benar mengatur kedua leaderboard (sebelumnya "Top Author Earners" diam-diam tidak ikut berubah) dan judul kartu menyebut rentang + sumber angkanya.

### Hasil verifikasi Fase G (satu putaran)

| Cek | Hasil |
|---|---|
| `gofmt -l .` (backend) | Kosong |
| `go build ./...` | Lulus |
| `go vet ./...` | Lulus |
| `go test -count=1 -timeout 420s ./...` | Lulus - **15 paket** punya test dan semuanya `ok`: `cmd/seed`, `config`, `controllers/admin`, `controllers/reader`, `controllers/shared`, `dto`, `helper`, `middleware`, `pkg/media`, `pkg/midtrans`, `pkg/platformsettings`, `pkg/r2`, `repositories`, `services` |
| `npx tsc --noEmit` + `npm run build` (admin) | Lulus - Next 16.2.9, 15 route statis ter-prerender |
| `flutter analyze` | `No issues found!` (35,7 s) |
| `flutter test` | Lulus - 6 test `money_rules_test.dart` |
| `flutter build apk --debug` | Lulus - `frontend/build/app/outputs/flutter-apk/app-debug.apk` |
| `git diff --check` | Bersih |
| Kontrak JSON dashboard admin | 9 kunci diuji eksplisit terhadap `web_admin/app/dashboard/page.tsx`; tidak ada yang di-rename |
| Sumber GORM & net/http | `Session`/`Statement.clone()` dan siklus `ReadHeaderTimeout` vs `ReadTimeout`/`WriteTimeout` dibaca dari modul cache/GOROOT sebelum keputusan timeout dan paralelisme diambil |
| File mati | `routes/router.go`, `middleware/cors.go`, `scheduler/flusher.go` dihapus (konsumen terakhir sudah tidak ada; `flusher` mengonsumsi key Redis yang tidak pernah diisi). Baris temuan §4 tentang `middleware/cors.go` kini historis - filenya sudah tidak ada |

### Batasan yang tersisa

1. `-race` tidak bisa dijalankan di lingkungan ini (`go: -race requires cgo`, tidak ada C compiler). Keamanan concurreny dashboard dan antrean gamifikasi dibuktikan lewat reasoning + test perilaku (Statement sendiri-sendiri, peak worker, panic recovery), bukan detektor race.
2. Migrasi `000011`–`000018` **ditulis tapi belum diterapkan** - skema dikelola owner. Tanpa `000015`–`000018` query lama tetap benar, hanya lebih lambat; sebagian indeks yang diklaim file-file itu belum ada di DB.
3. Tidak ada `EXPLAIN`/pengukuran latensi sungguhan: tidak ada DB produksi di sini, jadi klaim "endpoint = agregat terlambat" dan penghematan indeks bersifat struktural, bukan terukur. `trx_episode_unlocks.created_at` (predikat baru di CTE earnings) belum punya indeks berawalan waktu - kandidat fase berikutnya.
4. Kompresi media belum dipanggil end-to-end ke R2; jalur image/audio diuji dengan test paket dan fixture, dan `ffmpeg`/`ffprobe` harus tersedia di host (`MEDIA_FFMPEG_PATH`, `MEDIA_FFPROBE_PATH`). Tanpa keduanya, musik tetap ditolak/dilayani sesuai batas tapi tidak ditranscode.
5. `period=all` di finance = 36.500 hari (~100 tahun), bukan tiadanya predikat - supaya satu bentuk query tetap berlaku untuk semua opsi.
6. MuMu/emulator tidak dijalankan ulang pada putaran ini; verifikasi Flutter berhenti di analyze + unit test + APK debug.
7. Tidak ada commit dan tidak ada deploy. 225 path masih working tree (±4.500 baris tambah di backend, 2.900 di Flutter, 700 di admin web).

---

## 18. Uji end-to-end: login, notifikasi, dan "yang berhubungan dengan Google"

Suite: `backend_golang/scripts/e2e_auth_notify.mjs` (Node 24, tanpa dependensi).
Instans uji: build yang sama dijalankan sendiri di port **8090** dengan Redis
Docker proyek (`REDIS_PORT=6380`) supaya proses dev milik owner di 8080 tidak
disentuh. DB target = Supabase dev (kosong sebelum uji). Hasil: **74 lulus, 0
gagal, 4 "belum terpasang"**.

### Yang terbukti bekerja

| Area | Bukti runtime |
|---|---|
| Register | 201 + pasangan token (auto-login), tidak ada bocor hash `$2a$`, role `author` tersimpan, duplikat email 409, password pendek 422 `errors.password` |
| Login | 200 + pasangan token; salah sandi dan email tak dikenal sama-sama 401 `"Email atau kata sandi salah."` → tidak ada enumerasi akun |
| Middleware | `/auth/me` milik sendiri; refresh token ditolak sebagai access token (401); token rusak 401; tanpa header 401 |
| Rotasi refresh | refresh 200 → pasangan baru; JTI lama dipakai ulang 401 `"refresh token not found or already used"` |
| Switch role | reader↔author 200 dengan claim baru; naik ke `admin` ditolak 400 |
| Rate limit | ledakan login → 429 dengan `Retry-After: 60` + `X-RateLimit-*` + envelope Indonesia; keranjang API reader tetap 200 (bucket terpisah); pulih setelah satu jendela |
| Preferensi | 13 tipe kanonik, peta datar; PATCH bentuk klien dan PUT bentuk terstruktur keduanya bekerja; key asing 422 dan jumlah tipe tetap 13 |
| Alur notifikasi penuh | tip → debit+kredit+ledger → baris DB → Redis pub/sub → push WebSocket (`tip_received`, body Indonesia "mengirimmu 40 koin"), `unread_count` naik, mark-read 200 dan unread turun, mark-read milik orang lain 404 |
| Gerbang preferensi | dengan `tip_received` mati: tip tetap sukses (uang bergerak), tapi tidak ada push dan tidak ada baris baru |
| Broadcast | `target=reader` → `queued` per penerima, push WS + baris DB terfan-out |
| Logout | logout dengan refresh di body mencabut JTI itu (refresh berikutnya 401); `logout-all` 200 dan seluruh refresh sesi mati |
| Hub | `/ws?token=` hanya menerima access token; tanpa token dan dengan refresh token koneksi ditutup; `/ws/stats` menghitung klien |

### Temuan 1 - `helper.NoContent` bukan 204

`helper/response.go:59-65` sengaja membalas **200 + `{success:true,message}`**.
28 handler memakainya (logout, mark-read, delete series/episode/koleksi,
progress baca, dsb). Draf awal suite ini menandai 5 titik gagal karena
mengharapkan 204 status; setelah kode dibaca, yang salah adalah ekspektasi
testnya. Klien Flutter memakai `response.success || statusCode == 204`, jadi
tidak ada yang rusak. Sisanya hanya nama fungsi yang menyesatkan - bukan bug.

### Temuan 2 - 11 dari 13 tipe preferensi tidak punya produser

Pemindaian seluruh backend: `notifSvc.Create` dipanggil di **3 titik saja** -
`wallet_controller.go:653` (`tip_received`), `unlock_service.go:147`
(`episode_unlock`), `broadcast_controller.go:53` (`announcement`).
Yang tidak pernah dipancarkan siapa pun: `new_follower`, `new_comment`,
`comment_reply`, `comment_like`, `episode_like`, `series_like`, `new_episode`,
`mission_complete`, `badge_earned`, `level_up`, `daily_reward`.
Bukti runtime: `POST /reader/follow/:id/toggle` → `{"following":true}` dan
keadaan follow benar-benar berubah di DB, tapi nol notifikasi (WS dan REST).
`SocialController` memang tidak punya dependensi `notifSvc`. Dampak ke
pengguna: layar pengaturan Flutter menawarkan saklar "Mission alerts"
(`settings_screen.dart:95-111` menulis `mission_complete`) dan tombol push
global yang menulis ulang 13 tipe - semuanya saklar mati. Tiga layar
(`author_notification_screen.dart`, `activity_screen.dart`) sudah menyiapkan
ikon/warna/label untuk tipe-tipe yang tak pernah datang itu.
`announcement` adalah kasus terbalik: dipancarkan, tapi tidak ada di katalog,
sehingga user tidak bisa mematikannya.

### Temuan 3 - Google: fiturnya tidak ada

Rute 404 semua (`/auth/google`, `/auth/google/callback`,
`/auth/social/google`, `/notifications/device-token`, `/notifications/fcm`).
Grep seluruh repo untuk `GoogleSignIn|sign_in_with_google|firebase|messaging.|FCM|oauth2|client_id|billing` → nol hasil. Tidak ada
`frontend/android/app/google-services.json`, tidak ada
`GoogleService-Info.plist`, nol dependensi firebase/google di `pubspec.yaml`
dan `pubspec.lock`, nol kunci Google di `.env.example`.
Semua kemunculan "google" yang tersisa bukan fitur: `github.com/google/uuid`
(pustaka UUID), `next/font/google` (font Geist di admin web), teks "Google
Docs" dan deteksi `docs.google.com` di layar detail serial, dan roadmap
(`TODO.md:268`, `DEVELOPMENT_ROADMAP.md:95`) yang masih mencentang "social
login (Google/Apple)" sebagai rencana.
Notifikasi hari ini = REST + WebSocket milik sendiri, bukan FCM, jadi aplikasi
tidak bisa membangunkan ponsel dari background.

### Catatan operasional

- Suite ini menulis data: akun `e2e-reader-*`/`e2e-author-*` baru (reader id 8, author id 9 pada run terakhir), penyesuaian koin oleh admin, dua tip, satu broadcast. Tidak menyentuh data milik orang lain.
- Redis `.env` (`REDIS_PORT=6379`) milik proyek lain dan butuh auth → NOAUTH. Instance ini harus dijalankan dengan Redis proyek di 6380.
- `ALLOWED_ORIGINS` default `*` membuat WS lintas asal diterima; di produksi perlu daftar origin.
- Object storage nonaktif di instans ini (kredensial R2 kosong) → jalur upload menjawab 503, jadi pipeline media tidak ikut diuji end-to-end di sini.
- `episode_unlock` tidak diberi bukti runtime: butuh seri + episode + saldo unlock, sementara DB uji kosong.
- Tidak ada commit, tidak ada deploy.

### Tindak lanjut (2026-11-03): implementasi & verifikasi akhir

Temuan 2 dan 3 di atas sudah ditindaklanjuti, dan suite yang sama dijalankan
ulang dari keadaan bersih. Hasil akhir: **109 lulus, 0 gagal, 1 "belum
terpasang"** - satu-satunya todo adalah tripwire `enabled=true` yang memang
baru menyala setelah kredensial Google asli diisi owner.

Status per area:

| Area | Keadaan akhir | Bukti |
|---|---|---|
| Produser notifikasi | Semua produser terpasang: `new_follower`, `new_comment`, `comment_reply`, `comment_like`, `episode_like`, `series_like`, `new_episode`, `episode_unlock`, `tip_received`, `mission_complete`, `badge_earned`, `level_up`, `daily_reward`, `announcement` | 12 tipe terbukti runtime (REST + WebSocket); `level_up`/`badge_earned` dijaga unit test karena bergantung pada perubahan level/badge yang tidak selalu terjadi di satu run |
| Katalog preferensi | 14 tipe kanonik, termasuk `announcement`; klien bisa mematikan broadcast admin | e2e §4 dan §9: jumlah tepat 14, tidak ada tipe hilang, setiap tipe punya produser |
| Device token | Tabel `ntf_device_tokens` ada; `POST /notifications/device-token` 201, idempoten, token selalu ter-mask di respons, platform asing/token kosong 422, DELETE melepas perangkat | e2e §8 (6 cek) |
| Google Sign-In | Kerangka penuh, MATI secara default: `/auth/google/config` selalu 200 `{enabled:false,…}`; tiga endpoint alur 503; tidak ada sesi yang bisa terbit tanpa kredensial | e2e §8 (6 cek) + `pkg/googleauth`, `services`, `controllers/shared` unit test |
| Perbaikan AutoMigrate | Tag `uniqueIndex` pada kolom yang di DB berupa UNIQUE constraint (`usr_users.email`, `usr_refresh_tokens.token_id`, `cnt_genres.name/slug`, `cnt_series.slug`, `gam_badges.name/slug`, `trx_top_ups.*`, `sys_settings.key`) diganti `unique`. Sebelumnya GORM mencoba `ALTER TABLE usr_users DROP CONSTRAINT uni_usr_users_email` yang tidak ada; error itu membatalkan seluruh batch sehingga `ntf_device_tokens`/`usr_social_accounts` tidak pernah terbuat | Boot log bersih (tanpa `SQLSTATE 42704`), kedua tabel ada, e2e device-token hijau |
| Verifikasi waktu JWT | Klaim `iat`/`exp`/`nbf` dibaca lewat `jwtTime`: menerima epoch detik (bentuk Google) maupun RFC3339, dengan batas ±2 menit | `go test ./pkg/googleauth/` |
| Input `POST /auth/google` | `id_token` di-trim; kosong/spasi → 422 tanpa memanggil verifier dan tanpa XP | unit test controller |
| Tujuan redirect callback | Slash penutup `GOOGLE_RETURN_URL`/`APP_URL` dibuang agar fragment token menempel konsisten (`…callback#…`) | unit test controller |

Verifikasi akhir yang dijalankan:

- `go build ./...`, `go vet ./...`, `gofmt -l .` → bersih.
- `go test -count=1 ./...` → seluruh 15 paket `ok`.
- `node backend_golang/scripts/e2e_auth_notify.mjs` → 109 lulus / 0 gagal / 1 todo.
- `flutter analyze --no-pub` → no issues; `flutter test` → 31/31 lulus.

Batasan yang tetap berlaku:

- Belum ada commit dan belum ada deploy.
- Migrasi bernomor 000011–000020 belum diterapkan owner; di dev, AutoMigrate
  adalah mekanisme efektif. Migrasi SQL tetap sumber kebenaran constraint
  (FK dimatikan saat AutoMigrate: `DisableForeignKeyConstraintWhenMigrating`).
- Penukaran code/id_token ke Google belum bisa dibuktikan tanpa kredensial asli;
  begitu `GOOGLE_CLIENT_ID`/secret/`google-services.json` diisi, tripwire e2e
  akan menyala dan alur penuh bisa diuji.
- `StateStore` masih in-process (TTL 5 menit, sekali pakai); alur web butuh
  sticky session bila backend dijalankan lebih dari satu replika.
- FCM masih berupa seam `NoopPushSender`; tabel token sudah siap dibaca
  implementasi push berikutnya.
