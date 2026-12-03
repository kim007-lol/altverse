# Matriks kemampuan AU Modern: Go, Web, dan Flutter

Tanggal audit: 19 November 2026, WIB.

Matriks ini mencatat kemampuan yang ditemukan pada working tree lokal. Ini bukan klaim bahwa Altverse sudah memiliki seluruh fitur Jeanverseis atau bahwa setiap kombinasi sudah diuji melalui browser dan perangkat fisik. Tidak ada permintaan jaringan ke Jeanverseis atau produksi dalam pemeriksaan ini.

## Cara membaca status

| Status | Arti |
| --- | --- |
| Implemented | Jalur editor/data/runtime yang disebut ditemukan di kode. Cakupannya hanya perilaku yang dijelaskan di baris tersebut. |
| Limited | Sebagian jalur tersedia, tetapi UI, bentuk data, kontrol media, atau perilaku antarruntime masih berbeda. |
| Gated | Ada pembatasan paket yang benar-benar ditemukan. Gating Jeanverseis dan Altverse dipisahkan. |
| Unverified | Perilaku belum dibuktikan lewat pengujian yang sesuai, misalnya playback media asli, perangkat fisik, atau dua perangkat dengan backend hidup. |

Status dapat digabung. Sebagai contoh, panggilan audio dapat memiliki runtime Implemented, paket Altverse Gated, dan playback perangkat fisik Unverified.

## Sumber eksternal dan musik episode

Pilihan Modern Studio dan External Link tersedia pada kelola episode Web/Flutter. Jalur external memakai review manual untuk semua domain, revisi sumber, paywall server, info sumber dan laporan manual, serta pencatatan baca melalui token setelah minimum 15 detik. Reader Web menampilkan iframe atau kartu fallback sesuai kebijakan sumber; Flutter memakai WebView terisolasi. Ini merupakan jalur sumber episode tambahan, bukan bukti bahwa semua fitur di dalam situs pihak ketiga mempunyai padanan native Altverse.

Panel BGM upload/paste/judul/pratinjau/hapus dipakai Classic Upload, Classic Studio, Modern Studio dan External Link. Reader memasang kontrol musik juga pada Modern fullscreen. BGM Altverse external dimulai berhenti agar tidak berbenturan dengan audio sumber. Uji media/perangkat fisik tetap berstatus Unverified bila tidak disebut terpisah pada handoff.

URL publik situs sumber tetap dapat diakses di luar Altverse. Paywall hanya mengendalikan pengungkapan dan akses episode melalui Altverse. Validasi teknis, sandbox dan review tidak menjamin isi situs pihak ketiga tidak pernah berubah setelah disetujui.

## Sumber yang diperiksa

| Bagian | Sumber kode atau bukti |
| --- | --- |
| Katalog server | [schema.go](../../backend_golang/pkg/modernau/schema.go), [kontrak pusat](../../contracts/au-modern-contract.json) |
| Normalisasi, validasi, proyeksi | [normalize.go](../../backend_golang/pkg/modernau/normalize.go), [document.go](../../backend_golang/pkg/modernau/document.go), [validate.go](../../backend_golang/pkg/modernau/validate.go), [project.go](../../backend_golang/pkg/modernau/project.go) |
| Paket dan snapshot | [modern_studio_service.go](../../backend_golang/services/modern_studio_service.go), [episode_service.go](../../backend_golang/services/episode_service.go), [series_service.go](../../backend_golang/services/series_service.go) |
| Editor Web | [scene-editor.tsx](../../web_app/components/studio/modern/scene-editor.tsx), [app-editor.tsx](../../web_app/components/studio/modern/app-editor.tsx), [fields.tsx](../../web_app/components/studio/modern/fields.tsx), [detail-editor.tsx](../../web_app/components/studio/modern/detail-editor.tsx) |
| Reader Web | [modern-story-player.tsx](../../web_app/components/reader/modern-story-player.tsx), [modern-flow.ts](../../web_app/lib/modern-flow.ts) |
| Editor Flutter | [modern_studio_screen.dart](../../frontend/lib/features/author/screens/modern_studio_screen.dart), [modern_editors.dart](../../frontend/lib/features/author/modern/modern_editors.dart), [modern_document.dart](../../frontend/lib/features/author/modern/modern_document.dart) |
| Reader Flutter | [modern_canonical_phone_player.dart](../../frontend/lib/features/reader/widgets/modern_canonical_phone_player.dart), [modern_story_runtime.dart](../../frontend/lib/features/reader/widgets/modern_story_runtime.dart) |
| Media | [upload_controller.go](../../backend_golang/controllers/author/upload_controller.go) |
| Bukti referensi | [Jeanverseis live QC 16 November](2026-11-16-jeanverseis-live-qc.md), [riset referensi](2026-11-16-jeanverseis-live-reference.md) |

