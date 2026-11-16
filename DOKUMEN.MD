# BLUEPRINT ARSITEKTUR & RENCANA PENGEMBANGAN

# PLATFORM MULTI-FORMAT AU READER: AU KLASIK & AU MODERN INTERAKTIF

**Proyek:** AU Reader / Altverse  

**Tech Stack:** Flutter (Frontend App) + Golang (High-Performance Backend) + PostgreSQL (Relational & JSONB Storage)  

**Dokumen:** Visi Produk, Analisis Domain, Desain Sistem, Arsitektur Mesin, dan Rencana Eksekusi  



---



## 1. Executive Summary & Hasil Pembelajaran (Domain Learning)



### 1.1. Pergeseran Paradigma: Apa itu AU Modern Interaktif?

Berdasarkan riset mendalam terhadap fenomena fiksi penggemar di platform X (Twitter) dan bedah sistem pada karya-karya viral seperti *With Love, Raden Mas Arsana* (`au.jeanverseis.com`) serta *UNKNOWN* (`lngshot-au-unknown.rinai.workers.dev`):



* **AU Klasik (Lama / Non-Interaktif):**

  Cerita fiksi berbasis part vertikal di mana penulis mengunggah tangkapan layar statis (*fake chat* WhatsApp/iMessage, *fake tweet*, *fake Instagram*) yang diselingi paragraf narasi. Pembaca bersikap pasif (hanya *scrolling* gambar dan teks).

* **AU Modern (Interaktif / *Fake-Phone Simulation*):**

  Bukan sekadar mengganti latar cerita menjadi masa kini, melainkan **mentransformasi medium membaca menjadi simulasi antarmuka ponsel pintar (*fake smartphone experience*) secara utuh**. 

  Pembaca berperan sebagai *protagonis / pemilik ponsel* tersebut:

  1. **Lockscreen & Passcode Puzzle:** Cerita tidak langsung terbuka, melainkan menuntut pemecahan teka-teki sandi (*puzzle passcode*) yang petunjuknya disematkan dalam narasi, media sosial fiktif, atau media eksternal.

  2. **Ilusi Kebebasan Menjelajah (*Selective Interactivity*):** Layar utama menampilkan 8–11 aplikasi iOS realistis. Ada aplikasi yang **Hidup** (penuh fungsi relevan cerita), **Setengah Hidup** (bisa dibuka namun hanya tombol tertentu yang aktif), dan **Pajangan / Dekoratif** (membangun atmosfer tanpa aksi).

  3. **Instagram sebagai Etalase Karakter:** Feed foto, bio, profil, dan tombol *Like* yang reaktif menjadi medium utama membangun kepribadian tokoh tanpa terasa seperti membaca eksposisi teks yang kaku.

  4. **Messages (*Guided Typing Engine*):** Pembaca mengetik di papan ketik virtual, namun huruf dan kalimat yang terkirim dikendalikan oleh skrip cerita penulis (*auto-guided dialogue*), menciptakan sensasi mengetik dialog sendiri secara imersif.

  5. **Panggilan Suara / FaceTime Masuk:** Muncul sebagai *overlay* darurat dengan dering, timer aktif, dan transkrip teks dinamis. Panggilan bertindak sebagai **gerbang wajib (*mandatory gate*)** - cerita tidak akan melompat ke babak berikutnya jika telepon belum dijawab.

  6. **Safari sebagai Saklar Checkpoint (*Scene Switcher*):** Browser di dalam simulasi HP difungsikan sebagai daftar Checkpoint 1 sampai 5. Memilih checkpoint memicu saklar adegan (*stage trigger*) yang meluncurkan utas obrolan baru atau panggilan masuk berikutnya.



### 1.2. Visi Produk AU Reader (Altverse)

Membangun platform ekosistem tunggal yang menyatukan:

* **2 Peran Pengguna:** `Reader` (Pembaca / Pemain Cerita) dan `Author` (Kreator Konten & Pengembang Alur).

* **2 Format Karya:** `AU Klasik` (Pembacaan vertikal berbasis episode) dan `AU Modern` (Simulasi ponsel interaktif dengan sinkronisasi progres ke akun pengguna di server).



---



## 2. Analisis Peran & Kebutuhan Fitur (User Experience)



### 2.1. Sisi Reader (Pembaca)



| Fitur | AU Klasik (Lama) | AU Modern (Interaktif) |

| :--- | :--- | :--- |

| **Penyajian di Katalog** | Badge visual abu/netral *"AU Biasa"* | Badge visual aksen neon/khas *"AU Modern Interaktif"* |

| **Halaman Detail** | Sinopsis, jumlah episode/part, tombol *"Mulai Baca"* | Sinopsis, petunjuk awal, jumlah checkpoint, tombol *"Mulai Mainkan Ponsel"* |

| **Player Interface** | Layar gulir vertikal (*continuous scroll*) gambar fake chat + teks | Layar simulasi ponsel *fullscreen* dengan status bar, notch/Dynamic Island, dan dock |

| **Mekanika Progres** | Riwayat part terakhir yang dibuka | Penyimpanan checkpoint aktif, adegan terakhir, dan status buka kunci passcode di cloud |

| **Interaksi Langsung** | Like, komentar, bookmark part | Menjawab telepon, memecahkan passcode, guided typing chat, eksplorasi IG |

| **Multi-Device Sync** | Tersimpan di database per akun | Progres checkpoint dan status ponsel tetap berlanjut walau ganti perangkat |



### 2.2. Sisi Author (Kreator)



| Tahap Pembuatan | AU Klasik (Lama) | AU Modern (Interaktif) |

| :--- | :--- | :--- |

| **Inisiasi Proyek** | Memilih tipe "AU Klasik", mengisi metadata & karakter | Memilih tipe "AU Modern", mengisi metadata & basis karakter |

| **Library Karakter** | Dipakai untuk visualisasi avatar obrolan & header | Terintegrasi otomatis ke kontak WhatsApp/iMessage, profil IG, riwayat telepon, dan email |

| **Editor Konten** | *Block Assembler*: Tambah blok narasi, blok fake chat, blok tweet | *Wizard-based Phone Configurator* & *Linear Scene Sequencer* |

| **Konfigurasi Ponsel** | Tidak ada | Memilih wallpaper, status aplikasi (Hidup / Setengah / Pajangan), passcode |

| **Penyusunan Alur** | Urutan part 001, 002, 003 | Alur adegan: Trigger (misal: Checkpoint 2 ditekan) &rarr; Aksi (Telepon berdering, pesan otomatis muncul) |

| **Pratinjau Pengujian** | Preview render gambar part | Emulator pratinjau interaktif dengan tombol *Skip to Checkpoint* & *Fast-Forward Typing* |

| **Analitik & Metrik** | Jumlah pembaca per part & *drop-off rate* | Corong konversi checkpoint: % unlock passcode, % tembus Checkpoint 1–5, titik berhenti terbanyak |



---



## 3. Arsitektur Teknis Sistem (Flutter + Go + PostgreSQL)



```mermaid

graph TD

    subgraph Client [Frontend: Flutter Application]

        A[Catalog & Discovery] --> B{Pilih Tipe AU}

        B -->|AU Klasik| C[Classic Vertical Reader Engine]

        B -->|AU Modern| D[Phone Simulation Runtime Engine]

        

        subgraph PhoneEngine [Komponen Phone Simulation]

            D1[Lockscreen & Passcode Gate]

            D2[Homescreen & App Matrix]

            D3[Guided Typing Chat Runner]

            D4[Call & Facetime Overlay System]

            D5[Safari Checkpoint Switcher]

            D6[Instagram Character Showcase]

        end

        D --> PhoneEngine

    end



    subgraph Backend [Backend: Golang Clean Architecture]

        API[Gin HTTP Router & Controllers]

        Auth[JWT Middleware & Role Guard]

        SceneEngine[Gated Scene Delivery Service]

        PasscodeVal[Server-side Passcode Verifier]

        ProgService[Progress & State Sync Service]

        AnalyticsEngine[Funnel Analytics Processor]

    end



    subgraph Database [Database: PostgreSQL]

        T_Users[(usr_users)]

        T_Projects[(cnt_series: type 'classic'|'modern')]

        T_Episodes[(cnt_episodes: blocks / scene snapshots)]

        T_Progress[(trc_reading_progress: JSONB state)]

        T_Analytics[(trc_scene_analytics)]

    end



    Client -->|REST & WS Tokenized| API

    API --> Auth

    Auth --> SceneEngine

    Auth --> PasscodeVal

    Auth --> ProgService

    Auth --> AnalyticsEngine



    SceneEngine --> Database

    PasscodeVal --> Database

    ProgService --> Database

    AnalyticsEngine --> Database

```



### 3.1. Keamanan & Proteksi Cerita di Backend (Pelajaran dari Scrape UNKNOWN)

* **Masalah pada versi web statis:** Pada proyek seperti *UNKNOWN*, seluruh passcode, transkrip obrolan, dan adegan akhir dimuat dalam satu file HTML mentah, sehingga mudah dibobol (*inspect element*) sebelum pembaca menyelesaikan teka-teki.

* **Solusi Arsitektur Go:**

  1. **Server-side Passcode Verification:** Kunci sandi diverifikasi di server Go (`POST /api/v1/modern-au/:id/verify-passcode`). Jika salah, server tidak mengembalikan token adegan.

  2. **Gated Stage Delivery (Pengiriman Adegan Bertahap):** Backend hanya mengirimkan *payload* adegan yang sesuai dengan checkpoint aktif pengguna. Konten Checkpoint 4 tidak akan pernah dikirim ke aplikasi jika pengguna baru berada di Checkpoint 1.

  3. **Passcode Puzzle Bergilir (*Time-based Rolling Code*):** Dihitung berdasarkan jam server backend (bukan jam lokal gawai pembaca) agar puzzle tidak dapat dimanipulasi dengan memajukan jam HP.



---



## 4. Desain Skema Database (PostgreSQL)



### 4.1. Pembaruan Tabel Eksisting: `cnt_series`

Menambahkan kolom penentu tipe karya dan konfigurasi dasar:

```sql

ALTER TABLE cnt_series 

ADD COLUMN IF NOT EXISTS au_type VARCHAR(20) NOT NULL DEFAULT 'classic' CHECK (au_type IN ('classic', 'modern')),

ADD COLUMN IF NOT EXISTS phone_config JSONB DEFAULT NULL;

```



#### Struktur `phone_config` (JSONB)

```json

{

  "device_model": "iphone_15_pro",

  "story_clock": "09:41",

  "story_date": "Senin, 14 Oktober",

  "battery_percentage": 85,

  "lockscreen_wallpaper_url": "/images/wallpapers/lock_01.jpg",

  "homescreen_wallpaper_url": "/images/wallpapers/home_01.jpg",

  "passcode_type": "puzzle",

  "passcode_hash": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",

  "passcode_hint": "Temukan jam terakhir kereta di chat bersama Dimas",

  "rolling_passcode_rule": null,

  "installed_apps": [

    {"id": "messages", "name": "Messages", "status": "active", "badge_count": 3},

    {"id": "phone", "name": "Phone", "status": "active", "badge_count": 1},

    {"id": "instagram", "name": "Instagram", "status": "semi_active", "badge_count": 0},

    {"id": "safari", "name": "Safari", "status": "active", "badge_count": 0},

    {"id": "notes", "name": "Notes", "status": "semi_active", "badge_count": 0},

    {"id": "photos", "name": "Photos", "status": "semi_active", "badge_count": 0},

    {"id": "camera", "name": "Camera", "status": "dummy", "badge_count": 0},

    {"id": "settings", "name": "Settings", "status": "dummy", "badge_count": 0}

  ]

}

```



### 4.2. Tabel Adegan Bertahap: `cnt_modern_scenes`

Menyimpan naskah dan trigger per checkpoint:

```sql

CREATE TABLE IF NOT EXISTS cnt_modern_scenes (

    id BIGSERIAL PRIMARY KEY,

    series_id BIGINT NOT NULL REFERENCES cnt_series(id) ON DELETE CASCADE,

    checkpoint_index INT NOT NULL DEFAULT 1,

    title VARCHAR(150) NOT NULL,

    trigger_type VARCHAR(50) NOT NULL, -- 'passcode_unlocked', 'checkpoint_click', 'call_accepted', 'app_opened'

    trigger_target VARCHAR(100) DEFAULT NULL, -- 'safari_cp_2', 'phone_incoming_01'

    actions JSONB NOT NULL,

    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,

    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP

);



CREATE INDEX IF NOT EXISTS idx_modern_scenes_series_cp ON cnt_modern_scenes(series_id, checkpoint_index);

```



#### Struktur `actions` (JSONB)

```json

[

  {

    "type": "incoming_call",

    "caller_name": "Raden Mas Arsana",

    "caller_avatar": "/images/characters/arsana.jpg",

    "ring_duration_seconds": 25,

    "mandatory": true,

    "dialogue_script": [

      {"speaker": "them", "text": "Halo? Kamu sudah sampai stasiun?", "delay_ms": 1500},

      {"speaker": "me", "text": "Baru turun KRL, Mas. Rame banget.", "delay_ms": 3000},

      {"speaker": "them", "text": "Jangan keluar pintu barat ya, tunggu di utara.", "delay_ms": 4000}

    ]

  },

  {

    "type": "new_message_thread",

    "contact_id": "arsana",

    "contact_name": "Mas Arsana",

    "messages": [

      {"sender": "them", "text": "Aku pakai kemeja abu-abu.", "delay_after_call_ms": 1000},

      {"sender": "me", "text": "Oke, aku jalan ke sana.", "auto_guided": true}

    ]

  },

  {

    "type": "unlock_checkpoint",

    "checkpoint_to_enable": 2

  }

]

```



