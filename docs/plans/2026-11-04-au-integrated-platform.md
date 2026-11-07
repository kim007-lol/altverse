# AU Integrated Platform (Klasik & Modern) Implementation Plan

> **For Claude / Antigravity:** REQUIRED SUB-SKILL: Use `writing-plans` with `ponytail` (Level: ULTRA) to implement this plan task-by-task with the shortest working diff and zero fluff.

**Goal:** Menghadirkan platform AU terpadu yang mendukung 2 Format (AU Klasik & AU Modern Interaktif), sistem manajemen serial anti-bingung ("Series Hub"), pembuat naskah in-app (Block Assembler & Phone Wizard), tingkatan kreator (Free vs Author Pro), dan potongan penarikan dinamis (20% vs 0%).

**Architecture:** Modular Go backend (Clean Architecture di `internal/`), PostgreSQL JSONB untuk konfigurasi HP & adegan, dan pure native Flutter runtime berbasis Finite State Machine (FSM) tanpa WebView.

**Tech Stack:** Go (Gin, pgx, SQL), Flutter (Dart, Provider/Notifier, FSM), PostgreSQL 15, Redis.

---

## Ponytail ULTRA: Scope Cut & Anti-Bloat Mandate (Prinsip Pangkas)

1. **NO Node-Graph Spaghetti:** Alur AU Modern memakai **Linear Card Sequencer** (atas ke bawah), bukan flowchart bercabang 50 arah yang membingungkan author dan boros memori.
2. **NO Heavy WebView:** Simulasi HP dirender 100% menggunakan native Flutter widget (`PopPanel`, `AnimatedContainer`, `ListView.builder`). Tidak ada Chromium engine yang memakan 300MB RAM.
3. **NO Microservices Splitting:** Backend tetap Monolith Modular di Go. Modul AU Modern dibuat di package terisolasi di dalam `backend_golang/` tanpa menambah runtime server baru.
4. **Existing Code First:** Menggunakan ulang `PopPanel`, `AppTheme`, `ApiService`, `UploadLimits`, dan `MoneyRules`.

---

## Task 1: Database Migration & Schema Foundations (Backend)

**Files:**
- Create: `backend_golang/migrations/000021_add_au_types_and_creator_tiers.up.sql`
- Create: `backend_golang/migrations/000021_add_au_types_and_creator_tiers.down.sql`
- Modify: `backend_golang/models/series.go`
- Modify: `backend_golang/models/user.go`

**Step 1: Write Migration SQL**
- Tambah kolom di `cnt_series`: `au_type VARCHAR(20) DEFAULT 'classic'`, `phone_config JSONB NULL`.
- Tambah kolom di `usr_creators` / `usr_users`: `is_author_pro BOOLEAN DEFAULT FALSE`, `author_pro_expires_at TIMESTAMP NULL`.
- Buat tabel `cnt_modern_scenes` (id, series_id, episode_id, checkpoint_index, scene_order, trigger_type, action_type, payload JSONB).
- Buat tabel `cnt_characters` (id, series_id, name, handle, avatar_url, bubble_color).
- Buat index partial & GIN pada `cnt_series(phone_config)`.

**Step 2: Jalankan Migrasi & Verifikasi**
- Run: `cd backend_golang; migrate ...` atau execute via script database runner.
- Expected: Kolom dan tabel terbuat tanpa merusak data eksisting.

---

## Task 2: Author Pro Tier & Dynamic Withdrawal Fee (Backend & Frontend)

**Files:**
- Modify: `backend_golang/services/transaction_service.go`
- Modify: `backend_golang/controllers/wallet_controller.go` (atau file handler withdrawal terkait)
- Modify: `frontend/lib/core/utils/money_rules.dart`
- Modify: `frontend/lib/features/author/screens/withdrawal_screen.dart`

**Step 1: Backend Fee Logic**
- Free Author: Potongan 20% (`platformFeePercent = 20`).
- Author Pro (`is_author_pro == true` & belum expired): Potongan 0% (`platformFeePercent = 0`).

**Step 2: Frontend MoneyRules & UI**
- `MoneyRules.fromPayload` membaca `is_author_pro` dan `author_pro_fee_percent`.
- `WithdrawalScreen` menampilkan potongan 0% dengan badge hijau untuk Author Pro, dan potongan 20% + upsell banner untuk Free Author.

---

## Task 3: Author Series Hub & Format Gate (Frontend)

**Files:**
- Modify: `frontend/lib/features/author/screens/series_management_screen.dart`
- Modify: `frontend/lib/features/author/screens/create_series_screen.dart`

**Step 1: Format Gate di Create Series**
- Langkah awal menampilkan 2 kartu: `AU Klasik (Thread)` vs `AU Modern (Simulasi HP)`.
- Format terkunci saat serial disimpan.

