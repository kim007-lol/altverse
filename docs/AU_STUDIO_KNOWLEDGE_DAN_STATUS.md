---
title: Knowledge Base & Status AU Studio (Modern & Classic)
description: Arsitektur dan riwayat AU Studio dengan rujukan stage QC 21 November 2026.
---

# Knowledge Base & Status AU Studio (Modern & Classic)

**Stage 21 November 2026:** LIVE API/Web/Admin `2026.11.21.5` dari `377a118` (17.43.40 WIB), API 60/60 dan smoke 15/15 lulus. APK/AAB lama `1.0.2+3` juga dari `377a118`. Baseline patch auth mobile `c9b2226` serta source lintas stack `working-tree 2026-11-21T20:31:00+07:00` (basis `c9b2226`) masih lokal; migrasi `000033` (moderasi) dan `000034` (i18n paralel) belum diterapkan. **Build APK/AAB, build image dan deploy ditahan atas instruksi owner sampai ada izin baru.** [Rincian dan 111 kasus QC](QC_ALTVERSE_2026-11-21.md)

Dokumen ini menjelaskan arsitektur, riwayat, dan tujuan AU Studio Classic dan Modern. Rincian implementasi di bawah menggunakan snapshot 19 November 2026. [Status rilis, perubahan berikutnya, dan kriteria QC](QC_ALTVERSE_2026-11-21.md)

