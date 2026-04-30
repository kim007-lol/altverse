# Laporan Final Full QC End-to-End & Bug Fixing Live Production Altverse (2026-11-22)

Dokumen ini mencatat hasil lengkap deployment produksi, pengujian Quality Control (QC) End-to-End lintas platform pada lingkungan produksi aktif (`https://altverse.web.id`, `https://api.altverse.web.id`, dan Release APK di Emulator Android MuMu `127.0.0.1:7555`), audit akar masalah (*root cause analysis*) seluruh temuan bug, penerapan perbaikan kode (*bug fixing*), serta verifikasi regresi pasca-perbaikan pada rilis produksi `2026.11.22.2`.

---

## 1. Ringkasan Eksekutif & Status Rilis Produksi

| Komponen | Tag Image / Artefak Aktif | Status | Catatan Verifikasi |
| :--- | :--- | :--- | :--- |
| **Backend API (`altverse-api`)** | `altverse-api:2026.11.22.2` | `Up (healthy)`, `restarts: 0` | Migrasi aditif `000033` dan `000034` aktif; `0` panic/FATAL log |
| **Next.js Web App (`altverse-web`)** | `altverse-web:2026.11.22.2` | `Up`, `restarts: 0` | Live di `https://altverse.web.id`, 380/380 tes lulus |
| **Next.js Web Admin (`altverse-admin`)** | `altverse-admin:2026.11.22.2` | `Up`, `restarts: 0` | Live di `https://admin.altverse.web.id`, 31/31 tes lulus |
| **Flutter Mobile Release APK** | `frontend/build/app/outputs/flutter-apk/app-release.apk` (73.1 MB) | Terpasang di MuMu (`127.0.0.1:7555`) | `flutter analyze` 0 isu, 22/22 tes core/guest/l10n/UI lulus |
| **Bilingual Compliance (`check-i18n-compliance.mjs --strict`)** | 28/28 pemeriksaan | `COMPLIANT (exit code 0)` | 1.069 kunci Web dan 283 member Flutter selaras 1:1, 0 em-dash |
| **Isolasi Server (`server-kimm`)** | `altverse-redis`, `altverse-tunnel`, + 16 container tetangga | `100% Untouched` | `db.before.dump` terverifikasi, tag rollback `rollback-20261122-2` siap |

---

## 2. Daftar Karya QC yang Dibuat, Diterbitkan, dan Diuji Lintas Platform di Produksi

Sesuai instruksi pengujian End-to-End, empat karya baru (2 di Web Live dan 2 di Mobile MuMu) telah dibuat dari awal menggunakan akun baru, dilengkapi pemeran (*cast*), episode, aset media, pemolesan AI (*AI Story Partner*), diterbitkan (*published*), dan dibaca lintas platform oleh Reader di Web maupun Mobile:

1. **Web AU Classic**:
   - **Akun Author/Reader Web**: `qcweb1795291623@altverse.test` (`@qcweb291623`, User ID `36`)
   - **Series**: `QC Web Classic 291623` (Series ID `75`, Slug `qc-web-classic-291623`, Status `ongoing` / Published)
   - **Episode 1**: `Ep 1: First Signal` (Episode ID `65`, Status `published`, 2 slide panel ter-render: `imessage_glass` chat + `social_x_post`)
2. **Web AU Modern**:
   - **Akun Author/Reader Web**: `qcweb1795291623@altverse.test` (`@qcweb291623`, User ID `36`)
   - **Series**: `QC Web Modern 291623` (Series ID `77`, Slug `qc-web-modern-291623`, Status `ongoing` / Published)
   - **Episode 1**: `Ep 1: Locked Phone` (Episode ID `67`, Status `published`, PIN `1234`, Cast `Lena` & `Noah`, 3 adegan dengan percabangan pilihan & arsip Notes)
