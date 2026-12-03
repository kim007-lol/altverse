# Handoff AU Studio Author Altverse

Stage setelah handoff ini tercatat pada 21 November. Web Studio sudah dirilis dan APK QC tersedia dengan perbaikan keterbacaan. [Status rilis dan matriks uji](QC_ALTVERSE_2026-11-21.md)

Tanggal: 19 November 2026, WIB

Dokumen ini menggantikan instruksi urutan kerja lama pada [handoff 18 November](AU_STUDIO_HANDOFF_2026-11-18.md) untuk status terkini. Working tree sebelum sesi sudah berisi banyak perubahan lokal lintas stack. Semua perubahan itu dipertahankan; jangan reset atau checkout massal.

## Tujuan dan bukti produk

- Classic: composer yang akrab bagi penulis iFake, tetapi tersambung ke serial, episode, Cast, render, reader carousel, dan pemulihan draft Altverse.
- Modern: alur editor yang diteliti dari Jeanverseis, disesuaikan dengan dokumen episode, endpoint Go, virtual iPhone, dan reader Altverse.
- Go, Next.js, dan Flutter mengonsumsi kontrak serta dokumen cerita bersama. UI yang belum sepadan dicatat sebagai terbatas dalam [matriks kemampuan Modern](research/2026-11-19-modern-capability-matrix.md).
- Riset referensi dan audit source 16 November tetap tersedia pada [indeks riset](research/README.md). Matriks baru membedakan status implementasi, batas yang terlihat di source, fitur paket, dan hal yang belum diverifikasi.

## Implementasi yang diselesaikan atau diperbaiki pada 19 November

### Go

- Publish Modern menerima expected_revision opsional pada POST /api/v1/author/episodes/:id/publish; revisi usang menghasilkan 409 dan snapshot terbit tidak berpindah.
- Publish memvalidasi isi chat, choice, tujuan, media foto, dan panggilan. Validasi publish tidak melarang draft belum selesai disimpan.
- Unlock menolak episode atau serial draft dan mengulang verifikasi status serta harga dalam transaksi sebelum koin berubah.
- Progress Modern mendukung ?by=id, membaca hanya revisi published saat ini, dan menolak save dari revisi usang. Upsert progres aman untuk dua request pertama bersamaan.
- Normalisasi serta proyeksi reader mempertahankan status app active/hidden/locked.
- Dokumen Modern canonical yang memakai PIN kini mengirim metadata lock screen dan revisi terbit saja sebelum verifikasi. Script, graph, karakter, konten app, serta halaman, termasuk `Episode.Pages` yang sudah dimuat, ditahan. PIN diperiksa terhadap snapshot yang sama dengan `reader_document` yang dikembalikan; pembatasan percobaan PIN tetap berlaku.
- Seri yang sudah dibuat tidak dapat berganti `au_type`. Studio Classic, payload halaman, dan endpoint halaman menolak episode Modern; author diarahkan ke Studio sesuai format seri.
- Palet author Modern kini memuat 17 tipe kanonik yang sama di Go, Web, dan Flutter; katalog kompatibilitas menerima 21 tipe. Alias lama `tweet` dinormalisasi ke aksi `post_on_x`; `narasi` dan `blackout` tersedia pada kedua editor.
- Render Classic gagal tertutup bila pemeriksaan panel gagal. Publish tidak dapat memakai hitungan halaman sebagai jalan keluar dari error pemeriksaan render.
- Episode AU Modern mendukung `modern_source_type: studio | external_link`. Sumber eksternal baru atau berubah selalu menjadi `pending_review` dan draf; reputasi hosting bukan persetujuan isi. Duplikat sumber serta temuan kata menjadi bahan review manual, bukan auto-ban.
- Validator tautan membatasi HTTPS, tujuan DNS publik, redirect, waktu dan ukuran respons HTML; koneksi memakai IP yang sudah diperiksa untuk mencegah DNS rebinding. Domain internal Altverse beserta subdomain dan origin aplikasi yang dikonfigurasi tidak dapat menjadi sumber cerita eksternal.
- `external_revision` melindungi perubahan sumber dan keputusan admin dari editor lama. Pergantian sumber juga menaikkan `modern_revision`; save, publish, dan clone native memeriksa ulang mode di dalam transaksi agar tidak lolos ketika mode beralih ke eksternal.
- URL eksternal, domain, dan BGM hanya keluar melalui respons reader yang sudah lolos akses. GET awal dan endpoint tracking lama tidak memberi view atau XP untuk sumber eksternal. Pencatatan memakai token bertanda tangan yang terikat episode, sumber, revisi, dan viewer, dengan minimum 15 detik waktu server serta pemeriksaan akses ulang.
- Empat field kebijakan domain eksternal sudah masuk whitelist update pengaturan admin. Regresi memastikan update parsial tidak menghapus paket, biaya, atau pengaturan media yang tidak dikirim.

