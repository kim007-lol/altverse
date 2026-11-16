# Master Final Plan: Penyelesaian 100% AU Modern Studio (Task 16–35) & Upgrade Utuh Studio AU Klasik (Standar `studio.austories.com` + One-Click Publish AltVerse)

> **For Claude / Antigravity:** REQUIRED SUB-SKILL: Use `writing-plans` and `executing-plans` to implement this plan task-by-task with full TDD verification.

**Goal:** Menyelesaikan 100% sisa task pada rencana AU Modern Studio (`Task 16–21, 27, 32, 33, 35`) tanpa satu pun yang terlewat, sekaligus mengimplementasikan upgrade menyeluruh pada **AltVerse Studio AU Klasik** (Web Next.js & Mobile Flutter) berdasarkan hasil bedah arsitektur `studio.austories.com` dan `www.austories.com`.

**Architecture:**
1. **AU Modern Studio Completion**: Menuntaskan model Dart skema v2 (`au_modern_schema.dart`), tiga widget modular (`AuDeviceEditor`, `AuHomeScreenEditor`, `AuFlowEditor`), merombak `ModernStudioScreen` menjadi wizard 5 langkah (`kModernStudioSteps`: `Detail cerita`, `Karakter`, `Tulis cerita`, `Coba sebagai pembaca`, `Terbitkan`) dengan tetap menjaga kompatibilitas penuh terhadap test rig dan data v1/v2, serta mengunci seluruh test paritas dan audit ukuran dokumen.
2. **AU Klasik Studio Next-Gen (`austories.com` Parity + Unified Publishing)**: Menerapkan sistem **Live-Linked Cast Roster** (edit karakter 1x otomatis memperbarui seluruh panel + *per-panel contact nickname override*), **11 Kategori / 25+ Skin Panel Modern (UI iOS Terbaru / Liquid Glass)** dengan *non-destructive skin switching*, **Threaded Replies & Quote Post** pada panel X/Twitter, **Reply/Reaction/Voice Note/Time Separator/Group Chat/Typing/Draft** pada panel Chat, **Universal Top Notification Banner**, **Efek Visual Flashback (Sepia) & Film Grain**, **Duplicate-First Workflow + Quick Composer Dock**, serta **Uncropped Reader Stream + Per-Panel Action Bar (Bookmark, Share, Komentar per Panel)**.

**Tech Stack:** Go 1.22 (Gin, GORM, PostgreSQL), Flutter 3.38 / Dart 3.10, Next.js 16 (React 19, TypeScript 5, Tailwind CSS 4, Lucide Icons).

---

## BAGIAN I: Penyelesaian 100% Task Sisa AU Modern Studio (`2026-11-07-au-modern-author-studio.md`)

### Status Rekapitulasi 35 Task AU Modern

| Fase | Task | Deskripsi | Status Awal | Target Eksekusi |
| :--- | :--- | :--- | :--- | :--- |
| Fase 1–2 | Task 1–8 | `backend_golang/pkg/modernau/` (`schema.go`, `normalize.go`, `project.go`, `validate.go` + test) | Selesai | Verifikasi `go test ./pkg/modernau/...` |
| Fase 3 | Task 9–15 | Migrasi `000022`, endpoint `/author/au/schema` & `/au-progress`, `au_modern_helper.go` | Selesai | Verifikasi `go test ./...` |
| Fase 4 | Task 16 | `frontend/lib/features/author/models/au_modern_schema.dart` + `frontend/test/au_modern_schema_test.dart` | Model ada, Test belum ada | **Buat `au_modern_schema_test.dart` & jalankan test** |
| Fase 4 | Task 17 | Konstanta `ApiEndpoints.authorAuSchema` / `auSchema` + `frontend/test/au_schema_client_test.dart` | Selesai sebagian | **Pastikan alias `auSchema` & `authorAuSchema` ada dan test hijau** |
| Fase 4 | Task 18 | `frontend/lib/features/author/widgets/au_device_editor.dart` + `frontend/test/au_device_editor_test.dart` | **Belum dibuat** | **Buat widget & test sesuai kontrak** |
| Fase 4 | Task 19 | `frontend/lib/features/author/widgets/au_home_screen_editor.dart` + `frontend/test/au_home_screen_editor_test.dart` | **Belum dibuat** | **Buat widget & test sesuai kontrak** |
| Fase 4 | Task 20 | `frontend/lib/features/author/widgets/au_flow_editor.dart` + `frontend/test/au_flow_editor_test.dart` | **Belum dibuat** | **Buat widget & test sesuai kontrak** |
| Fase 4 | Task 21 | Wizard 5 langkah `kModernStudioSteps` di `modern_studio_screen.dart` + `frontend/test/modern_studio_wizard_test.dart` | **Masih 4 tab** | **Ubah menjadi 5 langkah + buat test** |
| Fase 5–6 | Task 22–26 | `web_app/lib/au-schema.ts` + `modern_player_flow.dart` | Selesai | Verifikasi `node --test` & `flutter test` |
| Fase 6 | Task 27 | `au_reorder.dart` (`moveItem<T>`) + `classic_studio_reorder_test.dart` + Reorder Web/Flutter | Selesai | Verifikasi `flutter test test/classic_studio_reorder_test.dart` |
| Fase 7 | Task 28–33 | Deduplikasi `characters`, `SceneEnding`, `au_scene_type_parity_test.dart`, `size_test.go` | Selesai | Verifikasi `go test` & `flutter test` |