Go menerima 21 jenis scene untuk kompatibilitas dan 26 ID aplikasi pada saat audit. Palet author Go (`AuthorSceneTypes`), Web (`modernAuthorSceneTypes`), dan Flutter (`modernSceneNames`) sama-sama memuat 17 tipe kanonik, termasuk `narasi` dan `blackout`. Tes memeriksa daftar palet yang digunakan UI, bukan hanya daftar tipe kontrak. Kehadiran nama pada katalog tidak membuktikan adanya editor lengkap atau tampilan aplikasi khusus pada kedua klien. Dokumen kanonik mempertahankan field tambahan; penyimpanan lossless juga tidak sama dengan dukungan interaksi.

## Fitur Jeanverseis yang dibatasi paket

Kolom Jeanverseis berikut merujuk pengamatan 16 November 2026, bukan pemeriksaan paket terbaru. Fitur yang dibatasi tidak dibypass atau dibeli dalam riset itu.

| Fitur | Bukti gating Jeanverseis | Kondisi Altverse yang ditemukan | Status dan batas |
| --- | --- | --- | --- |
| Ketik lalu hapus | Creator | Editor pesan Web memiliki daftar `drafts`; Flutter dapat menyunting field terstruktur; kedua player memiliki playback draft/jeda. | Implemented pada kode; variasi timing dan reduced motion lintas perangkat Unverified. |
| Voice note dalam percakapan | Starter menurut catatan riset | Pesan kanonik mendukung `media_url`, tetapi lampiran Web dirender sebagai gambar. Belum ada bubble voice note terstandar lintas Web/Flutter. | Limited; jangan menamai lampiran gambar sebagai voice note lengkap. |
| Audio panggilan khusus | Starter | Kedua studio/player mengenali `audio_url`. Go menolak audio panggilan scene untuk akun non-Pro. | Implemented + Gated di Altverse; audio asli dan codec perangkat Unverified. |
| FaceTime | Creator | Scene `facetime` tersedia; Web memakai video HTML dan Flutter membuka video melalui browser dalam aplikasi. | Limited; bukan video call langsung. Unggahan video belum didukung pipeline Go. |
| Chat kedua | Creator/Studio | Konfigurasi `secondary_chat_app`, arsip percakapan kedua, dan selector reader tersedia. Go mensyaratkan Author Pro. | Implemented + Gated; uji roundtrip semua kombinasi chat kedua Unverified. |
| Voice Memos | Starter | Editor Web `memos` dan detail audio/transkrip tersedia. Flutter memakai editor terstruktur dan renderer konten generik. | Limited; tidak merekam mikrofon atau menyamai aplikasi native Voice Memos. |
| Scene post X | Creator; percobaan ditolak di referensi | `post_on_x` meminta input reader lalu memasukkannya ke feed fiksi di kedua runtime. Tidak ditemukan gate khusus jenis scene ini di Go. | Implemented untuk simulasi dalam cerita, bukan posting ke X sungguhan. |
| Scene menulis Notes | Creator; percobaan ditolak di referensi | `write_note` menyimpan teks reader ke state runtime Notes. | Implemented; konten reader disinkronkan sebagai progress, bukan mengubah draf author. |
| YouTube | Creator | Konten video/daftar tersedia; Web menerima bentuk `videos` dan `posts`, Flutter menampilkan konten terstruktur. | Limited; bukan API YouTube, pencarian, atau embed lengkap. |
| Shopee | Creator | Data paket/pesanan fiktif dapat diedit dan ditampilkan. Flutter memakai renderer generik untuk aplikasi ini. | Limited; bukan checkout atau integrasi toko. |
| Bank | Creator | Catatan fiksi tersedia; Web menerima `items` dan `transactions`; Flutter menampilkan konten generik. | Limited; bukan transaksi, transfer, rekening, atau bukti bayar resmi. |
| TikTok | Creator | Web merender feed `posts` dan URL video; Flutter memiliki editor/generic renderer. | Limited; bukan feed vertikal native dengan seluruh gesture/interaksi TikTok. |
| Ending Notes/Instagram | Creator | Kedua player membaca target Notes/Instagram; Web diperbaiki untuk menampilkan isi target, bukan hanya label. | Implemented untuk konten target; layout akhir yang persis sama dengan referensi Unverified. |

