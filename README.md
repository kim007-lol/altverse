# Altverse - Platform Cerita AU (Alternative Universe)

Platform baca dan kreasi cerita Alternative Universe (AU Classic dan AU Modern Phone interaktif) dengan sistem monetisasi koin berbayar, gamifikasi kompetitif (XP, level, misi, badge koleksi, hadiah turnamen musim), aplikasi mobile Flutter untuk reader dan author, web app Next.js untuk reader dan creator studio, serta panel administrasi Next.js.

> **Status Pembaruan Terakhir**: 20 November 2026 (implementasi lokal).
> AI Author Studio menambahkan memori per series, Diskusi -> Blueprint -> proposal -> Terapkan, digest foto/link terkonfirmasi, serta kuota dan job persisten lintas Go, Web, Flutter, dan Admin. Generasi nyata memerlukan konfigurasi provider server; baca [handoff AI Author Studio](docs/AI_AUTHOR_STUDIO_HANDOFF_2026-11-20.md) untuk konfigurasi dan bukti pengujian. Pembaruan ini belum dideploy.
> AU Studio Classic dan Modern menerima implementasi dan QC tambahan lintas Go, Next.js, dan Flutter. Perubahan sesi ini diuji lokal; bukan berarti perubahan sudah di-deploy. Tag deployment terakhir yang tercatat tetap `2026.11.16.1`. Untuk hasil rinci, keterbatasan dan langkah lanjut, baca [handoff AU Studio 19 November](docs/AU_STUDIO_HANDOFF_2026-11-19.md), [matriks kemampuan AU Modern](docs/research/2026-11-19-modern-capability-matrix.md), dan [indeks dokumentasi](docs/README.md). Dokumen historis di `docs/archive/legacy-laravel/` berasal dari era prototipe Laravel dan **tidak lagi menjadi acuan**. Source code serta kontrak tetap sumber kebenaran.

---

## 1. Arsitektur dan Stack Teknologi

Sistem Altverse dibangun di atas 4 pilar arsitektur utama:

| Komponen | Direktori | Port Default | Teknologi Utama | Peran dan Tanggung Jawab |
| --- | --- | --- | --- | --- |
| **REST API & Realtime Backend** | `backend_golang/` | `8080` | Go 1.25, Gin, GORM, PostgreSQL (pgx), Redis | Single source of truth untuk autentikasi JWT, transaksi koin atomik, schema validation AU, WebSocket realtime, dan engine gamifikasi. |
| **Web Reader & Author Studio** | `web_app/` | `3001` | Next.js 16, React 19, TypeScript, Tailwind CSS, Lucide React, Zustand | Antarmuka web modern untuk membaca AU (Classic & Modern Player), Studio Kreator visual, manajemen profil, leaderboard, dan katalog turnamen. |
| **Panel Kontrol Administrasi** | `web_admin/` | `3000` | Next.js 16, React 19, TanStack Query, Radix UI, Tailwind CSS, Lucide React | Panel tata kelola konten, audit logs, verifikasi penarikan author, pemrosesan top-up, dan penutupan musim (Finalize Season Engine). |
| **Aplikasi Mobile Pembaca & Kreator** | `frontend/` | N/A (App) | Flutter 3.41+ / Dart 3.11+, Provider, GoRouter, Material Icons | Aplikasi mobile komprehensif untuk iOS dan Android: membaca AU offline/online, interaksi komentar, Modern Studio, dan personalisasi tema. |

---

## 2. Struktur Direktori Proyek

