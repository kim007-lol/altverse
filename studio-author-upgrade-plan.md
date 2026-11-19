# Pembaruan Studio Author Classic dan Modern

Tanggal awal: 16 November 2026. Status per 19 November: implementasi lokal sudah berjalan di ketiga stack, tetapi semua acceptance belum terpenuhi. Baca [handoff terbaru](docs/AU_STUDIO_HANDOFF_2026-11-19.md) dan [matriks kemampuan Modern](docs/research/2026-11-19-modern-capability-matrix.md) sebelum mengerjakan butir berikutnya.

Catatan: daftar di bawah tetap merupakan gerbang penerimaan produk; implementasi sebagian tidak otomatis berarti butir selesai. Antispoiler server-side penuh, QC perangkat fisik, dan parity untuk fitur bertanda Limited masih terbuka.

Gate server sebelum PIN untuk dokumen Modern canonical sudah diterapkan. Sebelum PIN, reader menerima metadata lock dan revisi saja; verifikasi mengembalikan dokumen dari snapshot yang sama dengan PIN yang diperiksa. Web/Flutter memasang dokumen tersebut sebelum memulihkan progres. Setelah PIN benar, graph lengkap tersedia; legacy GET tetap mengirim script untuk kompatibilitas. Otorisasi server per cabang/adegan belum menjadi bagian yang selesai.

Paket tambahan 19 November juga mencakup [External Link Wrapper dan BGM keempat mode](docs/plans/2026-11-19-au-modern-external-link-wrapper-plan.md), review/domain policy Web Admin, qualified read 15 detik serta penggantian bukti QRIS yang aman terhadap retry/konkurensi. Sumber baru selalu menunggu review; tidak ada auto-approve hosting atau auto-ban dari laporan. Rencana AI memory per serial tetap merupakan rancangan terpisah dan belum diimplementasikan oleh paket wrapper ini.

Target owner: Classic mengikuti kebiasaan author iFake dengan kemudahan serial/episode Altverse. Modern mengikuti UI/UX dan alur Jeanverseis, dengan virtual iPhone realistis mengacu iOS terbaru. Go, Flutter, dan Next.js harus menghasilkan dokumen dan pengalaman reader yang selaras.

Acuan bukti: [indeks riset](docs/research/README.md). Kode adalah bukti kondisi sekarang; kebutuhan owner dan spesifikasi alur adalah kriteria hasil yang dituju.

## Status implementasi yang sudah terverifikasi

| Area | Kondisi lokal 19 November | Penerimaan yang masih terbuka |
| --- | --- | --- |
| Kontrak/palet Modern | Dokumen v2 lossless, 21 tipe kompatibel, 17 tipe palet author Go/Web/Flutter, 26 app; `tweet` dinormalisasi menjadi `post_on_x`; `narasi` dan `blackout` dapat dipilih di kedua editor. | Seluruh kombinasi fitur dan UI app yang masih generik belum parity penuh. |
| Penyimpanan/publish | Draft dan published snapshot per episode, expected revision dan guard publish; progres by-ID/revisi; PIN diverifikasi pada satu snapshot dengan rate limit. | Uji backend live dan progres dua perangkat pada revisi sama; otorisasi cabang/adegan server-side. |
| Author/reader | Editor canonical, Test Rig, flow/app gates, upload gambar/audio dan URL video; output reader serta instalasi dokumen sesudah PIN memiliki tes regresi. | Playback media nyata, perbandingan visual seluruh app/cabang, dan perangkat fisik. |
| Classic | Composer, Playground -> login/onboarding -> Cast/seri/episode, idempotensi, palet 46 skin, render fail-closed, bookmark envelope dan deep link perangkat baru telah diperbaiki. | QC seluruh skin/rasio dan gesture terhadap iFake, termasuk perangkat nyata. |
| Discoverability/akses | Builder sesuai format, daftar episode dibersihkan saat pindah seri; endpoint Classic menolak episode Modern; format seri terkunci sesudah dibuat; validasi paket ditangani server. | Uji author baru lintas platform pada backend hidup, tanpa mengasumsikan label paket referensi sama dengan Altverse. |
| Pembayaran/seri | Top-up baru hanya QRIS manual; pilih varian -> Bayar -> modal QRIS -> screenshot bukti wajib -> WhatsApp -> review admin. Judul/cover/deskripsi/multi-genre seri dapat diedit. | Tidak ada pembayaran nyata atau aktivasi Pro produksi diuji; webhook Midtrans hanya dipertahankan untuk transaksi historis. |

Hasil unit/regresi, typecheck, lint, build, APK dan QC browser yang selesai dimutakhirkan pada [handoff](docs/AU_STUDIO_HANDOFF_2026-11-19.md). Timeout lama pada test reader Flutter sudah diperbaiki; jangan memakai hasil run lama sebagai status terkini. Bukti lokal ada pada `.tasks/` dan `scratch/`, dengan pemisahan antara mock browser, integration widget dan HTTP backend nyata. Hasil lokal tidak membuktikan deployment, migrasi database aktif, perangkat fisik, atau parity 100 persen.