Aturan paket Altverse yang terlihat berbeda dari Jeanverseis: akun gratis dibatasi 3 checkpoint, 15 scene per episode, audio scene khusus, chat kedua, serta batas episode pada jalur clone. Jangan menyalin label Creator/Starter Jeanverseis sebagai kebijakan paket Altverse.

## Matriks scene

Go membedakan validasi simpan draf dari kesiapan publish. Untuk alur kanonik, publish menolak chat kosong, panggilan tanpa isi/media, foto tanpa sumber, dan pilihan tanpa teks/tujuan. Jalur checkpoint lama mempertahankan aturan kompatibilitasnya.

| Scene/alias | Web | Flutter | Status dan batas |
| --- | --- | --- | --- |
| `chat`, alias legacy `linear` | Editor multi-pesan, pengirim, jeda, lampiran; player mengungkap pesan berurutan. | Composer pesan terstruktur, pengirim, playback; player kanonik. | Implemented untuk teks/gambar dan urutan. Voice note bubble Limited. |
| `choice`, `reply_choices` | Pilihan, respons berurutan, poin dan tujuan; keyboard balasan terpandu. | Pilihan, respons, poin dan tujuan; balasan terpandu. | Implemented. Alias `reply_choices` dapat dibaca meski tidak menjadi opsi baru utama di UI. |
| `call`, `incoming_call` | Banner, terima/tolak, transkrip, timer, audio, dan lanjut eksplisit. | Terima/tolak, transkrip/audio, akhiri panggilan eksplisit. | Implemented untuk simulasi. Teks penolakan dan visual timer belum identik. |
| `facetime` | Video/transkrip dengan gate panggilan. | Gate panggilan dan pembukaan URL video. | Limited: playback berbeda dan tidak ada video call langsung. |
| `photo`, `image` | Pilih URL/unggah gambar lalu tampilkan pada alur. | Pilih gambar dan render pada alur; alias `image` dibaca sebagai foto. | Implemented untuk menampilkan gambar. |
| `send_photo` | Pilih di galeri, preview penerima, kirim; foto wajib scene menjadi fallback jika belum ada di album. | Picker galeri, preview, kirim; foto wajib scene ikut menjadi fallback. | Implemented; pemilihan foto yang salah ditolak runtime. |
| `post_on_x` | Input reader dan penambahan post ke feed fiksi. | Input reader dan post runtime. | Implemented untuk aksi fiktif, tanpa publikasi eksternal. |
| `tweet` | Dinormalisasi ke `post_on_x`; aksi input/post reader tetap wajib. | Dinormalisasi ke `post_on_x` pada dokumen/runtime; aksi reader tidak dilompati. | Implemented sebagai alias legacy, dengan tes regresi Go/Web/Flutter; bukan opsi author baru tersendiri. |
| `write_note` | Input lalu simpan ke Notes runtime. | Input lalu simpan ke Notes runtime. | Implemented. |
| `note_unlock` | Kata pembuka, target Notes, isi opsional, lalu lanjut. | Pemeriksaan kata pembuka, target Notes, lalu lanjut. | Implemented untuk gate cerita; bukan proteksi anti-spoiler server-side. |
| `open_instagram` | Foto adegan dan aplikasi Instagram yang dapat dijelajahi tersedia. | Memindahkan reader ke Instagram ketika scene diterapkan. | Limited: perilaku perpindahan layar tidak identik. |
| `mail` | Baca atau tulis email fiktif; sumber inline atau `mail_id`. | Baca atau tulis email fiktif; sumber inline atau `mail_id`. | Implemented; tidak mengirim email keluar. |
| `narasi` | Tersedia di palet author kanonik dan menampilkan teks pada reader. | Tersedia di `modernSceneNames` dan menampilkan teks pada reader. | Implemented untuk authoring/render teks; paritas palet diperiksa otomatis. |
| `ending`, `blackout` | Keduanya tersedia pada palet; ending eksplisit/poin, ringkasan, lines, target Notes/Instagram. | Keduanya tersedia pada palet; ending eksplisit/poin, ringkasan, lines dan konten target. | Implemented untuk penutup dasar dan discoverability. Efek layar padam yang identik dengan referensi tetap Unverified. |
| `bank` | Teks/catatan transaksi fiksi. | Event ditambahkan ke konten app lalu ditampilkan secara generik. | Limited; tidak ada transaksi uang. |
| `youtube` | URL media video pada scene dan daftar aplikasi. | Scene menjadi event app generik; video URL dapat dibuka jika datanya ada. | Limited: editor/field khusus video scene Flutter belum setara Web. |
| `shopee` | Teks/status paket fiksi dan daftar orders. | Scene menjadi event app generik. | Limited: event scene bukan sistem pengiriman/pembelian. |

