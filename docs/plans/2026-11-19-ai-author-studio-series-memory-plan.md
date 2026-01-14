# AI Author Studio (Series-Scoped Memory & 3-Stage Collaborative Flow) Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Membangun asisten AI kolaboratif di AU Classic Studio dan AU Modern Studio yang memiliki **memori kontekstual permanen per Series (`series_id`)** sehingga setiap Series baru memiliki konteks mandiri yang bersih, dan setiap penambahan Episode baru (`Episode 2, 3, ... N`) di Series yang sama otomatis mewarisi ingatan karakter, alur, serta adegan terakhir episode sebelumnya tanpa hilang ingatan dan tanpa halusinasi.

**Architecture:** Menggunakan **2-Tier Series-Scoped Memory** di PostgreSQL (100% additive sesuai `DATABASE_GUARD.md`): tabel `ai_series_memories` (menyimpan _Story Bible_, profil gaya bahasa tiap karakter, plot menggantung, dan ledger ringkasan berurutan Episode `1..N`) serta tabel `ai_episode_sessions` (menyimpan obrolan brainstorming dan _Blueprint/Beat Sheet_ per episode yang berelasi ke `series_id`). Untuk mencegah AI kehilangan konteks saat author mengedit manual atau **saat episode sebelumnya dibuat lewat Classic Upload Foto (`source_kind='upload'`) maupun Modern External Link (`modern_source_type='external_link'`)**, backend Go menjalankan **Universal Multi-Source Episode Digest** (ekstraksi teks langsung untuk studio native, **Vision OCR & Visual Digest** cache-sekali untuk gambar upload Classic, serta **Metadata Probe + Fast Recap / Screenshot Import** untuk Modern External Link). Eksekusi ke kanvas menggunakan alur 3 tahap (**1. Brainstorm Konteks -> 2. Blueprint / Beat Sheet -> 3. Apply Strict JSON ke Kanvas Classic/Modern**) yang divalidasi oleh `pkg/classic/validate.go` dan `pkg/modernau`.

**Tech Stack:** Go 1.25 (Gin, GORM, PostgreSQL JSONB, Redis rate-limit/lock, LLM Structured JSON Output client), Next.js 16 / React 19 / TypeScript (`web_app`, `web_admin`), Flutter 3.41+ / Dart (`frontend`).

---

## Ringkasan Keputusan Desain (Decision Log)

| Topik                                                                        | Keputusan Final                                                                                                                                             | Alasan & Manfaat                                                                                                                                                                                                                                           |
| ---------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Isolasi & Relasi Konteks**                                                 | **1 Series (`series_id`) = 1 Memori AI Mandiri**; seluruh Episode di dalam `series_id` yang sama berbagi & memperbarui `ai_series_memories` tersebut.       | Series A dan Series B tidak akan pernah tercampur. Saat author menambah Episode baru di Series A, AI otomatis tahu kelanjutan cerita dari Episode 1 sampai episode terakhir.                                                                               |
| **Anti-Hilang Ingatan Saat Edit Manual**                                     | **Auto-Continuity Sync dari Kanvas Nyata (`classic_panels` / `au_script`)** saat simpan/publish episode.                                                    | Walaupun author mengubah akhir Episode 2 secara manual di editor tanpa chat AI, backend mengekstrak panel/checkpoint terakhir Episode 2 ke `episode_timeline` sehingga saat masuk Episode 3 AI tetap tahu adegan terakhir yang sebenarnya.                 |
| **Mitigasi Migrasi Lintas Mode (Upload Foto / Link Eksternal -> AI Studio)** | **Universal Episode Digest (Vision OCR + Safe External Probe + Fast Author Recap)** dengan cache `digest_hash` agar diekstrak cukup **1 kali** per episode. | Jika Ep 1-2 awalnya memakai **AU Classic Upload Foto** atau **AU Modern Link Eksternal** (tanpa JSON studio di DB) lalu Ep 3 mulai memakai AI Studio, AI tidak buta dan tidak mengarang alur karena konteks visual/eksternal dipindai & dikonfirmasi dulu. |
| **Anti-Halusinasi**                                                          | **Flow 3 Tahap: Brainstorm -> Blueprint (Outline Bahasa Manusia) -> Apply Strict JSON ke Kanvas**.                                                          | AI dilarang langsung mengarang JSON panel/adegan penuh sebelum bertanya 2-3 detail konteks dan sebelum _Blueprint_ disetujui author.                                                                                                                       |
| **Efisiensi Token di Episode Panjang (Ep 20+)**                              | **Rolling Episodic Context Packet**: kirim _Story Bible_ utuh + ringkasan padat Ep `1..N-2` + cuplikan penuh akhir Ep `N-1` + sesi aktif Ep `N`.            | AI tetap hafal cerita dari Episode 1 dan menyambung mulus dari kalimat terakhir Episode `N-1`, tetapi ukuran prompt tetap hemat (tidak meledak walau sampai 50 episode).                                                                                   |
| **Kontrol Transparan Author**                                                | **Tab "Ingatan Series (Story Bible)"** yang bisa dilihat & diedit author kapan saja.                                                                        | Author bisa melihat apa yang diingat AI (sifat tokoh, aturan cerita, timeline episode) dan bisa menambah catatan paten (mis. _"Rahasia X baru terbongkar di Ep 7"_).                                                                                       |
| **Kontrol Biaya & Kuota**                                                    | **Kuota Bertingkat di `platformsettings` (Free vs Author Pro)** + pemisahan kuota _Chat/Blueprint_ (ringan) vs _Apply to Canvas_ (JSON besar).              | Diskusi & revisi outline sangat murah; kuota besar menjadi nilai jual kuat langganan **Author Pro**. Dilengkapi kill-switch admin & log token di `ai_generation_logs`.                                                                                     |

