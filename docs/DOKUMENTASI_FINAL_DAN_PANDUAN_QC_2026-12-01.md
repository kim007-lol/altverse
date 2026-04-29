# Dokumentasi Final AltVerse & Panduan QC (Rilis `2026.11.30.3`)

**Tanggal Rilis & Pembaruan:** 1 Desember 2026 (WIB)  
**Target Server Produksi:** `server-kimm@100.101.217.24` (hostname `server`, compose `/opt/altverse/docker-compose.yml`)  
**Versi Produksi Aktif:**
- Backend API (`https://api.altverse.web.id`): `altverse-api:2026.11.30.3` (rollback: `rollback-20261130-3`)
- Web App (`https://altverse.web.id`): `altverse-web:2026.11.30.3` (rollback: `rollback-20261130-3`)
- Web Admin (`https://admin.altverse.web.id`): `altverse-admin:2026.11.30.3` (rollback: `rollback-20261130-3`)
- Infrastruktur pendukung: `altverse-tunnel` (`cloudflare/cloudflared:latest`), `altverse-redis` (`redis:7-alpine`, healthy)
- Mobile Android (`frontend/`): APK release terverifikasi lokal (`frontend/build/app/outputs/flutter-apk/app-release.apk`, 76,5 MB; menunggu uji perangkat fisik/emulator di Fase H)

---

## 1. Status Penutupan Temuan QC-AUDIT-12 (Target Retest QC-13)

Seluruh temuan QC-AUDIT-11 yang dapat diuji ulang sudah dinyatakan **DITUTUP** pada QC-AUDIT-12 (`2026.11.30.2`). Rilis **`2026.11.30.3`** ini menutup seluruh temuan baru dari QC-AUDIT-12 (`Q12-01` hingga `Q12-08`) serta kejelasan pesan kuota 15 adegan akun Free.