## Matriks aplikasi

| ID aplikasi | Web author/reader | Flutter author/reader | Status dan batas |
| --- | --- | --- | --- |
| `chat` | Percakapan utama, arsip per kontak/grup, history dan secondary conversations. | Editor terstruktur, arsip dan toggle chat utama/kedua. | Implemented untuk chat cerita. Seluruh metadata grup, sticker dan variasi app masih Unverified. |
| `whatsapp` | Varian chat dan ikon. | Varian chat dan ikon. | Implemented pada runtime chat bersama; bukan keseluruhan WhatsApp. |
| `line` | Varian chat dan ikon. | Varian chat dan ikon. | Implemented pada runtime bersama; seluruh detail gaya Unverified. |
| `kakao` | Varian chat dan ikon. | Varian chat dan ikon. | Implemented pada runtime bersama; seluruh detail gaya Unverified. |
| `imessage` | Varian Messages. | Varian Messages. | Implemented pada runtime bersama; kesamaan iOS aktual Unverified. |
| `notes` | Daftar/detail, kata pembuka, efek write/unlock. | Daftar/detail dan efek scene write/unlock. | Implemented untuk catatan dasar. Pembukaan manual catatan terkunci dari app berbeda antarruntime. |
| `mail` | Inbox/sent, pencarian, detail dan aksi scene. | Daftar/detail, folder dan aksi scene. | Implemented untuk email fiktif. |
| `instagram` | Profil/feed, Stories dan Reels membuka konten/media yang ditulis. | Profil/feed, story sheet dan Reels. | Implemented untuk konten dasar; DM, likes/saves dan seluruh gesture belum parity. |
| `social` | Feed X, profil, post runtime. | Feed X, post runtime dan beberapa interaksi sosial. | Implemented untuk feed dasar; komentar/notifications/linked_posts tidak semuanya memiliki alur setara. |
| `photos` | Album/foto serta sumber picker send_photo. | Album/foto serta picker send_photo. | Implemented untuk galeri authored. |
| `camera` | Foto/video yang disiapkan author dan aksi foto fiktif. | Konten app generik atas foto/video yang disiapkan. | Limited; kamera fisik dan hasil tangkapan native bukan bagian yang dibuktikan. |
| `maps` | Daftar tempat/riwayat dan detail. | Konten tempat/riwayat ditampilkan generik. | Limited; bukan navigasi peta atau GPS asli. |
| `clock` | Alarm/jam dunia sebagai daftar. | Konten terstruktur generik. | Limited; tidak menjadwalkan notifikasi alarm perangkat. |
| `music` | Daftar lagu, cover, detail audio. | Daftar lagu dengan pemutar audio. | Implemented untuk media authored; playback asli/device Unverified. |
| `browser` | Artikel, kategori, sumber, pencarian lokal, detail. | Daftar/pencarian/detail bacaan authored. | Implemented sebagai browser cerita, bukan penjelajah web umum. |
| `weather` | Cuaca kini, hourly dan daily. | Cuaca kini, hourly dan daily. | Implemented sebagai data fiksi yang ditulis author, bukan API cuaca langsung. |
| `calendar` | Grid bulan, tanggal dan detail agenda. | Grid bulan, tanggal dan agenda. | Implemented untuk kalender cerita. |
| `voice` | Editor memos; detail transkrip/audio. | Editor dan konten generik dengan kontrol audio. | Limited; perekaman mikrofon tidak tersedia pada jalur yang diperiksa. |
| `journal` | Entry harian dan detail. | Editor/konten generik. | Limited pada tampilan app khusus Flutter. |
| `tiktok` | Feed posts/video authored. | Editor/konten generik. | Limited; belum feed vertikal penuh yang setara referensi. |
| `youtube` | Daftar `videos` dan `posts`, detail media. | Seed author menggunakan `posts`; reader generik membaca konten tersebut. | Limited pada UI app dan playback lintas platform. |
| `shopee` | Editor/daftar orders fiktif. | Editor products/orders dan konten generik. | Limited; produk Flutter belum memiliki jalur toko khusus Web. |
| `bank` | Editor items; reader juga menerima transactions dan saldo fiksi. | Seed balance/transactions dan renderer generik. | Limited; kontrol author berbeda dan tidak ada pembayaran. |
| `wallet` | Katalog/editor catatan fiksi dan daftar items. | Entry author ada setelah 19 November; memakai editor konten generik, bukan dompet native. | Limited; data fiksi tanpa pembayaran. |
| `facetime` | Editor calls/detail video; scene panggilan tersedia terpisah. | Entry author ada setelah 19 November; konten calls memakai editor/reader generik. | Limited; bukan panggilan video langsung. |

