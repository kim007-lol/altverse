# DEPLOY.md, Panduan Deploy Altverse (AU Reader V2)

**Stage 21 November 2026:** LIVE API/Web/Admin `2026.11.21.5` dari `377a118` (17.43.40 WIB), API 60/60 dan smoke 15/15 lulus. APK/AAB lama `1.0.2+3` juga dari `377a118`. Baseline patch auth mobile `c9b2226` serta source lintas stack `working-tree 2026-11-21T20:31:00+07:00` (basis `c9b2226`) masih lokal; migrasi `000033` (moderasi) dan `000034` (i18n paralel) belum diterapkan. **Build APK/AAB, build image dan deploy ditahan atas instruksi owner sampai ada izin baru.** [Status, bukti dan panduan QC](../docs/QC_ALTVERSE_2026-11-21.md)

Dokumen ini adalah sumber kebenaran cara deploy Altverse ke server-kimm.
Dokumen ini dipakai setiap kali deploy pertama, update, maupun rollback.
Kalau ada langkah di dokumen ini yang bertabrakan dengan perintah langsung
terbaru dari Hakim, perintah Hakim yang menang, dan dokumen ini wajib
diperbarui di commit yang sama.

Pembaca utama dokumen ini: AI agent yang mengeksekusi deploy.
Pemilik sistem: Ngabdullah Hakim.

Status rilis, alur pembayaran, dan seri migrasi diselaraskan per 21 November 2026. Port default Web User adalah 3001 dan Admin 3000.

---

## 1. Ringkasan sistem

Altverse adalah platform baca AU (AU Classic dan Modern Phone interaktif)
dengan sistem coin, gamifikasi, aplikasi Flutter, dan panel admin Next.js.

