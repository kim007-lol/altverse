# Arsitektur, Alur, dan Implementasi Sistem AU Modern (AltVerse)

Cakupan implementasi 21 November, bukti per platform, dan kasus yang masih terbuka tersedia di [QC Studio dan Reader](QC_ALTVERSE_2026-11-21.md#studio-classic-modern-dan-reader).

Dokumen ini memetakan arsitektur teknis, model data, kontrak skema, alur Author Studio, pipeline media/penyimpanan, serta alur eksekusi di sisi Reader untuk fitur **AU Modern (Simulasi Ponsel Interaktif)** di seluruh stack AltVerse (**Backend Golang**, **Aplikasi Mobile Flutter**, dan **Web Next.js**).

> Sumber kebenaran tertinggi tetap berada pada kode aktual di `backend_golang/`, `contracts/`, `frontend/`, dan `web_app/`. Seluruh diagram, batasan angka, nama simbol, serta catatan perbedaan platform pada dokumen ini disusun langsung dari hasil inspeksi source code.

---

## Daftar Isi

1. [Ringkasan Eksekutif & Pola Desain](#1-ringkasan-eksekutif--pola-desain)
2. [Arsitektur Sistem End-to-End](#2-arsitektur-sistem-end-to-end)
3. [Teknologi, Tools, & Dependensi per Platform](#3-teknologi-tools--dependensi-per-platform)
4. [Model Data, Kontrak Skema v2, & Penyimpanan Hybrid](#4-model-data-kontrak-skema-v2--penyimpanan-hybrid)
5. [Backend Golang: Normalisasi, Kuota, Media, R2 Offload, & Keamanan](#5-backend-golang-normalisasi-kuota-media-r2-offload--keamanan)
6. [Alur Author Studio (Flutter vs Web Next.js)](#6-alur-author-studio-flutter-vs-web-nextjs)
7. [Alur Tampil & Eksekusi di Sisi Reader](#7-alur-tampil--eksekusi-di-sisi-reader)
8. [Referensi Endpoint API AU Modern](#8-referensi-endpoint-api-au-modern)
9. [Peta Berkas & Uji Paritas Lintas-Runtime](#9-peta-berkas--uji-paritas-lintas-runtime)
10. [Catatan Kesenjangan & Status Transisi v1 ke v2](#10-catatan-kesenjangan--status-transisi-v1-ke-v2)

---

## 1. Ringkasan Eksekutif & Pola Desain

Sistem **AU Modern** mengubah cara membaca cerita dari halaman/blok statis vertikal (AU Classic) menjadi simulasi ponsel iOS interaktif penuh (gaya iOS 26 Liquid Glass) yang mencakup Lockscreen, Passcode, Homescreen, Chat Multi-App, Sosial Media (Instagram & X), Notes Rahasia, Photos, Dialer, Panggilan Masuk, hingga Ending Blackout.

Arsitektur ini dibangun di atas tiga prinsip utama:

1. **Two-Tier Schema Evolution (Kompatibilitas Maju-Mundur)**
   - UI Studio Author di Flutter dan Web saat ini masih menulis dokumen konfigurasi berbentuk struktur datar (v1 / berbasis `checkpoints` linear).
   - Backend secara otomatis menaikkan dan memvalidasi dokumen ke **Format Version 2** (`NormalizeToV2`) saat disimpan, sekaligus menjaga kemampuan memproyeksikan kembali ke format datar yang aman (`ProjectToV1View`) saat dikirim ke reader agar klien tidak patah saat bertransisi menuju graf bercabang (`flow`).
2. **Single Source of Truth Contract**
   - Katalog tipe adegan (`20 SceneTypes`), daftar aplikasi ponsel (`24 KnownApps`), dan batasan dokumen dikunci dalam `backend_golang/pkg/modernau/schema.go` dan dicerminkan ke `contracts/au-modern-contract.json`, lalu diuji serentak oleh unit test di Go, Dart, dan TypeScript.
   - Studio Flutter dan Studio Web mengambil kontrak aktif serta batas kuota akun secara dinamis saat startup dari `GET /api/v1/author/au/schema`.
3. **Database Pointer + Cloudflare R2 Offload**
   - Dokumen `phone_config` (level Series) dan `au_script` (level Episode) yang berukuran besar serta media base64 tidak ditumpuk mentah di PostgreSQL. Media inline di-decode dan diunggah ke R2, lalu seluruh JSON dokumen diunggah ke Cloudflare R2, sementara kolom `JSONB` PostgreSQL hanya menyimpan pointer `{"r2_key", "public_url"}`.

---

## 2. Arsitektur Sistem End-to-End

```mermaid
flowchart LR
    subgraph AuthorClients["Author Studio Clients"]
        FL_ST["Flutter ModernStudioScreen"]
        WEB_ST["Next.js ModernStudioPage"]
    end

    subgraph GoBackend["Backend Golang (Gin + GORM)"]
        SCHEMA_API["GET /author/au/schema"]
        MEDIA_PIPE["pkg/media (Sniff, Resize, Audio)"]
        NORM_VAL["NormalizeToV2 + Validate + Quota"]
        R2_STORE["pkg/r2 (OffloadInlineMedia + StoreAuDocument)"]
        PROJ["ProjectToV1View + Strip PIN"]
        PROG_API["verify-passcode + au-progress"]
    end

    subgraph StorageCache["Storage & Cache Layer"]
        PG[("PostgreSQL JSONB Pointer & au_state")]
        R2[("Cloudflare R2 Assets & JSON Docs")]
        L1["Go sync.Map L1 Cache + singleflight"]
    end

    subgraph ReaderClients["Reader Player Clients"]
        FL_RD["Flutter ReadingScreen + ModernPhonePlayer"]
        WEB_RD["Next.js ReadingView + ModernPhonePlayer"]
    end

    FL_ST & WEB_ST -->|"1. Ambil Kontrak & Kuota"| SCHEMA_API
    FL_ST & WEB_ST -->|"2. Upload Gambar/Audio Multipart"| MEDIA_PIPE -->|"Simpan Media"| R2
    FL_ST & WEB_ST -->|"3. Simpan PhoneConfig & AuScript"| NORM_VAL --> R2_STORE -->|"Upload JSON + Head Verify"| R2
    R2_STORE -->|"Simpan Pointer r2_key"| PG

    FL_RD & WEB_RD -->|"4. Baca Episode"| PROJ
    PROJ -->|"ResolveAuDocument"| L1 -->|"Cache Miss"| R2
    FL_RD & WEB_RD -->|"5. Cek PIN & Sinkronisasi Progres"| PROG_API -->|"Simpan au_state"| PG
```

---

## 3. Teknologi, Tools, & Dependensi per Platform

| Lapisan | Teknologi & Pustaka Kunci | Peran di Sistem AU Modern |
| :--- | :--- | :--- |
| **Backend Core** | **Go `1.25.0`**, **Gin (`gin-gonic/gin`)**, **GORM**, driver **pgx** (PostgreSQL) | REST API router, ORM database, migrasi kolom JSONB, validasi request, dan middleware auth |
| **Object Storage & Cache** | **AWS SDK Go v2** (Cloudflare R2 S3-compatible), **Redis**, **`ulule/limiter/v3`**, `sync.Map` + `singleflight` | Penyimpanan dokumen JSON AU & aset media di R2, rate limiter PIN (`BucketPasscode`), L1 cache & proteksi *thundering herd* |
| **Backend Media Pipeline** | `gabriel-vasile/mimetype`, `golang.org/x/image/draw` (Catmull-Rom) & `webp`, opsional CLI **`ffmpeg`/`ffprobe`** | Byte-level MIME sniffing, resize gambar maks 2048 px, optimasi JPEG, dan transcoding audio opsional |
| **Flutter App (Mobile)** | **Flutter / Dart SDK**, `provider`, `http` / `IOClient`, `cached_network_image`, `image_picker`, `flutter_image_compress`, `shared_preferences`, `just_audio` | Studio Author mobile, kompresi praupload, cache HTTP, player FSM ponsel, simpan lokal, serta pemutar musik episode (`just_audio` di `MusicPlayerWidget`) |
| **Web App (Next.js)** | **Next.js `16.2.9`**, **React `19.2.4`**, **TypeScript `5`**, **Tailwind CSS v4**, `@tanstack/react-query`, `zustand`, `lucide-react`, `react-icons`, `sonner` | Studio Web split-screen, proxy API `/api/proxy/...` & gambar `/api/images/...`, player browser, dan **Web Audio API (`AudioContext`)** |
| **Contract & QA** | **`contracts/au-modern-contract.json`**, `go test`, `flutter test`, `node --test` | Uji paritas 3 bahasa untuk memastikan daftar app, tipe scene, batas karakter, dan `FlowRuntime` 100% identik |

---

## 4. Model Data, Kontrak Skema v2, & Penyimpanan Hybrid

### A. Skema Relasi Database (PostgreSQL + Pointer R2)

```mermaid
erDiagram
    usr_users ||--o{ cnt_series : "author_id"
    cnt_series ||--o{ cnt_episodes : "series_id"
    cnt_episodes ||--o{ trc_reading_histories : "episode_id"

    usr_users {
        bigint id PK
        timestamp author_pro_until "Pro aktif jika lebih dari NOW"
    }

    cnt_series {
        bigint id PK
        varchar au_type "classic atau modern"
        jsonb phone_config "Pointer R2 ke PhoneDoc"
        jsonb characters "Daftar karakter JSON"
        int au_schema_version "Default 0, v2 saat normalize"
        varchar au_published_slug "Opsional maks 63 karakter"
        int au_revision "Revisi struktur seri"
    }

    cnt_episodes {
        bigint id PK
        bigint series_id FK
        jsonb au_script "Pointer R2 ke ScriptDoc"
        int au_schema_version "Default 0, v2 saat normalize"
        varchar status "draft, published, scheduled"
        int coin_price "Harga koin paywall"
    }

    trc_reading_histories {
        bigint id PK
        bigint user_id FK
        bigint episode_id FK
        jsonb au_state "Progres baca lintas perangkat"
    }
```

### B. Struktur `PhoneDoc` dan `ScriptDoc` (`format_version = 2`)

| Dokumen | Lokasi & Pemilik | Struktur Utama (v2) |
| :--- | :--- | :--- |
| **`PhoneDoc`** | Disimpan di `cnt_series.phone_config` (pointer R2) | `format_version: 2`, `revision`, `meta` (`id`, `title`, `city`, `district`, `description`), `device` (`owner`, `city`, `page_title`, `frame`, `appearance`, `font_family`, `chat_app`, `secondary_chat_app`, `allow_reader_name`, `start_date`, `start_minute`, `passcode`, `passcode_clue`, `weather_temp`, `weather_cond`, `wallpapers`, `unread`, `home_screen`), `characters` (`owner`, `companion`, `people`, `display`, `groups`), `apps` (`chat`, `notes`, `photos`, `instagram`, `social`) |
| **`ScriptDoc`** | Disimpan di `cnt_episodes.au_script` (pointer R2) | `format_version: 2`, `revision`, plus **dua mode naskah**: 1) `checkpoints[]` (`id`, `title`, `scenes[]`) untuk alur linear, atau 2) `flow` (`start`, `playback`, `scenes[]` dengan `id`, `next`, `choices[]`, `point`, `responses`, serta `endings{}` & `ending_threshold`). Juga menyimpan `instagram_posts`, `x_posts`, `notes`, `photos` |

### C. Katalog Kontrak Bersama (`au-modern-contract.json`)

- **20 `SceneTypes` (`schema.go` & `au-schema.ts`)**:
  `chat`, `call`, `ending`, `tweet`, `narasi`, `photo`, `image`, `choice`, `reply_choices`, `incoming_call`, `send_photo`, `post_on_x`, `write_note`, `open_instagram`, `facetime`, `bank`, `youtube`, `shopee`, `note_unlock`, `blackout`.
- **24 `KnownApps` (`schema.go`)**:
  `chat`, `mail`, `maps`, `clock`, `music`, `notes`, `phone`, `camera`, `photos`, `social`, `browser`, `weather`, `calendar`, `instagram`, `whatsapp`, `line`, `kakao`, `imessage`, `tiktok`, `youtube`, `shopee`, `bank`, `facetime`, `wallet`.

### D. Batas Kuota & Dokumen (`au_schema_controller.go` & `episode_service.go`)

| Parameter | Akun Free Author | Akun Author Pro (`author_pro_until > NOW()`) | Sumber Penegakan |
| :--- | :--- | :--- | :--- |
| **Episode per Seri Modern** | Maksimal **3 episode** | Tidak dibatasi | `episode_service.go` (`Create`) |
| **Checkpoints per Episode** | Maksimal **3** | Tidak dibatasi (`null`) | `validateModernQuota` |
| **Scenes per Episode** | Maksimal **15** | Tidak dibatasi (`null`) | `validateModernQuota` |
| **Chat App per Seri** | Maksimal **1** (`allows_second_chat: false`) | Maksimal **2** (`allows_second_chat: true`) | `validateModernQuota` |
| **Audio Panggilan (`allows_call_audio`)** | `false` (tidak diizinkan) | `true` (diizinkan) | `au_schema_controller.go` & quota check |
| **Penjadwalan Publish (`scheduled`)** | Ditolak | Diizinkan | `episode_service.go` (`Publish`/status check) |

**Batas Panjang & Struktur Dokumen (`document_limits`)**:
- `max_title`: `120` | `max_city`: `2000` | `max_desc`: `10000` | `max_slug`: `63` | `max_device`: `100` | `max_page_title`: `200`
- `passcode_min`: `4` digit angka | `passcode_max`: `8` digit angka
- `homescreen_max`: `12` aplikasi | `dock_max`: `4` aplikasi
- `start_minute`: rentang `0` hingga `1439` (menit dalam 24 jam, konversi lewat `ClockToMinute` / `MinuteToClock`)

---

## 5. Backend Golang: Normalisasi, Kuota, Media, R2 Offload, & Keamanan

### A. Pipeline Simpan Dokumen Author & Offload ke Cloudflare R2

```mermaid
flowchart TD
    REQ["Request PUT /series/:id atau PATCH /episodes/:id"] --> AUTO["autoNumberCheckpoints (beri ID berurutan jika <= 0)"]
    AUTO --> NORM["modernau.NormalizeToV2 (upgrade idempoten v1 ke v2)"]
    NORM --> VAL["modernau.Validate (PIN, start_minute, KnownApps, graf flow)"]
    VAL --> QUOTA["validateModernQuota (cek tier Free vs Pro)"]
    QUOTA --> INLINE["OffloadInlineMedia (scan rekursif data URI base64)"]
    INLINE --> MEDIA_R2["Upload media hasil decode ke R2 prefix episodes/"]
    MEDIA_R2 --> JSON_R2["StoreAuDocument: Upload JSON ke R2 (au-modern/series atau episodes)"]
    JSON_R2 --> HEAD["Verifikasi ukuran objek via Head(key)"]
    HEAD --> CACHE_SET["Simpan JSON bersih ke L1 Cache sync.Map (auDocCache)"]
    CACHE_SET --> DB_PTR["Simpan pointer r2_key & public_url ke PostgreSQL JSONB"]
```

### B. Pipeline Upload Media (`POST /api/v1/author/uploads/media`)
- Klien **tidak** mengunggah langsung ke R2 menggunakan presigned PUT. Seluruh media dikirim via `multipart/form-data` ke server agar dapat diverifikasi dan diproses oleh `backend_golang/pkg/media/`.
- **Deteksi Byte (`detect.go`)**: Menggunakan `mimetype.Detect` atas byte file asli (mengabaikan ekstensi klaim klien) dan hanya mengizinkan whitelist gambar, audio, dan dokumen aman (HTML dan SVG diblokir agar tidak ada eksekusi XSS dari domain aset).
- **Aturan Pemrosesan (`policy.go`, `image.go`, `audio.go`)**:
  - **Gambar**: Maks simpan `8 MB` (ingest limit `4x`), sisi terpanjang maks `2048 px` (downscale Catmull-Rom satu tahap, JPEG quality `88`). Gambar kecil `< 350 KB` serta format animasi (`GIF`, `APNG`, `AVIF`, animated `WebP`) disimpan *byte-identical* tanpa re-encode.
  - **Audio**: Maks simpan `12 MB`, durasi maksimal `600` detik, target transcoding MP3 `128 kbps` (berjalan apabila biner `ffmpeg` dan `ffprobe` tersedia di host; jika tidak, audio tetap divalidasi ukurannya lalu disimpan apa adanya).

### C. Hydration & Proteksi Thundering Herd (`ResolveAuDocument`)
Saat episode/seri dibaca oleh `SeriesService` atau `EpisodeService` (`hydrateSeries` / `hydrateEpisode`):
1. `ResolveAuDocument` memeriksa apakah nilai kolom merupakan pointer R2 (`r2://...`, `{"r2_key": ...}`, atau prefix `au-modern/`).
2. Jika tersedia di L1 in-memory `auDocCache` (`sync.Map`), hasil dikembalikan seketika.
3. Jika cache miss, permintaan masuk ke mekanisme manual `singleflight` (`auInFlight` map + mutex/channel) sehingga ratusan/ribuan pembaca yang membuka episode yang sama secara serentak hanya menembak 1 request ke Cloudflare R2.

### D. Sanitasi Keamanan & Proyeksi Reader
1. **Proteksi List Publik**: Struct model Go `Series.PhoneConfig` dan `Episode.AuScript` diberi tag `json:"-"`, sehingga daftar katalog/discover/search tidak pernah mengekspor skrip mentah.
2. **Isolasi Paywall (`attachAuPayload`)**: Saat episode berbayar belum dibuka (`hasAccess == false`), backend hanya mengirim metadata seri, `characters`, dan `phone_config` yang disanitasi, **tanpa `au_script`**.
3. **Penghapusan Passcode (`sanitizePhoneConfig` + `enrichPasscodeMeta`)**:
   - Dokumen v2 diproyeksikan terlebih dahulu ke struktur v1 datar lewat `modernau.ProjectToV1View`.
   - `enrichPasscodeMeta` **menghapus key `passcode`** dari root maupun `device.passcode`, lalu menggantinya dengan `has_passcode` (`bool`), `passcode_length` (`int`), dan `passcode_clue` (`string`). Pembaca tidak pernah menerima PIN asli di payload JSON.
4. **Verifikasi PIN Server-Side**: Pembaca memvalidasi PIN lewat `POST /api/v1/reader/series/:id/verify-passcode` yang dilindungi rate limiter `BucketPasscode`.
5. **Checkpoint Slicing (`sliceScriptByCheckpoint`)**: Backend mendukung query `?checkpoint=N` untuk memotong array `checkpoints` hingga elemen `N+1` pertama guna mencegah spoiler ke client. *(Catatan: lihat Bagian 10 mengenai pemanggilannya di client saat ini).*

---

## 6. Alur Author Studio (Flutter vs Web Next.js)

### A. Peta Alur 5 Langkah Wizard Studio

```mermaid
flowchart TB
    ENTRY["Author Buka Seri AU Modern (au_type = modern)"] --> INIT["Load Episode, Series PhoneConfig, & Kontrak GET /author/au/schema"]
    INIT --> T1["Tab 1: Setup HP & PIN (Owner, Kota, Jam, Tanggal, Cuaca, Wallpaper R2, Theme, Chat App, PIN + Clue, Matriks Ikon App Active/PIN/Hide)"]
    T1 --> T2["Tab 2: Karakter (Tambah/Hapus Daftar Karakter & Handle untuk 1-Tap Speaker)"]
    T2 --> T3["Tab 3: Tulis Cerita (Kelola Checkpoints, Toggle Daftar Adegan Reorderable vs Story Map, Tambah 10-13 Tipe Adegan, Atmosphere & Type-and-Erase Drafts)"]
    T3 --> T4["Tab 4: Aplikasi HP (Isi Konten Feed Instagram, Timeline X, Notes Rahasia, Galeri Photos via Upload R2)"]
    T4 --> T5["Tab 5: Test Rig & Terbitkan (Simulasi Live ModernPhonePlayer isTestRig=true, Slug/Revisi Opsional, Publish)"]
    T5 --> SAVE["PUT /author/series/:id + PATCH /author/episodes/:id + POST /author/episodes/:id/publish"]
```

### B. Perbandingan Implementasi Author Studio

| Dimensi | Aplikasi Flutter (`modern_studio_screen.dart`) | Web Next.js (`modern-studio/page.tsx`) |
| :--- | :--- | :--- |
| **Tata Letak & Pratinjau** | Layar penuh bergantian 5 tab (`TabBarView`); tombol **Test Rig** mengganti body dengan `ModernPhonePlayer(isTestRig: true)` | Desktop 2 kolom (`lg:col-span-7` form editor di kiri + `lg:col-span-5` **Always-Live Preview `ModernPhonePlayer`** sticky di kanan); toggle Editor/Preview di layar kecil |
| **Tab Navigation** | `1. Setup HP & PIN`, `2. Karakter`, `3. Tulis Cerita`, `4. Aplikasi HP`, `5. Terbitkan` (dilengkapi input Slug & Nomor Revisi di Tab 5) | `lockscreen`, `characters`, `checkpoints`, `apps`, `testrig` |
| **Upload Gambar** | `ImageService.pickAndUploadToR2()` (kompresi adaptif hanya jika melewati batas ingest) -> `author/uploads/media` | `apiUploadMedia(file, kind)` via `/api/proxy/author/uploads/media` -> preview via `/api/images/<key>` untuk menghindari blokir DNS ISP pada `.r2.dev` |
| **Opsi Scene Composer** | Quick chips & modal untuk `chat`, `call`, `note_unlock`, `post_on_x`, `bank`, `reply_choices`, `youtube`, `shopee`, `ending` | Dropdown eksplisit untuk `chat`, `reply_choices`, `call`, `facetime`, `post_on_x`, `write_note`, `open_instagram`, `bank`, `youtube`, `shopee`, `narasi`, `note_unlock`, `blackout` |
| **Efek Atmosfer & Audio** | Field `atmosphere.transition_text`, `drafts` (dipisah koma), serta `audio_url` khusus adegan `call` | Accordion **Scene Atmosphere & Type-and-Erase**: `Transition Note`, dropdown **SFX Bawaan** (`ping`, `typing`, `shutter`, `call`, `chime`), dan textarea `drafts` multi-baris |
| **Payload Tersimpan** | Mengirim keys v1 datar (`story_clock`, `checkpoints`, `app_status`, `instagram_posts`, dll.); backend melakukan upgrade ke v2 | Mengirim keys v1 datar + blok parsial `device` (`owner`, `passcode`, `wallpapers`, `appearance`) dan `checkpoints` |

---

## 7. Alur Tampil & Eksekusi di Sisi Reader

### A. Urutan Interaksi dari Gerbang Baca hingga Simulasi Berakhir

```mermaid
sequenceDiagram
    actor Reader as Pembaca
    participant Gate as ReadingScreen / ReadingView
    participant API as Backend Golang API
    participant Player as ModernPhonePlayer
    participant Local as SharedPrefs / localStorage

    Reader->>Gate: Buka Episode AU Modern
    Gate->>API: GET reader/series/:sId/episodes/:eId (atau /episodes/:id/read tamu Web)

    alt Terkunci Paywall (402 / 403 / locked=true)
        API-->>Gate: Data meta + phone_config tanpa au_script
        Gate-->>Reader: Tampil Halaman / Banner Paywall Koin
        Reader->>Gate: Klik Unlock / Beli Episode
        Gate->>API: POST reader/episodes/:epId/unlock
        Gate->>API: Muat ulang episode untuk menerima au_script
    else Akses Terbuka / Gratis
        API-->>Gate: phone_config (PIN disanitasi) + characters + au_script
    end

    Gate->>Player: Mount ModernPhonePlayer(fullScreen: true)
    Player->>Local: Muat state lokal (screen, pin_unlocked, checkpoint_idx, revealed)
    Note over Player,API: Flutter memanggil GET .../au-progress bila lokal kosong
    Note over Player,Local: Web memulihkan hanya dari localStorage saat mount
    Player-->>Reader: Render Lockscreen iOS 26 (Jam, Tanggal, Cuaca, Banner Notif)

    opt Bila has_passcode == true dan belum terbuka
        Reader->>Player: Swipe/Ketuk Buka -> Masukkan PIN 4-8 Digit
        Player->>API: POST reader/series/:sId/verify-passcode (kecuali mode Test Rig)
        API-->>Player: valid: true -> buka Homescreen
    end

    Player-->>Reader: Masuk Homescreen (Calendar & Weather Widgets, Grid App, Dock)
    Reader->>Player: Ketuk App Chat / Sub-app Lain
    loop Ketuk Composer QuickType atau Pilih Balasan
        Player-->>Reader: Tampil Bubble / Efek Atmosfer / Draft Dihapus / Modal Spesial
        Player->>Local: Simpan state lokal instan
        Player->>API: PUT .../au-progress (Flutter tiap aksi, Web debounce 1500 ms)
    end
```

### B. State Machine Layar Ponsel Virtual (`ModernPhonePlayer`)

```mermaid
stateDiagram-v2
    [*] --> Lockscreen
    Lockscreen --> Passcode: Ketuk Buka (bila has_passcode=true)
    Lockscreen --> Homescreen: Ketuk Buka / Notif (bila tanpa PIN)
    Passcode --> Homescreen: PIN Valid via API
    Passcode --> Lockscreen: Kembali

    Homescreen --> MessagesApp: Ketuk Chat / WhatsApp / LINE / Kakao
    Homescreen --> InstagramApp: Ketuk Instagram
    Homescreen --> XApp: Ketuk X / Twitter
    Homescreen --> NotesApp: Ketuk Notes
    Homescreen --> PhotosApp: Ketuk Photos
    Homescreen --> SafariCheckpoints: Ketuk Safari / Checkpoints
    Homescreen --> PhoneDialer: Ketuk Phone
    Homescreen --> WeatherApp: Ketuk Weather / Widget
    Homescreen --> CalendarApp: Ketuk Calendar / Widget
    Homescreen --> MusicApp: Ketuk Music
    Homescreen --> SettingsApp: Ketuk Settings (Tema, Nama Pembaca, Reset)

    MessagesApp --> IncomingCall: Adegan type call / incoming_call
    MessagesApp --> EndingBlackout: Adegan type ending / blackout atau akhir episode
    MessagesApp --> DedicatedWebApps: Layar Penuh Web (facetime, bank, youtube, shopee)
    IncomingCall --> MessagesApp: Tolak atau Tutup Panggilan
    EndingBlackout --> Homescreen: Tombol Kembali ke Homescreen
    EndingBlackout --> Lockscreen: Ulangi dari Awal
```

*Catatan*: Pada **Flutter** (`ModernPhoneState`), `ModernPhonePlayer` memakai sealed class berisi **16 state** (adegan `bank`, `youtube`, `shopee`, dan `post_on_x` dirender sebagai kartu interaktif inline di ruang chat, sementara `call` memicu layar `IncomingCallPhoneState`). Pada **Web Next.js** (`PhoneScreenState`), selain ke-16 layar tersebut tersedia layar penuh dedikasi untuk `facetime`, `bank`, `youtube`, `shopee`, dan `blackout` (total **19 tipe state layar**).

### C. Mesin Eksekusi Ganda (Flow Graph FSM vs Checkpoint Linear)

Baik `FlowRuntime` di Dart (`modern_player_flow.dart`) maupun `createFlowRuntime` di TypeScript (`web_app/lib/au-schema.ts`) dirancang dengan perilaku identik:
1. **Deteksi Mode**: Jika `au_script.flow.scenes` tidak kosong, player masuk ke **Mode Flow**. Jika kosong, player otomatis jatuh kembali ke **Mode Checkpoint Linear** (`checkpoints[]`).
2. **Eksekusi Mode Flow**:
   - Memetakan setiap adegan berdasarkan `id`, mulai dari `flow.start`.
   - Ketuk lanjut mengikuti pointer `scene.next`.
   - Pada adegan dengan `choices[]`: memilih opsi `i` menambahkan `point`, mengevaluasi pencapaian ending via ambang batas `ending_threshold` (pemilihan ending deterministik berdasarkan urutan alfabetis ID ending agar Web dan Flutter selalu memilih ending yang sama), menampilkan gelembung balasan penulis (`responses[]`), lalu melompat ke node `picked.to`.
   - Memasuki tipe `ending` menandai `isFinished = true` dan memicu layar `EndingBlackout`.
3. **Eksekusi Mode Checkpoint**:
   - Memunculkan daftar `scenes` dalam `checkpoints[activeCheckpointIdx]` satu demi satu (`_revealedMessagesCount` / `revealedCount`) setiap kali pembaca mengetuk bar QuickType di bawah ruang chat.
   - Saat adegan terakhir checkpoint terlewati, pembaca berpindah ke checkpoint berikutnya (atau dapat melompat langsung melalui ikon **Safari / Checkpoints** di Homescreen).

### D. Fitur Interaktif Tambahan di Player
- **Interpolasi Persona Pembaca**: Token `{{reader_name}}`, `{reader_name}`, `{{name}}`, atau `{name}` pada dialog/post/catatan otomatis diganti dengan nama pembaca (default `"Kamu"`, bisa diubah di menu **Settings** saat `allow_reader_name` aktif).
- **Audio & Sound Effects (SFX)**:
  - **Web Player**: Memutar SFX berbasis **Web Audio API (`AudioContext` + oscillator)** melalui `playBuiltInSound` untuk bunyi instan *zero-latency* (`ping`, `typing`, `shutter`, `chime`, `call`) serta `new Audio(url)` untuk URL audio eksternal.
  - **Flutter Player**: BGM episode (`episode['music_path']`) dimuat terpisah di tingkat `ReadingScreen` menggunakan paket **`just_audio`** (`MusicPlayerWidget`). Di dalam `ModernPhonePlayer` sendiri, panggilan masuk (`_buildIncomingCallOverlay`) dan Music app tampil sebagai simulasi visual + teks transkrip suara.
- **Type-and-Erase & Atmosphere**:
  - **Web**: Menjalankan animasi mengetik lalu menghapus secara bertahap (`runDraftsAnimation`) dengan bunyi ketikan & klik serta banner transisi `atmosphereActive` berdurasi `2.6` detik.
  - **Flutter**: Merender badge indikator `"Draf dihapus: ..."` dan kapsul kartu `atmosphere` tepat di atas gelembung pesan terkait.
- **Dynamic Notifications & Notes Unlock**: Adegan bertipe `note_unlock` membuka kunci catatan dengan `note_id` tertentu di aplikasi Notes; Notification Center (di status bar / layar atas) memungkinkan pembaca langsung melompat ke aplikasi Messages.

---

## 8. Referensi Endpoint API AU Modern

| Grup | Method & Endpoint (`/api/v1/...`) | Fungsi Utama |
| :--- | :--- | :--- |
| **Schema Contract** | `GET /author/au/schema` | Mengambil `format_version`, `scene_types`, `apps`, limits Free/Pro, dan `document_limits` |
| **Author Series** | `PUT /author/series/:id` | Menyimpan `au_type`, `phone_config` (dinormalisasi ke v2 -> R2), `characters`, dan slug |
| **Author Episode** | `POST /author/series/:seriesId/episodes` | Membuat episode baru (dicek batas maks 3 episode untuk seri Modern Free Author) |
| **Author Episode** | `PATCH /author/episodes/:id` | Menyimpan `au_script` (dinormalisasi ke v2 -> validasi kuota/graf -> R2) |
| **Author Publish** | `POST /author/episodes/:id/publish` | Menerbitkan episode (cek isi konten + penolakan status `scheduled` pada Free Author) |
| **Author Media** | `POST /author/uploads/media` | Upload gambar/audio multipart lewat `pkg/media` (MIME sniff, resize, transcode) -> Cloudflare R2 |
| **Author Media** | `GET /author/uploads/limits` | Membaca plafon ukuran/durasi upload aktif dari server |
| **Reader Episode** | `GET /episodes/:id/read` *(publik/tamu)* | Membaca episode; menyembunyikan `au_script` jika terkunci dan menghapus `passcode` |
| **Reader Episode** | `GET /reader/series/:id/episodes/:epId` *(login)* | Sama dengan di atas plus akses status unlock user (mendukung opsional `?checkpoint=N`) |
| **Reader Unlock** | `POST /reader/episodes/:id/unlock` | Membuka paywall episode menggunakan saldo koin pembaca |
| **Reader Passcode** | `POST /reader/series/:id/verify-passcode` | Validasi PIN lockscreen/app terhadap nilai di R2 `PhoneDoc` (dengan rate limiter `BucketPasscode`) |
| **Reader Progress** | `GET` & `PUT /reader/series/:id/episodes/:epId/au-progress` | Membaca & menyimpan JSONB `AuProgressState` di `trc_reading_histories.au_state` untuk sinkronisasi lintas perangkat |

---

## 9. Peta Berkas & Uji Paritas Lintas-Runtime

| Area | Berkas Sumber Utama |
| :--- | :--- |
| **Kontrak Lintas-Platform** | [contracts/au-modern-contract.json](../contracts/au-modern-contract.json) |
| **Backend Skema & Engine** | [schema.go](../backend_golang/pkg/modernau/schema.go), [normalize.go](../backend_golang/pkg/modernau/normalize.go), [validate.go](../backend_golang/pkg/modernau/validate.go), [project.go](../backend_golang/pkg/modernau/project.go) |
| **Backend Storage & Media** | [au_store.go](../backend_golang/pkg/r2/au_store.go), [media.go](../backend_golang/pkg/media/media.go), [detect.go](../backend_golang/pkg/media/detect.go), [policy.go](../backend_golang/pkg/media/policy.go) |
| **Backend Services & Controller** | [au_modern_helper.go](../backend_golang/services/au_modern_helper.go), [episode_service.go](../backend_golang/services/episode_service.go), [series_service.go](../backend_golang/services/series_service.go), [au_schema_controller.go](../backend_golang/controllers/author/au_schema_controller.go), [reading_controller.go](../backend_golang/controllers/reader/reading_controller.go), [au_progress_controller.go](../backend_golang/controllers/reader/au_progress_controller.go) |
| **Migrasi DB** | [000021_add_au_formats_and_author_pro.up.sql](../backend_golang/migrations/000021_add_au_formats_and_author_pro.up.sql), [000022_extend_au_modern_studio.up.sql](../backend_golang/migrations/000022_extend_au_modern_studio.up.sql) |
| **Flutter Studio & Schema v2** | [modern_studio_screen.dart](../frontend/lib/features/author/screens/modern_studio_screen.dart), [au_modern_schema.dart](../frontend/lib/features/author/models/au_modern_schema.dart), [au_device_editor.dart](../frontend/lib/features/author/widgets/au_device_editor.dart), [au_home_screen_editor.dart](../frontend/lib/features/author/widgets/au_home_screen_editor.dart), [au_flow_editor.dart](../frontend/lib/features/author/widgets/au_flow_editor.dart) |
| **Flutter Reader & Services** | [reading_screen.dart](../frontend/lib/features/reader/screens/reading_screen.dart), [modern_phone_player.dart](../frontend/lib/features/reader/widgets/modern_phone_player.dart), [modern_player_flow.dart](../frontend/lib/features/reader/widgets/modern_player_flow.dart), [image_service.dart](../frontend/lib/core/services/image_service.dart), [api_endpoints.dart](../frontend/lib/core/constants/api_endpoints.dart) |
| **Web Studio & Reader** | [modern-studio/page.tsx](../web_app/app/author/episodes/%5Bid%5D/modern-studio/page.tsx), [au-schema.ts](../web_app/lib/au-schema.ts), [api-client.ts](../web_app/lib/api-client.ts), [reading-view.tsx](../web_app/components/reader/reading-view.tsx), [modern-phone-player.tsx](../web_app/components/reader/modern-phone-player.tsx) |
| **Test Suites Utama** | [au-contract.test.ts](../web_app/lib/au-contract.test.ts), [au-schema.test.ts](../web_app/lib/au-schema.test.ts), [modern-phone-player.test.cjs](../web_app/components/reader/modern-phone-player.test.cjs), [au_scene_type_parity_test.dart](../frontend/test/au_scene_type_parity_test.dart), [modern_player_flow_test.dart](../frontend/test/modern_player_flow_test.dart), [modern_studio_wizard_test.dart](../frontend/test/modern_studio_wizard_test.dart), [au_modern_player_test.dart](../frontend/test/au_modern_player_test.dart), [contract_parity_test.go](../backend_golang/pkg/modernau/contract_parity_test.go), [normalize_test.go](../backend_golang/pkg/modernau/normalize_test.go), [project_test.go](../backend_golang/pkg/modernau/project_test.go), [validate_test.go](../backend_golang/pkg/modernau/validate_test.go), [au_store_test.go](../backend_golang/pkg/r2/au_store_test.go) |

---

## 10. Catatan Kesenjangan & Status Transisi v1 ke v2

Berdasarkan pembacaan langsung kode saat ini, berikut adalah beberapa hal penting yang berada dalam kondisi transisi atau memiliki perbedaan antar-platform:

1. **Editor v2 Belum Terpasang di UI Studio Aktif**:
   - Di Flutter, komponen `AuDeviceEditor`, `AuHomeScreenEditor`, dan `AuFlowEditor` beserta unit test-nya sudah tersedia untuk mengedit model v2 dan graf `flow` bercabang, namun ketiganya **belum di-mount** di `ModernStudioScreen`.
   - Di Web, `modern-studio/page.tsx` juga belum menyediakan editor graf node visual `flow`; kedua studio masih mengirim skrip berbentuk array `checkpoints`.
2. **Endpoint `?checkpoint=N` Belum Dipakai oleh Klien Reader**:
   - Backend `reading_controller.go` telah menyiapkan pemotongan progresif (`sliceScriptByCheckpoint`), tetapi `reading_screen.dart` (Flutter) maupun `reading-view.tsx` (Web) saat ini masih memanggil endpoint baca tanpa query parameter `?checkpoint=`.
3. **Sinkronisasi Progres Lintas Perangkat (Arah Tarik Web)**:
   - Flutter `ModernPhonePlayer` melakukan **push** (`PUT .../au-progress`) sekaligus **pull fallback** (`GET .../au-progress`) saat state lokal `SharedPreferences` kosong.
   - Web `ModernPhonePlayer` memulihkan state lokal terlebih dahulu, memakai `GET .../au-progress` saat state lokal kosong, lalu melakukan **push** dengan debounce `1500 ms` ke `PUT .../au-progress`. Konflik state lintas perangkat masih membutuhkan QC backend hidup.
4. **Pemutaran Audio di Dalam Player Ponsel Flutter**:
   - Player Web mensintesis SFX via Web Audio API (`playBuiltInSound`) dan memutar URL audio eksternal (`new Audio`), sedangkan `ModernPhonePlayer` di Flutter saat ini merender efek adegan panggilan dan aplikasi Music secara visual (pemutaran audio BGM di Flutter berjalan di level `ReadingScreen` menggunakan `just_audio` untuk `episode['music_path']`).
