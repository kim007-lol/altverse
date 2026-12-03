# Runbook DevOps: rilis AI Router Altverse, 20 November 2026

Runbook ini memuat prosedur rilis dan impor. Rilis awal serta impor owner tercatat pada 20 November. [Status rilis dan matriks QC](QC_ALTVERSE_2026-11-21.md)

Status dokumen: panduan eksekusi untuk engineer DevOps. Penyusunan dan pengujian
pada sesi ini bersifat **lokal saja**. Dokumen ini bukan bukti bahwa deployment,
migrasi database aktif, atau pendaftaran credential produksi sudah dilakukan.

Ikuti [aturan deploy proyek](../deploy/DEPLOY.md) dan
[DATABASE_GUARD](../DATABASE_GUARD.md). Panduan ini melengkapi bagian AI dengan
fakta kode saat ini. Status infrastruktur bertanggal 10 November pada panduan
lama harus diperiksa kembali oleh DevOps, bukan dianggap kondisi server hari ini.

Handoff implementasi: [AI Provider Routing](AI_PROVIDER_ROUTING_HANDOFF_2026-11-20.md).
Hasil pengujian provider dari mesin lokal dituju oleh
[laporan penerimaan lokal](AI_PROVIDER_LOCAL_ACCEPTANCE_2026-11-20.md).
Laporan tersebut memuat seluruh 16 label key, konfigurasi kelima provider,
lokasi paket DPAPI owner, serta perintah PLAN dan import yang telah diuji.
Gunakan hasil finalnya sebelum mengaktifkan pasangan provider/model. Respons
`/models` atau HTTP 200 saja belum membuktikan output cocok untuk Author Studio.

## 1. Batas rilis dan persiapan

1. Tetapkan commit rilis, tag image baru, tag/image ID sebelumnya, penanggung
   jawab, jendela rilis, dan kriteria rollback. Jangan memakai `latest`.
2. Bangun image di PC/CI yang disetujui. Server hanya menerima image jadi.
   Jangan menjalankan `docker build` atau `docker compose build` di server.
3. Rilis routing ini membutuhkan **API Go dan Web Admin yang selaras**. Web
   author/reader dan Flutter tetap menggunakan endpoint AI author yang sama;
   kirim rilis client terpisah bila commit yang dipilih juga mengubah client.
4. Semua perintah server dibatasi folder `/opt/altverse`, Compose project
   `altverse`, dan service yang disebut. Jangan mengubah stack tetangga.
5. Inventaris nama variabel, versi, dan kesiapan dependency tanpa menampilkan
   isi `.env`, `docker inspect .Config.Env`, credential, token login, atau dump
   database ke terminal/log bersama. Hindari `docker compose config` tanpa
   penyaringan karena hasil interpolasinya dapat memuat secret.
6. Jangan menyalin `deploy/.env.example` secara utuh menjadi konfigurasi rilis.
   Field credential R2 yang sebelumnya terisi telah dikosongkan; riwayat Git
   tidak tercabut oleh perubahan tersebut. Rotasi akses R2 melalui Cloudflare
   dan pengelolaan secret owner, pertahankan master enkripsi AI serta akses
   object lama, lalu validasi upload/read/delete yang diizinkan. Jangan memakai
   nilai credential dari template atau mencetaknya ke laporan.

Contoh perintah berikut memakai Bash/WSL. Variabel tag dan service PostgreSQL
adalah nilai rilis yang ditetapkan DevOps, bukan nilai produksi yang telah
diverifikasi sesi ini.

## 2. Pertahankan master enkripsi dan konfigurasi server

Wiring di `backend_golang/cmd/main.go` memakai `AI_STUDIO_ENCRYPTION_KEY` untuk
credential router serta payload AI privat di R2. Jika kosong, wiring memakai
`JWT_SECRET` sebagai fallback. Karena itu, **jangan mengganti salah satunya
secara sembarang setelah ada data AI terenkripsi**.

- Pertahankan nilai efektif master lama beserta backup aman di luar repository.
- Jika sebelumnya memakai fallback JWT, pengisian master baru yang berbeda juga
  merupakan perubahan kunci enkripsi dan dapat membuat data lama tidak terbaca.