---

### Task M1 (Task 16 & 17): Unit Test Model Skema v2 Dart & Endpoint Alias

**Files:**
- Modify: `frontend/lib/core/constants/api_endpoints.dart`
- Verify: `frontend/lib/features/author/models/au_modern_schema.dart`
- Create: `frontend/test/au_modern_schema_test.dart`
- Verify: `frontend/test/au_schema_client_test.dart`

**Step 1: Pastikan `ApiEndpoints.auSchema` dan `ApiEndpoints.authorAuSchema` tersedia**
Tambahkan getter/konstanta `static const String auSchema = authorAuSchema;` di `frontend/lib/core/constants/api_endpoints.dart` agar kode yang memanggil `ApiEndpoints.auSchema` maupun `ApiEndpoints.authorAuSchema` sama-sama valid.

**Step 2: Buat `frontend/test/au_modern_schema_test.dart`**
Uji `PhoneDoc.fromJson` (v2 & legacy v1 flat), `PhoneDoc.toJson` (`format_version: 2`), round-trip JSON, serta `ScriptDoc.fromJson` (v2 `flow` & legacy `checkpoints`).

**Step 3: Jalankan verifikasi**
Run: `cd frontend && flutter test test/au_modern_schema_test.dart test/au_schema_client_test.dart`

---

### Task M2 (Task 18): Widget Editor Konfigurasi Ponsel (`AuDeviceEditor`)

**Files:**
- Create: `frontend/lib/features/author/widgets/au_device_editor.dart`
- Create: `frontend/test/au_device_editor_test.dart`

**Step 1: Buat `frontend/test/au_device_editor_test.dart`**
Menguji render label `'Nama perangkat'` dan `'Kode buka'`, input `Key('au_device_name')` memicu callback `onChanged`, serta pesan validasi `'Kode buka hanya boleh berisi angka.'` (saat diisi `'abcd'`) dan `'Kode buka harus 4 sampai 8 digit.'` (saat diisi `'12'`).

**Step 2: Implementasikan `frontend/lib/features/author/widgets/au_device_editor.dart`**
- Mendukung seluruh field:
  - `au_device_name` (`Nama perangkat`, maks 100)
  - `au_device_page_title` (`Judul halaman browser`, maks 200)
  - `au_device_start_date` (`Tanggal cerita`)
  - `au_device_start_minute` (`Jam mulai cerita`)
  - `au_device_passcode` (`Kode buka`, validasi angka & 4-8 digit)
  - `au_device_passcode_clue` (`Petunjuk kode buka`)
  - `au_device_frame` (`Jenis bingkai`: `iphone`, `android`)
  - `au_device_appearance` (`Tema ponsel`: `light`, `dark`)
  - `au_device_font` (`Font perangkat`: `default`, `inter`, `lora`)
- Tanpa emoji dan tanpa em-dash di kode sumber.

**Step 3: Jalankan verifikasi**
Run: `cd frontend && flutter test test/au_device_editor_test.dart`

---

