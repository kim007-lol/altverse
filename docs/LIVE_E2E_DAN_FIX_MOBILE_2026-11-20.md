# Audit live, Google login, notifikasi, dan layar kosong

Stage berikutnya memasang Web `2026.11.21.1` dan menghasilkan APK `1.0.1+2`. Hasil live di bawah tetap mengikuti lingkungan dan waktu uji masing-masing. [Panduan audit QC 21 November](QC_ALTVERSE_2026-11-21.md)

**Pembaruan setelah deploy:** API/Web dan Firebase sudah diterapkan pada
20 November 2026. Lihat [hasil deploy aktual](DEPLOY_FIREBASE_GOOGLE_2026-11-20.md).
Pernyataan belum deploy di bawah merupakan snapshot sebelum tindakan tersebut.

Tanggal: 20 November 2026, WIB. Audit memakai endpoint publik Altverse dan
pemeriksaan server langsung. Perbaikan yang disebut sebagai source lokal
belum berarti sudah terpasang pada APK pengguna atau server produksi.

Commit aplikasi awal: `5809042`. Batch audit halaman lanjutan: `ae688cb`.
Keduanya memakai identitas `kim007-lol`, branch
`kim007-lol/feat/author-studio-cross-platform`, dan tidak menyertakan perubahan
lokal lama di luar audit. Tidak ada push atau redeploy dari audit ini.

## Status dan bukti live

API, Web, dan Admin live memakai tag `2026.11.20.1` pada pemeriksaan server.
API dan Redis sehat, origin serta health publik merespons 200. Pemeriksaan
server dibatasi stack Altverse; tidak ada reset/migrasi destruktif atau
perubahan database aplikasi lain.

Awalnya empat tabel router sudah ada, tetapi 0 provider/0 key dan
`managed=false`. Author menerima 503 `provider_unconfigured` dengan pesan aman.
Owner kemudian menjalankan importer Admin sendiri. Sesudah import, ada
5 provider/16 key; 9 key Token Harbor/AnyModel aktif dan 7 dijeda. OneAI dan
Gemini gagal probe sehingga tetap dijeda; lima Xingchi memang dijeda oleh paket.
Audit tidak memaksa aktivasi, memalsukan token Admin, atau menghabiskan kuota
provider untuk membuat skenario outage.

Pengujian memakai author QC ID 27 dan reader QC ID 28. Series 57 (Modern) dan
58 (Classic) tetap **draft**. Episode Modern 45 menjadi contoh awal, episode 48
dibuat dari AI, dan episode Classic 46 memuat panel uji. Hanya episode milik
series QC draft yang diterbitkan untuk membentuk snapshot reader; series tidak
dibuka ke feed publik. Guest/reader lain tetap menerima 404.

| Alur aktual | Hasil |
| --- | --- |
| Registrasi, login cookie Web, session, dan proxy author | Lulus; HttpOnly/Secure/SameSite Lax, raw token tidak muncul di respons JSON |
| Buat/edit series, cover R2, dua kategori, baca ulang | Lulus; kedua series tetap draft |
| Modern save/reload, batas 15 scene dan chat kedua Free | Lulus; 403 ramah pengguna, revisi draft tidak berubah setelah save ditolak |
| Cast dan panel Classic, larangan skin | Lulus |
| Chat AI dan replay request | Lulus; ID sama mengembalikan job yang sama, payload berubah menghasilkan 409 |
| Blueprint AI, persetujuan author, generate Modern | Lulus; hasil tiga scene chat-chat-ending |
| Apply/replay/undo Modern, restore dan snapshot reader | Lulus; reader membaca tiga scene tersimpan |
| Generate/apply Classic | Lulus; panel lama dipertahankan, satu panel AI ditambahkan |
| Render-upload, validasi ukuran, reader Classic, ZIP | Lulus untuk transport; dua halaman dan arsip ZIP valid |
| Memori per-series, screenshot privat/replay/conflict | Lulus; ulang file sama memakai ID sama, file berbeda dengan ID sama menghasilkan 409 |
| Progress reader dan revisi usang | Lulus; simpan/baca ulang 200, revisi usang 409 |
| Kuota Free | Tiga generate/inline terpakai dan berikutnya ditolak 429; tidak menaikkan Pro/kuota melalui SQL |
| Inline Modern live | Ditolak aman oleh compiler; draft tidak berubah. Ada perbaikan prompt lokal di bawah |
| Digest AI | JSON valid dan belum confirmed, tetapi ditemukan ringkasan salah aktor; author QC mengoreksi recap |