| Bagian | Teknologi | Keterangan |
| --- | --- | --- |
| API | Go 1.25, Gin, GORM, PostgreSQL (pgx), Redis | Folder repo: `backend_golang/` |
| Web admin | Next.js 16, React 19, TypeScript, TanStack Query, Radix UI, Tailwind | Folder repo: `web_admin/`, port default 3000 |
| Web app | Next.js 16, React 19, TypeScript, Tailwind, Zustand | Folder repo: `web_app/`, web reader dan author studio, port default 3001 |
| Mobile | Flutter | Konsumen API, tidak dideploy ke server ini |
| Database | PostgreSQL (saat ini Supabase) | Lihat Bab 9 |
| Storage file | Cloudflare R2 | Bukan disk server |
| Pembayaran | QRIS manual untuk top-up koin dan Author Pro | Unggah bukti dan verifikasi. [Alur dan QC pembayaran](../docs/QC_ALTVERSE_2026-11-21.md#qris-manual-pengelolaan-seri-dan-author-pro) |

Domain dan rute publik:

| Hostname | Tujuan | Service di belakang tunnel |
| --- | --- | --- |
| `api.altverse.web.id` | Backend Go, dikonsumsi semua frontend | `api`, port internal 8080 |
| `admin.altverse.web.id` | Panel admin Next.js | `admin`, port internal 3000 |
| `altverse.web.id` | Web app Next.js (reader dan author studio) | `web`, port internal 3001 |

Base URL API untuk semua klien produksi: `https://api.altverse.web.id/api/v1`

---

## 2. Arsitektur deploy

```
Flutter / Browser
      |
      v
Cloudflare (DNS + Tunnel "altverse-api", IP server tidak pernah publik)
      |
      +-- api.altverse.web.id ----> api    (Go, 8080)
      +-- admin.altverse.web.id --> admin  (Next.js, 3000)
      +-- altverse.web.id --------> web    (Next.js, 3001)
                                          |
                        +-----------------+------------------+
                        v                                    v
                 db (PostgreSQL, profile)            redis (cache)
                 hanya aktif di mode lokal           selalu lokal
```

Prinsip arsitektur:

1. Satu Docker Compose project bernama `altverse`, terisolasi total.
   Container, network, dan volume semuanya berprefix `altverse`.
2. Tunnel Cloudflare jalan sebagai container `tunnel` di network yang sama,
   jadi ingress menunjuk nama service (`http://api:8080` dan seterusnya),
   bukan localhost.
3. Tidak ada container yang membuka port ke host, kecuali pengecualian
   yang ditulis eksplisit di dokumen ini. Akses publik hanya lewat tunnel,
   koneksinya outbound dari server.
4. Database dan Redis tidak dipakai bersama sistem lain. Altverse tidak
   menyentuh database Tracker dan tidak menyentuh database KawanSistem.
5. File upload pergi ke Cloudflare R2. Disk server hanya untuk image,
   volume database lokal (mode lokal), log, dan backup.

Sistem lain yang hidup di server yang sama dan TIDAK BOLEH disentuh:

| Sistem | Folder | Compose project | Catatan |
| --- | --- | --- | --- |
| UTBK Tracker | `/opt/tracker` | `tracker` | 11 container, database zero-touch |
| KawanSistem | `/home/server-kimm/bangunkode` | `bangunkode` | Container bk-api, bk-web, bk-db, bk-tunnel |
| Agent Hub dan Panel Kim | folder masing-masing | terpisah | Bukan urusan deploy Altverse |

---

## 3. Fakta infrastruktur yang sudah terpasang

Per 10 November 2026, sudah dibuat dan terverifikasi oleh Agent Kim:

Cloudflare (akun yang sama dengan domain Hakim lain, dikelola lewat API,
bukan dashboard):

- Zone: `altverse.web.id`, Zone ID `eccd2870f67d1aac76ff01b810be4b36`,
  plan Free, status aktif sejak 10 Nov 2026 pukul 15.30 WIB.
- Nameserver di registrar DomainMurah sudah menunjuk Cloudflare:
  `arely.ns.cloudflare.com` dan `owen.ns.cloudflare.com`.
- Tunnel: nama `altverse-api`,
  ID `2f153f63-cd2c-4828-a807-8f8dab033418`, remotely managed
  (konfigurasi ingress diatur lewat API, bukan file lokal).
- DNS, semuanya CNAME proxied ke
  `2f153f63-cd2c-4828-a807-8f8dab033418.cfargotunnel.com`:
  `api.altverse.web.id`, `admin.altverse.web.id`, `altverse.web.id`.
- Ingress saat ini (sementara, sebelum deploy pertama):
  api ke `http://localhost:8080`, admin ke `http://localhost:3000`,
  apex ke `http://localhost:3001`, catch-all 404.
  Pada deploy pertama ingress WAJIB diganti ke bentuk nama service
  di Bab 7 langkah 6.

Server-kimm (hasil inspeksi read-only 10 Nov 2026):

- Akses SSH kerja: user `muse`, lewat Tailscale `100.101.217.24`
  (ProxyCommand memakai `~/workspace/tools/ts_connect.py`).
  Jalur cadangan `ssh.kimm.my.id` lewat cloudflared, kadang lambat.
- Folder proyek Altverse: `/opt/altverse` (status: menunggu pembuatan,
  lihat Bab 7 langkah 1).
- Port host yang sudah terpakai sistem lain: 22 (SSH),
  `127.0.0.1:5432` (Postgres Tracker), `127.0.0.1:18090` (bk-web),
  20241 dan 8899 (layanan internal). Port 8080, 3000, 3001 bebas
  di host, dan pada arsitektur final memang tidak dipakai di host.
- Disk total 58G, terpakai 42 persen saat inspeksi.
- User `muse` ada di grup `docker` dan `sudo`. Menulis ke `/opt`
  butuh sudo dan sudo selalu meminta password Hakim.

---

## 4. Aturan keras, berlaku untuk setiap agent dan setiap deploy

1. Kesehatan server nomor satu. DILARANG build atau compile apa pun
   di server-kimm, termasuk `docker build` dan `docker compose build`.
   Semua image dibangun di PC dev. Server hanya menerima image jadi.
2. DILARANG menjalankan service di luar Compose project `altverse`
   untuk kebutuhan Altverse. Tidak ada systemd unit baru, tidak ada
   proses `go run` atau `npm run` yang dibiarkan hidup di host.
3. DILARANG menyentuh sistem lain: jangan menghentikan, me-restart,
   mengubah, atau membaca database proyek `tracker` dan `bangunkode`.
   Perintah docker selalu dibatasi dengan `-p altverse` atau
   `--project-name altverse` dan nama service Altverse.
4. DILARANG `docker system prune` dan penghapusan image atau volume
   tanpa izin eksplisit Hakim. Image rollback adalah jaring pengaman,
   bukan sampah.
5. Perubahan state server di luar folder `/opt/altverse` dan di luar
   Compose project `altverse` butuh izin eksplisit Hakim terlebih dulu.
   File tunggal di atas sekitar 10 MB yang dibuat manual di server
   juga butuh izin.
6. Kredensial tidak pernah ditulis di dokumen ini, di repo, di image,
   di log, atau di chat. Semua rahasia tinggal di file `.env` di server
   dengan izin 600. Token tunnel diambil lewat API dan ditulis langsung
   ke `.env` server tanpa pernah ditampilkan.
7. Semua urusan Cloudflare dikerjakan lewat API (konektor
   custom.cloudflare), jangan meminta Hakim login ke dashboard
   Cloudflare.
8. Setiap deploy yang mengubah database wajib didahului backup yang
   terverifikasi bisa dibaca (Bab 8 langkah 2).
9. Kalau ragu antara lanjut atau berhenti, berhenti dan laporkan ke
   Hakim. Deploy yang tertunda lebih murah daripada produksi yang rusak.
10. Laporan ke Hakim ditulis dalam Bahasa Indonesia, padat, tanpa
    karakter em dash.

---

## 5. Struktur folder

Di repo (PC dev):

```
backend_golang/     # API Go, berisi Dockerfile sendiri
web_admin/          # Panel admin Next.js, berisi Dockerfile sendiri
web_app/            # Web app Next.js (reader dan author studio), berisi Dockerfile sendiri
deploy/
  docker-compose.yml
  .env.example
  DEPLOY.md         # dokumen ini tinggal di root repo atau folder deploy
```

Di server (`/opt/altverse`):

```
/opt/altverse/
  docker-compose.yml   # salinan dari repo, satu-satunya file compose aktif
  .env                 # rahasia, izin 600, tidak ada di git
  images/              # tar image yang ditransfer masuk, dibersihkan berkala
  backups/             # dump database pra-deploy dan pra-migrasi
  logs/                # catatan deploy (tanggal, tag image, hasil verifikasi)
```

---

## 6. Standar image: kecil, multi-stage, tanpa sampah build

Aturan umum:

- Setiap aplikasi wajib multi-stage build. Stage akhir hanya berisi
  hasil build dan runtime minimal, tidak ada compiler, tidak ada
  source lengkap, tidak ada `node_modules` dev.
- Setiap folder aplikasi wajib punya `.dockerignore` yang mengecualikan
  minimal: `.git`, `node_modules`, `.next`, `.env`, `*.log`, folder
  build lokal.
- Tag image selalu berbentuk `nama:YYYY.MM.DD.N`, contoh
  `altverse-api:2026.11.10.1`. Tag `latest` tidak dipakai sebagai
  acuan deploy.
- Ukuran target: image API Go maksimal sekitar 40 MB, image Next.js
  maksimal sekitar 200 MB. Kalau jauh di atas itu, periksa layer
  dengan `docker history` atau `dive` sebelum deploy.

### 6.1 Dockerfile backend Go, taruh di `backend_golang/Dockerfile`

```dockerfile
# syntax=docker/dockerfile:1
FROM golang:1.25-alpine AS builder
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o /out/api ./cmd/main.go

FROM alpine:3.20
RUN apk add --no-cache ca-certificates tzdata \
 && addgroup -S app && adduser -S app -G app
WORKDIR /app
COPY --from=builder /out/api ./api
COPY migrations ./migrations
USER app
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/health || exit 1
CMD ["./api"]
```

Catatan:

- `ca-certificates` wajib ada untuk koneksi HTTPS API ke R2, Google, FCM, dan provider AI yang dikonfigurasi.
- Folder `migrations` ikut disalin karena migrasi dijalankan dari
  container one-off memakai image yang sama (Bab 8).
- Binary seed tidak masuk image produksi. Seed hanya untuk deploy
  pertama dan dijalankan mengikuti catatan Bab 7 langkah 8.

### 6.2 Dockerfile Next.js, pola sama untuk `web_admin` dan `web_app`

Syarat di kode: `next.config` wajib berisi `output: "standalone"`.
Tanpa itu image membengkak dan pola ini tidak bekerja.

```dockerfile
# syntax=docker/dockerfile:1
FROM node:20-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci

FROM node:20-alpine AS builder
WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY . .
ARG NEXT_PUBLIC_API_URL
ENV NEXT_PUBLIC_API_URL=$NEXT_PUBLIC_API_URL
RUN npm run build

FROM node:20-alpine AS runner
WORKDIR /app
ENV NODE_ENV=production PORT=3000 HOSTNAME=0.0.0.0
RUN addgroup -S nodejs && adduser -S nextjs -G nodejs
COPY --from=builder /app/public ./public
COPY --from=builder --chown=nextjs:nodejs /app/.next/standalone ./
COPY --from=builder --chown=nextjs:nodejs /app/.next/static ./.next/static
USER nextjs
EXPOSE 3000
CMD ["node", "server.js"]
```

Catatan penting: `NEXT_PUBLIC_API_URL` dibakar saat build, bukan saat
container jalan. Image admin dan web app produksi WAJIB dibangun
dengan `--build-arg NEXT_PUBLIC_API_URL=https://api.altverse.web.id/api/v1`.
Lupa langkah ini berarti frontend produksi diam diam menembak localhost.

Soal port: Dockerfile memakai default `PORT=3000`. Itu pas untuk
web admin. Untuk web app, service `web` di compose menimpa
`PORT=3001` lewat environment, sesuai port default `web_app`
di repo, jadi ingress menunjuk `http://web:3001`.

### 6.3 docker-compose.yml standar, taruh di `deploy/docker-compose.yml`

```yaml
name: altverse

services:
  api:
    image: altverse-api:${IMAGE_TAG}
    container_name: altverse-api
    restart: unless-stopped
    env_file: .env
    environment:
      APP_PORT: "8080"
      DATABASE_URL: ${DATABASE_URL}
      REDIS_ADDR: redis:6379
    depends_on:
      redis:
        condition: service_healthy
    networks: [altverse-net]
    logging:
      driver: json-file
      options: { max-size: "10m", max-file: "3" }

  admin:
    image: altverse-admin:${IMAGE_TAG}
    container_name: altverse-admin
    restart: unless-stopped
    networks: [altverse-net]
    logging:
      driver: json-file
      options: { max-size: "10m", max-file: "3" }

  web:
    image: altverse-web:${IMAGE_TAG}
    container_name: altverse-web
    restart: unless-stopped
    environment:
      PORT: "3001"
    networks: [altverse-net]
    logging:
      driver: json-file
      options: { max-size: "10m", max-file: "3" }

  tunnel:
    image: cloudflare/cloudflared:latest
    container_name: altverse-tunnel
    restart: unless-stopped
    command: tunnel --no-autoupdate run --token ${TUNNEL_TOKEN}
    depends_on: [api, admin, web]
    networks: [altverse-net]
    logging:
      driver: json-file
      options: { max-size: "10m", max-file: "3" }

  redis:
    image: redis:7-alpine
    container_name: altverse-redis
    restart: unless-stopped
    command: redis-server --appendonly yes
    volumes:
      - altverse-redisdata:/data
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 10s
      timeout: 3s
      retries: 5
    networks: [altverse-net]
    logging:
      driver: json-file
      options: { max-size: "10m", max-file: "3" }

  # Database lokal. TIDAK jalan selama DATABASE_URL menunjuk Supabase.
  # Aktifkan hanya saat migrasi ke lokal (Bab 9) dengan:
  #   docker compose --profile local-db up -d db
  db:
    image: postgres:17-alpine
    container_name: altverse-db
    restart: unless-stopped
    profiles: ["local-db"]
    environment:
      POSTGRES_DB: au_reader_go
      POSTGRES_USER: altverse_app
      POSTGRES_PASSWORD: ${LOCAL_DB_PASSWORD}
    volumes:
      - altverse-pgdata:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U altverse_app -d au_reader_go"]
      interval: 10s
      timeout: 5s
      retries: 5
    networks: [altverse-net]
    logging:
      driver: json-file
      options: { max-size: "10m", max-file: "3" }

networks:
  altverse-net:
    name: altverse-net

volumes:
  altverse-pgdata:
    name: altverse-pgdata
  altverse-redisdata:
    name: altverse-redisdata
```

Catatan compose:

- Versi mayor image `postgres` di service `db` wajib disamakan dengan
  versi mayor Postgres di proyek Supabase yang sedang dipakai. Contoh
  di atas memakai 17. Cek dulu di dashboard Supabase bagian
  Settings, Database, lalu sesuaikan sebelum migrasi lokal.
- Di pengembangan lokal PC, Redis repo biasa jalan di port 6380
  untuk menghindari bentrok. Itu urusan lokal saja. Di server,
  Redis Altverse selalu internal di network compose sebagai
  `redis:6379` dan tidak dipetakan ke host.
- Redis sengaja lokal sejak hari pertama. Redis isinya cache, rate
  limit, dan pub/sub WebSocket, tidak ada data permanen yang perlu
  dimigrasi, jadi tidak ada alasan menaruhnya di cloud.
- Tidak ada satu pun `ports:` di compose ini. Itu disengaja. Kalau
  suatu hari butuh akses debug, tambahkan pemetaan `127.0.0.1` saja
  untuk service terkait, atas izin Hakim, dan cabut lagi sesudahnya.

### 6.4 Variabel .env di server

File `/opt/altverse/.env`, izin 600, tidak pernah masuk git atau image.

| Variabel | Isi |
| --- | --- |
| `IMAGE_TAG` | Tag image yang sedang aktif, contoh `2026.11.10.1` |
| `TUNNEL_TOKEN` | Token tunnel altverse-api, diambil lewat API Cloudflare saat deploy pertama |
| `DATABASE_URL` | Sekarang: connection string Supabase mode session atau direct, port 5432. Dilarang mode transaction port 6543 karena driver pgx bentrok dengan prepared statement. Nanti: connection string ke service `db` |
| `JWT_SECRET` dan secret refresh token | Acak panjang, digenerate di server |
| `R2_*` | Kredensial Cloudflare R2. Kosong berarti fitur upload membalas 503, itu perilaku yang benar |
| `MIDTRANS_SERVER_KEY` | Khusus webhook Midtrans lama. Nilai kosong membuat webhook lama ditolak. Top-up QRIS manual memakai jalur checkout tersendiri. |
| `LOCAL_DB_PASSWORD` | Diisi hanya saat mode database lokal diaktifkan |
| `ADMIN_NAME`, `ADMIN_EMAIL`, `ADMIN_PASSWORD` | Hanya untuk seed deploy pertama. Password default seed di README repo WAJIB ditimpa dan diganti lagi sesudah login pertama |

---

## 7. Prosedur deploy pertama kali

Jalankan berurutan. Setiap langkah punya syarat lanjut.

1. **Buat folder di server.** User `muse` tidak bisa menulis ke `/opt`,
   jadi Hakim menjalankan satu perintah ini sendiri di server:

   ```bash
   sudo mkdir -p /opt/altverse/{images,backups,logs} && sudo chown -R muse:muse /opt/altverse
   ```

   Sesudah itu semua pekerjaan folder bisa dilakukan user `muse`
   tanpa sudo lagi.

2. **Taruh file deploy.** Salin `docker-compose.yml` dari folder
   `deploy/` repo ke `/opt/altverse/docker-compose.yml`. Buat
   `/opt/altverse/.env` dari `.env.example`, isi semua variabel
   Bab 6.4, lalu `chmod 600 /opt/altverse/.env`.

3. **Ambil token tunnel.** Lewat API Cloudflare, ambil token untuk
   tunnel ID `2f153f63-cd2c-4828-a807-8f8dab033418`, tulis langsung
   ke nilai `TUNNEL_TOKEN` di `.env` server. Token tidak boleh
   ditampilkan di chat, log, atau tangkapan layar.

4. **Build tiga image di PC dev** (Bab 6 untuk Dockerfile-nya):

   ```bash
   docker build -t altverse-api:2026.11.10.1 ./backend_golang
   docker build --build-arg NEXT_PUBLIC_API_URL=https://api.altverse.web.id/api/v1 -t altverse-admin:2026.11.10.1 ./web_admin
   docker build --build-arg NEXT_PUBLIC_API_URL=https://api.altverse.web.id/api/v1 -t altverse-web:2026.11.10.1 ./web_app
   ```

   Sesuaikan tanggal dan nomor urut tag dengan hari deploy.

5. **Uji lokal singkat di PC, pakai perintah QA resmi repo:**
   backend `go test ./dto/... ./services/...`, web app dan web admin
   masing-masing `npx tsc --noEmit`, dan build Docker-nya sendiri
   harus sukses bersih. Flutter hanya diuji (`flutter analyze` dan
   `flutter test`) bila rilis mobile ikut berubah, itu di luar
   deploy server. Jangan kirim image yang belum lolos di PC.

6. **Kirim image ke server.** Cara baku: satu tar terkompresi.

   ```bash
   docker save altverse-api:2026.11.10.1 altverse-admin:2026.11.10.1 altverse-web:2026.11.10.1 | zstd -T0 -10 -o altverse-images.tar.zst
   sha256sum altverse-images.tar.zst
   ```

   Transfer file ke `/opt/altverse/images/` di server lewat jalur
   yang sama dengan koneksi SSH kerja, lalu di server verifikasi
   checksum dan muat:

   ```bash
   sha256sum altverse-images.tar.zst
   zstd -dc altverse-images.tar.zst | docker load
   ```

   Alternatif yang juga sah: push ke registry privat (GHCR) dari PC
   dan `docker pull` di server. Pilih satu cara dan pakai konsisten.

7. **Jalankan migrasi database** mengikuti Bab 8, karena ini deploy
   pertama maka semua file `migrations/*.up.sql` dijalankan berurutan
   (seri migrasi mencapai `000031` pada 21 November 2026, ikuti nomor
   terakhir yang ada di checkout rilis)
   ke database yang ditunjuk `DATABASE_URL` (saat ini Supabase).

8. **Seed data awal, hanya sekali.** Jalankan seeder dari PC dev
   dengan `DATABASE_URL` menunjuk database produksi yang sama
   (saat mode Supabase ini bisa dilakukan dari PC karena database
   memang di cloud). Seeder idempoten. Sesudah seed, login admin
   dengan akun hasil seed, lalu ganti password admin saat itu juga.

9. **Nyalakan stack.** Di server, dari `/opt/altverse`:

   ```bash
   docker compose up -d
   docker compose ps
   ```

   Semua service Altverse harus Up, redis harus healthy.

10. **Ganti ingress tunnel ke nama service** lewat API Cloudflare
    (menggantikan ingress localhost sementara):

    - `api.altverse.web.id` ke `http://api:8080`
    - `admin.altverse.web.id` ke `http://admin:3000`
    - `altverse.web.id` ke `http://web:3001`
    - catch-all tetap `http_status:404`

11. **Verifikasi penuh** mengikuti Bab 10. Deploy pertama dinyatakan
    selesai hanya kalau semua baris verifikasi lolos.

12. **Catat deploy** di `/opt/altverse/logs/`: tanggal, tag image,
    siapa yang deploy, hasil verifikasi. Lalu laporkan ke Hakim
    dengan format Bab 12.

---

## 8. Prosedur update rutin, ini yang paling sering dipakai

Dipakai setiap kali ada perubahan kode yang mau naik ke produksi,
untuk service apa pun. Urutannya tidak boleh ditukar.

1. **Tentukan cakupan.** Service mana yang berubah: api, admin, web,
   atau kombinasi. Hanya service yang berubah yang dibangun ulang
   dan di-recreate. Perubahan di satu service bukan alasan
   me-restart service lain.
2. **Backup dulu bila menyentuh database.** Kalau update membawa
   file migrasi baru atau mengubah data:
   - Mode Supabase: `pg_dump` skema `public` dari Supabase, simpan
     ke `/opt/altverse/backups/` di server dengan nama berisi tanggal.
   - Mode lokal: `pg_dump` dari container `db` Altverse.
   Periksa file dump tidak kosong dan bisa dibaca `pg_restore -l`
   atau `head`. Backup yang belum terverifikasi sama dengan tidak
   punya backup.
3. **Build image baru di PC dev** dengan tag tanggal baru, jalankan
   uji QA resmi service tersebut di PC (backend:
   `go test ./dto/... ./services/...`, Next.js: `npx tsc --noEmit`).
   Catat ukuran image
   (`docker images`). Kalau ukuran melonjak jauh dari target Bab 6,
   selidiki dulu, jangan langsung kirim.
4. **Kirim dan muat image** ke server dengan cara yang sama seperti
   Bab 7 langkah 6. Verifikasi checksum sebelum `docker load`.
5. **Tandai jaring pengaman rollback.** Di server, SEBELUM recreate,
   tandai image yang sedang berjalan sebagai rollback bertanggal:

   ```bash
   docker tag altverse-api:TAG_LAMA altverse-api:rollback-YYYYMMDD
   ```

   Sesuaikan nama service dan tanggal. Langkah ini tidak boleh
   dilewati dengan alasan apa pun.
6. **Jalankan migrasi baru, bila ada,** sebelum container api baru
   dinyalakan. Migrasi berjalan memakai image api baru sebagai
   container one-off yang menunjuk database yang sama, menjalankan
   file `migrations/*.up.sql` baru secara berurutan. Jangan pernah
   mengedit file migrasi lama yang sudah pernah jalan di produksi,
   selalu buat file migrasi baru.
7. **Naikkan versi.** Ubah `IMAGE_TAG` di `/opt/altverse/.env` ke
   tag baru, lalu recreate hanya service yang berubah:

   ```bash
   docker compose up -d --no-build api
   ```

   Ganti `api` dengan nama service yang relevan. Flag `--no-build`
   wajib ada sebagai pengingat bahwa server tidak membangun apa pun.
8. **Verifikasi** mengikuti Bab 10, minimal untuk service yang
   berubah plus `/health` API.
9. **Catat dan laporkan** seperti Bab 7 langkah 12 dan Bab 12.
10. **Bersihkan dengan rem.** File tar image di folder `images/`
    boleh dihapus sesudah deploy terverifikasi dan berumur lebih
    dari 7 hari. Image docker lama dan image rollback TIDAK dihapus
    tanpa izin Hakim.

### 8.1 Rollback

Dipakai saat verifikasi gagal atau produksi bermasalah sesudah update.

1. Kembalikan `IMAGE_TAG` di `/opt/altverse/.env` ke tag sebelum
   update, atau arahkan image service ke tag `rollback-YYYYMMDD`.
2. `docker compose up -d --no-build <service>`.
3. Verifikasi ulang Bab 10.
4. Soal database, hati hati: rollback aplikasi tidak otomatis
   mengembalikan skema. Kalau migrasi yang bermasalah bersifat
   aditif (tabel atau kolom baru), biasanya aman membiarkan skema
   dan cukup rollback aplikasi. Kalau migrasi bersifat destruktif,
   pemulihan data dari backup Bab 8 langkah 2 hanya boleh dilakukan
   atas persetujuan eksplisit Hakim karena data yang masuk sesudah
   backup akan hilang.
5. Laporkan kejadian rollback ke Hakim apa adanya: versi gagalnya,
   gejala, dan versi yang sekarang jalan.

---

## 9. Database: Supabase sekarang, lokal kemudian

Strategi yang sudah diputuskan Hakim: database Altverse saat ini
memakai Supabase, dan suatu saat bisa pindah ke PostgreSQL lokal di
server-kimm seperti Tracker. Supaya perpindahan itu murah, aturan
berikut berlaku sejak sekarang:

1. Backend hanya mengenal `DATABASE_URL`. Tidak ada alamat database
   yang ditulis di kode.
2. Tidak ada klien yang berbicara langsung ke Supabase. Flutter,
   admin, dan web app semuanya lewat API Go.
3. Dilarang bergantung pada fitur khas Supabase: jangan pakai
   Supabase Auth (auth Altverse adalah JWT sendiri), jangan pakai
   Supabase Storage (file di R2), jangan jadikan RLS sebagai lapisan
   keamanan (otorisasi hidup di middleware Go), jangan pakai skema
   `auth`, `storage`, `realtime`, dan jangan pakai ekstensi eksotis.
   Ekstensi yang aman: `pgcrypto` dan `uuid-ossp`.
4. Semua perubahan skema adalah file SQL di `migrations/`, berurutan,
   tidak pernah edit manual lewat dashboard tanpa file migrasi.
5. Latihan yang dianjurkan berkala: restore dump Supabase ke
   PostgreSQL docker di PC dev. Migrasi yang sudah pernah dilatih
   bukan lagi teori.

Playbook migrasi ke lokal, saat harinya tiba:

1. Samakan versi mayor image `postgres` di compose dengan versi
   Postgres Supabase.
2. Backup penuh Supabase dan verifikasi.
3. `docker compose --profile local-db up -d db`, tunggu healthy.
4. Restore dump skema `public` ke database `au_reader_go` lokal.
5. Jalankan semua migrasi sampai terbaru, biarkan AutoMigrate
   menyinkronkan sisanya saat API pertama kali jalan.
6. Ganti `DATABASE_URL` ke service `db`, restart service `api` saja.
7. Smoke test: health, login, daftar cerita, buka satu cerita,
   saldo wallet terbaca benar.
8. Supabase dipertahankan apa adanya selama minimal 2 minggu
   sebagai jalan rollback. Rollback migrasi sama dengan
   mengembalikan `DATABASE_URL` dan me-restart `api`.

---

## 10. Checklist verifikasi sesudah deploy

Semua harus lolos. Satu gagal berarti deploy belum selesai,
dan Bab 8.1 menjadi pertimbangan pertama.

- [ ] `docker compose ps` di `/opt/altverse`: semua service Up,
      redis healthy, tidak ada container restart berulang.
- [ ] `docker compose logs --tail=50 api`: tidak ada panic, tidak ada
      error koneksi database atau Redis.
- [ ] `curl https://api.altverse.web.id/health` membalas 200.
- [ ] Login admin berhasil di `https://admin.altverse.web.id`,
      dashboard terbuka, data terbaca dari API.
- [ ] `https://altverse.web.id` terbuka, daftar cerita tampil.
- [ ] Dari aplikasi Flutter atau REST client: login reader berhasil,
      `GET /wallet` membalas angka yang masuk akal.
- [ ] Dalam staging, katalog paket QRIS manual dapat dibuka, order dapat
      dibuat, bukti dapat diunggah, dan verifikasi memperbarui saldo atau Pro
      satu kali. [QC pembayaran](../docs/QC_ALTVERSE_2026-11-21.md#qris-manual-pengelolaan-seri-dan-author-pro)
- [ ] Sistem tetangga tidak tersentuh: sekilas `docker ps` umum
      menunjukkan container `tracker` dan `bangunkode` tetap Up
      seperti sebelum deploy. Cukup lihat, jangan diubah.

---

## 11. Troubleshooting ringkas

| Gejala | Penyebab paling mungkin | Langkah |
| --- | --- | --- |
| Semua hostname membalas 530 | Container tunnel tidak jalan atau token salah | Cek `docker compose ps` dan log `tunnel`, pastikan TUNNEL_TOKEN untuk tunnel ID yang benar |
| Hostname membalas 502 | Ingress menunjuk service atau port yang salah, atau service tujuan mati | Cek ingress lewat API, cek log service tujuan |
| Satu web membalas 404 untuk semua halaman | Kemungkinan ingress masih bentuk localhost sementara | Ganti ingress ke nama service sesuai Bab 7 langkah 10 |
| API restart berulang | Env kurang, DATABASE_URL salah, atau Redis belum healthy | Baca log api baris pertama yang error, periksa `.env`, jangan menebak |
| API gagal konek database dari Supabase | Connection string mode transaction port 6543 | Ganti ke mode session atau direct port 5432 |
| Frontend produksi memanggil localhost | Image dibangun tanpa build-arg NEXT_PUBLIC_API_URL | Build ulang image frontend dengan build-arg yang benar, deploy ulang service itu saja |
| Image transfer lama sekali | Image kegemukan atau tar tidak dikompresi | Periksa ukuran per layer, pastikan multi-stage dan standalone, kompres dengan zstd |
| Disk server menipis | Tar image dan image lama menumpuk | Laporkan ke Hakim, jangan prune tanpa izin |
| Deploy api sukses tapi data aneh | Migrasi belum jalan atau jalan tidak berurutan | Cek tabel migrasi dan isi folder migrations, jalankan yang tertinggal, jangan edit migrasi lama |

---

## 12. Format laporan deploy ke Hakim

Sesudah setiap deploy atau update, laporkan dalam format ini,
Bahasa Indonesia, padat, tanpa em dash:

```
Deploy Altverse selesai / gagal, <tanggal jam WIB>
Service: <api / admin / web>
Tag image: <lama> ke <baru>
Migrasi: <tidak ada / file yang dijalankan>
Verifikasi: <baris checklist Bab 10 yang lolos dan yang gagal>
Rollback: <tidak perlu / dilakukan ke tag ...>
Catatan: <hal yang perlu diketahui Hakim, termasuk yang belum beres>
```

Kejujuran laporan lebih penting daripada laporan yang terdengar
bagus. Kegagalan yang dilaporkan lengkap selalu lebih baik daripada
keberhasilan yang dibesar besarkan.

---

## 13. Status terakhir saat dokumen ini ditulis

Sudah selesai per 10 November 2026:

- Domain `altverse.web.id` aktif di Cloudflare, nameserver delegasi
  selesai, DNS tiga hostname terdaftar proxied ke tunnel.
- Tunnel `altverse-api` dibuat dan ingress sementara terpasang.
- Arsitektur isolasi, standar image, dan strategi database diputuskan
  dan tertulis di dokumen ini.

Belum dilakukan, menunggu urutannya:

- Pembuatan folder `/opt/altverse` di server, menunggu satu perintah
  sudo dari Hakim (Bab 7 langkah 1).
- Deploy pertama seluruh stack (Bab 7).
- Penggantian ingress dari bentuk localhost ke nama service, bagian
  dari deploy pertama.
