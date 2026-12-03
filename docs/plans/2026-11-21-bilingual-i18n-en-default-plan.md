# AltVerse Bilingual System (English Default + Indonesian Switch) Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Menjadikan **Bahasa Inggris (`en`)** sebagai bahasa sistem default dari awal yang konsisten 100% di seluruh aplikasi pengguna (**Flutter Mobile `frontend/`** dan **Next.js Web `web_app/`**, termasuk 4 halaman legal serta pesan respons **Backend Go `backend_golang/`**), dilengkapi fitur **switch bahasa instan ke Bahasa Indonesia (`id`)** yang persisten, serta aturan dokumentasi + guard otomatis yang **mewajibkan seluruh fitur dan halaman baru memakai sistem 2 bahasa ini**.

**Architecture:** Menggunakan kamus terstruktur dan type-safe per modul pada kedua stack (`web_app/lib/i18n/` dengan TypeScript `TranslationSchema` + Zustand `useLanguageStore` + cookie SSR `altverse_lang` + `localStorage`; serta `frontend/lib/core/l10n/` dengan kontrak Dart `AppStrings` + `flutter_localizations` + `Locale` state di `AuthProvider` + `SharedPreferences`), dipadukan kolom preferensi akun `usr_users.language_preference` (`'en'` | `'id'`) dan negosiasi header `Accept-Language` di Go (`backend_golang/`) + Next.js BFF Proxy agar tidak ada kebocoran campur bahasa dari server maupun saat SSR/cold start.

**Tech Stack:** Go (`Gin`, `GORM`, PostgreSQL additive migration `000034`), Next.js 16 + React 19 + Zustand + TypeScript (`web_app/`), Flutter + `flutter_localizations` + `intl` + `provider` + `timeago` (`frontend/`).

---

## Batas Ruang Lingkup & Standar Produk

### Cakupan Disepakati (21 November 2026)
- **IN SCOPE**:
  - Seluruh UI & error/toast/validasi di **Flutter Mobile (`frontend/lib/`, 137 file `.dart`)**.
  - Seluruh UI, metadata SEO dasar, legal pages (`/privacy`, `/privacy-policy`, `/terms`, `/eula`, `/delete-account`, `AccountDeletionForm`, `LegalPage`), BFF routes (`/api/proxy/*`, `/api/auth/*`), dan error helper di **Next.js Web App (`web_app/`, 124 file `.ts/.tsx`)**.
  - Dukungan preferensi bahasa & pesan API terlokalisasi di **Backend Go (`backend_golang/`)** lewat `language_preference` dan header `Accept-Language`.
  - Dokumentasi standar wajib (`docs/I18N_LANGUAGE_STANDARD.md`, `CLAUDE.md`, `docs/README.md`) dan test parity/guard otomatis untuk setiap fitur dan halaman baru.
- **OUT OF SCOPE**:
  - **Panel Admin (`web_admin/`)** sengaja tidak diubah (tetap khusus internal operator).
  - Konten cerita/komentar user-generated (judul novel, sinopsis, chat/dialog cerita yang ditulis author, komentar pembaca) tetap tampil apa adanya sesuai bahasa tulisan kreator/pengguna.

### Aturan Penulisan & Glosarium Resmi
1. **Default Mutlak**: Instalasi baru, pengunjung tamu (tanpa sesi), atau user tanpa preferensi tersimpan **WAJIB** tampil dalam **Bahasa Inggris (`en`)** 100%, tidak menebak locale browser/HP agar konsisten satu bahasa sejak layar pertama.
2. **Switch Instan**: Saat user mengganti bahasa ke `id` atau kembali ke `en`, UI berubah seketika tanpa perlu restart aplikasi atau reload halaman manual, dan tersimpan di perangkat (`SharedPreferences` / `localStorage` + cookie SSR) serta disinkronkan ke `usr_users.language_preference` bila login.
3. **Istilah Brand / Fitur Tetap (Jangan Diterjemahkan Secara Harfiah)**:
   `AltVerse`, `AU`, `AU Modern`, `AU Classic`, `Author Studio`, `Author Pro`, `AI Story Partner`, `Story Bible`, `Blueprint`, `Flow Map`, `Test Rig`, `XP`, `QRIS`.
4. **Pemisahan Enum vs Label Tampilan**: Logika kondisi (`status == 'pending'`, `au_type == 'modern'`, `role == 'author'`) wajib memakai kunci enum API, **dilarang keras** membandingkan teks terjemahan.
5. **Aturan Repo (`CLAUDE.md`)**: Zero Emoji di `frontend/lib/` dan Zero Em-Dash (`U+2014`) di seluruh teks EN/ID, komentar, tes, maupun dokumentasi.

### Glosarium Istilah Inti Lintas Platform (`EN` <-> `ID`)

| Konsep / Area | English Default (`en`) | Indonesian Switch (`id`) |
| --- | --- | --- |
| Reader Bottom/Side Nav | `Home`, `Explore`, `Library`, `Leaderboard`, `Profile` | `Beranda`, `Eksplor`, `Pustaka`, `Peringkat`, `Profil` |
| Author Bottom/Side Nav | `Dashboard`, `My Series`, `Author Studio`, `Analytics`, `Profile` | `Dasbor`, `Karya Saya`, `Author Studio`, `Analitik`, `Profil` |
| Format Filter | `All Formats`, `AU Modern (Phone Sim)`, `AU Classic (Chat & Thread)` | `Semua Format`, `AU Modern (Simulasi HP)`, `AU Classic (Chat & Thread)` |
| Home Sections | `Continue Reading`, `Trending Now`, `Popular Creators`, `For You`, `New Releases`, `Latest Updates` | `Lanjut Membaca`, `Sedang Tren`, `Kreator Populer`, `Untukmu`, `Rilis Baru`, `Pembaruan Terbaru` |
| Secondary Nav | `Wallet & Coins`, `Missions & XP`, `Badges`, `Activity`, `Notifications`, `Settings`, `Withdrawals` | `Dompet & Koin`, `Misi & XP`, `Koleksi Badge`, `Aktivitas`, `Notifikasi`, `Pengaturan`, `Penarikan Dana` |
| Account & Controls | `System Language`, `Color Theme`, `Switch to Author Studio`, `Switch to Reader`, `Delete Account`, `Sign In`, `Sign Up`, `Sign Out` | `Bahasa Sistem`, `Tema Warna`, `Beralih ke Author Studio`, `Beralih ke Pembaca`, `Hapus Akun`, `Masuk`, `Daftar`, `Keluar` |

