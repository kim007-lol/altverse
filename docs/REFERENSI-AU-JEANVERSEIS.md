# REFERENSI TEKNIS: au.jeanverseis.com (Lamun AU Creator Studio)

**Tujuan dokumen:** bahan referensi arsitektur dan alur sistem untuk pengembangan Author Studio di Altverse (AU Reader V2).

**Tanggal recon:** 7 November 2026
**Metode:** observasi client-side (aset publik, bundle JS, payload RSC), probe endpoint, dan inspeksi akun uji milik sendiri. Tidak ada eksploitasi, tidak ada bypass otorisasi, tidak ada akses ke data author lain.

**Catatan keamanan:** seluruh artefak mentah disimpan di `_recon/au-jeanverseis/` dan folder tersebut sudah dimasukkan ke `.gitignore`. Tidak ada cookie sesi yang ditulis ke dalam repo.

---

## 1. Ringkasan Eksekutif

`au.jeanverseis.com` adalah **AU Creator Studio**: tool berbasis web untuk menulis cerita "AU Modern" berbentuk simulasi ponsel. Author menyusun cerita lewat wizard 5 langkah, hasilnya diterbitkan sebagai halaman yang bisa dibaca pembaca secara gratis.

Produk ini milik **Lamun** (lamun.id), bagian dari keluarga produk Lamun bersama `accounts.lamun.id` (SSO), `lamund.my.id` (panel admin internal), dan `drive.lamun.my.id`.

Yang paling penting untuk kita: **seluruh model data cerita bocor utuh di payload server-rendered**, karena Studio merender draft cerita langsung ke HTML. Jadi kita bisa mempelajari skema, engine branching, dan katalog aplikasinya secara lengkap tanpa perlu reverse engineering biner.

---

## 2. Stack Teknologi

| Lapisan | Teknologi | Bukti |
|---|---|---|
| Framework web | Next.js (App Router, RSC) | header `X-Powered-By: Next.js`, atribut `self.__next_f.push`, `Vary: rsc, next-router-state-tree` |
| Autentikasi | **Better Auth** | endpoint `/api/auth/ok`, `/api/auth/get-session`, error format `{message, code}` |
| Sesi | cookie `__Secure-better-auth.session_token`, signed token, TTL 7 hari | respons `get-session` |
| Realtime/state | BroadcastChannel + storage sync (bawaan nanoid/better-auth client) | `Symbol.for("better-auth:broadcast-channel")` |
| Penyimpanan lokal | **IndexedDB** (object store: `workspace`), localStorage (`studio-language`) | string literal di bundle |
| Media | dititipkan lewat API sendiri (`POST /api/media`), path tetap | `/api/media` dengan `{path, data}` |
| Pembayaran | **Midtrans** (Snap), belum aktif penuh ("Payments unavailable") | referensi `midtrans` di bundle |
| Font | self-host: `Pretendard Variable`, `Studio Inter`, `Studio Lora` di `/assets/fonts/` | deklarasi `@font-face` di CSS |
| i18n | 2 bahasa penuh: English + Bahasa Indonesia | kamus terjemahan inline di bundle |
| Hosting | reverse proxy/CDN statis, tanpa WAF, tanpa rate limit terlihat | 404 body konsisten, `CF-*` header tidak ada |
| Source map | **dimatikan** (`*.js.map` semua 404) | probe 9 chunk |
| CSP | hanya `frame-ancestors 'self' https://lamund.my.id` | header respons |

**Poin penting untuk kita:** mereka memakai Better Auth, bukan auth custom. Sesi disimpan di cookie `__Secure-` yang ditandatangani, dan **state UI disimpan di IndexedDB** supaya draft tidak hilang saat tab ditutup.

---

## 3. Model Data Cerita (INILAH ASET PALING BERVARIASI)

Root objek cerita punya **7 kunci** dan `formatVersion: 1`.

```
{
  "formatVersion": 1,
  "revision": 7,
  "meta": { ... },
  "device": { ... },
  "characters": { ... },
  "apps": { ... },
  "flow": { ... }
}
```

### 3.1 `meta` - identitas cerita