---

## Arsitektur Memori Per-Series & Alur Lintas Episode

```mermaid
flowchart TB
    subgraph SERIES_SCOPE["Lingkup 1 Series (series_id = X, Terisolasi dari Series Lain)"]
        BIBLE[("ai_series_memories (Story Bible)<br>1. Premis & Aturan Dunia Cerita<br>2. Profil & Gaya Ketik Cast (char_key)<br>3. Open Plot Threads (Misteri Aktif)<br>4. Episode Timeline Ledger (Ep 1..N)")]

        EP1["Episode 1 Studio<br>Brainstorm -> Blueprint -> Kanvas"]
        EP2["Episode 2 Studio<br>Otomatis baca akhir Ep 1 + Story Bible"]
        EP3["Episode N+1 Baru<br>AI langsung tahu cliffhanger Ep N<br>& menyarankan kelanjutan yang nyambung"]

        EP1 -->|"Simpan / Publish:<br>Auto-Sync Ringkasan & Cliffhanger Ep 1"| BIBLE
        BIBLE -->|"Wariskan Konteks + Tail Ep 1"| EP2
        EP2 -->|"Simpan / Publish:<br>Auto-Sync Ringkasan & Cliffhanger Ep 2"| BIBLE
        BIBLE -->|"Wariskan Konteks + Tail Ep 1..N"| EP3
    end

    EP3 -->|"Tahap 3: Apply Blueprint"| VAL["Go Strict Validator<br>Classic: pkg/classic/validate.go (46 skin)<br>Modern: pkg/modernau (format v2)"]
    VAL -->|"Draft Valid & Undoable"| CANVAS["Kanvas Studio Web & Flutter<br>Siap Poles, Render Slide, & Publish"]

    classDef darkNode fill:#2d333b,stroke:#6d5dfc,color:#e6edf3,stroke-width:1.5px;
    class BIBLE,EP1,EP2,EP3,VAL,CANVAS darkNode;
```

---

## Struktur Data `Continuity Context Packet` (Cara AI Mengingat Lintas Episode)

Setiap kali author membuka atau membuat **Episode Baru (`Episode N`)** di dalam suatu `series_id`, backend Go merakit paket konteks terstruktur berikut sebelum memanggil LLM:

1. **Identitas & Aturan Series (`SeriesCore`)**:
   - `series_id`, `title`, `synopsis`, `au_type` (`classic` | `modern`), `genres`, `age_rating`.
   - `world_rules` & `tone_guidelines` (mis. _"Bahasa chat santai anak kuliahan Jakarta, konflik slow-burn"_).
   - `pinned_author_notes`: catatan paten yang dikunci author dan tidak boleh dilanggar AI.