---

## Fase 1: Backend Go Language Preference & Locale-Aware Responses (`backend_golang/`)

### Task 1: Migrasi `000034_add_user_language_preference` & Profil Akun Go

**Files:**
- Create: `backend_golang/migrations/000034_add_user_language_preference.up.sql`
- Create: `backend_golang/migrations/000034_add_user_language_preference.down.sql`
- Modify: `backend_golang/models/user.go:35-48`
- Modify: `backend_golang/dto/user_dto.go:8-20`
- Modify: `backend_golang/dto/public_user_test.go:40-96`
- Modify: `backend_golang/controllers/reader/profile_controller.go:90-155`
- Modify: `backend_golang/services/user_service.go:15-26, 200-215`
- Test (Modify/Create): `backend_golang/controllers/reader/profile_language_test.go`

**Step 1: Tulis test terlebih dahulu (`profile_language_test.go` & `public_user_test.go`)**
- Uji skenario:
  1. Default kolom `LanguagePreference` pada user baru adalah `"en"`.
  2. `PUT /api/v1/auth/profile` menerima `language_preference: "id"` dan `"en"` (baik via JSON maupun `multipart/form-data`), serta menolak nilai lain (mis. `"fr"`) dengan `422`.
  3. Tambahkan `"language_preference"` ke `forbiddenUserKeys` di `dto/public_user_test.go` agar preferensi bahasa privat user lain tidak pernah bocor ke endpoint publik (`leaderboard`, `series`, `followers`).

**Step 2: Buat migrasi additive `000034` dan hubungkan model/controller/service**
- `.up.sql`:
  ```sql
  ALTER TABLE usr_users
  ADD COLUMN IF NOT EXISTS language_preference VARCHAR(10) NOT NULL DEFAULT 'en';
  ```
- `.down.sql` (dokumentasi rollback standar, jangan dieksekusi di prod sesuai `DATABASE_GUARD.md`):
  ```sql
  ALTER TABLE usr_users DROP COLUMN IF EXISTS language_preference;
  ```
- Tambahkan `LanguagePreference string` (`gorm:"type:varchar(10);not null;default:en" json:"language_preference"`) pada `models.User`.
- Tambahkan `LanguagePreference *string` (`json:"language_preference" binding:"omitempty,oneof=en id"`) pada `dto.UpdateProfileRequest` dan `services.UpdateProfileInput`.
- Perbarui `ProfileController.UpdateProfile`, `inputFromMultipart`, dan `UserService.UpdateProfile` mengikuti pola `theme_preference`.

**Step 3: Jalankan test & verifikasi**
- Run: `go -C backend_golang test -count=1 ./dto/... ./models/... ./controllers/reader/... ./services/...`
- Expected: PASS, `public_user_test.go` & `profile_language_test.go` hijau.

---

### Task 2: Middleware `Accept-Language`, Katalog Pesan API Go (`pkg/l10n`) & Dual Keyword Hapus Akun

**Files:**
- Create: `backend_golang/pkg/l10n/catalog.go`
- Create: `backend_golang/pkg/l10n/catalog_test.go`
- Create: `backend_golang/middleware/locale.go`
- Modify: `backend_golang/helper/response.go:40-165`
- Modify: `backend_golang/controllers/handler.go:14` (`HandleErr`)
- Modify: `backend_golang/services/auth_lifecycle.go:147-166`
- Modify: `backend_golang/routes/api.go:60-66` (pasang `middleware.Locale()` di grup `/api/v1`)

**Step 1: Tulis test untuk negosiasi bahasa & konfirmasi hapus akun**
- Uji:
  1. `ParseAcceptLanguage`: `"en-US,en;q=0.9,id;q=0.8"` -> `"en"`, `"id-ID,id;q=0.9"` -> `"id"`, header kosong -> `""` (tetap mempertahankan string asli untuk kompatibilitas unit test internal yang tidak mengirim header), atau helper explisit untuk `"en"` / `"id"`.
  2. Ketika request API membawa `Accept-Language: en`, pesan dari `helper.OK`, `BadRequest`, `Forbidden`, `NotFound`, `Conflict`, `UnprocessableEntity`, dan `HandleErr` otomatis diterjemahkan lewat kamus `pkg/l10n` ke English yang rapi (dan kembali ke Bahasa Indonesia saat `Accept-Language: id`).
  3. `confirmAccountDeletion` di `auth_lifecycle.go` menerima konfirmasi `"DELETE"` maupun `"HAPUS"` (case-insensitive trimmed).

**Step 2: Implementasi `pkg/l10n` terpusat tanpa menyentuh ratusan baris controller**
- Inventarisasi seluruh literal `Message` / error string bisnis pada `backend_golang/controllers/` dan `backend_golang/services/` ke dalam map terpusat `pkg/l10n/catalog.go` (`map[string]string` ID <-> EN + dukungan pesan berpola dinamis seperti `Minimal penarikan ...`, `Tunggu ... detik`, batas kuota Author Pro/Free, dll.).
- `middleware.Locale()` membaca `Accept-Language` lalu menyetel `c.Set("request_locale", lang)`.
- `helper/response.go` menerjemahkan `message` dan pesan `Errors` saat `request_locale` bernilai `"en"` atau `"id"`.