- Master khusus acak hanya boleh dibuat untuk instalasi yang dipastikan belum
  memiliki data AI terenkripsi, atau melalui rencana migrasi enkripsi terpisah.
- Rotasi API key provider melalui Admin berbeda dari rotasi master enkripsi.
  Menambah/mengganti API key tidak memerlukan restart atau perubahan skema.

| Variabel | Tindakan DevOps |
| --- | --- |
| `APP_ENV` | Gunakan `production`; jangan melemahkan pemeriksaan TLS dengan mode development. |
| `DATABASE_URL` | Pertahankan database Altverse yang benar; koneksi pgx memakai direct/session sesuai panduan deploy. |
| `JWT_SECRET` | Pertahankan secret kuat yang sudah berlaku, termasuk bila masih menjadi master fallback AI. |
| `AI_STUDIO_ENCRYPTION_KEY` | Pertahankan master efektif lama. Jangan dimasukkan ke image, browser, atau berkas versi. |
| `AI_STUDIO_TIMEOUT_SECONDS` | Batas total routing dari wiring saat ini; default 90 detik, batas router maksimum 120 detik. |
| `AI_STUDIO_ALLOW_LOCAL_ENDPOINT` | Tetap `false` untuk produksi. Endpoint privat/loopback bukan tujuan provider produksi. |
| `TRUSTED_PROXIES` | IP/CIDR peer proxy yang benar-benar menghubungi API; lihat bagian berikutnya. |
| `ALLOWED_ORIGINS` | Origin HTTPS aplikasi/Admin yang diizinkan sesuai konfigurasi CORS lingkungan. |
| `R2_*` | Pertahankan koneksi bucket dan akses privat yang sudah dipakai payload AI. |
| `AI_STUDIO_API_KEY`, `AI_STUDIO_MODEL`, `AI_STUDIO_ENDPOINT` | Hanya jalur legacy sebelum pool Admin pertama diaktifkan; bukan tempat menaruh pool baru. |

Setelah key Admin pertama disimpan, router masuk mode `managed`. Jangan
mengandalkan fallback legacy ketika semua key Admin habis, dijeda, atau dihapus.
Perubahan mode bukan alasan menambahkan ulang secret ke client.

### TLS di belakang Cloudflare Tunnel/reverse proxy

Endpoint pengelolaan provider membutuhkan HTTPS. Untuk koneksi origin HTTP,
middleware menerima `X-Forwarded-Proto: https` hanya dari peer yang terdaftar di
`TRUSTED_PROXIES`. Default khusus endpoint secret hanya mempercayai loopback;
default Gin yang lebih luas tidak menggantikan pemeriksaan ini.

Inspeksi metadata jaringan yang tidak memuat secret di server:

```bash
cd /opt/altverse
docker inspect --format '{{range .NetworkSettings.Networks}}{{println .IPAddress}}{{end}}' altverse-tunnel
docker network inspect altverse-net --format '{{range .IPAM.Config}}{{println .Subnet}}{{end}}'
```

Tetapkan CIDR berdasarkan peer yang benar-benar terlihat oleh API. Pada topologi
Compose, itu biasanya IP internal container tunnel, bukan IP publik pengguna
atau seluruh daftar IP Cloudflare. Untuk satu peer gunakan `/32` atau `/128`;
jika alamat container berubah, pakai alokasi tetap atau subnet khusus yang
aksesnya memang dibatasi sebagai proxy tepercaya, lalu verifikasi ulang.

Jangan memakai `0.0.0.0/0`, `::/0`, atau seluruh jaringan privat sebagai jalan
pintas. Proxy wajib menetapkan ulang forwarded proto dari koneksi yang dipercaya.
Jangan membuka port API ke publik untuk mengatasi respons `426`.

## 3. Backup sebelum DDL atau perubahan konfigurasi

1. Simpan salinan aman `.env` server dengan izin `600`, tanpa mencetak isinya.
   Catat keberhasilan backup master, bukan nilainya. Simpan juga Compose dan
   image ID tiap service yang sedang berjalan.
2. Backup database Altverse dan verifikasi arsip bisa dibaca. Backup skema
   `public` memuat credential **terenkripsi**, sehingga tetap perlu dilindungi.
