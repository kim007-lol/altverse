# Runbook hardening dan penerapan Android, 21 November 2026

Status penerapan dan bukti QC berada pada [dokumen QC tunggal](QC_ALTVERSE_2026-11-21.md). Runbook ini melengkapi [prosedur deploy](../deploy/DEPLOY.md). QRIS manual dan teks Kebijakan Privasi dipertahankan sesuai cakupan owner.

**Stage 21 November 2026:** LIVE API/Web/Admin `2026.11.21.5` dari `377a118` (17.43.40 WIB), API 60/60 dan smoke 15/15 lulus. APK/AAB lama `1.0.2+3` juga dari `377a118`. Baseline patch auth mobile `c9b2226` serta source lintas stack `working-tree 2026-11-21T20:31:00+07:00` (basis `c9b2226`) masih lokal; migrasi `000033` (moderasi) dan `000034` (i18n paralel) belum diterapkan. **Build APK/AAB, build image dan deploy ditahan atas instruksi owner sampai ada izin baru.**

APK/AAB yang tersedia belum memuat patch Google/consent/delete terbaru. Langkah rilis dan perintah historis di bawah tidak boleh dijalankan selama penahanan. Sesudah izin baru, verifikasi source dan kedua migrasi additive `000033` (moderasi) serta `000034` (bila backend bilingual disertakan), lalu tentukan versionCode berikutnya sebelum distribusi.

## Prasyarat dan urutan rilis

1. Simpan image, konfigurasi, serta backup PostgreSQL sebelum menerapkan perubahan. Pertahankan `JWT_SECRET`, master enkripsi AI, credential R2, Firebase, dan pool provider yang sudah aktif.
2. Produksi sudah memakai [migrasi additive 000032](../backend_golang/migrations/000032_playstore_safety_and_auth_hardening.up.sql). Setelah ada izin rilis baru, tinjau dan terapkan migrasi `.up.sql` milik commit rilis, termasuk [000033](../backend_golang/migrations/000033_account_moderation_visibility.up.sql) untuk moderasi sementara serta [000034](../backend_golang/migrations/000034_add_user_language_preference.up.sql) untuk bahasa akun bila source backend bilingual ikut dirilis. Rilis yang memuat backend bilingual saat ini wajib meninjau dan menerapkan keduanya, bukan hanya `000033`. Migrasi tidak menghapus atau menggabungkan laporan lama. Pending report baru diserialisasi per pelapor melalui row lock, dengan indeks pencarian partial. Jangan menjalankan `*.down.sql`.
3. Rilis Go dan Web dari commit yang diuji. Gunakan Compose dengan override Firebase read-only yang sudah terpasang. Tetapkan `APP_ENV=production`, `ALLOWED_ORIGINS=https://altverse.web.id,https://admin.altverse.web.id`, dan TTL access token `JWT_ACCESS_EXP_MINUTES=60`.
4. Distribusikan APK bersama pembaruan server. `/ws` kini menerima tiket sekali pakai dari `POST /api/v1/ws/ticket`, dengan TTL 30 detik. JWT pada query URL ditolak. APK lama perlu pembaruan untuk realtime serta pembacaan dokumen Modern legacy yang dikunci PIN.
5. Periksa `/health` tetap 200. `/health/ready`, `/ws/stats`, dan `/image-cache/stats` memerlukan Admin. Periksa `/terms`, `/eula`, `/delete-account`, `/robots.txt`, serta `/.well-known/assetlinks.json`. Uji smoke author/reader pada seri QC dengan credential uji yang sah.
6. Pada masalah readiness atau regresi kritis, pulihkan image dan konfigurasi sebelum rilis. Kolom/index tambahan tetap dibiarkan. Perbaikan data mengikuti aturan perlindungan database.

## Google OAuth dan Android App Links

File [assetlinks.json](../web_app/public/.well-known/assetlinks.json) berisi fingerprint SHA-256 sertifikat upload APK lokal yang sudah diverifikasi. Setelah enrollment Play App Signing, tambahkan SHA-256 **App Signing certificate** dari Play Console. Daftarkan SHA-1 sertifikat App Signing yang sama di Google Cloud OAuth Android dan Firebase untuk `com.altverse.app`. Sertifikat upload dan sertifikat App Signing bisa berbeda.

Pastikan origin OAuth Web tetap `https://altverse.web.id`. Uji login melalui distribusi Internal Testing, pemulihan sesi secure storage setelah restart, serta link `/series/<slug>` dan `/series/<slug>/episode/<nomor>`. Naikkan versionCode sebelum upload jika angka dari artefak QC sudah pernah digunakan di Play Console.

Artefak historis QC-10 dari `377a118` dibuat sebagai `1.0.2+3` melalui CLI. Perintah berikut adalah catatan build yang sudah selesai, bukan instruksi membangun selama penahanan:

```sh
cd frontend
flutter build apk --release --build-name=1.0.2 --build-number=3
flutter build appbundle --release --build-name=1.0.2 --build-number=3
```

Simpan mapping R8 bersama artefak dan verifikasi APK v2 serta tanda tangan JAR AAB. APK dan AAB lama dari `377a118` berada pada `scratch/qc10-fixes-20261121/`; metadata memuat ukuran, SHA-256, serta patch Settings lama yang dipertahankan pada working tree. Jangan menyalin credential signing ke dokumentasi atau paket distribusi.

## Deadline QRIS lintas klien