**Step 2: Smart Series Hub Card**
- Menampilkan badge format `[AU Modern]` / `[AU Klasik]`.
- Tombol pintar otomatis: Jika ada draft, tampil `[Lanjutkan Draft Ep N]`. Jika sudah terbit, tampil `[+] Tulis Episode [N+1]`.
- Filter horizontal: `Semua`, `AU Modern`, `AU Klasik`.

---

## Task 4: In-App AU Klasik Builder (Canvas Block Assembler)

**Files:**
- Replace: `frontend/lib/features/author/screens/au_builder_placeholder_screen.dart` -> `classic_studio_screen.dart`
- Create: `frontend/lib/features/author/widgets/character_bank_sheet.dart`
- Create: `frontend/lib/features/author/widgets/block_tray_sheet.dart`
- Modify: `frontend/lib/features/author/screens/episode_management_screen.dart`

**Step 1: Character Bank**
- Sheet pendaftaran tokoh (Nama, handle `@username`, avatar, warna bubble).

**Step 2: Block Assembler Canvas**
- Kanvas vertikal yang mendukung 4 blok: Balon Chat (WA/iMessage), Tweet X (dengan QRT), Paragraf Narasi, Sisipan Foto.
- Drag-and-drop urutan blok & inline editing.
- Tetap menyediakan tombol `[Upload Gambar Cepat]` ke `page_editor_screen.dart` eksisting.

---

## Task 5: AU Modern Wizard Studio & In-App Test Rig (Frontend)

**Files:**
- Create: `frontend/lib/features/author/screens/modern_studio_screen.dart`
- Create: `frontend/lib/features/author/widgets/modern_phone_config_tab.dart`
- Create: `frontend/lib/features/author/widgets/modern_passcode_tab.dart`
- Create: `frontend/lib/features/author/widgets/modern_content_builder_tab.dart`
- Create: `frontend/lib/features/author/widgets/modern_script_sequencer_tab.dart`

**Step 1: 4-Tab Wizard**
- Tab 1: Wallpaper Lockscreen/Homescreen, jam cerita, status apps (Active, Semi, Dummy).
- Tab 2: Passcode PIN & Clue.
- Tab 3: Konten Instagram, Notes, Photos.
- Tab 4: Linear Script Sequencer (kartu adegan trigger -> aksi).

**Step 2: Free vs Pro Enforcement**
- Free Author dibatasi 15 adegan, 3 checkpoint, dan gembok pada upload rekaman suara telepon sendiri.
- Author Pro bebas tanpa batas.

**Step 3: Test Rig**
- Tombol `[Uji Coba HP]` dengan tombol bantuan percepat dialog dan lompat checkpoint.

---

## Task 6: AU Modern Runtime Engine (Reader Player)

**Files:**
- Create: `frontend/lib/features/reader/screens/modern_player_screen.dart`
- Create: `frontend/lib/features/reader/widgets/modern_phone_frame.dart`
- Create: `frontend/lib/features/reader/widgets/modern_lockscreen_view.dart`
- Create: `frontend/lib/features/reader/widgets/modern_homescreen_view.dart`
- Create: `frontend/lib/features/reader/widgets/modern_messages_app_view.dart`
- Create: `frontend/lib/features/reader/widgets/modern_call_overlay.dart`
- Create: `frontend/lib/features/reader/controllers/modern_engine_controller.dart`

**Step 1: Finite State Machine**
- Controller FSM: `LockscreenLocked` -> `PasscodeVerifying` -> `Homescreen` -> `SubApp` -> `Call` -> `Ending`.

**Step 2: Guided Typing & Call Sound**
- Messages dengan keyboard virtual auto-typing saat tombol spasi/layar di-tap.
- Overlay panggilan masuk telepon dengan dering dan transkrip dialog berjalan.
- Disposable memory lifecycle (anti-OOM).

---

## Task 7: Reader Discovery & Copywriting Batch Fix

**Files:**
- Modify: `frontend/lib/features/reader/screens/discover_screen.dart`
- Modify: `frontend/lib/features/auth/screens/onboarding_screen.dart`
- Test: `test/ui_qa_test.dart`

**Step 1: Discover Filter & Badges**
- Tambah pill filter: `Semua`, `AU Modern`, `AU Klasik`.
- Badge tegas pada `AuCard`.

**Step 2: Onboarding Copywriting Cleanup**
- Di `onboarding_screen.dart:264`: Hapus kata "Webtoon", ganti "Ribuan Cerita AU & Webtoon" menjadi `"Jelajahi Beragam Semesta AU"`.

**Step 3: Quality Gate Verification**
- Jalankan `dart analyze lib` (harus 0 issue).
- Jalankan `flutter test test/ui_qa_test.dart` (Zero Emoji Rule passed).

