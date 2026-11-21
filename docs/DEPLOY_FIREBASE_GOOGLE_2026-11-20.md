# Handoff deploy Firebase, Google Login, dan perbaikan aplikasi

Pada 21 November Web diperbarui ke `2026.11.21.1` dan API tetap `2026.11.20.2-ae688cb`. APK `1.0.1+2` menggantikan artefak QC terdahulu. [Bukti rilis Web dan APK](STUDIO_UI_AUDIT_2026-11-21.md)

Rilis server berhasil pada **20 November 2026 pukul 19:29:57 WIB**
(`2026-11-20T12:29:57Z`). API dan Web memakai tag
`2026.11.20.2-ae688cb` pada rilis awal. Patch Web berikutnya diterapkan pada
**19:41:43 WIB**, tag `2026.11.20.3`, commit `cd19014`; API tetap pada rilis
sebelumnya tanpa restart tambahan. Konfigurasi Google baru terbaca melalui endpoint
publik dan BFF, serta sender Firebase Cloud Messaging aktif di server.
Login Google oleh pengguna dan penerimaan push pada perangkat fisik belum
teramati pada verifikasi ini.

Dokumen ini memperbarui status operasional sesudah
[laporan audit lokal](LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md) dan
[handoff push](PUSH_NOTIFICATION_HANDOFF_2026-11-20.md).
Pernyataan belum deploy di kedua snapshot sebelumnya tidak menggambarkan
hasil rilis yang dicatat di sini. Aturan operasional tetap mengikuti
[panduan deploy](../deploy/DEPLOY.md).

## Hasil yang terverifikasi

| Bagian | Hasil | Batas bukti |
| --- | --- | --- |
| API Go dan Web Next.js | Container diganti, sehat, restart count `0`. | Status diamati setelah rilis, bukan jaminan bebas semua bug. |
| Admin, Redis, dan tunnel | ID container tetap sama dengan sebelum rilis. | Ketiganya tidak direcreate oleh rilis ini. |
| API publik | `/health` memberi HTTP `200`. | Health tidak membuktikan login Google atau delivery push. |
| Web dan Admin | Halaman login publik keduanya HTTP `200`. | Belum ada login Google pengguna yang diamati. |
| Google config langsung | `/api/v1/auth/google/config` HTTP `200`, dua client ID baru sesuai, `enabled` dan `web_enabled` bernilai `true`. | Respons config tidak melakukan autentikasi pengguna ke Google. |
| Google config melalui BFF | HTTP `200`, konfigurasi sama dengan API langsung. | Tidak ada `client_secret` pada respons. |
| Firebase server | Log startup menunjukkan FCM v1 `AKTIF`; credential terbaca melalui mount baca saja. | Belum ada perangkat terdaftar pada dua akun uji yang diperiksa. |
| Perangkat uji | Akun uji milik operator `27` dan `28` masing-masing memiliki device count `0`. | Pengiriman ke perangkat fisik belum dapat diuji. |

## Source dan batas rilis

- Source server diekstrak memakai `git archive be61142`, dengan perbaikan
  aplikasi pada `ae688cb` dan perbaikan pendahulu pada `5809042`.
- Image API dan Web dibangun dari arsip commit tersebut di workstation.
  Tidak memakai perubahan lokal lain yang masih belum di-commit.
- Server hanya menerima image jadi. Tidak ada build aplikasi di server.
- Backup `.env`, Compose, dan referensi image rollback disimpan di
  `/opt/altverse/releases/2026.11.20.2-ae688cb/backup`.
- Hasil rilis server tercatat di
  `/opt/altverse/releases/2026.11.20.2-ae688cb/deploy-result.json`.
  Salinan metadata hasil deploy lokal tersedia pada
  `.tasks/release-20261120-firebase/deploy-result.json`.
- Rilis ini tidak menambahkan migrasi database baru. Tidak ada reset atau
  down migration dalam prosedur rilis ini.

Percobaan pertama melewati batas tunggu health selama 60 detik dan di-rollback.
Percobaan akhir menggunakan jendela tunggu 180 detik dan lulus. Simpan kedua
kejadian dalam riwayat rilis; hasil akhir tidak menghapus fakta rollback awal.