**Step 3: Jalankan test penuh Go**
- Run: `go -C backend_golang test -count=1 ./pkg/... ./helper/... ./middleware/... ./controllers/... ./services/...`
- Expected: Seluruh test Go PASS tanpa memecahkan assertion test yang ada.

---

## Fase 2: Pondasi i18n Next.js (`web_app/`) & Flutter (`frontend/`) + Language Switchers

### Task 3: Pondasi Lokalisasi Type-Safe Next.js Web (`web_app/`)

**Files:**
- Create: `web_app/lib/i18n/types.ts` (skema tipe master & `Locale = "en" | "id"`)
- Create: `web_app/lib/i18n/en.ts` (master dictionary Inggris)
- Create: `web_app/lib/i18n/id.ts` (kamus Indonesia, `implements TranslationSchema` dari `en.ts`)
- Create: `web_app/lib/i18n/index.ts` (export `getDictionary(locale)`, formatter tanggal/angka `formatNumber`, `formatDate`, `formatDateTime`, `formatRelativeTime`)
- Create: `web_app/lib/language-store.ts` (`useLanguageStore` Zustand + `altverse_lang` di `localStorage` & cookie HTTP `SameSite=Lax; Path=/`)
- Create: `web_app/lib/use-translation.ts` (`useTranslation()` hook untuk React Client Components)
- Modify: `web_app/app/layout.tsx:1-41` (baca cookie `altverse_lang`, default `"en"`, set `<html lang={initialLocale}>`, lokalkan `metadata` base, kirim `initialLocale` ke `AppProviders`)
- Modify: `web_app/lib/providers.tsx:1-79` (inisialisasi `useLanguageStore`, update `document.documentElement.lang` saat switch)
- Modify: `web_app/lib/auth-store.ts:6-120` (sinkronkan `user.language_preference` saat login / `refreshProfile` jika user belum mengatur override lokal terbaru)
- Modify: `web_app/lib/api-client.ts` & `web_app/lib/error-helper.ts:1-49` (kirim header `Accept-Language` sesuai `useLanguageStore.getState().locale` & lokalkan semua status fallback `formatApiErrorMessage`)
- Modify: `web_app/app/api/proxy/[...path]/route.ts:58-67`, `web_app/app/api/auth/login/route.ts:44-55`, `web_app/app/api/auth/register/route.ts`, `web_app/app/api/auth/switch-role/route.ts`, `web_app/middleware.ts:75-95` (teruskan header/cookie `Accept-Language` ke backend Go dan lokalkan pesan respons BFF/middleware!)

**Step 1: Bangun `TranslationSchema` + `useLanguageStore` (SSR-Safe, Zero Hydration Mismatch)**
- Di `language-store.ts`:
  - `locale` default selalu `"en"`.
  - `hydrate(initialCookieLocale?)`: utamakan cookie/storage jika nilainya `"en"` atau `"id"`; jika tidak ada keduanya, tetap `"en"`.
  - `setLocale(next, options?)`: update Zustand seketika, tulis `localStorage.setItem("altverse_lang", next)`, tulis cookie `altverse_lang=${next}; path=/; max-age=31536000; samesite=lax`, perbarui `document.documentElement.lang = next`, dan bila user login + `syncServer !== false`, panggil `PUT /api/proxy/auth/profile` dengan `{ language_preference: next }` (silent catch agar UI tidak pernah tersangkut jika offline).
- Di `app/layout.tsx`: membaca `cookies()` server-side memungkinkan reload SSR & legal pages merender dalam bahasa cookie aktif (atau `"en"` jika pengunjung baru), menghindari hydration mismatch antara HTML server dan client.

**Step 2: Buat helper formatter lokal terpusat di `web_app/lib/i18n/index.ts`**
- Gantikan seluruh `.toLocaleString("id-ID")`, `.toLocaleDateString("id-ID")`, `Intl.NumberFormat("id-ID")` (ditemukan di `app-shell.tsx`, `wallet/page.tsx`, `series-card.tsx`, `reading-view.tsx`, `modern-story-player.tsx`, `ai-story-partner.tsx`, `ClassicStudioWorkspace.tsx`, `modern-studio.tsx`) dengan `formatNumber(val, locale)`, `formatCurrencyIDR(val, locale)`, `formatDate(val, locale)`, dan `formatDateTime(val, locale)` memakai `"en-US"` saat `en` dan `"id-ID"` saat `id`.

**Step 3: Verifikasi TypeScript & build fondasi**
- Run: `cd web_app && npx tsc --noEmit`
- Expected: PASS (0 type error).

---

### Task 4: Pondasi Lokalisasi Type-Safe Flutter Mobile (`frontend/`)