59 pemeriksaan inti dicatat, 57 lulus, dua temuan tetap dicatat sebagai gagal
atau kualitas tidak memadai. Pemeriksaan publik/CORS dan Web BFF tambahan ada
pada laporan terpisah. Jangan mengubah dua temuan tersebut menjadi klaim semua
alur live sudah sempurna hanya karena source baru sudah lulus unit test.

Tidak tersedia browser interaktif pada runtime: inventory kosong, `iab` dan
Chrome tidak tersedia, serta pipe native computer tidak tersambung. Karena itu
tidak ada klaim visual browser/hidrasi atau tap perangkat fisik. Classic
render-upload menggunakan PNG fixture berukuran benar untuk menguji hash,
R2, reader, dan ZIP, bukan membuktikan kualitas render canvas browser.

## Penyebab layar kosong yang ditemukan

Screenshot memperlihatkan tab Profile terpilih dengan isi abu-abu. Penyebab
yang direproduksi adalah kontrak `xp`: backend public profile mengirim angka,
sedangkan `ReaderProfileScreen` melakukan cast menjadi Map saat build.
`TypeError` terjadi sebelum Scaffold halaman selesai, sementara shell/navigasi
bawah masih dapat tampil. Regresi dengan payload flat `xp:10` terbukti gagal
sebelum perbaikan, kemudian berhasil menampilkan `10 / 100 XP` dan progress 0,1.

Perbaikan mempertahankan dukungan payload XP nested lama dan payload flat Go.
Audit juga mereproduksi dua masalah terkait:

- Editor profil Reader/Author meng-cast JSON `social_links` array/null/angka
  sebagai Map. Kini memakai parser yang memang memeriksa bentuk objek.
- Tile pilihan warna tidak memberi cukup tinggi untuk swatch dan label pada
  ukuran/font tertentu. Ukuran tile diperbaiki dan diuji pada layar kecil.

Matriks widget meliputi public/self Profile, payload flat/nested, perpindahan
Profile ke Home lalu kembali melalui IndexedStack, serta Profile/Settings/
DesignTheme/AccentColor pada tiga preset, light/dark, viewport 390 x 844,
menggunakan font bundled. Screenshot kedua tidak otomatis dianggap memiliki penyebab yang sama. Audit
kemudian diperluas secara mandiri dengan inventaris 54 kelas Widget Screen,
12 route GoRouter, dan 9 tab Master. Inventaris bukan klaim bahwa seluruh
aksi pada 54 halaman sudah diuji pada perangkat fisik.

TierBenefit dan DailyReward mempunyai masalah berbeda: respons API gagal
tidak mengakhiri state loading. Keduanya kini menampilkan pesan dan tombol
coba lagi; HTTP 503 ke retry 200 diuji tanpa mengklaim reward nyata.

## Audit seluruh area Flutter dan review silang

Inventaris source tersedia di `scratch/live-e2e-20261120/screen-inventory.json`.
Lima kelas layar tidak terhubung pada navigasi aktif, termasuk dua layar
payment legacy. Alur payment legacy tidak diaktifkan kembali; pembayaran
produk memakai QRIS manual.