| Field | Tipe | Contoh | Catatan |
|---|---|---|---|
| `id` | string | `sebelum-kota-ini-lupa` | ID internal **dan** kandidat slug; divalidasi `^[a-z0-9]+(?:-[a-z0-9]+)*$`, maks 80 char |
| `title` | string | `Easy Template` | maks 120 char |
| `city` | string | `Yogyakarta` | maks 2000 char (lengkap: `City / setting`) |
| `district` | string | `Kota Lama` | wilayah spesifik |
| `description` | string | `Minji ... mimpi waktu.` | maks 10000 char, tampil di "story journal" pembaca |
| *(nama karakter)* | string | `hanni: "Hanni - pengunjung bioskop, 24 tahun"` | **bio karakter disimpan sebagai key dinamis** di `meta`, bukan di dalam `characters` |

### 3.2 `device` - konfigurasi ponsel pembaca

| Field | Tipe | Contoh | Catatan |
|---|---|---|---|
| `title` | string | `HP Minji` | nama device, maks 100 char |
| `pageTitle` | string | `Adalah Pokoknya - Interactive AU` | judul tab browser, maks 200 char |
| `date` | string | `2026-10-22` | tanggal cerita dimulai |
| `startMinute` | int | `1007` | menit ke berapa hari itu (1007 = 16:47) |
| `passcode` | string | `1212` | **4 digit kode buka lock screen** |
| `wallpapers` | string[] | `["assets/wallpaper-ios.svg"]` | daftar wallpaper |
| `unread` | object | `{"Arsip":2,"Dinda":1}` | badge unread per kontak |
| `homeScreen.apps` | string[] | 12 app di grid utama | urutan menentukan posisi |
| `homeScreen.dock` | string[] | `["phone","safari","kakao","music"]` | 4 app di bottom bar |
| `homeScreen.widgets` | string[] | `["calendar","weather"]` | widget |

**Konsep kunci:** "Hiding an icon keeps its content; it does not make published content private." Jadi app yang disembunyikan tetap menyimpan datanya, hanya ikonnya tidak tampil. Ini desain yang bagus untuk author (bisa draft satu app lalu sembunyikan).

### 3.3 `characters` - pemain cerita

```
characters: {
  owner:     { id, name, avatar },            // pemilik ponsel yang diikuti pembaca
  companion: { id, name, avatar },            // karakter pendamping utama
  display:   { "Arsip": "Arsip Kota", ... },  // id -> label tampilan
  avatars:   { "Hanni": "assets/x.jpg", ... },// id -> foto profil
  groups:    { "Arsip": 4 }                   // id grup -> jumlah anggota
}
```

`display` memisahkan **id internal** dari **nama tampil**, sehingga author bisa mengganti nama karakter tanpa merusak referensi di seluruh skrip. `groups` menyimpan jumlah anggota saja, bukan daftar anggotanya (daftar diambil dari data chat).

### 3.4 `flow` - ENGINE BRANCHING (paling penting untuk kita)

```
flow: {
  scenes: {
    start: "home",
    items: [ Scene, Scene, ... ]
  },
  endings: { "<endingId>": { title, summary, lines: [[speaker, text], ...] } },
  playback: "guided",
  singleEnding: true,
  endingThreshold: 0,
  endingPresentation: "message",
  liveMessages: [],
  beats: [],
  callAt: 0
}
```

**Bentuk satu Scene:**

```json
{
  "id": "home",
  "type": "choice",              // choice | call | photo
  "title": "01 - Bukan tamu",    // label babak, muncul di UI
  "contact": "Hanni",            // lawan bicara
  "next": "remember",            // tujuan default / linear
  "photo": "",
  "messages": [                  // dialog masuk, dijalankan berurutan
    { "text": "min", "sender": "them" },
    { "text": "maksudnya?", "sender": "me" }
  ],
  "choices": [                   // hanya untuk type=choice
    {
      "text": "aku jemput sekarang",   // yang "diketik" pembaca
      "to": "remember",                // tujuan setelah dipilih
      "point": 0,                      // bobot poin
      "responses": [                   // balasan setelah pilihan
        { "text": "iya", "sender": "them" }
      ]
    }
  ]
}
```

**Tiga jenis scene:**

1. `choice` - pembaca memilih balasan, alur bercabang lewat `choices[].to`
2. `call` - memicu panggilan masuk sebagai gate wajib (contoh `id: "remember"`, `title: "02 - Angkat, Min"`)
3. `photo` - menampilkan foto adegan