API top-up/Pro baru, history top-up, dan pending Pro mengirim `created_at`, `expires_at`, serta `server_time`. Expiry ditetapkan dari waktu pembuatan +24 jam; kedua jalur insert menormalkan UTC microsecond agar read-back PostgreSQL stabil. Flutter dan Web menghitung sisa waktu absolut dan memperbaruinya saat kembali aktif. QR tidak ditawarkan untuk pembayaran baru setelah deadline, sementara bukti pembayaran tetap diterima untuk pesanan pending yang sudah dibayar. Tidak ada kredit saldo, aktivasi Pro, atau penolakan bukti otomatis hanya karena timer.

Penerapan bagian ini memerlukan backend dan klien baru. Klien tidak boleh memulai deadline 24 jam baru saat history dibuka; order lama memakai timestamp pembuatan aslinya. Jalur manual ini tidak mengirim perintah pembatalan QR ke bank/e-wallet.

## Mailbox privasi dan dukungan

Pemeriksaan DNS pada 21 November tidak menemukan record MX domain. `privacy@altverse.web.id` dan `support@altverse.web.id` belum dapat dinyatakan menerima email. Endpoint penghapusan akun mandiri tetap dapat digunakan sesudah rilis kode.

Untuk Cloudflare Email Routing:

1. Pilih domain Altverse dan siapkan alamat tujuan milik pengelola yang terverifikasi. Tujuan forwarding harus disepakati pengelola dan lolos verifikasi email.
2. Aktifkan Email Routing dan gunakan record MX/TXT yang ditentukan Cloudflare. Pertahankan satu kebijakan SPF yang valid; jangan menambah SPF kedua. Atur DKIM sesuai layanan yang benar-benar dipakai untuk mengirim email.
3. Buat route untuk `privacy` dan `support` ke tujuan yang diverifikasi. Uji pengiriman dari akun eksternal dan balasan melalui penyedia email pengelola.
4. Periksa `Resolve-DnsName altverse.web.id -Type MX` dan simpan bukti tanpa credential.

Sesi ini tidak memiliki konektor Cloudflare yang callable maupun alamat forwarding terverifikasi. DNS dan Email Routing tidak diubah.

## Cloudflare Access Admin

Buat aplikasi self-hosted untuk `admin.altverse.web.id` pada Zero Trust Access. Terapkan kebijakan allow berdasarkan email atau grup pengelola yang sah. Verifikasi alur OTP dan pertahankan metode pemulihan yang dapat digunakan pengelola. Lakukan uji incognito sebelum menutup sesi operator. Lindungi domain Admin tanpa menghalangi origin API dan Web yang dibutuhkan aplikasi.

Konfigurasi Access belum diterapkan di sesi ini. Admin masih mengandalkan otorisasi aplikasi. Keberadaan `robots.txt` hanya mengatur crawler.

## Inventaris data QC

[qc_inventory](../backend_golang/cmd/qc_inventory/main.go) hanya membaca akun berdasarkan username persis dan menampilkan hitungan seri/episode. Program memakai transaksi read-only dan tidak mempunyai mode apply.

```sh
cd backend_golang
go run ./cmd/qc_inventory --usernames kimqc5reader,kimqc5author
```

`DATABASE_URL` berasal dari lingkungan operator. Jangan menyalin nilainya ke laporan. Cocokkan ID dengan bukti akun QC sebelum perubahan manual melalui aplikasi. Tidak ada penghapusan massal data QC pada sesi ini. Kebijakan [DATABASE_GUARD](../DATABASE_GUARD.md) tetap berlaku.

## Batas distribusi Play yang masih diperiksa

Guard media pada proxy memeriksa izin sebelum cache/304. Ia tidak menutup URL CDN/R2 yang dapat diakses langsung. Operator perlu mengaudit akses bucket dan kebijakan origin untuk episode premium/draft, dokumen privat dan bukti pembayaran sebelum menyatakan seluruh aset terlindungi. Upload publik inspector/Modern yang terdaftar tetap diperbolehkan selama belum menjadi halaman terlindungi; referensi halaman mengalahkan pengecualian tersebut.

Aturan Google Play untuk konten digital umumnya meminta sistem billing Play dengan pengecualian dan program tertentu. Cakupan owner mempertahankan QRIS; kesesuaian jalur pembayaran dengan wilayah/program distribusi tetap perlu ditetapkan sebelum publikasi Play. [Payments policy](https://support.google.com/googleplay/android-developer/answer/9858738)

Fitur report, moderasi Admin, persetujuan EULA, dan filter teks sudah menjadi bagian hardening ini. Fitur blokir pengguna mandiri belum masuk implementasi karena berada di luar checklist yang disetujui. Periksa kebutuhan fitur tersebut sesuai kategori interaksi UGC. Filter frasa hanya pemeriksaan teks terbatas dan tetap membutuhkan review laporan manusia. [UGC policy](https://support.google.com/googleplay/android-developer/answer/9876937)

Penghapusan akun mencabut akses, menganonimkan profil, dan melepas credential. Data finansial/audit dan konten publik yang dijelaskan di halaman penghapusan dipertahankan. Screenshot AI privat kedaluwarsa melalui cleanup yang ada. Objek avatar/banner legacy yang tidak punya bukti kepemilikan storage belum dihapus otomatis; inventaris serta mekanisme penghapusan aman perlu diselesaikan sebelum menyatakan seluruh aset pribadi terhapus. [Account deletion policy](https://support.google.com/googleplay/android-developer/answer/13327111)

Target Android rilis diperiksa dari manifest artefak, bersama ABI, tanda tangan, dan versi. [Target API requirements](https://support.google.com/googleplay/android-developer/answer/11926878)