| Area | Cakupan regresi lokal | Perbaikan yang terbukti |
| --- | --- | --- |
| Reader/Gamification | 19 konfigurasi dengan payload kanonik, null, dan HTTP 503; retry dan kasus terisi | Error/retry menggantikan false-empty, loading selalu berakhir, koleksi menerima envelope Go, pembelian membaca nested EpisodeUnlock dan coins_spent |
| Author | 46 kasus baru, ditambah suite Classic/Modern/QRIS yang sudah ada | Overflow pada 320px dan teks 1,3x, angka JSON, parsing tren null, respons rentang usang, fetch gagal dan respons setelah dispose |
| Auth dan shell tab | Akun Reader A ke B dan Author A ke B, respons Google/role terlambat | Cache widget dan State diikat ke akun+role; GlobalKey author diganti supaya data akun lama benar-benar dibuang |
| Settings/Notifications | Save gagal, dialog tetap terbuka, global push off, save setelah keluar halaman, pergantian akun | Rollback saat server menolak, toggle diserialisasi, konfirmasi tetap disimpan setelah halaman ditutup, respons akun lama tidak menulis preferensi akun baru |
| Shared layout | Role choice, onboarding, panduan, tag status dan badge aksi | Teks panjang dibatasi atau membungkus; halaman pendek dapat digulir |

Katalog Wallet dan Author Pro tidak lagi memakai harga/paket hardcoded ketika
server gagal. Checkout baru hanya aktif untuk paket valid dari server.
Riwayat Wallet yang berhasil dimuat harus tetap tersedia saat katalog paket
gagal, termasuk akses melanjutkan transaksi pending dan mengirim bukti.
Error Leaderboard disimpan per tab agar kegagalan satu tab tidak menutupi data
tab lain yang berhasil.

Backend Library kini preload metadata Series yang dibutuhkan kartu episode
terbeli, dengan proyeksi hanya `id,title,slug,cover_url,au_type`. Tidak memuat
profil author, konfigurasi cerita privat, atau mengubah aturan pembelian.

Review silang sempat menemukan regresi pada reuse State Home/Dashboard,
status error lintas tab Leaderboard, riwayat Wallet saat katalog gagal, dan
preferensi yang belum tersimpan jika halaman ditutup sebelum PUT selesai.
Keempatnya sudah lolos regresi setelah perbaikan; hasil gabungan dan identitas
APK dicatat di bagian verifikasi akhir.

Laporan detail: `reader-screen-audit.json`, `author-screen-audit.json`, dan
`source-audit-notes.md` pada folder bukti lokal. Mock HTTP tidak melakukan
transaksi pembayaran, withdrawal, follow, claim reward, atau penerbitan live.
Suite pembukaan halaman tidak membuktikan seluruh modal/form/paginasi, semua
skin Classic, atau setiap jenis scene Modern sudah diuji fisik.

## Google login

Pesan yang diberikan owner adalah `Error 400: origin_mismatch` dan instruksi
Google untuk mendaftarkan asal JavaScript. Ini memastikan kegagalan Web berada
pada konfigurasi OAuth origin, sebelum token dikirim ke API Altverse.

Tindakan owner di Google Cloud Console:

1. Pilih project dan OAuth **Web application client** yang ID-nya sama dengan
   `client_id` dari `GET https://api.altverse.web.id/api/v1/auth/google/config`.
   ID client bersifat publik, tetapi tidak perlu menyalinnya ke laporan bersama.
2. Pada **Authorized JavaScript origins**, tambahkan tepat
   `https://altverse.web.id`, tanpa path `/login` atau trailing slash.
3. Tambahkan origin lain hanya bila tombol Google memang digunakan di sana.
   Contohnya `https://www.altverse.web.id` memerlukan entry sendiri jika domain
   tersebut benar-benar dilayani. Jangan menambahkan wildcard atau domain asing.
4. Simpan, tunggu propagasi konfigurasi, muat ulang halaman, dan ulangi login.

Alur Web yang live memakai Google Identity Services, ID token, serta BFF
`/api/auth/login`. Ia **tidak** menggunakan `/auth/google/url` dan tidak
memerlukan client secret. Endpoint URL legacy memberi 503 ketika secret tidak
ada; menambah secret saja tidak memperbaiki `origin_mismatch`.

Untuk APK, bug lokal yang diperbaiki adalah prioritas client ID runtime server
atas nilai lama di bundle, gerbang tombol berdasarkan kesiapan client/platform,
serta pesan jelas ketika platform belum dikonfigurasi. Pembatalan user tetap
tidak dianggap error. Android package dan SHA kedua APK lokal cocok dengan
entry dalam `google-services.json`; Google Console dan APK persis yang terpasang
di perangkat owner belum diverifikasi. Error Web tidak membuktikan Android
memiliki penyebab identik. Uji login akun Google sungguhan tetap harus diulang
sesudah konfigurasi origin dan instalasi APK final.