2. **Kamus Karakter Live (`CharacterMemory`)**:
   - Diambil dari gabungan `classic_characters` (atau `phone_config.characters`) + catatan kepribadian di `ai_series_memories`:
   - `char_key`, `display_name`, `handle`, `role`, `speaking_style` (mis. _"huruf kecil semua, singkat, dingin"_), `relationship_map` (mis. _"mantan pacar Laras, masih menyimpan foto lama"_).
3. **Jejak Episode Sebelumnya (`EpisodicContinuity`)**:
   - **Penanda Asal Konteks (`origin`)**: setiap entri di `episode_ledger_json` mencatat `origin`: `"studio_native"` | `"classic_image_vision"` | `"external_link_digest"` | `"author_manual_recap"`, plus `source_digest_hash` dan `verified_by_author` (`bool`) agar digest tidak pernah diulang jika episode lama tidak berubah.
   - **Ringkasan Kronologis Episode `1` s/d `N-2`**: masing-masing berisi `episode_number`, `title`, `2_sentence_summary`, dan `key_state_change`.
   - **Snapshot Detail Akhir Episode `N-1` (Penyambung Langsung)**:
     - Berisi `summary` Episode `N-1`, `ending_cliffhanger`, ditambah **5-8 bubble/adegan paling akhir dari kanvas nyata Episode `N-1`** (diekstrak langsung dari `classic_panels` terakhir, hasil Vision OCR halaman upload terakhir, ringkasan link eksternal terkonfirmasi, atau `checkpoint` terakhir `au_script`).
     - Dengan ini, AI tahu persis di kalimat, jam, aplikasi, atau suasana apa Episode sebelumnya berhenti.
4. **Plot Menggantung (`OpenPlotThreads`)**:
   - Daftar konflik/pertanyaan yang belum terjawab hingga Episode `N-1` agar AI bisa mengingatkan atau melanjutkannya di Episode `N`.

---

## Strategi Mitigasi Khusus: Episode Lama Pakai Upload Foto atau Link Eksternal

Ketika author awalnya mengunggah cerita jadi di luar AI Studio lalu beralih memakai AI Studio pada episode lanjutan, AI **wajib memiliki jembatan belajar ("Bridge Learning")** sebelum memulai brainstorming:

### Kasus A: Episode Sebelumnya Memakai **AU Classic Upload Foto (`source_kind == "upload"`)**

Di database, `classic_panels` hanya berisi referensi gambar di R2 (`render_r2_key` / `cnt_pages.image_path`) tanpa `doc_json` teks percakapan.

1. **Vision Digest-Once & Cache Permanen**:
   - Saat author membuka AI Studio pada Episode baru (atau menekan tombol _"Pelajari Episode Gambar Sebelumnya"_), backend Go mengambil gambar slide `cnt_pages` yang sudah tersimpan di R2 (sudah seragam max lebar `1080px`).
   - Untuk menjaga efisiensi biaya jika suatu episode punya banyak gambar (mis. > 15 halaman), backend memprioritaskan pembacaan **halaman pembuka (`1-3`) untuk pengenalan karakter + halaman akhir (`5-10` halaman terakhir) untuk alur menuju cliffhanger**, lalu mengirimkannya ke **Multimodal Vision LLM** satu kali saja.
   - Vision LLM menghasilkan ringkasan kronologis per slide, dialog penting/adegan terakhir, nada bahasa tokoh, serta daftar **nama/@handle karakter yang muncul** (bisa ditawarkan 1-klik untuk dimasukkan ke `classic_characters`!).
2. **Cache `source_digest_hash` + Konfirmasi Author**:
   - Hasil digest disimpan permanen di `ai_series_memories.episode_ledger_json` dengan hash daftar gambar episode tersebut (tidak akan pernah di-OCR ulang selama gambar tidak berubah).
   - UI menampilkan **Kartu Konfirmasi** agar author bisa membetulkan jika ada tulisan kecil/font gambar yang salah terbaca sebelum AI mulai merancang episode baru.