3. Pastikan perlindungan/retensi object R2 privat tetap berlaku. Backup DB saja
   tidak memulihkan payload R2 atau menggantikan master enkripsi.

Contoh memakai profil libpq yang sudah disiapkan DevOps di lokasi privat;
password tidak ditulis pada argumen proses atau riwayat shell:

```bash
cd /opt/altverse
umask 077
backup_stamp=$(date +%Y%m%d-%H%M%S)
cp -p .env "backups/env-${backup_stamp}.private"
chmod 600 "backups/env-${backup_stamp}.private"
cp -p docker-compose.yml "backups/compose-${backup_stamp}.yml"
docker inspect --format '{{.Image}}' altverse-api > "backups/api-image-${backup_stamp}.txt"
docker inspect --format '{{.Image}}' altverse-admin > "backups/admin-image-${backup_stamp}.txt"
docker inspect --format '{{.Image}}' altverse-web > "backups/web-image-${backup_stamp}.txt"
pg_dump --dbname='service=altverse-production' --format=custom --schema=public --file="backups/public-${backup_stamp}.dump"
test -s "backups/public-${backup_stamp}.dump"
pg_restore --list "backups/public-${backup_stamp}.dump" > "backups/public-${backup_stamp}.list"
sha256sum "backups/public-${backup_stamp}.dump" > "backups/public-${backup_stamp}.dump.sha256"
```

`altverse-production` adalah nama profil contoh yang harus mengarah ke DB
Altverse. Gunakan klien PostgreSQL yang sesuai dengan versi server. Jangan
mencoba restore ke database aktif hanya untuk memeriksa backup.

## 4. Skema: baseline, 000030, lalu 000031

Repo mempunyai seri `000001` sampai `000031`. DevOps harus merekonsiliasi
baseline database tujuan dengan catatan migrasi/inspeksi skema milik lingkungan.
Sesi ini tidak menginspeksi status migrasi produksi.

Perubahan pendahulu yang relevan jika server tertinggal:

| Migrasi | Cakupan |
| --- | --- |
| `000024_create_usr_role_profiles.up.sql` | Profil peran pengguna. |
| `000025_unify_au_classic_studio_and_r2_gc.up.sql` | Struktur Studio Classic dan pengelolaan object media. |
| `000026_modern_episode_snapshots.up.sql` | Snapshot episode Modern. |
| `000027_classic_panel_client_uid.up.sql` | Identitas panel Classic. |
| `000028_classic_series_templates.up.sql` | Template series Classic. |
| `000029_add_episode_external_link.up.sql` | Sumber episode tautan eksternal. |
| `000030_create_ai_studio_series_memory.up.sql` | Memori/session/job/pemakaian AI dan pointer object privat. |
| `000031_create_ai_provider_routing.up.sql` | Pengaturan pool, provider, credential terenkripsi, dan lease routing. |

Periksa juga semua predecessor yang lebih lama jika baseline belum lengkap.
Jangan mengeksekusi ulang seluruh folder SQL secara buta atau menyimpulkan
semua migrasi lama aman dibungkus satu transaksi.

Pada startup API sekarang, urutannya adalah `EnsureSchema`,
`EnsureAIStudioSchema`, lalu `EnsureAIRoutingSchema`, sebelum HTTP listener.
Dua bootstrap AI memakai SQL embedded yang diuji identik dengan `000030` dan
`000031`, serta gagal menyalakan API bila bootstrap AI gagal. Ini bukan runner
yang otomatis mencatat semua nomor migrasi lama.

Pilihan rilis yang disarankan: DBA menerapkan dua berkas additive yang telah
ditinjau sebelum pergantian API, memakai salinan dari commit rilis. Contoh dari
workstation DevOps dengan profil DB privat:

```bash
psql 'service=altverse-production' -X --set=ON_ERROR_STOP=1 --single-transaction --file=backend_golang/migrations/000030_create_ai_studio_series_memory.up.sql
psql 'service=altverse-production' -X --set=ON_ERROR_STOP=1 --single-transaction --file=backend_golang/migrations/000031_create_ai_provider_routing.up.sql
```

