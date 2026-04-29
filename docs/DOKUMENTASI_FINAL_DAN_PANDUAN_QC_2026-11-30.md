# Dokumentasi Final AltVerse: Daftar Pekerjaan, Arsitektur Fitur & Alur, serta Panduan QC

**Tanggal Rilis & Pembaruan:** 30 November 2026 (WIB)  
**Versi Produksi Aktif (`server-muse` / `/opt/altverse`):**
- Backend API (`https://api.altverse.web.id`): `altverse-api:2026.11.30.2` (rollback: `rollback-20261130-2`)
- Web App (`https://altverse.web.id`): `altverse-web:2026.11.30.2` (rollback: `rollback-20261130-2`)
- Web Admin (`https://admin.altverse.web.id`): `altverse-admin:2026.11.30.2` (rollback: `rollback-20261130-2`)
- Mobile Android (`frontend/`): Build APK release terverifikasi lokal (`frontend/build/app/outputs/flutter-apk/app-release.apk`, 76,5 MB)

---

## 1. Ringkasan Semua Pekerjaan yang Sudah Diselesaikan

### 1.1 Perbaikan Bilingual (EN/ID), UI Profil, Badge, & Sistem Tiering
- Menyelaraskan standar dua bahasa (**English default** dan **Bahasa Indonesia**) di Backend Go ([pkg/l10n](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/pkg/l10n/catalog.go)), Web App ([web_app/lib/i18n](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/i18n)), dan Flutter Mobile ([frontend/lib/core/l10n](file:///c:/Users/zoan/Documents/development/test/altverse/frontend/lib/core/l10n)).
- Memperbaiki bug di mana nama/deskripsi Achievement, Badge, notifikasi, riwayat transaksi, dan syarat tier sebelumnya tetap berbahasa Indonesia meskipun bahasa aktif adalah English.
- Menyatukan engine kategori & tiering Badge serta Author Tier di [badge_tier.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/services/badge_tier.go) dan visualisasinya di [badge-tier-visuals.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/badge-tier-visuals.ts).
- Merapikan tata letak kartu profil Reader, profil publik Reader (`/u/[userId]`), dan profil publik Author (`/author-profile/[id]`) agar responsif dan tidak terpotong di layar mobile maupun desktop.

### 1.2 Fitur Banner Profil Gaya TikTok (Reader & Author)
- Membangun sistem banner latar belakang profil gaya TikTok (full-bleed hero dengan gradasi keterbacaan teks, avatar, badge, serta tombol ubah/hapus banner) untuk **Reader** dan **Author** secara terpisah di Web ([profile-banner-hero.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/components/shared/profile-banner-hero.tsx)) dan Flutter ([tiktok_profile_banner_header.dart](file:///c:/Users/zoan/Documents/development/test/altverse/frontend/lib/features/shared/widgets/tiktok_profile_banner_header.dart)).
- Menerapkan aturan akses (eligibility gate) yang ditegakkan di backend ([badge_tier.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/services/badge_tier.go#L201-L229), [profile_controller.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/controllers/reader/profile_controller.go)) dan UI:
  - **Reader:** terbuka mulai **Level 5** (`ReaderBannerMinLevel = 5`).
  - **Author:** terbuka jika memenuhi salah satu kondisi: **Author Tier Silver atau lebih tinggi** ATAU memiliki langganan **Author Pro aktif**.
- Menyediakan endpoint `POST /api/v1/user/profile/banner`, `DELETE /api/v1/user/profile/banner`, `POST /api/v1/author/banner`, dan `DELETE /api/v1/author/banner` dengan penyimpanan ke R2 dan teruji otomatis ([profile_banner_test.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/controllers/reader/profile_banner_test.go), [profile_banner_e2e_test.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/controllers/reader/profile_banner_e2e_test.go)).

### 1.3 Perbaikan E2E Live Studio, AI Story Partner, & Flutter Mobile
- **Panel Comments Bug Fix:** Menghapus kolom `is_author_pro` yang tidak ada pada query `ListPanelComments` & `FindPanelCommentByID` di [classic_reader_repository.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/repositories/classic_reader_repository.go) + menambah test [classic_reader_repository_test.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/repositories/classic_reader_repository_test.go).
- **AI Output Limit & Validasi Anchor Modern:**
  - Menaikkan default `AIMaxOutputTokens` dari `6000` ke `12000` di [platformsettings.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/pkg/platformsettings/platformsettings.go#L111), [ai_routing_service.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/services/ai_routing_service.go#L176), dan seluruh 5 baris `ai_provider_configs` di DB produksi agar respons JSON AI tidak terpotong (`incomplete_output`).
  - Menambahkan validasi anchor sejak awal (`validateAIModernAnchor`) di [ai_prompt.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/services/ai_prompt.go) & [ai_jobs.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/services/ai_jobs.go) + panduan prompt saat cast kosong (`me`/`them`) + test di [ai_studio_validation_test.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/services/ai_studio_validation_test.go).
- **Perbaikan Flutter Mobile:** Perbaikan keterbacaan & layout di Modern Studio, Modern Canonical Phone Player, dan Modern Editors (`modern_studio_screen.dart`, `modern_canonical_phone_player.dart`, `modern_editors.dart`) dengan 38/38 widget test lulus dan verifikasi live di emulator MuMu.

### 1.4 Penutupan Temuan QC-AUDIT-11 (`2026.11.30.2`)
- **Q11-01 (`/author/wallet` 404):** Ditambahkan alias API `GET /api/v1/author/wallet` di [api.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/routes/api.go#L393-L396) dan halaman redirect ke `/wallet` di [web_app/app/author/wallet/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/author/wallet/page.tsx).
- **Q11-02 (`royalty_percent`):** Diverifikasi di kode dan live API bahwa nilainya tetap **`100`** (bukan 10), dengan fee penarikan `20%` untuk Author Free dan `0%` untuk Author Pro.
- **Q11-03 (`/series` 404):** Ditambahkan halaman redirect `307` dari `/series` ke `/search` di [web_app/app/series/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/series/page.tsx).
- **Q11-04 (Duplikat slide Classic Studio hilang):** Dipulihkan tombol **Duplikat slide** pada setiap kartu di Slide Grid ([ClassicDeretanSlideView.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/components/studio/classic/ClassicDeretanSlideView.tsx#L422-L448)) dan pada toolbar Slide Editor ([ClassicStudioWorkspace.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/components/studio/classic/ClassicStudioWorkspace.tsx#L2305-L2432)).
- **Q11-05 (Dasbor author tampil 0):** [author/dashboard/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/author/dashboard/page.tsx#L68-L142) kini selalu fetch `forceRefresh: true` dengan fallback sinkron dari `seriesList`, dan [author/series/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/author/series/page.tsx#L305-L360) langsung memanggil `invalidateApiCache("author/dashboard")` saat create/edit/publish/delete.
- **Q11-06 (Error publish konfigurasi HP tidak sebut field):** [document.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/pkg/modernau/document.go#L59-L90) dan [validate.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/pkg/modernau/validate.go#L218-L250) kini menormalisasi bentuk minimal yang wajar, menyebut field spesifik saat gagal unmarshal (`describeUnmarshalError`), dan memvalidasi bentuk `PhoneDoc` sejak simpan draf (`ValidateDraft`).
- **Q11-07 / Q10-06 (Klik Submit bukti tanpa file menutup modal QRIS):** Akar bug berasal dari event `cancel` `<input type="file">` yang bubble ke `<dialog onCancel>`. Diperbaiki di [qris-payment-modal.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/components/shared/qris-payment-modal.tsx#L145-L266) (dan guard serupa dipasang di [ai-story-partner.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/components/studio/ai/ai-story-partner.tsx#L207)) serta menampilkan pesan validasi inline bila berkas belum dipilih.
- **Q10-25 (`source_url` menerima `http://` & domain internal):** Diperketat di backend ([series_service.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/services/series_service.go#L268-L310)) dan frontend ([author/series/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/author/series/page.tsx#L230-L300)) agar wajib `https://` publik dan menolak `http://`, `localhost`, IP privat, serta `*.altverse.web.id`.
- **Bonus QC-11:**
  - Preview bukti QRIS di Admin Finance ([web_admin/app/dashboard/finance/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_admin/app/dashboard/finance/page.tsx#L85-L154)) kini mendukung klik-zoom lightbox layar penuh + buka gambar terautentikasi di tab baru.
  - Pencarian katalog `/api/v1/series` dan `/api/v1/reader/search` ([discover_controller.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/controllers/reader/discover_controller.go#L238-L250)) kini mendukung baik `?search=` maupun `?q=`.

### 1.5 Pembersihan Data Dummy & Testing di Database Produksi
- Dihapus secara atomik: **28 akun uji/dummy** (`kim-qc11d@example.com`, `kim-qc11r@example.com`, 24 akun `@altverse.test`, 2 akun soft-deleted lama), **28 seri uji**, **35 episode uji**, **3 order QRIS uji** (termasuk `AU-689f33c2-1795944944` Rp15.000), **1 transaksi koin uji**, dan **47 log AI uji**.
- Redis cache (`altverse-redis`) di-flush agar leaderboard, FYP, dan statistik langsung bersih.
- **Data asli utuh:** 13 akun asli (termasuk `admin@gmail.com` dan 12 user nyata), karya asli (`Kucing`, `Sebelum Aku Pulang`, `Somewhere Between Us`, `A story`), Total Revenue Admin kembali ke **Rp0**, dan Leaderboard Season 1 hanya berisi user nyata.

---

## 2. Daftar Fitur Lengkap & Alur Sistem AltVerse

```mermaid
flowchart LR
    Guest["Tamu (Guest)"] --> Explore["Home / Explore (/search)"]
    Explore --> ReadFree["Baca Episode Gratis (Classic / Modern / External)"]
    Guest --> Auth["Login / Register / Google OAuth"]
    Auth --> Reader["Mode Reader"]
    Auth --> Author["Mode Author"]

    Reader --> Social["Like, Bookmark, Collection, Follow, Komentar"]
    Reader --> Gam["XP, Level, Misi, Badge, Leaderboard, Banner Lv.5+"]
    Reader --> Wallet["Wallet & Top-Up QRIS -> Unlock Episode / Tip Author"]

    Author --> Classic["AU Classic Studio (Slide Grid, Editor, Quick Script, Render 1080px, ZIP/PDF)"]
    Author --> Modern["AU Modern Studio (Phone Config, PIN, Flow Scenes, Test Rig, External Link)"]
    Author --> AI["AI Story Partner (Memory, Recap, Chat, Blueprint, Proposal, Apply/Undo)"]
    Author --> Monetize["Author Pro (QRIS) & Penarikan Dana (Withdrawals)"]

    Wallet --> AdminFin["Admin Finance (Verifikasi Bukti QRIS -> Kredit Koin / Aktifkan Pro)"]
    Monetize --> AdminFin
    Author --> AdminMod["Admin Moderation (External Link Review, Reports, Content, Users)"]
```

### 2.1 Autentikasi, Peran (Multi-Role), & Keamanan Sesi
- **Alur:**
  1. Pengunjung tanpa login (**Guest**) dapat membuka Beranda (`/`), Explore (`/search`, `/series` redirect ke `/search`), halaman detail seri (`/series/[id]`), membaca episode gratis (Classic, Modern, maupun External Link yang disetujui), serta mencoba Classic Playground (`/classic-playground`).
  2. Login/Register memakai email + password atau Google Sign-In (`GET /api/v1/auth/google/config`). Backend menerbitkan JWT Access Token (1 jam) + Refresh Token (disimpan di DB & cookie HttpOnly via BFF Web App).
  3. **Switch Role (`POST /api/v1/auth/switch-role`):** Pengguna dapat beralih antara mode **Reader** dan **Author** dari menu profil. Saat mode Reader aktif, akses ke rute `/author/*` otomatis dialihkan ke beranda (`/?notice=author-required`).
  4. **Revokasi Sesi:** Logout mencabut token secara server-side; penghapusan akun (`/delete-account`) menjalankan soft-delete & anonimisasi email.

### 2.2 Sistem Bahasa (Bilingual EN / ID)
- **Alur:**
  1. Bahasa default platform adalah **English (`en`)**, dengan opsi **Bahasa Indonesia (`id`)** melalui pemilih bahasa di header/pengaturan.
  2. Pilihan bahasa dikirim ke API melalui header `Accept-Language` dan disimpan pada preferensi profil user (`PUT /api/v1/user/profile`).
  3. Backend (`pkg/l10n`), Web App (`useTranslation`), dan Mobile menerjemahkan UI, pesan error/validasi, nama & deskripsi badge/achievement, syarat tier, serta deskripsi transaksi dompet secara sinkron.

### 2.3 Profil Publik, Banner Gaya TikTok, Gamifikasi, Badge, & Author Tiering
- **Profil Terpisah per Peran:**
  - Profil Reader publik (`/u/[userId]`) menampilkan banner Reader, avatar, level & julukan Reader, XP, statistik baca/follow/bookmark, daftar kreator diikuti, dan **Achievements & Badges** (termasuk badge yang di-pin).
  - Profil Author publik (`/author-profile/[id]`) menampilkan banner Author, avatar, **Author Tier**, lencana **Author Pro** (bila aktif), jumlah follower/seri/views, tombol Follow/Tip (untuk Reader), dan katalog karya terbit.
- **Aturan Unlock Banner Profil:**
  - **Reader:** Minimal **Level 5** (dihitung dari `max(stored_level, CalculateLevel(exp_points))`). Jika belum mencapai Level 5, tombol upload menampilkan status terkunci + info syarat Level 5.
  - **Author:** Memenuhi salah satu: **Author Tier >= Silver** ATAU **Author Pro aktif**. Jika masih Bronze dan bukan Pro, upload banner Author diblokir backend (403) dan menampilkan info syarat di UI.
- **Sistem Badge & Tiering:**
  - **Kategori Badge:** `reader`, `author`, `supporter` (milestone permanen dan turnamen musiman).
  - **Tingkatan Badge:** `bronze` (1) -> `silver` (2) -> `gold` (3) -> `legendary` (4). Pengguna bisa mem-pin badge favoritnya (`POST /api/v1/users/badges/:id/pin`).
  - **Author Tiering (otomatis dievaluasi backend):**
    - **Bronze:** default kreator baru.
    - **Silver:** >= 100 followers & >= 5 episode terbit.
    - **Gold:** >= 1.000 followers & >= 50.000 total views.
    - **Diamond:** >= 5.000 followers & >= 200.000 total views.
    - **Popular:** >= 10.000 followers & >= 1 seri berstatus `completed`.

### 2.4 AU Classic Studio & Reader Carousel
- **Alur Pembuatan (Author):**
  1. Buat seri bertipe `classic` di `/author/series` (opsional `source_url` wajib `https://` publik non-AltVerse) lalu buat episode di `/author/series/[id]/episodes`.
  2. Buka Classic Studio (`/author/episodes/[id]/classic-studio`) yang memiliki 4 tab utama:
     - **Slide Grid (`Deretan Slide`):** melihat seluruh thumbnail slide, target jumlah slide, pindah kelebihan ke episode berikutnya (`Move Overflow`), pilih banyak untuk hapus/ekspor, **Duplikat slide**, Hapus slide, Salin gambar, Ekspor PNG/ZIP/PDF, dan Share ke X (otomatis dibagi per 4 gambar per post).
     - **Profile & POV:** kelola daftar karakter (cast), avatar, alias kontak, dan POV utama.
     - **Quick Script (`Tulis Cepat`):** tulis narasi & dialog (`Nama: pesan`, pemisah `---`), otomatis diubah menjadi slide chat/narasi dengan Auto-Split.
     - **Slide Editor:** edit pesan, reply, foto, skin (WhatsApp, iMessage Glass, IG DM, LINE, Telegram, Discord, Post X/IG/Threads/TikTok, Narasi, Lockscreen, Call, Cover, Story, Profile, Live, Inbox), serta tombol **Duplikat slide** di toolbar.
  3. Klik **Simpan & Render** -> backend menyinkronkan panel & merender/mengunggah slide 1080px ke R2.
  4. Klik **Publish** episode, lalu **Publish** seri agar muncul di katalog publik.
- **Playground (`/classic-playground`):** Tamu atau user bisa menyusun draf Classic lokal di browser, lalu saat login mengimpor draf ke seri baru atau seri/episode existing (episode yang sudah berisi slide dilindungi agar tidak tertimpa).
- **Alur Pembacaan (Reader):** Carousel 1080px dengan navigasi geser/tombol, zoom, bookmark per panel, komentar per panel (`classic_panel_comments`), share deep-link `?panel=<uid>`, dan fallback gambar otomatis.

### 2.5 AU Modern Studio & Interactive Phone Player
- **Alur Pembuatan (Author):**
  1. Buat seri bertipe `modern` dan episode baru. Pilih sumber:
     - **Native Modern Studio (`/author/episodes/[id]/modern-studio`):** atur perangkat (`frame` iPhone/Android, tema light/dark, jam mulai, PIN lockscreen + petunjuk, home screen apps/dock/widgets, karakter pemilik & lawan bicara), lalu susun alur adegan (`chat`, `choice`, `reply_choices`, `call`, `facetime`, `send_photo`, `photo`, `post_on_x`, `write_note`, `note_unlock`, `open_instagram`, `mail`, `youtube`, `shopee`, `bank`, `narasi`, `blackout`, `ending`).
     - **External Link:** ajukan URL HTTPS eksternal (embed simulasi ponsel pihak ketiga) yang masuk antrean moderasi admin (`external_review_status`: `pending` -> `approved`/`rejected`).
  2. **Batas Paket Author Free vs Pro:** Free dibatasi maksimal **3 episode** per seri Modern dan **15 adegan** per episode; Author Pro tidak dibatasi.
  3. **Test Rig:** Author dapat mensimulasikan alur HP secara interaktif (termasuk semua cabang pilihan sampai ending) sebelum menerbitkan.
  4. **Validasi Simpan & Publish:** Format dokumen v2 divalidasi sejak simpan draf (`PUT /modern-studio`) dengan pesan error yang menyebut field spesifik, lalu dikunci menjadi snapshot immutable `modern_published` saat **Publish**.
- **Alur Pembacaan (Reader):** Simulasi ponsel interaktif lengkap dengan lockscreen + verifikasi PIN (`POST /verify-passcode` dengan rate-limit anti brute-force), aplikasi chat/panggilan/catatan/medsos, keyboard balasan pilihan (mendukung keyboard fisik maupun layar), dan sinkronisasi progres lintas perangkat (`GET/PUT /au-progress`) serta pemulihan progres tamu setelah reload.

### 2.6 AI Story Partner (Classic & Modern Studio)
- **Alur Kerja AI yang Aman (Draft-Only, Tidak Pernah Auto-Publish):**
  1. **Series Memory (`Ingatan seri`):** Author menyimpan Story Bible (premis, nada, aturan dunia, catatan paten, karakter, konflik terbuka) yang dibaca AI tanpa boleh diubah sepihak.
  2. **Episode Recap & Vision Digest:** Untuk episode lanjutan/foto/eksternal, author bisa mengisi ringkasan manual, menjawab 3 pertanyaan pemandu, atau memindai hingga 5 screenshot/halaman episode (`POST /ai/digest`) lalu mengonfirmasi ringkasan.
  3. **Diskusi / Brainstorm (`POST /ai/chat`):** Author memilih tujuan (*Cari ide*, *Lanjutkan cerita*, *Rencanakan episode*, *Poles slide/adegan*).
  4. **Blueprint (`PUT /ai/blueprint`):** AI menghasilkan rencana per bagian (*beats*) yang dapat diedit, diurutkan ulang, disimpan, lalu **Disetujui** oleh author.
  5. **Generate Proposal (`POST /ai/prepare` / `inline-assist`):** AI menghasilkan pratinjau draf adegan/slide di luar kanvas (draf utama belum berubah). Untuk Modern mode `append`, author wajib memilih adegan sambungan (`anchor_scene_id`) dan cabang jika adegan tersebut bertipe choice.
  6. **Review -> Apply -> Undo (`POST /ai/apply`, `POST /ai/undo`):** Author mencentang konfirmasi peninjauan lalu menerapkan proposal ke draf. Jika belum diedit manual, perubahan AI terakhir dapat dibatalkan 1 klik lewat **Undo**.
- **Kuota Harian (reset 00:00 WIB):**
  - **Author Free:** 25 chat, 3 apply, 5 digest per hari.
  - **Author Pro:** 250 chat, 35 apply, 50 digest per hari.
  - Job yang gagal (`provider_timeout`, `invalid_output`, dll.) **tidak memotong kuota** dan tidak mengubah draf.

### 2.7 Dompet, QRIS Manual, Monetisasi, Author Pro, & Penarikan Dana
- **Aturan Ekonomi Platform (Kanonik):**
  - Royalti Author saat episode berbayar di-unlock: **100%** koin masuk saldo author.
  - Kurs pencairan: **1 koin = Rp80**.
  - Minimum penarikan: **1.000 koin (Rp80.000)**.
  - Biaya platform (potongan saat penarikan): **20%** untuk Author Free, **0%** untuk Author Pro.
  - Batas tip harian: **20 tip/hari**.
- **Paket Top-Up Koin:** `pkg_100` (100 koin, Rp15.000), `pkg_300` (300+30, Rp42.000), `pkg_500` (500+75, Rp65.000), `pkg_1000` (1000+200, Rp120.000), `pkg_2500` (2500+600, Rp275.000).
- **Paket Author Pro:** `pro_1m` (30 hari, Rp29.000), `pro_3m` (90 hari, Rp75.000), `pro_12m` (365 hari, Rp249.000), `pro_lifetime` (Selamanya, Rp499.000).
- **Alur QRIS Manual End-to-End:**
  1. User memilih paket di `/wallet` (atau `/author/pro`) -> konfirmasi -> backend membuat order `PENDING` berdurasi 24 jam.
  2. Modal QRIS menampilkan QR dinamis, merchant `himstore`, NMID `ID1026562324149`, hitung mundur 24 jam, dan tombol Download QRIS.
  3. User memilih foto bukti transfer (JPG/PNG/WebP maks 5 MB) lalu klik **Submit transfer proof** (jika belum memilih foto, tampil pesan error inline dan modal tetap terbuka).
  4. Admin meninjau bukti di `admin.altverse.web.id/dashboard/finance` (bisa klik zoom layar penuh atau buka tab baru), lalu klik **Approve** atau **Reject**.
  5. Saat **Approve**, saldo koin langsung bertambah (atau status Author Pro langsung aktif), transaksi tercatat di mutasi koin, notifikasi terkirim ke user, dan metrik revenue admin langsung terbarui tanpa reload.

### 2.8 Panel Admin (`https://admin.altverse.web.id`)
- **Dashboard (`/dashboard`):** Ringkasan Total Users, Authors, Series, Episodes, Total Revenue, Pending Withdrawals, dan Pending Reports.
- **Users (`/dashboard/users`):** Cari user, lihat detail, ban sementara/permanen, beri Author Pro manual, dan hapus akun.
- **Content (`/dashboard/content`):** Moderasi seri/episode serta tab peninjauan tautan eksternal (`external_link`: approve/reject/suspend).
- **Finance (`/dashboard/finance`):** Verifikasi antrean QRIS Top-Up & Author Pro, preview + zoom bukti transfer, grafik Daily Revenue, Top Author Earners, dan Top Spenders.
- **Withdrawals (`/dashboard/withdrawals`):** Proses pengajuan pencairan dana author (approve/reject).
- **Reports (`/dashboard/reports`):** Antrean laporan pengguna (`pending`/`resolved`/`dismissed`) dengan aksi langsung: Resolve Saja, Dismiss, Hapus Konten/Takedown, atau Ban Pelaku & Hapus.
- **Seasons (`/dashboard/seasons`):** Kelola Season leaderboard, hadiah musim, dan rollover.
- **Settings (`/dashboard/settings`):** Pengaturan platform (kurs koin, fee, batas media, paket koin/Pro, domain eksternal, kuota AI) dan **Provider & Rotasi API Key AI** (terenkripsi AES-GCM, round-robin, probe test, status kesehatan key).
- **Broadcast (`/dashboard/broadcast`) & Audit Log (`/dashboard/audit`):** Pengumuman massal ke user dan jejak audit seluruh tindakan admin.

---

## 3. Panduan & Checklist QC End-to-End (Langkah demi Langkah)

> **Aturan Penting Sebelum Mulai QC di Produksi:**
> 1. Gunakan akun uji khusus yang mudah dikenali (mis. email berakhiran `@altverse.test` atau prefix `[QC]`) agar mudah dibersihkan kembali setelah selesai.
> 2. **Jangan pernah** meninggalkan order QRIS palsu berstatus `Approved`, komentar uji, atau seri uji yang ter-publish di produksi setelah QC selesai.

### Fase A: Smoke Check & Rute Kritis (Guest)
- [ ] Buka `https://api.altverse.web.id/health` -> pastikan `200 {"status":"ok"}`.
- [ ] Buka `https://altverse.web.id` -> halaman Home termuat bersih, tanpa seri uji/dummy.
- [ ] Buka `https://altverse.web.id/series` -> otomatis redirect (`307`) ke `/search` (tidak lagi 404).
- [ ] Di `/search`, cari `"Kucing"` -> seri `Kucing` muncul. Uji juga API `GET /api/v1/series?q=kucing` dan `?search=kucing` -> keduanya mengembalikan `Kucing`.
- [ ] Buka `/classic-playground` sebagai tamu -> buat 1 slide, reload halaman -> draf lokal masih bertahan.

### Fase B: Bilingual (EN & ID), Profil, Badge, Tier, & TikTok Banner
- [ ] Login sebagai Reader, ganti bahasa ke **English (`en`)** lalu cek:
  - Halaman `/badges`, `/missions`, `/wallet`, `/profile`, dan profil publik `/u/[userId]`.
  - Pastikan **semua** judul & deskripsi Achievement/Badge, syarat tier, serta riwayat mutasi tampil dalam bahasa Inggris (tidak bocor teks Indonesia).
- [ ] Ganti bahasa ke **Bahasa Indonesia (`id`)** -> pastikan seluruh teks yang sama berubah ke Bahasa Indonesia secara konsisten.
- [ ] Uji **Banner Profil Gaya TikTok**:
  - **Reader Level < 5:** buka `/profile` -> opsi custom banner menampilkan status terkunci dengan info syarat **Level 5** (upload ditolak jika dicoba via API).
  - **Reader Level >= 5:** upload foto banner -> tampil penuh di header profil pribadi & profil publik `/u/[userId]`, lalu uji tombol hapus banner -> kembali ke default.
  - **Author Bronze (non-Pro):** buka profil/dasbor Author -> upload banner terkunci dengan info syarat **Silver Tier atau Author Pro**.
  - **Author Silver+ atau Author Pro aktif:** upload foto banner Author -> tampil penuh di `/author-profile/[id]` dan `/author/dashboard`, teks nama/tier tetap terbaca kontras di atas gradasi, lalu uji hapus banner.

### Fase C: Author Dashboard, Validasi Series, & Rute Wallet
- [ ] Beralih ke mode **Author**.
- [ ] Buka `https://altverse.web.id/author/wallet` -> otomatis mengarah ke `/wallet` (tidak lagi 404). Uji juga `GET /api/v1/author/wallet` dengan token author -> `200 OK` dengan `royalty_percent: 100`.
- [ ] Buka `/author/series`, klik buat seri baru, lalu uji field **Wattpad / Story Reference Link (`source_url`)**:
  - Masukkan `http://example.com` -> **ditolak** (wajib HTTPS).
  - Masukkan `https://admin.altverse.web.id/x` atau `https://altverse.web.id/test` -> **ditolak** (domain internal AltVerse).
  - Masukkan `https://www.wattpad.com/story/12345` -> **diterima**.
- [ ] Setelah membuat 1 seri (status Draft) dan 1 episode, langsung buka `/author/dashboard` -> pastikan KPI **Total Series** dan **Total Episodes** langsung menampilkan angka aktual (tidak tertinggal di `0`).
- [ ] Uji proteksi role: beralih kembali ke mode **Reader**, lalu coba buka `/author/dashboard` dan `/author/series` -> harus dialihkan ke `/?notice=author-required`.

### Fase D: AU Classic Studio (Termasuk Retest Duplikat Slide Q11-04 / Q10-02)
- [ ] Buat seri Classic + Episode 1, buka Classic Studio.
- [ ] Tambahkan 2 karakter di tab **Profile & POV**.
- [ ] Buat 2 slide chat berbeda skin (mis. WhatsApp & iMessage) atau lewat **Quick Script**.
- [ ] Di tab **Slide Grid (`Deretan Slide`)**:
  - Klik ikon **Duplikat slide** (ikon Copy di pojok kanan atas kartu slide) pada Slide 1 -> slide terduplikasi menjadi Slide 2 dengan isi sama.
  - Pindah ke tab **Slide Editor** -> cek juga tombol **Duplikat slide** di toolbar atas bekerja.
- [ ] Klik **Simpan & Render** -> pastikan muncul status tersimpan & ter-render tanpa gagal simpan berulang. Reload halaman -> slide hasil duplikasi tetap utuh.
- [ ] Uji **Export ZIP** -> file ZIP terunduh berisi seluruh slide.
- [ ] Uji **Playground Import** -> simpan draf di `/classic-playground`, buka `/author/series` -> pilih target seri & buat episode baru (episode yang sudah terisi slide tidak boleh tertimpa).
- [ ] **Publish** episode & seri -> buka sebagai Reader -> baca carousel, uji zoom, bookmark panel, dan kirim komentar panel (pastikan tidak ada error 500).

### Fase E: AU Modern Studio, Validasi Publish, & Reader Phone Player
- [ ] Buat seri Modern + Episode 1, buka Modern Studio.
- [ ] Atur HP: PIN `1234`, petunjuk PIN, jam mulai `20:00`, tema Dark, karakter Owner & lawan bicara.
- [ ] Susun minimal 6 adegan: `chat`, `choice` (2 cabang), `call` (transkrip 3 baris), `narasi`, `note_unlock`, `blackout`, dan `ending`.
- [ ] Uji **Test Rig** di semua cabang pilihan sampai ke `ending`.
- [ ] Uji API validasi (opsional untuk QA API): kirim `PUT /modern-studio` dengan `device.home_screen: ["whatsapp"]` (salah tipe array isi) -> harus langsung ditolak `422` dengan pesan yang menyebut `home_screen` (tidak lolos simpan 200 lalu gagal samar saat publish).
- [ ] **Publish** episode & seri -> uji batas Free (episode ke-4 ditolak; simpan 16 adegan ditolak tanpa menulis parsial).
- [ ] Buka sebagai **Tamu** lalu sebagai **Reader Login**:
  - Masukkan PIN `1234`, baca sampai pilihan, ketik balasan dengan keyboard biasa -> tombol kirim aktif.
  - Reload di tengah cerita -> masukkan PIN -> progres pulih di titik pilihan.
  - Selesaikan sampai ending -> cek counter **Views** seri bertambah.
  - Uji interaksi sosial: Like toggle, Bookmark (bertahan setelah reload), Follow/Unfollow author, dan Komentar episode.

### Fase F: AI Story Partner (Classic & Modern)
- [ ] Di Modern Studio & Classic Studio, buka **AI Story Partner**:
  - Isi & simpan **Series Memory (`Ingatan seri`)** -> reload -> catatan tetap tersimpan.
  - Di tab **Diskusi**, kirim prompt *Cari ide* -> balasan AI + quick chips muncul, kuota diskusi berkurang 1.
  - Pilih tujuan *Rencanakan episode* -> blueprint muncul di tab **Rencana episode** -> edit 1 bagian -> klik **Simpan rencana** -> klik **Setujui rencana**.
  - Klik **Buat draf untuk ditinjau** (di Modern mode `append`, pastikan memilih adegan sambungan) -> proposal muncul di panel tinjau (kanvas utama belum berubah).
  - Centang konfirmasi peninjauan -> klik **Terapkan usulan ke draf** -> adegan/slide masuk ke kanvas.
  - Uji tombol **Batalkan perubahan AI terakhir (Undo)** -> draf kembali ke kondisi sebelum Apply.
  - Uji batal memilih file di dialog screenshot AI -> pastikan dialog AI **tidak** ikut tertutup.

### Fase G: Wallet, Modal QRIS (Retest Q11-07), & Panel Admin
- [ ] Login sebagai Reader, buka `/wallet`, pilih paket `Starter Pack` (100 koin, Rp15.000) -> lanjut ke modal QRIS.
- [ ] Verifikasi di modal QRIS:
  - Merchant `himstore`, NMID `ID1026562324149`, hitung mundur 24 jam berjalan, dan tombol **Download QRIS** mengunduh gambar QR.
  - **Uji Q11-07:** Klik **Submit transfer proof** TANPA memilih file -> modal **TIDAK tertutup** dan muncul pesan error validasi inline berwarna merah.
  - Buka pemilih file lalu klik **Cancel** -> modal **TIDAK tertutup**.
  - Pilih gambar bukti transfer valid -> preview foto tampil -> klik **Submit transfer proof** -> toast sukses tampil, status order jadi `PENDING (Proof submitted)`, tombol berubah jadi `Replace transfer proof`, saldo koin tetap `0`.
- [ ] Login ke `https://admin.altverse.web.id`:
  - Cek **Dashboard**: angka user, seri, revenue, pending reports akurat.
  - Buka **Finance**: klik **Lihat Foto TF** pada order uji -> klik gambar untuk menguji **Zoom layar penuh (lightbox)** dan link **Buka di tab baru**.
  - Klik **Approve** -> dialog menutup otomatis, antrean pending kosong, kartu Total Revenue langsung bertambah tanpa reload manual.
  - Cek kembali `/wallet` user Reader -> saldo bertambah +100 koin dan muncul di riwayat mutasi.
  - Buka **Settings -> Provider & Rotasi API Key**: pastikan provider aktif, key siap dipilih, dan statistik pemakaian tampil.
  - Buka **Reports**: pastikan filter `Pending`, `Resolved`, `Dismissed`, `All` bekerja tanpa error.

### Fase H: Mobile Android (APK)
- [ ] Install APK terbaru di perangkat fisik atau emulator (`frontend/build/app/outputs/flutter-apk/app-release.apk`).
- [ ] Uji login, ganti bahasa EN/ID, tampilan Banner Profil Reader/Author, baca episode Classic & Modern (lockscreen PIN, chat, choice, ending), buat & edit adegan di Modern Studio + AI Partner, serta alur QRIS top-up.

### Fase I: Kebersihan Pasca-QC (Wajib Sebelum Selesai)
- [ ] Hapus seluruh seri uji yang dibuat selama QC.
- [ ] Jika ada order QRIS uji yang sempat di-approve, pastikan order & transaksi uji tersebut dibersihkan dari DB produksi agar Total Revenue Admin tetap akurat.
- [ ] Pastikan akun uji tidak tertinggal di Leaderboard Season aktif.
- [ ] Ganti kata sandi akun admin `admin@gmail.com` dengan kata sandi kuat bila belum diganti sejak catatan keamanan QC-AUDIT-11.