### Next.js

- Classic Playground membawa draft guest melewati login, serial, episode, dan Cast. Import menunggu Cast tersimpan dan draft lokal hanya dibersihkan setelah render terkonfirmasi.
- Picker skin Web menggunakan daftar yang dibatasi pada renderer di client, menerima label schema Go, dan punya fallback lokal. Test membandingkan 46 skin dengan kontrak pusat.
- Modern menahan publish bila isi berubah selama save, mengirim revision yang baru dikonfirmasi, menjaga pesan quota, dan menampilkan validasi menuju field yang tepat.
- Pilihan foto send_photo yang disimpan di adegan juga muncul sebagai pilihan galeri reader. Status app dan progress Modern diselaraskan dengan reader.
- Reader Web mengatasi beberapa bentuk lama konten app dan ending serta label tujuan pada Flow Map. Konfirmasi publish tampil di tengah viewport mobile.
- Cache dan in-flight request Web kini dibatasi berdasarkan epoch sesi dan perubahan cache; refresh profile lintas akun tidak dapat memasang identitas lama.
- Reader memasang phone/script dari `reader_document` setelah PIN benar dan baru memulihkan progres untuk revisi tersebut. Respons PIN legacy yang hanya berisi `valid` tetap diterima untuk episode yang script-nya sudah dimuat melalui GET.
- Navigasi Builder mengikuti format seri dan membersihkan daftar episode lama saat pergantian seri. AU Modern tidak lagi diarahkan ke editor halaman/BGM Classic. Bookmark awal carousel membaca envelope respons backend dengan benar.
- Author dapat memilih Modern Studio atau tautan publik eksternal per episode, memeriksa tautan, menambahkan BGM, serta melihat status review dan konflik revisi. URL navigasi mempertahankan fragment dan slash yang bermakna; `normalized_url` hanya untuk identitas review atau duplikat.
- Reader eksternal memakai iframe sandbox bila situs mengizinkan embed, atau kartu sumber dan tombol buka tab baru bila diblokir oleh situs tujuan. Info sumber, laporan, bookmark, like, navigasi episode, dan kontrol musik tetap tersedia. BGM bersama dipasang pada empat mode episode: Classic upload, Classic Studio, Modern Studio, dan Modern external link.
- E2E API asli menemukan dan menutup dua bug yang tidak terlihat pada fixture awal: BGM upload/R2 ditolak akibat resolusi URL proxy dua kali, serta halaman kelola episode macet bila GET mendahului hidrasi sesi. Player kini menerima path mentah; kelola episode menunggu autentikasi, menolak hasil usang dan menyediakan retry tanpa menebak format Classic.
- Web dan Flutter mengirim qualified-read untuk token guest yang sah, tanpa XP guest. Backend menduplikasi view guest per IP/episode/hari WIB. Sandbox Web `allow-scripts allow-same-origin` mendukung storage SPA pada origin sumber terpisah, sementara sumber internal/first-party tetap ditolak.
- Web Admin menyediakan antrean review manual, alasan penolakan, konfirmasi hak sumber duplikat, konflik revisi, kebijakan domain, dan metadata sumber di detail laporan. QC memakai API mock, bukan bukti keputusan admin tersimpan ke PostgreSQL produksi.

### Flutter