`settings` merupakan utilitas reader Web/Flutter, tetapi bukan salah satu 26 `KnownApps` Go. Jangan memasukkannya ke dokumen home screen sebagai app biasa tanpa memperbarui kontrak dan validasi.

## Media dan batas UI yang perlu tetap jujur

- Go upload memproses gambar dan audio. Tidak ada jalur ingest/transcode video pada handler yang diperiksa.
- Web dan Flutter menandai field video sebagai URL video yang telah tersedia. Flutter sebelumnya menampilkan picker video generik; perbaikan 19 November menghapus opsi upload yang backend Go belum dukung.
- Video Web menggunakan elemen HTML `video`; Flutter membuka URL video melalui browser dalam aplikasi. Ini merupakan dukungan berbeda, bukan player video native yang setara.
- Frame iPhone, ikon, widget, light/dark dan reduced-motion dapat ditemukan pada kode, tetapi golden screenshot dan pengujian sentuh seluruh ukuran/device belum selesai. Jangan menyebut tampilan sudah identik dengan iOS terbaru.
- Status `hidden` dan `locked` adalah state aplikasi cerita. Menyembunyikan ikon atau menahan navigasi UI belum merupakan enkripsi atau anti-spoiler payload.

## Batas akses PIN dan progres

- GET untuk episode `ModernPublished` canonical ber-PIN hanya mengirim `modern_passcode_required`, metadata lock screen, dan revisi published. Graph/script, karakter, isi aplikasi, halaman top-level maupun preload `Episode.Pages`, serta preload `Episode.Series.Characters` tidak dikirim sebelum PIN. Status terbit dan paywall tetap diperiksa di server.
- `VerifyPublishedModernPasscode` memeriksa PIN dengan rate limit terhadap snapshot yang sama dengan `reader_document` hasilnya. Perubahan publish di antara request tidak boleh membuat PIN revisi lama membuka dokumen revisi baru. Jalur GET dan verifikasi tersedia dengan optional auth untuk episode yang memang boleh dibaca tamu.
- Kedua klien memasang phone/script hasil verifikasi, lalu memulihkan progres pada revisi yang sama. Flag `pin_unlocked` yang tersimpan tidak menggantikan dokumen yang belum diberikan server. Test Rig author tetap memakai dokumen editor.
- Jalur GET legacy masih mengirim script lengkap demi kompatibilitas; verifikasi legacy mengembalikan `valid` saja. Setelah PIN canonical valid, graph lengkap tersedia di klien. Otorisasi server per cabang/adegan belum diterapkan dan `?checkpoint=` hanya memangkas bentuk checkpoint lama.
- Pergantian revisi terbit dilindungi pada save progres; dua perangkat yang menulis progres untuk revisi sama masih menggunakan last-write-wins. Ini belum diuji dengan dua perangkat dan backend hidup.