| Kode | Tingkat | Ringkasan Temuan QC-12 | Status di `2026.11.30.3` | Perbaikan Teknis & Lokasi Kode |
| :--- | :--- | :--- | :--- | :--- |
| **Q12-01** | SEDANG | Mode Bahasa Indonesia masih ada teks Inggris di `/u/[id]` (`Bookmarks`, `Unlocked`, `Achievements & Badges`) dan `/missions` (`Leaderboard`) | **Diperbaiki** | Memperbaiki kamus Bahasa Indonesia pada [id.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/i18n/id.ts): `Leaderboard` -> `Peringkat`, `Progress:` -> `Progres:`, `Bookmarks` -> `Tersimpan`, `Unlocked` -> `Terbuka`, `Achievements & Badges` -> `Pencapaian & Badge`, dan `Total Views` -> `Total Dibaca`. |
| **Q12-02** | RENDAH | Baris statistik `/u/101` mode ID tampil `0 XP`, sidebar tetap `10 XP` | **Diperbaiki** | 1) Backend [discover_controller.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/controllers/reader/discover_controller.go) kini menyertakan `gam_user_xp.total_xp` pada query profil publik dan mengembalikan `max(usr_users.exp_points, gam_user_xp.total_xp)`. 2) Frontend [page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/u/%5BuserId%5D/page.tsx) menyinkronkan XP dan level akun sendiri (`isSelf`) dengan state auth sidebar serta me-refresh saat `user?.id` terhidrasi. |
| **Q12-03** | SEDANG | Halaman `/wallet` author disebut menampilkan `Total Reads 3,600`, sedangkan API mencatat `total_views 1` | **Diaudit & Diperkeras** | Audit penuh `web_app` dan `backend_golang` memastikan label `Total Reads` maupun angka `3,600` tidak ada di [wallet/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/wallet/page.tsx) maupun API; seluruh query `total_views` di [dashboard_controller.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/controllers/author/dashboard_controller.go) dan [badge_tier.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/services/badge_tier.go) terskop ketat `WHERE s.author_id = ?` (bagian 4.3 QC-12 juga mencatat `/wallet` menampilkan `Active Balance 0 Coins, Lifetime XP 10 XP, Bronze Tier, Published Episodes 0/5, Followers 0/100`). Sebagai penguatan, [wallet/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/wallet/page.tsx) membersihkan state saat logout dan [author/dashboard/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/author/dashboard/page.tsx) menunggu `isInitialized` sebelum merender kartu guest/KPI. Jika angka `3,600` masih muncul di QC-13, mohon sertakan URL persis + tangkapan layar/respons network. |
| **Q12-04** | RENDAH | Halaman `/badges` menampilkan banner `Sign In to Start Collecting Badges` padahal sudah login | **Diperbaiki** | Menambahkan guard `isInitialized && !user` di [badges/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/badges/page.tsx) agar banner guest tidak muncul saat sesi masih terhidrasi. |
| **Q12-05** | SEDANG | Adegan `ending` sesudah `blackout` menjadi orphan tanpa peringatan | **Diperbaiki** | 1) [modern-feedback.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/modern-feedback.ts) menjalankan cek keterjangkauan graf dari `flow.start` yang berhenti di adegan terminal (`blackout`/`ending`) dan memunculkan peringatan eksplisit (termasuk terjemahan EN di [i18n/index.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/i18n/index.ts)). 2) [scene-editor.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/components/studio/modern/scene-editor.tsx) menampilkan catatan langsung saat mengedit adegan `blackout`/`ending` serta penanda peringatan oranye di **Peta cerita** untuk adegan yang tidak terjangkau. |
| **Q12-06** | SEDANG | Isi catatan terkunci (`note_unlock`) tidak tampil sebagai gelembung sesudah kata pembuka benar | **Diperbaiki** | [modern-flow.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/modern-flow.ts) (`resolveUnlockedNoteContent` & `acceptModernGate`) kini menambahkan isi catatan terbuka (`note_text`, catatan terkait di `phone.apps.notes`, atau `text`) ke `flow.history` sebagai gelembung `note_unlock` persisten. [modern-story-player.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/components/reader/modern-story-player.tsx) merender judul dan isi catatan tersebut di alur baca (Test Rig maupun pembaca) sekaligus menyimpannya ke aplikasi Notes. |
| **Q12-07** | RENDAH | Label tombol bookmark di halaman pembaca kembali ke `Save story` sesudah reload | **Diperbaiki** | [reading-view.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/components/reader/reading-view.tsx) menunggu `isInitialized`, memanggil `reader/bookmarks/:seriesId/check` dengan `{ forceRefresh: true }`, mendukung fallback `episode?.series?.id`, dan memanggil `invalidateApiCache` pada kedua handler toggle bookmark. |
| **Q12-08** | TINGGI | AI `Buat draf untuk ditinjau` (`generate`) di Modern Studio gagal 3x (`invalid_output` dan `provider_timeout`) | **Diperbaiki** | 1) [ai_prompt.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/services/ai_prompt.go) memfilter `valid_scene_types` secara dinamis sesuai aset (tanpa `photo`/`send_photo` saat `permitted_media` kosong, tanpa `note_unlock` saat `permitted_notes` kosong, tanpa `ending`/`blackout` saat `append` di cerita non-kosong), memandu blueprint Modern ke 3-5 bagian fokus, dan menolak anchor penutup orphan lebih awal (422 cepat tanpa membuang kuota/waktu). 2) [document.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/pkg/modernau/document.go) menormalisasi label tipe adegan manusia (`Write a note`, `Unlock note`, `Send photo`, `Narration`, `Phone call`, dll.) ke tipe kanonik. 3) [compile.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/pkg/aiauthor/compile.go) melengkapi whitelist `sceneFields` (`passcode`, `unlock_code`, `mail`, `ending_id`, `declined_text`, `summary`, dll.) serta mendegradasi secara aman `photo`/`send_photo` tanpa aset menjadi `narasi` dan `note_unlock` tanpa catatan menjadi `write_note` (URL tidak sah tetap ditolak ketat). 4) [router.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/pkg/aiauthor/router.go) dan [ai_jobs.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/services/ai_jobs.go) menaikkan timeout router ke `115s` dan worker ke `150s`. |
| **Kuota 15 Adegan Free** | INFO | Pesan penolakan adegan ke-16 di mode EN tidak menyebut angka `15` | **Diperbaiki** | [modern-feedback.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/modern-feedback.ts) kini mengenali pola pesan Author Pro / kuota Free dalam Bahasa Inggris (`Free accounts are limited to 15 scenes...`) maupun Bahasa Indonesia sehingga angka `15` tampil persis tanpa diganti fallback generik. |

---

## 2. Verifikasi Otomatis & Status Kebersihan Produksi