### Task M3 (Task 19): Widget Penyusun Layar Utama (`AuHomeScreenEditor`)

**Files:**
- Create: `frontend/lib/features/author/widgets/au_home_screen_editor.dart`
- Create: `frontend/test/au_home_screen_editor_test.dart`

**Step 1: Buat `frontend/test/au_home_screen_editor_test.dart`**
Menguji 3 zona (`'Layar utama'`, `'Bottom bar'`, `'Disembunyikan'`), tombol `Key('au_hide_notes')` memindahkan app dari `apps` ke `hidden`, serta peringatan `'Layar utama sudah penuh. Sembunyikan satu aplikasi dulu.'` saat `apps.length >= 12`.

**Step 2: Implementasikan `frontend/lib/features/author/widgets/au_home_screen_editor.dart`**
- Menampilkan 3 seksi: `Layar utama` (maks 12 app), `Bottom bar` (maks 4 app), dan `Disembunyikan`.
- Tombol naik, turun, pindah ke dock/home, serta tombol sembunyikan (`Key('au_hide_<appId>')`) dan tampilkan (`Key('au_show_<appId>')`).

**Step 3: Jalankan verifikasi**
Run: `cd frontend && flutter test test/au_home_screen_editor_test.dart`

---

### Task M4 (Task 20): Widget Editor Alur & Percabangan (`AuFlowEditor`)

**Files:**
- Create: `frontend/lib/features/author/widgets/au_flow_editor.dart`
- Create: `frontend/test/au_flow_editor_test.dart`

**Step 1: Buat `frontend/test/au_flow_editor_test.dart`**
Menguji daftar adegan, peringatan `'mengarah ke adegan yang tidak ada'` saat `choice.to` atau `scene.next` menunjuk ke ID yang tidak ada, tombol `Key('au_flow_add_scene')` menambah adegan baru, dan peringatan `'harus punya minimal satu pilihan'` saat adegan bertipe `'choice'` memiliki `choices` kosong.

**Step 2: Implementasikan `frontend/lib/features/author/widgets/au_flow_editor.dart`**
- Menampilkan daftar adegan dengan `title` dan chip `type`, tombol `Key('au_flow_add_scene')`, editor pilihan untuk adegan `choice`, serta banner peringatan validasi real-time yang selaras dengan validator Go.

**Step 3: Jalankan verifikasi**
Run: `cd frontend && flutter test test/au_flow_editor_test.dart`

---

### Task M5 (Task 21): Upgrade `ModernStudioScreen` Menjadi Wizard 5 Langkah (`kModernStudioSteps`)

**Files:**
- Modify: `frontend/lib/features/author/screens/modern_studio_screen.dart`
- Create: `frontend/test/modern_studio_wizard_test.dart`

**Step 1: Buat `frontend/test/modern_studio_wizard_test.dart`**
Menguji bahwa `kModernStudioSteps` bernilai persis:
```dart
[
  'Detail cerita',
  'Karakter',
  'Tulis cerita',
  'Coba sebagai pembaca',
  'Terbitkan',
]
```
serta memverifikasi bahwa `ModernStudioScreen` merender 5 langkah tersebut dan tetap lulus seluruh test regresi di `frontend/test/au_modern_player_test.dart`.

**Step 2: Rombak `frontend/lib/features/author/screens/modern_studio_screen.dart`**
1. Ekspor konstanta publik `kModernStudioSteps`.
2. Ubah `TabController(length: 5, vsync: this)` dengan 5 tab sesuai `kModernStudioSteps` (serta tetap menampilkan sub-bagian Setup HP, Karakter, Tulis Cerita + Aplikasi HP, Coba sebagai pembaca / Test Rig, dan Terbitkan).
3. Pastikan tombol `'Try as Reader'` di AppBar maupun tab ke-4 `'Coba sebagai pembaca'` dan tab ke-5 `'Terbitkan'` bekerja mulus tanpa merusak test yang sudah ada di `au_modern_player_test.dart`.

**Step 3: Jalankan verifikasi penuh**
Run: `cd frontend && flutter test test/modern_studio_wizard_test.dart test/au_modern_player_test.dart`

---

## BAGIAN II: Rencana Implementasi Upgrade Studio AU Klasik (`studio.austories.com` Parity + AltVerse Unified Publishing)