Gate server sebelum PIN sudah diterapkan untuk dokumen Modern canonical. Cakupan per scene, aplikasi, dan batas isolasi spoiler dicatat di [matriks kemampuan Modern](research/2026-11-19-modern-capability-matrix.md). [Langkah uji lintas klien](QC_ALTVERSE_2026-11-21.md#studio-classic-modern-dan-reader)

AI Author Studio kini mencakup memori per seri, Diskusi, Blueprint, proposal, terapkan dan undo, digest foto/link, job persisten, serta kuota Free/Pro. [Cara menguji AI Author dan Router](QC_ALTVERSE_2026-11-21.md#ai-author-studio-dan-router)

Tambahan implementasi 19 November: AU Modern memiliki pilihan **Modern Studio** atau **tautan cerita eksternal** per episode. Sumber eksternal baru/berubah selalu menunggu review manual, termasuk hosting populer; URL sumber dan BGM hanya keluar melalui DTO berizin setelah akses reader diperiksa. Web memakai iframe terisolasi atau fallback yang menghormati kebijakan sumber, Flutter memakai WebView dengan origin lock. Musik episode sekarang tersedia pada keempat jalur author Classic Upload, Classic Studio, Modern Studio, dan Modern External Link. Kontrak endpoint, revisi, domain policy, qualified read 15 detik dan batas paywall URL publik terdapat pada [plan implementasi yang direkonsiliasi](plans/2026-11-19-au-modern-external-link-wrapper-plan.md).

Alur bukti QRIS juga memakai penggantian per transaksi: file identik memakai bukti tersimpan; penggantian terlalu cepat mendapat cooldown yang jelas; pointer baru dikonfirmasi sebelum bukti lama dihapus, dengan antrean retry jika storage belum tersedia. Bukti milik transaksi lain tetap dilindungi. Tombol bukti/WhatsApp tetap tersedia pada footer modal, dan WhatsApp baru aktif setelah bukti benar-benar tersimpan.

> **Sumber kebenaran tertinggi adalah source code & kontrak JSON** di `contracts/`, `backend_golang/`, `web_app/`, `frontend/`, dan `web_admin/`. Rencana lama dan catatan audit awal di `docs/` dipakai sebagai konteks evolusi, bukan mengalahkan kondisi kode terkini.

---

## 1. Gambaran Besar Produk: Cara Kerja AU Studio

Altverse memisahkan pengalaman kreasi menjadi dua format utama setelah penulis masuk ke **AU Studio Hub** (`web_app/app/author/builder/page.tsx` dan `frontend/lib/features/author/screens/au_builder_placeholder_screen.dart`). Prinsip dasarnya adalah **Context-First**: penulis membuat atau memilih **Serial (`cnt_series`)** terlebih dahulu (format `classic` atau `modern`), mengelola daftar **Episode (`cnt_episodes`)**, lalu masuk langsung ke editor studio episode tersebut agar tidak ada draft yatim (*orphan draft*).

```mermaid
flowchart TB
    HUB["AU Studio Hub & Manajemen Karya<br>Web: /author/builder & /author/series<br>Flutter: AuBuilderPlaceholderScreen"]
    HUB -->|"Format: classic"| CS["AU Classic Studio<br>1-Screen Composer + Live Preview<br>Live-Linked Cast & Album Aset"]
    HUB -->|"Format: modern"| MS["AU Modern Studio<br>Wizard 5 Langkah + Live Player<br>Setup HP, Cast, Adegan, Aplikasi, Test Rig"]

    CS -->|"1. Simpan JSON + Cast<br>POST/PUT /author/.../panels"| PG[("PostgreSQL<br>classic_panels.doc_json<br>classic_characters & assets<br>cnt_episodes & sys_media_objects")]
    CS -->|"2. Capture Slide 1080px<br>POST .../render-upload"| R2[("Cloudflare R2 + GC<br>aureader bucket<br>SHA-256 dedup & pending_gc 24j")]
    PG <-->|"Sinkron 1:1<br>cnt_pages <-> panel_uid"| R2

    MS -->|"1. Upload Media via Go<br>POST /author/uploads/media"| R2
    MS -->|"2. Simpan draft phone/script episode<br>PUT /author/episodes/:id/modern-studio<br>Publish dengan expected_revision"| R2
    R2 -->|"Pointer JSON ringan<br>r2_key + public_url"| PG

    R2 -->|"Slide seragam 1080px<br>Horizontal Carousel + Panel Social"| CR["Classic Reader<br>Web: ClassicCarouselReader<br>Flutter: PageView ReadingScreen"]
    PG -->|"Snapshot terbit<br>Metadata lock lalu verifikasi PIN<br>reader_document canonical"| MR["Modern Reader<br>ModernPhonePlayer Fullscreen<br>Progress: GET/PUT au-progress"]

    classDef darkNode fill:#2d333b,stroke:#6d5dfc,color:#e6edf3,stroke-width:1.5px;
    class HUB,CS,MS,PG,R2,CR,MR darkNode;
```

### A. AU Classic Studio (iFake-Grade Slide Composer + Horizontal Carousel)

AU Classic dirancang untuk penulis AU bergaya screenshot media sosial, chat, narasi kertas, story, panggilan, dan lockscreen dengan alur penulisan secepat mungkin di satu layar:

1. **Komposisi Satu Layar & Duplicate-First**:
   - Menulis dialog cepat: pilih avatar/pembicara di bar karakter, ketik pesan atau tempel outline multi-baris, langsung muncul di pratinjau kanvas.
   - Mendukung edit/hapus/sisip pesan, ubah status bar (`STATUS_BAR_PRESETS`), reaction, reply/quote bubble, pesan terhapus (*unsent*), audio/voice indicator, time separator, hingga **Split Slide** (`splitMessagesToNewSlide`) dan **Duplicate Panel** (`buildSettingsClonePatch` membawa skin, rasio, wallpaper, status bar, dan kontak ke slide baru).
2. **Live-Linked Cast & Album Aset Serial**:
   - Cast disimpan per serial pada tabel `classic_characters`. Mengubah nama, handle `@username`, avatar, role tag Discord, atau verified tier (`none`, `blue`, `gold`, `grey`) pada Cast otomatis memperbarui resolve seluruh panel yang merujuk `char_key` terkait, sambil tetap mengizinkan `participantNameOverrides` (nama kontak khusus satu percakapan).
   - `classic_series_assets` menyimpan album foto/aset tingkat serial agar gambar adegan atau foto profil bisa dipakai ulang lintas episode.
3. **Kontrak Skema & Token Terpusat (`contracts/classic-panel-schema.json`, `contracts/classic-panel-tokens.json`)**:
   - **Versi format**: `2`, dengan watermark bawaan `"Altverse · Cerita Fiksi"` (`max_watermark_len: 48`) dan rasio bawaan `"4:5"`.
   - **Cakupan visual**: **11 kategori** (`chat`, `post`, `narration`, `profile`, `story`, `story_notes`, `call`, `lockscreen`, `live`, `inbox`, `corpo`), **13 mode panel** (ditambah `image` dan `cover`), serta **46 skin resmi** + 8 alias (`skin_aliases`).
   - **Standar kanvas seragam**: lebar logis `540px` pada `pixel_ratio: 2.0` (`output_width: 1080px`) untuk **4 rasio aspek**: `4:5` (`1080x1350`), `1:1` (`1080x1080`), `3:4` (`1080x1440`), dan `9:16` (`1080x1920`).
   - **Anti-Forgery & Keamanan**: `18` `banned_skins` dan keyword block di validator Go (`pkg/classic/validate.go`) menolak pemalsuan bukti transfer bank/e-wallet (`bca_transfer`, `qris_receipt`, dll.) maupun dokumen resmi (`ktp`, `sim`, `paspor`, `medical_record`, `police_report`), serta menyaring SVG/script/XSS inline dengan offload raster otomatis ke R2.
   - **Batas Kuota Resmi (`limits`)**: maksimal `100` panel/episode, `40` karakter/serial, `40` pesan/panel, `20` balasan sosial/panel, `8` notifikasi/panel, `6` foto/panel, teks maksimal `2000` karakter, `doc_json` maksimal `256 KB` (`262144` bytes), dan file hasil render maksimal `2 MB` (`2097152` bytes).
4. **Render-Upload, Deduplikasi R2, & Export Promo**:
   - Studio me-render slide ke PNG/WebP di klien (`classic-render-engine.ts` di Web, `classic_capture_engine.dart` dengan antrean `maxConcurrent = 2` di Flutter), lalu mengunggah hasil render ke `POST /api/v1/author/panels/:panelId/render-upload` sehingga tersimpan 1:1 di Cloudflare R2 dan `cnt_pages` (lengkap dengan `panel_id`, `panel_uid`, dimensi, dan mime type).
   - Penulis bisa melakukan **QC Reread Carousel** sebelum publish maupun mengunduh seluruh slide episode dalam arsip ZIP (`GET /api/v1/author/episodes/:id/export-zip`, ditangani oleh `pkg/classic/zip_export.go`) untuk promosi TikTok/IG/X.
   - Pembaca menikmati slide secara horizontal (*swipe*) via `ClassicCarouselReader.tsx` (Web Embla) dan `PageView` di `reading_screen.dart` (Flutter), lengkap dengan bookmark & komentar bertautan per slide (`panel_uid`).

### B. AU Modern Studio (Simulasi Smartphone Interaktif & Branching Script)

AU Modern mengajak pembaca masuk dan mengoperasikan **HP virtual milik karakter** secara interaktif (`ModernPhonePlayer`):

1. **Alur Kerja Penulis (Wizard 5 Langkah)**:
   - **Web (`web_app/app/author/episodes/[id]/modern-studio/page.tsx`)**: Tab `lockscreen`, `characters`, `checkpoints`, `apps`, `testrig`. Desktop menampilkan 2 kolom (form di kiri + `ModernPhonePlayer` sticky di kanan sebagai pratinjau langsung); mobile memakai toggle Editor/Preview.
   - **Flutter (`frontend/lib/features/author/screens/modern_studio_screen.dart`)**: `TabBarView` 5 langkah `kModernStudioSteps` (`Detail cerita`, `Karakter`, `Tulis cerita`, `Tulis adegan` / aplikasi, dan `Test Rig & Terbitkan`).
2. **Kontrak Skema & Normalisasi (`backend_golang/pkg/modernau/schema.go`)**:
   - **Versi format**: `CurrentFormatVersion = 2`. Mendukung backward compatibility dari struktur datar v1 ke dokumen v2 melalui `normalize.go`.
   - **Katalog resmi**: **21 `SceneTypes`** yang diterima untuk kompatibilitas, **17 `AuthorSceneTypes`** kanonik pada palet Go/Web/Flutter, dan **26 `KnownApps`**, termasuk `mail`, `voice`, dan `journal`. Alias lama `tweet` dinormalisasi menjadi `post_on_x`; `narasi` serta `blackout` tersedia untuk author di kedua klien. Nama di katalog tidak otomatis berarti setiap aplikasi mempunyai UI khusus yang setara; lihat matriks kemampuan.
   - **Fitur imersif**: Konfigurasi jam & cuaca cerita (`StartDate`, `StartMinute`, `WeatherTemp`, `WeatherCond`), dual chat app (`ChatApp` + `SecondaryChatApp`), kustomisasi nama pembaca (`AllowReaderName` dengan `{{reader_name}}` / `{{name}}`), PIN Lockscreen (`Passcode` 4-8 digit + `PasscodeClue`), `Atmosphere` (`TransitionText` + `SoundEffect`), draft ketik-lalu-hapus (`drafts`), dan **Test Rig (`isTestRig = true`)** untuk mensimulasikan pengalaman baca langsung sebelum terbit.
3. **Penyimpanan Hybrid PostgreSQL + Cloudflare R2**:
   - Dokumen canonical menyimpan `phone` dan `script` bersama per episode: `cnt_episodes.modern_draft` dan `modern_published` menunjuk snapshot R2 dengan revisi terpisah. Save draft tidak mengganti snapshot reader sampai publish berhasil. `cnt_series.phone_config` dan `cnt_episodes.au_script` tetap menjadi jalur kompatibilitas legacy; keduanya dapat berupa data inline lama atau pointer R2.
   - Semua upload media gambar/audio dari studio melewati Go backend (`POST /api/v1/author/uploads/media` -> `pkg/media/` magic-byte check, image resize, audio transcode -> R2).
4. **PIN dan keterbatasan anti-spoiler**:
   - GET canonical ber-PIN mengirim `modern_passcode_required`, `phone_config` khusus lock screen, dan revisi terbit; tidak mengirim graph, script, app, karakter, atau halaman sebelum verifikasi. Verifikasi per episode mengembalikan `reader_document` dari snapshot yang sama dengan PIN yang diperiksa serta mempertahankan rate limit.
   - Web/Flutter memasang phone/script hasil verifikasi sebelum memulihkan progres revisi tersebut. Test Rig author tetap memakai dokumen editor. GET legacy masih mengirim script untuk kompatibilitas; respons verifikasinya hanya `valid`.
   - Setelah PIN canonical benar, graph lengkap dikirim. Gerbang app/scene dan `?checkpoint=` belum menjadi otorisasi cabang server-side.

---

## 2. Riwayat Revisi & Pergeseran Arah Produk

Memahami sejarah keputusan di repo ini sangat penting agar AI tidak mengadopsi rancangan usang sebagai target aktif:

```mermaid
flowchart LR
    D0["Fase Awal: DOKUMEN.MD<br>Visi Series Hub, Phone Sim anti-spoiler,<br>presigned URL R2, Classic awal"]
    D1["4-5 Nov 2026<br>web_app & web_admin, Media Pipeline<br>lewat Go backend, Database Guard"]
    D2["7 Nov 2026: Modern Studio Plan<br>Kontrak v2, Normalizer v1->v2,<br>5-step wizard & widget modular Flutter"]
    D3["9 Nov 2026: Final Studio Plan<br>Penyatuan kontrak Modern + Classic<br>lintas Go, Next.js, dan Flutter"]
    D4["13 Nov 2026: Pivot Besar Classic<br>Tinggalkan 3-kolom desktop!<br>1-layar iFake, 1080px Carousel, R2 GC"]
    D5["16 Nov 2026: QC-8, QC-9 & Auth<br>Google Auth Web/Mobile, Unlock state,<br>Paritas penuh Classic Studio Flutter"]
    D6["Target Ideal Owner<br>Zero-friction Hub & Playground,<br>Modular v2 Flow, Parity 100%, Hardening"]

    D0 --> D1 --> D2 --> D3 --> D4 --> D5 --> D6

    classDef phaseNode fill:#2d333b,stroke:#6d5dfc,color:#e6edf3,stroke-width:1.5px;
    class D0,D1,D2,D3,D4,D5,D6 phaseNode;
```

1. **Pergeseran Teknis Upload Media (`DOKUMEN.MD:1179` -> Pipeline Backend Go)**:
   - `DOKUMEN.MD` awalnya mengusulkan upload langsung client ke R2 via presigned URL.
   - Implementasi aktif dan `docs/ARSITEKTUR_DAN_ALUR_AU_MODERN.md:189` sengaja memilih upload `multipart/form-data` melalui `POST /api/v1/author/uploads/media` agar server Go melakukan magic-byte MIME sniffing, proteksi poliglot/XSS, kompresi gambar, transcode audio, dan deduplikasi SHA-256 (`sys_media_objects`) sebelum masuk R2.
2. **Pivot Besar AU Classic (`docs/plans/2026-11-13-au-classic-ifake-studio-and-carousel-plan.md`)**:
   - Rancangan awal workspace 3 kolom desktop dianggap kaku dan tidak cocok untuk kebiasaan penulis AU yang terbiasa membuat cerita satu tangan di ponsel maupun cepat menulis beat percakapan.
   - Rencana 13 November menggeser total arsitektur menjadi: **composer 1 layar mobile-friendly**, **Live-Linked Cast**, **46 skin iOS/medsos modern**, **slide seragam lebar 1080px**, **horizontal swipe carousel reader**, **komentar/bookmark per `panel_uid`**, serta **R2 Garbage Collector berbasis ref-count + grace period 24 jam** (migrasi `000025_unify_au_classic_studio_and_r2_gc.up.sql`).
3. **Sinkronisasi Lintas Runtime & Audit QC-8 / QC-9 (16 November 2026)**:
   - Menyelaraskan perbedaan field antara Modern Reader & Modern Studio (`type` vs `scene_type`, `choices` vs `options`), memperbaiki bug rating usia `"SU"` -> `"all"`, status `is_unlocked` / `is_locked` per viewer pada listing episode, default reply sosial Classic (`comments: 42`), alur Google Sign-In/Link di Web & Flutter, serta mengejar ketertinggalan fitur Classic Studio Flutter agar setara dengan Web (QC-9).

---

## 3. Stage rilis 21 November dan snapshot pengembangan 19 November

> Rilis yang tercatat memakai Web `2026.11.21.1`, API `2026.11.20.2-ae688cb`, Admin `2026.11.20.1`, dan APK QC bertanda tangan `1.0.1+2`. Angka tes dan status lokal di bawah mencerminkan pengamatan 19 November. [Bukti dan matriks QC terkini](QC_ALTVERSE_2026-11-21.md)

### A. Ringkasan Status & Verifikasi 4 Stack

| Stack / Direktori | Cakupan Status Saat Ini | Hasil Verifikasi Lokal Terakhir |
| --- | --- | --- |
| **`backend_golang/`** | Modern snapshot/PIN/progres, format dan paket, external URL/review/revisi/qualified read, QRIS manual dan penggantian bukti transaksional. | Suite penuh dan integrasi backend lokal diperbarui pada handoff. Bukti `.tasks/go-20261119-final.log`; bukan deployment produksi. |
| **`web_app/`** | Playground/Classic composer, Modern kanonik/external, BGM empat mode, reader PIN/dokumen/progres, cache sesi dan modal QRIS. | Unit, TypeScript, Next build, lint dan QC browser dicatat pada handoff, termasuk batas fixture browser dan koneksi backend nyata. |
| **`frontend/` (Flutter)** | Classic/Modern author-reader, external WebView, BGM bersama, QRIS, metadata seri dan validasi paket. | Full tests dan analyzer sudah lulus; timeout lama pada test reader telah diperbaiki. Hasil dan APK terakhir diperbarui pada handoff. Tidak ada uji runtime perangkat fisik. |
| **`web_admin/`** | Panel moderasi konten (resettable thumbnail + `admin-overview` invalidation), finance (`tx.created_at` + authenticated proof image), login guard non-admin, `429 Retry-After` handling, brand title AltVerse. | `npx tsc --noEmit` **exit 0**; `npm run lint` **0 errors** (5 warning pra-eksis); `npm run build` **exit 0** (`15` routes). |

### B. Referensi Endpoint Utama AU Studio & Reader

Semua endpoint berada di bawah prefix `/api/v1` (terdaftar di `backend_golang/routes/api.go`):

- **AU Modern**:
  - `GET /author/au/schema` (katalog `SceneTypes`, `KnownApps`, batas skema v2)
  - `GET|PUT /author/episodes/:id/modern-studio` (dokumen canonical bersama dan revisi), `POST /author/episodes/:id/modern-studio/duplicate`
  - `PUT /author/series/:id` (`phone_config` legacy), `PATCH /author/episodes/:id` (`au_script` legacy)
  - `POST /author/series/:seriesId/episodes`, `POST /author/episodes/:id/publish` (`expected_revision`)
  - `POST /author/uploads/media` (validasi & konversi media ke R2)
  - `GET /episodes/:id/read` dan `GET /reader/series/:id/episodes/:epId` (keduanya optional auth; konten tetap mengikuti akses episode)
  - `POST /reader/episodes/:id/unlock`, `POST /reader/series/:id/verify-passcode`
  - `GET|PUT /reader/series/:id/episodes/:episodeId/au-progress`
- **AU Classic**:
  - `GET /author/classic/schema`
  - `GET|POST /author/series/:id/classic-characters`, `PATCH|DELETE /author/series/:id/classic-characters/:charKey`
  - `GET|POST /author/series/:id/classic-assets`, `DELETE /author/series/:id/classic-assets/:assetId`
  - `GET /author/episodes/:id/classic-studio`, `PUT /author/episodes/:id/classic-settings`
  - `GET|POST /author/episodes/:id/panels`, `POST /author/episodes/:id/panels/upload-slides`
  - `PUT|DELETE /author/panels/:panelId`, `POST /author/panels/:panelId/duplicate`
  - `PATCH /author/episodes/:id/panels/reorder`, `POST /author/panels/:panelId/render-upload`
  - `GET /author/episodes/:id/export-zip`
  - Reader panel sosial: `POST|DELETE /reader/panels/:panelUid/bookmark`, `GET /reader/bookmarks/panels`, `GET|POST /reader/panels/:panelUid/comments`, `DELETE /reader/comments/:commentId`

---


### C. Cakupan bukti verifikasi 19 November 2026

Angka terakhir ada pada tabel stack di atas dan log `.tasks/*-20261119-final.log`. Tes Go/SQL-driver, TypeScript, harness komponen Web, widget test Flutter, analyzer, dan build adalah verifikasi lokal. Hasil ini tidak membuktikan deployment, migrasi database aktif, atau playback media pada perangkat fisik. Flutter memakai `FLUTTER_PREBUILT_ENGINE_VERSION=587c18f873b8ab57330422bce09047420d9c7f42`, menunjuk engine artifact lokal yang tersedia; target Flutter Web belum dikonfigurasi.

QC Chromium yang sudah dicatat sebelumnya mencakup Classic guest-to-studio dan Modern edit/save/publish/Test Rig pada viewport desktop/mobile dengan mock API/session. Hasil browser tersebut bukan pengujian backend live, Safari, akun produksi, seluruh cabang, atau perangkat iOS/Android. Pembaruan gate PIN terbaru memiliki tes regresi backend dan kedua klien; hasil browser baru harus dilaporkan dari artefak QC terpisah setelah pengujian selesai.

Classic Playground, palet skin, Modern publish revision, validasi paket, cache antar akun, render fail-closed, foto `send_photo`, bookmark/deep link carousel, pemilihan reader, serta PIN canonical kini memiliki pemeriksaan source dan tes regresi. Progress dua perangkat pada revisi sama, UI app generik, dan isolasi spoiler per cabang tetap merupakan batasan aktif.

## 4. Fakta Kesenjangan, Hardening, & Konflik Dokumen

Bagian ini membedakan secara jujur antara **apa yang belum selesai pada pengalaman Author Studio** dan **temuan teknis/keamanan** yang sudah direproduksi/diverifikasi di kode:

### A. Kesenjangan Produk & UX AU Studio (Fokus Owner)

1. **Editor Modern kanonik sudah terpasang; widget lama tetap perlu dirapikan**:
   - `ModernStudioScreen` sekarang memakai `AuDeviceEditor`, `AuHomeScreenEditor`, dan `ModernFlowComposer` untuk device, home screen, karakter, scene, pilihan, tujuan, ending, serta preview.
   - Web memakai `components/studio/modern/{use-modern-document,detail-editor,scene-editor,app-editor,flow-map}` dengan dokumen lossless, autosave lokal, konflik revisi, dan preview player yang sama.
   - `AuFlowEditor` lama masih ada sebagai widget terpisah dan belum menjadi sumber editor aktif. Jangan menganggap keberadaannya sebagai fitur tambahan; gunakan editor kanonik yang dipanggil `ModernStudioScreen`.
2. **Classic Playground sudah tersambung ke login/onboarding**:
   - Web membawa draft guest melalui login, pemilihan/pembuatan seri dan episode, lalu menyinkronkan Cast sebelum mengimpor panel. Draft lokal hanya dibersihkan setelah render terkonfirmasi; jalur retry dan pemulihan diuji.
   - Flutter menyediakan route Playground dari alur awal/hub, membawa draft melalui login/onboarding, lalu mengimpor ke studio episode. Jangan menganggap snapshot audit 16 November yang menyebut jalur ini belum terhubung sebagai gap aktif.
3. **Sinkronisasi Progress Pembaca Web pada AU Modern sudah memiliki fallback remote**:
   - `ModernPhonePlayer` di Web memulihkan state lokal terlebih dahulu dan memanggil `GET .../au-progress` saat state lokal kosong, lalu mengirim `PUT .../au-progress` dengan debounce 1500 ms. Test regresi untuk fallback remote sudah lulus.
   - Konflik antara state lokal dan remote serta pemulihan graph lintas platform tetap perlu diuji melalui backend hidup dan dua perangkat.
4. **Palet skin dan scene sudah dibandingkan dengan kontrak**:
   - Picker Classic Web memakai katalog renderer lokal berisi 46 skin, label schema Go, dan fallback; daftar dibandingkan dengan kontrak pusat dalam tes. Perbedaan lama 39 vs 46 skin bukan lagi gap aktif.
   - Palet author Modern Go/Web/Flutter sama-sama menawarkan 17 tipe kanonik, termasuk `narasi` dan `blackout`; 21 tipe tetap diterima untuk kompatibilitas legacy. `tweet` sekarang memakai gate `post_on_x`, bukan melompati aksi reader.
5. **Discoverability sesuai format karya**:
   - Builder dan daftar episode hanya membuka Studio sesuai `au_type`; perpindahan seri membersihkan daftar episode lama. Editor halaman/BGM Classic tidak dipakai untuk Modern.
   - Reader mendahulukan flow canonical bila masih ada halaman legacy. Bookmark carousel Web dan deep link panel pada instalasi Flutter tanpa progres sudah memiliki tes regresi.

### B. Temuan Teknis / Security & Edge Case (Terverifikasi di Kode)

1. **Isolasi cache antar akun sudah diperbaiki**:
   - `api-client.ts` menjaga hasil request dengan `sessionEpoch` dan `cacheEpoch`. Respons sesi lama tidak mengisi ulang cache setelah pergantian akun; `auth-store.ts` memeriksa perubahan identitas pada refresh profile. Tes regresi mencakup request lama yang selesai sesudah invalidasi.
2. **Unlock memvalidasi status dan harga secara transaksional**:
   - Service menolak episode draft/terjadwal dan seri draft. Repository mengulang pemeriksaan status, harga, kepemilikan, dan saldo dalam transaksi sebelum koin berubah. Temuan lama pembelian draft bukan lagi gap aktif.
3. **Gate PIN canonical selesai; otorisasi cabang belum ada**:
   - Canonical `ModernPublished` ber-PIN hanya memberi metadata lock dan revisi sebelum PIN. Verifikasi memeriksa akses episode serta PIN pada snapshot yang sama dengan dokumen yang dikirim, dengan rate limit tetap berlaku. Kesalahan storage/dokumen tidak diteruskan menjadi sukses.
   - Legacy GET tetap mengirim script lengkap demi kompatibilitas dan verifikasi legacy mengembalikan `valid` saja. Setelah PIN canonical benar, reader menerima graph lengkap; `?checkpoint=` tidak membatasi cabang `flow.scenes`. Ini batasan anti-spoiler server-side yang masih aktif.
4. **Pemeriksaan render Classic sudah fail-closed**:
   - Error `FindUnrenderedPanels` menghentikan publish, bukan jatuh ke jumlah `cnt_pages`. Tes regresi menjaga kegagalan query dan panel belum dirender tetap ditolak.
5. **QRIS manual menjadi satu-satunya alur top-up baru**:
   - Pilih varian -> Bayar -> modal QRIS ber-order -> screenshot bukti wajib tersimpan -> konfirmasi WhatsApp -> review admin. Tidak membuat transaksi Midtrans baru; webhook lama dipertahankan hanya untuk transaksi historis. Bukti/WhatsApp tidak otomatis mengaktifkan Pro atau menambah koin.

### C. Konflik & Status Dokumen Lama

- **Presigned URL vs Upload Backend Go**: `DOKUMEN.MD:1179` masih menyebut presigned URL langsung; **keputusan aktif** di kode dan `ARSITEKTUR_DAN_ALUR_AU_MODERN.md:189` adalah upload melalui `POST /api/v1/author/uploads/media` demi validasi keamanan, kompresi, dan R2 GC.
- **Snapshot Historis**: Bagian awal `docs/CODEBASE_DEEPDIVE.md` (tertanggal 29 Oktober 2026) masih memuat daftar masalah lama (seperti logout no-op atau gamifikasi belum tersambung) yang sebagian besar telah diselesaikan pada fase-fase berikutnya maupun laporan 5 November (`LAPORAN_AUDIT_DAN_PANEL_ADMIN.md`). Folder `docs/archive/legacy-laravel/` sepenuhnya tidak berlaku.

---

## 5. Target Ideal Produk ("Akhirnya Aku Mau Gimana")

Setiap pengembangan atau review lanjutan terhadap AU Studio harus diukur terhadap 5 kriteria akhir yang diinginkan owner:

1. **Author Flow Tanpa Friksi (Start -> Create -> Publish)**:
   - Calon penulis bisa mencoba membuat slide di Playground tanpa login, lalu saat masuk/daftar (termasuk lewat Google Sign-In) draft lokalnya otomatis terbawa ke Serial & Episode pertama tanpa mengetik ulang.
   - Author yang sudah masuk cukup membuka Hub, memilih serial atau membuat serial baru (`classic` atau `modern`), lalu langsung berada di kanvas episode dengan tombol "Lanjutkan Draft" atau "Tulis Episode Berikutnya".
2. **AU Classic Studio Kelas Produksi Satu Tangan**:
   - Seluruh **11 kategori & 46 skin** (`imessage_glass`, `whatsapp`, `twitter`, `threads_post`, `instagram`, `notes`, `ig_story`, `bereal_dual`, `tiktok_live`, `gmail_thread`, dll.) berfungsi konsisten di Web dan Flutter, nyaman dioperasikan satu tangan di ponsel, mendukung Live Cast & Album Aset Serial, pratinjau carousel exact `1080px` (QC Reread), publish sekali klik, dan export PNG/ZIP bersih siap unggah ke medsos.
3. **AU Modern Studio Truly Interactive & Anti-Spoiler**:
   - Editor device, home screen, dan flow canonical terhubung nyata di alur studio Flutter/Web agar penulis dapat merancang aplikasi HP, cabang pilihan, dan checkpoint serta mengujinya melalui Test Rig. Nama widget lama tidak menjadi persyaratan bila editor aktif sudah melayani fungsi tersebut.
   - Penyajian naskah ke pembaca mematuhi progres & PIN secara ketat agar adegan lanjutan tidak bocor sebelum checkpoint atau passcode dibuka.
4. **Paritas Penuh Web (`web_app`) dan Mobile (`frontend`)**:
   - Karya yang dibuat di Web dapat diedit rapi di Flutter dan sebaliknya tanpa kehilangan field (`type`/`scene_type`, `choices`/`options`, `doc_json` panel v2). Pembaca di Web dan Flutter mendapat pengalaman identik termasuk sinkronisasi `au-progress` lintas perangkat.
5. **Integritas Data, Keamanan Finansial, & Kebersihan R2**:
   - Zero database deletion (`DATABASE_GUARD.md`), transaksi koin atomik & hanya untuk episode `published`, render panel fail-closed sebelum publikasi, isolasi cache client per akun, serta pembersihan otomatis aset yatim oleh `pkg/r2gc`.

---

## 6. Peta Berkas Kunci Referensi Cepat

| Domain | Lokasi File Utama | Catatan |
| --- | --- | --- |
| **Kontrak Pusat** | `contracts/classic-panel-schema.json`, `contracts/classic-panel-tokens.json`, `contracts/au-modern-contract.json` | Sumber kebenaran lintas Go, TS, Dart |
| **Skema & Validasi Classic (Go)** | `backend_golang/pkg/classic/{schema.go,validate.go,zip_export.go,contract_parity_test.go}` | 11 kategori, 13 mode, 46 skin, 18 banned skins |
| **Skema & Validasi Modern (Go)** | `backend_golang/pkg/modernau/{schema.go,normalize.go,validate.go,project.go,document.go}` | Format v2, 21 tipe kompatibel, 17 tipe palet author, 26 app |
| **Storage & R2 GC (Go)** | `backend_golang/pkg/r2/au_store.go`, `backend_golang/pkg/media/`, `backend_golang/pkg/r2gc/gc.go`, `backend_golang/cmd/r2gc/main.go` | Upload pipeline, SHA-256 dedup, GC 24 jam |
| **Controller & Service Studio (Go)** | `backend_golang/routes/api.go`, `controllers/author/{classic_studio_controller.go,au_schema_controller.go,upload_controller.go}`, `controllers/reader/{classic_reader_controller.go,reading_controller.go}`, `services/{unlock_service.go,episode_content_guard.go}` | Endpoint author/reader, paywall, guard publish |
| **Migrasi DB Studio** | `backend_golang/migrations/{000021_add_au_formats_and_author_pro,000022_extend_au_modern_studio,000025_unify_au_classic_studio_and_r2_gc}.up.sql` | Hanya additive, tanpa `DOWN` |
| **Classic Studio Web** | `web_app/app/author/episodes/[id]/classic-studio/page.tsx`, `web_app/components/studio/classic/{ClassicStudioWorkspace.tsx,ClassicSlideCanvas.tsx,ClassicChatSlideCanvas.tsx,ClassicPostSlideCanvas.tsx,ClassicEditorialSlideCanvas.tsx,ClassicImageSlideCanvas.tsx,ClassicFase6SlideCanvas.tsx}` | Composer 1 layar, capture 2x `1080px`, inspector Fase 2-6 |
| **Modern Studio & Reader Web** | `web_app/app/author/episodes/[id]/modern-studio/page.tsx`, `web_app/app/classic-playground/page.tsx`, `web_app/components/reader/{ClassicCarouselReader.tsx,modern-phone-player.tsx,reading-view.tsx}`, `web_app/lib/{au-schema.ts,au-classic-schema.ts,classic-render-engine.ts,api-client.ts,auth-store.ts}` | Hub, studio web, carousel reader, phone player |
| **Classic Studio Mobile** | `frontend/lib/features/author/screens/classic_studio_screen.dart`, `frontend/lib/features/author/studio/{classic_studio_logic.dart,classic_canvas_chrome.dart,classic_slide_canvas.dart,classic_chat_slide_canvas.dart,classic_post_editor_panel.dart,classic_post_slide_canvas.dart,classic_studio_sheets.dart,classic_qc_carousel_sheet.dart,classic_capture_engine.dart,classic_playground_screen.dart}` | Paritas QC-9 + capture queue `maxConcurrent=2` |
| **Modern Studio & Reader Mobile** | `frontend/lib/features/author/screens/{au_builder_placeholder_screen.dart,modern_studio_screen.dart}`, `frontend/lib/features/author/widgets/{au_device_editor.dart,au_home_screen_editor.dart,au_flow_editor.dart}`, `frontend/lib/features/reader/{screens/reading_screen.dart,widgets/modern_phone_player.dart,widgets/modern_player_flow.dart}` | Hub, wizard 5 langkah, widget modular v2, phone player |