### 2.1 Hasil Uji Otomatis (Sebelum Deploy `2026.11.30.3`)
- **Backend Go (`go test ./...`)**: **LULUS 100%** seluruh paket, termasuk unit test baru untuk Q12-08 di [compile_test.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/pkg/aiauthor/compile_test.go) dan [ai_studio_validation_test.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/services/ai_studio_validation_test.go).
- **Web App Unit Tests (`node --experimental-strip-types --test lib/*.test.ts`)**: **273 / 273 LULUS** (0 gagal), termasuk test baru untuk Q12-05, Q12-06, dan pesan kuota 15 adegan EN di [modern-feedback.test.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/modern-feedback.test.ts).
- **Next.js Production Build (`web_app`)**: **SUKSES** (37/37 static pages + TypeScript lulus bersih).
- **Health Produksi Pasca-Deploy (`server-kimm@100.101.217.24`)**:
  - `https://api.altverse.web.id/health` -> `200 {"status":"ok"}` (37/37 index DB sukses)
  - `https://altverse.web.id/` -> `200`
  - `https://admin.altverse.web.id/` -> `307`

### 2.2 Pembersihan Data Uji QC-12 di Database Produksi
Sudah dieksekusi dalam 1 transaksi atomik pada 1 Desember 2026 tanpa menyentuh data pengguna/karya asli:
- Dihapus permanen: 2 akun uji (`kim-qc12d@altverse.test` id `100`, `kim-qc12r@altverse.test` id `101`), 3 seri uji (`130`, `131`, `132`) beserta 5 episode (`136..140`), order uji QRIS `AU-47a8b39e-1796044413` (`Rp15.000`) beserta mutasi koinnya, 8 log AI uji, 1 apply log, 2 sesi AI, 2 memori seri, 27 objek privat AI, dan sisa interaksi sosial/XP/misi/badge akun uji.
- Verifikasi akhir DB: `qc_users = 0`, `qc_series = 0`, `qc_orders = 0`, `qc_ai_logs = 0`.
- Cache `altverse-redis`: `FLUSHDB` -> `OK`.

---

## 3. Ringkasan Fitur & Alur Sistem AltVerse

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

- **Aturan Ekonomi Kanonik:** Royalti Author **100%**, kurs pencairan **1 koin = Rp80**, minimum penarikan **1.000 koin (Rp80.000)**, fee penarikan **20%** (Author Free) / **0%** (Author Pro), batas tip **20/hari**.
- **Aturan Banner Gaya TikTok:** Reader terbuka mulai **Level 5**; Author terbuka mulai **Tier Silver** ATAU **Author Pro aktif**.
- **Aturan Kuota Author Free vs Pro:** Free AU Modern maks **3 episode/seri** & **15 adegan/episode**; AI harian Free **25 chat / 3 apply / 5 digest**, Pro **250 chat / 35 apply / 50 digest** (job gagal tidak memotong kuota).

---

## 4. Panduan & Checklist QC End-to-End (Putaran QC-13)

> **Aturan Penting Sebelum Mulai QC di Produksi:**
> 1. Gunakan akun uji berakhiran `@altverse.test` agar mudah diidentifikasi dan dibersihkan kembali setelah selesai.
> 2. Catat ID user, ID seri, ID episode, dan nomor order QRIS yang dibuat agar pembersihan Fase I tuntas tanpa sisa.

### Fase A: Smoke Check & Rute Kritis (Guest)
- [ ] `https://api.altverse.web.id/health` -> `200 {"status":"ok"}`.
- [ ] `https://altverse.web.id/` -> Home bersih (hanya 4 seri asli: `Sebelum Aku Pulang`, `Kucing`, `Somewhere Between Us`, `A story`).
- [ ] `https://altverse.web.id/series` -> redirect `307` ke `/search`.
- [ ] Pencarian `"Kucing"` di `/search` dan API `GET /api/v1/series?q=kucing` serta `?search=kucing` -> mengembalikan `Kucing`.
- [ ] `/classic-playground` tamu -> tambah pesan, reload -> draf lokal tetap tersimpan.

### Fase B: Bilingual (EN & ID), Profil, Badge, Tier, & TikTok Banner (Retest Q12-01, Q12-02, Q12-04)
- [ ] Login sebagai Reader uji.
- [ ] **Mode English (`en`)**: buka `/badges`, `/missions`, `/wallet`, `/profile`, `/u/[userId]`.
  - [ ] Pastikan nol kebocoran teks Indonesia.
  - [ ] **Retest Q12-04:** Di `/badges` (dalam keadaan sudah login), pastikan banner `Sign In to Start Collecting Badges` **TIDAK tampil**.