3. **Mobile AU Classic (MuMu Emulator)**:
   - **Akun Author/Reader Mobile**: `qcmobile1795291693@altverse.test` (`@qcmob291693`)
   - **Series**: `QC Mobile Classic 291693` (Series ID `76`, Status `ongoing` / Published)
   - **Episode 1**: `Mobile Classic Ep 1` (Episode ID `66`, Status `published`, 3 slide ter-render: chat, narasi, dan social post)
4. **Mobile AU Modern (MuMu Emulator)**:
   - **Akun Author/Reader Mobile**: `qcmobile1795291693@altverse.test` (`@qcmob291693`)
   - **Series**: `QC Mobile Modern 291693` (Series ID `78`, Status `ongoing` / Published)
   - **Episode 1**: `Mobile Modern Ep 1` (Episode ID `68`, Status `published`, revisi v5, Cast `Raka` & `Dira`, 3 adegan interaktif + pemolesan AI diterapkan)

---

## 3. Matriks Hasil QC End-to-End & Bukti Tangkapan Layar (Screenshot)

Seluruh bukti visual pengujian tersimpan di direktori artefak:
- Web Live: `C:/Users/zoan/.gemini/antigravity/brain/c91bdcb2-4b49-445f-b18e-b4bf51d2cda3/qc-live-20261122/web/`
- Mobile MuMu: `C:/Users/zoan/.gemini/antigravity/brain/c91bdcb2-4b49-445f-b18e-b4bf51d2cda3/qc-live-20261122/mobile/`

### A. Fase 1: Cold Start Bahasa Inggris (`en`), Bilingual Switch (`EN <-> ID`), Guest Mode, & Halaman Legal

| ID Uji | Skenario Pengujian | Platform | Status Akhir | Bukti Screenshot |
| :--- | :--- | :--- | :--- | :--- |
| **QC-01** | Cold start aplikasi default Bahasa Inggris (`en`) tanpa login | Web & Mobile | **PASS** | `web/01_web_cold_start_en.png`, `mobile/01_cold_start.png` |
| **QC-02** | Onboarding 3 slide & tombol bahasa `EN <-> ID` live tanpa reload/401 | Web & Mobile | **PASS** | `web/02_web_lang_id.png`, `web/fix01_web_guest_lang_switch_no_401.png`, `mobile/02_onboarding_s1.png`, `mobile/03_login_en.png`, `mobile/04_login_id.png` |
| **QC-03** | Halaman Legal (`/privacy`, `/terms`, `/eula`, `/delete-account`) dalam EN & ID | Web & Mobile | **PASS** | `web/04a_web_legal_privacy_en.png` .. `web/04d_web_legal_delete-account_id.png`, `mobile/05_mob_legal_pages.png` |
| **QC-04** | Mode Tamu (*Guest Mode* / `"Try without signing in"`): jelajah Home, Search, Leaderboard, baca cerita, dan proteksi aksi interaktif (`Sign in required`) | Web & Mobile | **PASS** | `web/05a_web_guest_explore.png`, `web/fix02_web_guest_like_toast_action.png`, `mobile/06_mob_guest_home.png`, `mobile/07_mob_guest_gate_prompt.png` |

### B. Fase 2: Registrasi Akun Baru & Seluruh Alur Reader (Classic + Modern)