**Files:**
- Modify: `frontend/pubspec.yaml:30-68` (tambahkan `flutter_localizations: sdk: flutter` dan `intl: any`)
- Create: `frontend/lib/core/l10n/app_strings.dart` (abstract contract `AppStrings` + enum/helper bahasa + `BuildContext` extension `context.strings` & `context.localeCode` + lookup static fallback `AppStrings.forCode(code)`)
- Create: `frontend/lib/core/l10n/app_strings_en.dart` (`class AppStringsEn implements AppStrings`)
- Create: `frontend/lib/core/l10n/app_strings_id.dart` (`class AppStringsId implements AppStrings`)
- Modify: `frontend/lib/features/auth/models/user_model.dart:1-70` (tambah `languagePreference`, default `'en'`)
- Modify: `frontend/lib/core/services/auth_provider.dart` (kelola `Locale _locale = const Locale('en')`, `setLanguage(String code)`, muat `pref_language_code` di startup sebelum `runApp` atau konstruktor, sinkronkan dengan `_user?['language_preference']` saat login + `PUT auth/profile`, dan register/update `timeago`)
- Modify: `frontend/lib/core/services/api_service.dart:100-110` (tambahkan header `'Accept-Language': _languageCode` pada `_headers` + multipart requests)
- Modify: `frontend/lib/core/utils/user_message.dart:1-55` (dukungan `langCode` untuk `kGenericErrorMessage` dan kamus fallback 4xx/jaringan)
- Modify: `frontend/lib/main.dart:16-95` (register `timeago.setLocaleMessages('id', timeago.IdMessages())`, pasang `locale: auth.locale`, `supportedLocales: const [Locale('en'), Locale('id')]`, `localizationsDelegates: GlobalMaterialLocalizations.delegates`)
- Modify: `frontend/lib/shared/widgets/master_screen.dart:30-150, 215-315, 450-540` (tambahkan `_currentLocale` agar `_cachedReaderWidgets` & `_cachedAuthorWidgets` + `IndexedStack` di-rebuild saat bahasa berganti, serta pindahkan `_readerNavItems` & nav Author ke `context.strings`)

**Step 1: Kenapa memakai `AppStrings` Dart class (tanpa codegen ARB kompleks)?**
- Compiler Dart langsung memeriksa 100% kelengkapan seluruh properti/method di `AppStringsEn` & `AppStringsId` saat compile-time (`flutter analyze`), mendukung fungsi berparameter tanpa placeholder string rawan salah ketik (`s.creditsAvailable(5)`), dan bekerja instan baik di dalam Widget (`context.strings`) maupun di static helper / test tanpa memerlukan `BuildContext` (`AppStrings.forCode(...)`).
- Tetap memasang `flutter_localizations` & `GlobalMaterialLocalizations.delegates` pada `MaterialApp.router` agar widget sistem (DatePicker, TimePicker, tombol dialog Copy/Select All, Tooltip Back) selalu konsisten mengikuti `locale` aktif (`en` vs `id`).

**Step 2: Sinkronisasi `ApiService`, `timeago`, dan `MasterScreen` Tab Cache**
- `ApiService.setLanguageCode(String code)` dipanggil oleh `AuthProvider` saat init dan saat `setLanguage`, sehingga setiap HTTP GET/POST/PUT/DELETE/Multipart langsung membawa `Accept-Language: en|id`.
- `AuthProvider.setLanguage(code)` juga memanggil `timeago.setDefaultLocale(code)`.
- Di `MasterScreen.build()`, bandingkan `final localeCode = Localizations.localeOf(context).languageCode;` terhadap `_currentLocale`: bila berubah, bersihkan `_cachedReaderWidgets` & `_cachedAuthorWidgets` dan perbarui key `IndexedStack('$_currentRole:$_currentUserId:$_currentLocale')`.

**Step 3: Verifikasi static analyzer Flutter**
- Run: `cd frontend && flutter pub get && flutter analyze`
- Expected: `No issues found!`.

---

### Task 5: Komponen & Posisi Language Switcher Lintas Platform (Web & Flutter)

**Files:**
- Create: `web_app/components/shared/language-switcher.tsx` (varian `"compact"` pill `EN | ID` & varian `"card"` untuk Settings)
- Modify: `web_app/components/layout/app-shell.tsx:225-260` (pasang tombol switch `EN | ID` di samping toggle tema di sidebar desktop & header mobile)
- Modify: `web_app/app/settings/page.tsx` (tambah seksi **"Language / Bahasa Sistem"** paling atas sebelum/sesudah tema)
- Modify: `web_app/app/login/page.tsx` & `web_app/app/register/page.tsx` (pasang pill `EN | ID` di pojok kanan atas card/header)
- Create: `frontend/lib/features/shared/widgets/language_selector_sheet.dart` (pill compact + bottom sheet pemilih bahasa `English (Default)` / `Bahasa Indonesia` tanpa emoji sesuai `CLAUDE.md`)
- Modify: `frontend/lib/features/shared/screens/settings_screen.dart` (tambah tile **Language** lengkap dengan subtitle bahasa aktif)
- Modify: `frontend/lib/features/reader/screens/author_profile_screen.dart:725-755` (tambah tile **Language** di section Settings Author)
- Modify: `frontend/lib/features/reader/screens/reader_profile_screen.dart` (tambah tile **Language** di profil Reader bila perlu selain lewat `SettingsScreen`)
- Modify: `frontend/lib/features/auth/screens/login_screen.dart` & `frontend/lib/features/auth/screens/register_screen.dart` (pasang tombol pill `EN | ID` di top bar auth)

**Step 1: Widget test & render check switcher**
- Pastikan di Web dan Flutter:
  - Label pilihan bahasa jelas: `English` dan `Bahasa Indonesia` (tanpa emoji bendera pada Flutter `frontend/lib/` demi mematuhi Zero Emoji Rule di `CLAUDE.md:15`).
  - Memilih `Bahasa Indonesia` langsung mengubah label layar Settings/AppShell/Login dari `System Language` -> `Bahasa Sistem` seketika, dan reload/buka ulang tetap bertahan di pilihan terakhir.

---

## Fase 3: Konversi Penuh UI Pengguna Next.js (`web_app/`)

### Task 6: Halaman Legal Bilingual (`/privacy`, `/privacy-policy`, `/terms`, `/eula`, `/delete-account`)