## Credential Firebase yang terpasang

Credential service account berada di host pada
`/opt/altverse/secrets/firebase-service-account.json`, lalu dipasang baca saja
ke `/run/secrets/firebase-service-account.json` di container API.
Override [docker-compose.firebase.yml](../deploy/docker-compose.firebase.yml)
menetapkan `FIREBASE_CREDENTIALS_FILE` ke path dalam container tersebut.

Metadata izin akhir yang diamati:

| Target | Owner | Izin |
| --- | --- | --- |
| File service account host | UID `100`, GID `101` | `0400` |
| Direktori induk `secrets` | Owner operasional `muse` | `0700` |
| Mount dalam API | Bind mount baca saja | Tidak dapat ditulis oleh container |

Pendekatan ACL sebelumnya belum memberikan keterbacaan yang dibutuhkan.
Sebelum pergantian akhir, ownership file diperbaiki agar UID service API dapat
membacanya. File tidak dibuat world-readable. Jangan mengubah ownership ke
user lain tanpa memeriksa UID proses API sebenarnya.

JSON credential, private key, token OAuth, dan secret tidak dicantumkan pada
dokumen atau image. Nilai lingkungan yang dilindungi dipertahankan pada rilis.
Project FCM tetap **`altverse-b07f9`**.

## Google Login yang dikonfigurasi

Dua OAuth client baru berasal dari project **`altverse-2026`**. Web client dan
Android client disimpan pada konfigurasi `.env` API dengan peran masing-masing.
Respons config langsung serta BFF sesudah perubahan mengembalikan ID yang
sesuai dengan dua berkas owner. ID lengkap tidak perlu disalin ke handoff ini.

Screenshot owner memperlihatkan konfigurasi berikut sudah disimpan:

| Konfigurasi | Nilai |
| --- | --- |
| Authorized JavaScript origin Web | `https://altverse.web.id` |
| Android package | `com.altverse.app` |
| SHA-1 pada registrasi Android | `A1:BA:F5:7F:33:6F:95:4A:C1:02:AC:1C:04:03:CC:DA:51:29:36:13` |

Alur aplikasi menggunakan Google ID token. GIS Web dan SDK Flutter Android
tidak membutuhkan client secret untuk alur ini, sehingga **secret baru tidak
ditambahkan**. Jangan memasukkan secret ke bundle Web, `.env` Flutter, atau
respons `/auth/google/config`.

Kontrak yang perlu dipertahankan:

1. Backend memeriksa audience ID token terhadap client ID yang dikonfigurasi.
2. Flutter memakai **web client ID** dari respons config sebagai
   `serverClientId`. Android client ID menyatakan registrasi aplikasi native,
   bukan pengganti web audience pada parameter tersebut.
3. Project OAuth `altverse-2026` dan project FCM `altverse-b07f9` menjalankan
   fungsi berbeda pada rilis ini. Konfigurasi OAuth baru tidak memindahkan
   project Firebase atau mengganti `google-services.json`.
4. Berkas JSON OAuth native berlabel `installed` saja tidak membuktikan jenis
   client Android. Registrasi package dan SHA di atas didukung screenshot owner;
   autentikasi dari APK tetap perlu diuji pada perangkat.

Authorization-code dengan redirect callback merupakan alur tersendiri yang
membutuhkan pasangan web client ID dan secret yang tepat. Keberhasilannya
tidak diklaim oleh konfigurasi ID token yang dicatat di sini.

## APK dan pemeriksaan perangkat yang tersisa

Artefak APK QC yang sudah dibuat tersedia pada
[altverse-2026.11.20-screen-audit.apk](../scratch/live-e2e-20261120/altverse-2026.11.20-screen-audit.apk).
Metadata terdapat pada
[apk-release.json](../scratch/live-e2e-20261120/apk-release.json).

- Ukuran: `73.783.455` byte.
- SHA-256: `9d1ce95c7e2c880aa4d4f9547793e4ea7adc21a82a5caec8e482ceb9536a1f9e`.
- Package: `com.altverse.app`, minimum Android API `24`, target API `36`.
- Versi: `1.0.0+1`. Ini artefak QC release; distribusi store memerlukan build
  number yang sesuai dengan versi yang sudah pernah didistribusikan.