- [ ] **Mode Bahasa Indonesia (`id`)**: buka kembali halaman yang sama.
  - [ ] **Retest Q12-01:** Di `/u/[userId]` pastikan label tampil `Tersimpan`, `Terbuka`, dan judul `Pencapaian & Badge` (tidak ada lagi `Bookmarks`, `Unlocked`, `Achievements & Badges`). Di `/missions` pastikan subjudul memakai kata `Peringkat` dan label `Progres:` (tidak ada lagi `Leaderboard` / `Progress:`).
  - [ ] **Retest Q12-02:** Bandingkan angka XP di baris statistik `/u/[userId]` dengan angka XP di sidebar -> keduanya harus **identik** di mode ID maupun EN.
- [ ] Uji gerbang **Banner Profil**:
  - [ ] Reader Level 1 -> status terkunci dengan info syarat **Level 5**, tanpa tombol upload.
  - [ ] Author Bronze non-Pro -> status terkunci dengan info syarat **Silver Tier atau Author Pro** (opsional: verifikasi `POST /api/v1/author/banner` mengembalikan `403`).

### Fase C: Author Dashboard, Validasi Series, & Rute Wallet (Retest Q12-03)
- [ ] Beralih ke mode **Author**.
- [ ] Buka `/author/wallet` -> redirect ke `/wallet`; `GET /api/v1/author/wallet` -> `200` dengan `royalty_percent: 100`.
- [ ] **Retest Q12-03:** Di `/wallet` dan `/author/dashboard`, verifikasi seluruh angka (Saldo Koin, XP, Published Episodes, Followers, Total Series, Total Episodes, Total Readers/Views) cocok dengan aktivitas akun uji (tidak ada angka janggal `3,600`).
- [ ] Uji validasi `source_url` saat buat seri: `http://example.com` ditolak, `https://admin.altverse.web.id/x` ditolak, `https://www.wattpad.com/story/12345` diterima.
- [ ] Uji proteksi role: beralih ke Reader -> buka `/author/dashboard` dan `/author/series` -> dialihkan ke `/?notice=author-required`.

### Fase D: AU Classic Studio & Reader Carousel
- [ ] Buat seri Classic + Episode 1, tambah 2 karakter di **Profile & POV**, buat slide via **Quick Script**.
- [ ] Uji **Duplikat slide** di Slide Grid dan di toolbar Slide Editor -> **Simpan & Render** -> reload -> seluruh slide & urutan utuh.
- [ ] Uji **Export ZIP** dan **Playground Import** (episode berisi slide harus terlindungi, buat episode baru berhasil).
- [ ] **Publish** episode & seri -> baca sebagai Reader -> uji carousel, zoom, bookmark, dan komentar (tanpa error 500).

### Fase E: AU Modern Studio, Validasi Publish, & Phone Player (Retest Q12-05, Q12-06, Q12-07, & Pesan 15 Adegan)
- [ ] Buat seri Modern + Episode 1, atur HP (PIN `1234`, jam `20:00`, tema Dark, karakter Owner & lawan bicara).
- [ ] Susun adegan: `chat`, `choice` (2 cabang), `call`, `narasi`, `note_unlock` (isi kata pembuka `pesanpertama` dan **Isi catatan**), lalu `blackout`.
- [ ] **Retest Q12-05:**
  - [ ] Cek bahwa saat mengedit adegan `blackout`, muncul kotak peringatan bahwa layar padam langsung mengakhiri episode.
  - [ ] Tambahkan 1 adegan `ending` **sesudah** `blackout` -> pastikan di **Peta cerita** langsung muncul peringatan oranye bahwa adegan tersebut tidak akan pernah tampil, dan saat klik **Publish** peringatan yang sama memblokir publish dengan aksi `Atur urutan adegan`.
  - [ ] Hapus atau pindahkan adegan `ending` sebelum `blackout` (atau jadikan satu penutup saja) agar alur valid.
- [ ] **Retest Q12-06:**
  - [ ] Jalankan **Test Rig** sampai adegan `note_unlock` -> masukkan kata pembuka `pesanpertama` -> klik **Buka catatan** -> pastikan **isi catatan langsung tampil sebagai gelembung cerita** sebelum klik Lanjut.
  - [ ] Ulangi verifikasi yang sama di halaman pembaca (tamu & reader login) setelah episode di-publish.
- [ ] **Retest Pesan Kuota 15 Adegan (Mode EN & ID):**
  - [ ] Buat episode 2 & 3, uji episode ke-4 ditolak dengan pesan menyebut angka `3`.
  - [ ] Pada salah satu episode draf, tambah hingga adegan ke-16 -> pastikan banner penolakan simpan menyebut secara eksplisit angka **`15`** (`Free accounts are limited to 15 scenes per AU Modern episode...` di mode EN atau `Akun gratis dibatasi maksimal 15 adegan...` di mode ID).
