# Dokumen Referensi & Perbandingan Utuh: Studio AU Klasik (`studio.austories.com` & `www.austories.com`) vs AltVerse

> **Sumber Data Hasil Scraping**:
> - **Web App Pembuat Panel (AU Studio)**: `https://studio.austories.com/` (Authenticated scraping via cookie `sb-ljsyloxlravevewlmiou-auth-token`, dekompilasi Webpack module `5068` Workspace/Dock/Inspector/Template/Export, `5950` Supabase DB Sync, `1691` 39-Skin Renderer, `2045`/`4048`/`606` Export/Overlay/Watermark Engine, serta ekstraksi penuh `/projects`, `/how-to`, `/whats-new`, `/tutorial`, `/moderation`, `/responsible-use`).
> - **Web App Publikasi & Pembaca (Creator Studio)**: `https://www.austories.com/studio` & `https://www.austories.com/how-to/`.
> - **Implementasi AltVerse Saat Ini**:
>   - Flutter Mobile Studio: [`frontend/lib/features/author/screens/classic_studio_screen.dart`](file:///c:/Users/zoan/Documents/development/test/altverse/frontend/lib/features/author/screens/classic_studio_screen.dart)
>   - Next.js Web Studio: [`web_app/app/author/episodes/[id]/classic-studio/page.tsx`](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/author/episodes/%5Bid%5D/classic-studio/page.tsx)
>   - Reader Mobile & Web: [`frontend/lib/features/reader/screens/reading_screen.dart`](file:///c:/Users/zoan/Documents/development/test/altverse/frontend/lib/features/reader/screens/reading_screen.dart) & [`web_app/app/read/[seriesId]/[episodeId]/page.tsx`](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/read/%5BseriesId%5D/%5BepisodeId%5D/page.tsx)

---

## BAGIAN 1: Cara Kerja Studio AU Klasik `austories.com` dari Hulu ke Hilir

### 1.1 Arsitektur Dua Aplikasi yang Terhubung Satu Akun (SSO)
Ekosistem `austories.com` membagi alur penulis menjadi **2 aplikasi web** yang berbagi satu akun login Supabase (`ljsyloxlravevewlmiou.supabase.co`, cookie domain `.austories.com`):

```mermaid
flowchart LR
    subgraph App1["1. studio.austories.com (AU Studio - Panel Maker)"]
        A1["Daftar Project & Limit Kuota"] --> A2["Cast Manager (Karakter Live-Linked)"]
        A2 --> A3["Outline (Folder Episode -> Grid Panel)"]
        A3 --> A4["Panel Editor (Canvas + Dock + Inspector)"]
        A4 --> A5["Export Engine (PNG/JPG/WebP 1x-3x / ZIP)"]
    end

    subgraph App2["2. www.austories.com/studio (Creator Studio - Publisher)"]
        B1["Set Pen Name & Tip Jar"] --> B2["Buat Series (Cover 3:4, Sinopsis, Rating 18+, Content Warnings)"]
        B2 --> B3["Buat Episode & Upload Gambar Hasil Export (Max 100 Panel)"]
        B3 --> B4[" Susun Urutan, Preview as Reader & Publish"]
        B4 --> B5["Analytics (Qualified Reads, Completion Rate)"]
    end

    A5 -- "Download PNG/ZIP lalu Upload Manual" --> B3
```

1. **`studio.austories.com` (AU Studio - Panel Maker)**:
   - Tempat penulis merancang panel gambar per adegan (chat, post medsos, narasi kertas, panggilan telepon, live stream, lockscreen, email/Teams).
   - Sebelum masuk ke `/projects`, penulis wajib menyetujui **Responsible Use Gate** (`studio_responsible_use_acceptances`, versi kebijakan `2026-09-04`: *"Create fiction. Never create harm."* - melarang pemalsuan bukti chat/transaksi dunia nyata, pencemaran nama baik, atau pelecehan).
   - **Kuota Akun (`studio_my_limits`)**:
     - **Free Tier**: `1 Project`, `10 Episode / project`, `50 Panel / episode`, `500 MB` penyimpanan gambar.
     - **Supporter Tier ("Angel Gift" min. ₱20 / ~$0.31)**: `+2 Project slot`, `50 Episode / project`, `50 Panel / episode`, `500 MB` penyimpanan.
2. **`www.austories.com/studio` (Creator Studio - Publishing Hub)**:
   - Tempat penulis membuat **Series**, mengatur **Rating Usia** (`General` vs `Mature 18+`) dan **Content Warnings** wajib (Graphic violence, Death, Sexual content, Self-harm, Abuse, Substance use, Strong language, Mental health), lalu mengunggah gambar-gambar panel hasil export dari `studio.austories.com` menjadi satu Episode utuh (hingga 100 panel per episode).

---

### 1.2 Skema Database & Konsep Kunci: "Live-Linked Cast" & "Reusable Templates"
Berdasarkan dekompilasi modul database `chunks_68_mod_5950.js`, `studio.austories.com` menyimpan 5 entitas utama di Supabase:

| Tabel Database | Kolom Utama | Fungsi Arsitektural |
| :--- | :--- | :--- |
| `studio_projects` | `id`, `title`, `updated_at` | Container proyek cerita di dalam AU Studio. |
| `studio_characters` | `project_id`, `key`, `display_name`, `full_name`, `avatar_url`, `handle`, `role_color`, `role_tag`, `verified`, `verified_tier` (`blue`/`gold`/`grey`), `is_protagonist`, `sort` | **Live Cast Roster**: Daftar tokoh yang terhubung langsung (*live-linked*) ke seluruh panel di semua episode dalam proyek tersebut. |
| `studio_episodes` | `id`, `project_id`, `idx`, `title` | Folder pengelompokan panel per bab/episode (`Episode 01`, `Episode 02`, dst.). |
| `studio_panels` | `id`, `episode_id`, `project_id`, `idx`, `doc_json`, `schema_version` | Dokumen JSON masing-masing panel (`ep01_001`, `ep01_002`, dst.) beserta seluruh pesan/post/setting di dalamnya. |
| `studio_panel_templates` | `id`, `project_id`, `name`, `source_template_id`, `doc_json`, `schema_version` | **Custom Reusable Templates**: Panel yang disimpan penulis sebagai template kustom proyek agar bisa dipakai berulang kali. |

#### 💡 Rahasia Utama #1: Live Cast Resolution (Bukan Copy-Paste Teks Manual)
- Di dalam `doc_json` milik `studio_panels`, sebuah bubble chat atau post medsos **hanya menyimpan ID karakter** (`characterId`, `authorId`, `headerCharacterId`, `selfId`).
- Nama tampilan, `@handle`, foto profil (yang bisa di-crop bulat dengan **zoom 100%–300% dan geser X/Y** langsung di modal Cast), warna role Discord (`role_color`), tag role (`role_tag`), dan centang biru/emas/abu-abu (`verified_tier`) **di-resolve secara live saat panel di-render**.
- **Dampaknya bagi penulis**: Jika di tengah cerita penulis mengganti foto profil atau username tokoh di tab **Cast**, **seluruh 500 panel di semua episode otomatis ikut berubah** tanpa perlu mengedit satu per satu!
- **Per-Panel Contact Nickname Override (`participantNameOverrides`)**: Bagaimana jika tokoh `"Jeno"` disimpan di kontak HP tokoh utama sebagai `"my hubby 🤍"` khusus di panel chat iMessage, tapi di panel X/Twitter tetap tampil dengan nama aslinya? `studio.austories.com` menyediakan fitur **Contact Nicknames (this panel only)** di dalam Panel Settings (mendukung emoji iOS), sehingga nama di header chat berubah khusus untuk panel itu tanpa merusak data master di Cast.

#### 💡 Rahasia Utama #2: Non-Destructive Skin Switching dalam Satu Keluarga Kategori
- Panel dikelompokkan ke dalam keluarga schema (`chat`, `corpo`, `notes`, `story-notes`, `post`, `profile`, `story`, `live`, `inbox`, `call`, `lockscreen`).
- Saat penulis mengganti style di dalam keluarga yang sama (misalnya dari **iMessage** ke **WhatsApp**, **Instagram DM**, atau **Discord**), **seluruh daftar pesan, pengirim, foto, dan timestamp tetap utuh** - hanya *skin* visualnya yang berubah!

---

### 1.3 Bedah Lengkap 11 Kategori & 39 Style Panel di `studio.austories.com`
Berdasarkan ekstraksi katalog template (`eO` pada `chunks_68_mod_5068.js`) dan mesin renderer (`function lO` pada `chunks_593_mod_1691.js`), berikut adalah seluruh **11 kategori dan 39 style panel** yang tersedia bagi penulis:

#### 1. Kategori **Chat** (`9 Style` - Lebar `390px`)
1. **Messages (`skin: "bubble"`)**: iMessage iOS (mendukung 3 sub-style: `Classic`, `Discontinued style / iOS 26`, dan `Latest iOS Glass`).
2. **Messages Glass (`skin: "bubble", bubbleStyle: "glass"`)**: Shortcut langsung ke tampilan **iOS Liquid Glass terbaru** dengan kontrol detail:
   - *Refraction* (`100%–160%`), *Magnifier zoom* (`100%–160%`), *White tint*, *Highlight*, *Sender bubble opacity*, *Receiver bubble opacity*, *Gradient blur header*, serta wallpaper obrolan kustom + kontrol *Wallpaper blur* & *Dim*.
3. **Messenger (`skin: "ping"`)**: Facebook Messenger (bubble membulat, tema warna aksen ungu/biru).
4. **Discord (`skin: "hall"`)**: Discord channel chat (otomatis menampilkan `role_color` pada nama dan chip `role_tag` dari Cast, nama channel `#general`, serta *Unread divider pill*).
5. **Instagram DM (`skin: "gram"`)**: Instagram Direct Message (mendukung tema warna/monokrom dan custom chat wallpaper).
6. **TikTok DM (`skin: "clipChat"`)**: TikTok Direct Message (indikator *Streak* 🔥 beserta angkanya, *Contact Note* di atas chat, dan kartu *Shared TikTok Post* di dalam bubble).
7. **WhatsApp (`skin: "waChat"`)**: WhatsApp iOS (jam di dalam sudut bubble, centang pengiriman Abu-abu/Biru, banner enkripsi end-to-end, status kontak di header, kartu dokumen/file, wallpaper khusus).
8. **Viber (`skin: "vibeChat"`)**: Viber iOS (bubble terkirim biru muda, aksen kontrol ungu, kartu file).
9. **Creative Chat (`skin: "creativeChat"`)**: Kolase Foto Estetik + Overlay Chat:
   - Latar belakang berisi **2, 4, atau 6 foto** (baris atau grid) dengan pengaturan fokus crop X/Y per foto dan *color tint overlay*.
   - Di atas kolase foto terdapat kartu chat iMessage (mode `Transparent` tanpa background/header/input bar atau mode `Card` penuh) yang bisa diposisikan di `Top`, `Middle`, atau `Bottom` dengan lebar `Small`, `Medium`, atau `Wide`.

**Fitur Pesan Lengkap di Semua Panel Chat**:
- **Direct Chat vs Group Chat**: Mode grup menampilkan nama pengirim di atas setiap bubble yang diterima, serta header grup yang bisa memakai foto kustom atau kolase 3 avatar anggota.
- **You are (the sent side)**: Memilih siapa tokoh pemilik HP (yang pesannya tampil di sisi kanan).
- **Tipografi Pesan**: Berat teks per pesan (`Regular`, `Semibold`, `Bold`, `Italic`), ukuran teks panel (`Small`, `Standard`, `Large`), otomatis mewarnai `@mention` dengan warna biru, serta kustomisasi warna bubble kanan/kiri & warna teks kanan/kiri secara terpisah.
- **Lampiran Kaya (Rich Attachments)**:
  - **Multi-Photo Message**: Hingga 6 foto dalam satu pesan.
  - **Voice Message**: Bubble pesan suara lengkap dengan durasi (`0:14`) dan slider *waveform progress*.
  - **Visual File Card**: Kartu lampiran file (`Client_Presentation.pdf`, label tipe `PDF`/`DOCX`/`ZIP`, ukuran `2.4 MB`).
- **Interaksi & Status Pesan**:
  - **Time Separator**: Pemisah waktu di tengah obrolan (`Today 9:41 AM`, `Yesterday`, `2 hours later`) yang disisipkan tepat sebelum pesan tertentu.
  - **Reply / Quote**: Balasan ke pesan sebelumnya (dengan garis lengkung khas iMessage atau kotak kutipan) **ATAU** balasan terhadap **Instagram Story / Instagram Note** di bagian atas bubble.
  - **Reactions / Tapbacks**: Tapback khas iMessage atau barisan emoji reaksi kustom beserta jumlahnya.
  - **Edited & Unsent**: Label `Edited` pada pesan atau pemberitahuan `[Character] unsent a message`.
  - **Delivery & Read Receipt**: Status `Delivered` atau `Read 9:42 AM` di bawah pesan terakhir.
  - **Call & Group Events**: Kartu event di tengah chat (`Audio/Video call ended · 12m 04s`, `Call declined`, `Missed call`, `Member left the group`, `Member removed`).
  - **Bottom Composer State**: Indikator `Character is typing...` (titik tiga), **Unsent draft text** (teks yang baru diketik di kotak bawah tapi belum dikirim - sangat populer untuk adegan galau di AU!), dan banner `You blocked this account`.
  - **Viewport Mode**: `Full conversation` (tinggi gambar mengikuti seluruh panjang chat) vs `Scrollable` (tinggi gambar dikunci seukuran layar HP dan bisa di-scroll ke posisi mana pun sebelum di-export).

#### 2. Kategori **Corpo / Kantor** (`2 Style` - Mendukung Mode `Mobile 390px` & `Desktop 960px`)
10. **Email (`skin: "email"`)**: Thread email bergaya Gmail (Subject, label Inbox, daftar balasan beruntun yang bisa di-*collapse* ke kutipan 1 baris atau di-*expand* penuh, pilih Sender/Recipient/Cc dari Cast, bintang, dan kartu lampiran dokumen).
11. **Work Chat (`skin: "workChat"`)**: Obrolan kantor bergaya Microsoft Teams (sidebar daftar kontak di mode Desktop `960px`, badge status kehadiran `Available` hijau / `Busy` merah / `Away` kuning / `Offline`, pemisah hari, kartu lampiran file).

#### 3. Kategori **Narration / Kertas Narasi** (`7 Style` - `skin: "notes"`, Lebar `390px`)
12. **Notes (`notepad`)**: Catatan putih bersih bergaya aplikasi Notes.
13. **Sticky Note (`sticky`)**: Memo kuning hangat dengan bayangan halus.
14. **Scene Card (`narration`)**: Kartu narasi sinematik dengan header meta (lokasi/waktu/judul bab).
15. **Creative (`blank`)**: Halaman kanvas bebas (*full-bleed*) tanpa garis tepi, mendukung warna kertas kustom atau foto latar penuh + *tint overlay* transparan.
16. **Ruled Paper (`ruled`)**: Tekstur kertas buku tulis bergaris asli (`/paper/ruled-paper.webp`).
17. **Kraft Paper (`kraft`)**: Tekstur kertas cokelat vintage (`/paper/kraft-paper.webp`).
18. **Crumpled Paper (`crumpled`)**: Tekstur kertas putih kusut (`/paper/crumpled-paper.webp`).
- **Fitur Editor Narasi (`function as`)**: Editor WYSIWYG berbasis blok (`Paragraph Block` + `Photo Block` yang bisa disusun selang-seling). Mendukung seleksi teks untuk **Bold**, **Italic**, **Underline**, **Text Color**, **Stabilo Highlight** (`Yellow`, `Green`, `Pink`, `Blue`), pilihan font (`Sans`, `Serif`, `Typewriter`), perataan (`Left`, `Center`, `Right`), dan ukuran (`S`, `M`, `L`, `XL`).

#### 4. Kategori **Story Notes** (`2 Style` - Lebar `390px`)
19. **Instagram Note (`skin: "gramNote"`)**:
    - Mode **Notes Strip**: Barisan avatar karakter dengan gelembung pemikiran di atasnya.
    - Mode **Reply to a Note (Bottom Sheet)**: Tampilan saat pembaca mengetuk satu Note untuk membalasnya - lengkap dengan gelembung berekor titik-titik, pilihan warna gelembung, baris lagu (`🎵 Song - Artist`), lokasi, timestamp, opsi `"See translation"`, input balasan, dan keyboard iOS di bawah.
20. **Messenger Note (`skin: "pingNote"`)**: Barisan catatan pendek bergaya Facebook Messenger.

#### 5. Kategori **Posts / Feed Medsos** (`4 Style` - Lebar `390px`)
21. **X / Twitter (`skin: "bluebird"`)**:
    - Otomatis mewarnai `#hashtag` dan `@mention` menjadi biru.
    - Grid multi-foto (hingga 4 foto), **Quote Post / Retweet dengan kutipan** (mendukung foto di dalam post yang dikutip), ikon gembok **Private Account**, metrik Views/Reposts/Quotes/Likes/Bookmarks.
    - **Threaded Replies**: Balasan bisa membalas post utama **ATAU** terhubung dengan garis vertikal ke balasan sebelumnya (percakapan bersarang), mendukung foto di dalam balasan, serta mode tampilan **`Post + replies`** vs **`Replies only`** (hanya menampilkan potongan komentar untuk panel lanjutan).
22. **Facebook (`skin: "wall"`)**:
    - Pemilih audiens (`Public`, `Friends`, `Only me`), koin reaksi (`Like`, `Love`, `Care`, `Haha`, `Wow`, `Sad`, `Angry`) baik di post utama maupun di setiap komentar, kartu *Shared Post*, serta mode `Post + comments` vs `Comments only`.
23. **Instagram Post (`skin: "gramPost"`)**:
    - **Multi-Photo Carousel** (indicator titik slide di bawah foto, pemilih slide aktif yang sedang ditampilkan), baris lagu di bawah nama lokasi, label **`Liked by [Character] and others`** dengan avatar kecil dari Cast, status ikon Heart (merah/kosong) dan Bookmark, serta daftar komentar.
24. **TikTok Post (`skin: "clipPost"`)**:
    - Mode **`Your own post`** (tampilan kreator dengan bar analitik bawah) vs **`Someone else's post`** (tampilan penonton), foto/still video vertikal, judul & caption, marquee lagu berputar, serta tombol Likes/Comments/Bookmarks/Shares di sisi kanan.

#### 6. Kategori **Profiles / Profil Medsos** (`4 Style` - Lebar `390px`)
25. **X Profile (`skin: "bluebirdProfile"`)**: Banner header, avatar, nama, `@handle`, centang biru/emas/abu-abu, bio, lokasi, tautan, tanggal bergabung, jumlah Following/Followers, dan daftar post di profil.
26. **Facebook Profile (`skin: "wallProfile"`)**: Cover photo, foto profil, bio singkat, detail kota/pekerjaan/kampus, daftar teman, dan kiriman dinding.
27. **Instagram Profile (`skin: "gramFeed"`)**: Avatar, pronouns (`she/her`), bio, tautan, **lagu profil (toggleable)**, status tombol aksi (`Follow`, `Follow back`, `Following`, `Requested`), hingga **5 Story Highlights** (bisa diurutkan), grid foto **3x3 hingga 9 foto** (bisa diurutkan), atau mode **Private Account** (`This account is private`).
28. **TikTok Profile (`skin: "clipProfile"`)**: Avatar, gelembung Note di atas avatar, jumlah Following / Followers / Likes, bio, dan grid video 3 kolom dengan badge **`Pinned`** serta angka jumlah tayangan (`1.2M`) per kartu.

#### 7. Kategori **Stories & Story Views** (`5 Style` - Lebar `390px`)
29. **Instagram Story (`skin: "gramStory"`)**:
    - Foto layar penuh dengan **teks stiker yang bisa digeser (drag-and-drop) langsung di kanvas**, pilihan font/ukuran/warna/background teks.
    - **Oversized Emoji Sticker**: Emoji ukuran besar (`60px`, `100px`, `160px`) yang bisa digeser untuk menutupi wajah atau menghias foto.
    - Badge hijau **Close Friends ★**.
    - **Draggable Music Card**: Kartu lagu dengan sampul album atau animasi *waveform* yang bisa digeser di kanvas.
    - **Story Comments**: Pratinjau komentar mengambang di bawah atau lembar komentar terbuka.
30. **Facebook Story (`skin: "wallStory"`)**: Story layar penuh dengan deretan tombol reaksi cepat di bagian bawah.
31. **BeReal / Dual Camera (`skin: "dualStory"`)**: Foto kamera belakang layar penuh + foto selfie kamera depan di sudut (bisa dipindah ke 4 sudut, 3 ukuran, tombol **Swap front/back photo**, dan label lokasi/waktu di bawah).
32. **Instagram Story Views (`skin: "gramStoryViews"`)**: Daftar siapa saja karakter Cast yang sudah melihat Story, lengkap dengan jumlah penonton, badge Close Friends, dan ikon hati merah bagi penonton yang menyukai Story.
33. **Messenger Story Views (`skin: "pingStoryViews"`)**: Daftar penonton Story Messenger dengan hingga 3 emoji reaksi per penonton.

#### 8. Kategori **Live Stream** (`2 Style` - Lebar `390px`)
34. **TikTok Live (`skin: "clipLive"`)**:
    - Mode **Solo Host** (1 foto penuh) atau **Host + Guest Co-Host** (layar terbelah dua / *split screen*).
    - Badge **Top Viewers**, banner **Tournament / PK Match** & **Event**, bar progres **Live Goal**, kartu **Gift Overlay** (mawar, mikrofon, dll. beserta jumlah kombo `x99`), serta aliran komentar real-time dengan tipe baris (`Comment`, `Pinned comment`, `Joined`, `Shared the LIVE`) dan efek *fade* pada komentar teratas.
35. **Instagram Live (`skin: "gramLive"`)**: Siaran langsung IG dengan jumlah penonton, aliran komentar transparan di bawah, dan gelembung hati melayang.

#### 9. Kategori **Inbox / Daftar Pesan** (`4 Style` - Lebar `390px`)
36. **Messages Inbox (`skin: "bubbleInbox"`)**: Daftar obrolan masuk iMessage (titik biru belum dibaca, cuplikan pesan, waktu).
37. **Instagram Inbox (`skin: "gramInbox"`)**: Daftar DM Instagram lengkap dengan cincin Story (gradasi atau hijau Close Friends) pada avatar dan ikon kamera.
38. **Messenger Inbox (`skin: "pingInbox"`)**: Daftar obrolan Messenger dengan indikator aktif/panggilan.
39. **TikTok Inbox (`skin: "clipInbox"`)**: Daftar kotak masuk TikTok lengkap dengan baris Story/Note di bagian atas, baris notifikasi aktivitas (`New followers`, `Activities`), indikator *Streak* 🔥, badge jumlah pesan belum dibaca, dan baris obrolan grup.

#### 10. Kategori **Calls / Panggilan Suara & Video** (`2 Style` - Lebar `390px` & `1280px`)
40. **iOS Call (`skin: "call"`)**:
    - Mode **Audio Call** vs **Video Call / FaceTime** (dengan foto latar video & PIP selfie).
    - Status panggilan: `Incoming` (bisa pilih **Accept/Decline Buttons** atau **Slide to Answer**), `Outgoing (calling...)`, `Connected (04:12)`, `Call Ended / Declined / Failed`.
    - **Group FaceTime**: Grid hingga **6 partisipan** dari Cast, masing-masing bisa menampilkan foto video atau avatar dengan highlight pembicara aktif.
41. **Discord Channel Call (`skin: "hallCall"`)**:
    - Mendukung mode **Desktop (`1280px` widescreen)** maupun **Phone (`390px`)**.
    - Grid hingga 6 kartu peserta di voice channel dengan garis tepi hijau saat berbicara (*speaking ring*) serta ikon `Muted`, `Deafened`, atau `Screen sharing`.

#### 11. Kategori **Lockscreen** (`1 Style` - Lebar `390px`)
42. **iOS Lockscreen (`skin: "lockscreen"`)**:
    - Wallpaper foto kustom atau warna solid.
    - Kustomisasi Jam iOS: **4 gaya font jam** (`Classic thin`, `Bold`, `Serif`, `Mono`), **3 ukuran jam**, warna jam & tanggal kustom.
    - **Stacked Glass Notifications**: Tumpukan notifikasi kaca transparan dari aplikasi (`X`, `Instagram`, `Messages`, `WhatsApp`, dll.) atau pesan langsung dari karakter Cast, lengkap dengan opsi kartu **`Keep / Turn off notifications`** di bawahnya.
    - **Lockscreen Music Player**: Widget pemutar musik iOS lengkap dengan sampul album, judul lagu, artis, bar durasi, dan tombol Play/Pause.

#### 🔔 Fitur Lintas-Panel: Universal Top Notification Banner (`notificationBanner`)
Hampir di semua panel (`Chat`, `Post`, `Profile`, `Story`, `Story Views`, `Inbox`), penulis bisa menyalakan toggle **Top Notification Banner**:
- Menampilkan pop-up notifikasi masuk di bagian atas layar (ukuran `Standard` atau `Small`, opasitas kaca bisa diatur) baik dari aplikasi maupun dari karakter Cast (misal: saat tokoh sedang membuka post Instagram mantan, tiba-tiba muncul banner iMessage di atas layar dari sahabatnya!).

---

### 1.4 Alur Kerja Workspace 3-Zona & Kebiasaan Penulis ("Duplicate-First Workflow")
Di `studio.austories.com`, halaman editor dirancang agar penulis tidak pusing berpindah-pindah halaman:

```
+--------------------------------------------------------------------------------------------------+
| [<- Outline]  ep01_003 (3/12) [<] [>] [+]   Saved   [Save as template] [Duplicate] [Settings] [Export] |
+--------+-----------------------------------------------------------+-----------------------------+
| RAIL   |                  CENTER LIVE CANVAS                       |      RIGHT INSPECTOR        |
|        |                                                           |                             |
| Panel  |              +-----------------------------+              |  Mode 1: PANEL SETTINGS     |
| Outline|              |  9:41                  5G []|              |  - Skin switcher (sekeluarga)|
| Cast   |              |  <  Minji >                 |              |  - Theme (Light / Dark)     |
| Feedbck|              |-----------------------------|              |  - Direct vs Group          |
| You    |              |  [Bubble pesan bisa diklik] |              |  - Contact Nickname Override|
| Help   |              |  [Stiker bisa di-drag]      |              |  - Top Notification Banner  |
|        |              +-----------------------------+              |                             |
|        |                                                           |  Mode 2: MESSAGE SETTINGS   |
|        |  +-----------------------------------------------------+  |  (Saat bubble diklik)       |
|        |  | QUICK COMPOSER DOCK (au-dock)                       |  |  - Edit teks / waktu        |
|        |  | [As: Minji v] [Reorder] [+Event] [Foto] [Mic] [😊]  |  |  - Tapback / Reaction       |
|        |  | [Ketik pesan baru...                    ] [Send]    |  |  - Reply to message / Note  |
|        |  +-----------------------------------------------------+  |  - Edited / Unsent / Read   |
+--------+-----------------------------------------------------------+-----------------------------+
```

1. **Duplicate-First Workflow**:
   - Dalam menulis AU Klasik, 1 adegan percakapan biasanya dipecah menjadi beberapa panel berurutan (panel 1: 3 chat pertama, panel 2: muncul balasan baru + notifikasi atas, dst.).
   - Tombol **`Duplicate panel`** di bar atas menduplikasi panel saat ini tepat di sebelahnya (`ep01_003` -> `ep01_004`) sehingga penulis cukup menambah 1–2 bubble baru atau menggeser posisi scroll tanpa membuat ulang dari nol.
2. **Pemisahan Tegas: `Bottom Composer Dock` vs `Panel Settings` vs `Message Settings`**:
   - **Bottom Dock (`au-dock`)**: Fokus untuk *mengetik cepat* seperti mengirim chat sungguhan (pilih pengirim, ketik pesan, sisipkan emoji iOS dari **Built-in iOS Emoji Picker** dengan pencarian kata kunci Bahasa Inggris/Indonesia/Tagalog, upload foto/voice note, buka modal **Reorder Messages**, serta tombol **Undo / Redo**).
   - **Panel Settings (Ikon Gear)**: Mengatur seluruh bingkai HP (ganti skin sekeluarga, tema terang/gelap, jam status bar, nickname kontak khusus panel ini, banner notifikasi atas).
   - **Message Settings (Klik Bubble di Kanvas)**: Mengedit satu pesan spesifik (tambah reaksi, jadikan balasan/reply, tambah pemisah waktu di atasnya, tandai `Edited` / `Unsent`, atau hapus).
3. **Outline Grid View (`Outline` Tab)**:
   - Menampilkan seluruh panel dalam satu Episode sebagai grid thumbnail live.
   - Penulis bisa **drag-and-drop** urutan panel, menekan tombol **`+` di sela-sela dua panel** untuk menyisipkan adegan baru di tengah cerita, memilih banyak panel sekaligus (*multi-select*) untuk **Bulk Export** atau **Bulk Delete**, serta memindahkan panel ke episode lain (`Move to Episode...`).
4. **Export Engine & Visual Overlays (`function a0` & `chunks_45_mod_2045.js`)**:
   - **Format & Resolusi**: `PNG`, `JPG`, `WEBP` pada skala `1x`, `2x`, atau `3x` (jernih untuk zoom di X/Twitter dan layar Retina).
   - **Scope**: Export `This panel`, `Whole episode (ZIP)`, atau `Selected panels (ZIP)` (atau `Save to Photos` via Web Share API di iOS).
   - **Framing**: Rasio aspek (`Original`, `3:4`, `4:5`, `1:1`, `9:16`), warna background luar, padding (`0px–48px`), bayangan (`Shadow`), dan sudut membulat (`Rounded corners`).
   - **Visual Effect Overlays**:
     - `Film`: Efek butiran film tua (*procedural film grain*), vignette gelap di tepi, dan goresan halus.
     - `Flashback`: Filter warna sepia hangat (`#f3e6ce`) untuk menandai adegan masa lalu!
     - `Color tint` & `Custom Overlay Image` dengan slider opasitas.
   - **Draggable Watermark**: Teks watermark penulis (`Sans`, `Serif`, `Mono`, `Cursive`) yang bisa **di-drag langsung posisinya di atas preview** dan otomatis diterapkan di posisi yang sama untuk seluruh panel dalam satu batch export.

---

### 1.5 Pengalaman Publikasi & Pembaca di `www.austories.com`
1. **Per-Panel Interaction Bar (Fitur Unggulan Reader)**:
   - Di halaman baca `www.austories.com`, setiap gambar panel ditampilkan utuh tanpa terpotong (*uncropped vertical stream*).
   - Tepat di bawah **setiap gambar panel individual**, terdapat bar aksi mini:
     - **Bookmark Panel**: Menyimpan satu panel spesifik yang ikonik/bikin baper.
     - **Share Panel**: Membagikan tautan langsung ke panel tersebut.
     - **Comment on Panel**: Pembaca bisa berkomentar tepat di panel ke-17 tempat *plot twist* terjadi (seperti komentar per paragraf di Wattpad, tapi untuk panel gambar AU!).
2. **Qualified Reads Analytics & Tip Jar**:
   - Dashboard penulis membedakan antara **Total Opens** (sekadar klik buka) dan **Qualified Reads** (pembaca yang benar-benar berhenti membaca dan melakukan scroll), ditambah **Completion Rate** (% pembaca yang sampai ke panel terakhir) dan tombol **Tip Jar** (Ko-fi, GCash, PayPal, Saweria/Trakteer).

---

## BAGIAN 2: Perbandingan Head-to-Head (`austories.com` vs `AltVerse` Saat Ini)

Mari kita bandingkan secara objektif antara ekosistem `studio.austories.com` + `www.austories.com` dengan implementasi **AltVerse AU Klasik Studio** saat ini di [`classic_studio_screen.dart`](file:///c:/Users/zoan/Documents/development/test/altverse/frontend/lib/features/author/screens/classic_studio_screen.dart) (Flutter) dan [`classic-studio/page.tsx`](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/author/episodes/%5Bid%5D/classic-studio/page.tsx) (Next.js):

| Dimensi Fitur | `studio.austories.com` + `www.austories.com` | `AltVerse` Saat Ini (Web & Flutter) | Siapa Lebih Unggul Saat Ini? |
| :--- | :--- | :--- | :--- |
| **1. Alur Publikasi ke Aplikasi Baca** | **Terpisah 2 Web (Manual)**: Penulis harus Export PNG/ZIP dari `studio.austories.com`, lalu buka `www.austories.com/studio` dan **upload ulang gambar satu per satu** ke dalam Episode. | **Terintegrasi Langsung (Unified)**: Editor berada langsung di dalam Episode (`/author/episodes/[id]/classic-studio`). Klik **Simpan / Publish** langsung merender panel ke Cloudflare R2 dan menyimpannya ke database episode tanpa download-upload manual! | 🏆 **AltVerse** (Secara arsitektur jauh lebih praktis karena satu pintu). |
| **2. Manajemen Karakter (Cast System)** | **Live-Linked Cast Roster**: Karakter punya `@handle`, foto profil (dengan crop & zoom), warna role Discord, centang biru/emas/abu-abu. Edit 1x di Cast otomatis mengubah seluruh panel di semua episode + mendukung *Per-Panel Contact Nickname Override*. | **Daftar Karakter Sederhana**: Di Web hanya menyimpan `id, name, avatarColor` (belum ada foto avatar karakter yang bisa di-crop, `@handle`, verified tier, role color, atau nickname override per panel). Di sosial media post, nama & handle masih diketik manual per panel. | 🏆 **`austories.com`** (Jauh lebih matang dan menghemat waktu penulis). |
| **3. Jumlah Kategori & Variasi Skin Panel** | **11 Kategori / 39 Style**: Chat (9 style termasuk iOS 26 Liquid Glass, TikTok DM, Discord, Creative Collage), Corpo (Gmail & Teams Mobile/Desktop), Narration (7 tekstur kertas + WYSIWYG), Story Notes (IG/Messenger Note + Reply sheet), Posts (X, FB, IG Carousel, TikTok), Profiles (4 platform), Stories & Story Views (IG, FB, BeReal, Views list), Live (TikTok/IG Live), Inbox (4 platform), Calls (iOS Audio/Video/Group FaceTime & Discord Call), Lockscreen (Jam iOS + Notif + Music Player). | **5 Mode Dasar**: `Social Post` (Twitter/X, Instagram, Web Browser), `Chat Bubble` (WhatsApp, iMessage, LINE), `Narration` (Dark, Light, Paper, Novel), `Phone Call` (1 tampilan panggilan standar), dan `Upload Image`. | 🏆 **`austories.com`** (Kelengkapan skin medsos & situasi cerita jauh lebih kaya). |
| **4. Non-Destructive Skin Switching** | **Ya**: Mengubah style chat dari iMessage ke WhatsApp/Discord/IG DM mempertahankan seluruh isi percakapan. | **Sebagian**: Di mode Chat (`whatsapp`/`imessage`/`line`) dan Narration (`dark`/`light`/`paper`) sudah mempertahankan isi, namun untuk Post/Profile/Story/Inbox belum memiliki skema lintas-platform yang setara. | 🏆 **`austories.com`** |
| **5. Kedalaman Fitur Chat Bubble** | Mendukung Direct & Group Chat, Voice Note waveform, File Card (`PDF/DOCX`), Multi-foto (6), Time Separator di sela pesan, Reply ke pesan/Story/Note, Reactions/Tapbacks, `Edited`, `Unsent message`, `Read receipt`, `Character typing...`, `Unsent draft di kotak input`, `Blocked banner`, dan mode `Scrollable` vs `Full conversation`. | Hanya mendukung teks, pengirim, waktu, `isMe` (kanan/kiri), dan status centang dasar (`sent`/`delivered`/`read`). Belum ada Reply, Reaction, Voice Note, Foto di dalam chat, Typing indicator, Unsent draft, atau Group Chat. | 🏆 **`austories.com`** |
| **6. Kedalaman Fitur Post Medsos (X/IG/TikTok)** | Mendukung **Threaded Replies** (balasan bersarang di bawah tweet lengkap dengan foto & garis thread), **Quote Post / Retweet**, mode **`Replies only`**, multi-foto grid/carousel, otomatisasi warna biru `#hashtag` & `@mention`, serta link langsung ke Cast. | Hanya 1 post tunggal (nama, handle, body, 1 foto opsional, angka likes/retweets/comments statis). Belum bisa menambahkan daftar balasan/komentar netizen atau Quote Tweet di bawah post dalam panel yang sama. | 🏆 **`austories.com`** |
| **7. Universal Top Notification Banner** | **Ada**: Bisa menyalakan pop-up notifikasi chat/aplikasi masuk di bagian atas panel apa pun (Chat, Post, Story, Profile, Inbox). | **Belum Ada**: Tidak bisa menampilkan banner notifikasi masuk di atas panel post/chat. | 🏆 **`austories.com`** |
| **8. Alur Kerja Editor & Storyboard (Outline)** | Punya **Duplicate Panel**, **Insert Panel After (`+` di sela panel)**, **Save as Reusable Project Template**, **Quick Composer Dock** di bawah kanvas, **Built-in iOS Emoji Picker**, **Undo/Redo**, dan **Outline Grid** untuk kelola banyak panel. | Strip panel vertikal di kiri + kanvas tengah + form di kanan. Sudah bisa tambah, hapus, dan geser urutan naik/turun, tetapi **belum ada tombol Duplicate Panel**, belum ada Insert di tengah, belum ada Reusable Template, dan belum ada Undo/Redo. | 🏆 **`austories.com`** |
| **9. Efek Visual (Flashback / Film) & Export Mandiri** | Mendukung efek **Flashback (Sepia)**, **Film Grain & Vignette**, rasio bingkai (`Original`, `3:4`, `4:5`, `9:16`), **Draggable Watermark**, dan Export `PNG/JPG/WebP` (`1x–3x`) atau `.zip` untuk materi promosi penulis di X/TikTok. | Hanya merender gambar standar (`pixelRatio: 2.0`) untuk di-upload ke server saat klik Simpan. Penulis belum bisa mengatur efek Flashback/Film, watermark, atau men-download ZIP panel untuk promosi di X/TikTok. | 🏆 **`austories.com`** |
| **10. Pengalaman Baca (Reader UX)** | Gambar tampil utuh (*uncropped*) + **Per-Panel Action Bar** (pembaca bisa **Comment**, **Bookmark**, dan **Share** pada satu panel spesifik!), indikator progres baca, Age Gate 18+ & Content Warnings. | Di Web (`aspect-[9/16] bg-neutral-900`) dan Mobile sudah mendukung scroll vertikal/swipe & komentar per episode, namun **belum ada komentar/bookmark per-panel individual** dan rasio bingkai di Web masih memaksa kotak `9:16` pada beberapa tampilan. | 🏆 **`austories.com`** |

### Kesimpulan Evaluasi: Mana yang Lebih Bagus Alurnya?
1. **Untuk Pembuatan Panel & Kelengkapan Visual (`Creation Workflow`)**: **`studio.austories.com` saat ini jauh lebih lengkap dan matang.** Mereka sangat memahami kebiasaan penulis AU di X/Twitter dan TikTok: butuh *Live Cast* agar tidak mengetik ulang nama/foto berulang kali, butuh tombol *Duplicate Panel* untuk membuat *beat* percakapan bertahap, butuh *Threaded Replies* & *Quote Tweet* di panel X, butuh *Top Notification Banner*, dan butuh efek *Flashback*.
2. **Untuk Integrasi Publikasi (`Publishing Workflow`)**: **Arsitektur `AltVerse` jauh lebih unggul secara fundamental.** Kelemahan terbesar `austories.com` adalah terpisahnya `studio.austories.com` dan `www.austories.com/studio`, yang memaksa penulis men-download puluhan file PNG/ZIP ke HP/laptop lalu meng-uploadnya lagi secara manual. Di **AltVerse**, penulis membuat panel langsung di dalam Episode dan langsung mempublikasikannya dalam satu klik - **sekaligus** kita bisa menambahkan opsi Export PNG/ZIP jika penulis ingin membagikan *teaser* ke X/TikTok!

---

## BAGIAN 3: Blueprint Pengembangan Studio AU Klasik AltVerse (Agar Lebih Bagus & Lengkap dari Mereka)

Agar **AltVerse AU Klasik Studio** (baik di Web Next.js maupun Mobile Flutter) melampaui `studio.austories.com` sekaligus mempertahankan keunggulan *One-Click Direct Publish* milik kita, berikut adalah rancangan arsitektur dan daftar fitur yang harus kita terapkan:

```mermaid
flowchart TD
    subgraph AltVerse_Unified["Ekosistem Terpadu AltVerse AU Klasik (Target Blueprint)"]
        C1["Series Cast Roster (Database + Live Sync)"] --> C2["Episode Outline & Storyboard Grid"]
        C2 --> C3["3-Zone Studio Editor (Canvas + Quick Dock + Dual Inspector)"]
        C3 --> C4["One-Click Sync & Publish ke Episode (Cloudflare R2 + DB)"]
        C3 --> C5["Promo Export Sheet (PNG/WebP 2x-3x, ZIP, Watermark, Flashback Overlay)"]
        C4 --> C6["Uncropped Vertical Reader + Per-Panel Comment & Bookmark Bar"]
    end
```

### Fase 1 (P0): Fondasi Alur Kerja Penulis & Live-Linked Series Cast
1. **Upgrade `Cast Roster` Menjadi Live-Linked per Series (Bukan Sekadar State Lokal)**:
   - Setiap tokoh di Cast memiliki: `id`, `displayName` (nama tampilan), `fullName`, `handle` (`@username`), `avatarUrl` (dengan modal crop bulat + zoom), `verifiedTier` (`none` | `blue` | `gold` | `grey`), `roleColor` & `roleTag` (untuk Discord), serta `isProtagonist` (default sisi kanan di chat).
   - Simpan data di dalam JSON panel menggunakan `characterId`. Saat panel dirender, ambil nama, `@handle`, dan foto langsung dari `Series Cast`. Jika penulis mengubah foto atau nama tokoh di Cast, seluruh panel di episode otomatis ter-update!
   - Tambahkan opsi **Contact Nickname Override (Khusus Panel Ini)** di pengaturan panel chat (misal: tokoh `"Jaehyun"` tampil sebagai `"Kak Jae 🍑"` di header WhatsApp/iMessage panel tersebut).
2. **Tambahkan `Duplicate Panel`, `Insert Panel After`, `Undo/Redo`, & `Reusable Templates`**:
   - **Tombol `Duplicate Panel` (`Ctrl+D`)**: Menduplikasi panel yang sedang aktif tepat di bawah/sebelahnya agar penulis bisa membuat kelanjutan chat (beat berikutnya) dalam 1 detik.
   - **Tombol `+ Sisipkan Panel di Sini`**: Di sela-sela kartu pada daftar urutan panel sebelah kiri (dan di mode **Outline Grid View**), sediakan tombol `+` untuk menyisipkan panel baru tepat di tengah adegan.
   - **History `Undo / Redo` (`Ctrl+Z` / `Ctrl+Y`)** dan fitur **Simpan sebagai Template Proyek** (`Save as Template`).
3. **Pisahkan UI Editor Menjadi 3 Zona Ergonomis**:
   - **Zona 1 (Kiri)**: Daftar Panel / Toggle ke **Outline Grid View** + Tab **Cast Manager**.
   - **Zona 2 (Tengah)**: **Live Interactive Canvas** (klik bubble untuk memilih, drag stiker di Story) + **Quick Composer Dock** di bawah kanvas (pilih pengirim dari Cast, ketik pesan cepat + tombol Enter untuk kirim, sisipkan foto/voice note/event, tombol iOS Emoji Picker).
   - **Zona 3 (Kanan)**: **Dual-Mode Inspector** yang terpisah rapi antara:
     - **Tab Pengaturan Panel (Frame)**: Ganti skin sekeluarga tanpa hapus isi, tema Light/Dark, Direct vs Group Chat, jam & baterai status bar iOS terbaru, mode `Full Height` vs `Scrollable Viewport`, efek visual (`Normal` / `Flashback Sepia` / `Film Grain`), dan **Top Notification Banner**.
     - **Tab Pengaturan Item/Pesan (Saat Bubble/Reply Diklik)**: Edit teks, waktu, jadikan *Reply/Quote* ke pesan sebelumnya, tambah *Reaction/Tapback*, sisipkan *Time Separator* di atas pesan, tandai *Edited* / *Unsent*, atau atur *Read Receipt*.

### Fase 2 (P1): Perluasan Katalog Kategori & Skin Panel (Standar iOS Terbaru)
Perluas katalog panel AltVerse dari 5 mode dasar menjadi **10+ Kategori Lengkap dengan Skin Modern**:
1. **Chat (`chat`)**:
   - **iMessage (iOS 18 / iOS 26 Liquid Glass)**, **WhatsApp iOS**, **Instagram DM**, **LINE**, **Discord Channel**, dan **TikTok DM** (dengan indikator Streak 🔥), serta **Creative Photo Collage Chat** (kolase 2/4/6 foto + overlay chat transparan).
   - Lengkapi fitur pesan: **Group Chat**, **Reply bubble**, **Reaction pill**, **Voice Note waveform**, **File Card (`PDF`)**, **Photo bubble**, **Time/Date divider**, **Call ended/missed event**, **Typing indicator (`...`)**, dan **Unsent draft text di kotak input bawah**.
2. **Social Post (`post`)**:
   - **X / Twitter** (lengkap dengan **Quote Post / Retweet**, **Threaded Replies / Komentar Netizen bersarang** di bawah post utama, mode `Post + Replies` vs `Replies Only`, pewarnaan biru otomatis untuk `#hashtag` & `@mention`, dan ikon akun gembok/verified).
   - **Instagram Post** (Multi-photo carousel indicator, baris musik, `Liked by [Cast] and others`, komentar).
   - **TikTok Video Post** & **Facebook Post** (dengan koin reaksi).
3. **Social Profile (`profile`)**:
   - **X Profile**, **Instagram Profile** (dengan Story Highlights, lagu di bio, tombol `Follow/Following/Requested`, grid 3x3, atau mode `Private Account`), dan **TikTok Profile** (dengan badge `Pinned` & jumlah views).
4. **Stories, Notes & Live (`story`, `story-notes`, `live`)**:
   - **Instagram Story** (draggable caption, stiker emoji penutup wajah, badge Close Friends ★, kartu lagu Music Card), **BeReal Dual Camera**, dan **Story Views List** (daftar siapa yang mengintip/menyukai Story).
   - **Instagram Note & Reply Sheet** (gelembung catatan singkat + musik di atas avatar dan tampilan membalas Note).
   - **TikTok Live & IG Live** (Solo atau Split-Screen Co-Host, komentar berjalan, Gift overlay).
5. **Calls, Lockscreen, Inbox & Corpo (`call`, `lockscreen`, `inbox`, `corpo`)**:
   - **iOS Audio/Video Call & Group FaceTime** (Incoming buttons/slide, Connected, Declined/Missed) + **Discord Voice Call**.
   - **iOS Lockscreen** (kustomisasi font jam iOS terbaru, tumpukan notifikasi kaca dari Cast/App, dan widget **Lockscreen Music Player**).
   - **Inbox List** (daftar chat masuk iMessage / IG DM / TikTok Inbox).
   - **Email (Gmail) & Work Chat (Teams)** untuk genre AU *office romance* / korporat.
6. **Rich Narration Paper (`narration`)**:
   - Sediakan tekstur kertas (`Notes Putih`, `Dark Mode`, `Sticky Note Kuning`, `Ruled Lined Paper`, `Kraft Vintage`, `Crumpled Paper`, dan `Creative Photo Background`) dengan blok teks yang mendukung **Highlight Stabilo** (`Kuning`, `Pink`, `Biru`, `Hijau`), variasi font (`Sans`, `Serif`, `Typewriter`), dan sisipan foto di sela paragraf.

### Fase 3 (P2): Universal Top Notification Banner, Visual Overlays & Promo Export
1. **Universal Top Notification Banner**:
   - Tambahkan toggle **`Banner Notifikasi Masuk (Atas Layar)`** di pengaturan panel mana pun. Penulis bisa memilih pengirim dari Cast atau ikon aplikasi, menulis isi pesan notifikasi, dan banner kaca iOS akan muncul melayang di bagian atas panel.
2. **Efek Visual Panel (`Flashback` & `Film Grain`) + Watermark**:
   - Sediakan filter satu-klik **Flashback (Sepia/Warm Fade)** dan **Vintage Film Grain & Vignette** di pengaturan panel agar penulis tidak perlu mengedit foto di aplikasi luar untuk adegan masa lalu.
   - Sediakan fitur **Watermark Handle Penulis** yang bisa digeser posisinya.
3. **Dual Action: `Direct Publish ke Episode` + `Download ZIP/PNG untuk Promo Medsos`**:
   - Pertahankan keunggulan utama AltVerse (**Simpan & Publish Langsung ke Episode** dalam 1 klik).
   - Tambahkan tombol **Export Promo (PNG / ZIP)** dengan pilihan rasio bingkai (`Original`, `3:4`, `4:5`, `9:16` + padding & shadow) agar penulis bisa mengunduh potongan panel mereka untuk dipromosikan di X/Twitter, TikTok, atau Instagram!

### Fase 4 (P3): Upgrade Reader AU Klasik (Uncropped Stream + Per-Panel Engagement)
1. **Uncropped Adaptive Panel Stream**:
   - Di halaman baca Web ([`web_app/app/read/[seriesId]/[episodeId]/page.tsx`](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/read/%5BseriesId%5D/%5BepisodeId%5D/page.tsx)) dan Mobile ([`reading_screen.dart`](file:///c:/Users/zoan/Documents/development/test/altverse/frontend/lib/features/reader/screens/reading_screen.dart)), tampilkan panel AU Klasik sesuai rasio aslinya (`w-full h-auto` tanpa dipaksa terpotong ke `aspect-[9/16]`), sehingga panel pendek (misal: 1 tweet atau potongan balasan) maupun panel panjang (percakapan penuh) tampil proporsional dan rapi.
2. **Per-Panel Action Bar (Komentar, Bookmark & Share per Panel)**:
   - Di bawah setiap panel gambar, tampilkan bar aksi minimalis (ikon **Komentar + jumlah**, **Bookmark panel**, dan **Share panel**) sehingga pembaca bisa bereaksi tepat pada panel yang membuat mereka gemas/kaget, meningkatkan interaksi komunitas berkali-kali lipat dibanding komentar yang hanya ada di paling bawah episode.