Bootstrap API selanjutnya tetap berjalan secara idempoten. Alternatifnya,
izinkan bootstrap menjalankan dua DDL AI setelah backup dan pemeriksaan hak
akses DDL; pantau startup sampai sehat. Jangan melewati pemeriksaan baseline.
Image API hanya memuat binary dan SQL migrasi, bukan CLI `psql`/`migrate` khusus;
jangan mengarang perintah migration runner di dalam image tersebut.

Tidak ada reset, down migration, penghapusan tabel/data, atau perubahan master
enkripsi dalam prosedur ini.

## 5. Build dan pengiriman image

Jalankan QA sesuai commit rilis di PC/CI: tes Go termasuk package `aiauthor`,
services/repositories/security/schema; tes Admin; `npx tsc --noEmit`; lint bagian
yang berubah; serta build produksi. Pengujian PostgreSQL opt-in hanya boleh
memakai database QC milik pengujian, bukan database aktif.

Contoh dari root repo pada PC/CI, dengan tag rilis unik yang disetujui:

```bash
release_tag=2026.11.20.N
public_api=https://api.altverse.web.id/api/v1
docker build -t "altverse-api:${release_tag}" ./backend_golang
docker build --build-arg "NEXT_PUBLIC_API_URL=${public_api}" -t "altverse-admin:${release_tag}" ./web_admin
docker save "altverse-api:${release_tag}" "altverse-admin:${release_tag}" | zstd -T0 -10 -o "altverse-ai-${release_tag}.tar.zst"
sha256sum "altverse-ai-${release_tag}.tar.zst" > "altverse-ai-${release_tag}.tar.zst.sha256"
```

`NEXT_PUBLIC_API_URL` dibakar ke JavaScript saat build. Mengubah env container
Admin saja tidak memperbaiki bundle yang terlanjur menunjuk localhost. Browser
Admin dan base URL API produksi sama-sama harus HTTPS. Jangan membawa bundle
fixture lokal ke produksi.

Kirim arsip dan checksum melalui kanal deploy yang sudah disetujui ke
`/opt/altverse/images/`. Verifikasi checksum sebelum `docker load`; jangan
menjalankan build di server. Pertahankan image lama untuk rollback.

## 6. Pergantian API dan Admin di server

Compose saat ini memakai **satu `IMAGE_TAG` bersama** untuk API, Admin, dan Web.
Untuk rilis yang hanya mengubah API/Admin, jangan membuat future recreate Web
mencari tag yang belum tersedia. Salah satu cara tanpa membangun ulang Web
adalah memberi alias tag rilis baru pada **image ID Web yang sedang berjalan**.
Itu mempertahankan isi image Web lama; Web tidak perlu direstart untuk rilis ini.

```bash
cd /opt/altverse
release_tag=2026.11.20.N
docker tag "$(docker inspect --format '{{.Image}}' altverse-api)" "altverse-api:rollback-${release_tag}"
docker tag "$(docker inspect --format '{{.Image}}' altverse-admin)" "altverse-admin:rollback-${release_tag}"
docker tag "$(docker inspect --format '{{.Image}}' altverse-web)" "altverse-web:rollback-${release_tag}"
docker tag "$(docker inspect --format '{{.Image}}' altverse-web)" "altverse-web:${release_tag}"
cd images
sha256sum --check "altverse-ai-${release_tag}.tar.zst.sha256"
zstd -dc "altverse-ai-${release_tag}.tar.zst" | docker load
cd /opt/altverse
```

Setelah backup, DDL, env master/proxy, dan image siap, ubah hanya `IMAGE_TAG` pada
`.env` dengan editor/secret manager yang disetujui. Pertahankan seluruh secret.
Jangan menimpa `.env` dengan file dari mesin dev.

```bash
docker compose -p altverse --env-file .env -f docker-compose.yml up -d --no-build --no-deps api
docker compose -p altverse --env-file .env -f docker-compose.yml ps api
docker compose -p altverse --env-file .env -f docker-compose.yml logs --tail=80 api
docker compose -p altverse --env-file .env -f docker-compose.yml up -d --no-build --no-deps admin
docker compose -p altverse --env-file .env -f docker-compose.yml ps api admin
```

