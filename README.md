# AU Reader V2

Platform baca webtoon/komik dengan sistem coin, gamifikasi (misi, badge, XP,
season), aplikasi Flutter untuk reader/author, dan panel admin Next.js.

> Dokumen lama di root repo (`BUG_REPORT.md`, `TODO.md`, `MISSIONS_*.md`, dll.)
> berasal dari era backend Laravel dan **tidak lagi menjadi acuan**. Sumber
> kebenaran ada di kode `backend_golang/`, `frontend/`, dan `web_admin/`.

## Stack

| Bagian | Teknologi |
| --- | --- |
| API | Go 1.25, Gin, GORM + PostgreSQL (pgx), Redis |
| Storage | Cloudflare R2 (S3-compatible), image proxy bawaan |
| Pembayaran | Midtrans Snap + webhook bertanda tangan |
| Aplikasi | Flutter (provider, go_router, http, just_audio) |
| Admin | Next.js 16, React 19, TanStack Query, Zustand, Tailwind v4 |

## Struktur

```
backend_golang/   # API Go: cmd, config, controllers, services, repositories,
                  # models, migrations/*.sql, pkg/{r2,cache,midtrans,platformsettings}
frontend/         # Aplikasi Flutter (core/ + features/)
web_admin/        # Panel admin Next.js (app/dashboard/*)
```

## Kebutuhan

- Go 1.25+
- PostgreSQL 14+
- Redis 7+ (dipakai cache/rate limit/WebSocket)
- Flutter 3.41+ / Dart 3.11+
- Node.js 20+ dan npm
- Opsional: kredensial Cloudflare R2 dan Midtrans

## 1. Backend (port 8080)

```bash
cd backend_golang
cp .env.example .env      # sesuaikan DB, Redis, JWT, R2, Midtrans
```

Buat database (default `au_reader_go`), lalu terapkan migrasi SQL **berurutan**.
Tidak ada migration runner bawaan; gunakan `psql` atau `golang-migrate`:

```bash
# Linux/macOS/Git Bash
for f in migrations/*.up.sql; do psql "$DATABASE_URL" -f "$f" || break; done
```

```powershell
# PowerShell
Get-ChildItem migrations\*.up.sql | Sort-Object Name | ForEach-Object {
  psql $env:DATABASE_URL -f $_.FullName
}
```

Beberapa tabel/kolom terbaru (`adm_audit_logs`, `soc_collections`,
`trx_withdrawals.coins`, `gam_user_badges.is_pinned`) juga disinkronkan lewat
`AutoMigrate` saat server pertama kali dijalankan.

Jalankan API:

```bash
go run ./cmd/main.go
```

Lalu seed data awal (idempoten, aman diulang):

```bash
go run ./cmd/seed/main.go
```

Seed membuat:

- Admin default `admin@aureader.com` / `Admin@1234`
  (override dengan `ADMIN_NAME`, `ADMIN_EMAIL`, `ADMIN_PASSWORD`).
- 8 misi aktif yang cocok dengan kode activity backend (daily + weekly).
- 9 badge dengan kondisi yang benar-benar dievaluasi `badge_service.go`.
- Season aktif 30 hari, hanya jika belum ada season aktif.

Helper Windows: `START_BACKEND.bat` (menyalin `.env.example` bila `.env` belum
ada) dan `SETUP_PROJECT.bat` untuk menyiapkan dependensi ketiga bagian.

## 2. Aplikasi Flutter

```bash
cd frontend
flutter pub get
flutter run
```

`frontend/.env` (atau `.env.example`) menentukan alamat API:

```dotenv
# Emulator Android
API_BASE_URL=http://10.0.2.2:8080/api/v1
API_IMAGE_URL=http://10.0.2.2:8080

# Desktop / emulator iOS / HP fisik via WiFi
# API_BASE_URL=http://127.0.0.1:8080/api/v1
# API_BASE_URL=http://<IP_LAN_PC>:8080/api/v1
```

Fallback di kode juga memakai port **8080**. Login sebagai reader untuk melihat
misi; role author memiliki dashboard author.

## 3. Panel admin

```bash
cd web_admin
npm install
cp .env.example .env.local   # NEXT_PUBLIC_API_URL=http://127.0.0.1:8080/api/v1
npm run dev
```

Buka `http://localhost:3000`, login dengan akun admin hasil seed. Access token
berlaku 15 menit dan di-refresh otomatis oleh axios interceptor; refresh token
berlaku 7 hari dan dicabut saat logout.

## Konfigurasi penting

- **Port**: backend default `8080` (`APP_PORT`). Jangan tertukar dengan port
  Flutter/admin.
- **Midtrans**: top-up memanggil Snap API dan membutuhkan `MIDTRANS_SERVER_KEY`.
  Tanpa key, endpoint top-up membalas 503 (tidak lagi mengembalikan URL palsu).
  Webhook `/webhooks/midtrans` memverifikasi signature SHA512 dan menolak
  notifikasi bila server key kosong.
- **R2**: bila kredensial kosong, upload/avatar/banner membalas 503 dan image
  proxy nonaktif; fitur baca tetap berjalan.
- **Platform settings** (`sys_settings.platform_settings`): minimum penarikan,
  fee platform, kurs coin→IDR, dan batas tip harian dibaca jalur uang. Mode
  maintenance **ditegakkan**: request pembaca dibalas 503, sementara panel
  admin, auth, webhook Midtrans, `/health`, dan WebSocket tetap terbuka agar
  admin bisa mematikan mode ini dan pembayaran berjalan tetap settle.
- **Aturan uang ke aplikasi**: `GET /wallet` ikut mengirim `coin_to_idr_rate`,
  `min_withdrawal_coins`, `min_withdrawal_idr`, `platform_fee_percent` dan
  `max_tips_per_day`. Flutter membacanya lewat `core/utils/money_rules.dart`
  (fallback 80 / 1.000 coin / 20%, diuji di `frontend/test/money_rules_test.dart`)
  sehingga angka di layar tidak lagi asumsi.
- **Role**: `reader`, `author`, `admin`. Endpoint `/admin/*` dijaga role admin.

## Build & test

```bash
# Backend
cd backend_golang
go build ./...
go test ./...

# Flutter
cd frontend
flutter analyze
flutter test

# Admin
cd web_admin
npm run lint
npm run build
```

## Catatan keamanan

- Jangan commit file `.env` berisi kredensial. `frontend/.env` sudah dilepas
  dari index git (`git rm --cached`), tetap ada di disk untuk pengembangan
  lokal, dan diabaikan `.gitignore`. Jangan `git add -f` file itu.
- Semua endpoint uang (top-up, withdrawal, unlock, tip) memakai transaksi
  atomik/idempoten di backend. Batas tip harian dihitung **di dalam** transaksi
  dengan advisory lock per pengirim, jadi dua request serentak tidak bisa
  melampaui batas. Jangan menambah penulisan saldo di luar service transaksi.
- Pekerjaan latar (broadcast, notifikasi tip, penghitung view, subscriber Redis
  WebSocket) dijalankan lewat `helper.SafeGo` agar panic tidak menjatuhkan
  proses API. Jangan memakai `go func()` telanjang di jalur request.