| ID Uji | Skenario Pengujian | Platform | Status Akhir | Bukti Screenshot |
| :--- | :--- | :--- | :--- | :--- |
| **QC-05** | Registrasi akun baru dengan persetujuan syarat/privasi & pendaratan di Home | Web & Mobile | **PASS** | `web/06_web_register_success.png`, `mobile/08_mob_register_success.png` |
| **QC-06** | Home FYP filter format (`All Formats`, `AU Modern`, `AU Classic`), Genre chips, Search, dan Sort | Web & Mobile | **PASS** | `web/07_web_home_filters.png`, `web/08_web_explore_search.png`, `mobile/09_mob_explore_search.png` |
| **QC-07** | Detail Series: Like, Bookmark, Add to Collection, Masterlist & Cast, Follow Author, Report modal | Web & Mobile | **PASS** | `web/09_web_series_detail_actions.png`, `mobile/10_mob_series_detail.png` |
| **QC-08** | Reader AU Classic: navigasi slide, bookmark slide, komentar slide, komentar episode, like episode, tema terang/gelap | Web & Mobile | **PASS** | `web/10_web_classic_reader.png`, `mobile/11_mob_classic_reader.png` |
| **QC-09** | Reader AU Modern Phone: Lockscreen, buka ponsel/PIN, aplikasi WhatsApp/Chat, pilihan bercabang, Notes, Instagram/X, sampai Ending | Web & Mobile | **PASS** | `web/11_web_modern_reader_lockscreen.png`, `web/12_web_modern_reader_chat.png`, `mobile/12_mob_modern_reader.png`, `mobile/27_mob_verify_modern_lockscreen_fixed.png` |
| **QC-10** | Library (`Continue`, `Saved/Bookmarks`, `Unlocked`, `Collections`) | Web & Mobile | **PASS** | `web/13_web_library_tabs.png`, `mobile/13_mob_library.png`, `mobile/26_mob_verify_bookmarks_fixed.png` |
| **QC-11** | Leaderboard (`Top Readers`, `Top Supporters`, `Top Creators`, & Modal Panduan Hadiah Musiman) | Web & Mobile | **PASS** | `web/05b_web_guest_leaderboard.png`, `web/fix03_web_leaderboard_modal_dismiss.png`, `mobile/14_mob_leaderboard.png` |
| **QC-12** | Missions (Klaim Login Harian +XP), Badges, Activity, Notifications, Wallet & Top-Up QRIS, Profile, Settings | Web & Mobile | **PASS** | `web/14_web_missions_claim.png` .. `web/17_web_settings_theme_lang.png`, `web/fix04_web_wallet_authenticated_no_429.png`, `mobile/15_mob_missions_badges.png` .. `mobile/17_mob_profile_settings.png` |

### C. Fase 3 & Fase 4: Role Switch ke Author, Studio AU Classic & Modern, AI Story Partner, Publish, & Verifikasi Lintas Platform

| ID Uji | Skenario Pengujian | Platform | Status Akhir | Bukti Screenshot |
| :--- | :--- | :--- | :--- | :--- |
| **QC-13** | Switch Role `Reader -> Author`, Author Dashboard, Analytics, Series Hub, Author Pro, Withdrawals | Web & Mobile | **PASS** | `web/18_web_switch_to_author.png` .. `web/20_web_author_series_hub.png`, `mobile/18_mob_author_analytics_hub.png` |
| **QC-14** | Buat Series & Episode AU Classic, Cast (`Alya`, `Reza`, `Bima`), Panel (`chat`, `narasi`, `social`), AI Story Partner (Cari Ide, Poles Slide, Ingatan Seri), Render & Publish | Web & Mobile | **PASS** | `web/21_web_create_classic_series.png`, `web/22_web_classic_studio_ai.png`, `web/23_web_classic_studio_published.png`, `mobile/19_mob_create_classic_series.png` .. `mobile/21_mob_classic_studio_published.png` |
| **QC-15** | Buat Series & Episode AU Modern, Perangkat & PIN, Karakter (`Lena`/`Noah` & `Raka`/`Dira`), Adegan Bercabang, Aplikasi HP (Notes), AI Story Partner, Coba Baca (Test Rig), & Publish | Web & Mobile | **PASS** | `web/24_web_modern_studio_setup.png` .. `web/26_web_modern_studio_published.png`, `mobile/22_mob_modern_studio_ai.png`, `mobile/23_mob_modern_studio_published.png`, `mobile/28_mob_verify_modern_notes_fixed.png` |
| **QC-16** | Verifikasi Lintas Platform sebagai Reader: membaca ke-4 karya yang diterbitkan (`Series 75`, `76`, `77`, `78`) di Web dan Mobile | Web & Mobile | **PASS** | `web/27_web_verify_classic_read.png` .. `web/30_web_verify_cross_mobile_modern.png`, `mobile/24_mob_verify_classic_read.png`, `mobile/25_mob_verify_modern_read.png` |