## Notifikasi ketika aplikasi tidak aktif

Ada dua penyebab terkonfirmasi: Flutter belum menghubungkan Firebase Messaging
dan produksi memakai `NoopPushSender` karena service-account file tidak terbaca.
Implementasi baru memasang Firebase, callback background/cold start, permission,
channel Android, registrasi target, refresh, dan logout memakai DELETE target
sebenarnya. Registrasi yang masih berjalan ditunggu sebelum DELETE dan sebelum
bearer akun diganti, agar request terlambat tidak memasang kembali akun lama.

File service account owner sudah tersedia lokal, diabaikan Git, dan project-nya
cocok. Pertukaran OAuth resmi 200 dan FCM `validate_only:true` 200 telah diuji.
Tidak ada pesan dikirim pada dry-run. Ini membuktikan credential/IAM dapat
dipakai, bukan membuktikan notifikasi sudah diterima ketika APK ditutup.

Lihat [handoff push](PUSH_NOTIFICATION_HANDOFF_2026-11-20.md) untuk pemasangan
credential read-only, rilis API/APK, minimum Android 24/iOS 15, konfigurasi APNs,
serta pengujian perangkat. APK lama tidak mendapat integrasi Firebase hanya
dengan restart server. iOS masih membutuhkan plist dan provisioning/APNs yang
sesuai. Force stop OS dibedakan dari background atau swipe recents.

## Perbaikan AI dan privasi BFF

Prompt inline sebelumnya mengirim contoh dua adegan baru, tetapi compiler
inline hanya menerima tepat satu adegan target. Contoh sekarang berasal dari
target terpilih, dengan wrapper satu scene/panel dan instruksi menjaga seluruh
ID, pembicara, media, urutan pesan, dan cabang. Dua regresi membuktikan contoh
lama tidak dapat lolos compiler. Sesudah fix, request provider nyata memberi
200, satu scene, dan hasilnya diterima compiler Go asli. Ini uji lokal terhadap
provider nyata, belum pengulangan endpoint inline produksi setelah rilis baru.

Ringkasan model yang salah aktor tidak dianggap bug schema. Hasil digest tetap
belum confirmed dan harus ditinjau author. Perbaikan prompt tidak menjamin
setiap model selalu memahami fakta cerita; recap QC telah dikoreksi eksplisit.

Web BFF sebelumnya menghilangkan header cache upstream saat membentuk ulang
JSON/binary. Jalur proxy kini menetapkan `no-store, private` serta `Pragma:
no-cache` untuk hasil dan error. Lima regresi response-boundary memakai
NextRequest/NextResponse asli lulus. Formatting/perubahan lokal lama pada
berkas yang sama dipertahankan dan harus dipisahkan saat commit.

## Artefak dan rilis

Bukti lokal tanpa API key mentah:

- `scratch/live-e2e-20261120/report.json`
- `scratch/live-e2e-20261120/server-report.json`
- `scratch/live-e2e-20261120/public-readonly-report.json`
- `scratch/live-e2e-20261120/bff-report.json`
- `scratch/live-e2e-20261120/google-login-investigation.json`
- `scratch/live-e2e-20261120/profile-blank-report.json`
- `scratch/live-e2e-20261120/firebase-validate-only.json`

Identitas login QC disimpan sebagai DPAPI CurrentUser di luar Git; pointer
lokasinya ada pada `owned-identity-vault.json`. Nilai login, service-account,
JWT/master, cookie, dan API key tidak dimasukkan ke dokumentasi.

Rilis akhir membutuhkan API Go (prompt inline dan sender FCM), Web (cache BFF),
serta APK baru (Google/profile/background push/loading dan seluruh perbaikan
layar pada batch lanjutan). Admin tidak memerlukan
perubahan untuk batch ini. Tidak ada migrasi DB baru. Gunakan runbook deploy
yang sudah ada, backup konfigurasi serta image lama, jangan mengubah master AI
atau menghapus pool key. Memperbarui Google Cloud OAuth origin merupakan
langkah konfigurasi terpisah dari image deploy.