**Mekanisme ending:**
- `endings` adalah kamus terpisah, berisi `title`, `summary`, dan `lines` (array pasangan speaker/teks)
- `singleEnding: true` + `endingThreshold: 0` artinya cabang `choices[].point` tidak dipakai untuk menentukan ending pada template contoh
- `endingPresentation: "message"` artinya ending disajikan sebagai pesan masuk, bukan layar khusus

**Insight desain:** `choices[].point` disediakan tapi tidak dipakai di template. Artinya engine sudah menyiapkan **sistem poin untuk multi-ending** (akumulasi poin menentukan ending mana yang terbuka), hanya belum diaktifkan pada contoh ini.

### 3.5 `apps` - KONTEN SEMUA APLIKASI

Ini bagian terbesar. 14 app terisi di contoh:

| App | Struktur | Contoh isi |
|---|---|---|
| `chat` | `{app, today, history, mediaLabels, conversations}` | `app: "whatsapp"`, `conversations` = objek per kontak berisi array pesan |
| `mail` | array baris | `["Dinda / Arsip Kota", ...]` (5 kolom per baris) |
| `maps` | `{places[], recents[]}` | 3 tempat, 2 riwayat |
| `clock` | `{alarms[], worldClocks[]}` | 3 alarm, 3 kota |
| `music` | `{title, note, tracks[], playlistUrl}` | 5 track, ada catatan personal |
| `notes` | array baris | 4 catatan, `["Foto pertama", ...]` |
| `phone` | `{calls[], busy[], declined[], after[], other{}}` | pesan penolakan, panggilan tertunda |
| `camera` | `{photo, videoAsset, videoId, start}` | foto + video memory |
| `photos` | `{sections[], savedStory}` | 4 album |
| `social` (= X) | `{self, posts[], profiles[], messages[], linkedPosts[], notifications[]}` | akun X, 3 profil, 2 post |
| `browser` (= Safari) | `{articles[], searches[]}` | 4 artikel + 4 riwayat pencarian |
| `weather` | 15 field lengkap | `city, temperature, condition, sunrise, daily[10], hourly[12], ...` |
| `calendar` | objek `tanggal -> array event` | `{"9": ["Balik ke Purnama - July 9, 4:00 PM"], "22": [...]}` |
| `instagram` | `{username, name, bio, avatar, followers, following, posts[], reels[], stories[]}` | profil Instagram lengkap |

**Detail cerdas yang layak ditiru:** `chat.mediaLabels` adalah kamus `"[Pilihan cetak 1]" -> asset`, sehingga di dalam dialog penulis cukup menulis label dalam tanda kurung siku dan engine menggantinya dengan gambar. Ini memisahkan teks dialog dari aset media.

**Detail cerdas lain:** `weather.summary` diisi narasi manual, dan ada catatan di UI bahwa cuaca **tidak mengikuti prakiraan dunia nyata**. Jadi author punya kontrol penuh atas detail atmosfer.

### 3.6 Katalog Aplikasi Lengkap (22 app)

Dari UI Apps dan probe plan gating:

**Gratis (Free):** WhatsApp + Status
**Starter (Rp20rb):** LINE
**Creator (Rp39rb) ke atas:** KakaoTalk, iMessage, Voice Memos, X, Safari, Gallery, Camera, Notes, Weather, Mail, Calendar, Maps, Music, Clock, Journal, Instagram
**Premium (Creator+, ditandai khusus):** TikTok, YouTube, Shopee, Bank / e-wallet

**Status direncanakan (belum ada, tanpa tanggal rilis):** Weverse, Narration / POV, transport / food delivery, dating apps, custom domains, app requests.

### 3.7 Aset

Workspace contoh mereferensikan **41 aset** dengan skema path sederhana: `assets/<nama-file>` (mis. `assets/city-minji-profile.png`, `assets/wallpaper-ios.svg`, `assets/minji-memory.mov`). Tidak ada CDN terpisah yang terlihat dari sisi klien, semua lewat origin yang sama.

---

## 4. API Surface

Semua endpoint di origin yang sama, prefix `/api`. **Tidak ada versi** (bukan `/api/v1`) dan **semuanya memeriksa Origin** (`{"error":"Invalid origin."}` untuk origin asing).

### 4.1 Autentikasi (Better Auth)