Tinjau log hanya pada terminal operator yang aman; jangan menyalin raw log
bersama secret ke laporan. Jika Web memang ikut berubah, bangun dan kirim image
Web baru dari commit yang sama, jangan memakai alias image lama, lalu recreate
service `web` secara terpisah sesudah API siap. Redis dan tunnel tidak perlu
direstart hanya karena perubahan router.

## 7. Import credential dan aktivasi melalui Admin HTTPS

1. Buka `https://admin.altverse.web.id/dashboard/settings` dengan akun Admin.
   Jangan menaruh provider key pada browser author/reader atau file versi.
2. Gunakan credential owner yang disimpan terpisah dari repository. Prosedur
   import aman lokal dan lokasi penyimpanan owner diserahkan melalui kanal
   privat; runbook ini tidak memuat nilainya.
3. Cocokkan provider, model, endpoint lengkap, batas output, timeout, kapasitas,
   dan dukungan gambar dengan laporan penerimaan lokal final. Untuk provider
   baru, mulai dari nonaktif sampai pemeriksaan kecil berhasil.
4. Artifact final mendukung lima format: `openai_compatible` (Chat Completions,
   instruksi `developer`), `openai_compatible_system` (endpoint sama, instruksi
   `system` eksplisit), `openai_responses` (`/v1/responses`), `anthropic`, dan
   `gemini`. Cocokkan daftar `supported_kinds`, pilihan Admin, serta kontrak
   rilis. OneAI yang diuji membutuhkan format system; Xingchi membutuhkan
   Responses tetapi masih ditolak izin client dan tetap dijeda. Jangan mengubah
   `kind` lewat SQL atau menyamar sebagai client lain untuk melewati pembatasan.
5. Tambah key dengan label pengenal yang tidak berisi secret. Uji koneksi
   mengirim permintaan kecil dan dapat memakai kuota. HTTP 200 tetap harus
   diikuti pemeriksaan schema output dan hasil author/reader yang sesuai.
6. Aktifkan hanya pasangan yang lulus. Penambahan, jeda, penggantian, dan
   penghapusan key/provider berlaku pada permintaan berikutnya tanpa restart
   backend, build ulang, atau migrasi DB tambahan. Request yang sudah berjalan
   tetap dapat menyelesaikan proses dengan revisi sebelumnya.

Gunakan `deploy/import-ai-providers.ps1` dari akun Windows owner. Default PLAN
tidak melakukan login/network. `-Apply` hanya boleh dijalankan setelah smoke
API/Admin HTTPS lulus; ia meminta sesi Admin, membuat konfigurasi baru dijeda,
mengecek `data.ok=true` untuk key yang diminta aktif, serta melakukan read-back.
Instruksi lengkap dan lokasi paket ada pada laporan inventory. Jangan menyalin
paket DPAPI ke Linux dengan asumsi paket itu dapat didekripsi di server.

Target snapshot lokal: **5 provider, 16 key, 11 aktif, 5 dijeda**. Seluruh lima
key Xingchi tetap masuk inventory agar dapat dikelola di Admin. Aktivasi saat
deploy mengikuti probe terbaru, bukan memaksakan hasil tanggal 20 November.

## 8. Smoke test dan penerimaan