Berdasarkan dokumen analisis [`docs/REFERENSI-DAN-PERBANDINGAN-STUDIO-AU-KLASIK.md`](file:///c:/Users/zoan/Documents/development/test/altverse/docs/REFERENSI-DAN-PERBANDINGAN-STUDIO-AU-KLASIK.md), berikut adalah tahapan implementasi agar Studio AU Klasik di AltVerse (Web & Mobile) memiliki kelengkapan setara `studio.austories.com` sekaligus mempertahankan keunggulan *One-Click Direct Publish* milik AltVerse:

---

### Task C1: Modul Skema & Normalizer AU Klasik v2 (`web_app/lib/au-classic-schema.ts` & Test)

**Files:**
- Create: `web_app/lib/au-classic-schema.ts`
- Create: `web_app/lib/au-classic-schema.test.ts`

**Cakupan Fitur Skema AU Klasik v2:**
1. **Live-Linked Cast Roster (`ClassicCharacter`)**:
   - Field: `id`, `name` (display name), `fullName`, `handle` (`@username`), `avatarUrl`, `avatarColor`, `verifiedTier` (`'none' | 'blue' | 'gold' | 'grey'`), `roleColor` (hex untuk Discord), `roleTag` (chip role Discord), `isProtagonist` (default pengirim kanan).
   - Helper `resolveCharacter(characters, characterId, fallbackName, panelOverrides)` yang me-resolve nama, handle, avatar, dan verified badge secara *live* di seluruh panel, serta mendukung **Per-Panel Contact Nickname Override (`participantNameOverrides`)**.
2. **Katalog 11 Kategori & 25+ Skin Panel (`CLASSIC_PANEL_CATEGORIES` & `CLASSIC_SKINS`)**:
   - `chat`: `imessage` (iOS 18), `imessage_glass` (iOS 26 Liquid Glass dengan refraction/blur/tint), `whatsapp` (iOS WhatsApp), `ig_dm` (Instagram DM), `line`, `discord` (Channel dengan `roleColor` & `roleTag`), `tiktok_dm` (dengan indikator Streak), `creative_collage` (kolase 2/4/6 foto + overlay chat transparan).
   - `post`: `twitter` (X/Twitter dengan Quote Post, Threaded Replies bersarang, mode `post_and_replies` vs `replies_only`, auto-highlight `#hashtag` & `@mention`), `instagram` (Carousel multi-foto, baris lagu, `Liked by [Cast]`, komentar), `facebook` (koin reaksi), `tiktok_post`.
   - `profile`: `x_profile`, `ig_profile` (pronouns, lagu bio, 5 Story Highlights, grid 3x3, status tombol Follow/Following/Requested, Private Account), `tiktok_profile`.
   - `story`: `ig_story` (stiker teks posisional, stiker emoji besar, badge Close Friends, kartu lagu Music Card, komentar Story), `bereal_dual` (kamera belakang + PIP depan), `story_views` (daftar penonton Story + likes).
   - `story_notes`: `ig_note` (barisan avatar + gelembung pikiran + musik) & `ig_note_reply` (bottom sheet balasan Note + keyboard iOS).
   - `narration`: `dark`, `light`, `paper`, `novel`, `sticky_yellow`, `ruled_paper`, `kraft_paper`, `crumpled_paper`, `creative_bg` (mendukung blok teks dengan stabilo highlight `yellow`/`green`/`pink`/`blue`, perataan `left`/`center`/`right`, font `sans`/`serif`/`mono`, dan sisipan foto).
   - `call`: `ios_audio`, `ios_video`, `group_facetime` (hingga 6 peserta Cast), `discord_call` (dengan ring hijau pembicara aktif).
   - `lockscreen`: `ios_lockscreen` (pilihan font & warna jam iOS terbaru, tumpukan notifikasi kaca dari Cast/App, dan widget **Lockscreen Music Player**).
   - `live`: `tiktok_live` (Solo atau Split-Screen Co-Host, Top Viewers, Live Goal, Gift overlay, stream komentar) & `ig_live`.
   - `inbox`: `imessage_inbox`, `ig_inbox`, `tiktok_inbox`.
   - `corpo`: `gmail_thread` (subject, collapsible replies, attachment card) & `teams_work_chat` (availability badge, file card).
3. **Fitur Lintas-Panel (`Universal Top Notification Banner`, `Visual Effect Overlay`, `Watermark`)**:
   - `notificationBanner`: `{ enabled: boolean, app: 'imessage'|'whatsapp'|'instagram'|'x', senderId?: string, title: string, body: string, time: string }`
   - `visualEffect`: `'none' | 'flashback_sepia' | 'film_grain' | 'cold_blue'`
   - `watermark`: `{ enabled: boolean, text: string, position: 'bottom-right' | 'bottom-left' | 'top-right' | 'top-left', opacity: number }`
4. **Non-Destructive Skin Switching Helper (`switchPanelSkin`)**:
   - Mengubah kategori/skin panel tanpa menghapus daftar pesan, komentar, atau pengirim yang sudah ditulis penulis.

**Verifikasi:**
Run: `cd web_app && node --test lib/au-classic-schema.test.ts`

---

### Task C2: Upgrade Renderer & Editor Studio AU Klasik Web (`classic-au-renderer.tsx` & `classic-studio/page.tsx`)

**Files:**
- Modify: `web_app/components/reader/classic-au-renderer.tsx`
- Modify: `web_app/app/author/episodes/[id]/classic-studio/page.tsx`

**Cakupan Fitur:**
1. **Upgrade `ClassicAuRenderer` (`web_app/components/reader/classic-au-renderer.tsx`)**:
   - Merender seluruh 11 kategori panel dan skin iOS terbaru (termasuk **iOS Liquid Glass iMessage**, **Discord role badges**, **TikTok DM Streak**, **Creative Photo Collage Chat**, **X Threaded Replies & Quote Post**, **IG Story + Music Card + Close Friends + BeReal + Story Views**, **IG Notes & Reply Sheet**, **iOS Lockscreen + Music Player + Stacked Glass Notifications**, **TikTok/IG Live Stream**, **Gmail/Teams Corpo**, dan **7 Tekstur Kertas Narasi dengan Stabilo Highlight**).
   - Merender **Universal Top Notification Banner** di atas panel mana pun saat diaktifkan.
   - Merender **Visual Effect Overlay** (`Flashback Sepia`, `Vintage Film Grain & Vignette`, `Cold Memory`) dan **Watermark Penulis**.
   - Mendukung klik langsung pada panel/bubble di kanvas (`onSelectBlock`, `onSelectMessage`) untuk pengalaman *interactive canvas*.
2. **Upgrade Workspace 3-Zona di `web_app/app/author/episodes/[id]/classic-studio/page.tsx`**:
   - **Live-Linked Cast Manager Modal / Drawer**: Tambah/edit karakter lengkap dengan foto avatar URL/upload, `@handle`, warna avatar, centang biru/emas/abu-abu (`verifiedTier`), warna role Discord (`roleColor` & `roleTag`), dan penanda tokoh utama (`isProtagonist`).
   - **Duplicate-First & Storyboard Workflow**:
     - Tombol **Duplicate Panel (`Duplikat`)** pada setiap kartu blok dan di bar atas kanvas.
     - Tombol **`+ Sisipkan Panel di Sela`** di antara dua blok urutan.
     - Tombol **Undo / Redo** (`Ctrl+Z` / `Ctrl+Y`).
     - Mode **Outline Grid View** (melihat seluruh panel episode dalam grid thumbnail untuk reorder/duplikat/hapus cepat) & fitur **Simpan sebagai Template Proyek (`Reusable Templates`)**.
   - **Quick Composer Dock** di bawah kanvas tengah:
     - Saat mengedit panel Chat atau Post, penulis bisa memilih pengirim dari Cast, mengetik teks pesan/balasan, menyisipkan **Time Divider**, **Voice Note**, **File Card (`PDF`)**, **Foto**, atau **Emoji Cepat**, lalu tekan Enter untuk langsung menambahkan ke kanvas.
   - **Dual-Mode Inspector di Panel Kanan**:
     - **Tab 1: Pengaturan Panel & Frame**: Ganti kategori & skin (*non-destructive*), tema Terang/Gelap, Direct vs Group Chat, **Contact Nickname Override (Khusus Panel Ini)**, **Top Notification Banner**, **Efek Visual (Normal / Flashback Sepia / Film Grain)**, dan **Watermark**.
     - **Tab 2: Detail Konten / Pesan / Balasan**: Edit bubble chat (tambah **Reply/Quote**, **Reaction/Tapback**, **Voice Note duration**, **File attachment**, status **Edited / Unsent / Read**, **Typing indicator**, dan **Unsent draft di kotak bawah**) atau edit **Quote Post & Threaded Replies** di panel X/IG.

**Verifikasi:**
Run: `cd web_app && npx tsc --noEmit`

---

### Task C3: Upgrade Studio AU Klasik Mobile Flutter (`classic_studio_screen.dart`)

**Files:**
- Modify: `frontend/lib/features/author/screens/classic_studio_screen.dart`
- Modify: `frontend/test/classic_studio_reorder_test.dart`

**Cakupan Fitur:**
1. Selaraskan `ClassicStudioScreen` di Flutter agar mendukung:
   - **Live-Linked Cast Roster** (`handle`, `verifiedTier`, `roleColor`, `avatarUrl`, serta *Contact Nickname Override* per panel).
   - **Tombol Duplikat Panel (`_duplicateBlock`)** untuk *Duplicate-First Workflow* di sebelah tombol tambah/reorder.
   - **Perluasan Skin & Mode Panel dengan UI iOS Terbaru**:
     - Chat: `imessage` (iOS 18), `imessage_glass` (iOS 26 Liquid Glass), `whatsapp`, `ig_dm`, `line`, `discord`, `tiktok_dm` - lengkap dengan fitur **Reply ke pesan**, **Reaction emoji**, **Voice Note bubble**, **Time Divider**, **Typing indicator**, dan **Unsent draft text** di kotak input bawah.
     - Social Post: `twitter` (lengkap dengan **Quote Post** dan **Threaded Replies / Komentar Netizen** di bawah tweet), `instagram` (carousel + `Liked by`), `tiktok`.
     - Mode Baru: **Lockscreen iOS (Jam + Stacked Notifications + Music Player)**, **IG Story / BeReal / Story Notes**, dan **7 Kertas Narasi** (termasuk `sticky`, `ruled`, `kraft`).
   - **Universal Top Notification Banner** (toggle pop-up notifikasi kaca iOS di bagian atas panel mana pun) & **Filter Efek Visual (`Normal`, `Flashback Sepia`, `Film Grain`)**.

**Verifikasi:**
Run: `cd frontend && flutter test test/classic_studio_reorder_test.dart && dart analyze lib/features/author/screens/classic_studio_screen.dart`

---

### Task C4: Upgrade Reader AU Klasik - Uncropped Adaptive Stream & Per-Panel Action Bar

**Files:**
- Modify: `web_app/app/read/[seriesId]/[episodeId]/page.tsx`
- Modify: `frontend/lib/features/reader/screens/reading_screen.dart`

**Cakupan Fitur:**
1. **Uncropped Panel Stream**:
   - Di Web (`web_app/app/read/[seriesId]/[episodeId]/page.tsx`), pastikan gambar panel maupun blok `ClassicAuRenderer` tidak terpotong paksa oleh `aspect-[9/16] overflow-hidden`, melainkan menggunakan tinggi adaptif (`w-full h-auto`) sehingga baik panel pendek (1 tweet) maupun panel panjang (percakapan penuh) tampil utuh seperti di `austories.com`.
2. **Per-Panel Action Bar (Bookmark, Share, & Komentar Spesifik Panel)**:
   - Di bawah setiap panel individual pada episode AU Klasik (Web & Mobile), tampilkan bar interaksi mini:
     - Nomor panel (`Panel #01`, `Panel #02`, dst.)
     - Tombol **Komentar Panel (`Komentari #01`)**: Membuka bagian komentar dengan pre-fill/tag `[Panel #01] ` sehingga pembaca bisa mengomentari panel tempat *plot twist* terjadi secara spesifik!
     - Tombol **Bookmark Panel**: Menyimpan nomor panel favorit pembaca di episode tersebut.
     - Tombol **Share Panel**: Menyalin tautan langsung ke panel tersebut (`?panel=3`).

**Verifikasi:**
Run: `cd web_app && npx tsc --noEmit` dan `cd frontend && flutter test`