| Endpoint | Method | Fungsi |
|---|---|---|
| `/api/auth/ok` | GET | health check, 401 bila belum login |
| `/api/auth/get-session` | GET | ambil sesi aktif, kembalikan `{session:{token, userId, expiresAt, ...}, user:{...}}` |
| `/api/auth/sign-in/email` | POST | login email + password |
| `/api/auth/sign-up/email` | POST | registrasi |
| `/api/auth/sign-out` | POST | logout |
| `/api/account/email` | GET/POST | baca dan ubah email akun |

### 4.2 Studio (author, butuh sesi)

| Endpoint | Method | Payload | Fungsi |
|---|---|---|---|
| `/api/workspace` | GET | header `X-Studio-User` | muat seluruh workspace (semua cerita + aset) |
| `/api/workspace` | POST | `{...story, assets}` | simpan workspace |
| `/api/media` | POST | `{path, data}` | unggah satu aset |
| `/api/media` | POST | `{action:"cleanup"}` | pembersihan media |
| `/api/publish` | GET | `?id=<storyId>` | status publikasi |
| `/api/publish` | POST | `?id=<storyId>` | terbitkan cerita |
| `/api/reader-profile` | POST | `{username}` | set username pembaca |
| `/api/feedback` | POST/PATCH | `{id, kind, message}` | kirim dan tinjau feedback |
| `/api/billing/quote` | POST | `{plan, code}` | hitung harga + voucher |
| `/api/billing/orders` | GET/POST | `?id=` atau `?requestId=` | buat dan lacak order |
| `/api/waitlist` | POST | - | daftar tunggu |

### 4.3 Admin (internal, Lamun)

| Endpoint | Fungsi |
|---|---|
| `/api/admin` (dashboard) | tab: Users, Stories, Storage, Activity, Feedback, Vouchers, Payments |
| `/api/admin/payments` | GET dengan `?q=&status=&page=`, POST dengan `{action, id}` |
| `/api/admin/vouchers` | GET `?q=&page=`, kelola voucher |
| `/api/admin/media-maintenance` | GET status, POST `{mode, batchSize}` untuk pembersihan massal |

### 4.4 Observasi penting: header `X-Studio-User`

Semua endpoint Studio memakai header `X-Studio-User` sebagai sinyal identitas, dikirim oleh klien. Ini artinya **otorisasi tidak sepenuhnya diturunkan dari sesi di sisi klien**. Saya tidak menguji apakah server memvalidasi header ini terhadap sesi (itu akan melampaui batas pengujian yang wajar), tetapi dari desainnya ini titik yang perlu kehati-hatian.

**Rekomendasi untuk kita:** di Altverse, identitas author harus **selalu** diturunkan dari JWT di server, tidak pernah dari header/body yang dikirim klien. Endpoint kita sudah pakai `authorGroup` dengan middleware, jadi arah kita sudah benar.

---

## 5. Alur Kerja Author (Flow Studio)

### 5.1 Wizard penulisan, 5 langkah

```
1. Story details  ->  2. Characters  ->  3. Write story  ->  4. Try as reader  ->  5. Publish
```

Konsisten di header Studio sebagai stepper. Ada tombol `Publish` dan `Preview` yang selalu terlihat.

### 5.2 Siklus simpan

Terlihat di toolbar: `Saved to server` / `Save now` / status `Saved - Ready to preview`.

- **Autosave** ke IndexedDB (store `workspace`) supaya draft tidak hilang
- **Sync ke server** lewat `POST /api/workspace`
- Saat konflik identitas: `"The signed-in account changed. Reload Studio to continue; local drafts are kept."` Jadi draft lokal **tidak dihapus** saat ada konflik akun. Ini pola yang bagus.
- Ada penanganan `onblocked`: `"Close other Studio tabs to enable saving."` Artinya mereka menghadapi masalah lock IndexedDB antar tab.

### 5.3 Alur publikasi

1. Story disimpan dulu (`"Simpan cerita ini sebelum menerbitkan."`)
2. Author menentukan **slug** publik: 1 sampai 63 karakter, huruf kecil, angka, tanda hubung
3. Validasi: `"Nama tautan cerita yang sudah diterbitkan tidak dapat diubah."` (slug **immutable** setelah terbit)
4. Validasi unik **per workspace**: `"Nama tautan itu sudah digunakan cerita lain di workspace."`
5. Update cerita yang sudah terbit **tidak memakai jatah publikasi baru**