```
altverse/
├── contracts/            # Kontrak JSON lintas-runtime (AU Modern v2 & Classic 11 kategori / 46 skin)
├── backend_golang/       # Core API Server Go
│   ├── cmd/              # Entry point aplikasi (main.go), seed DB, dan R2 GC worker (r2gc/main.go)
│   ├── controllers/      # HTTP handlers: admin, author, reader, gamification, shared
│   ├── dto/              # Data Transfer Objects & JSON projection filters
│   ├── internal/database # Inisialisasi DB, indeks performa, dan migrasi additive
│   ├── migrations/       # Skrip SQL migration berurutan (hingga 000030, termasuk metadata AI additive)
│   ├── models/           # Definisi entitas GORM (content, user, tracking, finance, gamification)
│   ├── pkg/              # Library internal: classic, modernau, aiauthor, media, cache, r2, r2gc, midtrans, platformsettings
│   ├── repositories/     # Abstraksi akses basis data dengan GORM
│   ├── routes/           # Registrasi routing Gin (API v1, admin, webhooks)
│   └── services/         # Logika bisnis transaksi uang, unlock episode, gamifikasi, seasons
├── frontend/             # Aplikasi Mobile Flutter
│   ├── lib/core/         # Services (API, Auth, Theme), routing (GoRouter), tema, widgets global
│   ├── lib/features/     # Fitur modular: auth, reader, author (Classic & Modern Studio), gamification
│   └── test/             # Unit test dan widget test Flutter
├── web_app/              # Next.js Web Application (Reader + Creator Studio)
│   ├── app/              # App router: /read, /series, /author, /classic-playground, /leaderboard, /wallet, /profile
│   ├── components/       # Komponen UI: reader (ClassicCarouselReader, ModernPhonePlayer), studio/classic, shared
│   └── lib/              # API client, store Zustand (auth, theme), schema AU Classic & Modern, render engine
└── web_admin/            # Next.js Admin Panel
    ├── app/dashboard/    # Manajemen: users, content, finance, seasons, reports, audit, settings
    ├── components/       # Komponen dashboard, dialog konfirmasi, tabel data
    └── lib/              # Axios API client dengan token interceptor
```

---

## 3. Fitur Utama yang Berjalan

### A. AU Modern Phone Studio & AU Classic iFake-Grade Studio
* **AU Modern (`modern`)**: Simulasi ponsel virtual utuh (Lockscreen, Passcode 4-8 digit + clue, Homescreen 26 `KnownApps`, 21 `SceneTypes` diterima termasuk 17 tipe author canonical, chat app ganda, feed sosial, Bank, YouTube, Shopee, Notes Unlock, Blackout, Atmosphere, draft ketik-lalu-hapus, nama pembaca `{{reader_name}}`, BGM, & Test Rig interaktif).
* **AU Classic (`classic`)**: Composer 1-layar gaya iFake untuk Web (`ClassicStudioWorkspace`) & Flutter (`ClassicStudioScreen` + paritas QC-9) yang mendukung **11 kategori, 13 mode panel, 46 skin resmi**, Live-Linked Cast (`classic_characters`), Album Aset Serial, 4 rasio kanvas seragam `1080px` (`4:5`, `1:1`, `3:4`, `9:16`), render-upload 1:1 ke Cloudflare R2 + `cnt_pages`, **Horizontal Carousel Reader** (dengan bookmark & komentar per `panel_uid`), export ZIP promo, serta R2 Garbage Collector (`sys_media_objects`, deduplikasi SHA-256).
* Lihat ringkasan arsitektur, riwayat revisi, dan status gap aktual di [`docs/AU_STUDIO_KNOWLEDGE_DAN_STATUS.md`](docs/AU_STUDIO_KNOWLEDGE_DAN_STATUS.md) serta panduan QC Web di [`docs/DOKUMENTASI_FINAL_WEB_USER_QC.md`](docs/DOKUMENTASI_FINAL_WEB_USER_QC.md).

### B. Sistem Turnamen Musim Leaderboard & Engine Finalize
Musim kompetisi resmi berlangsung secara periodik per 90 hari:
* **Top Reader XP**:
  * Peringkat #1: 100 Koin + Rare Badge `Season Champion` + Background ID `Apex Gold`
  * Peringkat #2: 60 Koin + Rare Badge `Podium Perak` + Background ID `Silver Sheen`
  * Peringkat #3: 40 Koin + Rare Badge `Podium Perunggu` + Background ID `Bronze Sheen`
  * Peringkat #4 - #10: 20 Koin + Rare Badge `Top 10 Global` + Background ID `Top 10 Slate`