### Kasus B: Episode Sebelumnya Memakai **AU Modern Link Eksternal (`modern_source_type == "external_link"`)**

Di database, episode hanya memiliki `external_url` tanpa JSON `au_script` v2, dan situs eksternal sering berbentuk SPA JavaScript (React/Next client-side), memakai animasi interaktif, atau terkunci PIN di dalam halaman webnya.

1. **Lapis 1: Probe Konteks Statis Aman (Anti-SSRF & No-Bypass)**:
   - Backend membaca metadata terbuka (`<title>`, `meta description`, `og:title`) dan teks statis yang tampil langsung di HTML (maks 128 KB lewat `DialContext` anti-SSRF yang sama dengan plan External Link Wrapper).
   - **Aturan Anti-Halusinasi Keras**: jika respons HTML kosong / murni client-side SPA (`<div id="root">`) atau terkunci PIN, backend menandai `extraction_quality: "sparse"` dan **melarang AI mengarang cerita dari tebakan URL/judul saja**.
2. **Lapis 2: Fast Context Onboarding UI (Pengganti Saat SPA / Terkunci)**:
   - Bila episode sebelumnya bertipe `external_link` dan belum ter-digest penuh, UI drawer AI menampilkan opsi 30 detik yang sangat mudah untuk author:
     1. **Tempel Naskah / Catatan Mentah** (author cukup copy-paste draft teks/outline episode link kemarin); **atau**
     2. **Upload 1-5 Screenshot Adegan Kunci / Akhir** dari web eksternal tersebut -> otomatis dibaca oleh **Vision Extractor yang sama dengan Kasus A** (menangkap nama tokoh, aplikasi chat, jam, PIN, & adegan terakhir); **atau**
     3. **Isi 3 Pemandu Singkat dari AI** (_Siapa tokoh & hubungannya? Apa konflik episode lalu? Berhenti di cliffhanger apa?_).
3. **Lapis 3: Normalisasi ke `ai_series_memories` Permanen**:
   - Setelah terkonfirmasi sekali, format memorinya di `episode_ledger_json` menjadi identik dengan episode studio native. Mulai episode berikutnya dan seterusnya, AI langsung hafal konteks tanpa perlu input ulang.

---

## Peta Tugas Bertahap (Bite-Sized TDD Tasks)

### Task 1: Migrasi Database Additive (`ai_series_memories`, `ai_episode_sessions`, `ai_generation_logs`)

**Files:**

- Create: `backend_golang/migrations/000027_create_ai_studio_series_memory.up.sql`
- Create: `backend_golang/models/ai_studio.go`
- Modify: `backend_golang/internal/database/indexes.go`

**Step 1: Tulis migrasi SQL 100% additive (patuh `DATABASE_GUARD.md`)**

1. Tabel **`ai_series_memories`** (`1` baris unik per `series_id`):
   - `id BIGSERIAL PRIMARY KEY`
   - `series_id BIGINT NOT NULL UNIQUE REFERENCES cnt_series(id) ON DELETE CASCADE`
   - `author_id BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE`
   - `story_bible_json JSONB NOT NULL DEFAULT '{}'::jsonb` (menyimpan `world_rules`, `character_traits`, `open_plot_threads`, `pinned_notes`)
   - `episode_ledger_json JSONB NOT NULL DEFAULT '[]'::jsonb` (array berurutan ringkasan & tail snapshot tiap episode dalam series tersebut)
   - `revision BIGINT NOT NULL DEFAULT 1`
   - `created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`
   - `updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`
2. Tabel **`ai_episode_sessions`** (sesi brainstorming & blueprint per `episode_id`, terikat ke `series_id`):
   - `id BIGSERIAL PRIMARY KEY`
   - `series_id BIGINT NOT NULL REFERENCES cnt_series(id) ON DELETE CASCADE`
   - `episode_id BIGINT NOT NULL UNIQUE REFERENCES cnt_episodes(id) ON DELETE CASCADE`
   - `author_id BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE`
   - `stage VARCHAR(24) NOT NULL DEFAULT 'brainstorm'` (`'brainstorm'` | `'blueprint_ready'` | `'applied'`)
   - `messages_json JSONB NOT NULL DEFAULT '[]'::jsonb` (sliding window pesan diskusi + quick chips)
   - `blueprint_json JSONB NOT NULL DEFAULT '{}'::jsonb` (beat sheet slide Classic atau checkpoint Modern yang sudah disepakati)
   - `created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`
   - `updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`