- Publish validation terpisah dari draft validation. Draft tetap menerima PIN angka pendek selama author melengkapinya sebelum publish.
- Kesalahan publish diarahkan ke langkah dan adegan yang bersangkutan. Nilai pilihan kosong/tujuan kosong, scene kosong, media foto dan konten panggilan diperiksa.
- Reader menerima foto dari scene upload, root script.photos, dan album photos, items, atau images; fallback media memakai nilai pertama yang terisi.
- App status aliases, home/dock visibility, entry author Wallet/FaceTime, error quota, dan database episode-ID progress diperbaiki.
- Editor video memberi label URL dan tidak menawarkan upload yang backend Go belum dukung.
- Composer Classic untuk mobile tidak lagi tertutup preview; Playground terhubung ke jalur login/onboarding.
- Reader metadata-only Modern membuka player canonical, menerima dokumen setelah PIN, lalu memulihkan progres revisi yang sesuai. Test Rig tetap memakai dokumen author tanpa unlock server. Deep link `panel_uid` Classic bekerja saat perangkat belum memiliki progres lokal.
- Reader eksternal memakai WebView yang membatasi navigasi ke origin sumber, menolak origin internal, dan membersihkan halaman serta media saat keluar atau sumber berubah. Durasi baca hanya bertambah setelah cerita dimuat dan aplikasi aktif; kondisi aplikasi sudah tidak aktif saat reader dibuat juga diuji.
- Paywall tidak membuat WebView atau memuat BGM. Revoke akses, pergantian akun, dan refetch gagal membersihkan sumber serta musik lama. Player musik lama dilepas sebelum cleanup native selesai agar refetch tidak tertahan dan cleanup terlambat tidak menghentikan track pengganti.
- Reader memakai BGM top-level `music_path` dan `music_title` dari API; musik eksternal menunggu tindakan Putar pengguna. Jeda pilihan pengguna tidak dibatalkan oleh resume lifecycle. Referensi BGM diselaraskan dengan prefix publik dan batas panjang backend.

### Pembayaran dan pengelolaan seri

- Keputusan produk aktif: top-up koin baru hanya memakai **QRIS manual**, tanpa membuat transaksi Midtrans baru. Web dan Flutter mengirim `payment_method: manual_qris`; nilai lama yang tidak didukung ditolak server. Webhook Midtrans yang dipertahankan hanya melayani transaksi historis.
- Alur Web/Flutter: pilih varian koin/Author Pro -> tekan Bayar -> modal QRIS terikat order -> unggah screenshot bukti bayar yang wajib berhasil tersimpan -> buka konfirmasi WhatsApp -> menunggu pemeriksaan admin. Membuka WhatsApp atau mengunggah bukti tidak otomatis menambah koin atau mengaktifkan Pro.
- Penggantian screenshot bukti bayar mempertahankan privasi bukti dan referensi bukti aktif. Pembersihan bukti lama diuji agar tidak menghapus bukti yang masih dipakai order. Preview dan respons upload lama tidak boleh memasang bukti ke order lain atau modal yang sudah berganti.
- Metadata seri dapat diedit kembali, termasuk judul, cover, deskripsi, dan beberapa genre. Format Classic/Modern tetap dikunci untuk menjaga kompatibilitas episode dan reader.

## Hasil verifikasi yang benar-benar dijalankan

