# AU Classic Overhaul: In-App iFake-Grade Studio, Unified Horizontal Carousel Reader & R2 Anti-Bloat Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use `superpowers:executing-plans` (or subagent-driven task execution) to implement this plan phase-by-phase, verifying tests after each task.

**Goal:** Menyatukan seluruh output **AU Classic** (baik hasil *Quick Image Upload* maupun buatan **Studio AU Classic in-app**) menjadi rangkaian **foto slide 1080 px ber-rasio seragam** (`4:5` default) di tabel `cnt_pages` yang dinikmati reader lewat **carousel swipe horizontal** ala Instagram di Flutter & Next.js Web - didukung studio mandiri setara iFake (+ alat pendampingnya) tanpa langganan eksternal dan arsitektur **Cloudflare R2 anti-bengkak**.

**Architecture:** Satu sumber kebenaran per panel adalah dokumen JSON berversi (`classic_panels.doc_json` di PostgreSQL JSONB) yang merujuk **Live-Linked Cast** (`classic_characters.char_key`) sehingga edit nama/avatar/@handle satu karakter otomatis menandai `stale` semua panel terkait untuk dirender ulang. Flutter (`RepaintBoundary`) dan Next.js Web (`html-to-image`) me-render dokumen yang sama pada kanvas logis tetap (`540 pt` × `pixelRatio 2.0` → lebar `1080 px`), mengunggah hasil terkompresi (WebP/JPEG/PNG cerdas) lewat endpoint server ke `sys_media_objects` ber-deduplikasi SHA-256 + R2, lalu menyinkronkannya ke `cnt_pages`; **Reader** di kedua platform tidak lagi merender JSON live secara vertikal melainkan menampilkan **horizontal swipe carousel** seragam atas `cnt_pages` (kecuali fallback baca-saja untuk episode *legacy* lama yang belum punya `cnt_pages`).

**Tech Stack:** Go 1.25 + Gin + GORM + pgx (`backend_golang`), PostgreSQL (`000025+`), Cloudflare R2 + Proxy LRU + Redis, Flutter (`frontend`, `dart:ui` / `RepaintBoundary` / `flutter_image_compress` / `screenshot` / `archive`), Next.js 16 + React 19 + Tailwind v4 + TypeScript (`web_app`, `html-to-image` / `jszip` / `embla-carousel-react`).

---

## 1. Audit Kondisi Nyata Codebase vs Target (Root Cause)

Berdasarkan inspeksi langsung pada kode saat ini:

| Lapisan | File Saat Ini | Masalah / Gap Saat Ini | Target Baru |
|---|---|---|---|
| **Backend Guard & Save** | `backend_golang/services/episode_content_guard.go:45-52`<br>`backend_golang/services/episode_service.go:114-135, 375-425`<br>`backend_golang/pkg/r2/au_store.go:175-217` | 1. Publish Classic mengizinkan `cnt_pages` kosong asal `au_script != ""`.<br>2. Setiap simpan draft via `StoreAuDocument` menulis objek JSON UUID baru di R2 (`au-modern/episodes/...-<uuid>.json`) tanpa menghapus versi sebelumnya (bocor R2!). | 1. Publish Classic WAJIB punya `>= 1` `cnt_pages` & `0` panel `stale`/`failed`.<br>2. Dokumen panel (`1-4 KB` tanpa base64) disimpan di PostgreSQL JSONB (`classic_panels.doc_json`), **nol blob JSON orphan di R2**. |
| **Backend Media & R2** | `backend_golang/pkg/media/image.go`<br>`backend_golang/controllers/author/upload_controller.go:274-304`<br>`backend_golang/controllers/shared/image_proxy_controller.go:55` | 1. `DeletePage` hanya menghapus baris DB, objek R2 tidak pernah dibersihkan (komentar L295-298).<br>2. Tidak ada deduplikasi SHA-256 (aset/wallpaper/slide kembar di-upload berulang).<br>3. `imageKeyPrefixes` hanya `episodes/`, `avatars/`, `banners/`, `covers/`. | 1. Registry `sys_media_objects` (SHA-256 dedup + `ref_count` + `grace_until` + GC terjadwal).<br>2. Tambah prefix aman `classic/` di `imageKeyPrefixes` & `validImagePath`.<br>3. Export ZIP di-stream langsung di Go HTTP tanpa menumpuk file `.zip` di R2. |
| **Flutter Author Studio** | `frontend/lib/features/author/screens/classic_studio_screen.dart`<br>`frontend/lib/features/author/screens/episode_management_screen.dart:595-696` | 1. Studio hanya menyimpan JSON legacy `{'blocks': _blocks}` via `PATCH author/episodes/:id`, tidak pernah me-render foto ke `cnt_pages`.<br>2. Skin terbatas (15 item dropdown lama), belum setara skema v2 Web apalagi fitur iFake penuh. | Studio iFake-grade satu layar + strip slide + Live-Linked Cast + `RepaintBoundary` (`pixelRatio: 2.0`) -> upload render & sync `cnt_pages` + export PNG/ZIP lokal. |
| **Web Author Studio** | `web_app/lib/au-classic-schema.ts` (39 skin / 11 kategori sudah ada)<br>`web_app/app/author/episodes/[id]/classic-studio/page.tsx:432-470` | Sudah punya skema v2 (`resolveClassicCharacter`, `notificationBanner`, `visualEffect`, `watermark`), **tetapi** `handleSaveDraft` hanya menyimpan `au_script` JSON, belum me-render gambar ke `cnt_pages` atau mengunci rasio kanvas `540 px`. | Pertahankan & tingkatkan skema v2 + composer iFake-grade + render DOM offscreen `540 px` lewat `html-to-image` (`pixelRatio: 2.0`, font lokal `Inter`, aset via `/api/images/...`) -> `render-upload` ke `cnt_pages`. |
| **Flutter Reader** | `frontend/lib/features/reader/screens/reading_screen.dart:616-638`<br>`frontend/lib/features/reader/widgets/modern_phone_player.dart:226` (`ClassicAuBlockList`) | **Terbelah dua**: jika `_pages` terisi -> `PageView.builder` (geser samping); jika `_pages.isEmpty && _extractClassicBlocks().isNotEmpty` -> `ClassicAuBlockList` (`ListView` vertikal!). | **100% Unified Carousel**: `PageView.builder` horizontal untuk semua episode Classic (baik hasil Quick Upload maupun Studio), `ClassicAuBlockList` hanya fallback read-only untuk episode *legacy* sebelum migrasi. |
| **Web Reader** | `web_app/components/reader/reading-view.tsx:712-740` | Bahkan `pages` di Web dirender vertikal (`<div className="space-y-3">`), dan `blocks` dirender live HTML `<ClassicAuRenderer>` vertikal! | **Horizontal Carousel Reader** (Embla / pointer swipe + arrow key + `?panel=` deep-link + toolbar bookmark/komentar/share per `panel_id`), preview terkunci 1 slide bila episode berbayar. |

---

## 2. Arsitektur Target & Alur Unified AU Classic

```mermaid
flowchart LR
    subgraph AUTHOR["Author Studio (Flutter Mobile & Next.js Web)"]
        direction TB
        TRY["Editor Langsung Terbuka<br/>(Coba tanpa login di local storage)"]
        CAST["Live-Linked Cast Roster<br/>(Nama, @handle, avatar crop, verified, role)"]
        MODE["Composer 1-Layar ala iFake<br/>Chat | Social Post | Narasi | Call | Lockscreen | Story | Foto"]
        PRE["Live Preview Instan<br/>(Kanvas Logis 540pt, rasio 4:5 / 1:1 / 3:4 / 9:16)"]
        EXP["Export Lokal<br/>PNG 1080px / ZIP (0 byte R2)"]
        TRY --> MODE --> PRE
        CAST -. "resolve char_key" .-> MODE
        MODE --> EXP
    end

    subgraph QUICK["Quick Image Upload (Sudah Ada)"]
        UP_IMG["Upload Foto Jadi / Collage<br/>+ Crop ke Rasio Episode"]
    end

    subgraph PIPELINE["Backend Go 1.25 + Media Pipeline"]
        API_SAVE["PATCH /panels/:id<br/>Simpan doc_json (JSONB) + doc_hash"]
        API_REND["POST /panels/:id/render-upload<br/>Render WebP/JPEG 1080px (hanya panel dirty)"]
        DEDUP["SHA-256 Dedup Registry<br/>(sys_media_objects + ref_count)"]
        R2[("Cloudflare R2 + CDN Proxy<br/>img.altverse.web.id")]
        DB_PAGES[("PostgreSQL<br/>classic_panels <-> cnt_pages")]
        GC["GC Worker Terjadwal<br/>Hapus R2 saat ref_count=0 > 24j"]
        GUARD["Publish Guard<br/>Wajib >=1 page & 0 stale/failed"]

        API_SAVE --> DB_PAGES
        API_REND --> DEDUP --> R2
        DEDUP --> DB_PAGES
        DB_PAGES --> GUARD
        DEDUP -. "grace expired" .-> GC -. "r2.Delete" .-> R2
    end

    subgraph READER["Reader Unified (Flutter & Next.js Web)"]
        CAR["Horizontal Carousel Swipe<br/>PageView / Embla (1080x1350 penuh)"]
        ACT["Aksi per Slide (?panel=uid)<br/>Bookmark, Komentar Thread, Share, Progress"]
        TELE["Qualified Read Analytics<br/>(Dwell >= 3 detik + >= 1 slide terlihat)"]
        CAR --> ACT --> TELE
    end

    PRE -- "Simpan Panel / Publish (dirty only)" --> API_REND
    UP_IMG -- "POST /uploads/media -> sync panel" --> DEDUP
    DB_PAGES -- "GET /episodes/:id/read" --> CAR
    R2 -- "Immutable CDN cache" --> CAR
```

