# AltVerse Studio v2 Implementation Plan (Adopsi Alur & Template Universeku v94)

> **For Agent Execution:** REQUIRED SUB-SKILL: Gunakan `executing-plans` atau `subagent-driven-development` saat mengeksekusi rencana ini tahap demi tahap. Deployment produksi tetap ditahan sampai ada instruksi eksplisit dari user.

**Goal:** Mengangkat pengalaman Author di AltVerse (Web Next.js + Mobile Flutter + Backend Go) agar setenang, seintuitif, dan sekaya template Universeku v94, sekaligus mempertahankan keunggulan eksklusif ekosistem AltVerse (AU Modern interaktif, AI Story Partner, platform baca, dan monetisasi).

**Architecture:** Seluruh perubahan dibangun secara additive dan backward-compatible pada tiga lapisan serentak: kontrak skema & validasi tunggal di `backend_golang/pkg/classic` beserta migrasi SQL bernomor (`000037`, `000038`), editor Web di `web_app/components/studio/classic` + `web_app/lib`, serta aplikasi Mobile Flutter di `frontend/lib/features/author/studio` agar fitur dan UI/UX Web serta Mobile selalu 100% selaras.

**Tech Stack:** Go 1.24 (Gin, GORM, PostgreSQL, Cloudflare R2), Next.js App Router (React, TypeScript, Tailwind CSS), Flutter (Dart 3, Provider, Screenshot/RepaintBoundary 1080px).

---

Lihat dokumen artefak interaktif utama atau jalankan tahap demi tahap sesuai urutan Fase 1 -> Fase 2 -> Fase 3:

1. **Fase 1 (Quick Wins UX & Ergonomi, Risiko Rendah):**
   - Task 1.1: Unifikasi Visual Classic Studio (hapus sisa `indigo-500`, aksen tunggal Warm Amber `#D97706`), Calm Header dengan status `Tersimpan` permanen + navigasi slide `<-` / `->`, dan sub-tab mobile.
   - Task 1.2: Menu `Tambah Slide` berkelompok per aplikasi (`WhatsApp`, `Instagram`, `X`, `Bumble`, `Chat Lainnya`, `Telepon/Email`, `Narasi/Layar Kunci`) + pencarian instan bilingual.
   - Task 1.3: Inline `+ Kontak baru` / `+ Grup baru` di komposer chat + tombol 1-klik `Sesuaikan semua chat di episode ini` mengikuti POV & alias kontak.
   - Task 1.4: Kontrol ukuran teks `A- | 100% | A+` (`fontScale: 0.80..1.35`) di bawah pratinjau slide + `Wallpaper bawaan WA` tingkat episode/seri.
   - Task 1.5: Tombol `Salin Judul + Sinopsis + Tautan` + preset ekspor `Instagram (4:5)` / `X` / `TikTok (9:16)` dengan penamaan file otomatis.

2. **Fase 2 (Template Hits Universeku v94 & Gaya Emoji iOS):**
   - Task 2.1: Registrasi skema & validator di `backend_golang/pkg/classic/schema.go` & `validate.go` untuk mode `dating`, `search`, dan 8 skin baru (`wa_status`, `bumble_swipe`, `bumble_match`, `bumble_chat`, `x_dm`, `x_dm_inbox`, `x_home`, `google_search`).
   - Task 2.2: `Status WhatsApp` disatukan di editor `Story` (`Story Instagram | Status WhatsApp`) + 6 preset latar (`Senja`, `Fajar`, `Malam`, `Laut`, `Mawar`, `Abu`).
   - Task 2.3: Kartu `Reply Story IG / Status WA` di dalam bubble chat WhatsApp, IG DM, dan iMessage (`storyReply`).
   - Task 2.4: Paket `Bumble` (`Swipe` dengan kemiringan kartu kiri/kanan + tombol aktif, `Match`, `Chat`).
   - Task 2.5: Paket `X` lengkap (`DM X`, `Daftar DM X`, `Home X`) & `Google Search`.
   - Task 2.6: Opsi gaya emoji iOS (`emojiStyle: "native" | "ios"`) menggunakan bundle aset lokal bebas CORS taint pada ekspor 1080px.

3. **Fase 3 (Ekosistem Skala Besar & Keamanan Karya):**
   - Task 3.1: Migrasi `000037_create_cnt_universes` (`cnt_universes`, `cnt_series.universe_id`, `cnt_series.pen_name`) + UI Universe Hub di Web & Flutter.
   - Task 3.2: Unified Cast lintas Classic Studio, Modern Studio, dan Universe (`000038_universe_cast_and_outline`) secara non-destruktif.
   - Task 3.3: Panel `Outline` ringan terhubung ke progres slide, `Tulis Cepat`, dan `Teman AI`.
   - Task 3.4: `Cadangkan (Ekspor JSON)` & `Pulihkan (Impor JSON)` karya dengan validasi keamanan penuh (`ValidateAndNormalizePanel`, `ValidateSafeMediaRef`, regenerasi `panel_uid`, transaksi DB atomik).