- Go: `rtk go test ./...` -> 986 test lulus di 33 package (`.tasks/go-20261119-final.log`).
- Web unit dan komponen: `node --experimental-strip-types --test lib/*.test.ts lib/*.test.cjs components/reader/modern-phone-player.test.cjs` -> 277/277 lulus, 21 suite (`scratch/real-runtime-qc-20261119/web-unit-final.log`, UTF-16).
- TypeScript: rtk npx tsc --noEmit -> lulus.
- Next production build: rtk npm run build -> lulus, termasuk TypeScript dan generasi 31 halaman statis (`scratch/real-runtime-qc-20261119/real-web-build.log`).
- ESLint Web full repo: hasil perintah terbaru 0 error, 721 warning (`scratch/real-runtime-qc-20261119/web-eslint-final.json`). Warning yang tersisa, terutama aturan `any` dan style, masih perlu pekerjaan terpisah; log lint yang lebih lama tidak mewakili jumlah warning terbaru.
- Flutter: `flutter test --no-pub` -> 306/306 lulus (`.tasks/flutter-test-20261119-final.log`); `flutter analyze --no-pub` -> No issues found (`.tasks/flutter-analyze-20261119-final.log`). Regresi reader terarah 27/27 lulus, termasuk empat integration widget test external reader. Tes author tambahan meliputi alasan penolakan sumber dan normalisasi harga; validator BGM menolak fragment yang juga ditolak Go.
- Android debug APK: build lokal terakhir berhasil menghasilkan `frontend/build/app/outputs/flutter-apk/app-debug.apk`, 192.777.829 byte (`.tasks/android-build-20261119-final.log`). Build ini bukan bukti uji perangkat fisik. Target Flutter Web belum dikonfigurasi pada proyek ini.
- Flutter memakai FLUTTER_PREBUILT_ENGINE_VERSION=587c18f873b8ab57330422bce09047420d9c7f42, karena wrapper SDK lokal perlu revision engine yang sudah tersedia.
- Local browser QC memakai Chromium dengan API/session mock. Jalur Classic Playground dan Modern canonical tetap tercatat di `scratch/classic-playground-qc-20261119/`, `scratch/modern-studio-qc-20261119/`, dan `scratch/reader-ui-qc-20261119/`.
- QC external reader dan BGM lulus pada desktop 1440 serta mobile 390: mode author, paywall/unlock, iframe atau fallback, kontrol sumber, pencatatan qualified read, dan BGM Classic/Modern. Bukti JSON dan screenshot berada di `scratch/external-web-qc-20261119/`; script `scratch/external_web_qc_20261119.py`.
- Web Admin: 6 unit test lulus, terdiri dari 4 test kebijakan domain dan 2 regresi gambar bukti; TypeScript lulus, ESLint 0 error/5 warning, build lulus dengan 15 halaman statis. Mocked browser QC lulus pada desktop 1440x1000 dan viewport sempit 1000x900; mencakup approval, pengakuan sumber duplikat, konflik revisi, alasan penolakan, update domain, dan detail laporan. Font Geist sudah diverifikasi kembali pada kedua viewport. State gambar bukti Finance mengikuti ID order dan pointer bukti terbaru serta melepas object URL lama. Bukti: `.tasks/admin-qc-20261119-report.md`, `.tasks/proof-registry-qc-20261119.md`, dan `scratch/external-admin-qc-20261119/`.
- **Real E2E lokal lulus.** Go API, PostgreSQL, Redis dan DevStorage terisolasi menjalankan 8 skenario HTTP utama serta 1 roundtrip Classic. Skenario mencakup multi-genre, audio upload, snapshot/publish/PIN, external review/paywall, QRIS proof identik/cooldown/ganti/approve, dan unlock/qualified read/replay. Fixture menguji batas tiga episode dalam satu seri Modern saat Free. Pembuatan episode keempat berhasil setelah pembayaran Pro disetujui. Pembayaran pending belum memberi Pro dan tidak menambah koin author.
- Browser HTTPS dengan API lokal asli lulus pada 1440x1000 dan 390x844, tanpa page/console error. Audio DevStorage diputar, PIN Modern diverifikasi sampai home, serta PNG Classic 1080x1350 termuat bersama reader/masterlist dan BGM. Bukti: `scratch/real-runtime-qc-20261119/FINAL-SUMMARY.json`, `api-report.json`, `classic-api-report.json`, `{desktop,mobile}-real-browser-report.json` dan screenshot. Situs contoh publik menampilkan placeholder aslinya; fallback diuji tanpa mengasumsikan judul situs selalu sama. Storage SPA dan isolasi DOM parent dibuktikan khusus melalui fixture browser terkontrol.
- Empat container QC milik sesi serta Next sementara sudah dihentikan; container/database/storage lokal dipertahankan. Tidak ada container proyek lain atau layanan produksi yang disentuh. Screenshot `*-failure.png` adalah bukti putaran gagal sebelumnya; status akhir ditentukan oleh laporan JSON final, bukan nama file historis.
- Browser mock, widget test, dan build ini bukan uji Safari, perangkat fisik, akun produksi, atau bukti deploy.
- rtk git diff --check lulus; Git hanya memberi peringatan normal line-ending CRLF pada working tree Windows.

## Pekerjaan yang tetap terbuka