- Build dibuat dari working tree audit yang mempertahankan patch Settings
  sebelumnya, bukan diklaim berasal dari checkout sepenuhnya bersih.

Pada sesi deploy, `adb devices` tidak menemukan perangkat. Percobaan koneksi
emulator lokal ditolak. Browser interaktif juga tidak menyediakan surface
yang dapat dipakai untuk menyelesaikan login pengguna. Karena itu, konfigurasi
server dan screenshot Console tidak dipakai sebagai bukti login atau delivery.

Pemeriksaan akhir pada perangkat QC owner:

1. Pasang APK QC, login, dan izinkan notifikasi. Uji login Google memakai akun
   owner pada Web serta APK, termasuk pembatalan login dan kembali ke aplikasi.
2. Pastikan akun uji mempunyai satu device target yang terdaftar. Endpoint
   daftar perangkat hanya memperlihatkan metadata yang dimask.
3. Kirim satu notifikasi hanya ke perangkat uji tersebut; periksa foreground,
   background, cold start, dan ketukan menuju halaman yang benar.
4. Logout, lalu pastikan perangkat yang sudah keluar tidak menerima pesan
   akun sebelumnya. Ulangi pergantian akun untuk memeriksa isolasi.

`validate_only` FCM, jika lulus, membuktikan validasi request dan akses ke
Google. Hasil itu tetap tidak membuktikan pesan diterima perangkat.

## Bukti tambahan dari operator rilis

Operator rilis utama menjalankan pemeriksaan berikut sesudah pergantian
container. Validasi server FCM selesai pada **19:33:38 WIB**.

| Pemeriksaan tambahan | Status | Lokasi metadata aman |
| --- | --- | --- |
| API akun QC 27/28: `auth/me`, perangkat, wallet | Enam respons HTTP 200 | `scratch/live-e2e-20261120/post-deploy-smoke.json` |
| Login password dan session Web BFF | HTTP 200; raw token tidak keluar pada JSON login | `scratch/live-e2e-20261120/post-deploy-smoke.json` |
| OAuth service-account dari server | HTTP 200; credential dibaca melalui UID API 100 | `/opt/altverse/releases/2026.11.20.2-ae688cb/fcm-validation.json` |
| FCM `validate_only` dari server | HTTP 200; tidak ada pesan dikirim | `scratch/live-e2e-20261120/deploy-firebase-google.json` |
| Login Google interaktif pengguna | Belum teramati | Belum ada |
| Delivery push perangkat fisik | Belum terverifikasi | Belum ada |

Smoke menemukan header cache API privat ditimpa aturan global Next.js.
Commit `cd19014` memperbaiki konfigurasi header. Regresi memakai pencocokan
konfigurasi dan penggabungan respons Node Next.js yang sebenarnya: empat kasus
gagal sebelum perbaikan, lalu 14 tes terkait lulus; TypeScript, lint bagian
terkait, dan build Docker produksi juga lulus.

Rilis Web `2026.11.20.3` diterapkan pada **19:41:43 WIB**. Pemeriksaan domain
publik sesudahnya membuktikan `/api/proxy/wallet`, `/api/auth/session`, dan
`/api/proxy/auth/google/config` menghasilkan HTTP 200 dengan
`Cache-Control: no-store, private`. Halaman `/login` tetap memakai aturan
revalidasi halaman, dan API `/health` tetap 200. API/Admin/Redis/tunnel tidak
direcreate oleh patch Web ini.

Hasil patch server: `/opt/altverse/releases/2026.11.20.3/deploy-result.json`.
Backup sebelum patch: `/opt/altverse/releases/2026.11.20.3/env.before`.
Karena Compose memakai satu `IMAGE_TAG`, tag `.3` API/Admin diberi alias pada
image identik yang sudah berjalan. Ini tidak mengganti isi atau container
API/Admin. Jalankan deploy mendatang dengan override Firebase agar mount
credential tetap terpasang.

Tidak ada credential, cookie, bearer token, atau isi `.env` pada metadata aman.