### 5.4 Konsep `revision`

Ada field `revision` (contoh: 7) dan petunjuk UI: `"Use a new revision when changing the story structure."` Ini kemungkinan untuk invalidasi cache pembaca dan migrasi save-file. Karena field `formatVersion` juga ada, mereka menyiapkan jalur migrasi format.

### 5.5 `Internal story ID` vs `slug`

Dipisahkan dengan jelas:
- `meta.id` = ID internal, dipakai untuk **save file pembaca**
- `slug` = alamat publik, diatur di langkah Publish

Ini pemisahan yang bagus: author bisa mengganti alamat publik tanpa merusak progres pembaca.

---

## 6. Model Bisnis dan Gating

Harga dalam Rupiah per 30 hari, **tanpa perpanjangan otomatis**.

| | Free | Starter | Creator | Studio |
|---|---|---|---|---|
| Harga | Rp0 | Rp20.000 | Rp39.000 | Rp70.000 |
| Cerita tersimpan | 2 | 6 | 20 | 40 |
| Penyimpanan | 100 MB | 200 MB | 400 MB | 1000 MB |
| Publikasi | 1 baru / bulan (WIB) | 4 aktif | 10 aktif | 20 aktif |
| Chat apps per cerita | 1 | 1 | 2 | 2 |
| Chat | WhatsApp + Status | + LINE | + KakaoTalk, iMessage | sama |
| Premium apps | - | - | TikTok, YouTube, Shopee, bank | sama |

**Semua paket termasuk:** branching stories dan endings, autosave, photos dan camera, akses pembaca gratis.

**Klaim kunci:** "Do my readers need a subscription? No. Readers can open your published stories for free."

**Mekanisme voucher:** input kode sebelum checkout (`Apply voucher`), ada contoh demo `DEMO20` dan `DEMO5K`. Bisa lanjut tanpa voucher.

**Pembeda Free vs berbayar:** Free dibatasi **1 publikasi baru per bulan kalender (WIB)**, sedangkan berbayar dibatasi **jumlah publikasi aktif bersamaan**. Model ini cerdas: author Free didorong naik karena ingin menerbitkan lebih sering, bukan karena slot penuh.

**Catatan status:** checkout belum aktif penuh. Ada state `"Payments unavailable"` dan `"Lihat rincian paket di sini. Pembayaran baru tersedia setelah langganan siap."` Artinya **model bisnis sudah dirancang dan diimplementasikan di UI, tapi pembayaran belum dibuka**. Ini peluang untuk kita.

---

## 7. Daftar Fitur Lengkap

### 7.1 Penulisan
- Wizard 5 langkah dengan stepper
- Autosave ke IndexedDB + sync ke server
- Preview langsung ("Try as reader")
- Multi-cerita per akun dengan template sampel yang bisa diedit (tidak memakai slot)
- Duplikasi dan hapus cerita
- Revision tracking
- Internal ID terpisah dari slug publik

### 7.2 Konfigurasi Ponsel
- Pilihan frame: iPhone atau Android
- Tema terang/gelap
- Nama device dan judul halaman browser
- Tanggal cerita dan jam mulai (`startMinute`)
- Passcode 4 digit untuk lock screen
- Wallpaper (upload lewat Gallery, lalu pilih di Settings)
- Pilihan font device (default Pretendard, terlihat contoh "09:41 - Minji")
- Widget: Calendar, Weather
- Penataan ikon: drag urutkan app Home screen (12 slot), bottom bar (4 slot), dan Hidden
- Badge unread per kontak

### 7.3 Aplikasi (22 app)
Semua di atas, dengan tiga tingkat: **Hidup** (penuh), **Setengah Hidup** (sebagian tombol aktif), **Pajangan** (atmosfer saja).

### 7.4 Engine Cerita
- 3 tipe scene: `choice`, `call`, `photo`
- Branching lewat `choices[].to`
- Sistem poin `choices[].point` (disiapkan, belum aktif)
- Ending engine dengan `singleEnding`, `endingThreshold`, `endingPresentation`
- Mode `playback: "guided"` (auto-guided typing)
- Panggilan masuk sebagai gate wajib
- `liveMessages` untuk pesan realtime