### Keputusan Kunci Penyelarasan (Menghindari Over-Engineering & Kesalahan Skema)
1. **Memakai `BIGSERIAL` (`uint64`) mengikuti skema Altverse nyata** (`cnt_series`, `cnt_episodes`, `cnt_pages`), bukan memigrasi PK ke UUID; namun memakai `panel_uid` (`uuid v4` string) dan `char_key` untuk referensi JSON stabil & deep-link `?panel=<panel_uid>`.
2. **Menyinkronkan `classic_panels` ke `cnt_pages`**: setiap panel Studio atau Upload Foto memiliki tepat satu baris `cnt_pages` aktif yang sinkron urutannya (`page_number = position`). Dengan begitu, seluruh mekanisme **paywall preview (`previewPages`)**, **`pages_count` badge di discover (`fillPagesCount`)**, dan **reader carousel** berjalan seragam tanpa dua sistem terpisah.
3. **Menjaga kesederhanaan & flow manusiawi author (tanpa pengulangan melelahkan):** tidak memakai 3-zone workspace ala austories (rail + outline + inspector kaku). Mengikuti alur nyata author (`FLOW-AUTHOR-AU-CLASSIC.md`): langsung mengetik dialog ke bubble dengan 1 tangan di HP, menggunakan **Live-Linked Cast** + **Album Aset Series**, **Lanjut ke Slide Baru (Carry Context)** agar author mengatur sendiri titik potong ketegangan tanpa setup ulang, **Pratinjau QC Reread** sebelum terbit, serta memakai istilah akrab author (**Part/Episode**, **Slide/Foto**, **Cast & Face Claim**, **Masterlist**), bukan jargon teknis seperti "Blok/Elemen".
4. **Kompatibilitas Episode Lama**: episode AU Classic lama yang terlanjur terbit hanya dengan `au_script` JSON dan `cnt_pages = 0` tetap terbaca lewat fallback read-only (tidak rusak mendadak), dan author mendapat tombol 1-klik **"Konversi ke Slide Carousel"** di studio untuk me-render otomatis semua blok lamanya menjadi `cnt_pages`.

---

## 2.1 Korelasi Flow Nyata Author: Memangkas Pengulangan yang Melelahkan

Berdasarkan riset *end-to-end workflow* author AU Classic (`FLOW-AUTHOR-AU-CLASSIC.md`, 12 langkah dari ide hingga update), mayoritas kelelahan (*burnout*) author bukan datang dari menulis cerita, melainkan dari **5 pengulangan mekanis lintas aplikasi**. Tabel ini memetakan penghapusan tiap beban tersebut tanpa merusak kebiasaan inti author:

| Langkah & Keluhan Nyata Author | Penyebab Kelelahan di Luar Altverse | Solusi Konkret di Studio Altverse (Tanpa Pengulangan) |
|---|---|---|
| **1. Daftar ulang karakter 3–5×** (`10–25 mnt/karakter` di iFake, TwiNote, PhotoNote, Funsta) | Nama, `@handle`, avatar harus diketik ulang di setiap app & setiap pindah adegan. | **Live-Linked Cast Roster (`classic_characters`)**: isi 1× per Series -> otomatis tersedia di Chat, X/Threads, IG, Lockscreen, Call di seluruh episode. Edit nama/foto 1× otomatis menandai slide terkait untuk re-render. |
| **2. Galeri HP bercampur foto pribadi & upload gambar berulang** (Pinterest -> galeri pribadi -> cari ulang tiap part) | Aset foto karakter, meme reaksi, dan background kamar/kafe tertumpuk di galeri HP tanpa album khusus AU. | **Album Aset Series (`classic_series_assets`)**: foto face claim & properti adegan tersimpan terorganisir di dalam proyek Series dan langsung **dedup SHA-256** (`sys_media_objects` - pakai ulang di 20 part memakan **0 byte R2 ekstra**). |
| **3. Ketik ulang naskah & ulang percakapan jika 1 bubble terlewat** (tidak ada reorder di iFake) | Di iFake 1 pesan lupa disisipkan memaksa buat ulang seluruh percakapan; dialog di Notes harus diketik dua kali. | **Direct-to-Bubble One-Tap Composer**: bar cepat satu tangan (pilih avatar chip Cast di bawah -> ketik -> Kirim langsung ke preview) + **Drag Reorder / Sisip Pesan di Tengah** + tombol opsional **Quick Paste Naskah** + laci **Catatan Outline Part** (tanpa memaksa form naskah!). |
| **4. Setup ulang status bar, font, & potong adegan ke slide berikutnya** | Setiap screenshot baru harus set ulang nama kontak, jam/baterai, operator, wallpaper, lalu resize 1-per-1 ke `4:5` di Canva/Grid Maker. | **Kanvas terkunci rasio episode (`4:5` default `1080×1350`)** tanpa resize manual + **Clone Setting dari Part Sebelumnya** + tombol **"Potong -> Slide Baru (Lanjut Adegan)"** yang mewarisi skin, kontak/grup, wallpaper, dan status bar slide sebelumnya (+1 menit otomatis) hanya dengan 1 ketuk. |
| **5. Rakit urutan galeri, QC baca ulang, tulis Masterlist & posting promo manual** | Takut salah pilih urutan di galeri saat upload IG/X; buat thread Masterlist manual di Carrd/X; bingung cara hapus watermark iFake. | **Strip Slide Episode (`1/12`) + Modal QC Reread Carousel** (baca geser persis tampilan pembaca sebelum Publish) + **Masterlist Episode Otomatis** di halaman Series + **Export 1-Klik Paket Promo (PNG/WebP/ZIP berurutan + template caption & disclaimer fiksi)** agar bebas posting ke IG/X sambil tetap terbit di Altverse. |

---

## 3. Arsitektur Cloudflare R2 Anti-Bengkak ("R2 Agar Tidak Membengkak")

Masalah penyimpanan R2 saat ini teridentifikasi langsung di kode (`pkg/r2/au_store.go:198`, `services/episode_service.go:132`, `controllers/author/upload_controller.go:295`). Plan ini menerapkan **6 Lapisan Pengaman R2**:

### Lapisan 1: Smart Codec & Resolusi Tetap `1080 px` (Hemat ~75-85% per Slide)
- Kanvas logis `540 pt` (`pixelRatio: 2.0`) -> tepat **`1080 px` lebar** (`1080×1350` untuk `4:5`, `1080×1080` untuk `1:1`, `1080×1440` untuk `3:4`, `1080×1920` untuk `9:16`).
- **Pemilihan format render cerdas di klien** (sudah didukung `pkg/media/detect.go:25` dan `image_proxy_controller.go:62`!):
  - **Mode Foto / Wallpaper / Lockscreen / IG Post / Collage** -> Encode **WebP Q86–88** (fallback **JPEG Q88** di Safari lama jika WebP canvas gagal). Ukuran rata-rata **`120–280 KB`** per slide (vs `1.5–4 MB` jika PNG!).
  - **Mode UI Chat / Tweet / Notes polos** -> Encode **WebP Q90** (tajam untuk teks/ikon tanpa artefak JPEG nyamuk), rata-rata **`70–180 KB`**.
- **Aturan `pkg/media/policy.go` khusus slide Classic**:
  - Jika hasil upload adalah WebP/JPEG `<= 1.5 MB` dengan dimensi valid `width == 1080` (atau sesuai rasio episode), loloskan dengan `passthrough` (`PassThroughUnderBytes` dinaikkan ke `500 KB` untuk key berformat WebP/JPEG yang sudah sesuai dimensi agar server **tidak men-decode/re-encode ke JPEG ulang** atau membesar jadi PNG).
  - Tolak file > `2 MB` untuk satu slide rendered hasil studio (indikasi bug klien mengirim PNG tak terkompresi).

### Lapisan 2: Deduplikasi Konten SHA-256 (`sys_media_objects`)
- Sebelum `r2.Put(...)`, backend menghitung hash `SHA-256` dari byte final yang sudah diproses `pkg/media`:
  - Jika `sha256` + `mime_type` sudah ada di `sys_media_objects` dengan `status = 'active'`: **JANGAN upload ulang ke R2**! Cukup increment `ref_count = ref_count + 1` dan kembalikan `r2_key` yang sudah ada.
  - Dampak besar untuk AU Classic: panel hasil *Duplicate-First*, background/wallpaper berulang antar 15 slide chat, avatar karakter yang sama, dan re-upload gambar identik **memakan 0 byte tambahan di R2**.