| Pemeriksaan | Hasil yang harus diamati |
| --- | --- |
| API | `GET https://api.altverse.web.id/health` memberi 200; API tidak restart berulang dan bootstrap AI tidak gagal. |
| Transport Admin | Halaman dan request API HTTPS; tidak ada 426 dari peer tunnel yang benar. Forwarded proto dari peer tidak dipercaya tetap ditolak. |
| Otorisasi | Reader/author tidak dapat mengelola endpoint `/api/v1/admin/ai/*`. |
| Respons daftar | `GET /api/v1/admin/ai/providers` terautentikasi mengembalikan mask, status, `health_status`, dan `pool`, tanpa plaintext key/ciphertext/diagnosis upstream. Header `Cache-Control` tetap `no-store, private`. |
| Model/protokol | `supported_kinds` dan form sesuai artifact; model menerima format output sistem dan batas output yang dikonfigurasi. Input gambar hanya dikirim ke model yang telah diverifikasi mendukungnya. |
| Rotasi | Pada lingkungan uji, request berturut-turut menggunakan key yang layak; cap konkurensi dan revisi tetap berlaku. Jangan menghabiskan token nyata hanya untuk membuktikan round robin. |
| Fallback sebagian | Simulasi limit/invalid di staging mengalihkan request yang aman untuk diulang ke key lain; satu job tidak memakai key yang sama berulang. |
| Pool habis | Staging menampilkan `limited`, `exhausted`, atau `unavailable` sesuai sebab; jumlah key dan pesan Admin selaras. Tidak ada spinner/retry tanpa batas. |
| Cooldown | `next_retry_at`/`cooldown_until` tampil WIB; itu akhir jeda percobaan, bukan janji reset saldo/kuota harian. Jika tidak diketahui, UI mengatakannya. |
| Jeda | Key/provider nonaktif tidak dipilih; `health_status` terakhir tetap terlihat agar alasan limit/penolakan tidak hilang. |
| Author Web/Flutter | State/job endpoint lama tetap dikonsumsi; kegagalan provider memberi pesan aman dan draf tetap dapat dipakai. Uji proposal, apply/undo, dan reader pada karya uji milik operator. |
| Operasional | Menambah/mengganti key terlihat pada refresh Admin tanpa restart; field secret kembali kosong dan secret tidak tersimpan di DOM/storage/riwayat respons. |

State pool yang sah: `ready`, `degraded`, `busy`, `limited`, `exhausted`,
`unavailable`, `paused`, `unconfigured`. Field `configured` sendiri bukan bukti
semua provider sedang sehat; lihat `pool` dan kesehatan tiap key.

Router membatasi percobaan per job dan total timeout. Kegagalan ambigu setelah
request dikirim tidak otomatis diulang agar tidak menggandakan biaya. Saat tidak
ada rute, hasil author memakai pesan aman; bentuk respons dapat berupa job yang
berakhir gagal atau penolakan sebelum job, sesuai tahapnya. Jangan menetapkan
semua kejadian tersebut harus memiliki satu status HTTP yang sama.

Jangan menjeda seluruh pool produksi atau menghabiskan kuota nyata untuk
menciptakan skenario outage. Pakai fixture/staging untuk kasus semua key habis.
Pantau segera sesudah rilis, setelah 15 menit, dan kembali setelah beban normal.
Catat versi, waktu, operator, hasil smoke, dan batas bukti tanpa secret.

## 9. Rollback aplikasi tanpa merusak database

Jika API tidak sehat, transport Admin rusak, atau alur kritis gagal, hentikan
aktivasi/import baru dan kembali ke image API/Admin sebelumnya yang dicatat.
Karena migrasi AI additive, biarkan tabel/index/data baru tetap ada.

1. Pertahankan master enkripsi, konfigurasi koneksi, dan backup yang sama.
2. Ubah hanya `IMAGE_TAG` pada `.env` ke `rollback-<tag rilis>` yang sudah
   disiapkan untuk ketiga image, lalu recreate hanya API/Admin. Tag Web cadangan
   menunjuk image yang sama dengan Web sebelum rilis. Alternatifnya kembalikan
   tag rilis sebelumnya jika seluruh image pasangan untuk tag itu tersedia.
   Jangan menimpa tag build yang gagal dengan image berbeda karena akan
   mengaburkan identitas artifact saat investigasi.
3. Jalankan health, login, dan smoke utama lagi; laporkan alasan rollback.
4. Jangan menjalankan `.down.sql`, reset, menghapus credential/tabel, atau
   restore massal ke DB aktif. Pemulihan data bukan langkah rollback rutin.

Contoh rollback image memakai tag cadangan yang dibuat sebelum rilis:

```bash
cd /opt/altverse
# IMAGE_TAG di .env telah diubah operator ke rollback-2026.11.20.N.
docker compose -p altverse --env-file .env -f docker-compose.yml up -d --no-build --no-deps api admin
docker compose -p altverse --env-file .env -f docker-compose.yml ps api admin
```

Tidak ada penghapusan image, volume, object R2, atau data DB dalam runbook ini.
Kesiapan deployment final tetap harus ditandai DevOps berdasarkan artifact
final dan verifikasi lingkungan tujuan, bukan berdasarkan keberadaan dokumen.