**Files:**
- Create: `web_app/lib/i18n/legal-en.ts` & `web_app/lib/i18n/legal-id.ts` (atau sub-namespace terpisah di `lib/i18n/` agar file kamus utama tetap ringkas)
- Modify: `web_app/components/shared/legal-page.tsx:1-14` (Client view dengan `LanguageSwitcher` compact di bar atas + tombol `Back to Home` / `Kembali ke Beranda` terlokalisasi)
- Modify: `web_app/components/shared/account-deletion-form.tsx:1-150` (terlokalisasi EN/ID; label konfirmasi ketik `"DELETE"` saat EN atau `"HAPUS"` saat ID sesuai backend Task 2)
- Modify: `web_app/app/privacy/page.tsx:1-541` (+ `privacy-policy/page.tsx` otomatis mewarisi)
- Modify: `web_app/app/terms/page.tsx:1-29`
- Modify: `web_app/app/eula/page.tsx:1-28`
- Modify: `web_app/app/delete-account/page.tsx:1-28`

**Step 1: Konversi isi & struktur 4 dokumen legal tanpa mengubah substansi faktual**
- Pisahkan template konten teks ke dalam client view `PrivacyPolicyContent`, `TermsContent`, `EulaContent`, `DeleteAccountContent` yang membaca `locale` aktif (berasal dari `initialLocale` SSR cookie + live Zustand store) dan dapat di-switch langsung lewat `LanguageSwitcher` di header halaman legal!
- Terjemahkan seluruh 11+ seksi `privacy/page.tsx` ke bahasa Inggris hukum yang alami dan setara akurat dengan teks Indonesia yang sudah ada (`lastUpdated: "November 11, 2026"` / `"11 November 2026"`), serta pastikan link antar dokumen (`/terms`, `/eula`, `/privacy`, `/delete-account`) konsisten.

**Step 2: Verifikasi SSR & browser toggle di 4 halaman legal**
- Run: `cd web_app && npx tsc --noEmit && npm run build`
- Expected: Build sukses, HTML awal berbahasa Inggris (`en`) saat tanpa cookie, dan switch ke `id` merender konten Indonesia lengkap tanpa hydration error.

---

### Task 7: Web Shell, Auth, Discovery, Reader Core & Profil (`web_app/`)

**Files:**
- Modify: `web_app/components/layout/app-shell.tsx`
- Modify: `web_app/components/shared/session-route-guard.tsx`, `google-sign-in-button.tsx`, `series-card.tsx`, `user-nameplate.tsx`
- Modify App Pages (`web_app/app/`):
  - `page.tsx`, `search/page.tsx`, `series/[id]/page.tsx`, `series/[id]/[episode]/page.tsx`, `read/[seriesId]/[episodeId]/page.tsx`
  - `library/page.tsx`, `activity/page.tsx`, `notifications/page.tsx`, `profile/page.tsx`, `u/[userId]/page.tsx`, `author-profile/[id]/page.tsx`, `settings/page.tsx`
  - `login/page.tsx`, `login/layout.tsx`, `register/page.tsx`, `register/layout.tsx`, `onboarding/page.tsx`, `reset-password/page.tsx`
- Modify Logic Helpers: `web_app/lib/reader-logic.ts`, `notification-target.ts`, `external-link-reader.ts`, `auth-store.ts`

**Step 1: Ekstrak seluruh string hardcoded Indonesia ke `web_app/lib/i18n/en.ts` & `id.ts`**
- Samakan istilah navigasi `AppShell` dengan glosarium (`Home`, `Explore`, `Library`, `Leaderboard`, `Profile`, `Dashboard`, `My Series`, `Author Studio`, `Analytics`, `Settings`, dll.).
- Konversi semua toast (`"Berhasil mengikuti kreator!"` -> `"Following creator!"`), label kosong, retry banner, form validasi login/register/reset password, konfirmasi usia `17+`/`18+`, modal laporkan konten, dan modal `Settings` ke `t.*`.
- Pertahankan enum internal backend (`role === "author"`, `au_type === "modern"`, `status === "ongoing"`), hanya petakan label tampilannya via kamus.

---

### Task 8: Web Wallet, QRIS, Gamification, Author Studio, AI Partner & Readers (`web_app/`)

**Files:**
- Modify Wallet & Gamification (`web_app/`):
  - `app/wallet/page.tsx`, `app/missions/page.tsx`, `app/badges/page.tsx`, `app/leaderboard/page.tsx`
  - `components/shared/qris-payment-modal.tsx`, `lib/qris-helper.ts`
- Modify Author Console & Episode Flows:
  - `app/author/dashboard/page.tsx`, `app/author/series/page.tsx`, `app/author/series/[id]/episodes/page.tsx`, `app/author/builder/page.tsx`, `app/author/analytics/page.tsx`, `app/author/pro/page.tsx`, `app/author/withdrawals/page.tsx`, `app/classic-playground/page.tsx`
  - `components/shared/author-episode-editor.tsx`, `episode-music-panel.tsx`, `lib/au-studio-navigation.ts`
- Modify Studios & AI Partner:
  - `app/author/episodes/[id]/classic-studio/page.tsx`, `modern-studio/page.tsx`, `pages/page.tsx`
  - `components/studio/classic/*` (13 komponen: `ClassicStudioWorkspace`, `ClassicPlaygroundImportDialog`, `classic-canvas-chrome`, seluruh `*Inspector` & `*SlideCanvas` UI chrome, dsb. kecuali konten sample placeholder kreatif bila bersifat template opsional yang bisa dilokalkan juga!)
  - `components/studio/modern/*` (7 file: `modern-studio`, `detail-editor`, `app-editor`, `scene-editor`, `fields`, `flow-map`, `use-modern-document`)
  - `components/studio/ai/ai-story-partner.tsx`, `lib/ai-studio-logic.ts`, `lib/ai-studio-client.ts`
  - `lib/classic-*.ts` & `lib/modern-feedback.ts`, `lib/modern-document.ts`, `lib/modern-flow.ts`, `lib/modern-scene-types.ts`, `lib/theme-store.ts`