- [ ] **Retest Q12-07:**
  - [ ] Di halaman pembaca (reader login), klik tombol bookmark hingga status tersimpan (`Saved` / `Tersimpan`).
  - [ ] Lakukan **hard reload (`F5`)** halaman pembaca -> pastikan tombol bookmark tetap menampilkan status tersimpan (`Saved` / `Tersimpan`), tidak kembali ke `Save story`.
- [ ] Verifikasi juga di pembaca: keyboard fisik mengaktifkan tombol kirim balasan pilihan, progres tamu pulih setelah reload, Views bertambah, Like/Follow/Komentar berfungsi.

### Fase F: AI Story Partner (Retest Q12-08 di Modern Studio & Classic Studio)
- [ ] Isi & simpan **Series Memory** di Modern dan Classic -> reload -> bertahan.
- [ ] Di **Modern Studio** (episode tanpa media foto & tanpa catatan awal di app Notes):
  - [ ] Kirim diskusi *Cari ide* -> balasan + quick chips muncul.
  - [ ] Jalankan *Rencanakan episode* -> blueprint muncul (3-5 bagian fokus, tanpa merencanakan foto/note_unlock yang tidak tersedia) -> edit 1 bagian -> **Simpan rencana** -> **Setujui rencana**.
  - [ ] **Retest Q12-08 (Anchor Valid):** Pilih adegan sambungan yang terhubung ke alur (mis. sebelum penutup) -> klik **Buat draf untuk ditinjau** -> pastikan proposal **BERHASIL** terbentuk di panel tinjau (tidak lagi gagal `invalid_output` atau `provider_timeout`), lalu lakukan **Terapkan usulan ke draf (Apply)** dan **Batalkan perubahan AI terakhir (Undo)**!
  - [ ] **Retest Q12-08 (Anchor Penutup Orphan, opsional):** Jika ada adegan penutup orphan setelah blackout dan dipilih sebagai sambungan, pastikan ditolak cepat (422) tanpa menunggu timeout atau memotong kuota.
- [ ] Di **Classic Studio**: ulangi alur Diskusi -> Blueprint -> Prepare -> Apply -> Undo.
- [ ] Uji batal pilih file di dialog screenshot AI -> dialog AI tetap terbuka.

### Fase G: Wallet, Modal QRIS, & Panel Admin
- [ ] Buat order QRIS `Starter Pack` (100 koin, Rp15.000) -> cek merchant `himstore`, NMID `ID1026562324149`, hitung mundur 24 jam, Download QRIS, uji submit tanpa file (pesan merah inline, modal tetap terbuka), lalu unggah bukti valid.
- [ ] Di `https://admin.altverse.web.id/dashboard/finance`: klik **Lihat Foto TF** -> uji zoom lightbox & buka tab baru -> klik **Approve** -> dialog menutup otomatis, Total Revenue naik tanpa reload manual, saldo reader bertambah +100 koin.
- [ ] Cek **Settings -> Provider & Rotasi API Key** dan **Reports** (keempat filter tanpa error).

### Fase H: Mobile Android (APK)
- [ ] Install `frontend/build/app/outputs/flutter-apk/app-release.apk` di perangkat fisik/emulator.
- [ ] Uji login, ganti bahasa EN/ID, Banner Profil, baca Classic & Modern, Modern Studio + AI Partner, dan alur QRIS.

### Fase I: Kebersihan Pasca-QC & Catatan Keamanan
- [ ] Hapus seri uji via API/UI dan koordinasikan pembersihan akun uji `@altverse.test`, order QRIS uji, log AI uji, serta `FLUSHDB` Redis seperti prosedur standar.
- [ ] **Catatan Keamanan (lanjutan QC-11/QC-12):** Pastikan kata sandi akun `admin@gmail.com` sudah diganti menjadi kata sandi kuat.
- [ ] **Item Terbuka Non-Kode (Menunggu Keputusan Produk/Operasional):**
  - Akun uji Reader Level 5+ dan Author Silver/Pro bila ingin menguji jalur upload banner terbuka secara live di QC-13.
  - Investigasi histori seri lama 65/66, kebijakan akun uji di Season 1, jadwal perbaikan tunnel A-3, migrasi DB lokal vs Supabase, dan kelengkapan rilis Play Store.