### 4.3. Tabel Progres Bacaan Cloud: `trc_modern_progress`

```sql

CREATE TABLE IF NOT EXISTS trc_modern_progress (

    id BIGSERIAL PRIMARY KEY,

    user_id BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,

    series_id BIGINT NOT NULL REFERENCES cnt_series(id) ON DELETE CASCADE,

    passcode_unlocked BOOLEAN DEFAULT FALSE,

    current_checkpoint INT NOT NULL DEFAULT 1,

    active_scene_id BIGINT REFERENCES cnt_modern_scenes(id) ON DELETE SET NULL,

    completed_actions JSONB DEFAULT '[]'::jsonb,

    is_finished BOOLEAN DEFAULT FALSE,

    last_played_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,

    UNIQUE(user_id, series_id)

);



CREATE INDEX IF NOT EXISTS idx_modern_prog_user_series ON trc_modern_progress(user_id, series_id);

```



### 4.4. Tabel Corong Analitik Author: `trc_modern_analytics`

```sql

CREATE TABLE IF NOT EXISTS trc_modern_analytics (

    id BIGSERIAL PRIMARY KEY,

    series_id BIGINT NOT NULL REFERENCES cnt_series(id) ON DELETE CASCADE,

    user_id BIGINT REFERENCES usr_users(id) ON DELETE SET NULL,

    event_type VARCHAR(50) NOT NULL, -- 'session_start', 'passcode_success', 'checkpoint_reached', 'call_answered', 'story_completed'

    checkpoint_reached INT DEFAULT 0,

    metadata JSONB DEFAULT '{}'::jsonb,

    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP

);



CREATE INDEX IF NOT EXISTS idx_modern_analytics_series ON trc_modern_analytics(series_id, event_type);

```



---



## 5. Rencana Arsitektur Frontend Flutter (Phone Engine)



### 5.1. Struktur Modularisasi (`frontend/lib/features/modern_au/`)

```

frontend/lib/features/modern_au/

 models/

    phone_config_model.dart       # Pengaturan visual HP, wallpaper, status apps

    modern_scene_model.dart       # Naskah adegan, action list, call scripts

    modern_progress_model.dart    # Status progres aktif pembaca

 providers/

    phone_engine_provider.dart    # State machine pengendali layar HP, apps, call overlay

    script_runner_provider.dart   # Eksekutor alur adegan, auto-typing, checkpoint unlocks

 screens/

    modern_player_screen.dart     # Layar pembungkus ponsel fullscreen (Player utama)

    modern_builder_screen.dart    # Studio wizard untuk Author menyusun HP & naskah

    modern_analytics_screen.dart  # Visualisasi corong checkpoint untuk Author

 widgets/

    phone_frame.dart              # Bezel iPhone, Dynamic Island, status bar waktu & sinyal

    lockscreen_view.dart          # Jam besar, wallpaper, gesek & passcode keypad

    homescreen_view.dart          # Grid ikon aplikasi, status badge, dan bottom dock

    call_overlay.dart             # Layar panggilan masuk/keluar suara & FaceTime

    guided_keyboard.dart          # Virtual keyboard dengan feedback auto-typing

    apps/

        app_messages_view.dart    # Antarmuka chat WhatsApp/iMessage interaktif

        app_instagram_view.dart   # Profil karakter, feed foto, tombol Like aktif

        app_safari_view.dart      # Tempat tersembunyinya Checkpoint 1 sampai 5

        app_notes_view.dart       # Catatan rahasia alur cerita

        app_photos_view.dart      # Galeri bukti & kenangan tokoh

        app_dummy_view.dart       # Tampilan pajangan untuk aplikasi non-aktif

```



### 5.2. Logika Inti *Guided Typing Keyboard*

Untuk menciptakan ilusi bahwa pembaca mengetik obrolan tanpa membiarkan dialog melenceng dari naskah:

```dart

class GuidedChatInputController extends ChangeNotifier {

  final String targetSentence;

  int _charIndex = 0;

  String _currentText = "";



  GuidedChatInputController({required this.targetSentence});



  String get displayedText => _currentText;

  bool get isComplete => _charIndex >= targetSentence.length;



  /// Setiap kali tombol keyboard apapun ditekan oleh pembaca,

  /// karakter naskah asli bertambah 1–3 huruf secara dinamis.

  void onVirtualKeyPressed() {

    if (isComplete) return;

    int chunk = (_charIndex + 2 <= targetSentence.length) ? 2 : 1;

    _charIndex += chunk;

    _currentText = targetSentence.substring(0, _charIndex);

    notifyListeners();

  }



  void reset(String newSentence) {

    targetSentence = newSentence;

    _charIndex = 0;

    _currentText = "";

    notifyListeners();

  }

}

```



---



## 6. Rencana Aksi Komprehensif & Roadmap Eksekusi (Master Implementation Plan)

Berikut adalah 6 fase terstruktur dan terpadu untuk mengeksekusi seluruh sistem AU Altverse (Klasik & Modern, Pengelompokkan Rapi Series-Episode, Tingkatan Author Pro, hingga Ketahanan Skala Besar):

### Fase 1: Fondasi Skema Database & Arsitektur Backend Go
1. **Migrasi Database PostgreSQL:**
   - Menambahkan kolom `au_type` (`classic` | `modern`) dan `phone_config` (JSONB) pada tabel `cnt_series`.
   - Menambahkan kolom `author_tier` (`free` | `pro`) pada tabel profil author (`usr_creators` / `usr_users`).
   - Membuat tabel baru `cnt_modern_scenes`, `trc_modern_progress`, `trc_modern_analytics`, dan `cnt_characters` (Character Bank).
   - Menyiapkan Partial Indexes & GIN Index untuk performa baca tinggi.
2. **Endpoint REST API Backend Go (Clean Architecture):**
   - Serial & Series Management: `POST /api/v1/author/series` (dengan Format Gate), `GET /api/v1/author/series` (dengan status & last episode info).
   - Tiering & Kuota Enforcement: Middleware validasi batas akun Free vs Pro (maks 15 adegan, maks 3 checkpoint, custom audio upload block).
   - Modern AU Gated Delivery: `GET /api/v1/reader/series/:id/modern-state?checkpoint=X` (payload terpotong per babak, hemat bandwidth).
   - Passcode Verification: `POST /api/v1/reader/series/:id/verify-passcode` (validasi aman di server dengan rate limiting).
   - Direct Presigned Media Upload: Endpoint penerbitan URL upload langsung ke S3/R2 untuk file gambar & audio telepon.

### Fase 2: Redesain Halaman Manajemen Serial & Navigasi Episode (Series Hub)
1. **Layar Manajemen Serial Pintar (`series_management_screen.dart`):**
   - Tampilan rak serial dengan badge format jelas: `[AU Modern]` vs `[AU Klasik]`.
   - Tombol Cerdas Otomatis (One-Tap Continue):
     * Serial dengan episode aktif: `[+] Tulis Episode [N+1]`.
     * Serial dengan draft tertunda: `[Lanjutkan Draft Episode N]`.
   - Sub-filter status (`Ongoing`, `Completed`, `Draft`) dan format (`Semua`, `AU Modern`, `AU Klasik`).
2. **Format Gate di Halaman Buat Serial (`create_series_screen.dart`):**
   - Pemilihan awal 2 kartu neo-brutalist (AU Klasik vs AU Modern) sebelum mengisi metadata.
3. **UI/UX Paywall Author Pro:**
   - Label gembok non-intrusif `[Icons.lock_rounded] [PRO]` pada fitur lanjutan (upload audio custom, adegan tanpa batas).
   - Modal dialog edukasi manfaat Author Pro bergaya neo-brutalist.

### Fase 3: In-App AU Builder Klasik & Bank Karakter (Canvas Assembler)
1. **Bank Karakter Global (Character Bank):**
   - Form pendaftaran tokoh serial (Nama, Username Twitter fiktif, Avatar Faceclaim, Warna Balon).
2. **In-App Block Assembler (`classic_studio_screen.dart`):**
   - Menggantikan placeholder `au_builder_placeholder_screen.dart`.
   - 4 Blok Fleksibel: Chat Engine (WA/iMessage/LINE/DM), Tweet X Lengkap (dengan QRT), Paragraf Narasi Prosa, dan Time/Location Banner.
   - Kanvas vertikal interaktif dengan drag-and-drop reorder dan inline quick editing.
3. **Integrasi dengan Flow Eksisting:**
   - Mempertahankan opsi `[Upload Gambar Cepat]` (`page_editor_screen.dart`) bagi author yang sudah memiliki screenshot dari Canva/iFake.

### Fase 4: Studio Kreator & Mesin Simulasi HP AU Modern (Modern Engine Core)
1. **Studio Wizard 4-Tahap (`modern_studio_screen.dart`):**
   - Tab 1: Phone Setup (Wallpaper Lockscreen/Homescreen, Jam Cerita, Matriks Status Aplikasi).
   - Tab 2: Passcode & Clue Setup (PIN 4-digit / 6-digit & teks petunjuk).
   - Tab 3: App Content Builder (Feed Instagram, Catatan Notes, Foto Galeri).
   - Tab 4: Infinity Script Sequencer (Penyusun adegan berantai trigger-aksi).
2. **In-App Test Rig Emulator:**
   - Fitur pratinjau langsung di gawai author dengan tombol percepat ketik dan lompat checkpoint.
3. **Flutter Runtime Phone Player (`modern_player_screen.dart`):**
   - Finite State Machine (`sealed class ModernPhoneState`) untuk kestabilan logika.
   - `PhoneFrame` bezel tipis iOS dengan status bar adaptif dan Dynamic Island.
   - Modul aplikasi: `LockscreenView`, `PasscodeKeypad`, `HomescreenView`, `AppMessagesView` (guided auto-typing), `CallOverlay` (panggilan masuk), `AppSafariView` (saklar checkpoint), dan ending layar hitam.

### Fase 5: Pengalaman Pembaca, Analitik, & Polish Copywriting
1. **Katalog & Filter Pembaca:**
   - Filter Discover: `Semua`, `AU Klasik`, `AU Modern Interaktif`.
   - Badge format tegas di kartu serial katalog.
2. **Cloud Resume System:**
   - Dialog otomatis saat pembaca kembali membuka AU Modern: *"Lanjutkan dari Checkpoint X"* atau *"Ulangi dari Awal"*.
3. **Dashboard Analitik Funnel:**
   - Visualisasi konversi corong checkpoint untuk mendeteksi titik drop-off pembaca.
4. **Revisi Copywriting Onboarding (Eksekusi Batch):**
   - Onboarding Slide 1: Menghapus kata "Webtoon" dan mengganti klaim "Ribuan Cerita" menjadi teks autentik general *"Jelajahi Beragam Semesta AU"*.

### Fase 6: Ketahanan Sistem, Pengujian Skala Besar, & Quality Assurance
1. **Optimasi Memori Client (Anti-OOM):**
   - Batasan memori cache gambar `ResizeImage(memCacheWidth/Height: 800)`.
   - Lazy loading dan auto-dispose sub-aplikasi HP saat kembali ke Homescreen.
   - Singleton Audio Controller dengan auto-stop saat jeda/keluar.
2. **Ketahanan Server & Database (Anti-Down):**
   - PgBouncer connection multiplexing untuk menampung ratusan ribu koneksi simultan.
   - Redis cache-aside untuk payload adegan dan metadata serial populer.
3. **Pengujian Kualitas Otomatis:**
   - `test/ui_qa_test.dart`: Memastikan 100% aturan Zero Emoji di antarmuka sistem (System UI) tetap terjaga.
   - `dart analyze lib`: Memastikan 0 warning dan 0 error pada seluruh codebase Flutter.
   - Unit test UseCases Go & FSM Flutter.

## 7. Komitmen Standar Kualitas (Quality & Design Rules)

* **Zero Generic AI Slop:** Desain antarmuka ponsel mengikuti proporsi visual iOS asli yang bersih, berani (*neo-brutalist tactile* di luar, dan realistik modern di dalam simulasi ponsel).

* **Zero Emojis in System Code & UI:** Menggunakan `Icons.*` bawaan Flutter untuk seluruh tombol, badge, navigasi, dan antarmuka sistem aplikasi AU Reader (dijaga otomatis oleh `ui_qa_test.dart`).

* **Kebebasan Kreatif Konten Cerita (Author Story Freedom):** Aturan anti-emoji TIDAK membatasi konten cerita di AU Modern maupun AU Klasik. Author memiliki kebebasan penuh menggunakan emoji pada teks dialog chat, bio media sosial karakter, tweet, atau catatan agar fiksi terasa natural dan ekspresif.

* **Tipografi Terintegrasi:** Menggunakan font bawaan proyek (`PlusJakartaSans`, `BricolageGrotesque`, `SpaceGrotesk`).