1. **Anti-spoiler per cabang/adegan belum diterapkan server-side.** Gate sebelum PIN sudah berlaku untuk dokumen canonical ber-PIN. Setelah PIN benar, respons tetap berisi graph episode lengkap; `?checkpoint=` hanya memangkas bentuk checkpoint lama dan tidak mengotorisasi cabang canonical. Jalur GET legacy mempertahankan kompatibilitas dengan script lengkap dan respons PIN `valid` saja. Jangan menyamakan perbaikan gate PIN canonical dengan isolasi spoiler untuk semua format atau setiap adegan.
2. **Progress lintas perangkat belum punya compare-and-swap untuk revisi yang sama.** Progress dari dua perangkat pada revision published yang sama masih last-write-wins. Perubahan revision berbeda terlindungi; live backend dua perangkat belum diuji.
3. **Video tidak di-upload atau ditranscode oleh Go.** Web/Flutter bisa memakai tautan video yang sudah tersedia dengan player yang berbeda. Fitur FaceTime adalah simulasi/pemutaran media, bukan panggilan video langsung.
4. **Paritas fitur Modern belum 100 persen.** Sejumlah aplikasi Flutter masih memakai renderer generik; voice memo tidak merekam mikrofon; label paket Jeanverseis bukan kebijakan paket Altverse. Gunakan matriks kemampuan untuk klaim fitur per app dan scene.
5. **UI phone belum menjalani golden comparison lintas light/dark, reduced motion, Safari, dan perangkat iOS/Android fisik.** QC lokal mencakup test rig, reader PIN, external wrapper, dan BGM pada viewport yang dicatat, tetapi belum menjadi perbandingan visual seluruh app/scene atau pengujian perangkat.
6. **Belum ada deploy atau uji produksi.** Integrasi lokal sudah lulus, tetapi bukan bukti konfigurasi proxy produksi, semua perangkat atau semua skin/capture Classic. Database aktif, cookie produksi dan migrasi produksi tidak disentuh. Roundtrip Classic nyata menguji jalur upload foto, bukan setiap kombinasi renderer dan skin.
7. **Paywall tidak dapat melindungi URL publik di luar Altverse.** Backend menahan URL sampai akses diberikan, tetapi URL yang sudah diketahui dapat dibuka langsung dan isi situs pihak ketiga dapat berubah. Persetujuan manual bukan jaminan keamanan, hak cipta, atau keutuhan isi setelah review. Token 15 detik membuktikan waktu sejak masuk yang diverifikasi server, bukan perhatian manusia di dalam halaman lintas origin.

## Artefak status dan cara melanjutkan

- Kode task disimpan pada commit `77ca294` di branch `kim007-lol/feat/author-studio-cross-platform`, dengan identitas Git `kim007-lol`. Tidak melakukan push, merge atau deploy. Dokumentasi disimpan pada commit berikutnya.
- Perubahan awal di luar scope tetap ada di working tree, termasuk beberapa file auth/FCM/settings/Admin dan down migration lama. Jangan menyatakan working tree bersih atau mengikutsertakannya ke commit lain tanpa review. Content Admin hanya memasukkan dua hunk pemasangan review sumber; perubahan cover/cache sebelumnya tetap dipertahankan secara lokal.
- Log, skrip dan fixture QC di `scratch/`/`.tasks/` adalah artefak lokal, bukan bagian release. Gunakan hasil JSON final dan source test yang disimpan di Git; jangan menganggap screenshot putaran gagal sebagai status akhir.
- Status produk/source terperinci: [Knowledge Base AU Studio](AU_STUDIO_KNOWLEDGE_DAN_STATUS.md).
- Cakupan fitur Modern: [Matriks kemampuan AU Modern](research/2026-11-19-modern-capability-matrix.md).
- Rencana keseluruhan dan gerbang produk: [studio-author-upgrade-plan.md](../studio-author-upgrade-plan.md).
- Referensi kode utama: contracts/au-modern-contract.json, backend_golang/pkg/modernau/, web_app/components/studio/modern/, frontend/lib/features/author/modern/.
- Database hanya additive; jangan jalankan migration aktif, down migration, reset, atau operasi hapus database. Tidak ada deploy pada sesi ini.

Perubahan terverifikasi ini menutup sejumlah gap authoring dan QC lokal. Definisi produk penuh belum tercapai selama anti-spoiler server-side, uji lintas perangkat, serta UI app/scene yang terbatas masih terbuka.
