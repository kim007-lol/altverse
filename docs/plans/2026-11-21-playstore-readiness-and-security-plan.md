# AltVerse Google Play Store Readiness & Security Hardening Implementation Plan

## Status eksekusi 21 November 2026

**Stage 21 November 2026:** LIVE API/Web/Admin `2026.11.21.5` dari `377a118` (17.43.40 WIB), API 60/60 dan smoke 15/15 lulus. APK/AAB lama `1.0.2+3` juga dari `377a118`. Baseline patch auth mobile `c9b2226` serta source lintas stack `working-tree 2026-11-21T20:31:00+07:00` (basis `c9b2226`) masih lokal; migrasi `000033` (moderasi) dan `000034` (i18n paralel) belum diterapkan. **Build APK/AAB, build image dan deploy ditahan atas instruksi owner sampai ada izin baru.** [Matriks QC terkini](../QC_ALTVERSE_2026-11-21.md)

Tabel fase di bawah adalah riwayat eksekusi hardening awal, bukan izin rilis ulang atau pernyataan bahwa patch lokal terbaru sudah berada di produksi.

Implementasi Go/Web/Flutter berada di commit `b57f30a`, `a4f626f`, `8a996d5`, dan `49531cb`. Review media dilanjutkan di `51dbfe8` agar upload inspector dan aset Modern yang terdaftar tetap dapat dibaca sebelum render. [Stage, bukti tes, dan 111 skenario QC](../QC_ALTVERSE_2026-11-21.md#hardening-keamanan-akun-dan-android)

| Fase | Status implementasi |
| --- | --- |
| Backend, Task 1-5 | Implementasi dan tes lokal selesai. Migrasi hanya `.up.sql`. Pending report baru diserialisasi dengan row lock dan indeks partial nonunik agar histori lama tetap utuh. Media guard membedakan referensi halaman dan upload publik terdaftar. |
| Web/Admin, Task 6-7 | Legal/deletion, persetujuan signup, auth guard, robots, App Links, cache dan bridge media selesai. 331 tes Web, build Web/Admin, dan browser fixture lulus. |
| Flutter/Android, Task 8-11 | Secure storage, WS ticket, hapus akun, report, persetujuan, age gate, transport/build, shortcut Bantuan/Laporan Author selesai. Full 574 tes lulus sebelum shortcut terakhir; regresi navigasi tambahan dan analyzer final lulus. APK/AAB ditandatangani tersedia. |
| Operasi, Task 12 | Tool inventaris QC read-only dan runbook disiapkan. Tidak ada penghapusan massal. MX/Email Routing dan Access belum diubah karena konektor serta tujuan email terverifikasi belum tersedia. |
| Rilis, Task 13 | Rilis server `2026.11.21.2` dari `51dbfe8` selesai pada 21 November 2026 pukul 14.58.32 WIB; 25 pemeriksaan live lulus. Perbaikan QC-10 berikutnya memiliki bukti tersendiri pada dokumen QC tunggal. Login/push perangkat nyata dan enrollment Play App Signing masih memerlukan perangkat/Console. |

Rincian langkah di bawah menyimpan rancangan awal. Penggantian desain yang tercantum di tabel ini mengikuti implementasi dan perlindungan database. [Runbook penerapan serta batas distribusi](../PLAYSTORE_INFRA_CHECKLIST_2026-11-21.md)

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Menyelesaikan seluruh temuan keamanan P0/P1/P2 yang disetujui user agar AltVerse (`backend_golang/`, `frontend/`, `web_app/`, `web_admin/`, `deploy/`) siap dirilis secara aman ke Google Play Console dan produksi publik.

**Architecture:** Perbaikan dieksekusi bertahap mulai dari kontrak database dan hardening backend Go (migrasi `000032`, pencabutan akses JWT & WS ticket, hapus akun + anonimisasi PII, validasi report & filter moderasi otomatis, penguncian endpoint publik & media), dilanjutkan rute legal Web (`/terms`, `/eula`, `/delete-account`, `assetlinks.json`) dan auth guard Next.js, lalu pembaruan keamanan & UI Android Flutter (`flutter_secure_storage`, R8/ProGuard, HTTPS-only, coverage ReportDialog, ToS/EULA & age gate, sinkronisasi `.env`), ditutup verifikasi test suite lintas platform, deploy produksi, cleanup data QC, dan build `app-release.aab`.

**Tech Stack:** Go 1.24+ (`Gin`, `GORM`, `PostgreSQL`, `Redis`, `coder/websocket`), Next.js 16 + TypeScript (`web_app/`, `web_admin/`), Flutter + Kotlin Android (`com.altverse.app`, `firebase_messaging: ^17.0.1`, `google_sign_in: ^7.2.0`), Cloudflare R2 & DNS.

---

## Ringkasan Batas Ruang Lingkup (Disepakati 21 November 2026)

| Poin Audit | Keputusan User | Status di Plan |
| --- | --- | --- |
| 1. Pembayaran Koin & Author Pro (QRIS vs Play Billing) | *"biarin aja, aku mau gini aja"* | **OUT OF SCOPE (Dipertahankan QRIS seperti sekarang)** |
| 2. Account Deletion (API, Flutter, Web `/delete-account`, Manifest `mailto:`, MX DNS) | *"lakukan aja"* | **IN SCOPE** (Task 3, 6, 8, 10, 12) |
| 3. Bug Report Schema (`reportable_id`/`target_id`), Report di Komentar/Profil/`ModernPhonePlayer`, Anti-duplikat & Filter Moderasi UGC/AI | *"fix juga bug ini, udh ada fitur report dan ban dr web admin ku"* | **IN SCOPE** (Task 1, 4, 11) |
| 4. ToS/EULA (`/terms`, `/eula`), Checkbox Register 13+, Age Gate `17+`/`18+` | *"oke fix ini"* | **IN SCOPE** (Task 1, 4, 6, 11) |
| 5. AI Story Partner Report Button & AI Disclosure Badge | *"gausa"* | **OUT OF SCOPE** |
| 6. Sinkronisasi Kebijakan Privasi (`web_app/app/privacy/page.tsx`) | *"biarin aja"* | **OUT OF SCOPE** |
| 7. Sinkronisasi `.env` OAuth, `r2PublicUrl`, Build `.aab`, Runbook Play App Signing SHA-1 | *"fix ini"* | **IN SCOPE** (Task 8, 13) |
| 8. P1 Android Build & Runtime Security (`usesCleartextTraffic`, R8, Secure Storage, WS Ticket, Storage Android <10, Outbound `https`) | *"fix ini"* | **IN SCOPE** (Task 2, 8, 9, 11) |
| 9. P1 Backend Security & Auth Hardening (Revokasi JWT/Ban/WS, TTL JWT, Stats endpoints, `GetTopSupporters`, Profile/Follow Privacy, Passcode DoS, Media Proxy, `BucketAuth`, `StateStore`, `ILIKE`, CORS/Redis) | *"fix ini"* | **IN SCOPE** (Task 1, 2, 4, 5) |
| 10. P2 Polish, Web Guards & Ops (Versi `1.0.1+2`, Adaptive Icon, App Links, Push switch bug, Hapus duplikat WebView, Web & Admin guards/`robots.ts`/`sitemap.ts`, Cleanup QC DB) | *"fix ini"* | **IN SCOPE** (Task 6, 7, 8, 10, 12, 13) |

### Hal Penting yang Dikonfirmasi dari Sumber Kode & Memengaruhi Desain
1. **FCM Token `fid:` (`firebase_messaging: ^17.0.1`)**: Di package `firebase_messaging 17.0.1` (`messaging.dart:126-182`), `getToken()` dan `onTokenRefresh` berstatus `@Deprecated`, digantikan oleh `register()` + `onRegistered` yang menghasilkan Firebase Installation ID (`fid:<id>`), dan backend `backend_golang/services/fcm_push_sender.go:282-286` sengaja mendukung prefix `fid:`. Oleh karena itu arsitektur `fid:` **dipertahankan**, namun **wajib lolos uji terima push di perangkat fisik** pada Task 13.
2. **WebSocket Tidak Dipakai di Web**: Pencarian di `web_app/app`, `web_app/components`, dan `web_app/lib` memastikan `web_app` tidak membuka `/ws`. Hanya Flutter yang memakai `/ws`, sehingga migrasi ke one-time ticket `/api/v1/ws/ticket` aman dilakukan bersamaan antara Go dan Flutter.
3. **Catatan Pertanyaan Terbuka Sebelum Eksekusi**:
   - **Pembayaran QRIS vs Opsi B**: Plan ini memperlakukan pembayaran sebagai *Out of Scope* (tetap QRIS manual). Bila maksud Anda ternyata mengaktifkan **Opsi B (Google Play Billing)**, modul `in_app_purchase` + verifier Play Developer API harus ditambahkan sebagai fase terpisah.
   - **Blokir Pengguna (`User Blocking`)**: Google Play UGC Policy lazim meminta fitur **Block User** selain **Report** & **EULA**. Saat ini belum dimasukkan ke checklist utama karena tidak dipilih dalam kutipan; bisa ditambahkan cepat (`soc_blocks` + filter query komentar/feed) bila disetujui.

---

## Fase 1: Database & Keamanan Backend Go (`backend_golang/`)

### Task 1: Migrasi Skema Keamanan Auth, Persetujuan ToS/Usia & Anti-Duplikat Report

**Files:**
- Create: `backend_golang/migrations/000032_playstore_safety_and_auth_hardening.up.sql`
- Modify: `backend_golang/models/user.go:18-49`
- Test: `backend_golang/migrations/migrations_test.go` (atau test file migrasi baru jika belum ada)

**Step 1: Tulis migrasi additive PostgreSQL `000032`**
- Pada `.up.sql`:
  - `ALTER TABLE usr_users ADD COLUMN IF NOT EXISTS token_valid_after TIMESTAMPTZ NULL;`
  - `ALTER TABLE usr_users ADD COLUMN IF NOT EXISTS tos_accepted_at TIMESTAMPTZ NULL;`
  - `ALTER TABLE usr_users ADD COLUMN IF NOT EXISTS age_confirmed BOOLEAN NOT NULL DEFAULT FALSE;`
  - Buat indeks partial untuk lookup pending dan serialisasikan submit laporan dengan row lock pelapor pada transaksi aplikasi:
    ```sql
    CREATE INDEX IF NOT EXISTS idx_soc_reports_pending_reporter_target
    ON soc_reports (reporter_id, target_type, target_id)
    WHERE status = 'pending';
    ```
- Kolom/index tambahan tidak dihapus saat rollback aplikasi. Histori laporan duplikat lama tetap disimpan.

**Step 2: Sinkronkan struct `models.User`**
- Tambahkan field `TokenValidAfter *time.Time`, `TosAcceptedAt *time.Time`, dan `AgeConfirmed bool` pada `backend_golang/models/user.go` (tandai `json:"-"` untuk `TokenValidAfter` agar metadata internal tidak keluar di payload JSON publik).

**Step 3: Verifikasi test migrasi & model Go**
- Run: `cd backend_golang && go test ./models/... ./migrations/...`
- Expected: PASS tanpa error AutoMigrate atau SQL syntax.

**Step 4: Commit**
- `git add backend_golang/migrations/000032_* backend_golang/models/user.go`
- `git commit -m "feat(db): add user token revocation timestamp, tos flags, and pending report uniqueness"`

---

### Task 2: Pencabutan Access JWT Seketika (Ban/LogoutAll/Delete) & WebSocket One-Time Ticket

**Files:**
- Modify: `backend_golang/middleware/auth.go:1-98`
- Modify: `backend_golang/controllers/shared/auth_controller.go:197-240`
- Modify: `backend_golang/controllers/admin/user_controller.go:90-152`
- Modify: `backend_golang/controllers/admin/report_controller.go:155-195`
- Modify: `backend_golang/ws/hub.go:68-115`
- Modify: `backend_golang/routes/api.go:67-105` & `cmd/main.go`
- Modify: `deploy/.env.example:11-15`
- Test: `backend_golang/middleware/auth_revocation_test.go`, `backend_golang/ws/hub_ticket_test.go`

**Step 1: Tulis unit test yang gagal terlebih dahulu**
- Uji skenario:
  1. Access token yang terbit *sebelum* `user:revoked_after:<userID>` (atau saat user punya `deleted_at IS NOT NULL`) ditolak `401` oleh `middleware.Auth()` dan diabaikan oleh `middleware.OptionalAuth()`.
  2. Handshake `/ws` menolak token JWT langsung atau menerima `?ticket=<valid_ticket>` sekali pakai (penggunaan kedua kali ditolak `401`) serta menolak user dengan `deleted_at IS NOT NULL` / `revoked_after`.

**Step 2: Implementasikan revokasi terpusat & WS ticket**
- Di `middleware/auth.go`:
  - Tambah `SetUserStatusChecker(fn func(ctx context.Context, userID uint) (deleted bool, revokedAfter time.Time, err error))` (opsional agar unit test lama tanpa DB tidak patah, di-wire di `cmd/main.go` dari PostgreSQL `usr_users` + cache singkat Redis).
  - Tambah helper `RevokeAllUserAccess(ctx context.Context, rdb *redis.Client, userID uint64, ttl time.Duration)` yang menulis `user:revoked_after:<id>` (UnixNano) ke Redis.
  - Di `Auth()` & `OptionalAuth()`: validasi `isTokenBlacklisted(jti)`, validasi `claims.IssuedAt` terhadap `user:revoked_after:<userID>`, dan cek `deleted_at IS NULL` / `token_valid_after`.
- Panggil `RevokeAllUserAccess` + update `usr_users.token_valid_after = NOW()` pada:
  - `AuthController.LogoutAll` (`auth_controller.go:231`)
  - `UserController.UpdateUserStatus` saat status `banned`/suspend (`admin/user_controller.go`)
  - `ReportController.ResolveReport` saat `action == "ban_user"` atau target `"user"` (`admin/report_controller.go:170-183`)
- Tambah endpoint `POST /api/v1/ws/ticket` di grup `authed` (`routes/api.go`), menghasilkan 32-byte random hex/base64url ticket disimpan di Redis `ws:ticket:<ticket>` (`user_id`, TTL `30s`).
- Perbarui `Hub.GinHandler()` (`ws/hub.go:70-90`) agar membaca `?ticket=` lalu mengeksekusi atomik `GetDel` dari Redis (dan memeriksa blacklist/revocation). Putus juga koneksi aktif di `h.clients[userID]` bila user di-ban/hapus!
- Update `deploy/.env.example`: ubah contoh rekomendasi `JWT_ACCESS_EXP_MINUTES=60` (pastikan dokumen deploy mencerminkan batas access token yang aman karena refresh token sudah berjalan).

**Step 3: Jalankan test & commit**
- Run: `cd backend_golang && go test ./middleware/... ./ws/... ./controllers/...`
- Expected: PASS.
- `git commit -m "fix(auth): enforce immediate JWT/WS revocation on ban/logout-all and use single-use WS tickets"`

---

### Task 3: Endpoint Penghapusan Akun Mandiri (`DELETE /api/v1/auth/account`) + Anonimisasi PII

**Files:**
- Modify: `backend_golang/routes/api.go:67-80`
- Modify: `backend_golang/controllers/shared/auth_controller.go`
- Modify: `backend_golang/services/auth_service.go`
- Modify: `backend_golang/repositories/user_repository.go:27, 100-125`
- Test: `backend_golang/controllers/shared/account_delete_test.go`

**Step 1: Tulis test penghapusan akun**
- Skenario:
  1. Akun email+password wajib mengirim `password` yang valid; konfirmasi salah mendapat `400` tanpa mengubah akun.
  2. Akun Google-only wajib memakai autentikasi Google baru maksimal 10 menit pada akun yang sama dan mengirim `confirmation: "HAPUS"`. Bukti reautentikasi berasal dari server, bukan field body.
  3. Setelah `DELETE /api/v1/auth/account` sukses (`200`), row `usr_users` ter-anonimisasi (`name`, `email` unik sintetis `deleted+<id>@deleted.altverse.local`, `username = NULL`, `password = ''`, `pen_name/bio/social_links/avatar_url/banner_url = NULL`, `deleted_at != NULL`, `token_valid_after = NOW()`), baris `usr_refresh_tokens`, `usr_device_tokens`, dan `usr_social_accounts` ikut terhapus, dan access token lama langsung ditolak `401`.

**Step 2: Implementasi transaksi penghapusan + best-effort cleanup R2**
- Tambah route `auth.DELETE("/account", middleware.Auth(), strict, ctrl.Auth.DeleteAccount)` di `routes/api.go`.
- Di lifecycle service, jalankan transaksi PostgreSQL, cabut sesi serta credential, batalkan job AI dan lepaskan payload/attachment privat ke mekanisme GC. Avatar/banner legacy belum dihapus otomatis karena kepemilikan dan shared reference tidak dapat dibuktikan dari pointer lama; jangan menghapus objek secara spekulatif.

**Step 3: Jalankan test & commit**
- Run: `cd backend_golang && go test ./controllers/shared/... ./services/... ./repositories/...`
- Expected: PASS.
- `git commit -m "feat(auth): implement self-service account deletion with PII anonymization and token purge"`

---

### Task 4: Validasi Report (`CreateReport`), Anti-Duplikat & Filter Moderasi Otomatis UGC/AI

**Files:**
- Create: `backend_golang/pkg/moderation/text_filter.go`
- Create: `backend_golang/pkg/moderation/text_filter_test.go`
- Modify: `backend_golang/controllers/reader/social_controller.go:854-908`
- Modify: `backend_golang/services/social_service.go:378-406`
- Modify: `backend_golang/services/series_service.go` (judul & sinopsis `CreateSeries` / `UpdateSeries`)
- Modify: `backend_golang/controllers/shared/profile_controller.go` (`bio`)
- Modify: `backend_golang/services/ai_jobs.go:392-460` (guard output provider `openai_compatible`)
- Modify: `backend_golang/dto/auth_dto.go` & `services/auth_service.go` (`Register` opsional catat `tos_accepted_at` / `age_confirmed`)
- Test: `backend_golang/controllers/reader/social_report_test.go`

**Step 1: Tulis test filter moderasi & validasi `CreateReport`**
- Test `pkg/moderation`: menolak konten mengandung kata terlarang keras (CSAM/eksploitasi anak, ancaman pembunuhan/bunuh diri eksplisit, judi online phishing, hate speech berat yang dinormalisasi l33t/spasi) dengan error jelas berbahasa Indonesia, tetapi tetap meloloskan kata fiksi wajar (menghindari false-positive *Scunthorpe problem* memakai word boundary yang cermat).
- Test `CreateReport`:
  1. Target ID tidak ditemukan di DB -> `404 Not Found`.
  2. Pelapor mengirim laporan `pending` yang sama dua kali untuk `(target_type, target_id)` -> `409 Conflict` dengan pesan `"Laporan kamu sedang ditinjau."`.
  3. Pelapor mencoba melaporkan dirinya sendiri (`target_type == "user"` & `target_id == me`) -> `400`/`422`.

**Step 2: Implementasi moderasi & integrasi**
- Buat `backend_golang/pkg/moderation/text_filter.go` (`CheckUGC(text string) error`, `ContainsSevereViolation(text string) (string, bool)`).
- Pasang `moderation.CheckUGC` pada `CreateComment`, judul/sinopsis seri, bio profil, dan sebelum menyimpan `ReplyText` / `Summary` / `CanvasJSON` pada `ai_jobs.go` ketika provider aktif bertipe `"openai_compatible"` (jika melanggar, fail job dengan `code = "provider_refused"` + pesan aman).
- Perbarui `CreateReport` di `social_controller.go` untuk memvalidasi eksistensi target (`cnt_series`, `cnt_episodes`, `soc_comments`, `usr_users` dengan `deleted_at IS NULL`) dan menangkap pelanggaran unique constraint `uq_soc_reports_pending_reporter_target` menjadi HTTP `409 Conflict`.
- Pada `Register` DTO & service, terima flag `tos_accepted` dan `age_confirmed` (simpan timestamp jika `true`; tetap pertahankan graceful handling bila klien mobile versi sebelumnya belum mengirim agar upgrade rollout tidak terputus).

**Step 3: Jalankan test & commit**
- Run: `cd backend_golang && go test ./pkg/moderation/... ./controllers/reader/... ./services/...`
- Expected: PASS.
- `git commit -m "fix(safety): validate report targets/duplicates and add automated UGC/custom-AI moderation"`

---

### Task 5: Hardening Endpoint Publik Go, Kebocoran Data, Passcode DoS, Rate Limits & Media Guard

**Files:**
- Modify: `backend_golang/cmd/main.go:330-405`
- Modify: `backend_golang/routes/api.go:87-105, 452-475`
- Modify: `backend_golang/controllers/gamification/gamification_controller.go:270-292`
- Modify: `backend_golang/controllers/reader/discover_controller.go:625-650, 1145-1165, 1214-1447`
- Modify: `backend_golang/controllers/reader/social_controller.go:167-205`
- Modify: `backend_golang/controllers/reader/reading_controller.go:555-580`
- Modify: `backend_golang/services/episode_service.go:265-327`
- Modify: `backend_golang/controllers/shared/image_proxy_controller.go:114-170`
- Modify: `backend_golang/pkg/googleauth/oauth.go:315-345`
- Modify: `backend_golang/config/config.go:286-341`
- Modify: `backend_golang/middleware/rate_limiter.go:195-225`
- Test: `backend_golang/controllers/security_hardening_test.go`, `backend_golang/config/config_test.go`, `backend_golang/pkg/googleauth/oauth_state_test.go`

**Step 1: Tulis test untuk setiap kerentanan yang diaudit**
1. `GetTopSupporters` ketika tabel `gam_season_supporters` kosong TIDAK boleh membaca `usr_users.coins`; harus mengembalikan array kosong `[]`.
2. `GetPublicReaderProfile` unauthenticated non-self tidak mengembalikan field sensitif (`author_pro_until`, `unlocked_count`, `bookmarks_count`, `following_authors`) dan menormalkan URL `r2.dev` ke `img.altverse.web.id`.
3. `GetFollowing` menolak user selain pemilik (`403 Forbidden`); `GetFollowers` hanya mengembalikan field publik dasar tanpa informasi privat.
4. `VerifySeriesPasscode` salah PIN berulang oleh Penyerang A (`IP/User A`) mengembalikan `429` hanya untuk A, **tidak** mengunci Pembaca B.
5. `attachAuPayload` tidak menyertakan `au_script` untuk episode legacy ketika `phone_config` mengaktifkan passcode.
6. `StateStore.Issue` ketika mencapai `4096` entri hanya menggusur entri tertua (FIFO/ring-buffer), **tidak** menghapus state login OAuth lain yang masih valid.
7. `Search` & `GetSearchSuggestions` meng-escape karakter `%`, `_`, `\` pada pola `ILIKE`.
8. `productionAllowedOriginsError`: di `AppEnv == "production"`, `ALLOWED_ORIGINS == "*"` atau kosong harus gagal validasi saat startup (`log.Fatalf` fail-closed).

**Step 2: Terapkan seluruh perbaikan Go di file target**
- Pindahkan `/health/ready`, `/ws/stats`, dan `/image-cache/stats` ke balik `adminGroup` (`/api/v1/admin/ops/...`) atau lindungi dengan secret header/Auth Admin; biarkan `GET /health` ringan (`{"status":"ok"}`) untuk Cloudflare/Docker probe.
- Tambahkan `middleware.Limit(middleware.BucketAuth)` ke `GET /api/v1/auth/google/url` dan `GET /api/v1/auth/reset-password/validate`.
- Pada `ImageProxyController.Serve`: untuk objek berprefix `episodes/<id>/...` atau `classic/...`, cek apakah milik episode berbayar/draft (atau gunakan parameter tanda tangan HMAC `?sig=...&exp=...` yang dikeluarkan controller pembaca/studio + `Cache-Control: private, no-store` untuk konten berbayar), sambil menjaga cover/avatar/musik bebas cache publik. *Catatan opsional di deployment: pastikan bucket R2 atau Cloudflare Worker menonaktifkan akses langsung tanpa proxy jika ingin mencegah tebakan UUID untuk konten berbayar.*
- Pada `rate_limiter.go:207-212`: tambahkan fallback in-memory per-IP limiter ringan (misal `golang.org/x/time/rate` atau map ber-TTL terbatas) ketika Redis gagal agar endpoint auth/financial/write tidak menjadi unlimited saat Redis restart.

**Step 3: Jalankan test suite backend Go**
- Run: `cd backend_golang && go test ./...`
- Expected: Seluruh suite (`1.236+` tests + test baru) PASS.

**Step 4: Commit**
- `git commit -m "fix(security): harden public endpoints, JWT/media access, passcode lockouts, OAuth state, and CORS"`

---

## Fase 2: Kepatuhan Web Next.js, Legal Routes & Guards (`web_app/` & `web_admin/`)

### Task 6: Halaman Legal (`/terms`, `/eula`), `/delete-account`, `.well-known/assetlinks.json`, `robots.ts` & `sitemap.ts`

**Files:**
- Create: `web_app/app/terms/page.tsx`
- Create: `web_app/app/eula/page.tsx`
- Create: `web_app/app/delete-account/page.tsx`
- Create: `web_app/public/.well-known/assetlinks.json`
- Create: `web_app/app/robots.ts`
- Modify: `web_app/app/sitemap.ts:10-54`
- Modify: `web_app/app/settings/page.tsx:267-292`
- Modify: `web_app/app/login/page.tsx:365-372`
- Modify: `web_app/app/register/page.tsx:100-140, 424-475`
- Create: `web_admin/app/robots.ts`
- Test: `web_app/lib/legal-and-routes.test.ts`

**Step 1: Buat konten legal & halaman penghapusan akun**
- `web_app/app/terms/page.tsx` & `web_app/app/eula/page.tsx`: halaman statis bertema AltVerse berisi Syarat & Ketentuan Layanan serta Perjanjian Pengguna UGC (zero-tolerance konten ilegal/CSAM/SARA/penipuan, hak moderasi & pemblokiran/penghapusan akun oleh admin, batasan usia 13+, dan hak cipta).
- `web_app/app/delete-account/page.tsx`:
  - Dapat diakses **publik tanpa login** (sebagai URL resmi formulir Data Safety Google Play Console) yang menjelaskan data apa yang langsung dihapus/dianonimisasi vs catatan transaksi keuangan wajib audit.
  - Jika user sedang login, tampilkan formulir konfirmasi (password atau ketik `"HAPUS"`) -> memanggil `DELETE /api/proxy/auth/account` -> lalu `POST /api/auth/logout` -> redirect ke `/`.
- Tambahkan kartu/tombol **"Hapus Akun & Data"** di `web_app/app/settings/page.tsx` yang mengarah ke `/delete-account` atau modal konfirmasi langsung, plus tautan ke `/terms` dan `/eula` di footer Settings, `/login`, dan `/register`.
- Di `web_app/app/register/page.tsx`: tambahkan checkbox wajib sebelum form submit / tombol Google Sign-Up (`"Saya berusia minimal 13 tahun serta menyetujui Syarat & Ketentuan dan EULA AltVerse"`).

**Step 2: Siapkan `.well-known/assetlinks.json`, `robots.ts` & `sitemap.ts`**
- `web_app/public/.well-known/assetlinks.json`: format standar Android App Links untuk `"package_name": "com.altverse.app"` dengan daftar `sha256_cert_fingerprints` upload keystore (dan tempat menambahkan SHA-256 Play App Signing sesudah upload Play Console). Pastikan `next.config.ts` / `middleware.ts` melayani `application/json` dengan HTTP 200.
- `web_app/app/robots.ts`: allow publik (`/`), disallow `/api/`, `/author/`, `/wallet`, `/profile`, `/settings`, sertakan `sitemap: "https://altverse.web.id/sitemap.xml"`.
- `web_app/app/sitemap.ts`: tambahkan `/terms`, `/eula`, `/delete-account`.
- `web_admin/app/robots.ts`: kembalikan `disallow: "/"` untuk mencegah mesin pencari mengindeks panel admin.

**Step 3: Verifikasi build & test `web_app` + `web_admin`**
- Run: `cd web_app && node --test lib/*.test.* components/**/*.test.* && npm run build`
- Run: `cd web_admin && npm run lint && npm run build`
- Expected: Build sukses tanpa TypeScript/ESLint errors.

**Step 4: Commit**
- `git commit -m "feat(web): add /terms, /eula, /delete-account, App Links assetlinks, robots, and register ToS/age gate"`

---

### Task 7: Auth Guards Halaman Protected Web App & Proxy `DELETE` Cleanup Session

**Files:**
- Modify: `web_app/app/wallet/page.tsx:55-120`
- Modify: `web_app/app/author/pro/page.tsx:90-125`
- Modify: `web_app/app/author/dashboard/page.tsx:100-130`
- Modify: `web_app/app/author/series/page.tsx:140-165`
- Modify: `web_app/app/author/builder/page.tsx:40-65`
- Modify: `web_app/app/author/withdrawals/page.tsx:65-85`
- Modify: `web_app/app/author/analytics/page.tsx:80-105`
- Modify: `web_app/app/login/page.tsx` & `web_app/app/register/page.tsx`
- Modify: `web_app/app/api/proxy/[...path]/route.ts` (pastikan method `DELETE` mem-forward body JSON jika ada untuk `/auth/account`!)
- Test: `web_app/lib/auth-guards.test.ts`

**Step 1: Hentikan panggilan API authenticated untuk guest & perketat BFF**
- Buat helper hook/guard ringan (misal `useRequireAuthRedirect`) di `web_app/lib/` sehingga halaman `/wallet`, `/author/pro`, `/author/dashboard`, `/author/series`, `/author/builder`, `/author/withdrawals`, dan `/author/analytics` menunggu `hydrated`: bila `!user`, langsung arahkan ke `/login?next=<currentPath>` alih-alih melempar request API yang berujung 401/toast kosong.
- Pada `/login` dan `/register`, jika `hydrated && user`, otomatis `router.replace(nextPath ?? (user.role === 'author' ? '/author/dashboard' : '/'))`.
- Verifikasi `web_app/app/api/proxy/[...path]/route.ts` meneruskan body pada request `DELETE` (dibutuhkan oleh `DELETE /auth/account` dengan payload password konfirmasi).

**Step 2: Jalankan test & build `web_app`**
- Run: `cd web_app && node --test lib/*.test.* components/**/*.test.* && npm run build`
- Expected: PASS & build sukses.

**Step 3: Commit**
- `git commit -m "fix(web): enforce client auth guards on protected routes and forward DELETE bodies in BFF proxy"`

---

## Fase 3: Hardening Android, Keamanan Runtime & Kepatuhan Flutter (`frontend/`)

### Task 8: Konfigurasi `.env` Produksi, Manifest Security, R8/ProGuard, Adaptive Icon, Versi & Storage Permission

**Files:**
- Modify: `frontend/.env:1-8` (tidak ter-commit ke git - dokumentasikan juga di runbook/template)
- Modify: `frontend/.env.example:1-37`
- Modify: `frontend/lib/core/constants/api_constants.dart:33-42`
- Modify: `frontend/android/app/src/main/AndroidManifest.xml:1-56`
- Modify: `frontend/android/app/build.gradle.kts:36-65`
- Create: `frontend/android/app/proguard-rules.pro`
- Create: `frontend/android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml` (+ XML/drawable adaptive background & foreground dari aset branding `res/` / `web_app/public/brand`)
- Modify: `frontend/android/app/src/main/kotlin/com/altverse/app/MainActivity.kt:49-76`
- Modify: `frontend/pubspec.yaml:19, 30-66` (samakan versi ke `1.0.1+2`, siapkan `flutter_secure_storage` & `package_info_plus` untuk Task 9-10)
- Delete: `frontend/lib/features/gamification/screens/payment_webview_screen.dart`, `frontend/lib/features/reader/screens/payment_webview_screen.dart`
- Test (Create): `frontend/test/android_config_constants_test.dart`

**Step 1: Perbarui konfigurasi OAuth & Android Manifest**
- Update `frontend/.env` lokal:
  - `GOOGLE_CLIENT_ID=460413930167-rgiephtllb3q7cnodeotu53eor4jan26.apps.googleusercontent.com`
  - `GOOGLE_AUTH_FORCE_BUTTON=false`
- Di `api_constants.dart`: tambahkan dukungan `const String.fromEnvironment('R2_PUBLIC_URL')` sebelum membaca `dotenv.env['R2_PUBLIC_URL']` sehingga build `--dart-define` selalu menang.
- Di `AndroidManifest.xml`:
  - Ubah `android:usesCleartextTraffic="true"` -> `android:usesCleartextTraffic="false"`.
  - Tambahkan `<intent>` untuk `<data android:scheme="mailto"/>` di dalam `<queries>`.
  - Tambahkan `<intent-filter android:autoVerify="true">` untuk `https://altverse.web.id` pada `MainActivity` (action `VIEW`, category `DEFAULT` & `BROWSABLE`, `pathPrefix="/series"` dan `path="/"`).
  - Pastikan izin `<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28"/>` tetap terpasang dan tangani pemeriksaan/permintaan izin runtime pada Android API 24-28 di `MainActivity.kt` (atau melalui permission check sebelum menulis file di `< Android Q`).

**Step 2: Aktifkan R8, ProGuard, Versi Konsisten & Hapus Duplikat Mati**
- Di `build.gradle.kts` (`buildTypes.getByName("release")`): aktifkan `isMinifyEnabled = true`, `isShrinkResources = true`, serta `proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")`.
- Tulis `proguard-rules.pro` dengan aturan keep minimal untuk Flutter embedding, Google Sign-In (`com.google.android.gms.**`), Firebase Messaging, WebView, dan Gson/OkHttp.
- Sinkronkan `pubspec.yaml` `version: 1.0.1+2` dengan `android/local.properties`, dan buat `mipmap-anydpi-v26/ic_launcher.xml`.
- Pastikan tidak ada referensi tersisa ke kedua file duplikat `payment_webview_screen.dart` lalu hapus keduanya.

**Step 3: Verifikasi static & unit test konfigurasi**
- Run: `cd frontend && flutter pub get && flutter analyze && flutter test test/android_config_constants_test.dart`
- Expected: No analyzer issues, PASS.

**Step 4: Commit**
- `git commit -m "build(android): disable cleartext traffic, enable R8 shrinking, add adaptive icons, App Links, and sync release version"`

---

### Task 9: Secure Token Storage (`flutter_secure_storage`) & WebSocket Ticket Transport

**Files:**
- Modify: `frontend/pubspec.yaml`
- Modify: `frontend/lib/core/services/api_service.dart:50-120, 625-645`
- Modify: `frontend/lib/core/services/auth_provider.dart:50-65, 580-615, 810-855`
- Modify: `frontend/lib/core/services/websocket_service.dart:1-100`
- Modify: `frontend/lib/features/shared/providers/notification_provider.dart:100-150`
- Test: `frontend/test/secure_token_and_ws_test.dart`

**Step 1: Tulis unit test untuk penyimpanan token & WS ticket**
- Uji skenario:
  1. Simpan/baca/hapus token lewat `FlutterSecureStorage` abstraction, plus migrasi satu kali dari `SharedPreferences` lama jika ada lalu menghapus key plaintext dari `SharedPreferences`.
  2. `NotificationProvider` dan `WebSocketService` meminta ticket ke `POST ws/ticket` lalu menyambung ke `wss://.../ws?ticket=<ticket>` tanpa pernah menempatkan access JWT di URL dan tanpa logging token ke `debugPrint`.

**Step 2: Implementasi di service Flutter**
- Tambahkan `flutter_secure_storage: ^9.2.4` (atau versi minor kompatibel Flutter SDK aktif) di `pubspec.yaml`.
- Ubah penyimpanan `auth_token` dan `refresh_token` (plus `auth_user` jika memuat data sensitif) pada `api_service.dart` & `auth_provider.dart` agar memakai secure storage Android Keystore, dengan migrasi otomatis untuk user yang sudah login dari versi sebelumnya.
- Perbaiki `websocket_service.dart` agar menghitung URL WS dari `ApiConstants.baseUrl` (strip `/api/v1`, seperti `notification_provider.dart`), memanggil `POST ws/ticket`, dan menghapus seluruh `debugPrint` yang mengandung URL/token/ticket. Hubungkan atau rapikan no-op `connectRealtime()` di `auth_provider.dart:57`.
- **FCM (`firebase_push_service.dart`)**: Pertahankan metode `register()`/`onRegistered` (`fid:`) karena itu API resmi `firebase_messaging: ^17.0.1` yang cocok dengan backend `fcm_push_sender.go:282`; bersihkan potensi crash/log dan uji di Task 13 pada HP Android nyata.

**Step 3: Jalankan test & analyzer**
- Run: `cd frontend && flutter analyze && flutter test test/secure_token_and_ws_test.dart test/api_session_regression_test.dart test/auth_account_race_test.dart`
- Expected: PASS.

**Step 4: Commit**
- `git commit -m "security(flutter): store tokens in FlutterSecureStorage and switch WebSocket auth to one-time tickets"`

---

### Task 10: Alur Penghapusan Akun In-App, Settings dari Author Mode & Fix Switch Notifikasi

**Files:**
- Modify: `frontend/lib/features/shared/screens/settings_screen.dart:18-165, 315-370`
- Modify: `frontend/lib/features/reader/screens/author_profile_screen.dart:686-752`
- Modify: `frontend/lib/core/constants/api_endpoints.dart` (tambah endpoint `deleteAccount = 'auth/account'` & `wsTicket = 'ws/ticket'`)
- Test: `frontend/test/account_deletion_and_settings_test.dart`

**Step 1: Tulis widget & provider tests**
- Uji skenario:
  1. `AuthorProfileScreen` memiliki tile **"Pengaturan, Privasi & Hapus Akun"** yang menavigasikan Author ke `SettingsScreen` tanpa perlu switch role ke Reader dulu.
  2. `SettingsScreen` menampilkan versi aplikasi aktual (lewat `package_info_plus` atau konstanta yang disinkronkan `1.0.1`), tidak membekukan toggle push notification ketika `_remotePrefs` gagal/kosong (menampilkan state retry/default), dan fitur **"Hapus Akun & Data"** mengeksekusi dialog konfirmasi -> `DELETE auth/account` -> logout & bersihkan storage lokal -> redirect ke `/login`.

**Step 2: Implementasi UI Flutter**
- Tambahkan tile navigasi ke `SettingsScreen` (dan `HelpCenterScreen` / `ReportsScreen`) pada `AuthorProfileScreen` bagian Settings (`lines 728-751`).
- Perbaiki `SettingsScreen`: ganti hardcode `_appVersion = '2.0.0'` menjadi baca `PackageInfo.fromPlatform()` (dengan fallback `1.0.1`); ubah logika `if (_remotePrefs.isEmpty)` agar tetap interaktif atau menawarkan tombol muat ulang; ubah modal `'Penghapusan Akun & Data'` dari sekadar `mailto:` dialog menjadi dialog konfirmasi hapus akun nyata memanggil `DELETE auth/account` (simpan opsi `mailto:privacy@altverse.web.id` sebagai dukungan tambahan).

**Step 3: Jalankan test**
- Run: `cd frontend && flutter analyze && flutter test test/account_deletion_and_settings_test.dart`
- Expected: PASS.

**Step 4: Commit**
- `git commit -m "feat(flutter): implement in-app account deletion, expose Settings from Author mode, and fix notification switches"`

---

### Task 11: Perbaikan ReportDialog & Coverage UGC, Outbound `https`-Only, ToS/EULA Checkbox & Age Gate

**Files:**
- Modify: `frontend/lib/features/shared/widgets/report_dialog.dart:49-143`
- Modify: `frontend/lib/features/shared/screens/reports_screen.dart:24-140`
- Modify: `frontend/lib/features/reader/widgets/comment_drawer.dart:340-415`
- Modify: `frontend/lib/features/reader/widgets/classic_panel_comments_sheet.dart:180-220`
- Modify: `frontend/lib/features/reader/screens/author_profile_screen.dart` (menu report user)
- Modify: `frontend/lib/features/reader/screens/reader_profile_screen.dart` (menu report user saat bukan `isSelf`)
- Modify: `frontend/lib/features/reader/widgets/modern_phone_player.dart` & `frontend/lib/features/reader/screens/reading_screen.dart:1140-1205`
- Modify: `frontend/lib/features/reader/screens/series_detail_screen.dart:830-865, 1250-1265` (+ age gate sebelum buka episode seri `17+`/`18+`)
- Modify: `frontend/lib/features/reader/widgets/modern_canonical_phone_player.dart:3535-3555`
- Modify: `frontend/lib/features/auth/screens/register_screen.dart` & `author_onboarding_screen.dart`
- Test: `frontend/test/ugc_report_age_gate_and_links_test.dart`

**Step 1: Tulis test untuk Report schema, coverage UI, HTTPS validation & Age Gate**
- Verifikasi `ReportDialog` mengirim `{'target_type': ..., 'target_id': ..., 'reason': ..., 'description': ...}`, seluruh teks berbahasa Indonesia, dan status HTTP `409` menampilkan pesan ramah tanpa error stack.
- Verifikasi komponen komentar, profil author/reader non-self, dan `ModernPhonePlayer` menampilkan tombol/menu Laporkan yang memicu `ReportDialog`.
- Verifikasi launcher tautan eksternal menolak skema `http://` dan `httpx://` (hanya izinkan `https://`).
- Verifikasi tombol daftar di `RegisterScreen` & `AuthorOnboardingScreen` tidak aktif sebelum checkbox ToS/EULA & usia 13+ dicentang, serta seri `17+`/`18+` menampilkan modal verifikasi usia sebelum membuka player baca.

**Step 2: Implementasi perubahan Flutter**
- Perbarui `report_dialog.dart` (bahasa Indonesia penuh, field `target_type`/`target_id`, handle `409 Conflict`).
- Tambahkan aksi report pada:
  - Item komentar di `comment_drawer.dart` & `classic_panel_comments_sheet.dart` (`targetType: 'comment'`, ID komentar, hanya untuk komentar orang lain).
  - AppBar/menu titik tiga pada `author_profile_screen.dart` & `reader_profile_screen.dart` saat `!isSelf` (`targetType: 'user'`).
  - Header/menu `ModernPhonePlayer` & `reading_screen.dart` agar pembaca AU Modern tetap bisa menekan **Laporkan Episode** langsung dari dalam player.
- Buat helper URL aman bersama `safeLaunchHttpsUrl(Uri/String)` untuk menggantikan jalur longgar di `series_detail_screen.dart:834-855`, `author_profile_screen.dart:840`, `reader_profile_screen.dart:203`, dan `modern_canonical_phone_player.dart:3540-3541`.
- Tambah checkbox persetujuan ToS (`/terms`), EULA (`/eula`), dan konfirmasi usia 13+ di `register_screen.dart` & `author_onboarding_screen.dart`.
- Tambah modal konfirmasi usia sebelum navigasi ke reader (atau saat membuka `reading_screen.dart`) untuk seri dengan `age_rating` `"17+"` atau `"18+"` (ingat pilihan selama sesi/SecureStorage atau per seri).

**Step 3: Jalankan test & analyzer**
- Run: `cd frontend && flutter analyze && flutter test test/ugc_report_age_gate_and_links_test.dart`
- Expected: PASS.

**Step 4: Commit**
- `git commit -m "feat(flutter): expand UGC report coverage, enforce HTTPS outbound links, and add ToS/EULA & age gates"`

---

## Fase 4: Infrastruktur, DNS Mail & Pembersihan Data QC Produksi

### Task 12: Setup DNS MX Email, Pengamanan Domain Admin & Skrip Bersih-Bersih Data QC Live

**Files:**
- Create: `docs/PLAYSTORE_INFRA_CHECKLIST_2026-11-21.md`
- Create: `backend_golang/cmd/qc_inventory/main.go` (hanya transaksi read-only, tanpa mode apply)

**Step 1: Siapkan MX DNS & Cloudflare Access (Aksi Panel Cloudflare)**
- Dokumentasikan langkah exact di `docs/PLAYSTORE_INFRA_CHECKLIST_2026-11-21.md`:
  1. Aktifkan **Cloudflare Email Routing** (atau provider mail pilihan) untuk domain `altverse.web.id` -> tambahkan DNS **MX records** + SPF/DKIM agar alamat `privacy@altverse.web.id` dan `support@altverse.web.id` bisa menerima email sungguhan (lalu verifikasi via `Resolve-DnsName altverse.web.id -Type MX`).
  2. Tambahkan aturan **Cloudflare Zero Trust / Access** (OTP email admin atau IP allowlist) pada `admin.altverse.web.id` agar panel login admin tidak terekspos bebas ke internet publik.

**Step 2: Inventaris data QC tanpa penghapusan**
- `cmd/qc_inventory` hanya menerima username persis dan melaporkan hitungan akun/seri/episode lewat transaksi read-only. Tidak ada mode apply atau cleanup berdasarkan pola nama. Riwayat finansial, seri owner dan data uji lama tetap dipertahankan sesuai DATABASE_GUARD.

**Step 3: Commit tool/doc cleanup**
- Catat tool inventaris dan runbook operasional pada commit dokumentasi/rilis yang diuji.

---

## Fase 5: Verifikasi Penuh, Deploy Produksi & Build Play Store `.aab`

### Task 13: Full Suite Tests, Deploy `server-kimm`, Audit Endpoint Publik, Build `.aab` & Play Console Sign-Off

**Step 1: Jalankan seluruh suite pengujian**
- Go: `cd backend_golang && go test ./...`
- Web App: `cd web_app && node --test lib/*.test.* components/**/*.test.* && npm run build`
- Web Admin: `cd web_admin && npm run lint && npm run build`
- Flutter: `cd frontend && flutter analyze && flutter test --concurrency=2`
- Expected: **0 failure**, **0 analyzer error**.

**Step 2: Deploy bersih ke `server-kimm`**
- Build Docker images (`altverse-api`, `altverse-web`, `altverse-admin`) dengan tag rilis baru, pastikan env produksi menyetel `ALLOWED_ORIGINS=https://altverse.web.id,https://admin.altverse.web.id` dan `JWT_ACCESS_EXP_MINUTES=60`.
- Jalankan migrasi DB `000032` secara aman sebelum menukar container aktif.
- Jalankan inventaris read-only bila dibutuhkan; tidak ada penghapusan massal atau perubahan revenue dari data QC.

**Step 3: Audit ulang endpoint publik produksi**
- Verifikasi:
  - `GET https://api.altverse.web.id/health/ready`, `/ws/stats`, `/image-cache/stats` -> bukan `200` publik (`401`/`403`/`404`).
  - `GET https://api.altverse.web.id/api/v1/leaderboard/top-supporters` -> bersih dari user QC & bebas leak saldo koin.
  - `GET https://altverse.web.id/terms`, `/eula`, `/delete-account`, `/.well-known/assetlinks.json`, `/robots.txt`, serta `https://admin.altverse.web.id/robots.txt` -> seluruhnya `200` dengan isi sesuai.
  - `Resolve-DnsName altverse.web.id -Type MX` -> mengembalikan record MX aktif.

**Step 4: Build `.aab` Rilis & Verifikasi Fisik Android + Play Console SHA-1**
- Jalankan `cd frontend && flutter build appbundle --release` dan `flutter build apk --release --split-per-abi` (atau universal APK) untuk uji QA.
- Verifikasi ukuran, timestamp terbaru, R8 shrinking aktif dan `targetSdkVersion`. Periksa signature APK v2 serta tanda tangan JAR pada AAB; AAB bukan berkas APK.
- Uji di HP Android nyata:
  1. Google Sign-In & Auth session tetap bertahan di `FlutterSecureStorage`.
  2. Real-time WebSocket via `/ws/ticket` masuk tanpa JWT di log.
  3. Terima notifikasi FCM nyata (`fid:...` -> `fcm_push_sender.go`).
  4. Download QRIS di Android 7-9 (atau emulator API 28) & Android 13+.
  5. Laporkan komentar/episode Modern/profil -> cek masuk di Web Admin & ban akun langsung memblokir sesi APK saat itu juga.
  6. Alur Hapus Akun in-app & di `/delete-account`.
- Setelah `.aab` diupload ke **Internal Testing Google Play Console**:
  - Salin **App Signing SHA-1** dari *Play Console > Play Store protection > Manage Play app signing* ke **Google Cloud OAuth Android Client** (`com.altverse.app`) dan **Firebase Console** (lalu update `google-services.json` jika diperlukan).
  - Salin **App Signing SHA-256** ke `web_app/public/.well-known/assetlinks.json` dan redeploy `web`.