### Lapisan 3: Hentikan Kebocoran Blob `.json` Draft ke R2
- Mengubah cara simpan dokumen panel AU Classic: `classic_panels.doc_json` disimpan langsung di PostgreSQL `JSONB` (hanya teks/ID/key R2, `~1–4 KB` terkompresi Postgres TOAST, jauh lebih kecil dari overhead HTTP S3 + menyimpan 50 versi draft JSON orphan di `au-modern/episodes/`!).
- Tetap jalankan sanitasi `OffloadInlineMedia` di `pkg/r2/au_store.go` sebelum menulis `doc_json` ke DB sehingga **string `data:...;base64` tidak pernah bisa masuk PostgreSQL**.

### Lapisan 4: Dirty-Only Render & Autosave Pintar (Zero Render Spam)
- Saat author mengetik di editor -> **hanya update preview DOM/Widget lokal (0 request R2)**.
- **Autosave tiap beberapa detik** hanya mengirim JSON ke `PATCH /author/panels/:id` (menghitung `doc_hash = sha256(canonical(doc_json) + cast_revision + settings_hash)`).
- Upload gambar render (`POST /author/panels/:id/render-upload`) hanya dijalankan saat:
  1. Author menekan **Simpan Panel**, berpindah slide setelah melakukan perubahan, atau saat **Batch Pre-Publish** khusus panel yang `render_status != 'rendered'` (yakni `pending`/`stale`/`failed`).
  2. Jika author mengubah 1 karakter di Roster Cast, backend menandai panel pemakai karakter itu `stale` secara instan; klien hanya me-render ulang saat studio dibuka / menjelang Publish - dan panel yang `doc_hash`-nya identik dengan hasil render sebelumnya langsung memakai file lama.

### Lapisan 5: Tanpa Thumbnail R2 Terpisah + Streaming Export ZIP (0 Byte R2)
- **Thumbnail Strip Studio**:
  - Tidak perlu menyimpan file `_thumb.jpg` kedua di R2 jika ukuran WebP 1080p hanya ~100–200 KB **dan** Flutter (`CachedNetworkImage` `memCacheWidth: 270`) / Web (`<img>` cache CDN immutable) sudah men-cache. *(Opsional hanya jika performa strip >50 panel melambat di HP low-end: thumbnail lokal di-cache di temporary dir klien atau Cloudflare Image Resizing jika domain Pro aktif, sehingga R2 tetap menyimpan **1 objek per slide**, bukan 2!)*
- **Export ZIP**:
  - Di Web (`jszip`) dan Flutter (`archive`): **100% dirakit di perangkat author** dari aset yang sudah ada / di-cache (0 beban backend, 0 byte R2!).
  - Di Endpoint Server (`GET /author/episodes/:id/export-zip`): stream `archive/zip` langsung ke `c.Writer` (`io.Pipe` sambil membaca stream dari R2) -> **0 file ZIP ditulis ke R2**, tidak butuh lifecycle cleanup untuk folder `classic/exports/`.

### Lapisan 6: Decrement Referensi & Garbage Collector R2 (`cmd/r2gc`)
- Menutup celah di `upload_controller.go:295` dan `episode_service.go:466`:
  - Saat panel digambar ulang dengan hash berbeda, panel dihapus, halaman dihapus (`DeletePage`), episode di-soft-delete melewati masa retensi (mis. 7 hari), atau avatar diganti -> backend memanggil `MediaRegistry.ReleaseRef(oldR2Key)`.
  - Ketika `ref_count <= 0`, baris `sys_media_objects` diset `status = 'pending_gc'` dengan `grace_until = NOW() + INTERVAL '24 hours'` (masa aman bila DB rollback / undo).
  - Job terjadwal harian (worker di Go + endpoint/CLI `cmd/r2gc`) memverifikasi ulang tidak ada referensi aktif di `cnt_pages`, `classic_panels`, `classic_characters`, `cnt_series.cover_url`, `usr_users.avatar_url`, lalu memanggil `r2.Delete(ctx, key)` dan mencatat audit log byte yang dihemat.

### Perbandingan Proyeksi Pemakaian R2 (Per 1 Episode = 15 Slide)
| Skenario | Jumlah Objek R2 / Episode | Estimasi Ukuran R2 / Episode | 1.000 Episode |
|---|---|---|---|
| **Tanpa Anti-Bloat** (PNG 2MB/slide + 30x edit ulang + JSON draft UUID + thumb + ZIP) | ~500+ objek (kebanyakan orphan) | ~800 MB – 1.2 GB | **~1 TB** |
| **Dengan Rancangan Plan Ini** (WebP/JPEG 150KB + dedup SHA-256 + dirty-only + JSONB + stream ZIP + GC 24j) | ~15–20 objek aktif (orphan terhapus dalam 24j) | **~2.5 – 4.0 MB** | **~3.2 GB** (**hemat >99%**) |

---

## 3.1 Keamanan Ekstra, Validasi Ketat & Anti-Bypass (Audit `007`)

Prinsip **Zero-Trust Validation**: jangan pernah memercayai payload dari klien web/mobile pada batas kepercayaan (*trust boundaries*) - baik untuk endpoint Studio AU Classic yang baru maupun celah keamanan yang ditemukan pada audit lintas Backend Go, Next.js Web, dan Flutter:

1. **Penutupan Celah Media, Path Traversal & XSS (`backend_golang` & `web_app`):**
   - **Next.js `/api/images/[...path]/route.ts`:** Terapkan prefix allowlist bucket R2 yang identik dengan backend Go (`episodes/`, `avatars/`, `banners/`, `covers/`, `classic/`) sehingga prefix privat (seperti `proofs/`) tidak bisa diakses lewat route gambar; wajibkan allowlist MIME raster/audio aman (`image/jpeg`, `image/png`, `image/webp`, `image/gif`, `audio/mpeg`, `audio/mp4`, `audio/wav`, `audio/ogg`), tolak `image/svg+xml`/HTML, dan sertakan header `X-Content-Type-Options: nosniff` + `Content-Security-Policy: default-src 'none'; sandbox`.
   - **Next.js `/api/proxy/[...path]/route.ts`:** Perketat validasi segmen selain `..` dan prefix `/` - tolak juga `\`, `@`, `?`, `#`, `%00`, dan `//` untuk mencegah path/scheme confusion ke backend.
   - **Sanitasi URL & CSS Injection di Web (`web_app/lib/api-client.ts`, `modern-phone-player.tsx`, `classic-au-renderer.tsx`):** Hentikan kebiasaan `resolveMediaUrl` meloloskan semua `data:` URL secara mentah (yang membuka XSS `data:image/svg+xml` / `data:text/html`); gunakan whitelist ketat (`https:`, `/api/images/...`, dan `data:image/(png|jpeg|jpg|webp|gif);base64,` hanya bila dibutuhkan untuk preview sementara). Bungkus interpolasi `wallpaperUrl` di dalam CSS `url(...)` dengan helper `safeCssUrl(...)` agar tanda kutip, kurung, backslash, dan kontrol karakter tidak pernah bisa menyuntikkan CSS baru. Pastikan seluruh tag `<img>` di renderer melewati `resolveMediaUrl`.
   - **Image Proxy Sniffing & Sandbox (`backend_golang/controllers/shared/image_proxy_controller.go`):** Pada `proxyImageContentType`, prioritaskan sniffing magic bytes sample (`http.DetectContentType` / validator header biner) sebelum menerima `declared` MIME, tolak SVG/HTML pada endpoint raster, dan tambahkan header `Content-Security-Policy: default-src 'none'; sandbox` pada `serveBytes` & `serveStreamed`.

2. **Pengetatan Validasi Backend Episode, Series & Upload (`backend_golang`):**
   - **Satukan Path Validator Media (`services/episode_service.go`, `services/series_service.go`, `controllers/author/upload_controller.go`):** Saat ini `EpisodeService.Create`/`Update` mem-bypass `validImagePath` dan batas `maxPagesPerEpisode = 100` pada `ImageURLs` serta menerima `MusicPath` sebarang. Pindahkan validator path (`prefix` + ekstensi + larangan `..`, `:`, `?`, `#`) ke package terpusat agar dipakai oleh `UploadController`, `EpisodeService`, dan `SeriesService` (`CoverURL`, `BannerURL`, avatar `Characters`).
   - **Reorder & Body Limit (`upload_controller.go`, `series_controller.go`):** Pada `UploadController.ReorderPages`, wajibkan payload non-kosong, batas `Order >= 1 && <= 100`, tolak nomor duplikat, dan verifikasi kepemilikan (`ownership`) setiap `p.ID`. Pada `SeriesController.UpdateSeries`, ganti `io.ReadAll` tak terbatas dengan batas eksplisit (`DefaultJSONBodyLimit = 2 MiB`) dan gagalkan request (`400 Bad Request`) bila JSON `PhoneConfig` rusak alih-alih mengabaikan error saat merge passcode.
   - **Validasi Skema AU Modern & Classic (`pkg/modernau/validate.go`, `episode_service.go`, `classic_studio_service.go`):** Tambahkan validasi batas panjang string, jumlah item maksimal, serta validasi rekursif skema URL bersarang di `PhoneDoc`/`ScriptDoc`. Aktifkan validasi terstruktur untuk `AuScript` episode `classic` juga (tidak lagi dilewati).