---

## 4. Rincian Temuan Bug Saat QC, Akar Masalah, dan Perbaikan yang Diterapkan

Seluruh temuan bug selama pengujian live telah dianalisis akar masalahnya, diperbaiki secara presisi, dilengkapi regression test baru, dan dideploy ulang dalam rilis `2026.11.22.2`:

### Bug 1 [CRITICAL - Diperbaiki]: Crash Layar Abu-Abu (`type 'bool' is not a subtype of type 'double?'`) Saat Membuka Editor Notes di Mobile Modern Studio
- **Gejala**: Mengetuk `Modern Studio -> 3. Cerita & Aplikasi -> Aplikasi HP -> Notes -> Tambah notes` di Flutter memicu `ErrorWidget` abu-abu (`ScrollPosition.restoreScrollOffset: type 'bool' is not a subtype of type 'double?'`).
- **Akar Masalah**: Pada `frontend/lib/features/author/screens/modern_studio_screen.dart:1027`, widget `ExpansionTile` menggunakan `key: PageStorageKey('app_${app.key}')` yang menyimpan nilai `bool` (`isExpanded`) ke `PageStorage`. Saat `TextField` di dalam `ModernContentEditor` dipasang tanpa `PageStorageKey` tersendiri, `Scrollable` internalnya membaca state `PageStorage` milik ancestor (`ExpansionTile`) dan gagal melakukan cast `bool` menjadi `double?`.
- **Perbaikan**: Mengganti `PageStorageKey('app_${app.key}')` menjadi `ValueKey('app_${app.key}')` di `modern_studio_screen.dart:1027`. Diverifikasi bebas crash di emulator MuMu (`mobile/28_mob_verify_modern_notes_fixed.png`).

### Bug 2 [HIGH - Diperbaiki]: Tab `Library -> Saved` (Bookmarks) Menampilkan `"Untitled / Unknown / 0 Episodes"` di Flutter Mobile
- **Gejala**: Seri yang di-bookmark tampil sebagai `"Untitled"`, `"Unknown"`, `"0 Episodes"` tanpa sampul pada tab `Library -> Saved`.
- **Akar Masalah**: Endpoint `GET /api/v1/user/bookmarks` mengembalikan objek `Bookmark` dengan properti bersarang `item['series']`. Berbeda dengan `_buildHistoryTab` yang sudah membuka `item['series']`, `_buildBookmarksTab` (`frontend/lib/features/reader/screens/library_screen.dart:382`) membaca `item['title']` langsung pada objek pembungkus `Bookmark`.
- **Perbaikan**: Membuka objek `rawItem['series']` di `_buildBookmarksTab`, mendukung daftar objek `genres` maupun string `genre`, dan memfilter seri yang telah dihapus (`deleted_at != null`). Diverifikasi di MuMu (`mobile/26_mob_verify_bookmarks_fixed.png`).

### Bug 3 [HIGH - Diperbaiki]: Sinkronisasi Cache `ApiService` Flutter untuk Klaim Misi, Follow Author, Bookmark, dan Hitungan Komentar Episode
- **Gejala**:
  1. Setelah klaim misi `Login Harian`, tombol `Claim` tetap aktif karena `_fetchMissions()` membaca cache GET lama.
  2. Status `Following` dan `Bookmark` di `SeriesDetailScreen` kembali ke status lama ketika membuka ulang halaman detail seri sebelum TTL cache habis.
  3. Hitungan komentar pada baris episode di `SeriesDetailScreen` tidak bertambah setelah `CommentDrawer` ditutup.
