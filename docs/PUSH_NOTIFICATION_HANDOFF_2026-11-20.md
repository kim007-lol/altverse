# Notifikasi perangkat ketika aplikasi ditutup

APK QC terbaru adalah `1.0.1+2`. Konfigurasi Firebase server sudah terpasang dan lulus dry-run. [Matriks uji push di perangkat](QC_ALTVERSE_2026-11-21.md#akun-notifikasi-dan-stabilitas-layar)

**Status terbaru:** credential Firebase sudah dipasang dan FCM server aktif.
Hasil deploy serta batas uji perangkat ada pada
[laporan deploy aktual](DEPLOY_FIREBASE_GOOGLE_2026-11-20.md).

Tanggal audit: 20 November 2026, WIB. Perubahan kode diuji secara lokal. Tidak
ada pengiriman push percobaan ke perangkat pengguna lain dari sesi audit ini.

## Penyebab yang terbukti

1. API produksi berjalan tetapi Firebase credential tidak tersedia dalam
   container: file efektif tidak terbaca dan credential JSON inline kosong.
   Ringkasan startup awal memperlihatkan `NoopPushSender`, bukan sender FCM.
2. Flutter sebelumnya hanya memiliki WebSocket, polling, dan catch-up saat
   kembali ke foreground. Tidak ada dependensi Firebase Messaging, inisialisasi,
   callback background, atau pemanggil registrasi token setelah login.
3. Helper logout lama melakukan POST dengan token kosong. Backend yang benar
   menyediakan DELETE dengan token perangkat sebenarnya; POST kosong ditolak.
4. Android belum mendeklarasikan izin notifikasi Android 13 dan channel yang
   sama dengan payload backend. Konfigurasi push iOS belum terpasang.

Membuka kembali aplikasi lalu melihat popup catch-up tidak membuktikan push
perangkat telah berjalan saat proses Flutter tidak aktif.

## Implementasi yang dibuat

- `FirebasePushService` menginisialisasi Firebase pada Android/iOS, memasang
  entry point background, mendengarkan registrasi/perubahan target, menyinkronkan
  inbox pada pesan foreground, dan memproses ketukan notifikasi dari background
  maupun cold start. Navigasi tetap melalui pemetaan tipe notifikasi yang ada,
  tidak mengeksekusi URL bebas dari payload.
- Ketukan OS yang masih tersimpan setelah pergantian akun harus lolos endpoint
  `POST notifications/:id/read` dengan bearer sesi sekarang sebelum metadata
  dipakai sebagai tujuan. ID wajib desimal positif. Sesi berubah saat verifikasi
  membuat navigasi dibuang; respons gagal/offline membuka inbox akun sekarang.
  Endpoint yang ada juga mengembalikan 404 untuk notifikasi milik sendiri yang
  sudah dibaca, sehingga kasus itu sengaja fallback ke inbox dan tidak diklaim
  sebagai bukti notifikasi milik akun lain. Backend `helper.NoContent` memakai
  JSON sukses HTTP 200, bukan respons kosong 204.
- `PushSessionCoordinator` mengikat hasil async permission/registrasi ke sesi
  aktif. Pergantian akun menghapus binding lama sebelum bearer diganti. Logout
  mengirim DELETE target sebenarnya sebelum token autentikasi dibuang, lalu
  menonaktifkan delivery lokal. Kegagalan push tidak menggagalkan login/logout.
- Foreground catch-up dan realtime memiliki deduplikasi ID agar satu notifikasi
  tidak menambah hitungan/popup dua kali.
- Android meminta izin notifikasi dan membuat channel
  `altverse_high_importance`, selaras dengan backend.
- iOS memperoleh `remote-notification`, entitlement APNs, dan lingkungan APNs
  development untuk Debug serta production untuk Release/Profile.
- Backend mendukung target FID SDK sekarang dan token registrasi lama. Field
  API perangkat tetap `token` untuk kompatibilitas; aplikasi baru memakai
  penanda internal `fid:` yang diterjemahkan menjadi `message.fid`. Token lama
  tetap dikirim melalui `message.token`. Tidak ada perubahan skema database.
- Penolakan payload `INVALID_ARGUMENT` tidak lagi menghapus token yang mungkin
  valid. Penghapusan otomatis hanya untuk kode `UNREGISTERED` terstruktur.
  Body kesalahan OAuth/FCM mentah tidak dimasukkan ke error yang dapat tercatat.

Review akhir mereproduksi race konkret: POST registrasi yang sudah terkirim
dapat selesai setelah DELETE logout. Lifecycle kini menunggu hanya write HTTP
yang benar-benar sudah dimulai, lalu DELETE, lalu mengganti/menghapus bearer.
Menunggu permission atau FID yang belum memulai HTTP tidak menahan logout.
Guard timeout tiga detik di `AuthProvider` dihapus karena timeout Future saja
tidak membatalkan POST dan akan membuka kembali race tersebut. Native
unregister tetap memiliki batas lima detik dan berjalan pada jalur cleanup.

Konsekuensi UX: logout/pergantian akun dapat menunggu request perangkat yang
sedang berjalan. `ApiService` membatasi satu attempt 12 detik, dengan retry
gateway satu kali dan jalur refresh 401; skenario berantai 503 lalu 401 bisa
memakai empat attempt, sekitar 48,35 detik untuk satu operasi, di luar waktu
penyimpanan lokal. DELETE memiliki batas transport yang sama. Ini merupakan
batas konservatif pada gangguan jaringan, bukan durasi normal yang diamati.

Dependensi yang berhasil di-resolve: `firebase_core 5.1.0` dan
`firebase_messaging 17.0.1`. SDK ini memerlukan **Android API 24** dan
**iOS 15**; target minimum aplikasi diselaraskan. Ini menaikkan minimum iOS
dari 13 dan harus diperhitungkan ketika menerbitkan versi mobile.

## Credential owner yang sudah tersedia

`backend_golang/firebase-service-account.json` ada pada workspace owner,
diabaikan Git, bertipe service account, memuat private key/email, dan project-nya
cocok dengan `frontend/android/app/google-services.json`. Pengujian fixture
lokal berhasil mem-parse RSA tanpa memakai endpoint Google. Nilai credential
tidak disalin ke dokumen atau image. `google-services.json` juga diabaikan Git.

API container produksi pada pemeriksaan awal tidak dapat membaca credential
tersebut. Gunakan file milik owner itu melalui secret manager atau bind mount
read-only saat rilis akhir; jangan membuat IAM key baru atau meng-copy file ke
image hanya untuk mengatasi konfigurasi yang hilang.

Override siap ditinjau: `deploy/docker-compose.firebase.yml`. Variabel
`FIREBASE_CREDENTIALS_HOST_FILE` harus menunjuk file absolut yang sudah ada di
server, misalnya `/opt/altverse/secrets/firebase-service-account.json`.
Override menetapkan `FIREBASE_CREDENTIALS_FILE` ke path mount dalam container
dan menolak pembuatan source path kosong secara otomatis.

Sebelum mengaktifkan override, DevOps perlu:

1. Mengirim file lewat kanal privat ke folder `/opt/altverse/secrets`, tanpa
   stdout, shell history, commit, atau log credential.
2. Memeriksa UID/GID service API sebenarnya. Atur izin file agar hanya owner
   operasional dan UID/GID API yang diperlukan dapat membacanya. File tidak
   boleh menjadi world-readable hanya untuk menghindari masalah permission.
3. Memastikan project service account sesuai project aplikasi dan izin
   Firebase Cloud Messaging API tersedia. Jangan mengganti master enkripsi AI
   atau JWT saat memasang credential Firebase.
4. Menggabungkan override dengan Compose Altverse dan rilis API final. Tidak
   perlu merestart database, Redis, tunnel, atau aplikasi lain di host.
5. Memeriksa metadata keterbacaan file dan sender aktif tanpa menampilkan JSON
   credential. Uji kirim hanya ke perangkat uji milik owner yang sudah login.

Contoh setelah file dan izin sudah benar serta image API final tersedia:

```bash
cd /opt/altverse
docker compose -p altverse --env-file .env -f docker-compose.yml -f docker-compose.firebase.yml up -d --no-build --no-deps api
```


Validasi struktur Compose lokal juga lulus dengan `config --no-env-resolution
--quiet`, memakai nilai fixture tanpa memuat `.env` produksi. Pemeriksaan ini
tidak membuktikan file dan permission sudah benar pada server.

Ini contoh perintah rilis akhir, bukan tindakan yang sudah dijalankan oleh
audit. Perubahan Flutter harus dipasang melalui APK/IPA baru; restart backend
tidak menambahkan Firebase ke APK lama yang sudah terpasang.

## iOS dan batas perangkat

Root audit memvalidasi credential owner ke Google: pertukaran OAuth memberi
200 dan FCM `messages:send` dengan `validate_only:true` memberi 200. Tidak ada
pesan yang dikirim ke perangkat. Bukti metadata aman:
`scratch/live-e2e-20261120/firebase-validate-only.json`. Ini membuktikan
credential/project/izin untuk dry-run, bukan keberhasilan delivery fisik atau
bahwa credential sudah terpasang pada container produksi.

`frontend/ios/Runner/GoogleService-Info.plist` belum ada pada workspace. Untuk
rilis iOS, owner perlu menyediakan konfigurasi aplikasi Firebase yang benar,
memasukkannya ke target Runner, mengaktifkan Push Notifications pada provisioning
profile, dan memasang key/certificate APNs yang sesuai pada project Firebase.
Entitlement dalam source saja tidak menggantikan pengaturan Apple/Firebase itu.
Build iOS tidak dijalankan di Windows.

Android `force stop` dari Settings dan pembatasan baterai/OEM dapat menghentikan
penerimaan sampai aplikasi dibuka lagi. iOS yang di-force-quit juga memiliki
batasan callback background. Tidak ada klaim callback Dart bisa melewati aturan
OS. Pengujian harus membedakan aplikasi di-background, diswipe dari recents,
dan di-force-stop dari Settings.

## Pengujian dan kriteria akhir

Regresi logout yang salah terbukti gagal sebelum fix: mock backend menolak
POST token kosong dengan 422. Setelah perbaikan, DELETE target sebenarnya lulus.
Kasus sesi berakhir saat FCM sedang menyelesaikan token, permission ditolak,
refresh tanpa login, urutan logout, serta pergantian akun turut diuji. Duplikasi
frame realtime juga terbukti menambah unread dua kali sebelum guard, lalu lulus.

Go: pengujian baru membuktikan FID dan token lama memakai field yang tepat,
payload error tidak menghapus device, dan error tidak memuat body upstream.
Seluruh `go test ./services -count=1` lulus setelah perubahan. Android debug APK
berhasil dibangun dengan Firebase. Jumlah tes menyeluruh/analyzer dan build
release final dicatat pada laporan audit utama setelah seluruh batch dibekukan.

Validasi fisik yang tetap diperlukan setelah rilis pasangan API/APK:

1. Login pada perangkat uji owner dan izinkan notifikasi. Periksa registrasi
   perangkat melalui API yang hanya memperlihatkan mask.
2. Background-kan aplikasi, kirim satu notifikasi ke akun uji itu, dan pastikan
   OS menampilkan satu notifikasi. Ulangi cold start; ketuk untuk membuka target.
3. Uji foreground: inbox/popup disinkronkan satu kali, tanpa notifikasi ganda.
4. Logout lalu kirim hanya ke akun uji lama; perangkat yang sudah keluar tidak
   boleh menampilkan pesan akun itu. Login akun uji lain dan ulangi isolasi.
5. Pisahkan kegagalan izin OS, konfigurasi project, key APNs, jaringan perangkat,
   dan penolakan FCM. Jangan menyimpulkan delivery berhasil hanya dari HTTP 200
   pendaftaran perangkat atau keberhasilan compile.

Tidak ada bukti delivery ke perangkat fisik pada audit ini, sehingga notifikasi
saat aplikasi ditutup belum ditandai sebagai end-to-end terverifikasi.

## Referensi primer

- [Firebase Flutter client setup](https://firebase.google.com/docs/cloud-messaging/flutter/client)
- [Flutter menerima pesan background](https://firebase.google.com/docs/cloud-messaging/flutter/receive)
- [FCM HTTP v1 Message: `fid` dan `token`](https://firebase.google.com/docs/reference/fcm/rest/v1/projects.messages#Message)
- SDK terpasang: `firebase_messaging-17.0.1/lib/src/messaging.dart`, method
  `register`, `unregister`, dan stream `onRegistered`/`onUnregistered`. Dokumen
  SDK menyatakan `onRegistered` mengembalikan FID sebagai target direct-send.