3. Tabel **`ai_generation_logs`** (audit pemakaian kuota & biaya token):
   - `id BIGSERIAL PRIMARY KEY`
   - `user_id BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE`
   - `series_id BIGINT NOT NULL`
   - `episode_id BIGINT`
   - `action_type VARCHAR(32) NOT NULL` (`'chat_brainstorm'` | `'update_blueprint'` | `'apply_canvas'` | `'inline_edit'` | `'sync_memory'` | `'vision_digest'` | `'external_digest'`)
   - `tokens_in INT NOT NULL DEFAULT 0`
   - `tokens_out INT NOT NULL DEFAULT 0`
   - `status VARCHAR(20) NOT NULL DEFAULT 'success'`
   - `created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`

**Step 2: Buat model GORM di `backend_golang/models/ai_studio.go` & jalankan test**

- Run: `go -C backend_golang test -count=1 ./models/...`
- Expected: `PASS`

---

### Task 2: Kuota Dinamis & Konfigurasi AI Studio di `platformsettings`

**Files:**

- Modify: `backend_golang/pkg/platformsettings/platformsettings.go`
- Test: `backend_golang/pkg/platformsettings/platformsettings_test.go`

**Step 1: Tambah pengaturan AI Studio yang bisa diubah real-time oleh Admin**

- `AIStudioEnabled bool` (default `true`, kill-switch instan).
- `AIFreeDailyChatLimit int` (default `25` pesan brainstorm/blueprint per hari).
- `AIProDailyChatLimit int` (default `250` pesan per hari untuk Author Pro).
- `AIFreeDailyApplyLimit int` (default `3` kali _Apply Blueprint ke Kanvas_ per hari).
- `AIProDailyApplyLimit int` (default `35` kali _Apply Blueprint ke Kanvas_ per hari untuk Author Pro).
- `AIMaxPromptChars int` (default `1500`).
- `AIVisionDigestMaxImagesPerEpisode int` (default `15`, menjaga efisiensi biaya saat episode Classic Upload Foto memiliki puluhan halaman).
- `AIFreeDailyDigestLimit int` (default `5` episode digest/hari) & `AIProDailyDigestLimit int` (default `50` episode digest/hari).

**Step 2: Verifikasi unit test `platformsettings`**

- Run: `go -C backend_golang test -count=1 ./pkg/platformsettings/...`
- Expected: `PASS`

---

### Task 3: Engine `SeriesMemoryBuilder` & Auto-Continuity Sync Lintas Episode

**Files:**

- Create: `backend_golang/services/ai_series_memory_service.go`
- Test: `backend_golang/services/ai_series_memory_service_test.go`

**Step 1: Tulis failing unit tests untuk kontinuitas & isolasi**

1. **Isolasi ketat antar-series**: panggilan untuk `series_id = 10` tidak pernah memuat karakter, ledger episode, atau chat dari `series_id = 11` walaupun milik author yang sama.
2. **Auto-extraction dari kanvas nyata (`ExtractEpisodeTailSnapshot`)**:
   - Untuk **AU Classic (`source_kind == 'studio'`)**: membaca 2 panel terakhir dari `classic_panels` pada Episode `N-1` (mengambil skin, pembicara, dan 5-8 baris dialog/narasi terakhir).
   - Untuk **AU Classic Upload Foto (`source_kind == 'upload'`)**: memicu `DigestUploadedClassicEpisode` via Multimodal Vision LLM (dengan sampling halaman awal + 5-10 halaman akhir jika total > 15 slide), menghasilkan ringkasan + dialog terakhir + deteksi tokoh + `source_digest_hash` agar hanya diproses 1x.
   - Untuk **AU Modern Studio (`modern_source_type == 'studio'`)**: membaca checkpoint terakhir dari `au_script` v2 pada Episode `N-1` (mengambil tipe adegan, dialog terakhir, pilihan cabang, dan status lockscreen/passcode).
   - Untuk **AU Modern Link Eksternal (`modern_source_type == 'external_link'`)**: memanggil `DigestExternalModernEpisode` (probe metadata/teks statis anti-SSRF -> jika `sparse` / SPA / ber-PIN, tandai `needs_author_context = true` agar UI menawarkan input naskah/screenshot akhir sebelum AI berhalusinasi).