* **Top Authors**:
  * Peringkat #1: 60 Hari Author Pro + Featured Homepage Banner + Rare Badge `Author of the Season` + Background ID `Pro Author`
  * Peringkat #2 - #3: 30 Hari Author Pro + Slot Rekomendasi Unggulan + Rare Badge `Elite Author`
  * Peringkat #4 - #10: 14 Hari Author Pro + Rare Badge `Top Author`
* **Top Supporters**:
  * Peringkat #1: Rare Badge `Emperor Supporter` + Background ID `Imperial Violet` + Spotlight AU
  * Peringkat #2 - #3: Rare Badge `Royal Supporter` + Background ID `Royal Diamond`
  * Peringkat #4 - #10: Rare Badge `Top Supporter`
* **Engine Penutupan Musim (`POST /api/v1/admin/seasons/:id/finalize`)**:
  * Mengunci klasemen akhir dan membagikan koin secara otomatis via transaksi tercatat `season_reward`.
  * Memperpanjang masa aktif Author Pro bagi pemenang author.
  * Mengirimkan notifikasi in-app kepada seluruh penerima hadiah.
  * Secara otomatis membuat musim kompetisi baru berdurasi 90 hari.

### C. Sistem Background ID (Nameplate) & Rare Badges
* **Background ID (Plat Identitas Nama)**: Menampilkan bingkai visual pop-art di latar belakang nama pengguna pada Leaderboard, Kolom Komentar, dan Profil. Varian yang tersedia: `gold_champion`, `silver_podium`, `bronze_podium`, `royal_gem`, `pro_author`, `top_ten`, dan `default`.
* **Rare Status Badges (Strictly Zero Emojis)**:
  * Menggunakan icon bawaan platform: `lucide-react` pada Web (`Crown`, `Gem`, `Sparkles`, `Award`, `ShieldCheck`) dan `Icons.*` bawaan Flutter pada Mobile (`Icons.workspace_premium`, `Icons.diamond`, `Icons.verified`, `Icons.military_tech`, `Icons.shield`).

### D. Kebijakan Monetisasi Koin
* **Zero Free Coins for Readers**: Koin di dalam platform hanya diperoleh melalui top-up QRIS manual. Alurnya pilih paket, konfirmasi Bayar, popup QRIS, unggah screenshot bukti, lalu konfirmasi WhatsApp dan verifikasi admin. Order top-up baru tidak memakai Midtrans. Misi harian, streak membaca, dan aktivitas non-transaksi hanya memberikan XP (tidak memberikan koin gratis).
* **Satu-satunya Pengecualian**: Koin tunai turnamen resmi yang dibagikan pada akhir musim (100, 60, 40, 20 koin) kepada Top 10 Global XP Reader.

### E. Sistem Desain & Switch Role
* **Sistem Tema**: Tema default Pop Panel Beige V2 (`altverse_theme_beige_v2`), Ink & Paper, dan Midnight Ink.
* **Perpindahan Peran Aman (Switch Role)**: Pengguna dapat beralih peran antara Reader dan Author secara instan dengan penerbitan JWT token pair baru dari backend tanpa error hak akses 403.

---

## 4. Panduan Menjalankan Layanan Lokal

### Kebutuhan Perangkat Lunak
* Go 1.25+
* Node.js 20+ dan npm
* Flutter 3.41+ dan Dart 3.11+
* PostgreSQL 14+ (atau Supabase PostgreSQL)
* Redis 7+ (port 6380 atau 6379)

---

### Langkah 1: Menjalankan Redis
```bash
# Pastikan server Redis berjalan pada port yang dikonfigurasi (misal: 6380)
redis-server.exe --port 6380
```

---