3. **Penutupan Bypass Paywall, Draft Visibility & Progress (`backend_golang`):**
   - **`AuProgressController.Save` (`controllers/reader/au_progress_controller.go`):** Saat ini hanya memeriksa keberadaan `WHERE id = ?` di `cnt_episodes` tanpa `ensureTrackable`. Perbaiki agar **wajib** melalui `ensureTrackable` (status published, kesesuaian `series_id`, dan verifikasi unlock episode berbayar/terkunci) serta tambahkan validasi batas nilai numerik & panjang array state.
   - **`VerifySeriesPasscode` / `VerifyPasscode` (`episode_service.go`, `reading_controller.go`):** Tambahkan pengecekan visibilitas series (series `draft` hanya bisa diuji pemilik/admin) dan batas panjang passcode eksplisit (`max len`) di atas rate limit `BucketPasscode`.

4. **Zero-Trust Khusus Studio AU Classic & Perlindungan Rate Limit Global:**
   - **Ownership & Integritas Aset:** Verifikasi kepemilikan `author_id` & `series_id` pada setiap mutasi `classic_panels` (`panel_uid`), `classic_characters` (`char_key`), dan `classic_series_assets`; `POST /author/panels/:id/render-upload` wajib cocok `doc_hash`, magic bytes WebP/JPEG, ukuran file `<= 2 MB`, serta dimensi `1080px` sesuai `classic_aspect_ratio`.
   - **Anti-Pemalsuan & Watermark Wajib:** Tolak skin terlarang (dokumen resmi/finansial), jalankan `OffloadInlineMedia` agar nol `base64`/`data:` tersimpan di JSONB, bersihkan karakter kontrol/bidi pada watermark author (maks 48 karakter), dan pertahankan label `"Altverse · Cerita Fiksi"` tanpa opsi hapus lewat API.
   - **Baseline Global Rate Limit (`backend_golang/cmd/main.go`):** Selain bucket khusus (`BucketWrite`, `BucketFinancial`, `BucketUpload`, `BucketPasscode`), tambahkan rate limiter IP global ringan di router root / endpoint baca-pencarian publik agar scraping & flood tidak menguras DB/R2 saat skala ratusan ribu user.

---

## 3.2 Optimasi Load, DB Indexing, Caching Multi-Layer & Anti-Memory-Leak (Skala 100rb+ User & Jutaan Karya)

Dirancang agar sistem tetap cepat, hemat RAM, dan bebas crash saat melayani ratusan ribu pengguna aktif dengan jutaan panel & gambar:

1. **Tutup Kebocoran Memori & Bug Concurrency Cache di Go (`backend_golang`):**
   - **Ganti `auDocCache sync.Map` (`pkg/r2/au_store.go`):** `sync.Map` tanpa eviksi akan terus membesar hingga server Go mengalami OOM saat jumlah karya mencapai jutaan. Ganti dengan **Bounded LRU Cache** berbasis batas byte (`AU_DOC_CACHE_BYTES`, mis. default 64–128 MB) + TTL, dan batasi pembacaan body R2 pada `ResolveAuDocument` menggunakan `io.LimitReader(st.Body, maxDocBytes+1)` alih-alih `io.ReadAll` tak terbatas.
   - **Perbaiki `LRUCache` (`pkg/cache/lru.go`):** Hilangkan race condition lock-upgrade pada `Get` (`RLock -> RUnlock -> Lock` sebelum `MoveToFront`) agar aman di bawah beban baca-tulis konkuren tinggi, dan tambahkan guard `maxBytes <= 0` di `Put`.

2. **Eliminasi N+1 Query & N+1 R2 Fetch pada List, Episode & Discover (`backend_golang`):**
   - **Light Projection untuk Daftar Series & Episode (`services/series_service.go`, `services/episode_service.go`):** Hentikan pemanggilan `hydrateSeries` pada `SeriesService.List` dan hidrasi R2 `AuScript` per baris pada `EpisodeService.ListBySeries`. Endpoint daftar cukup memakai proyeksi ringan PostgreSQL (**0 panggilan HTTP R2 saat browsing feed/daftar part**). Di Studio Classic, daftar strip slide hanya mengambil metadata ringan (`id`, `panel_uid`, `position`, `mode`, `skin`, `render_status`, `render_r2_key`, `doc_hash`) dan memuat `doc_json` penuh secara on-demand atau terpaginasi.
   - **Batch Query & Singleflight Cache di Discover (`controllers/reader/discover_controller.go`):** Hapus loop N+1 `seriesSvc.GetByID(id)` di `loadTrendingDaily`, `loadLatestUpdates`, dan `getPersonalizedRecommendations`; ganti dengan 1 query batch `GetSeriesSummariesByIDs(ids)` (`WHERE id = ANY($1)`) yang dibungkus cache Redis/in-memory ber-TTL singkat (30–120 detik) dengan *singleflight* untuk mencegah *cache stampede*.

3. **DB Indexing Skala Jutaan Baris & Proteksi Pool (`backend_golang/internal/database/`):**
   - **Perkuat `EnsureRuntimeIndexes` (`indexes.go`):** Selain 26 B-tree dasar yang sudah ada, tambahkan ekstensi & indeks penting:
     - `CREATE EXTENSION IF NOT EXISTS pg_trgm` + indeks **GIN (`gin_trgm_ops`)** untuk pencarian `ILIKE '%q%'` di `series_repository.go` & `discover_controller.go` agar tidak memindai jutaan baris secara sekuensial.
     - Indeks berbasis waktu untuk query ranking harian pada `trc_views_log (viewed_at DESC, episode_id)`, indeks foreign/filter pada `soc_comments` & `cnt_series_genres`, serta indeks `classic_panels` / `sys_media_objects` dari migrasi `000025`.
     - Terapkan **Keyset / Cursor Pagination** pada feed Discover & daftar episode/komentar panjang agar performa halaman 500 tetap konstan seperti halaman 1.
   - **Database Timeout & Connection Pooling (`postgres.go`):** Tambahkan `statement_timeout` per koneksi (mis. `5s`–`10s`) di samping `DB_MAX_OPEN_CONNS`/`DB_MAX_IDLE_CONNS` serta `ConnMaxLifetime`/`ConnMaxIdleTime` agar query bermasalah tidak menyandera seluruh pool koneksi, dan siapkan kompatibilitas **PgBouncer (transaction pooling)** di produksi.

4. **Caching & Streaming Multi-Layer di Next.js Web (`web_app`) & CDN:**
   - **Streaming Proxy & Edge Immutable Cache (`web_app/app/api/images/[...path]/route.ts`):** Hentikan pemuatan seluruh gambar ke memori Node lewat `upstream.arrayBuffer()`; stream langsung `upstream.body` dengan `Cache-Control: public, max-age=31536000, immutable` (memanfaatkan key konten berbasis hash/unik) dan teruskan `ETag`.
   - **Bounded Cache di Browser/Client (`web_app/lib/api-client.ts`):** Ubah `freshCache` dan `staleCache` `Map` agar memiliki batas maksimal entri (mis. 200 & 250 dengan eviksi LRU) supaya tidak bocor memori pada sesi tab panjang.
   - **Carousel Windowing:** Preload hanya `currentIndex ± 1` saat pembaca menggeser slide AU Classic; jangan mengunduh seluruh 50–100 gambar episode di detik pertama.

5. **Caching & Pengamanan RAM di Flutter Mobile (`frontend`):**
   - **Batas Global Image Cache (`frontend/lib/main.dart`):** Atur batas eksplisit `PaintingBinding.instance.imageCache.maximumSize` & `maximumSizeBytes` (mis. maks ~100 MB / 120 entri) agar perangkat RAM kecil tidak crash OOM saat scrolling cepat.
   - **Optimalisasi Reader & Studio (`reading_screen.dart`, `api_service.dart`, `classic_capture_engine.dart`):** Pertahankan `_getCache <= 200`, `_staleCache <= 250`, dan `maxConnectionsPerHost = 6` di `api_service.dart`; pertahankan `ResizeImage` (`memCacheWidth`) + `_prefetchAround` jendela `±2` slide + `_prunePrefetchBookkeeping` di `reading_screen.dart`; serta wajibkan `try/finally` memanggil `ui.Image.dispose()` di setiap iterasi render batch studio dengan konkurensi maksimal `2` pekerjaan paralel.

---

## 4. Kontrak Bersama & Skema Data (`contracts/` & PostgreSQL)

### 4.1 Kontrak JSON Tunggal (`contracts/`)
Ikuti pola kontrak AU Modern (`backend_golang/controllers/author/au_schema_controller.go`):
1. `contracts/classic-panel-schema.json`: daftar `categories`, `skins` (dimulai dari skin inti teruji: 8 Chat `whatsapp`, `imessage_ios26`, `imessage`, `ig_dm`, `line`, `telegram`, `messenger`, `discord`; 5 Social Post `twitter_x`, `threads_post`, `ig_post`, `facebook`, `tiktok_post`; 7 Narration `notes_light`, `notes_dark`, `sticky_yellow`, `novel_paper`, `ruled_paper`, `kraft_paper`, `photo_canvas`; Call `ios_audio`, `ios_video`, `group_call`; `ios_lockscreen`; `ig_story`, `photo_collage`, `upload_image`, `cover_title`), `aspect_ratios` (`4:5`, `1:1`, `3:4`, `9:16`), aturan validasi panjang teks & maks 100 panel/episode, serta daftar tipe konten terlarang (anti-pemalsuan bukti transaksi bank/identitas resmi).
2. `contracts/classic-panel-tokens.json`: dimensi logis (`logicalWidth: 540`, heights `675/540/720/960`, `pixelRatio: 2.0`), warna bubble eksak per skin (light/dark), font `Inter` sizes/lineHeights, radius sudut, tinggi status bar & safe padding (`safeInset: 30pt` agar teks aman 60px di output 1080px).
3. Sajikan lewat endpoint **`GET /api/v1/author/classic/schema`** dan sinkronkan test paritas 3 bahasa (Go, TypeScript, Dart).
4. Perbaiki **`GET /api/v1/author/uploads/limits`** (`upload_controller.go:52-73`) agar field `max_image_bytes` dan `max_audio_bytes` dijamin non-null dari `platformsettings.Current().Media()`.