3. **Penyusunan `ContinuityContextPacket` untuk Episode Baru (`Episode N`)**:
   - Memastikan paket konteks menyertakan `StoryBible` + ringkasan Episode `1..N-2` + `TailSnapshot` Episode `N-1` dalam urutan `episode_number` yang benar, **ditambah flag `undigested_episodes`** jika ada episode lama (upload foto / external link) yang belum punya ringkasan terverifikasi.
   - Memastikan ukuran total paket konteks dipangkas rapi (maksimal budget token/karakter terjaga walau jumlah episode > 30).
4. **Sapaan Awal Otomatis Saat Buka Episode Baru**:
   - Saat `Episode N` (`N > 1`) baru dibuat dan sesi `ai_episode_sessions` masih kosong, service menghasilkan _Initial Continuity Greeting_ yang merangkum singkat akhir Episode `N-1` dan menawarkan 3 _quick chips_ arah kelanjutan Episode `N`, atau memandu langkah **Bridge Learning** bila Episode `N-1` berasal dari Upload Foto / External Link dan belum pernah di-digest.

**Step 2: Implementasi `AISeriesMemoryService`, Endpoints Digest, & Hook Auto-Sync**

- Panggil `SyncEpisodeToSeriesMemory(ctx, seriesID, episodeID)` secara otomatis ketika:
  - Author mem-publish episode (`PublishEpisode`), atau
  - Author menyelesaikan/menyimpan perubahan di studio dan membuka episode berikutnya.
- Tambah endpoint khusus Bridge Learning lintas mode:
  - `POST /api/v1/author/episodes/:id/ai/digest`: menjalankan Vision Digest (untuk Classic Upload Foto atau screenshot unggahan dari Modern Link Eksternal), mengembalikan draft ringkasan + karakter terdeteksi + `extraction_quality`.
  - `POST /api/v1/author/episodes/:id/ai/recap`: menyimpan ringkasan/naskah atau konfirmasi author atas hasil digest ke `ai_series_memories.episode_ledger_json` dengan `verified_by_author = true`.
- Sediakan juga endpoint `GET /api/v1/author/series/:id/ai-memory` dan `PUT /api/v1/author/series/:id/ai-memory` agar author bisa melihat & mengedit _Story Bible_ (catatan sifat tokoh, plot, dan catatan paten) secara langsung.

**Step 3: Jalankan test**

- Run: `go -C backend_golang test -count=1 -v ./services -run TestAISeriesMemory`
- Expected: `PASS`

---

### Task 4: Engine 3-Tahap (`Brainstorm -> Blueprint -> Apply Strict JSON`) & Validator Guard

**Files:**

- Create: `backend_golang/services/ai_studio_service.go`
- Create: `backend_golang/controllers/author/ai_studio_controller.go`
- Modify: `backend_golang/routes/api.go`
- Test: `backend_golang/services/ai_studio_service_test.go`

**Step 1: Tulis failing unit tests untuk ke-3 tahap**

1. **Tahap 1 (`POST /api/v1/author/episodes/:id/ai/chat`)**:
   - Mengirim pesan author + `ContinuityContextPacket` milik `series_id`.
   - Respons AI wajib berformat JSON ringan: `{ reply_text, clarifying_questions: [], quick_chips: [], memory_updates: {}, blueprint_proposal: null | {...} }`.
   - Jika `memory_updates` ada (misal author menetapkan sifat baru karakter atau rencana plot), otomatis di-merge ke `ai_series_memories.story_bible_json`.
2. **Tahap 2 (`PUT /api/v1/author/episodes/:id/ai/blueprint`)**:
   - Author bisa menyetujui, mengurutkan ulang, mengedit teks beat, atau meminta AI merevisi beat tertentu di `blueprint_json` tanpa memicu generate JSON kanvas penuh.