### 7.5 Akun dan Lain-lain
- Email + password via Better Auth, verifikasi email (badge "Email verified")
- Ganti email
- Bahasa Studio: English dan Bahasa Indonesia
- Appearance: System, Light, Dark
- Feedback dan User guide bawaan
- Reader profile (username terpisah untuk pembaca)
- Pricing page dengan tabel perbandingan lengkap

### 7.6 Admin (Lamun internal, terpisah di `lamund.my.id`)
Dashboard dengan tab: Users, Stories, Storage, Activity, Feedback, Vouchers, Payments, plus media maintenance batch.

---

## 8. Perbandingan dengan Sistem Altverse Kita

### 8.1 Yang sudah kita miliki dan setara atau lebih baik

| Area | Altverse | Catatan |
|---|---|---|
| Backend | Go, arsitektur berlapis (controller/service/repository) | Lebih terkontrol daripada Next.js route handler untuk beban tinggi |
| Auth | JWT pair + Google OAuth + device token | Lebih kaya dari Better Auth mereka (mereka belum terlihat punya device token push) |
| Data AU Modern | `au_type: classic/modern` di tabel series, `PhoneConfig`, `Characters`, `AuScript` per episode | **Pemisahan kita lebih granular**: cerita mereka 1 dokumen monolitik, kita sudah pisah phone config dan script per episode |
| Storage | R2 dengan pointer `{"r2_key","public_url"}`, guard ketat | Konsisten dengan mandat di CLAUDE.md kita |
| Sosial | Follow, bookmark, collection, komentar, like | **Mereka tidak punya ini** |
| Gamifikasi | XP, coin, mission, badge, leaderboard, season | **Mereka tidak punya ini** |
| Monetisasi | Coin unlock per episode, top-up, withdrawal author | **Mereka belum membuka pembayaran sama sekali** |
| Multi-format | AU Klasik (episode vertikal) + AU Modern | **Mereka hanya AU Modern** |
| Admin | Panel admin lengkap di `web_admin` | Setara |
| Notifikasi | Device token, preferensi, broadcast, unread count | Lebih lengkap |

### 8.2 KELEBIHAN mereka dibanding kita

**1. Editor visual jauh lebih matang.**
Mereka punya konfigurasi ponsel yang sangat detail: penataan ikon drag-and-drop, pemilihan frame, wallpaper, font device, widget, passcode, jam mulai. `web_app/app/author/builder/page.tsx` kita baru 242 baris. Ini jurang terbesar antara kita dan mereka.

**2. Model data cerita sudah terbukti dan terdokumentasi.**
Skema mereka sudah lengkap untuk 22 app dengan format field yang konsisten. Kita bisa mengadopsi kosakata dan struktur ini secara langsung, menghemat berbulan-bulan desain.

**3. Engine branching dengan sistem poin.**
`choices[].point` dan `endingThreshold` menunjukkan desain multi-ending berbasis akumulasi poin. Beri nilai berbeda pada tiap pilihan, lalu buka ending sesuai ambang. Kita perlu memastikan engine kita bisa ini.

**4. Autosave berbasis IndexedDB dengan proteksi draft.**
Draft lokal tidak hilang saat konflik akun atau tab tertutup. Pengalaman menulis jadi aman.

**5. `mediaLabels` sebagai penghubung dialog ke aset.**
Penulis menulis `[Foto pertama]` di dialog, engine menggantinya dengan gambar. Sangat ergonomis.

**6. Pemisahan `meta.id` (internal) dan `slug` (publik).**
Progres pembaca tidak rusak saat author mengganti alamat publik.

**7. Katalog 22 app siap pakai sebagai roadmap.**
Kita tidak perlu menebak app apa yang diinginkan pasar.

**8. Ada reader profile terpisah.**
Satu akun bisa jadi author sekaligus pembaca dengan identitas berbeda.

**9. Onboarding cerdas.**
Template sampel "Easy Template" bisa diedit dan **tidak memakai slot cerita**. Author baru bisa langsung mencoba tanpa takut menghabiskan kuota.

**10. Copywriting dwibahasa yang rapi.**
Seluruh string punya versi EN dan ID, termasuk pesan error. Layak ditiru untuk kualitas UX.

### 8.3 KEKURANGAN mereka (celah untuk kita)