* **Integritas Kode & Pengujian:** Setiap modul baru divalidasi dengan `dart analyze lib` (0 warnings) dan pengujian otomatis backend maupun frontend sebelum integrasi live.







---



## 8. Taksonomi Kategori, Label (Badges), dan Filter Multi-Level



Berdasarkan kesepakatan sesi *brainstorming*, platform membutuhkan pembeda visual yang tegas agar ekspektasi pembaca dan alur kerja kreator selaras sejak awal:



### 8.1. Level 1: Label Format Utama (*Format Badge* - Wajib di Kartu & Detail)

Setiap karya memiliki label format yang menjadi pembeda utama:

* **`AU Modern (Interaktif)`**

  * **Visual:** Background warna aksen brand (#8B5CF6 / Neon), teks tebal on-color, ikon `Icons.phone_iphone_rounded`.

  * **Ekspektasi Pembaca:** Ini fiksi simulasi ponsel pintar; pembaca akan memegang ponsel karakter, menerima telepon, auto-typing, dan memecahkan puzzle.

* **`AU Klasik (Thread)`**

  * **Visual:** Background netral berbingkai tinta hitam (neo-brutalist), teks primer, ikon `Icons.auto_stories_rounded`.

  * **Ekspektasi Pembaca:** Ini fiksi bergulir vertikal berisi kumpulan part gambar *fake chat*, *fake tweet*, dan teks narasi.



### 8.2. Level 2: Kategori Setting & Tropes Khas Dunia AU

Pembaca AU tidak mencari genre bioskop konvensional saja, melainkan dunia fiksi dan dinamika relasi:

* **Setting Dunia:**

  * `#LokalAU` - Karakter dengan nama Indonesia, realitas KRL, kosan, ojol, warung kopi.

  * `#CollegeAU` - Kehidupan mahasiswa, kampus, BEM, kating vs maba.

  * `#OfficeAU` - Bos x karyawan, lembur kantor, korporat.

  * `#CoffeeShopAU` - Barista, pelanggan tetap, pertemuan tidak sengaja.

  * `#BackstageAU` - Dunia panggung, idol, aktor, dan kehidupan di balik layar.

* **Tropes / Dinamika Cerita:**

  * `#FakeDating` - Pacaran pura-pura yang berakhir saling cinta.

  * `#EnemiestoLovers` - Dari musuh bebuyutan menjadi kekasih.

  * `#FriendstoLovers` - Sahabat masa kecil / sahabat kampus jadi cinta.

  * `#SlowBurn` - Dinamika tarik-ulur yang berkembang perlahan.

  * `#RoommatesAU` - Tinggal satu atap atau bersebelahan kamar kos.



### 8.3. Level 3: Label Fitur Interaktivitas (Khusus AU Modern)

Ditampilkan pada kartu pratinjau atau halaman detail karya untuk menonjolkan fitur unik HP yang disiapkan author:

*  `Voice Call` - Terdapat simulasi telepon suara masuk sebagai gerbang cerita.

*  `Passcode Puzzle` - Membutuhkan pemecahan teka-teki sandi untuk membuka HP.

*  `Instagram Active` - Feed foto, bio, dan tombol like Instagram karakter dapat dieksplorasi.

*  `Checkpoints (1–5)` - Cerita terbagi ke dalam babak saklar di Safari.



### 8.4. Penempatan UI di Aplikasi

1. **Di Menu Author (`CreateSeriesScreen`):**

   * Pilihan paling atas berupa 2 kartu besar: **[AU Modern (Interaktif)]** atau **[AU Klasik (Thread)]**.

   * Pilihan chips: Genre umum + Sub-tipe Tropes AU.

2. **Di Kartu Cerita (`SeriesCard` / `au_card.dart`):**

   * Di sudut kiri atas cover gambar: Badge `INTERAKTIF` atau `KLASIK`.

3. **Di Halaman Discover & Search (`search_screen.dart`):**

   * Baris tab filter utama: `[ Semua ]` `[AU Modern]` `[AU Klasik]`.

   * Baris filter tagar: `#LokalAU`, `#CollegeAU`, `#FakeDating`, dll.



---



## 9. Log Catatan Brainstorming & Keputusan Produk (Running Brainstorm Log)



Dokumen ini bersifat dinamis sebagai *single source of truth*. Setiap poin baru dari sesi brainstorming bersama pengguna akan selalu didokumentasikan di bagian ini:



### Sesi Brainstorming #1 (4 November 2026):

1. **Fokus Menu Author:**

   * Di menu Author harus tersedia **Studio Pembuatan 2 Tipe AU sekaligus**:

     * Author bisa membuat **AU Modern** (simulasi HP interaktif lengkap dengan form konfigurasi ponsel, Instagram builder, passcode setup, dan urutan adegan).

     * Author juga bisa membuat **AU Model Lama** (penyusun part cerita bergambar fake-chat/tweet dan teks narasi).

2. **Keputusan Sistem Kategori & Labeling:**

   * Disepakati bahwa aplikasi memerlukan sistem taksonomi baru:

     - Format Badge (`AU Modern` vs `AU Klasik`).

     - Sub-kategori Tropes khas AU (`Lokal AU`, `College AU`, `Office AU`, `Fake Dating`, dll).

     - Feature Badges interaktivitas khusus AU Modern (`Voice Call`, `Passcode Puzzle`, `IG Feed`).

3. **Penyimpanan Dokumen Sentral:**

   * Seluruh arahan, visi, arsitektur, dan revisi didokumentasikan secara rapi di file `DOKUMEN.MD` sebagai acuan tetap sebelum dan selama eksekusi kode.

4. **Penegasan Aturan Mutlak Zero Emojis (No-Emoji Constraint):**

   * Sesuai standar desain dan quality gate proyek (ui_qa_test.dart), **TIDAK BOLEH ADA EMOJI SAMA SEKALI** di seluruh kode UI, teks antarmuka pengguna, label badge, maupun dokumen spesifikasi.

   * Seluruh penanda visual, badge, dan tombol WAJIB menggunakan ikon sistem Flutter (Icons.*) yang seragam, bersih, dan profesional.



### Sesi Brainstorming #2 (4 November 2026 - Revisi Copywriting & Brand Authenticity):

1. **Penghapusan Istilah 'Webtoon':**

   * **Temuan**: Pada layar Onboarding Slide 1 (`frontend/lib/features/auth/screens/onboarding_screen.dart:264`), terdapat judul teks *"Ribuan Cerita AU & Webtoon"*.

   * **Evaluasi**: Platform ini dibangun khusus dan terfokus pada Alternate Universe (AU), bukan platform komik Webtoon Korea. Penyebutan kata "Webtoon" menyimpang dari identitas inti produk.

   * **Keputusan Plan**: Kata "Webtoon" dihapus total dari seluruh copywriting aplikasi dan digantikan fokus murni ke semesta AU.

2. **Penghapusan Klaim Bombastis ('Ribuan Cerita') & Penyesuaian ke General:**

   * **Masalah**: Klaim "Ribuan Cerita" adalah klaim palsu/dibuat-buat (*invented numbers/slop*) karena platform masih berada di fase awal dan belum memiliki ribuan judul.

   * **Keputusan Plan**: Mengubah kalimat menjadi lebih jujur, autentik, dan general tanpa mencantumkan angka buatan.

   * **Target Perubahan Teks**:

     - *Sebelum*: `"Ribuan Cerita AU & Webtoon"`

     - *Sesudah (Pilihan Terpilih)*: `"Jelajahi Beragam Semesta AU"` (atau `"Eksplorasi Cerita AU Pilihan"`)

3. **Status Eksekusi**:

   * **DITAHAN DI PLAN (Belum dieksekusi di kode)** sesuai instruksi eksplisit pengguna ("*jangan dikerjakan cukup masukkan ke plan*"). Perubahan kode akan dieksekusi saat batch refactoring copywriting dibuka.



### Sesi Brainstorming #3 (4 November 2026 - Batasan Aturan Anti-Emoji vs Kebebasan Kreatif Author):

1. **Klarifikasi Batasan Anti-Emoji:**

   * **Aturan Anti-Emoji HANYA Berlaku untuk Cangkang Sistem Aplikasi (App Shell / System UI)**:

     - Tombol navigasi, header, tabs, filter, bottom sheet, kartu komik, status badge, modal dialog, error message, dan seluruh kode bawaan aplikasi di `lib/` tetap menerapkan aturan **ZERO EMOJI** dengan menggunakan `Icons.*` bawaan Flutter.

   * **Author Diberikan Kebebasan Penuh pada Konten Cerita (User-Generated Content)**:

     - Di dalam simulasi AU Modern (dan AU Klasik), karakter yang sedang chatting di WhatsApp, memposting tweet, atau mengisi bio Instagram tentu wajar menggunakan emoji sehari-hari (contoh: *"otw yaa"*, *"seriusan?!"*, *"mood: coffee"*).

     - Builder dan Player tidak boleh memfilter atau melarang author menggunakan emoji pada naskah cerita dan dialog karakter. Kebebasan ekspresi fiksi diserahkan sepenuhnya kepada author.

---

## 10. Deep-Dive UI/UX Seluruh Halaman Menu Author (All-Page Architecture)

Agar pengalaman Author terasa intuitif, berkelas (*clean neo-brutalist*), dan tidak membingungkan saat mengelola 2 tipe karya (AU Klasik & AU Modern), berikut adalah rancangan mendalam untuk setiap halaman di sisi Author:

### 10.1. Halaman Dashboard Author (`dashboard_screen.dart`)
* **Penyajian Metrik Dua Format:**
  - Header sapaan: `"Hi, [Nama Author]"` + badge `[CREATOR]`.
  - Kartu Ringkasan Cepat: Total Views, Followers, dan Koin Royalti yang dapat ditarik.
  - **Pembeda Format**: Kartu metrik membedakan statistik:
    * AU Klasik: Total Episode terbit, rata-rata durasi baca part.
    * AU Modern: Total Pemain HP, rata-rata checkpoint tercapai.
* **Hero Quick Action (Tombol Utama):**
  - Tombol PopPanel tebal: `[Icons.add_rounded] Buat Karya Baru` yang langsung memunculkan modal seleksi format.
* **Daftar Karya Aktif (Active Series Widget):**
  - Kartu serial ringkas dengan indikator format tegas:
    * Icon `[Icons.phone_iphone_rounded]` bertuliskan `AU Modern (Interaktif)`.
    * Icon `[Icons.auto_stories_rounded]` bertuliskan `AU Klasik (Thread)`.
  - Tombol cepat: `[Kelola Konten]`, `[Lihat Statistik]`.

### 10.2. Halaman Manajemen Karya / Series (`series_management_screen.dart`)
* **Sistem Tab Status 3 Kolom:**
  - `Draft (x)` | `Published (x)` | `Archived (x)`.
* **Sub-Filter Format Cepat:**
  - Pill filter horizontal: `Semua` | `AU Modern` | `AU Klasik`.
* **Kartu Karya Adaptif (Adaptive Series Item):**
  - Menampilkan cover, judul, tanggal update, jumlah views, dan genre/tropes tagar.
  - **Khusus AU Modern:** Kartu menampilkan *Readiness Checklist*:
    * Indikator status: `Passcode Ready` | `3 Apps Configured` | `5 Checkpoints Active`.
  - **Tombol Aksi Dinamis:**
    * Jika AU Klasik: Tombol bertuliskan `Kelola Episode (Part)`.
    * Jika AU Modern: Tombol bertuliskan `Buka Studio HP & Naskah`.

### 10.3. Halaman Pembuatan Series Baru (`create_series_screen.dart`)
* **Langkah 1: Format Gate (Pemilihan Tipe Karya di Awal):**
  - Menampilkan 2 kartu visual besar bergaya neo-brutalis:
    * **Kartu A: AU Klasik (Model Lama / Thread)**
      - Ikon: `[Icons.auto_stories_rounded]`
      - Deskripsi: *"Kumpulan part cerita dengan screenshot fake chat, tweet, dan teks narasi vertikal."*
    * **Kartu B: AU Modern (Interaktif / Simulasi HP)**
      - Ikon: `[Icons.phone_iphone_rounded]`
      - Deskripsi: *"Simulasi ponsel pintar virtual dengan lockscreen, passcode, telepon bersuara, dan checkpoint."*
  - Begitu dipilih, format terkunci untuk serial tersebut agar integritas struktur data terjaga.
* **Langkah 2: Metadata & Kategori Khusus AU:**
  - Input: Judul Series, Sinopsis/Prompt, Cover Image (Upload + Crop).
  - Dropdown Genre Utama (Romance, Thriller, Fantasy, dll).
  - Pilihan Multi-Chip Tropes & Setting AU (`#LokalAU`, `#CollegeAU`, `#OfficeAU`, `#FakeDating`, `#EnemiestoLovers`).

### 10.4. Studio Pembuat AU Klasik (`classic_studio_screen.dart`)
* **Evolusi dari `page_editor_screen.dart`:**
  - Author tidak lagi dipaksa membuat screenshot di luar aplikasi.
  - **In-App Block Assembler:**
    1. `[+] Tambah Blok Narasi`: Mengetik prosa cerita dengan styling font novel.
    2. `[+] Tambah Blok Chat`: Memilih karakter dari library, mengetik bubble chat kiri/kanan, mengatur jam & status centang.
    3. `[+] Tambah Blok Tweet`: Mengisi handle fiktif, isi tweet, like & retweet count.
    4. `[+] Tambah Upload Gambar`: Opsi jika author sudah memiliki tangkapan layar sendiri.
  - Blok dapat di-drag-and-drop untuk mengatur urutan alur part, lalu di-preview langsung persis seperti tampilan reader.

### 10.5. Studio Pembuat AU Modern (`modern_studio_screen.dart`)
* **Wizard 4 Tab yang Sangat Rapi & Terstruktur:**
  - **Tab 1: Phone Setup (Konfigurasi Ponsel)**
    * Upload Wallpaper Lockscreen & Homescreen.
    * Atur jam & tanggal fiksi cerita.
    * Matriks Aplikasi: Centang aplikasi yang tampil di HP dan tentukan statusnya:
      - `Hidup` (ada kontennya dan bisa dieksplorasi).
      - `Setengah Hidup` (terbuka tapi fungsi terbatas, misal: IG hanya tombol like).
      - `Pajangan` (ikon dekoratif pendukung atmosfer, tidak bisa di-tap).
  - **Tab 2: Passcode & Clue Setup**
    * Tentukan tipe kunci: 4-Digit PIN atau 6-Digit PIN.
    * Kolom petunjuk cerita (*Clue*) untuk membantu pembaca yang kesulitan.
  - **Tab 3: App Content Builder**
    * *Instagram*: Pasang foto profil karakter, bio, 2-4 foto feed, dan angka likes.
    * *Notes*: Tulis 1-3 catatan rahasia/diary untuk petunjuk cerita.
    * *Photos*: Pilih 2-5 foto bukti atau kenangan di album.
  - **Tab 4: Linear Script Sequencer (Penyusun Alur Tanpa Koding)**
    * Daftar kartu adegan berurutan:
      - `Adegan 1`: Trigger = Buka Safari Checkpoint 1 -> Aksi = Panggilan masuk suara Mas Arsana (transkrip dialog otomatis).
      - `Adegan 2`: Trigger = Telepon selesai -> Aksi = Utas chat baru di Messages (balasan auto-typing).
      - `Adegan 3`: Trigger = Chat selesai -> Aksi = Checkpoint 2 terbuka di Safari.
* **Test Rig Emulator (Uji Coba Langsung di HP Author):**
  - Author bisa mengetes simulasinya langsung di aplikasi dengan tombol penguji:
    * `[Percepat Ketik]`: Mempercepat waktu auto-typing dialog.
    * `[Lompat ke Checkpoint]`: Langsung meloncat ke Checkpoint 3 atau 4 tanpa mengulang dari awal.

### 10.6. Halaman Analitik Author (`analytics_screen.dart`)
* **Analitik Khusus AU Klasik:**
  - Grafik pembaca per part (drop-off pembaca dari Part 1 ke Part terakhir).
* **Analitik Khusus AU Modern (Checkpoint Funnel Visualization):**
  - Grafik batang corong konversi:
    * Berapa % pembaca yang berhasil memecahkan Passcode.
    * Berapa % yang mencapai Checkpoint 1, 2, 3, 4, dan 5.
    * Identifikasi adegan di mana pembaca paling sering berhenti (*churn point*), sehingga author tahu pacing mana yang perlu diperbaiki.

---

## 11. Arsitektur Ketahanan Sistem (Anti-Crash, Anti-Down, & Resilience Engineering)

Simulasi ponsel pintar interaktif yang kaya animasi, audio dering, dan grafis berpotensi membebani memori ponsel dan server jika tidak dirancang dengan rekayasa ketahanan yang ketat:

### 11.1. Penanganan Sisi Klien (Flutter Anti-OOM & Memory Leak Prevention)
1. **Lazy Loading & Disposable Sub-Apps:**
   - Aplikasi di dalam simulasi HP (Instagram, Notes, Messages) TIDAK dimuat bersamaan ke dalam RAM.
   - Sub-app baru diinisialisasi saat ikonnya ditekan di Homescreen, dan memorinya langsung di-dispose begitu pembaca menekan tombol kembali (*home bar*) ke Homescreen.
2. **Kekangan Ukuran Cache Gambar (Image Memory Ceiling):**
   - Seluruh wallpaper, foto profil karakter, dan feed Instagram dipaksa melalui `ResizeImage` dengan batas resolusi maksimal `memCacheWidth: 800` dan `memCacheHeight: 800`.
   - Hal ini mencegah gambar beresolusi 4K meledakkan alokasi heap memori pada gawai Android RAM 2GB-3GB.
3. **Singleton Audio & Lifecycle Awareness:**
   - Efek suara dering telepon dan audio background dikelola oleh satu controller singleton audio.
   - Nada dering otomatis dihentikan paksa dan di-dispose saat:
     - Telepon dijawab / ditutup.
     - Pembaca menekan tombol Home atau meminimalkan aplikasi (terintegrasi dengan `WidgetsBindingObserver`).

### 11.2. Penanganan Sisi Server (Go & PostgreSQL Anti-Down / Scalability)
1. **Gated Incremental Scene Delivery (Mencegah Payload Raksasa):**
   - Backend Go TIDAK PERNAH mengirim seluruh naskah dan aset HP dalam 1 panggilan API awal.
   - Endpoint `GET /api/v1/modern-au/:id/scenes?checkpoint=1` hanya mengembalikan payload naskah untuk checkpoint yang sedang aktif.
   - *Keuntungan:* Payload berukuran kurang dari 15 KB (sangat cepat dimuat di jaringan 3G/4G), server hemat bandwidth hingga 80%, dan spoiler adegan akhir tidak bisa dicuri.
2. **Debounced Milestone Sync (Bukan Polling Berat):**
   - Saat pembaca berinteraksi di dalam HP, alur cerita digerakkan oleh **Local State Machine** di Flutter tanpa perlu koneksi bolak-balik ke server setiap kali mengetik 1 huruf.
   - Komunikasi ke server Go HANYA terjadi pada kejadian penting (*Milestone Events*):
     * Validasi sandi passcode: `POST /verify-passcode`.
     * Penyelesaian checkpoint: `POST /checkpoint-complete`.
     * Keluar dari simulator: Sinkronisasi posisi adegan terakhir.
   - Pendekatan ini menjaga beban database PostgreSQL tetap rendah (kurang dari 1 request per menit per user aktif).
3. **Pemisahan Modular (Fault Domain Isolation):**
   - Modul AU Klasik dan AU Modern dipisahkan secara kode di Backend maupun Frontend.
   - Jika terdapat error pada simulasi HP AU Modern, layanan membaca AU Klasik dan seluruh API katalog publik **tetap berjalan 100% normal tanpa terganggu sama sekali**.

---

## 12. Log Catatan Brainstorming & Keputusan Produk (Lanjutan)

### Sesi Brainstorming #4 (4 November 2026 - Deep-Dive UI/UX Author & Arsitektur Anti-Crash):
1. **Rancangan UI/UX Author All-Page:**
   - Ditetapkan alur kerja author yang terstruktur mulai dari Dashboard, Manajemen Series dengan sub-filter format, Pemilihan Format di awal Create Series, hingga Studio terpisah (Block Assembler untuk Klasik vs Wizard 4-Tahap untuk Modern).
2. **Rancangan Ketahanan Sistem (Anti-Down & Anti-Crash):**
   - **Frontend:** Lazy loading sub-apps, batasan memori cache gambar, audio singleton lifecycle.
   - **Backend:** Gated scene delivery bertahap per checkpoint, sinkronisasi berbasis milestone (bukan spamming request), dan isolasi domain kegagalan agar sistem stabil di bawah beban ribuan pengguna serentak.

---

## 13. Arsitektur Skala Besar (100.000 - 500.000+ Pengguna Serentak) & Clean Code Architecture

Ketika sebuah judul AU menjadi viral di media sosial (misal: lonjakan 200.000 pembaca datang bersamaan dalam kurun 1-2 jam setelah promosi di X), sistem tidak boleh mengalami *bottleneck*, kehabisan koneksi database (*DB exhaustion*), *memory leak*, atau kegagalan berantai (*cascading failure*). 

Berikut adalah rekayasa arsitektur menyeluruh dari hulu (CDN & Client) hingga hilir (Database & Worker):

### 13.1. Pola Beban Trafik & Karakteristik Data (95:5 Read-to-Write Ratio)
* **Karakteristik Trafik Pembaca AU:**
  - **95% Operasi Baca (Read-Intensive):** Membaca part AU Klasik, mengeksplorasi Homescreen/IG/Notes pada AU Modern, mendengarkan audio rekaman telepon, mengecek katalog serial dan profil author.
  - **5% Operasi Tulis (Write-Light):** Menyimpan progres checkpoint, verifikasi PIN passcode, submit reaksi/like, klaim reward XP/misi, dan author menerbitkan episode baru.
* **Strategi Utama:** 
  - Seluruh operasi baca (95%) harus **kebal terhadap query database langsung**. Konten statis dilayani dari Edge CDN dan in-memory Redis Cache.
  - Operasi tulis (5%) diproses secara asinkron (*non-blocking event queue*) sehingga server Go dapat merespons klien dalam tempo kurang dari 25 milidetik (*sub-25ms response time*).

---

### 13.2. Topologi Infrastruktur Skala Tinggi (High-Concurrency System Topology)

```
[100.000 - 500.000+ Pembaca & Author]
               │
               ▼
   [Cloudflare Edge CDN & WAF]
   ├── Perlindungan DDoS & SSL Termination
   ├── Edge Caching: Gambar Cover, Asset Foto Feed, Audio Telepon (< 5ms)
   └── Dynamic Request Routing (Beban API)
               │
               ▼
      [Load Balancer / Ingress]
               │
   ┌───────────┴───────────┐
   ▼                       ▼
[Go App Instance 1]   [Go App Instance N] (Stateless Horizontal Auto-Scaling)
   ├── Memory Cache (LRU In-Memory untuk Metadata Populer)
   ├── Rate Limiting (Token Bucket per IP / Token)
   └── Non-Blocking Goroutines / Worker Pool
   │                       │
   ├───────────────────────┼──────────────────────┐
   ▼                       ▼                      ▼
[Redis Cluster]      [PgBouncer Pool]    [S3 / Cloudflare R2]
(Session, Cache,     (Multiplexing DB    (Storage Gambar & Audio
Leaderboard, Queue)   Connections)        Direct Upload Presigned)
                           │
                           ▼
              [PostgreSQL Cluster]
              ├── Primary Node (Writes Only: Author Publish, Coin Trx)
              └── Read Replicas (Reads: Query non-cached & reporting)
```

---

### 13.3. Clean Architecture di Sisi Backend (Go Modular Architecture)

Untuk mencegah kode menjadi kusut (*spaghetti*) atau rusak saat fitur terus berkembang, backend Go menerapkan prinsip **Clean Architecture (Domain-Driven Boundaries)** yang ketat:

```
backend_golang/
├── cmd/
│   └── api/                # Application entrypoint & dependency injection wire
├── internal/
│   ├── domain/             # MURNI Entity, Value Objects, & Interface Repositories (Tanpa dependensi luar)
│   │   ├── series.go
│   │   ├── modern_au.go    # Kontrak Scene, Checkpoint, Passcode, AppMatrix
│   │   ├── reader.go
│   │   └── gamification.go
│   ├── usecase/            # Logika Bisnis & Orkestrasi Transaksi (Pure Business Rules)
│   │   ├── series_uc.go
│   │   ├── modern_player_uc.go
│   │   └── progress_uc.go
│   ├── repository/         # Implementasi Akses Data (PostgreSQL + Redis Caching)
│   │   ├── postgres/       # Implementasi sqlx / pgx dengan raw query teroptimasi
│   │   └── redis/          # Cache-Aside logic & invalidation hooks
│   └── delivery/           # Delivery Transport (HTTP Gin Handler / WebSocket)
│       ├── http/
│       │   ├── v1/
│       │   └── middleware/ # Auth, RateLimiter, Recoverer, Logger
│       └── ws/             # Realtime Event Hub
└── pkg/                    # Reusable Utility (Logger, Money, Crypto, JakartaTime)
```

#### Aturan Arsitektur Bersih (Zero-Leakage Rules):
1. **Domain Dependency Rule:** Lapisan `domain` tidak boleh mengimpor package dari luar domain (tidak boleh ada import database, gin, atau json framework di domain).
2. **Repository Abstraction:** Usecase hanya berkomunikasi dengan interface repository, memudahkan unit testing dan pergantian storage engine tanpa merusak logika bisnis.
3. **Transaction Boundary (Unit of Work):** Transaksi keuangan (koin, royalti, unlock episode) diisolasi dalam satu unit of work database dengan `SELECT ... FOR UPDATE` untuk mencegah *race condition* dan *double spend*.

---

### 13.4. Skalabilitas Database & Caching (PostgreSQL & Redis Strategy)

#### A. PgBouncer Connection Multiplexing:
* PostgreSQL bawaan menghabiskan 2-5 MB RAM per koneksi. Jika 5.000 worker Go membuka koneksi langsung, database akan kehabisan memori.
* **Solusi:** Memasang **PgBouncer** di depan PostgreSQL dengan mode `transaction pooling`. Go mengarahkan pool koneksinya ke PgBouncer, mereduksi ribuan koneksi konkuren menjadi hanya 50-100 koneksi fisik database yang sangat efisien.

#### B. Cache-Aside Pattern dengan Smart Invalidation:
* **Level 1 (In-Memory Go Cache):** Cache 60 detik untuk daftar genre, tropes, dan konfigurasi global.
* **Level 2 (Redis Distributed Cache):**
  - Serial Metadata: `key: series:{id}:meta` (TTL 1 jam, di-invalidate saat author klik Publish).
  - Modern AU Checkpoint Payload: `key: modern:{id}:cp:{index}` (TTL 24 jam).
  - Reader Progress: Disimpan sementara di Redis `HSET reader:{user_id}:progress {series_id}`, di-flush ke PostgreSQL secara periodik setiap 30 detik atau saat reader keluar.

#### C. Database Partitioning & Partial Indexes:
* Tabel pelacakan analitik (`trc_analytics`, `trc_modern_progress`) di-partisi berdasarkan bulan (*Monthly Range Partitioning*).
* Index dibuat sangat spesifik (*Partial Indexing*):
  ```sql
  -- Index cepat untuk query serial aktif
  CREATE INDEX idx_series_active ON cnt_series (status, au_type, published_at DESC) 
  WHERE deleted_at IS NULL AND status = 'published';
  
  -- GIN Index untuk pencarian cepat di dalam phone_config JSONB
  CREATE INDEX idx_modern_phone_config ON cnt_series USING GIN (phone_config jsonb_path_ops) 
  WHERE au_type = 'modern';
  ```

---

### 13.5. Arsitektur Client-Side Flutter (Clean, Offline-Resilient & Anti-Crash)

Aplikasi mobile Flutter tidak boleh mengalami *stutter* (penurunan FPS), memori meluap, atau layar putih (*white screen of death*) ketika ratusan part cerita dimuat.

```
frontend/lib/
├── core/                   # Fondasi Sistem (Theme, Routing, Network, Storage)
│   ├── network/            # Dio Client dengan Interceptor, Retry, & Offline Cache
│   ├── error/              # Failure models & Exception handling
│   └── utils/              # Debouncer, Formatters
├── features/               # Fitur Modular Berbasis Domain
│   ├── modern_engine/      # [ISOLATED ENGINE] Simulasi HP Interaktif
│   │   ├── domain/         # State Machine, Scene Model, Trigger Event
│   │   ├── data/           # Scene Local Cache (Hive / SQLite) & Remote Repo
│   │   └── presentation/   # PhoneFrame, Lockscreen, Keypad, Sub-Apps
│   ├── classic_reader/     # [ISOLATED ENGINE] Pembaca AU Model Lama
│   │   ├── domain/         # Part Model, Block Model (Chat, Tweet, Prose)
│   │   └── presentation/   # Virtualized Scroll Assembler & Canvas
│   ├── author_studio/      # Studio Pembuatan Karya (Classic & Modern)
│   └── gamification/       # XP, Badges, Daily Missions
└── shared/                 # Reusable Neo-brutalist Widgets (PopPanel, Buttons)
```

#### A. Finite State Machine (FSM) untuk AU Modern:
* Seluruh interaktivitas simulasi HP dikendalikan oleh **Predictable Unidirectional State Machine** (`ModernEngineStateMachine`), bukan `setState()` acak:
  ```dart
  // Definisi State Eksplisit & Terproteksi
  sealed class ModernPhoneState {}
  class LockscreenLocked extends ModernPhoneState { final String? clue; }
  class PasscodeVerifying extends ModernPhoneState { final String inputPin; }
  class HomescreenActive extends ModernPhoneState { final PhoneConfig config; }
  class SubAppOpened extends ModernPhoneState { final AppType app; final Map content; }
  class CallIncoming extends ModernPhoneState { final Character caller; final String audioUrl; }
  class CallActive extends ModernPhoneState { final Character caller; final int duration; }
  class CheckpointTransition extends ModernPhoneState { final int nextCheckpoint; }
  class PhoneTerminated extends ModernPhoneState {} // Ending layar hitam
  ```
* **Manfaat:** Tidak mungkin terjadi kondisi *bug* aneh (seperti telepon berdering di atas layar password, atau dua aplikasi terbuka bersamaan).

#### B. Media Offloading & Direct Upload (Bypass Server Go):
* Author mengunggah cover atau audio telepon **langsung ke Object Storage (S3 / R2)** menggunakan *Presigned URL* yang diterbitkan backend Go.
* Server Go tidak pernah memproses *byte* file gambar/audio berukuran besar secara langsung di memorinya, sehingga kapasitas server tetap 100% fokus menangani API JSON berkecepatan tinggi.

---

### 13.6. Fault Tolerance & Graceful Degradation (Prinsip Ketahanan Tanpa Rusak)

1. **Circuit Breaker pada Fitur Sekunder:**
   - Fitur Misi Harian, Notifikasi Push, dan Leaderboard XP dibungkus dengan *Circuit Breaker*.
   - Jika sistem Leaderboard mengalami pelambatan, sistem otomatis menonaktifkan widget leaderboard sementara, **tanpa mengganggu sedikitpun pembaca yang sedang asyik membaca cerita AU**.
2. **Offline-First Reading Queue:**
   - Konten part dan checkpoint yang telah dibuka otomatis tersimpan di penyimpanan lokal HP pembaca.
   - Jika koneksi internet pengguna tiba-tiba terputus di dalam KRL atau lift, simulasi HP tetap berjalan mulus, dan sinkronisasi ke server akan dilanjutkan secara otomatis saat koneksi kembali (*auto-resume queue*).
3. **Automated QA & Code Gate (CI/CD):**
   - Lint ketat tanpa peringatan (`dart analyze` = 0 issue, `golangci-lint` = 0 issue).
   - Penegakan aturan **Zero Emoji di System UI** secara otomatis melalui unit test `test/ui_qa_test.dart`.
   - Contract testing pada API endpoint dengan schema validation untuk mencegah perubahan kode merusak aplikasi versi lama.

---

## 14. Log Catatan Brainstorming & Keputusan Produk (Lanjutan)

### Sesi Brainstorming #5 (4 November 2026 - Arsitektur Skala Besar 100k-500k User & Clean Code):
1. **Rasio Beban 95:5:** Arsitektur dioptimalkan untuk karakter 95% baca (Edge CDN + Redis Cache) dan 5% tulis asinkron non-blocking.
2. **Go Clean Architecture:** Pemisahan ketat antara Domain, Usecase, Repository, dan Delivery untuk mencegah ketergantungan kusut dan memudahkan skalabilitas jangka panjang.
3. **Database Connection Pooling:** Penggunaan PgBouncer untuk multiplexing koneksi database fisik dari ribuan goroutines.
4. **Finite State Machine di Flutter:** Simulasi HP AU Modern dirancang dengan FSM bersegel (*sealed state classes*) untuk menjamin kestabilan logika dan menghilangkan bug status bersamaan.
5. **Direct Media Offload:** File media dialirkan melalui Edge CDN dan Presigned S3/R2 URL, menjaga server Go tetap ringan tanpa menangani beban file I/O berat.

---

## 15. Rancangan Alur Terintegrasi: Fitur Upload Eksisting vs In-App AU Builder (Klasik & Modern)

### 15.1. Analisis Sistem Eksisting vs Kebutuhan Baru
* **Kondisi Eksisting Saat Ini:**
  - Aplikasi memiliki fitur upload manual di `page_editor_screen.dart`.
  - Author membuat seluruh visual AU di aplikasi luar (iFake, Canva, MeMi, Tweetgen), lalu mengunggah gambar satu per satu (*page by page*) ke server bersama file audio BGM.
  - Terdapat layar placeholder `au_builder_placeholder_screen.dart` yang menjanjikan fitur pembuatan cerita chat langsung di aplikasi.
* **Kebutuhan Baru:**
  1. Author tidak boleh kehilangan kemudahan upload gambar manual (karena banyak author yang sudah memiliki stok puluhan halaman dari Canva/iFake).
  2. Hadirnya **In-App AU Builder** untuk membuat chat WhatsApp, tweet, dan narasi langsung tanpa keluar aplikasi.
  3. Hadirnya **AU Modern** yang alurnya sama sekali bukan sekadar upload halaman gambar, melainkan konfigurasi simulasi smartphone (Lockscreen, PIN, Feed IG, Chat terpandu, dan Panggilan Suara).

---

### 15.2. Alur Pengkaryaan Terpadu (Unified Creator Flow)

```
[Author Masuk ke Halaman Create Series]
                   │
                   ▼
       [Langkah 1: Format Gate]
      ┌────────────┴────────────┐
      ▼                         ▼
[PILIHAN 1: AU KLASIK]    [PILIHAN 2: AU MODERN]
(Model Part / Episode)    (Simulasi HP Interaktif)
      │                         │
      ▼                         ▼
[Episode Management]      [Modern Studio Wizard]
(Daftar Part 1, 2, dst)   ├── Tab 1: Phone Setup (Wallpaper & Jam)
      │                   ├── Tab 2: Passcode & Clue Setup
      ▼                   ├── Tab 3: App Content (IG, Notes, Photos)
[Pilih Cara Susun Part]   └── Tab 4: Script Sequencer (Call, Chat, Gate)
  ├── Opsi A: Upload Gambar     │
  │   (Flow Eksisting Cepat)    ▼
  └── Opsi B: In-App Builder [Test Rig Emulator In-App]
      (Rakit Chat, Tweet,       │ (Preview & Lompat Checkpoint)
       dan Narasi Langsung)     ▼
      │                      [Publish Serial HP]
      ▼
[Publish Episode Part]
```

---

### 15.3. Detail Alur 1: AU Klasik (Hibrida Upload Manual + In-App Builder)

Ketika author membuka sebuah episode di AU Klasik, author disajikan **Dua Mode Input yang Saling Melengkapi**:

1. **Mode A: Upload Gambar Cepat (Mempertahankan `page_editor_screen.dart` Eksisting)**
   - **Target Pengguna:** Author yang sudah terbiasa mendesain visual di iFake, Photoshop, atau Canva.
   - **Alur Kerja:**
     1. Author menekan tombol `[Icons.upload_file_rounded] Upload Gambar Sekaligus`.
     2. Memilih 1 s.d. 30 gambar dari galeri HP.
     3. Sistem mengunggah dan mengompresi gambar ke storage.
     4. Author dapat menyusun ulang urutan halaman (drag & drop) dan memasang audio BGM suasana.
     5. Klik `Publish Part`.

2. **Mode B: In-App AU Block Assembler (Evolusi dari `au_builder_placeholder_screen.dart`)**
   - **Target Pengguna:** Author yang ingin serba praktis langsung mengetik di dalam Altverse tanpa perlu aplikasi pihak ketiga.
   - **Alur Kerja:**
     1. Author menekan tombol `[Icons.dashboard_customize_rounded] Buka AU Builder`.
     2. Muncul kanvas part cerita dengan 4 pilihan blok fleksibel:
        - `[+] Tambah Chat`: Pilih karakter pengirim, ketik balon chat kiri/kanan, set status centang biru dan jam.
        - `[+] Tambah Tweet`: Set avatar, handle fiktif, teks tweet, jumlah retweet dan like.
        - `[+] Tambah Narasi`: Paragraf deskripsi suasana bergaya novel.
        - `[+] Sisipkan Gambar`: Opsi menyisipkan foto/meme di tengah-tengah alur chat.
     3. Sistem menyimpan susunan blok dalam format JSON fleksibel dan merendernya secara native di aplikasi pembaca.

---

### 15.4. Detail Alur 2: AU Modern (Studio Simulasi HP Interaktif)

Berbeda mendasar dengan AU Klasik, AU Modern **tidak menggunakan konsep halaman gambar per episode**. Seluruh karya dikemas dalam 1 kesatuan simulasi ponsel dengan **5 Tahapan Wizard**:

* **Tahap 1: Setup Tampilan & Suasana Ponsel (`Phone Setup`)**
  - Mengunggah 2 gambar: Wallpaper Lockscreen & Wallpaper Homescreen.
  - Menentukan jam dan tanggal fiksi (misal: "23:15, Jumat 24 Oktober").
  - Menentukan aplikasi mana yang tampil di layar dan statusnya (`Hidup`, `Setengah Hidup`, atau `Pajangan`).

* **Tahap 2: Setup Kunci & Sandi (`Passcode & Clue`)**
  - Menentukan PIN pembuka (4-digit atau 6-digit).
  - Menuliskan teks petunjuk (*clue*) yang akan muncul jika pembaca salah memasukkan sandi 3 kali.

* **Tahap 3: Pembuat Konten Aplikasi (`App Content Builder`)**
  - Author tidak sekadar mengunggah gambar kosong, melainkan mengisi konteks aplikasi:
    * **Instagram:** Mengunggah foto profil karakter, bio profil, 2–4 postingan feed beserta jumlah like dan komentar.
    * **Notes:** Menulis 1–3 dokumen catatan rahasia/diary untuk petunjuk cerita.
    * **Photos:** Memilih 2–5 foto bukti atau kenangan di galeri HP.

* **Tahap 4: Sutradara Naskah & Alur Percakapan (`Linear Script Sequencer`)**
  - Menyusun urutan kejadian tanpa kode:
    * **Trigger:** Safari Checkpoint 1 dibuka oleh pembaca.
    * **Aksi 1 (Panggilan Suara):** Panggilan masuk dari karakter (mengunggah rekaman suara audio author atau dering otomatis + teks dialog berjalan).
    * **Aksi 2 (Chat Terpandu):** Setelah telepon berakhir, pembaca diarahkan ke aplikasi Messages dengan auto-typing percakapan berbalas.
    * **Aksi 3 (Buka Checkpoint):** Selesai chat, Checkpoint 2 di Safari otomatis terbuka.

* **Tahap 5: Pengujian Langsung Sebelum Terbit (`Author Test Rig`)**
  - Author dapat mencoba langsung memainkan HP karyanya dari dalam studio author.
  - Dilengkapi kontrol pengujian: `[Percepat Ketik]` dan `[Lompat ke Checkpoint]`.
  - Jika alur dirasa sudah sempurna, author menekan `[Publish Simulasi AU]`.

---

### 15.5. Matriks Perbedaan Penanganan Aset Gambar & Audio

| Aspek | AU Klasik (Model Lama) | AU Modern (Simulasi HP) |
| :--- | :--- | :--- |
| **Peran Gambar** | Gambar adalah **Halaman Konten Cerita Utama** (screenshot urut dari atas ke bawah). | Gambar adalah **Komponen Dekorasi Ponsel** (Wallpaper, Foto Profil, Foto Feed IG, Foto Galeri). |
| **Peran Audio** | Audio adalah **BGM Latar Belakang** yang diputar berulang (*loop*) saat membaca part. | Audio adalah **Panggilan Telepon Karakter / Efek Suara** yang terikat pada adegan tertentu. |
| **Struktur Penyimpanan Data** | Tabel `cnt_episodes` & `cnt_episode_pages` (berbasis `page_order`). | Tabel `cnt_series.phone_config` & `cnt_modern_scenes` (berbasis `checkpoint_index` & `trigger_event`). |
| **Fleksibilitas Pembuatan** | 100% Bebas: Bisa upload gambar dari luar (Canva/iFake) ATAU rakit chat langsung di app. | Terstruktur: Dipandu oleh 4-Tab Wizard untuk menjamin logika simulasi HP tidak rusak. |

---

## 16. Deep-Dive Fitur AU Builder Klasik & Skalabilitas Multi-Episode AU Modern

Menjawab dua kebutuhan krusial kreator: kelengkapan instrumen AU Klasik tanpa membuat kreator bingung, serta arsitektur multi-episode dan naskah panjang tanpa batas pada AU Modern.

---

### 16.1. Deep-Dive AU Builder Klasik: Kelengkapan Elemen Kreator (Zero Third-Party Dependency)

Tujuan utama dari AU Builder Klasik adalah membuat author **tidak perlu lagi membuka iFake, Tweetgen, Phonto, atau Canva**. Semua elemen yang biasa digunakan di X/Twitter AU hadir secara native:

#### A. Bank Karakter Global (Character Bank System)
* **Masalah Author Selama Ini:** Di aplikasi pihak ketiga, author harus berulang kali mengunggah foto profil dan mengetik nama karakter setiap kali membuat chat baru.
* **Solusi Altverse:**
  - Author cukup mendaftarkan karakter sekali saja di level serial:
    * Nama Karakter & Nama Panggilan
    * Username Twitter fiktif (misal: `@arganata_`)
    * Avatar Foto Profil (Faceclaim)
    * Warna Bubble Chat khas (opsional)
  - Saat merakit cerita di kanvas, author cukup memilih karakter lewat tap avatar. Seluruh identitas visual otomatis terpasang!

#### B. Katalog Lengkap Blok Cerita (Modular Block Tray)

Untuk mencegah tampilan editor menjadi rumit (*cluttered*), instrumen dibagi ke dalam **4 Kategori Tab Bersih**:

```
[KANVAS CERITA VERTIKAL (WYSIWYG)]
  ├── [Blok 1: Banner Waktu/Tempat] "Rumah Sakit Sardjito • 23:45 WIB"
  ├── [Blok 2: Bubble Chat WA] Arga: "Gue udah di depan kosan ya."
  ├── [Blok 3: Tweet X] @shena_ra: "capek bgt hari ini pengen seblak"
  └── [Blok 4: Narasi Prosa] Hujan deras membasahi aspal jakal...
--------------------------------------------------------------------
[+] TAMBAH BLOK BARU:
[  CHAT ]   [  SOSIAL MEDIA ]   [  NARASI ]   [ ️ MEDIA & CAST ]
```

1. **Tab 1:  Chat Engine (Dukungan Format Lengkap)**
   * **Tipe Tampilan:** WhatsApp, iMessage (iOS bubble), Twitter DM, dan LINE.
   * **Jenis Bubble yang Didukung:**
     - *Text Bubble:* Kiri (Lawan bicara) / Kanan (Karakter utama/POV).
     - *Media in Chat:* Foto pap/lampiran gambar langsung di dalam bubble.
     - *Voice Note Bubble:* Tampilan gelombang suara (*waveform*) + durasi audio (misal: `0:14`).
     - *Deleted Message:* `"Pesan ini telah dihapus"`.
     - *Call Log:* `"Panggilan Suara Tak Terjawab"` / `"Panggilan Berakhir (18 menit)"`.
     - *Group Chat Mode:* Menampilkan nama dan foto avatar berbeda di setiap balon kiri untuk obrolan grup sirkel/tongkrongan.
     - *Status & Meta:* Jam percakapan (`21:04`), centang abu-abu, centang dua, centang biru.

2. **Tab 2:  Media Sosial & Notifikasi**
   * **Tweet X Block:**
     - Avatar, Display Name, Handle `@username`, Centang Biru (opsional).
     - Isi teks tweet + tagar/mention.
     - Lampiran 1 s.d. 4 foto atau kartu video.
     - Statistik: Angka Retweet, Quote Tweets, Likes, Bookmarks, Views.
     - Format Quote Retweet (QRT): Menyelipkan preview tweet lama di dalam tweet baru.
   * **Instagram Post Block:**
     - Header akun + lokasi (misal: `"Kopi Kenangan Senopati"`).
     - Foto feed kotak/potret + tombol like merah + caption & komentar top.
   * **Lockscreen Notification Banner:**
     - Tampilan notifikasi melayang di layar kunci HP (misal: `"WhatsApp: 3 Pesan Baru dari Mama"`).

3. **Tab 3:  Narasi & Penanda Bab**
   * **Narasi Prosa:** Format paragraf novel yang elegan untuk menjembatani adegan chat.
   * **Pemisah Waktu & Lokasi (Time & Location Banner):**
     - Banner minimalis penanda loncatan cerita: `"Keesokan Harinya • Gedung Rektorat Kampus"`, `"3 Tahun Kemudian"`.
   * **POV Switch Tag:** Penanda perpindahan sudut pandang: `[POV Arga]`, `[POV Shena]`.
   * **Kutipan Surat / SMS / Flashback:** Kotak teks berbingkai khusus dengan gaya kertas/font berbeda untuk pesan masa lalu.

4. **Tab 4: ️ Media & Identitas**
   * **Cast Introduction Card (Kartu Tokoh):** Template otomatis foto faceclaim + nama lokal + umur + jurusan/pekerjaan + sifat singkat.
   * **Disclaimer & Warning Card:** Template peringatan konten fiksi & CW/TW (Content/Trigger Warning).
   * **Sisipan Gambar Bebas:** Menyelipkan foto ilustrasi pemandangan, foto surat, atau meme di tengah-tengah alur.

#### C. Pengalaman Pengguna (UX) yang Anti-Bingung
* **WYSIWYG Drag & Reorder:** Setiap blok di kanvas dapat digeser posisinya (naik/turun) secara mulus.
* **Inline Quick Edit:** Cukup ketuk teks pada balon atau tweet untuk langsung mengedit tanpa modal pop-up rumit.
* **Auto-Save Draft:** Setiap pengetikan tersimpan otomatis ke penyimpanan lokal gawai, mencegah naskah hilang jika baterai habis.

---

### 16.2. Skalabilitas AU Modern: Multi-Episode & Naskah Panjang Tanpa Batas

Untuk meluruskan pemahaman: **Wizard 4-Tab di Studio Author adalah alat pengatur (*setup panel*), BUKAN batasan jumlah adegan atau episode bagi pembaca.**

```
[SERIAL AU MODERN]
  ├── EPISODE 1: "HP Arga - Malam Terakhir" (100% Simulasi HP Arga)
  │     ├── Checkpoint 1: Kunci PIN & Catatan Diary
  │     ├── Checkpoint 2: Panggilan Suara Misterius & Chat WA
  │     ├── Checkpoint 3: Foto Bukti di Galeri
  │     └── Checkpoint N: Ending Sesi HP 1
  │
  ├── EPISODE 2: "HP Shena - Pesan Tak Terkirim" (Ganti HP Shena)
  │     ├── Wallpaper Shena, Passcode Shena, Sudut Pandang Shena
  │     └── Alur Lanjutan Bersambung
  │
  └── EPISODE 3 s.d. 10+ (Episode Terus Berlanjut Tanpa Batas)
```

#### A. Dukungan Multi-Episode Bersambung (10+ Episode)
* Serial AU Modern **tetap mendukung multi-episode** (`Episode 1`, `Episode 2`, `Episode 10+`) di dalam `EpisodeManagementScreen`.
* **Kekuatan Konsep Multi-Episode di AU Modern:**
  - Author bisa membuat **"Ganti HP / Ganti Sudut Pandang"**:
    * Episode 1: Pembaca membongkar HP Tokoh Pria (Arga).
    * Episode 2: Pembaca berpindah membongkar HP Tokoh Wanita (Shena) dengan wallpaper, sandi, dan rahasia yang berbeda.
    * Episode 3: HP Karakter Ketiga (Detektif/Sahabat).
  - Atau, Episode 2 merupakan kelanjutan hari berikutnya pada HP yang sama dengan isi chat dan checkpoint baru.
  - Setiap episode memiliki status mandiri: bisa di-monetisasi dengan koin, memiliki kunci episode, dan tercatat di riwayat baca.

#### B. Penanganan Alur yang Sangat Panjang di 1 Episode (Infinity Sequencer & Chunking)
Bagaimana jika dalam 1 Episode author ingin alurnya sangat panjang (misal 50–100 adegan percakapan dan 10 teka-teki)?

1. **Infinity Sequencer (Penyusun Adegan Tanpa Batas):**
   - Di Tab Script Sequencer, author dapat menambahkan kartu adegan sebanyak mungkin: `Adegan 1`, `Adegan 2`, ..., `Adegan 80`.
   - Adegan dikelompokkan ke dalam **Babak / Checkpoint** (`Checkpoint 1`, `Checkpoint 2`, ..., `Checkpoint N`). Checkpoint adalah save point cerita, bukan batas akhir!
2. **Pemberian Payload Bertahap Sisi Server (Server Chunked Delivery):**
   - Jika 1 episode berisi 100 adegan, server **TIDAK mengirim 100 adegan sekaligus**.
   - Server Go membagi naskah per Checkpoint:
     * Reader membuka Checkpoint 1 $
ightarrow$ Server mengirim Adegan 1 s.d. 15.
     * Reader menyelesaikan Checkpoint 1 $
ightarrow$ Server mengirim Adegan 16 s.d. 30.
   - **Manfaat Mutlak:**
     * HP pembaca tidak pernah lambat (*zero lag*), karena hanya merender adegan yang relevan.
     * Penggunaan memori RAM tetap sangat rendah ($< 80	ext{ MB}$).
     * Plot twist adegan ke-80 tidak bisa dibocorkan (*anti-spoiler*) karena file naskahnya belum berada di memori HP pembaca sampai Checkpoint terkait terbuka.
3. **Penyimpanan Alur Progresif (Local State Persistence):**
   - Jika pembaca menutup aplikasi di tengah-tengah percakapan panjang pada Adegan 47, saat aplikasi dibuka kembali, simulator langsung melanjutkan tepat di baris chat ke-47. Pembaca tidak dipaksa mengulang dari awal babak!

---

## 17. Pengelompokkan Rapi Serial/Episode & Sistem Tingkatan Kreator (Free vs Premium Author)

Berdasarkan struktur data platform, relasi utama konten adalah **1 Serial menampung N Episode berseri**. Agar kreator dengan banyak karya tidak mengalami kebingungan (*cognitive overload*) saat ingin melanjutkan episode berikutnya, serta untuk membangun model monetisasi kreator yang berkelanjutan (*Author Subscription / Author Pro*), berikut adalah rancangan sistematisnya:

---

### 17.1. Pengelompokkan & Alur Navigasi Serial yang Rapi (Frictionless Series Hub)

#### A. Hirarki Serial & Episode yang Bersih
Struktur folder dan data diatur dalam 3 tingkat yang tegas:
```
[Level 1: Dashboard / Series Hub]
  └── Kartu Serial (Menampilkan Cover, Judul, Format AU, Episode Terakhir, Status)
        │
        ├── [Level 2: Episode Hub (Daftar Episode Serial Terpilih)]
        │     ├── Part 1 (Published)
        │     ├── Part 2 (Published)
        │     ├── Part 3 (Draft / On-going)
        │     └── [+] Tombol Cepat: "Lanjut Tulis Part 4"
        │
        └── [Level 3: Studio / Editor (Isi Konten Episode Terpilih)]
              ├── Jika AU Klasik: Upload Cepat atau Block Assembler
              └── Jika AU Modern: Studio Simulasi HP & Sequencer
```

#### B. Fitur Unggulan UX: "Lanjut Tulis Episode Berikutnya" (One-Tap Continue)
* **Masalah:** Author sering lupa episode terakhir nomor berapa atau harus mengklik berkali-kali ke dalam menu untuk mulai menulis episode baru.
* **Solusi Altverse:**
  - Di setiap kartu serial pada halaman **Manajemen Serial** (`series_management_screen.dart`), terdapat tombol aksi utama yang cerdas:
    * Jika episode terakhir sudah terbit: Muncul tombol **`[Icons.add_rounded] Buat Episode [N+1]`**.
    * Jika ada episode draft yang belum selesai: Muncul tombol **`[Icons.edit_note_rounded] Lanjutkan Draft Episode [N]`**.
  - Author cukup 1 kali ketukan langsung diarahkan ke layar kerja editor yang tepat tanpa tersesat.

#### C. Pengelompokkan Tab & Filter Multi-Dimensi
Di halaman Manajemen Serial, karya dikelompokkan dengan navigasi intuitif:
1. **Pengelompokkan Berdasarkan Format (Pill Filter):**
   - `Semua Format` | `AU Modern (HP)` | `AU Klasik (Thread)`.
2. **Pengelompokkan Berdasarkan Status Serial:**
   - `Sedang Berjalan (Ongoing)`: Serial yang aktif di-update.
   - `Tamat (Completed)`: Serial yang sudah selesai (tombol tambah episode diproteksi agar tidak salah ketuk).
   - `Draft / Persiapan`: Serial baru yang belum memiliki episode terbit sama sekali.

---

### 17.2. Sistem Tingkatan Kreator: Free Author vs Premium Author (Author Pro)

Untuk menjaga keberlanjutan infrastruktur server (terutama penyimpanan media dan audio) sekaligus memberikan insentif monetisasi, fitur pembuatan AU Modern dan AU Klasik dibagi ke dalam **Dua Tingkatan Akun Author**:

```
┌─────────────────────────────────┬─────────────────────────────────┐
│     AKUN AUTHOR GRATIS (FREE)   │   AUTHOR PRO (PREMIUM AUTHOR)  │
├─────────────────────────────────┼─────────────────────────────────┤
│ Cocok untuk kreator pemula yang │ Dirancang untuk kreator serius  │
│ baru mulai eksplorasi menulis   │ yang ingin produksi interaktif  │
│ cerita pendek di Altverse.      │ maksimal tanpa batas kreasi.    │
└─────────────────────────────────┴─────────────────────────────────┘
```

#### A. Matriks Batasan Fitur AU Modern (Simulasi HP)

| Fitur Simulasi AU Modern | Free Author | Author Pro (Premium) |
| :--- | :--- | :--- |
| **Maksimal Adegan per Episode** | Maksimal **15 Adegan** per episode | **Tanpa Batas (Unlimited Scenes)** |
| **Maksimal Checkpoint per Episode** | Maksimal **3 Checkpoints** | **Tanpa Batas (Hingga 10+ Checkpoints)** |
| **Audio Telepon Karakter** | Nada dering standar sistem (tanpa rekaman suara custom) | **Bisa Upload Audio Rekaman Suara Custom (MP3/M4A)** |
| **Maksimal Episode per Serial** | Maksimal **3 Episode** per serial | **Tanpa Batas Episode (10+ Episode Bersambung)** |
| **Penyimpanan Galeri Foto HP** | Maksimal 3 foto di album Photos | **Hingga 15 foto bukti/album** |
| **Feed Postingan Instagram** | Maksimal 2 postingan feed | **Hingga 10 postingan carousel/feed** |
| **Kunci Passcode Khusus** | PIN 4-Digit Angka | **Pilihan PIN 4-Digit, 6-Digit, atau Pola Khusus** |
| **Layar Ending Khusus** | Template standar layar hitam | **Custom Ending Text & Pilihan Epilog Tersembunyi** |

#### B. Matriks Batasan Fitur AU Klasik (Model Lama)

| Fitur AU Klasik | Free Author | Author Pro (Premium) |
| :--- | :--- | :--- |
| **Halaman per Episode (Upload)** | Maksimal 15 gambar per part | **Hingga 50 gambar per part** |
| **Bank Karakter per Serial** | Maksimal 4 karakter | **Tanpa Batas Karakter (Unlimited Cast)** |
| **Audio Latar Belakang (BGM)** | Pilihan musik instrumen bawaan | **Bisa Upload Musik Latar Custom (.mp3)** |
| **Blok Voice Note di Chat** | Durasi fiktif (tanpa file audio) | **Voice Note Bersuara Nyata (Upload Audio Real)** |

#### C. Fasilitas Tambahan Eksklusif Author Pro
1. **Analitik Mendalam (Reader Retention & Checkpoint Funnel):**
   - Free Author: Hanya melihat total pembaca dan total suka.
   - Author Pro: Melihat grafik corong konversi checkpoint secara detail (di adegan mana pembaca paling banyak berhenti membaca/buntu).
2. **Badge Profil & Serial Eksklusif:**
   - Serial dan profil kreator mendapatkan lencana resmi: `[Icons.verified_rounded] AUTHOR PRO`.
3. **Penyimpanan Cloud Ekstra (Storage Quota):**
   - Free Author: Kuota upload media 100 MB.
   - Author Pro: Kuota upload media 2 GB (dengan optimasi kompresi otomatis WebP).
4. **Royalti Koin yang Lebih Menguntungkan:**
   - Bagi hasil koin berbayar untuk episode berbayar lebih tinggi untuk anggota Author Pro.

---

### 17.3. Integrasi UI/UX Paywall Author (Non-Intrusive Upsell)

Agar author gratis tidak merasa dibatasi secara kasar:
* **Pratinjau Terbuka dengan Label Gembok:** Di dalam studio author, opsi premium tetap terlihat (misal: tombol `Upload Suara Telepon Sendiri` atau `Tambah Adegan ke-16`), namun diberi ikon gembok kecil `[Icons.lock_rounded]` dan badge `[PRO]`.
* **Modal Edukasi Manfaat (Bukan Error Kasar):** Saat author gratis mengetuk fitur terkunci, muncul pop-up neo-brutalist elegan yang menjelaskan:
  * *"Ingin membuat pembaca mendengar suara asli karaktermu? Tingkatkan akun ke Author Pro untuk membuka fitur upload audio, adegan tanpa batas, dan analitik lengkap."*
* **Tombol Aksinya:** `[Coba Author Pro]` atau `[Simpan dengan Batas Gratis]`.

---

## 18. Panduan Alur Mental Model Sederhana: Manajemen Multi-Series & Alur Buat-Publish AU

Agar tidak membingungkan bagi author yang memiliki banyak serial dan puluhan episode, berikut adalah simulasi alur nyata (*Mental Model Walkthrough*) yang sangat sederhana dan tidak berbelit-belit:

---

### 18.1. Mental Model: "Rak Lemari & Map Dokumen"

Untuk membedakan Series dan Episode secara intuitif:
* **Series = Map Berkas Utama / Judul Buku** (Contoh: *"With Love, Mas Arsana"* atau *"Dikta & Hukum"*). Dibuat hanya **1 kali di awal**.
* **Episode = Bab Cerita di dalam Map tersebut** (Contoh: Part 1, Part 2, Part 3 ... Part 20). Dibuat berkala setiap kali author ingin melanjutkan cerita.

```
[RAK UTAMA AUTHOR: Halaman Manajemen Serial]
  ├── Map Serial A: "With Love, Mas Arsana" (AU Modern)
  │     ├── Episode 1: HP Arsana - Malam Pertama (Published)
  │     ├── Episode 2: HP Arsana - Rahasia di Notes (Published)
  │     └── [+] Tombol Cepat: "Tulis Episode 3"
  │
  ├── Map Serial B: "Dikta & Hukum" (AU Klasik)
  │     ├── Part 1 s.d. Part 20 (Published - Tamat)
  │     └── Status: Tamat
  │
  └── [+] Tombol Hero: "Buat Map Serial Baru"
```

---

### 18.2. Alur 1: Membuat Serial Baru (Cukup Sekali di Awal)

Kapan author membuat serial baru? Hanya saat memiliki ide judul cerita baru!

1. Author menekan tombol **`[Icons.add_rounded] Buat Serial Baru`**.
2. **Pilih Format (Sekali Pilih untuk Selamanya di Serial Ini):**
   * Pilih **AU Klasik** (jika ingin format thread screenshot/prosa bersambung).
   * Pilih **AU Modern** (jika ingin format ponsel pintar interaktif).
3. **Isi Identitas Serial:**
   * Judul Serial, Sinopsis Singkat, Upload Cover, dan Pilih Tag Tropes (`#LokalAU`, `#CollegeAU`).
4. Klik **`[Simpan Serial]`** $
ightarrow$ Sistem otomatis membawa author ke **Halaman Episode Serial Tersebut**.

---

### 18.3. Alur 2: Mengelola Banyak Serial Tanpa Bingung (Manajemen Serial)

Saat author sudah punya 5 atau 10 judul serial berbeda, layar **Manajemen Serial** (`series_management_screen.dart`) menyajikan informasi yang sangat jelas:

* **Tampilan Kartu Cerdas (Smart Action Card):**
  * Di setiap kartu serial, sistem langsung memberi tahu status episode terakhir:
    - Contoh Kartu Serial A: *"Episode terakhir terbit: Episode 4"*.
    - Tepat di bawahnya ada tombol biru tebal: **`[+] Tulis Episode 5`**!
  * **Author tidak perlu berpikir atau berhitung**: Cukup 1 kali tap pada tombol `[+] Tulis Episode 5`, sistem langsung membuka editor episode ke-5 untuk serial tersebut.
* **Filter Cepat Berdasarkan Status:**
  - Tab `Sedang Berjalan (Ongoing)`: Menampilkan serial-serial yang belum tamat.
  - Tab `Tamat (Completed)`: Menampilkan serial yang sudah tamat.
  - Tab `Draft`: Menampilkan serial yang baru dibuat dan belum ada episode terbit.

---

### 18.4. Alur 3: Menulis & Mempublikasikan Episode (Sesuai Formatnya)

Begitu author menekan tombol tulis episode, sistem secara otomatis mengenali format serialnya tanpa author perlu repot memilih lagi:

#### Jika Serial Tersebut adalah AU Klasik:
1. Layar editor terbuka: Judul Part otomatis terisi (misal: `"Part 5"`).
2. Author memilih cara pengisian:
   * **Cara 1 (Upload Cepat):** Pilih 10-20 foto yang sudah diedit di iFake/Canva dari galeri.
   * **Cara 2 (Canvas Builder):** Ketik balon chat WA, tweet, atau paragraf narasi langsung di aplikasi.
3. Pasang lagu pengiring BGM (opsional).
4. Di pojok kanan atas ada 2 tombol jelas:
   * `[Simpan Draft]`: Disimpan privat untuk dilanjutkan nanti.
   * `[Publish Part]`: Langsung tayang ke publik dan pembaca setia mendapatkan notifikasi update!

#### Jika Serial Tersebut adalah AU Modern:
1. Layar studio HP terbuka: Episode otomatis terisi (misal: `"Episode 2"`).
2. Author mengikuti 4 tab kerja yang jelas:
   * *Tab 1*: Upload wallpaper HP & atur jam cerita.
   * *Tab 2*: Pasang sandi PIN pembuka & petunjuknya.
   * *Tab 3*: Pasang postingan feed Instagram karakter, catatan diary di Notes, dan foto galeri.
   * *Tab 4*: Susun alur naskah (misal: Safari Checkpoint dibuka $
ightarrow$ Panggilan suara masuk $
ightarrow$ Balasan chat WhatsApp).
3. Author menekan tombol **`[Icons.play_arrow_rounded] Uji Coba HP`** untuk memastikan alur tidak macet.
4. Klik **`[Publish Episode]`** $
ightarrow$ Episode tayang, pembaca langsung bisa memainkan ponsel karakter tersebut!

---

### 18.5. Ringkasan Prinsip UX "Anti-Pusing" bagi Author:
1. **Layar Depan HANYA Menampilkan Serial**: Ratusan episode tidak akan pernah bercampur aduk di layar utama.
2. **Konteks Terkunci**: Saat membuka serial "With Love, Mas Arsana", author 100% fokus pada serial itu saja. Tidak akan salah mengunggah episode ke serial lain.
3. **Format Otomatis Diingat**: Author tidak perlu memilih ulang "mau mode klasik atau modern" setiap kali menulis episode. Sistem sudah menguncinya sejak serial dibuat.
4. **Tombol "Tulis Episode N+1" Otomatis**: Author tidak perlu mengingat episode terakhir nomor berapa.

---

## 19. Model Bisnis & Arsitektur Monetisasi Terpadu (Reader Economy, Author Pro, & Dynamic Platform Fee)

Platform Altverse menerapkan model bisnis **Dual-Engine Monetization** yang saling memperkuat antara ekonomi pembaca (*Reader Side*) dan ekosistem kreator (*Author Side*):

```
                       [MODEL MONETISASI DUA SISI]
                                   │
         ┌─────────────────────────┴─────────────────────────┐
         ▼                                                   ▼
[1. SISI PEMBACA (READER)]                         [2. SISI KREATOR (AUTHOR)]
- Top-Up Koin via QRIS / E-Wallet                  - Langganan Bulanan Author Pro (SaaS)
- Belanja Koin:                                    - Potongan Dinamis Pencairan (Withdrawal Fee):
  a. Unlock Episode Berbayar                         * Free Author: Potongan 20%
  b. Kirim Tip Apresiasi ke Author                   * Author Pro: Potongan 0% (Utuh 100%)
```

---

### 19.1. Alur Transaksi Sisi Pembaca (Reader Coin Flow)
1. **Top-Up Koin:**
   - Pembaca membeli paket koin menggunakan rupiah melalui integrasi payment gateway (QRIS, GoPay, OVO, ShopeePay, Virtual Account BCA).
   - Kurs standar pembelian: misal Rp 10.000 mendapatkan 100 koin (1 koin = Rp 100).
2. **Penggunaan Koin oleh Pembaca:**
   * **Buka Episode Berbayar (Paid Episode Unlock):** Pembaca menggunakan koin untuk membuka part AU Klasik atau checkpoint AU Modern yang dikunci oleh author (misal 5-10 koin).
   * **Pemberian Tip (Author Tipping):** Pembaca dapat memberikan tip apresiasi secara sukarela di akhir bab atau di profil author (misal: 10, 50, atau 100 koin) disertai pesan dukungan singkat.

---

### 19.2. Alur Pencairan & Potongan Platform Dinamis (Author Withdrawal Engine)

Koin yang diterima author dari tip dan unlock episode terkumpul di dompet saldo kreator (*Creator Balance*). Saat author mengajukan penarikan ke rekening bank / e-wallet (`withdrawal_screen.dart`), sistem menerapkan **Potongan Komisi Platform Dinamis** berdasarkan status akun author:

#### A. Akun Author Gratis (Free Author)
* **Persentase Potongan Platform:** **20%** (atau sesuai `sys_settings.platform_fee_percent`).
* **Simulasi Penarikan:**
  - Author gratis menarik saldo senilai: **Rp 1.000.000**.
  - Potongan platform (20%): **Rp 200.000** (masuk ke revenue platform Altverse).
  - Bersih diterima author: **Rp 800.000**.

#### B. Akun Author Pro (Premium Author)
* **Persentase Potongan Platform:** **0% (Bebas Potongan / 100% Utuh)**!
  *(Hanya dikenakan biaya transfer bank flat standar pihak ketiga sebesar Rp 2.500 jika ada).*
* **Simulasi Penarikan:**
  - Author Author Pro menarik saldo senilai: **Rp 1.000.000**.
  - Potongan platform: **Rp 0**.
  - Bersih diterima author: **Rp 1.000.000** (penuh tanpa potongan).

---

### 19.3. Analisis Nilai Bisnis bagi Platform & Insentif Kuat bagi Author

1. **Mengapa Skema Ini Menjadi Daya Tarik Utama Langganan Author Pro?**
   - Jika seorang author AU populer menghasilkan Rp 2.000.000/bulan dari koin pembaca:
     * Sebagai Free Author, dia akan dipotong Rp 400.000.
     * Sebagai Author Pro (misal biaya langganan Rp 49.000/bulan), dia **menghemat Rp 351.000 setiap bulan**!
   - Ini adalah keputusan bisnis yang sangat masuk akal bagi author (*no-brainer investment*), sehingga author produktif akan secara sukarela berlangganan Author Pro setiap bulan.
2. **Tiga Sumber Pendapatan Platform (Triple Revenue Stream):**
   * **Stream 1 (Selisih Kurs Top-Up Koin):** Margin antara harga beli koin oleh pembaca (misal 1 koin = Rp 100) dengan kurs pencairan kreator (1 koin = Rp 80).
   * **Stream 2 (Komisi Penarikan Free Author 20%):** Keuntungan otomatis dari setiap penarikan saldo oleh author gratis.
   * **Stream 3 (Langganan Berulang Author Pro / MRR):** Pendapatan langganan bulanan dari author aktif yang ingin menikmati seluruh fitur studio interaktif tanpa batas dan potongan penarikan 0%.

---

### 19.4. Pembaruan Logika Teknis pada Kode Eksisting

* **Backend (`services/transaction_service.go` & `controllers/wallet.go`):**
  - Mengubah kalkulasi fee pada fungsi penarikan:
    ```go
    // Logika Fee Dinamis Berdasarkan Status Tier Author
    platformFeePercent := sysSettings.DefaultPlatformFeePercent // default 20
    if author.IsAuthorPro && author.CreatorProExpiresAt.After(time.Now()) {
        platformFeePercent = 0 // 0% fee untuk Author Pro
    }
    netAmount := grossAmount - (grossAmount * platformFeePercent / 100)
    ```
* **Frontend (`core/utils/money_rules.dart` & `withdrawal_screen.dart`):**
  - Mengupdate widget rincian penarikan di `withdrawal_screen.dart`:
    * Jika Free Author: Menampilkan baris rincian `Potongan Platform (20%): -Rp 200.000` disertai banner kecil: *"Tingkatkan ke Author Pro untuk menikmati potongan 0% saat penarikan saldo."*
    * Jika Author Pro: Menampilkan baris rincian dengan badge hijau terang: `Potongan Platform (Author Pro): Rp 0 (BEBAS BIAYA)`.


---

## 20. Protokol Manajemen Database & Keamanan Database Produksi

### 20.1. Kebijakan Instance Supabase PostgreSQL (Status: PRODUCTION)
* **Kredensial & Host Aktif:** Instance `aws-0-ap-northeast-1.pooler.supabase.com` yang saat ini terhubung di `.env` adalah **Database Produksi (Prod)**.
* **Tunda Migrasi Sesi Berjalan:** Seluruh migrasi skema (termasuk migrasi `000021_add_au_formats_and_author_pro`) ditahan dan TIDAK dijalankan di tengah sesi pengembangan sampai seluruh fitur terintegrasi tuntas.

### 20.2. Rencana Pembersihan Data & Fresh Migration Akhir
* Di akhir seluruh sesi pengembangan (sebelum rilis):
  1. Menjalankan pembersihan data menyeluruh (*data cleanup*).
  2. Menjalankan migrasi bersih satu kali (*one-time migrate fresh*) sehingga database steril hanya berisi tabel-tabel final dan data seed resmi.
  3. Memvalidasi seed awal akun, genre, dan pengaturan sistem dasar.

### 20.3. Aturan Ketat Pasca-Fresh Migration (ZERO TOLERANCE)
* **DILARANG KERAS Destructive Action:** Setelah `migrate fresh` final tersebut dijalankan, **DILARANG KERAS** menjalankan perintah `migrate fresh`, `drop schema`, `drop table`, `truncate`, atau aksi destruktif apapun terhadap database Supabase.
* **Standar Testing:** Semua automated test (unit test, mock test, integration test) ke depan **WAJIB menggunakan SQLite / in-memory database mock**, bukan menyentuh instance Supabase secara langsung.

---

## 15. ATURAN TERTULIS KETAT: PERLINDUNGAN DATABASE MUTLAK (ZERO DATABASE DELETION)

### 15.1 Kebijakan Inti (Non-Negotiable Policy)
DILARANG MELAKUKAN PENGHAPUSAN DATABASE APAPUN YANG TERJADI.
Database PostgreSQL Supabase berstatus produksi aktif. Tidak ada agen AI, developer, script otomatis, maupun pipeline CI/CD yang diizinkan untuk menghapus, mengosongkan, atau mereset database.

### 15.2 Tindakan dan Perintah yang Dilarang Keras
1. Perintah SQL DDL perusak struktur: `DROP DATABASE`, `DROP SCHEMA public CASCADE`, `DROP TABLE`.
2. Perintah penghapusan data massal: `TRUNCATE TABLE`, `DELETE FROM` tanpa kriteria spesifik baris tunggal pengujian.
3. Skrip migrasi mundur: Menjalankan file `*.down.sql`.
4. Perintah reset ORM/CLI: `migrate fresh`, `migrate reset`, `migrate:fresh`.
5. Eksekusi skrip `cmd/migrate_fresh/main.go` yang kini telah dikunci permanen.

### 15.3 Protokol Migrasi ke Depan (Hanya Penambahan / Additive)
Setiap penambahan fitur di masa depan wajib mengikuti standar penambahan aman:
- Menggunakan `CREATE TABLE IF NOT EXISTS ...` untuk tabel baru.
- Menggunakan `ALTER TABLE ... ADD COLUMN IF NOT EXISTS ...` untuk kolom baru dengan default yang aman atau nullable.
- Menggunakan `CREATE INDEX IF NOT EXISTS ...` untuk optimasi indeks baru.
- Dilarang menghapus atau mengubah nama kolom yang sedang aktif digunakan.

### 15.4 Pengamanan Kode Backend
- Runner `backend_golang/cmd/migrate_fresh/main.go` telah dikunci dengan penolakan fatal `log.Fatalf` sehingga tidak dapat dijalankan untuk menghapus data.
- Dokumen kebijakan resmi disimpan di `DATABASE_GUARD.md` dan `CLAUDE.md`.

---

## 16. PANEL ADMIN TERPADU (WEB ADMIN & API ADMIN)

Seluruh perubahan terbaru platform (Author Pro Subscription, Dynamic QRIS `himstore` NMID `ID1026562324149` + konfirmasi WhatsApp `085755334065`, serta pemisahan konten AU Modern vs AU Classic berbasis Cloudflare R2) telah terintegrasi penuh ke dalam `web_admin` dan `backend_golang/controllers/admin`:

### 16.1 Modul-Modul Utama Panel Admin (`web_admin/app/dashboard/*`)
1. **Dashboard Overview (`/dashboard` & `GET /api/v1/admin/dashboard`)**:
   - Menampilkan KPI paralel (`total_users`, `total_authors`, `total_series`, `total_episodes`, `total_revenue_idr`, `pending_withdrawals`, `pending_reports`), grafik pertumbuhan pengguna 7 hari terakhir, dan daftar pesanan QRIS / Coin Top-Up terbaru dengan pintasan verifikasi langsung ke halaman Finance.
2. **User & Author Pro Management (`/dashboard/users` & `GET/POST /api/v1/admin/users/*`)**:
   - Menampilkan kolom status langganan **Author Pro** (`is_author_pro` dan tanggal berakhir `author_pro_until`) serta filter langganan (`pro=active|free`).
   - Menyediakan dialog **Author Pro** dengan preset 1-klik sesuai paket QRIS (`30 Hari - Rp 29.000`, `90 Hari - Rp 75.000`, `365 Hari - Rp 249.000`, durasi hari kustom, atau pencabutan status Pro) melalui `POST /api/v1/admin/users/:id/author-pro`.
   - Menyediakan manajemen saldo koin manual beserta riwayat mutasi ledger (`POST /api/v1/admin/users/:id/coins` & `GET /api/v1/admin/users/:id/coins/history`) dan fitur Ban/Restore akun (`POST /api/v1/admin/users/:id/status`) yang otomatis mencabut refresh token aktif.
3. **Finance & QRIS Top-Up Verification (`/dashboard/finance`, `GET /api/v1/admin/topups`, `POST /api/v1/admin/topups/:id/process`)**:
   - Menyediakan tabel verifikasi pesanan **QRIS Coin Top-Up** (`trx_top_ups`) dengan filter status (`pending`, `success`, `failed`, `all`) dan pencarian (`order_id`, nama, atau email).
   - Tombol **Approve / Reject** memproses pesanan `pending` secara atomik di dalam transaksi database: mengubah status `trx_top_ups` menjadi `success` (atau `failed`), mengisi `paid_at`, menambahkan `coins_requested` ke saldo user (`usr_users.coins`), serta menulis mutasi ke `trx_transactions` (`type = 'topup'`) sehingga metrik pendapatan (`total_revenue` & `total_revenue_idr`) langsung terbarui akurat.
4. **Content Moderation AU Modern & AU Classic (`/dashboard/content` & `GET /api/v1/admin/content`)**:
   - Menampilkan thumbnail sampul dari Cloudflare R2 (`cover_url`), badge format karya (**AU Modern** vs **AU Classic**), tipe karya, agregasi views akurat dari episode (`COALESCE(SUM(e.total_views), 0)`), serta filter berdasarkan format (`au_type=modern|classic`) dan status (`published`, `ongoing`, `completed`, `hiatus`, `draft`, `taken_down`).
5. **Withdrawals, Reports, Seasons, Broadcast, Settings, & Audit Logs**:
   - Seluruh aksi perubahan data oleh admin tercatat otomatis ke tabel `adm_audit_logs` melalui middleware `AdminAudit`.