- **Akar Masalah**:
  - `_invalidateCacheFor` di `frontend/lib/core/services/api_service.dart:453` hanya mencocokkan 2 segmen awal (`"missions/1"`, `"users/18"`, `"episodes/66"`), sehingga tidak menghapus cache `/api/v1/missions`, `/api/v1/reader/series/:id`, atau `/api/v1/reader/profile`.
  - `DiscoverController.GetSeries` (`backend_golang/controllers/reader/discover_controller.go:283`) belum mengisi `view.IsBookmarked`.
- **Perbaikan**:
  - Menambahkan field `IsBookmarked` (`json:"is_bookmarked"`) pada `models.Series` (`backend_golang/models/content.go`) dan mengisinya lewat `h.isSeriesBookmarkedBy(viewerID, view.ID)` di `DiscoverController.GetSeries`.
  - Memperluas aturan invalidasi cache di `frontend/lib/core/services/api_service.dart` untuk `missions`, `gamification`, `follow`, `comment`, dan `bookmark`.
  - Memakai `forceRefresh: true` serta update optimistik `is_claimed = true` di `missions_screen.dart`, memperbarui `followers_count` secara reaktif di `series_detail_screen.dart`, dan mengubah `CommentDrawer.show` agar mengembalikan `Future<void>` sehingga daftar episode dimuat ulang otomatis saat laci komentar ditutup.

### Bug 4 [HIGH - Diperbaiki]: Rate Limit `HTTP 429` pada IP Proxy BFF Bersama & Logout Sesi Web Saat `429`
- **Gejala**: Navigasi beruntun antar halaman di Web sempat memicu `HTTP 429` dan menyebabkan `/wallet` ter-redirect ke `/login?next=%2Fwallet`.
- **Akar Masalah**:
  1. Di `backend_golang/routes/api.go:61`, `middleware.Limit(middleware.BucketAPI)` dijalankan pada grup `/api/v1` sebelum `middleware.Auth()`, sehingga `GetUserID(c)` di `subjectKey(c)` selalu `0` dan semua request BFF `altverse-web` berbagi satu ember IP container (`api:172.18.0.x`). Selain itu, default `RATE_LIMIT_REQUESTS` di `config.go:280` masih `60`.
  2. Di `web_app/app/api/auth/session/route.ts:48` dan `web_app/lib/auth-store.ts:96`, respons non-200 sementara (`429` atau `5xx`) dianggap sebagai tidak login (`user: null`).
- **Perbaikan**:
  1. Di `backend_golang/middleware/rate_limiter.go`: `subjectKey(c)` mengekstrak `claims.UserID` dari `Authorization: Bearer <token>` yang terverifikasi tanda tangan JWT-nya (`helper.ParseToken`) saat `GetUserID(c) == 0`, menaikkan kuota default `BucketAPI` serta `RATE_LIMIT_REQUESTS` ke `600` req/menit, dan mengecualikan IP private Docker bridge dari `RecordStrike` di `security.go`.
  2. Di `web_app/app/api/auth/session/route.ts` dan `web_app/lib/auth-store.ts`: mempertahankan sesi pengguna ketika respons backend bernilai `429` atau `>= 500`. Diverifikasi dengan navigasi cepat 6 halaman berturut-turut menuju `/wallet` tanpa satu pun `429` (`web/fix04_web_wallet_authenticated_no_429.png`).