**1. Model cerita monolitik, tidak skalabel.**
Satu cerita = satu dokumen besar (contoh: 37 KB hanya untuk 13 scene dan 14 app, dan Workspace contoh total ~39 KB dengan aset). Cerita panjang akan membengkak. Ini justru keunggulan kita: `AuScript` per episode jauh lebih skalabel.

**2. Tidak ada monetisasi untuk author.**
Pembaca gratis semua, author bayar langganan. **Tidak ada jalur author menghasilkan uang.** Ini celah pasar besar. Model coin unlock dan withdrawal kita langsung menjawabnya.

**3. Tidak ada fitur sosial.**
Tidak ada komentar, like, follow, koleksi. Tidak ada komunitas dan tidak ada virality antar pembaca.

**4. Tidak ada gamifikasi.**
Tidak ada XP, badge, misi, leaderboard. Tidak ada alasan bagi pembaca untuk kembali tiap hari.

**5. Hanya satu format.**
Tidak melayani AU Klasik. Padahal mayoritas author pemula masih menulis AU Klasik. Kita bisa melayani keduanya.

**6. Header identitas `X-Studio-User` dikirim klien.**
Desain otorisasi yang lebih lemah dari model JWT kita.

**7. Pembayaran belum dibuka.**
Seluruh mesin billing (quote, order, voucher, admin payments) sudah dibangun tapi belum aktif. Mereka belum memonetisasi.

**8. Slug tidak bisa diubah setelah terbit.**
Kaku. Ini bisa jadi keunggulan kita kalau kita dukung redirect dari slug lama.

**9. IndexedDB bermasalah lintas tab.**
`onblocked` dan pesan "Close other Studio tabs to enable saving" menunjukkan mereka kesulitan dengan lock IndexedDB. Kita bisa pakai pendekatan lebih baik (service worker + BroadcastChannel, atau server-first draft).

**10. Tidak ada versioning atau histori cerita.**
Hanya ada `revision` integer. Tidak ada diff, tidak ada restore. Author yang salah edit tidak bisa kembali.

**11. Tidak ada kolaborasi.**
Satu cerita, satu author. Tidak ada co-writer atau editor.

**12. Tidak ada template komunitas atau marketplace.**
Author tidak bisa berbagi template cerita.

**13. Source map dimatikan tapi bundle tetap bocor.**
Seluruh skema dan endpoint terbaca dari bundle publik. Ini pelajaran untuk kita: jangan taruh logika sensitif atau aturan gating harga di klien. Gating mereka (`premiumApps`, batas plan) ada di klien, artinya mudah dibaca dan berpotensi diakali.

**14. Ketergantungan pada Lamun SSO eksternal.**
`accounts.lamun.id` berjalan di Express. Satu titik gagal untuk seluruh ekosistem produk mereka.

---

## 9. Rekomendasi Konkret untuk Altverse

### 9.1 Adopsi langsung (tinggi nilai, rendah risiko)

1. **Pakai skema `meta`/`device`/`characters` mereka sebagai basis `PhoneConfig` kita.** Kita sudah punya kolom `PhoneConfig *string jsonb`. Isi dengan struktur yang sama supaya interoperabel dan cepat dibangun.
2. **Adopsi `mediaLabels`** untuk menghubungkan dialog ke aset. Ini fitur kecil dengan dampak besar pada ergonomi penulis.
3. **Adopsi pemisahan `meta.id` vs `slug`.** Kita sudah punya `slug` di Series; pastikan save file pembaca memakai ID internal, bukan slug.
4. **Adopsi pola template sampel yang tidak memakai slot.** Onboarding author baru jadi mulus.
5. **Adopsi 3 tipe scene (`choice`/`call`/`photo`) sebagai dasar `AuScript` kita,** lalu tambah tipe yang mereka belum punya.

### 9.2 Bangun lebih baik dari mereka

6. **Editor visual drag-and-drop untuk home screen.** Ini jurang terbesar kita. Target: author bisa menyusun 12 ikon + dock 4 ikon + widget dengan drag, pemilihan frame, wallpaper, font, dan passcode.
7. **Server-first draft dengan optimistic sync.** Hindari masalah IndexedDB mereka. Simpan draft di server sebagai sumber kebenaran, cache di klien untuk kecepatan.
8. **Versioning cerita.** Simpan snapshot pada tiap publish. Author bisa lihat diff dan restore. Ini pembeda kuat untuk author profesional.
9. **Slug bisa diubah dengan redirect 301 dari slug lama.** Mereka kaku di sini.
10. **Aktifkan monetisasi lebih awal.** Mesin billing mereka sudah siap tapi belum dibuka. Kita sudah punya coin, unlock, top-up, withdrawal. Ini keunggulan waktu yang nyata.
11. **Gating plan di server, bukan klien.** Jangan ulangi kesalahan mereka yang menaruh logika `premiumApps` dan batas plan di bundle klien. Validasi di Go.