3. **Tahap 3 (`POST /api/v1/author/episodes/:id/ai/apply`)**:
   - Mengonversi `blueprint_json` yang sudah disetujui + `ContinuityContextPacket` menjadi output kanvas:
     - **Classic**: array panel yang **wajib lolos `classic.ValidateAndNormalizePanel`** (menolak `18` `banned_skins`, menormalisasi skin ke `46` skin resmi di `contracts/classic-panel-schema.json`, memetakan `senderId` ke `char_key` asli di `classic_characters`).
     - **Modern**: dokumen `format_version: 2` yang **wajib lolos validator & normalizer `pkg/modernau`** (`20` `SceneTypes`, `24` `KnownApps`).
   - Mendukung mode `insert_mode`: `"append"` (tambahkan setelah panel/checkpoint yang ada) atau `"replace_empty"` (isi draft kosong), sehingga tidak pernah menimpa karya lama tanpa izin.
4. **Tahap Inline Co-Pilot (`POST /api/v1/author/episodes/:id/ai/inline-assist`)**:
   - Memoles/memperpanjang 1 panel Classic atau 1 checkpoint Modern spesifik dengan tetap membaca `ContinuityContextPacket` dari `series_id`.
5. **Rate Limit & Quota Guard**:
   - Cek Redis lock (1 request aktif per user) + kuota harian Free vs Author Pro sebelum memanggil LLM.

**Step 2: Implementasi Service, Controller, dan Route**

- Daftarkan route di bawah grup `/api/v1/author` dengan middleware autentikasi & kepemilikan `series.AuthorID == userID`.

**Step 3: Jalankan test backend**

- Run: `go -C backend_golang test -count=1 ./services/... ./controllers/author/...`
- Expected: `PASS`

---

### Task 5: Web App (`web_app/`) - Drawer "Teman Diskusi AI" (3-Tab: Diskusi, Blueprint, Ingatan Series)

**Files:**

- Create: `web_app/components/studio/ai/ai-story-partner-drawer.tsx`
- Create: `web_app/lib/ai-studio-client.ts`
- Test: `web_app/lib/ai-studio-client.test.ts`
- Modify: `web_app/components/studio/classic/ClassicStudioWorkspace.tsx`
- Modify: `web_app/app/author/episodes/[id]/modern-studio/page.tsx`

**Step 1: Tulis unit tests (`ai-studio-client.test.ts`)**

- Uji state transisi 3 tahap (`brainstorm` -> `blueprint_ready` -> `applied`), merge non-destruktif ke daftar panel/checkpoint (mendukung Undo lewat `createClassicUndoHistory`), dan penanganan kuota habis (menampilkan info upgrade Author Pro).

**Step 2: Bangun Komponen `AIStoryPartnerDrawer` untuk Classic & Modern Studio**

- Memiliki 3 tab yang sangat intuitif bagi author:
  1. **Tab 1: Diskusi & Ide (Brainstorm)**:
     - Saat dibuka pada Episode 2+ dan episode sebelumnya berasal dari **Upload Foto** atau **Link Eksternal** yang belum ter-digest, tampilkan **Kartu Bridge Learning** di bagian paling atas:
       - Tombol **"Pindai Gambar Episode Sebelumnya"** (untuk Classic Upload Foto -> memanggil `POST .../ai/digest`, lalu tampilkan ringkasan + karakter terdeteksi agar author bisa koreksi/setujui dalam 1 klik), atau
       - Opsi **Tempel Naskah / Upload 1-5 Screenshot Akhir / Isi 3 Pemandu Cepat** (untuk Modern Link Eksternal yang bersifat SPA/terkunci PIN).
     - Setelah konteks siap, langsung menampilkan kartu **"Sambungan dari Episode Sebelumnya"** (ringkasan & adegan akhir Episode `N-1`) + sapaan AI + _Quick Choice Chips_ yang bisa diklik 1 jari.
     - Tombol **"Susun Blueprint Episode Ini"** saat author merasa konteks diskusi sudah cukup.
  2. **Tab 2: Blueprint (Urutan Slide / Adegan)**:
     - Menampilkan daftar beat dalam bahasa manusia (Slide 1..K lengkap dengan pilihan skin Classic atau `SceneType` Modern).
     - Author bisa geser urutan, edit ringkasan tiap beat, tambah/hapus beat, atau klik **"Terapkan Blueprint ke Kanvas"** (dengan pilihan _Tambahkan ke Bawah_ atau _Isi Kanvas_).
  3. **Tab 3: Ingatan Series (Story Bible)**:
     - Menampilkan memori paten milik `series_id` ini: aturan cerita, gaya bicara tiap karakter Cast, plot yang belum selesai, dan timeline ringkas Episode `1..N-1`. Author bisa mengedit/menyimpan catatan paten kapan saja.