- Modify Reader Players:
  - `components/reader/reading-view.tsx`, `ClassicCarouselReader.tsx`, `classic-au-renderer.tsx`, `modern-phone-player.tsx`, `modern-story-player.tsx`, `modern-external-wrapper.tsx`, `episode-background-music.tsx`, `app-icons.tsx`

**Step 1: Pisahkan "UI Chrome Aplikasi" vs "Sample/Demo Default" di Studio**
- Seluruh kontrol Studio (`Simpan & Render`, `Terbitkan`, `Pratinjau`, `Daftar Slide`, `Bagi chat agar mudah dibaca`, `Tambah adegan`, dialog validasi, quota warning AI Partner, batas Author Free/Pro, timer QRIS, tombol Chat WhatsApp Admin) wajib menggunakan `t.*` & `formatDateTime(..., locale)` + `formatNumber(..., locale)`.
- Verifikasi label widget ponsel reader (`Jam cerita`, `Tanggal cerita`, `Kalender`, `Cuaca`, `"Progres tersimpan di perangkat ini"`, tombol `"Buka ponsel ↑"`, `"Kirim balasan"`) terlokalisasi lengkap di `en.ts` dan `id.ts`.

**Step 2: Verifikasi Web typecheck + lint + build**
- Run: `cd web_app && npx tsc --noEmit && npm run lint && npm run build`
- Expected: 0 errors.

---

## Fase 4: Konversi Penuh UI Pengguna Flutter Mobile (`frontend/`)

### Task 9: Flutter Navigation Shell, Auth, Reader Discovery, Profiles, Help, Reports & Settings

**Files:**
- Modify Shell, Theme & Auth (`frontend/lib/`):
  - `shared/widgets/master_screen.dart`, `shared/widgets/au_card.dart`, `core/theme/app_theme.dart`, `core/routing/app_router.dart`, `core/routing/series_app_link.dart`
  - `features/auth/screens/*` (`splash_screen`, `onboarding_screen`, `login_screen`, `register_screen`, `role_choice_screen`, `author_onboarding_screen`)
  - `features/auth/widgets/*` (`auth_banner`, `forgot_password_sheet`, `registration_consent`)
- Modify Reader Core & Profiles:
  - `features/reader/screens/home_screen.dart`, `search_screen.dart`, `library_screen.dart`, `series_detail_screen.dart`, `following_screen.dart`, `collections_screen.dart`, `my_comments_screen.dart`, `activity_screen.dart`, `reader_profile_screen.dart`, `author_profile_screen.dart`, `design_theme_screen.dart`, `theme_color_screen.dart`
  - `features/reader/widgets/reader_load_error.dart`
- Modify Shared Screens & Widgets:
  - `features/shared/screens/settings_screen.dart`, `help_center_screen.dart`, `notification_screen.dart`, `reports_screen.dart`
  - `features/shared/widgets/report_dialog.dart`, `author_tier_badge.dart`, `core/widgets/user_nameplate.dart`, `core/widgets/loading_screen.dart`
  - `features/shared/providers/notification_provider.dart`, `features/shared/utils/notification_navigator.dart`

**Step 1: Ganti string hardcoded & tanggal manual**
- Di `MasterScreen`: ganti `_readerNavItems` & nav Author + bottom sheet `'Buat Konten Baru'` -> `s.nav.*`.
- Di `HomeScreen`, `SearchScreen`, `LibraryScreen`, `SeriesDetailScreen`, `ReaderProfileScreen`, `AuthorProfileScreen`: konversi 100% header, subtitle, filter chips (`All Formats` / `AU Modern (Phone Sim)` / `AU Classic (Chat & Thread)`), tombol aksi, age gate `17+`/`18+`, snackbar, dialog konfirmasi switch role/logout ke `context.strings`.
- Di `HelpCenterScreen`: seluruh FAQ dalam Bahasa Inggris secara default dan Bahasa Indonesia saat switch.
- Di `SettingsScreen`, `ReportsScreen`, `ReportDialog`: konversi semua judul, status (`Pending Review` / `Resolved` / `Dismissed` vs `Menunggu Review` / `Selesai` / `Ditolak`), serta dialog hapus akun (`DELETE` saat EN / `HAPUS` saat ID).

---

### Task 10: Flutter Gamification, Wallet/QRIS, Players & Author/Classic/Modern/AI Studio

**Files:**
- Modify Gamification & Wallet (`frontend/lib/`):
  - `features/gamification/screens/*` (`leaderboard_screen`, `badges_screen`, `daily_reward_screen`, `gamification_dashboard_screen`, `ranking_info_screen`, `reader_guide_screen`, `tier_benefit_screen`, `wallet_screen`)
  - `features/gamification/providers/mission_provider.dart`, `features/reader/screens/missions_screen.dart`, `features/reader/screens/badge_collection_screen.dart`, `features/reader/screens/wallet_screen.dart`, `core/utils/qris_helper.dart`, `core/utils/money_rules.dart`
- Modify Readers & Comments:
  - `features/reader/screens/reading_screen.dart`
  - `features/reader/widgets/*` (`comment_drawer`, `classic_panel_comments_sheet`, `modern_phone_player`, `modern_canonical_phone_player`, `modern_external_webview`, `external_link_reader`, `modern_player_flow`, `modern_reader_mode`, `modern_story_runtime`, `music_player_widget`, `app_icons`)