### Bug 5 [MEDIUM - Diperbaiki]: Error Console `401` Saat Guest Mengganti Bahasa di Web, `404` pada `/users/badges` & `/collections`, serta UX Modal Leaderboard
- **Akar Masalah & Perbaikan**:
  1. `web_app/lib/language-store.ts`: Menambahkan state `isAuthenticated` yang disinkronkan dari `auth-store.ts` sehingga `PUT /api/proxy/auth/profile` hanya dikirim jika pengguna sudah login (`0` error `401` saat Guest mengganti bahasa `EN <-> ID`, bukti: `web/fix01_web_guest_lang_switch_no_401.png`).
  2. `backend_golang/routes/api.go:281`: Menambahkan rute alias `authed.GET("/users/badges", ctrl.Gam.GetWalletBadges)` dan `authed.GET("/collections", ctrl.Collection.List)` sehingga kedua endpoint mengembalikan `200 OK`.
  3. `web_app/app/series/[id]/page.tsx` & `web_app/app/leaderboard/page.tsx`: Menambahkan tombol aksi `"Sign In / Masuk"` pada toast Guest ketika menekan tombol Like/Bookmark/Collection (`web/fix02_web_guest_like_toast_action.png`), serta menambahkan handler klik backdrop untuk menutup modal panduan hadiah di Leaderboard (`web/fix03_web_leaderboard_modal_dismiss.png`).

### Bug 6 [HIGH - Diperbaiki]: Ketahanan Compiler & Normalisasi Output AI Author Studio (`blueprint`, `generate`, `inline`)
- **Akar Masalah & Perbaikan**:
  1. `backend_golang/services/ai_jobs.go`: Membersihkan pagar kode markdown (```` ```json ... ``` ````) pada `memory_proposal_json`, `blueprint_json`, dan `canvas_json`; menormalisasi ID beat numerik atau berspasi serta judul beat kosong pada `aiBlueprintForAction`; dan menyediakan fallback timbal-balik antara `reply_text` dan `summary` pada `aiDecodeActionOutput`.
  2. `backend_golang/pkg/aiauthor/compile.go` & `backend_golang/services/ai_apply_service.go`: Menambahkan `CastAliases` pada `CompileOptions` agar rujukan nama tokoh (`DisplayName` atau `@handle`) pada panel Classic otomatis dipetakan ke `CharKey` kanonik; mengizinkan properti metadata `id`/`title` pada wrapper panel; mendukung `transcript` berbentuk array objek pada adegan `call` Modern; serta mengonversi adegan `ending` di ujung proposal menjadi `narasi` ketika disisipkan sebelum `suffix` adegan lama (`suffix != ""`).
  3. `web_app/components/studio/ai/ai-story-partner.tsx` & `frontend/lib/features/author/widgets/ai_story_partner_sheet.dart`: Membersihkan tanda bintang markdown mentah (`**`) pada balon diskusi AI dan menggunakan `useRootNavigator: true` pada dialog konfirmasi `"Terapkan ke draf?"` di Flutter.

### Bug 7 [MEDIUM - Diperbaiki]: Navigasi `CreateSeriesScreen`, Nama Pemilik HP di Lockscreen Modern Reader, & Tombol `"Slide Comments"`
- **Akar Masalah & Perbaikan**:
  1. `frontend/lib/features/author/screens/create_series_screen.dart`: Mereset `_isUploading = false` setelah `HTTP 201` dan menggunakan `widget.onBack!()` + `Navigator.of(context).push(...)` ketika layar dipasang sebagai tab di dalam `MasterScreen` (`GoRouter`), mencegah layar membeku setelah membuat series.
  2. `frontend/lib/features/reader/widgets/modern_canonical_phone_player.dart`: Menggabungkan daftar karakter dari `_phone['characters']` dan `widget.characters` sehingga ID internal seperti `cast_1795294590188572` selalu terpetakan ke nama tampilan tokoh (`HP Raka`) di Lockscreen maupun header Chat (`mobile/27_mob_verify_modern_lockscreen_fixed.png`).
  3. `frontend/lib/features/reader/screens/reading_screen.dart`: Membungkus teks `_ReaderAction` dengan `FittedBox(fit: BoxFit.scaleDown)` agar label `"Slide Comments"` tampil utuh tanpa terpotong.