- Tambahkan juga tombol cepat di tiap panel/checkpoint aktif: **"Bantu Lanjutkan / Poles Adegan Ini dengan AI"**.

**Step 3: Verifikasi Web App**

- Run: `cd web_app && npx tsc --noEmit && node --experimental-strip-types --test lib/*.test.ts lib/*.test.cjs components/reader/modern-phone-player.test.cjs && npm run lint && npm run build`
- Expected: `exit 0`, 0 errors.

---

### Task 6: Flutter Mobile (`frontend/`) - Bottom Sheet "Teman Diskusi AI" di Classic & Modern Studio

**Files:**

- Create: `frontend/lib/features/author/widgets/ai_story_partner_sheet.dart`
- Create: `frontend/lib/features/author/studio/ai_studio_logic.dart`
- Modify: `frontend/lib/features/author/screens/classic_studio_screen.dart`
- Modify: `frontend/lib/features/author/screens/modern_studio_screen.dart`
- Test: `frontend/test/ai_studio_logic_test.dart`

**Step 1: Tulis unit tests (`ai_studio_logic_test.dart`)**

- Uji parsing `ContinuityContextPacket`, manipulasi daftar beat di Blueprint, dan merge aman ke `ClassicUndoStack` / state `ModernStudioScreen` tanpa menimpa slide/adegan lama.

**Step 2: Bangun `AiStoryPartnerSheet` (3 Tab: Diskusi, Blueprint, Ingatan Series)**

- Nyaman dipakai satu tangan di ponsel:
  - Mendukung **Kartu Bridge Learning** jika episode sebelumnya memakai Upload Foto (1 klik _Pindai Gambar R2_) atau Link Eksternal (_Tempel Ringkasan / Pilih 1-5 Screenshot Galeri_ via `image_picker`), serta konfirmasi karakter terdeteksi ke `classic_characters`.
  - Menampilkan kartu sambungan otomatis dari Episode `N-1`, _Quick Chips_ agar hemat mengetik, editor kartu Blueprint reorderable, tab _Ingatan Series_, serta tombol **"Terapkan ke Kanvas"**.
  - Di `ClassicStudioScreen`, setelah panel hasil AI masuk ke kanvas, tampilkan pengingat/tombol **"Render Semua Slide Baru"** agar seluruh slide ter-capture `1080px` ke R2 sebelum publish.

**Step 3: Verifikasi Flutter**

- Run: `cd frontend && flutter analyze && flutter test`
- Expected: `No issues found!`, seluruh test lulus.

---

### Task 7: Panel Kontrol & Monitoring Biaya AI di Web Admin (`web_admin/`)

**Files:**

- Modify: `web_admin/app/dashboard/settings/page.tsx`
- Modify: `backend_golang/controllers/admin/settings_controller.go`

**Step 1: Kontrol Kuota & Kill-Switch di `/dashboard/settings`**

- Tambah kartu pengaturan **AI Author Studio**:
  - Saklar utama `AI Studio Aktif / Nonaktif`
  - Input kuota harian **Author Gratis** vs **Author Pro** (Chat Brainstorm, Apply to Canvas, & Episode Digest) serta batas gambar Vision per episode (`AIVisionDigestMaxImagesPerEpisode`).
  - Ringkasan metrik pemakaian dari `ai_generation_logs` (total request hari ini per action termasuk `vision_digest` & `external_digest`, total token in/out, top pengguna).

**Step 2: Verifikasi Web Admin**

- Run: `cd web_admin && npx tsc --noEmit && npm run lint && npm run build`
- Expected: `exit 0`, 0 errors.