- Modify Author Screens, Studio & AI Partner:
  - `features/author/screens/*` (14 layar: `dashboard_screen`, `series_management_screen`, `create_series_screen`, `episode_management_screen`, `page_editor_screen`, `analytics_screen`, `au_builder_placeholder_screen`, `author_guide_screen`, `author_notification_screen`, `author_pro_screen`, `withdrawal_screen`, `classic_studio_screen`, `modern_studio_screen`, `modern_external_episode_screen`)
  - `features/author/studio/*` (`classic_playground_screen`, `classic_playground_import_dialog`, `classic_studio_sheets`, `classic_studio_logic`, `classic_canvas_chrome`, `classic_*_editor_panel`, `classic_*_slide_canvas`, `classic_qc_carousel_sheet`)
  - `features/author/modern/*` (`modern_document`, `modern_editors`, `modern_errors`, `models/au_modern_schema.dart`)
  - `features/author/widgets/*` (`ai_story_partner_sheet`, `au_device_editor`, `au_flow_editor`, `au_home_screen_editor`, `edit_series_sheet`, `episode_music_picker`, `series_genre_selector`)
  - `features/author/ai/ai_studio_models.dart`, `ai_studio_client.dart`

**Step 1: Hapus bulan/format tanggal hardcode Indonesia**
- Pada `dashboard_screen.dart:74-78` dan semua helper tanggal/waktu di `author_notification_screen.dart`, `withdrawal_screen.dart`, `qris_helper.dart`, gunakan `intl` (`DateFormat(..., localeCode)`) dan `timeago.format(dt, locale: localeCode)` alih-alih array bulan statis `['Mei', 'Agu', ...]`.
- Pada pesan error murni di layer logic (`modern_errors.dart`, `modern_document.dart`, `classic_studio_logic.dart`, `ai_studio_models.dart`) yang tidak menerima `BuildContext`: terimakan parameter opsional `AppStrings? strings` dengan fallback default `AppStringsEn()` (sehingga default tetap konsisten Bahasa Inggris dan widget pengirimnya selalu menyalurkan `context.strings`).

**Step 2: Verifikasi analyzer & compile Flutter**
- Run: `cd frontend && flutter analyze`
- Expected: `No issues found!`.

---

## Fase 5: Dokumentasi Wajib Fitur Baru & Automated Guardrails

### Task 11: Standar Wajib Pengembangan Fitur 2 Bahasa (`docs/I18N_LANGUAGE_STANDARD.md` & `CLAUDE.md`)

**Files:**
- Create: `docs/I18N_LANGUAGE_STANDARD.md`
- Modify: `CLAUDE.md` (tambahkan Section wajib `MANDATORY BILINGUAL SYSTEM RULE (EN DEFAULT / ID SWITCH)`)
- Modify: `docs/README.md` (tambahkan entri `I18N_LANGUAGE_STANDARD.md` di tabel Dokumen Aktif)

**Step 1: Susun isi dokumen standar yang tegas dan praktis**
`docs/I18N_LANGUAGE_STANDARD.md` wajib memuat:
1. **Kebijakan Wajib**: Setiap halaman, komponen, modal, dialog, tooltip, notifikasi toast, email/halaman legal, dan pesan error/validasi baru pada aplikasi pengguna (`frontend/` dan `web_app/`, beserta respons API user-facing di `backend_golang/`) **DILARANG** memakai teks hardcoded langsung di UI dan **WAJIB** didaftarkan ke kamus `en` (default) dan `id` secara bersamaan sebelum PR/commit dinyatakan selesai. (`web_admin/` dikecualikan).
2. **Cara Pakai Singkat per Stack**:
   - **Next.js Web (`web_app/`)**: gunakan `useTranslation()` (`const { t, locale } = useTranslation()`) + helper `formatNumber`/`formatDate`/`formatDateTime` dari `lib/i18n/`, simpan key pada `lib/i18n/en.ts` dan `lib/i18n/id.ts`.
   - **Flutter (`frontend/`)**: gunakan `context.strings` (`AppStrings` di `lib/core/l10n/`), tambah properti ke kontrak `AppStrings` lalu implementasikan di `AppStringsEn` & `AppStringsId`, dan pakai `intl` / `timeago` untuk format tanggal/angka.
   - **Backend Go (`backend_golang/`)**: gunakan enum ASCII pada DTO/logika; semua pesan UI baru yang dikirim lewat `helper.*` wajib memiliki pasangan terjemahan EN & ID di `backend_golang/pkg/l10n/catalog.go`.
3. **Glosarium & Batasan Baku**: daftar istilah brand yang tidak diubah (`AU`, `AU Modern`, `AU Classic`, `Author Studio`, `Author Pro`, `AI Story Partner`, `XP`, `QRIS`), aturan larangan pembandingan string label untuk logika bisnis, serta aturan `CLAUDE.md` (Zero Emoji di `frontend/lib/` & Zero Em-Dash di seluruh repo).
4. **Definition of Done (DoD) Fitur Baru**: PR/fitur baru wajib lulus test parity `i18n-parity.test.ts` (Web), `app_strings_parity_test.dart` (Flutter), `pkg/l10n` test (Go), dan verifikasi visual mode `en` & `id`.

**Step 2: Daftarkan kewajiban di `CLAUDE.md` (dibaca otomatis agent & developer)**
- Tambahkan aturan ringkas namun mengikat di `CLAUDE.md` agar setiap agen AI / developer yang mengerjakan fitur atau halaman baru otomatis wajib membaca `docs/I18N_LANGUAGE_STANDARD.md` dan mengisi kedua kamus `en` + `id` serta menjalankan parity test sebelum menyelesaikan tugas.

---

### Task 12: Automated Parity Tests & Linter Anti-Hardcoded-Indonesian-UI

**Files:**
- Create: `web_app/lib/i18n/i18n-parity.test.ts`
- Create: `frontend/test/l10n/app_strings_parity_test.dart`
- Create: `scripts/check-i18n-compliance.mjs` (skrip pemeriksaan cepat berbasis Node untuk CI/local audit)