### 9.3 Pertahankan keunggulan kita

12. **Jangan tinggalkan AU Klasik.** Ini pembeda pasar terbesar kita terhadap mereka.
13. **Jangan tinggalkan sosial dan gamifikasi.** Mereka tidak punya retensi sama sekali. Kita punya leaderboard, misi, badge, season.
14. **Pertahankan model per-episode `AuScript`.** Skalabilitas kita mengalahkan monolit mereka.
15. **Pertahankan otorisasi berbasis JWT dari sesi server.** Jangan adopsi pola `X-Studio-User` mereka.

### 9.4 Peta jalan yang disarankan

**Fase 1: Mesin cerita**
- Definisikan `PhoneConfig` dan `AuScript` v1 dengan kosakata dari skema mereka
- Implementasi engine 3 tipe scene + branching + ending engine dengan ambang poin
- Validasi skema di Go (mirip `eo(...)` assert mereka, tapi di server)

**Fase 2: Editor visual**
- Wizard 5 langkah: Details, Characters, Write, Preview, Publish
- Konfigurasi device: frame, tema, wallpaper, font, passcode, jam mulai
- Penataan ikon drag-and-drop
- Praktek as reader (preview langsung)

**Fase 3: Katalog app**
- Mulai dari yang paling murah dibangun dan berdampak tinggi: Chat, Notes, Gallery, Camera, Calendar, Clock
- Lanjut ke: Mail, Maps, Music, Weather, Browser
- Premium: X/social, Instagram, YouTube, Shopee, Bank, TikTok
- Tiap app punya status: Hidup, Setengah Hidup, Pajangan

**Fase 4: Publishing dan monetisasi**
- Publish dengan slug, revision, dan versioning
- Gate plan di server
- Sambungkan ke coin unlock dan withdrawal yang sudah ada

**Fase 5: Diferensiasi**
- Sosial: komentar dan like pada cerita AU Modern
- Template komunitas
- Kolaborasi co-author

---

## 10. Lampiran: Lokasi Artefak

Semua di `_recon/au-jeanverseis/` (di-gitignore, tidak akan ter-commit):

| File | Isi |
|---|---|
| `studio.html` | Halaman Studio yang sudah terautentikasi (968 KB) |
| `studio.html.flight.txt` | Payload RSC yang sudah didekode (871 KB) |
| `login.html` | Halaman login publik |
| `chunks/` | 12 bundle JS + 3 CSS |
| `model/*.json` | Objek model cerita yang sudah diekstrak jadi JSON rapi |
| `model/apps-characters-device-flow-formatversion-meta-revision.json` | **Root skema cerita lengkap** |
| `model/browser-calendar-camera-chat-clock-instagram-mail-maps-music.json` | Konten semua app |
| `model/beats-callat-endingpresentation-endingthreshold-endings-live.json` | Engine branching dan ending |
| `model/items-start.json` | Daftar scene lengkap |
| `analyze.py`, `harvest.py`, `mineapi.py`, `extract_model.py` | Skrip recon yang bisa dijalankan ulang |

**Peringatan:** file di `_recon/` bisa memuat data akun uji. Jangan pernah di-commit. Folder sudah di-gitignore, tapi verifikasi ulang sebelum commit besar.

---

## 11. Catatan Etika dan Batas Pengujian

Recon ini dilakukan pada akun uji milik sendiri, memakai kredensial yang diberikan pemilik akun. Tidak ada:

- Eksploitasi kerentanan
- Bypass otorisasi atau akses ke data author lain
- Pengujian otentikasi dengan kredensial yang bukan milik sendiri
- Pengambilan data pengguna pihak ketiga
- Upaya menembus pembatasan plan

Semua temuan berasal dari aset publik dan sesi yang sah. Endpoint admin hanya diidentifikasi dari nama di bundle, **tidak diakses**.