## Verifikasi akhir

- Flutter: `rtk proxy flutter test --no-pub --reporter expanded` menghasilkan
  **555 lulus**, tanpa gagal. `flutter analyze --no-pub`: **No issues found**.
  Log tersimpan pada `.tasks/flutter-allpage-final.log`.
- Go: `rtk proxy go test ./...` dan `rtk proxy go vet ./...` lulus setelah
  proyeksi Library ditambahkan.
- Web: 318 tes, TypeScript, lint, dan build produksi lulus pada batch
  sebelumnya. Batch lanjutan ini tidak mengubah Web sehingga pemeriksaan itu
  tidak diulang tanpa perubahan baru.
- Compose Firebase: validasi struktur lulus dengan fixture dan
  `config --no-env-resolution --quiet`; bukan validasi konfigurasi server.
- Review silang tambahan serta uji lokal tidak menggantikan 59 hasil live:
  dua temuan live tetap dicatat, dan prompt inline yang telah diperbaiki
  belum diuji ulang melalui endpoint live sesudah deploy baru.

Peringatan build Web yang diamati sebelumnya adalah beberapa lockfile dan
konvensi middleware Next.js yang deprecated. Tidak ada pengujian build iOS
atau delivery notifikasi perangkat fisik pada host Windows ini.

## APK akhir dan urutan penerapan

Build `flutter build apk --release --no-pub` berhasil dalam 84,9 detik.
`apksigner verify --verbose` lulus, satu signer dan APK Signature Scheme v2.
Manifest terverifikasi: `com.altverse.app`, minimum API 24, target API 36,
izin `POST_NOTIFICATIONS`, serta receiver FCM.

- File: `scratch/live-e2e-20261120/altverse-2026.11.20-screen-audit.apk`
- Ukuran: **73.783.455 byte**.
- SHA-256: `9d1ce95c7e2c880aa4d4f9547793e4ea7adc21a82a5caec8e482ceb9536a1f9e`
- Source audit: `ae688cb`, meliputi commit sebelumnya `5809042`.
- APK dibuat dari working tree saat audit; patch lokal lama berupa capture
  messenger Google di Settings dipertahankan. Tidak diklaim sebagai build dari
  checkout Git yang sepenuhnya bersih.
- Metadata: `scratch/live-e2e-20261120/apk-release.json`.
- Versi manifest masih `1.0.0+1`; DevOps perlu menaikkan build number sesuai
  versi yang sudah didistribusikan sebelum rilis store. APK ini artefak QC
  release bertanda tangan, belum dipasang atau diuji fisik oleh audit.

Urutan penerapan oleh owner/DevOps:

1. Simpan OAuth Web origin `https://altverse.web.id` pada client Google yang
   benar, sebagaimana langkah konfigurasi di atas.
2. Rilis API Go dan Web dari commit audit. Tidak ada migrasi DB baru untuk
   batch ini. Terapkan credential Firebase read-only memakai
   [handoff push](PUSH_NOTIFICATION_HANDOFF_2026-11-20.md). Jangan mengganti
   master enkripsi AI/JWT atau menghapus provider dan data aplikasi.
3. Pasang APK akhir pada perangkat QC owner, izinkan notifikasi, dan login
   ulang agar target perangkat tersimpan. Perbaikan layar tidak masuk ke APK
   lama hanya dengan deploy API.
4. Ulangi login Google Web/APK, Profile, pindah akun Reader/Author, halaman
   yang sempat gagal, QRIS order lama ketika katalog unavailable, serta
   background/cold-start push sesuai handoff. Ulangi inline AI melalui API
   produksi dan tinjau fakta digest sebelum menganggap temuan live ditutup.

Belum ada deploy, restart server, perubahan Google Cloud Console, atau
pengiriman push perangkat dari audit ini. Laporan final gabungan lokal ada di
`scratch/live-e2e-20261120/mobile-screen-final-report.json`.