## Bukti regresi dan hal yang masih perlu diuji

Log final Go yang telah dicatat pada 19 November menghasilkan 833 test lulus di 33 package (`.tasks/go-20261119-final.log`); tambahan regresi nested metadata setelah run itu juga lulus pada paket reader dan memerlukan penyegaran angka full suite. Cakupannya termasuk snapshot reader setelah publish gagal, publish revisi usang, status app, PIN satu snapshot dan rate limit, payload sebelum PIN, serta progres dari revisi terbit lama yang ditolak sebelum menimpa history.

Suite Web lengkap, termasuk [modern-phone-player.test.cjs](../../web_app/components/reader/modern-phone-player.test.cjs), menghasilkan 254 test lulus pada 21 suite (`.tasks/web-test-20261119-final.log`). Hook harness komponen TSX memeriksa ending Notes/Instagram, Stories/Reels, payload app lama, serta PIN metadata -> verifikasi -> dokumen reader. TypeScript dan Next build lulus; ESLint full mencatat 0 error dan 701 warning. Harness ini tidak membuktikan codec atau video dimainkan sungguhan.

Full suite Flutter pernah menghasilkan 270 test lulus. Rerun berikutnya menemukan timeout asinkron pada test navigasi reader dan sedang diperbaiki/diverifikasi ulang; hasil terakhir harus dibaca dari `.tasks/flutter-test-20261119-final.log` setelah run selesai. Analyzer tanpa isu dan build APK debug berhasil. Tidak ada klaim uji perangkat fisik, migrasi database aktif, atau deploy berdasarkan hasil tersebut.

Fixture bersama [modern-studio-fixture.json](../../contracts/modern-studio-fixture.json) dan test Flutter/Web yang ada memberi bukti subset kontrak. Dokumen ini tidak mengubah hasil subset itu menjadi klaim bahwa semua baris matriks sudah diuji langsung.

Prioritas penerimaan berikutnya:

1. Satukan bentuk editor app lanjutan dan tampilkan label Limited untuk alur yang masih generik.
2. Tambahkan editor/renderer khusus Flutter untuk `wallet`/`facetime` bila dibutuhkan author, lalu uji roundtrip data lintas platform.
3. Uji pemutaran audio/video nyata, fallback kegagalan, dan dukungan codec pada browser serta perangkat fisik.
4. Pertahankan tes alias dan palet kanonik ketika menambah tipe baru; `tweet` sekarang mengikuti aksi interaktif `post_on_x`, bukan renderer teks legacy.
5. Uji dua perangkat pada revisi yang sama. Penyimpanan progress saat ini masih last-write-wins untuk dua update yang sama-sama menunjuk revisi terbit yang sama.
6. Rancang otorisasi graph per cabang/adegan server-side bila diwajibkan produk. Gate PIN canonical sudah berlaku, tetapi respons sesudah verifikasi tetap berisi graph lengkap dan legacy GET tetap kompatibel.
7. Lakukan QC visual mobile/desktop, light/dark, reduced motion dan seluruh akhir/cabang yang dipakai sebuah episode sebelum rilis.