## Urutan kerja dan gerbang penerimaan

- [ ] 1. Kunci fixture dan kontrak bersama di contracts/. Definisikan PhoneDoc/ScriptDoc v2 lossless, aplikasi/scene yang didukung, pesan, pilihan, ending, layout HP, progres graph, dan lingkup serial/episode. Verifikasi: satu fixture lengkap tetap ekuivalen setelah normalisasi Go, TypeScript, dan Dart, termasuk extension fields.
- [ ] 2. Perbarui penyimpanan Modern di Go secara additive: paket draft episode berisi phone/script yang konsisten, revisi untuk konflik, dan snapshot publish. Verifikasi: edit episode B tidak mengubah HP episode A; save draft terbit tidak mengubah reader sampai publish update; kegagalan save tidak meninggalkan setengah perubahan.
- [ ] 3. Hubungkan dokumen kanonik dan editor Modern Web/Flutter. Terapkan library serial/episode, Detail cerita, Karakter, Tulis cerita, Coba sebagai pembaca, Terbitkan; device/home manager dan per-app editor masuk kelompok yang sesuai. Verifikasi: alur yang sama tanpa edit JSON, dapat berpindah platform tanpa kehilangan field.
- [ ] 4. Lengkapi authoring dan runtime Modern bersama: scene.messages, choice destinations/responses, photo/call/app triggers, ending, chat eksploratif, dan progres berdasarkan scene ID/revision. Verifikasi: seluruh jalur fixture bercabang mencapai ending yang benar di Test Rig dan reader Web/Flutter setelah save/reopen.
- [ ] 5. Verifikasi virtual iPhone terhadap referensi iPhone/iOS yang didokumentasikan: frame/depth, Dynamic Island, lockscreen, passcode, home/dock/widgets, ikon, notifications, app transitions, dan motion/material fallback. Verifikasi: token visual bersama, screenshot fixture light/dark pada Web/Flutter, area sentuh tidak berubah oleh efek 3D, reduced-motion/contrast tetap terbaca. Jangan mengklaim identik dengan iOS terbaru tanpa bukti visual.
- [ ] 6. Stabilkan dokumen Classic, pemulihan draft, UID/idempotensi save/import, acknowledgement error, rasio episode, template serial, dan render artifact. Verifikasi: retry tidak menambah slide; draft lokal lebih baru dapat dipulihkan; preview/export/upload/reader memiliki rasio dan isi sama.
- [ ] 7. Rombak Classic Web/Flutter menjadi composer percakapan dengan bar pengirim dan input bawah yang tetap terjangkau; pengaturan di sheet, tap bubble mengedit bubble yang dipilih. Lengkapi reply/reaction/status/media/reorder/split/continuation dan undo dengan kemampuan setara. Verifikasi: menulis serta memperbaiki percakapan 20 pesan pada layar kecil tanpa scroll melewati form pengaturan.
- [ ] 8. Sambungkan Playground -> login -> serial/episode, Cast/album aset lintas part, QC gambar hasil render, publish, dan promo export. Verifikasi: draft percobaan terbawa tepat sekali, template tersedia di part berikutnya, QC membuka kembali slide yang perlu diedit.
- [ ] 9. Jalankan pengujian akhir Go/Next.js/Flutter dan QC nyata Chrome/Safari/Android/iPhone: membuat, mengedit lintas platform, kehilangan koneksi, reopen, preview, publish, update, export, dan reader. Verifikasi: semua acceptance dalam audit lolos; screenshot serta hasil per fitur dicatat. Build sukses saja tidak menandai paritas selesai.

## Pembagian kerja

Go/kontrak, Flutter, dan Next.js dapat dikerjakan paralel sesudah bentuk fixture dan kontrak disepakati secara teknis. Perubahan kontrak wajib mengubah adapter kedua klien dan reader dalam paket pekerjaan yang sama. Pekerjaan Classic dan Modern dibagi menurut file yang dimiliki masing-masing worker. Pertahankan edit working tree pihak lain. Migrasi ke database aktif dan deploy merupakan langkah terpisah dari implementasi lokal.

## Definisi selesai

Author dapat membuat karya lengkap dengan alur referensi, menyimpan, membuka ulang di platform lain, mengedit, mencoba, dan menerbitkan; reader memainkan hasil yang sama. Semua opsi yang ditawarkan mempunyai jalur edit -> simpan -> baca -> render yang teruji. Keterbatasan bukti iFake gesture harus diselesaikan melalui observasi aplikasi sebelum mengklaim replika interaksi persis.