**Step 1: Parity & completeness tests**
- **Web (`web_app/lib/i18n/i18n-parity.test.ts`)**:
  - Memastikan seluruh key `en` ada di `id` dan sebaliknya (mendeteksi perbedaan nested keys & tipe fungsi parameter).
  - Memastikan nol string kosong `""`, nol tanda em-dash `\u2014`, dan seluruh placeholder/format valid.
  - Menguji default `useLanguageStore` adalah `"en"`, `setLocale("id")` memperbarui state/storage/cookie, dan `setLocale("en")` mengembalikannya tanpa kehilangan state lain.
- **Flutter (`frontend/test/l10n/app_strings_parity_test.dart`)**:
  - Dengan refleksi/daftar getter atau test kontrak pada `AppStringsEn()` dan `AppStringsId()`, memastikan seluruh getter/method menghasilkan string non-kosong, berbeda/valid, nol emoji & nol em-dash.
  - Widget test: jalankan `MyApp` / `MasterScreen` + `SettingsScreen` -> pastikan teks pertama kali adalah Inggris (`Home`, `Explore`, `Library`, `Leaderboard`, `Profile`), tap pengubah bahasa ke `Bahasa Indonesia` -> verifikasi teks tab berubah ke `Beranda`, `Eksplor`, `Pustaka`, `Peringkat`, `Profil` secara langsung tanpa restart -> buka lagi session baru dengan `SharedPreferences` mock memverifikasi pilihan bertahan.
- **Script Guard (`scripts/check-i18n-compliance.mjs`)**:
  - Memindai `web_app/` (kecuali `lib/i18n/` & test) dan `frontend/lib/` (kecuali `core/l10n/`) terhadap pola frasa UI Indonesia umum dalam literal JSX/Text/toast (mis. `Silakan masuk`, `Belum ada`, `Coba lagi`, `Simpan Perubahan`, `Karya Saya`, `Pengaturan`) sehingga regresi atau halaman baru yang lupa memakai kamus i18n langsung tertangkap saat verification check!

---

## Fase 6: Pembaruan Test Suite Eksisting & Verifikasi Penuh

### Task 13: Update Ekspektasi Test Eksisting (`en` Default + Test Switch `id`) & Full Run

**Files:**
- Modify: `web_app/tests/*.py` (`studio_ui_browser.py`, `qc10_workflows_browser.py`, `classic_qc10_browser.py`, `modern_qc10_browser.py`, `account_readiness_browser.py`) dan `web_app/lib/*.test.*`, `web_app/components/reader/modern-phone-player.test.cjs`
- Modify: `frontend/test/*_test.dart` yang melakukan `find.text(...)` pada teks UI Indonesia sebelumnya (update ke English default, serta tambah skenario eksplisit untuk switch `id` pada alur kunci seperti `account_deletion_and_settings_test.dart`, `ugc_report_age_gate_and_links_test.dart`, `classic_qc10_regression_test.dart`, `modern_qc10_regression_test.dart`, `qris_payment_deadline_test.dart`)

**Step 1: Perbarui assertion teks di test eksisting dengan teliti**
- Jangan melonggarkan assertion: ubah string yang dicari agar menguji **English default (`en`)** secara ketat, dan tambahkan kasus uji **switch ke Indonesian (`id`)** pada browser Playwright (`account_readiness_browser.py`, `qc10_workflows_browser.py`) & widget test Flutter.

**Step 2: Jalankan seluruh verification commands resmi dari `CLAUDE.md`**
1. **Backend Go**:
   `go -C backend_golang test -count=1 ./dto/... ./pkg/... ./helper/... ./middleware/... ./repositories/... ./controllers/... ./services/... ./routes/...`
   `go -C backend_golang vet ./...`
2. **Web App (`web_app/`)**:
   `cd web_app && npx tsc --noEmit && node --experimental-strip-types --test lib/**/*.test.* lib/*.test.* components/**/*.test.* && npm run lint && npm run build`
3. **Flutter Mobile (`frontend/`)**:
   `cd frontend && flutter analyze && flutter test --concurrency=2`
4. **i18n Compliance Script**:
   `node scripts/check-i18n-compliance.mjs`
5. **Browser & Sanity Check**:
   Jalankan Playwright lokal terhadap build Web (`http://127.0.0.1:3001`) untuk memastikan:
   - Kunjungan pertama (tanpa cookie) merender `<html lang="en">` & 100% UI Inggris (termasuk `/privacy`, `/terms`, `/eula`, `/delete-account`, Home, Login, Register, Wallet, Author Studio).
   - Klik switch ke `ID` merender 100% UI Bahasa Indonesia & bertahan sesudah reload (`page.reload()`).
   - Klik kembali ke `EN` kembali 100% Inggris.

---

## Ringkasan Output Akhir Plan
1. Default aplikasi Web (`web_app`) & Mobile (`frontend`) konsisten **100% English (`en`)** sejak awal, bebas campur aduk Inggris-Indonesia.
2. Tombol **Switch Bahasa (`EN` <-> `ID`)** tersedia di Settings, Login/Register, Header/Sidebar Web, dan menu Profil Reader/Author Mobile, tersimpan lokal & akun (`usr_users.language_preference`), dan berlaku hingga halaman legal & respons API.
3. Kewajiban dokumentasi ([docs/I18N_LANGUAGE_STANDARD.md](file:///c:/Users/zoan/Documents/development/test/altverse/docs/I18N_LANGUAGE_STANDARD.md), `CLAUDE.md`, `docs/README.md`) dan test parity/linter otomatis menjaga agar setiap fitur dan halaman baru berikutnya tidak pernah melenceng lagi.