### 4.2 Migrasi Database `000025_unify_au_classic_studio_and_r2_gc.up.sql`
Perubahan bersifat **ADDITIVE** (aman untuk produksi tanpa downtime):

```sql
-- 1. Registry objek media untuk deduplikasi SHA-256 & Garbage Collection R2
CREATE TABLE IF NOT EXISTS sys_media_objects (
    id          BIGSERIAL PRIMARY KEY,
    r2_key      VARCHAR(512) NOT NULL UNIQUE,
    sha256      CHAR(64) NOT NULL,
    mime_type   VARCHAR(64) NOT NULL,
    byte_size   BIGINT NOT NULL DEFAULT 0,
    width       INT NOT NULL DEFAULT 0,
    height      INT NOT NULL DEFAULT 0,
    ref_count   INT NOT NULL DEFAULT 1,
    status      VARCHAR(20) NOT NULL DEFAULT 'active', -- active | pending_gc | deleted
    grace_until TIMESTAMPTZ,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_sys_media_sha256_active ON sys_media_objects (sha256) WHERE status = 'active';
CREATE INDEX IF NOT EXISTS idx_sys_media_gc_due ON sys_media_objects (status, grace_until) WHERE status = 'pending_gc';

-- 2. Live-Linked Cast per Series AU Classic
CREATE TABLE IF NOT EXISTS classic_characters (
    id            BIGSERIAL PRIMARY KEY,
    series_id     BIGINT NOT NULL REFERENCES cnt_series(id) ON DELETE CASCADE,
    char_key      VARCHAR(64) NOT NULL, -- referensi stabil dipakai panel, tidak berubah saat nama diganti
    display_name  VARCHAR(120) NOT NULL,
    full_name     VARCHAR(160),
    handle        VARCHAR(80),
    avatar_r2_key VARCHAR(512),
    avatar_crop   JSONB, -- {"zoom": 1.2, "offsetX": 0.0, "offsetY": 0.0}
    avatar_color  VARCHAR(16) NOT NULL DEFAULT '#38BDF8',
    role_color    VARCHAR(16),
    role_tag      VARCHAR(32),
    verified_tier VARCHAR(16) NOT NULL DEFAULT 'none', -- none | blue | gold | grey
    is_protagonist BOOLEAN NOT NULL DEFAULT FALSE,
    sort_order    INT NOT NULL DEFAULT 0,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (series_id, char_key)
);
CREATE INDEX IF NOT EXISTS idx_classic_characters_series ON classic_characters (series_id, sort_order);

-- 3. Pengaturan AU Classic per Episode (rasio foto dikunci, status bar default, outline ringan, link narasi Notion/Medium opsional)
ALTER TABLE cnt_episodes
    ADD COLUMN IF NOT EXISTS classic_aspect_ratio    VARCHAR(10) NOT NULL DEFAULT '4:5',
    ADD COLUMN IF NOT EXISTS classic_settings        JSONB NOT NULL DEFAULT '{}'::jsonb; -- default_status_bar, watermark, outline_note, external_narration_url

-- 3b. Album Aset / Bank Visual per Series (menggantikan pencarian foto berulang di galeri HP, merujuk sys_media_objects tanpa duplikasi R2)
CREATE TABLE IF NOT EXISTS classic_series_assets (
    id           BIGSERIAL PRIMARY KEY,
    series_id    BIGINT NOT NULL REFERENCES cnt_series(id) ON DELETE CASCADE,
    char_key     VARCHAR(64), -- opsional: tautkan ke tokoh tertentu (face claim / foto reaksi)
    asset_type   VARCHAR(24) NOT NULL DEFAULT 'scene', -- face_claim | scene | wallpaper
    label        VARCHAR(120),
    r2_key       VARCHAR(512) NOT NULL,
    width        INT NOT NULL DEFAULT 0,
    height       INT NOT NULL DEFAULT 0,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_classic_series_assets_series ON classic_series_assets (series_id, asset_type);

-- 4. Panel Studio & Slide Upload terpadu (1 baris = 1 foto carousel)
CREATE TABLE IF NOT EXISTS classic_panels (
    id                BIGSERIAL PRIMARY KEY,
    panel_uid         VARCHAR(36) NOT NULL UNIQUE,
    episode_id        BIGINT NOT NULL REFERENCES cnt_episodes(id) ON DELETE CASCADE,
    position          INT NOT NULL,
    source_kind       VARCHAR(16) NOT NULL DEFAULT 'studio', -- studio | upload
    mode              VARCHAR(32) NOT NULL DEFAULT 'chat',   -- chat | post | narration | call | lockscreen | story | image | cover
    skin              VARCHAR(48) NOT NULL DEFAULT 'imessage_glass',
    schema_version    INT NOT NULL DEFAULT 2,
    doc_json          JSONB NOT NULL DEFAULT '{}'::jsonb,
    doc_hash          CHAR(64) NOT NULL DEFAULT '',
    rendered_doc_hash CHAR(64) NOT NULL DEFAULT '',
    render_r2_key     VARCHAR(512),
    render_checksum   CHAR(64),
    render_width      INT NOT NULL DEFAULT 0,
    render_height     INT NOT NULL DEFAULT 0,
    render_status     VARCHAR(16) NOT NULL DEFAULT 'pending', -- pending | rendered | stale | failed
    render_error      TEXT,
    cast_refs         TEXT[] NOT NULL DEFAULT '{}', -- daftar char_key yang dipakai di panel ini (indeks GIN untuk stale cascade)
    page_id           BIGINT UNIQUE,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (episode_id, position)
);
CREATE INDEX IF NOT EXISTS idx_classic_panels_ep_pos ON classic_panels (episode_id, position);
CREATE INDEX IF NOT EXISTS idx_classic_panels_cast_refs ON classic_panels USING GIN (cast_refs);

-- 5. Tambahan metadata pada cnt_pages agar reader, paywall & sosial per panel sinkron 1:1
ALTER TABLE cnt_pages
    ADD COLUMN IF NOT EXISTS panel_id   BIGINT REFERENCES classic_panels(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS panel_uid  VARCHAR(36),
    ADD COLUMN IF NOT EXISTS width      INT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS height     INT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS mime_type  VARCHAR(64);
CREATE INDEX IF NOT EXISTS idx_cnt_pages_panel_uid ON cnt_pages (panel_uid) WHERE panel_uid IS NOT NULL;

-- 6. Aksi Reader per Panel (diikat ke panel_id, bukan page_number agar tahan sisip/reorder)
CREATE TABLE IF NOT EXISTS classic_panel_bookmarks (
    user_id    BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
    panel_id   BIGINT NOT NULL REFERENCES classic_panels(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, panel_id)
);

CREATE TABLE IF NOT EXISTS classic_panel_comments (
    id         BIGSERIAL PRIMARY KEY,
    panel_id   BIGINT NOT NULL REFERENCES classic_panels(id) ON DELETE CASCADE,
    user_id    BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
    parent_id  BIGINT REFERENCES classic_panel_comments(id) ON DELETE CASCADE,
    body       TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_classic_panel_comments_panel ON classic_panel_comments (panel_id, created_at);

-- 7. Antrean re-render (opsional untuk audit/worker bila terjadi ubahan cast massal)
CREATE TABLE IF NOT EXISTS classic_render_jobs (
    id         BIGSERIAL PRIMARY KEY,
    panel_id   BIGINT NOT NULL REFERENCES classic_panels(id) ON DELETE CASCADE,
    reason     VARCHAR(32) NOT NULL, -- roster_changed | ratio_changed | manual
    status     VARCHAR(20) NOT NULL DEFAULT 'queued', -- queued | processing | done | failed
    attempts   INT NOT NULL DEFAULT 0,
    last_error TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

---

## 5. Rancangan Implementasi Bertahap (Fase 0 – Fase 6)

> Prinsip eksekusi: setiap fase HARUS lulus di **Backend Go + Flutter Mobile + Next.js Web** sebelum lanjut ke fase berikutnya.

### Fase 0: Fondasi, Skema, R2 Anti-Bloat & Pipeline Render-Upload (Wajib Pertama)

#### Task 0.1 - Migrasi DB & Registry Deduplikasi R2 (`sys_media_objects` + `r2gc`)
- **Files:**
  - Create: `backend_golang/migrations/000025_unify_au_classic_studio_and_r2_gc.up.sql` & `.down.sql`
  - Create: `backend_golang/models/classic_studio.go`
  - Create: `backend_golang/repositories/media_object_repository.go`
  - Modify: `backend_golang/pkg/r2/r2.go` (tambah `StoreProcessedDedup`), `backend_golang/pkg/media/policy.go` (konstanta & helper policy `ClassicSlidePolicy`), `backend_golang/controllers/shared/image_proxy_controller.go:55` (tambahkan `"classic/"` ke `imageKeyPrefixes`), `backend_golang/controllers/author/upload_controller.go:52-73, 184-199` (perbaiki `Limits()`, terima prefix `classic/` di `validImagePath`, kaitkan `DeletePage` ke `ReleaseRef`).
  - Create: `backend_golang/cmd/r2gc/main.go` (command & scheduled ticker untuk hapus objek `pending_gc` melewati `grace_until`).
  - Test: `backend_golang/repositories/media_object_repository_test.go`, `backend_golang/pkg/r2/dedup_test.go`
- **Verifikasi:**
  - `cd backend_golang && go test ./pkg/media/... ./pkg/r2/... ./controllers/author/... ./controllers/shared/...`
  - Uji unit: upload gambar byte yang sama 2x -> 1 baris di `sys_media_objects` dengan `ref_count = 2`; `ReleaseRef` 2x -> `pending_gc`; simulasi GC setelah `grace_until` -> memanggil delete di mock S3.

#### Task 0.2 - Live-Linked Cast API + Panel CRUD + Sync ke `cnt_pages` + Publish Guard
- **Files:**
  - Create: `contracts/classic-panel-schema.json`, `contracts/classic-panel-tokens.json`
  - Create: `backend_golang/controllers/author/classic_studio_controller.go`
  - Create: `backend_golang/services/classic_studio_service.go`
  - Create: `backend_golang/repositories/classic_studio_repository.go`
  - Modify: `backend_golang/routes/api.go` (daftarkan `/author/classic/schema`, `/author/series/:id/classic-characters`, `/author/episodes/:id/classic-settings`, `/author/episodes/:id/panels`, `/author/panels/:id`, `/author/panels/:id/duplicate`, `/author/episodes/:id/panels/reorder`, `/author/panels/:id/render-upload`, `/author/episodes/:id/export-zip`), `backend_golang/services/episode_content_guard.go:45-52` (ketatkan guard AU Classic: wajib `len(pages) >= 1` & nol panel `stale`/`failed`/`pending`), `backend_golang/controllers/reader/reading_controller.go` (kembalikan `panel_uid`, `width`, `height` di daftar `pages`).
  - **Penting (Anti-Pemalsuan & Keamanan):** Validasi `doc_json` di `classic_studio_service.go` menolak skin terlarang (bukti transfer bank, struk resmi, KTP/dokumen identitas) serta melakukan `OffloadInlineMedia` agar bebas `data:image` base64 & XSS SVG/HTML.
  - **Penting (Read-Back & Integrity):** `POST /author/panels/:id/render-upload` menerima file `1080 px` + `doc_hash` yang dirender, memverifikasi dimensi sesuai `classic_aspect_ratio`, menyimpan ke R2 via `StoreProcessedDedup`, dan dalam **1 transaksi Postgres** meng-upsert `cnt_pages` (`image_url`, `width`, `height`, `panel_id`, `panel_uid`) + menandai panel `rendered` (atau membiarkannya `stale` jika gagal, jangan pernah menipu UI) + merilis `ref_count` `render_r2_key` lama jika berbeda.
- **Verifikasi:**
  - `cd backend_golang && go test ./services/... ./controllers/...`
  - Test skenario kunci:
    1. Edit nama/avatar karakter di `classic_characters` -> otomatis menandai semua panel yang memuat `char_key` di `cast_refs` menjadi `render_status = 'stale'`.
    2. `Publish` saat ada panel `stale` -> ditolak `422` lengkap dengan daftar `[{panel_uid, position, render_status}]`.
    3. `Reorder` 5 panel (`offset = 100000`) -> memperbarui `classic_panels.position` **dan** `cnt_pages.page_number` secara atomik.
    4. `Export ZIP` -> me-stream `.zip` (`01.png`/`01.webp`, `02...`) dengan `Content-Disposition: attachment`, nol file ditulis ke R2.

#### Task 0.3 - Infrastruktur Render Identik (Flutter `RepaintBoundary` & Web `html-to-image`) + Font `Inter` + Draft Tanpa Login
- **Files:**
  - Add assets: `frontend/assets/fonts/Inter-*.ttf` & daftar di `frontend/pubspec.yaml`; `web_app/public/fonts/Inter-*.woff2` + loader `next/font/local` di `web_app/app/layout.tsx` atau layout studio.
  - Modify dependencies:
    - `frontend/pubspec.yaml`: tambah `screenshot`, `archive`, `image` (gunakan `flutter_image_compress`, `path_provider`, `share_plus` yang sudah terpasang).
    - `web_app/package.json`: tambah `html-to-image`, `jszip`.
  - Create: `frontend/lib/features/author/studio/classic_panel_tokens.dart` & `classic_capture_engine.dart` (render widget di dalam `RepaintBoundary` pada kotak fixed `540 x height`, `pixelRatio: 2.0`, encode WebP/JPEG sesuai mode panel, dispose `ui.Image` tiap iterasi batch agar RAM aman).
  - Create: `web_app/lib/classic-render-engine.ts` (offscreen container `540px`, pre-warm `fontEmbedCSS` sekali per sesi, semua URL gambar dilewatkan proxy same-origin `/api/images/<key>` agar aman CORS/Safari `foreignObject`, `pixelRatio: 2`, encode blob WebP/JPEG target `< 350 KB`!).
  - Create: Draft lokal **"Coba Tanpa Login"** (`localStorage` di `/classic-playground` & `SharedPreferences` di Flutter) -> saat author klik *Simpan ke Cloud* atau *Publish*, login dijalankan lalu proyek lokal langsung di-push ke `POST series -> characters -> panels`.
- **Verifikasi:**
  - Jalankan `cd frontend && flutter analyze && flutter test`
  - Jalankan `cd web_app && npm run lint && node --test lib/*.test.ts`
  - Uji eksplisit export `html-to-image` di Safari macOS/iOS & Chrome; pastikan gambar avatar/foto yang berasal dari `/api/images/...` ter-capture tajam 1080 px (tidak blank karena CORS).

#### Task 0.4 - Security Hardening & Anti-Bypass (`007` Remediation sebelum Fitur Studio Naik)
- **Files:**
  - Modify (`backend_golang`): `controllers/reader/au_progress_controller.go` (`Save` wajib panggil `ensureTrackable` + validasi bounds), `controllers/author/upload_controller.go` (`ReorderPages` validasi non-empty, `Order 1..100`, tanpa duplikat, & ownership per `p.ID`; ekstrak helper `validImagePath`), `services/episode_service.go` (validasi `ImageURLs`, `MusicPath`, `AuScript` untuk `classic`, dan cek visibilitas `VerifySeriesPasscode`), `controllers/author/series_controller.go` & `services/series_service.go` (limit body JSON `UpdateSeries`, error eksplisit `PhoneConfig`, validasi media series/cast), `pkg/modernau/validate.go` (cap panjang/jumlah & URL scheme rekursif), `controllers/shared/image_proxy_controller.go` (sniff magic bytes prioritas + header `Content-Security-Policy: default-src 'none'; sandbox`), `cmd/main.go` (baseline IP throttle publik).
  - Modify (`web_app`): `web_app/lib/api-client.ts` (`resolveMediaUrl` blokir `data:image/svg+xml` / `data:text/html`), `web_app/components/reader/modern-phone-player.tsx` & `classic-au-renderer.tsx` (helper `safeCssUrl` + lewatkan seluruh `src` via `resolveMediaUrl`), `web_app/app/api/images/[...path]/route.ts` (prefix allowlist `episodes|avatars|banners|covers|classic`, MIME allowlist, `nosniff`, CSP sandbox), `web_app/app/api/proxy/[...path]/route.ts` (tolak `\`, `@`, `?`, `#`, `%00`, `//`).
  - Test: unit & security regression tests di Go (`TestAuProgressBypassRejected`, `TestUploadReorderOwnershipAndBounds`, `TestImageProxySniffAndCSP`, `TestEpisodeMediaPathGuard`) dan Next.js (`node --test`).
- **Verifikasi:**
  - Semua skenario bypass paywall/draft, SVG/CSS XSS, path traversal, dan `ReorderPages` cross-owner harus mengembalikan `400`/`403`/`404` secara deterministik.

#### Task 0.5 - High-Scale Caching, DB Indexing & Anti-Memory-Leak
- **Files:**
  - Modify (`backend_golang`): `pkg/cache/lru.go` (perbaiki lock upgrade race di `Get`, tambah guard `maxBytes <= 0` di `Put`), `pkg/r2/au_store.go` (ganti unbounded `auDocCache sync.Map` dengan bounded `LRUCache` + `io.LimitReader` pada `ResolveAuDocument`), `services/series_service.go` & `services/episode_service.go` (hapus R2 hydration dari `SeriesService.List` & `EpisodeService.ListBySeries` via light projection), `controllers/reader/discover_controller.go` & `repositories/series_repository.go` (ganti N+1 `GetByID` loop dengan batch `GetSeriesSummariesByIDs` + cache TTL singleflight), `internal/database/indexes.go` & `postgres.go` (tambahkan `pg_trgm` GIN indexes untuk search `ILIKE`, indeks waktu `trc_views_log`, `soc_comments`, `cnt_series_genres`, keyset pagination, serta `statement_timeout`).
  - Modify (`web_app` & `frontend`): `web_app/app/api/images/[...path]/route.ts` (streaming `upstream.body` + `Cache-Control: immutable`), `web_app/lib/api-client.ts` (bounded LRU eviction untuk `freshCache` & `staleCache`), `frontend/lib/main.dart` (set `PaintingBinding.instance.imageCache` size/byte caps).
  - Test: Go concurrency test (`go test -race ./pkg/cache/... ./pkg/r2/...`), query `EXPLAIN ANALYZE` pada DB staging untuk search `%q%` & Discover daily, dan uji eviksi cache klien.

---

### Fase 1: Composer Chat Bubble Setingkat iFake (Mode Inti Terbesar)

Menggantikan iFake Text Message, TNVApps Chat, MeMi Message, TalkStory, & WhatsFake chat dengan penamaan antarmuka ramah author (**Part**, **Slide**, **Cast & Face Claim**, **Masterlist**):
- **Skin (Non-Destructive Switching dalam keluarga `chat`):**
  - Gelombang 1: `imessage_glass` (iOS Liquid Glass), `imessage` (Classic), `whatsapp` (WA iOS Light/Dark), `ig_dm`, `line`, `telegram`, `messenger`. *(Ekor bubble digambar dengan `CustomPainter` / SVG vector, BUKAN PNG pecah seperti iFake!)*
- **Fitur Composer Cepat Satu Tangan (`Direct-to-Bubble`, Flutter & Web):**
  - Pilih pengirim 1-ketuk dari bar **Live-Linked Cast** di area jempol bawah (`char_key`, opsi `"me"` sisi kanan, plus `participantNameOverrides` nama kontak khusus 1 panel) -> langsung ketik -> **Kirim langsung ke pratinjau slide**.
  - **Tombol "Potong -> Slide Baru (Carry Context)"**: author menentukan sendiri titik potong ketegangan (cliffhanger), dan slide baru otomatis mewarisi skin, lawan bicara/grup, wallpaper, serta status bar slide sebelumnya (`+1 menit` otomatis) tanpa setup ulang.
  - **Laci Catatan Outline Part + Quick Paste Naskah**: penulis yang sudah menulis draf di Notes/Docs dapat menyalin dialog sekaligus atau memecahnya menjadi bubble berurutan, tanpa memaksa form naskah kaku.
  - Bubble kaya per pesan: teks + emoji, **multi-foto lampiran** (maks 6 foto per pesan, upload via `POST /author/uploads/media` -> R2), **Voice Note visual** (waveform bar + durasi), **Reply quote**, **Reaction emoji tapback**, **Status pesan** (`sending`, `sent`, `delivered`, `read` + warna centang), label `Edited` / `Unsent`, **Typing indicator bubble** (`...`), **Group Chat** (multi avatar & nama di atas bubble), **Time Separator** ("Hari ini 21:05"), **Call Event Pill**, dan **Draft text di composer input**.
  - **Sisip di tengah, Duplikat panel, & Drag-and-Drop Reorder pesan maupun slide** (memperbaiki keluhan nomor #1 author terhadap iFake).
  - **Status Bar Detil Realistis & Clone Setting Part:** Jam, baterai %, nama operator (`Telkomsel`/`Indosat`/custom), kekuatan sinyal, tipe jaringan (`5G`/`LTE`/`Wi-Fi`), Airplane mode, DND/Moon, Bluetooth, toggle Dynamic Island/Notch - punya **Default per Part/Episode**, opsi **"Clone Setting dari Part Sebelumnya"**, plus override per slide bila waktu cerita meloncat.
  - **Undo/Redo ringkas** (min 20 langkah untuk tambah/hapus/reorder/edit teks panel) + toast jujur hanya sesudah read-back sukses.

---

### Fase 2: Social Post Setara TwiNote, PhotoNote & Funsta

- **Semua profil post diikat ke `char_key` Roster Cast** (tidak ada lagi ketik nama/handle/avatar manual per panel seperti bug saat ini!).
- **Mode `post` (non-destructive switching antar skin post):**
  - `twitter_x`: X/Twitter Dark & Light, badge verified (`blue`/`gold`/`grey`), highlight `#hashtag` & `@mention` otomatis, angka metrik terformat ringkas (`42.3K`, `1.2M`), **Reply Thread** (rantai balasan bertingkat dengan garis thread), dan **Quote Post** di dalam satu panel slide.
  - `threads_post`: Header akun + verifikasi, garis thread vertikal sambung antar balasan pendek, metrik suka/balas/repost ringkas ala Threads Light & Dark.
  - `ig_post`: Header akun + lokasi, media 1:1 / 4:5 dengan simulasi carousel dots (`1/3`), `Liked by ... and others`, caption dengan potong `...more`, daftar komentar pendek.
  - `facebook` & `tiktok_post`: Wall post & video feed card (caption, musik, reaksi, komentar).
- **Files:**
  - Create / Extract: `web_app/components/studio/social-post-panel.tsx` (dari `web_app/components/reader/classic-au-renderer.tsx`), `frontend/lib/features/author/studio/widgets/social_post_panel.dart`
  - Modify: `contracts/classic-panel-schema.json`, `web_app/lib/au-classic-schema.ts`

---

### Fase 3: Narration, Lockscreen, Phone Call & Discord/KakaoTalk

- **Mode `narration` (Pengganti Notes & Kartu Teks Canva):**
  - Skin: `notes_light`, `notes_dark`, `sticky_yellow`, `novel_paper`, `ruled_paper`, `kraft_paper`, `crumpled_paper`, `photo_canvas`.
  - Kontrol tipografi: Sans / Serif / Typewriter, ukuran S/M/L/XL, perataan, bold/italic/highlighter, blok paragraf + sisipan foto yang bisa disusun ulang dalam satu kartu.
- **Mode `lockscreen` (Pengganti Faker):**
  - Wallpaper upload/preset, jam & tanggal iOS besar (custom font/warna), toggle gembok/Dynamic Island, music player widget opsional, serta **tumpukan notifikasi hingga 8 notifikasi** (ikon aplikasi, sender dari Cast, isi, timestamp, drag-reorder).
- **Mode `call` (Pengganti layar panggilan WhatsFake/Funsta):**
  - `ios_audio`, `ios_video` (FaceTime), `group_call` (grid hingga 6 karakter Cast), log panggilan, durasi/status ("Memanggil...", "04:12", "Panggilan Tak Terjawab").
- **Tambahan Skin Chat `discord` & `kakao`:** warna role Discord, badge bot/role, balasan, reaksi emoji, lipatan pesan beruntun.

---

### Fase 4: Upload Image Editor, Album Aset Series, Crop Rasio, Efek & Watermark

Menyatukan jalur **Quick Image Upload (`PageEditorScreen` / `/pages`)** dengan ekosistem Studio:
- **Album Aset Series (`classic_series_assets`):** Pustaka foto khusus milik Series (foto face claim, selfie karakter, meme reaksi, background kafe/kamar) terpisah dari galeri pribadi HP dan memakai deduplikasi **SHA-256 (`sys_media_objects`)** sehingga pemakaian ulang lintas Part tidak memakan biaya R2 tambahan.
- **Crop & Fit Presisi:** Saat author upload foto (atau mengimpor foto ke episode lewat *Quick Upload*), hadirkan dialog crop interaktif ber-rasio sesuai `classic_aspect_ratio` episode (`4:5`, `1:1`, `3:4`, `9:16`) sehingga foto portrait maupun landscape pas tanpa gepeng atau terpotong sembarangan.
- **Overlay Teks & Kartu Judul / Cover Episode (Pengganti Canva/Collage Maker):** Template cepat Cover Bab 1, Pembuka Episode ("Episode 04 - Hujan di Stasiun"), Cliffhanger/Bersambung, plus **Photo Collage 2–4 foto** dalam 1 slide rasio seragam.
- **Efek Visual non-destruktif per Panel:** `flashback_sepia`, `film_grain` (+ vignette), `cold_blue`, tint warna & overlay gambar ber-opacity.
- **Watermark Penulis + Watermark Fiksi Wajib di Semua Studio AU:** Penanda tipis/non-intrusif **`"Altverse · Cerita Fiksi"`** diterapkan konsisten pada seluruh studio & reader AU (AU Classic & AU Modern, baik Flutter maupun Web); bila watermark penulis diaktifkan, posisinya tampil seragam di atas penanda tersebut.

---

### Fase 5: Unified Horizontal Swipe Reader, QC Reread & Masterlist Otomatis (Flutter + Web)

Menggantikan pemisahan vertikal vs horizontal saat ini pada `reading_screen.dart` dan `reading-view.tsx`:

1. **Flutter (`frontend/lib/features/reader/screens/reading_screen.dart`):**
   - Utamakan `PageView.builder` horizontal untuk **semua** episode AU Classic yang punya `pages` (`cnt_pages`), baik buatan Studio maupun Quick Upload!
   - `ClassicAuBlockList` (`modern_phone_player.dart`) hanya dipanggil bila `pages.isEmpty && _extractClassicBlocks().isNotEmpty` (fallback *legacy* baca-saja) disertai banner kecil opsional jika viewer adalah author.
   - Preload `precacheImage` untuk `index - 1` dan `index + 1` (ramah kuota & mulus saat swipe).
   - **Navigasi terpisah:** Swipe horizontal hanya untuk ganti slide foto (`1/12`); tombol **Episode Sebelumnya / Berikutnya** terpasang jelas di kartu halaman terakhir & top/bottom bar (tidak bentrok dengan gesture scroll/swipe).
   - **State Tersimpan Akurat:** `trc_reading_histories.last_read_page` & `au_state.last_page_index` disinkronkan tiap pergantian slide (debounced) -> membuka episode kembali langsung melompat ke slide terakhir.

2. **Next.js Web (`web_app/components/reader/reading-view.tsx` + baru `ClassicCarouselReader.tsx`):**
   - Pasang `embla-carousel-react` untuk swipe touch mulus di mobile web + tombol panah kiri/kanan + navigasi keyboard `ArrowLeft`/`ArrowRight` di desktop + indikator `3 / 12` & dots interaktif.
   - Gambar dirender utuh **tanpa crop** di kanvas gelap/netral reader dengan lebar terkontrol (`max-w-[480px] mx-auto`) sehingga rasio `4:5` / `1:1` / `3:4` / `9:16` tampil proporsional di semua ukuran layar.
   - Deep-link `?panel=<panel_uid>` langsung memposisikan carousel ke slide terkait (tidak bergantung nomor urut yang bisa bergeser jika author menyisip slide baru!).

3. **Modal QC Reread Carousel & Masterlist Episode Otomatis:**
   - Sebelum klik Publish, author bisa membuka **Modal QC Reread Carousel** (menggunakan mesin carousel reader yang sama) untuk menyapu bacaan dari Slide 1 ke akhir sekaligus menandai cepat slide typo atau tombol "Sisip Slide Baru" tepat di lokasi terkait.
   - Halaman detail Series otomatis merender **Masterlist Part** (daftar bernomor, preview cover slide pertama, jumlah slide, ringkasan timestamp/update, serta tautan langsung per Part tanpa perlu menulis thread Masterlist manual di luar app).

4. **Aksi Per-Foto & Qualified Read Telemetry:**
   - Bar aksi tepat di bawah slide: **Komentar Slide (`panel_id`)**, **Bookmark Slide**, **Bagikan Link (`?panel=<uid>`)** + badge episode lock/paywall tetap menampilkan maksimal `previewPageCount = 1` slide gratis sebelum layar unlock koin.
   - Event **Qualified Read** dikirim saat pembaca membuka episode minimal `3 detik` dan melihat minimal `1 slide`, masuk ke ringkasan analitik author (`Opens`, `Qualified Reads`, `Completion Rate`).

---

### Fase 6: Penyelesaian Workflow Pengganti Multi-Aplikasi, Paket Promo & Audit Kualitas

- **Mode `story` 9:16 (`ig_story`, `bereal_dual`, `story_views`) & Mode `profile` (`x_profile`, `ig_profile`, `tiktok_profile`)** sebagai panel pembuka/pengenal karakter.
- **Paket Promo 1-Klik (Lintas Platform):** Export slide terpilih atau satu Part utuh sebagai ZIP/gambar berurutan (dirakit langsung di memori browser/HP agar **0 byte R2**) plus salinan 1-ketuk template caption promo Instagram/X lengkap dengan disclaimer fiksi & tagar Series.
- **Reusable Panel Template per Series** (`savedTemplates` disimpan terstruktur pada setting series agar bisa dipakai ulang di seluruh episode).
- **Converter 1-Klik Episode Legacy:** Alat bantu di Author Studio untuk mengonversi episode Classic lama (`au_script`-only) menjadi `classic_panels` + otomatis me-render batch ke `cnt_pages`.
- **Visual Regression Test & Performa:**
  - Bandingkan gambar 1080 px keluaran `RepaintBoundary` (Flutter) vs `html-to-image` (Next.js) untuk 1 fixture panel per mode.
  - *(Opsional & Ditunda Hingga Dibutuhkan, butuh izin server eksplisit)*: Worker render kanonis Go + `chromedp` / headless Chromium **hanya** jika ditemukan selisih rendering serius di Safari iOS atau render batch >30 panel setelah edit cast massal.
- **Roadmap Pasca-Fase-6 (Terpisah dari v1):** Export Video Texting Story (`MP4 1080x1920`, auto-type chat 30–45 detik untuk TikTok/Reels) memakai dokumen JSON `classic_panels` yang sama tanpa perlu menulis ulang naskah.

---

## 6. Yang Sengaja TIDAK Dibangun (Menjaga Scope & Biaya)

- **Workspace 3-zona ala austories** (rail + outline + inspector berjejer kaku).
- **Alur wajib export-lalu-reupload** dua aplikasi sebelum publish.
- **39+ style langsung sekaligus di Fase 0–1**: prioritaskan kualitas & kemiripan pixel-perfect 7 chat + 4 post + 7 narasi + call/lockscreen lebih dulu sebelum tambah skin minor.
- **Export ZIP disimpan ke R2**: export ZIP selalu di-stream langsung dari Go atau dirakit di memori klien (`jszip` / `archive`) agar 0 byte membebani R2.
- **Template Marketplace lintas author** di v1 (cukup template di dalam series sendiri).
- **Fitur pemalsuan bukti dunia nyata** (bukti transfer/mutasi bank palsu, struk pembayaran resmi, surat/identitas pemerintah, email dinas/resmi) - ditolak permanen di schema & service guard.
- **Server render Chromium otomatis pada Fase 0–5** (ditunda sampai benar-benar dibutuhkan dan dengan persetujuan infrastruktur terpisah).

---

## 7. Checklist Verifikasi Menyeluruh Sebelum Produksi

1. **Backend Go (`backend_golang`):**
   - `go test ./...` lulus 100% (termasuk test baru dedup SHA-256, `PublishGuard` panel `stale`, `ReorderPages` atomic, streaming ZIP export, dan `r2gc` grace expiry).
   - Uji migrasi DB `000025` naik-turun (`migrate up` / `migrate down`) di DB staging tanpa merusak baris `cnt_series`, `cnt_episodes`, `cnt_pages` yang sudah ada.
2. **Flutter Mobile (`frontend`):**
   - `flutter analyze && flutter test` lulus 0 error.
   - Uji perangkat nyata/emulator: buat episode dari 0 (tanpa login dulu -> login -> sync), render 12 panel `4:5` (`1080x1350`) ke WebP/JPEG `< 300 KB`, publish -> buka di Reader -> verifikasi swipe horizontal mulus, comment/bookmark menempel pada `panel_id` setelah sisip slide ke posisi 2, dan resume di posisi slide ke-7 setelah kill app.
3. **Next.js Web (`web_app`):**
   - `npm run lint && npm run build && node --test lib/*.test.ts` lulus 0 error.
   - Uji Safari & Chrome: `html-to-image` export 1080 px membawa font `Inter` + gambar avatar `/api/images/...` (tanpa CORS blank), carousel swipe + arrow keys berjalan normal, deep link `?panel=<uid>` langsung membuka slide target.
4. **R2 Cost & Storage Verification:**
   - Pantau metrik `sys_media_objects`: panel duplikat tidak menambah objek R2 baru; edit berulang 20x hanya meninggalkan 1 objek aktif dan objek lama berstatus `pending_gc` terhapus bersih setelah `grace_until`.
5. **Security & Anti-Bypass Verification (`007`):**
   - Uji negatif wajib lulus di Go & Next.js: payload `AuProgressController.Save` ke episode draft/terkunci -> `403/404`; `ReorderPages` lintas author / duplikat / `>100` -> `400/403`; path traversal `episodes/../proofs/` atau `data:image/svg+xml` di image proxy / `resolveMediaUrl` -> ditolak; header `X-Content-Type-Options: nosniff` + `Content-Security-Policy: default-src 'none'; sandbox` aktif di seluruh respon proxy media.
   - Uji Studio Classic: payload `render-upload` dimensi palsu, `doc_hash` tidak cocok, atau skin pemalsuan dokumen resmi/finansial -> ditolak; watermark `"Altverse · Cerita Fiksi"` tetap utuh di keempat renderer.
6. **High-Scale, DB Indexing, Caching & Anti-Memory-Leak Verification:**
   - `go test -race ./...` lulus tanpa data race di `LRUCache` maupun `auDocCache` berbatas ukuran.
   - Verifikasi via `EXPLAIN ANALYZE` di PostgreSQL staging bahwa query search `ILIKE '%q%'` menggunakan GIN `pg_trgm` Index Scan (bukan Sequential Scan) dan `LoadTrendingDaily`/`LoadLatestUpdates` mengeksekusi batch query + `0` N+1 R2 fetch.
   - Verifikasi cache web (`freshCache`/`staleCache`) ter-evict saat melewati batas maksimum, `/api/images` men-stream response (bukan `arrayBuffer()`), dan Flutter studio batch render membuang `ui.Image` tanpa lonjakan heap berkelanjutan.