### Langkah 2: Menjalankan Backend Go (Port 8080)
```bash
cd backend_golang

# 1. Salin konfigurasi environment
cp .env.example .env

# 2. Terapkan migrasi skema basis data
# Gunakan psql atau eksekusi migrations/*.up.sql secara berurutan

# 3. Jalankan seed data awal (idempoten)
go run ./cmd/seed/main.go

# 4. Jalankan REST API server
go run ./cmd/main.go
# Atau jalankan binary yang sudah dikompilasi: ./bin/server.exe
```

---

### Langkah 3: Menjalankan Web App Pembaca & Author Studio (Port 3001)
```bash
cd web_app

# 1. Pasang dependensi
npm install

# 2. Jalankan development server Next.js pada port 3001
npm run dev
```
Akses web app di: `http://localhost:3001`

---

### Langkah 4: Menjalankan Web Admin Panel (Port 3000)
```bash
cd web_admin

# 1. Pasang dependensi
npm install

# 2. Jalankan development server Next.js pada port 3000
npm run dev -- -p 3000
```
Akses web admin di: `http://localhost:3000`  
Akun default admin: `admin@gmail.com` / `hakim123`  
*(Catatan Keamanan: Akun admin diisolasi secara ketat dan hanya dapat digunakan untuk masuk ke portal Web Admin; login ke Web App atau Mobile ditolak dengan 403 Forbidden, dan akun admin dikecualikan dari Leaderboard)*

---

### Langkah 5: Menjalankan Aplikasi Mobile Flutter
```bash
cd frontend

# 1. Ambil paket dependensi
flutter pub get

# 2. Jalankan aplikasi pada target perangkat yang diinginkan
flutter run
```

---

## 5. Pengujian & Verifikasi Kualitas (Quality Assurance)

Semua komponen memiliki skrip pengujian untuk memastikan stabilitas kode:

```bash
# 1. Verifikasi Backend Go
cd backend_golang
go test -count=1 ./dto/... ./pkg/... ./helper/... ./middleware/... ./repositories/... ./controllers/... ./services/... ./routes/...

# 2. Verifikasi Web App (TypeScript, Unit Test, Lint, Build)
cd web_app
npx tsc --noEmit
node --experimental-strip-types --test lib/*.test.ts lib/*.test.cjs components/reader/modern-phone-player.test.cjs
npm run lint
npm run build

# 3. Verifikasi Web Admin (TypeScript, Lint, Build)
cd web_admin
npx tsc --noEmit
npm run lint
npm run build

# 4. Verifikasi Mobile Flutter
cd frontend
flutter analyze
flutter test
```

---

## 6. Standar Keamanan & Integritas Data

1. **Transaksi Atomik Moneter**: Semua operasi perubahan saldo (top-up koin, withdrawal pendapatan kreator, unlock episode berbayar, donasi tip) wajib menggunakan transaksi basis data dengan advisory locks untuk mencegah double-spending serentak.
2. **Kerahasiaan Kredensial**: File `.env` pada semua direktori dilarang di-commit ke repositori Git.
3. **Pemberitahuan Aman di Latar Belakang**: Seluruh worker asynchronous (pengiriman notifikasi, audit logging, broadcast pesan) dieksekusi melalui wrapper `helper.SafeGo` guna mencegah server crash akibat panic yang tidak tertangani.
4. **Isolasi Payload Pengguna**: Proyeksi pengguna publik (`dto.PublicUser`) menyaring data sensitif (email, password hash, status koin pribadi) agar tidak bocor ke publik.
5. **Isolasi Portal Administrator & Leaderboard**: Akun dengan role `admin` dibatasi hanya untuk portal Web Admin (`web_admin`). Backend, Next.js Auth API Route, serta Flutter Auth Service menolak akses login admin ke sisi Reader/Author Web & Mobile. Admin juga secara ketat dikecualikan dari agregasi XP, Top Author, dan Top Supporter pada Leaderboard.
