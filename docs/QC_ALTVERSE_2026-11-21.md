# Panduan audit QC Altverse per 21 November 2026

Batch awal panduan ini mencakup 20 commit dari `77ca294` sampai `f3d29ef` di branch `kim007-lol/feat/author-studio-cross-platform`. Perubahannya meliputi Author Studio dan Reader, pembayaran QRIS manual, pengelolaan seri, batas Author Free/Pro, AI Author Studio, routing provider di Admin, serta perbaikan akun, notifikasi, dan UI. Baseline sebelum batch adalah `3034454`.

**LIVE:** API/Web/Admin `2026.11.21.5` dari `377a118`, dirilis **21 November 2026 pukul 17.43.40 WIB**. Penerimaan API 60/60 dan smoke publik 15/15 lulus. **DITAHAN:** perbaikan Google, persetujuan, penghapusan akun, moderasi, dan UX AI terbaru masih lokal bersama dependensi locale; owner meminta tidak membangun APK/AAB maupun image dan tidak deploy sampai ada izin baru. [Status lengkap live, lokal, dan artefak](#rilis-qc-10-terverifikasi-dan-perubahan-lokal-yang-ditahan)

Putaran lanjutan QC-10 menindaklanjuti 25 temuan audit lapangan. Perubahan kode dan hasil uji terbaru dibedakan dari snapshot produksi sebelumnya pada [rekonsiliasi QC-10](#rekonsiliasi-temuan-qc-10). Dokumen ini tetap menjadi panduan QC tunggal; laporan terdahulu dipertahankan sebagai bukti historis.

## Daftar isi dan persiapan QC

| Bagian | Cakupan QC |
| --- | --- |
| [Author Studio Classic, Modern, dan Reader](#studio-classic-modern-dan-reader) | Cara menemukan Studio, editor dan preview, draft, publikasi, player, konten lama, serta tema terang/gelap dan layar sempit. |
| [QRIS manual, seri, dan Author Pro](#qris-manual-pengelolaan-seri-dan-author-pro) | Pemilihan paket, modal pembayaran, kirim atau ganti bukti, WhatsApp, verifikasi, edit seri, kategori, dan batas paket. |
| [AI Author Studio dan AI Router](#ai-author-studio-dan-router) | Tujuan bantuan, memori seri, rencana episode, proposal, apply/undo, sumber foto/link, kuota, rotasi key, fallback, dan operasi Admin. |
| [Akun, push, dan stabilitas layar](#akun-notifikasi-dan-stabilitas-layar) | Google Web/APK, Firebase, isolasi akun dan role, Profile, loading/retry, katalog gagal, dan cache Web. |
| [Hardening keamanan dan Android](#hardening-keamanan-akun-dan-android) | Hapus akun, sesi dan WS ticket, laporan/moderasi, rute legal, secure storage, App Links, R8, serta batas distribusi Play. |
| [Rekonsiliasi QC-10](#rekonsiliasi-temuan-qc-10) | Penyebab, perbaikan, dan batas penutupan Q10-01 sampai Q10-25, termasuk countdown QRIS Web/Flutter. |
| [Live dan perubahan yang ditahan](#rilis-qc-10-terverifikasi-dan-perubahan-lokal-yang-ditahan) | Rilis 5 yang sudah aktif, APK lama, patch lokal, instruksi penahanan build/deploy, serta batas verifikasi perangkat. |

[Bukti uji dan kriteria sign-off](#bukti-uji-dan-kriteria-sign-off) | [Jejak commit](#jejak-commit-untuk-audit-kode)

Siapkan satu Reader, satu Author Free, satu Author Pro, dan satu Admin uji. Pakai satu seri Classic dan satu seri Modern khusus QC. Untuk uji akses, siapkan reader yang memiliki dan tidak memiliki akses episode. Untuk QRIS, gangguan provider, dan skenario kegagalan yang mengubah data, gunakan staging atau fixture. Lakukan smoke publik dengan GET tanpa sesi. Untuk Android, catat versi APK, versi OS, tema, pembesaran teks, dan keadaan aplikasi ketika push diterima.

Jalankan satu alur lengkap per format dari Hub Author sampai Reader. Ulangi dari Web dan APK untuk memeriksa hasil simpan, publish, dan baca lintas klien. Lanjutkan dengan kasus batas Free/Pro, QRIS, kegagalan provider, login Google, dan push. Gunakan ID dari setiap bagian saat mencatat hasil.

| ID kasus | Lingkungan, versi, dan role | Hasil aktual | Bukti aman atau ID bug | Status |
| --- | --- | --- | --- | --- |
| Isi ID dari matriks | Isi build dan akun uji | Isi hasil yang diamati | Screenshot, response code/request ID, atau log tanpa credential | Lulus / Gagal / Terblokir / Belum diuji |

## Versi yang diuji dan status per lingkungan

| Komponen | Versi yang tercatat | Bukti dan batas |
| --- | --- | --- |
| Go produksi | `altverse-api:2026.11.21.5`, `377a118` | API sehat, skema sampai `000032` aktif, Firebase override dipertahankan, 60 pemeriksaan penerimaan API serta 15 smoke publik lulus. |
| Web produksi | `altverse-web:2026.11.21.5`, `377a118` | Legal, deletion, robots, dan App Links terverifikasi publik. Kode Web sama dengan yang lulus browser fixture dan 14 kombinasi Studio pada build lokal. |
| Admin produksi | `altverse-admin:2026.11.21.5`, `377a118` | Container berjalan dengan restart count nol; robots publik terverifikasi. Pool 5 provider/16 key tetap ada. |
| Android yang sudah dibangun | APK/AAB `1.0.2+3`, source `377a118` beserta patch Settings lama, package `com.altverse.app`, minimum API 24/target 36 | Signature APK v2 dan AAB JAR diverifikasi. **Belum memuat patch Google/consent/delete lokal terbaru.** [APK lama](../scratch/qc10-fixes-20261121/altverse-1.0.2-qc10.apk), [AAB lama](../scratch/qc10-fixes-20261121/altverse-1.0.2-qc10.aab), [metadata](../scratch/qc10-fixes-20261121/release-verification.json). |
| iOS | Source Flutter dan integrasi platform, minimum iOS 15 | Build dan penerimaan perangkat masih perlu dilakukan pada lingkungan Apple dengan konfigurasi Firebase dan APNs yang sesuai. [Handoff push](PUSH_NOTIFICATION_HANDOFF_2026-11-20.md) |
| Pool AI | Snapshot setelah impor pada 20 November | 5 provider, 16 key, 9 key aktif dari Token Harbor dan AnyModel, 7 dijeda. Status sehat, kuota, dan cooldown bisa berubah. Periksa Admin saat QC. [Bukti live](LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md) |
| Source lokal terbaru | Baseline Flutter auth `c9b2226`; source lintas stack `working-tree 2026-11-21T20:31:00+07:00`, basis `c9b2226`, dengan migrasi lokal `000033` (moderasi) dan `000034` (kepemilikan i18n paralel) | Belum dirilis. Tidak ada APK/AAB baru dari source ini. Kelanjutan build dan deploy menunggu izin baru owner. |

## Perubahan yang masuk ke batch ini

| Area | Hasil untuk pengguna | Sumber implementasi |
| --- | --- | --- |
| Classic Author | Pilihan Studio atau unggah slide, composer untuk cast dan panel, template seri, Playground, simpan dan publish, render-upload, serta ekspor. | `77ca294`, `b0a19cb`, `716e363` |
| Modern Author | Alur pengaturan cerita dan virtual phone, scene dan cabang, flow map, preview, draft, publikasi snapshot, serta opsi sumber eksternal dengan moderasi. | `77ca294`, `b0a19cb`, `716e363` |
| Reader dan discovery | Penentuan format episode, player Modern, carousel Classic, bookmark panel, progres, keamanan akses/PIN, musik episode, dan pembacaan tautan yang disetujui. | `77ca294`, `ae688cb` |
| Seri, QRIS, dan Pro | Edit judul, sampul, metadata, dan beberapa kategori. Checkout QRIS manual untuk koin dan Pro, pengiriman atau penggantian bukti, konfirmasi WhatsApp, serta batas fitur di klien dan server. | `77ca294`, `ae688cb` |
| AI penulisan | Memori per seri, diskusi, Blueprint, job persisten, proposal terstruktur, cek lalu apply atau undo, impor konteks foto/link, serta kuota. | `e09f25b`, `6f3c99a`, `127471e`, `b0a19cb`, `5809042` |
| Router dan Admin | Kelola provider dan key dari Admin, credential terenkripsi, perputaran dan fallback, batas pemakaian, serta indikator kesehatan pool. | `3000307`, `2f37fea`, `6b1af0d` |
| Akun, push, dan layar | Google runtime config, Firebase dan lifecycle sesi, profil XP, layout dan retry, pemisahan data per akun, serta header cache privat. | `5809042`, `ae688cb`, `cd19014` |
| Keterbacaan Studio | Tema kontrol Classic Flutter selaras dengan latar editor. Toolbar tetap dapat diakses pada layar kecil. Modern Flutter menjaga judul, aksi simpan, dan preview. Kedua Studio Web membungkus judul panjang dan tombol Modern menyesuaikan kontras aksen. | `716e363` |

Migrasi di batch ini bersifat additive. `000026` menambah snapshot Modern, `000027` menambah ID panel Classic dari klien, `000028` menambah template Classic per seri, `000029` menambah sumber eksternal episode, `000030` menambah penyimpanan AI Studio, `000031` menambah routing provider, dan `000032` menambah hardening akun/sesi. Rilis QC-10 yang sudah aktif tidak memerlukan migrasi setelah `000032`. Patch moderasi lokal berikutnya menyiapkan migrasi additive `000033`, yang belum diterapkan ke produksi. Urutan dan prasyarat operasi ada pada [runbook DevOps](DEVOPS_AI_ROUTER_DEPLOY_2026-11-20.md) dan [aturan database](../DATABASE_GUARD.md).

## Bukti uji dan kriteria sign-off

| Bukti tercatat | Cara membacanya |
| --- | --- |
| Audit live 20 November, 57 dari 59 pemeriksaan inti lulus | Mencakup edit seri, save Studio, penguncian, alur AI, dan baca snapshot QC. Inline Modern ditolak compiler pada saat uji live. Digest menghasilkan ringkasan dengan aktor yang salah dan diperbaiki author QC. Prompt inline yang telah diperbaiki lulus uji provider nyata dengan compiler lokal. Pada snapshot 20 November pengujian ulang ini masih terbuka; penerimaan rilis 5 kemudian tercatat pada [hasil QC-10](#rilis-qc-10-terverifikasi-dan-perubahan-lokal-yang-ditahan). [Laporan E2E](LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md) |
| Audit layar dan Studio akhir, 567 tes Flutter dan 322 tes Web lulus | Flutter analyzer bersih. Build Web produksi lulus. Chromium lulus di 14 kombinasi dan 35 state. Kontras di bawah 4,5:1 dan overflow yang ditemukan pada state yang diukur turun menjadi nol. [Bukti UI](STUDIO_UI_AUDIT_2026-11-21.md) |
| Google dan Firebase | Endpoint config aktif dan FCM `validate_only` lulus. Penyelesaian login Google melalui picker dan penerimaan push fisik masih terbuka. [Bukti deploy](DEPLOY_FIREBASE_GOOGLE_2026-11-20.md) |
| Kemampuan scene dan aplikasi Modern | Periksa status per scene dan aplikasi dalam matriks. Kasus `Limited` tetap memerlukan pencatatan batas saat sign-off. [Matriks Modern](research/2026-11-19-modern-capability-matrix.md) |

Jika ada kasus gagal atau terblokir, catat langkah reproduksi, versi, dan efek pada pengguna sebelum sign-off. Beri perhatian pada akses lintas akun, pembayaran ganda, data draft yang berubah setelah gagal validasi, konten terkunci yang terlihat sebelum syarat terpenuhi, dan aksi yang tidak terlihat pada layar kecil. Matriks di atas menjadi tempat mencatat hasil manual yang belum tercakup oleh bukti sebelumnya.

## Studio Classic, Modern, dan Reader

Revisi 21 November 2026 WIB. Cakupan mulai dari penyelarasan Studio, sumber eksternal, dan Reader di `77ca294`, perbaikan integrasi editor di `b0a19cb`, sampai perbaikan tema dan layout di `716e363`.

Dokumen ini memandu pengujian Classic dan Modern di Web Next.js serta Flutter dengan backend Go. Pembayaran, manajemen seri, dan asisten AI dibahas pada bagian berikutnya dalam file yang sama.

### Akun, perangkat, dan data uji

- Pakai lingkungan QC yang bisa menyimpan draf, menerbitkan cerita, mengunggah media, dan meninjau tautan. Siapkan dua akun author yang berbeda, satu Author Free dan satu Author Pro, satu reader, akses tamu, serta akun admin untuk review sumber eksternal.
- Siapkan seri Classic, seri Modern, satu draf dan satu episode terbit per format. Sisakan episode berbayar untuk uji unlock. Pakai karakter fiksi, gambar portrait, audio pendek, dan URL video yang dapat dibuka. Siapkan satu situs HTTPS uji yang mengizinkan embed dan satu yang melarangnya.
- Jalankan alur Web pada desktop 1440 px dan HP 390 px. Ulangi regresi UI pada 320 px, tema terang dan gelap, serta zoom 125%. Uji Flutter pada layar sempit, tema terang dan gelap, ukuran teks default dan 2×, dengan keyboard tertutup dan terbuka. Catat build, browser atau perangkat, akun uji, ID episode, revisi bila relevan, hasil aktual, dan bukti per ID kasus.
- Untuk QC rilis yang sudah aktif, gunakan Web `2026.11.21.5` dan APK lama `1.0.2+3` dari `377a118`. APK ini belum memuat patch Google/consent/delete terbaru. Uji fitur lokal baru mengikuti [status penahanan](#rilis-qc-10-terverifikasi-dan-perubahan-lokal-yang-ditahan); jangan membangun atau merilis penggantinya tanpa izin baru.

```mermaid
flowchart LR
    A[AU Studio Hub] --> B[Pilih seri dan episode]
    B --> C[Classic Studio atau editor unggah gambar]
    B --> D[Modern Studio atau tautan eksternal]
    C --> E[Render slide dan publish]
    D --> F[Publish snapshot Modern atau review sumber]
    E --> G[Reader gambar dan carousel]
    F --> H[Reader ponsel virtual atau sumber eksternal]
```

### Hub, navigasi, dan keterbacaan

Hub memakai format seri yang tersimpan untuk menentukan editor. Classic menawarkan composer dan editor gambar. Modern menawarkan Studio ponsel atau sumber tautan eksternal per episode. Ketika seri diganti, daftar episode sebelumnya dikosongkan. Web menunggu hidrasi sesi sebelum memuat kelola episode, memberi cara mencoba lagi saat fetch gagal, dan mengabaikan hasil permintaan lama. Flutter menampilkan jalur Playground sejak alur awal dan dari Hub. [Hub Web](../web_app/app/author/builder/page.tsx), [pemilihan rute](../web_app/lib/au-studio-navigation.ts), [Hub Flutter](../frontend/lib/features/author/screens/au_builder_placeholder_screen.dart).

Bug Classic Flutter yang dilaporkan berasal dari latar editor gelap yang meminjam gaya kontrol terang. Tema editor kini meliputi kolom, dropdown, AppBar, dan dialog. Tema slide masih mengikuti desain yang dipilih author. Pada layar sempit, Simpan dan Publish berada pada baris tersendiri, dan aksi tambahan dapat dibuka dari Menu Lanjutan. Playground ikut memakai tema editor dan membatasi lebar dropdown. [Tema Classic](../frontend/lib/features/author/studio/classic_studio_theme.dart), [Classic Studio Flutter](../frontend/lib/features/author/screens/classic_studio_screen.dart).

Pada Modern Flutter, judul AppBar mendapat ruang, aksi simpan menjadi ringkas di layar sempit, dan status draf menyesuaikan ruang saat keyboard terbuka. Preview ponsel pada Test Rig menyesuaikan skala teks. Web Classic dan Modern membungkus judul panjang tanpa spasi. Modern Web memilih teks gelap atau terang berdasarkan kontras dengan warna aksen. [Modern Flutter](../frontend/lib/features/author/screens/modern_studio_screen.dart), [Modern Web](../web_app/components/studio/modern/modern-studio.tsx), [Classic Web](../web_app/components/studio/classic/ClassicStudioWorkspace.tsx).

| ID | Langkah uji | Hasil yang diharapkan |
| --- | --- | --- |
| ST-01 | Masuk sebagai author baru. Buka Hub atau Kelola Episode. Pilih dua seri yang berbeda format beberapa kali saat jaringan lambat. | Setiap seri membuka daftar dan editor miliknya. Classic menawarkan Studio dan unggah gambar. Modern mengarah ke Studio Modern atau pengaturan sumber eksternal. Hasil dari seri lama tidak muncul setelah seri berganti. |
| ST-02 | Buka ulang halaman kelola episode Web dengan sesi sah. Simulasikan kegagalan jaringan lalu gunakan coba lagi. | Selama menunggu sesi, UI menampilkan kondisi pemuatan. Setelah sesi siap, daftar dan format benar. Kesalahan menampilkan pesan dan aksi mencoba lagi. |
| ST-03 | Flutter Classic dan Playground. Gunakan kedua tema pada 320/390 px. Buka dropdown skin/rasio, isi kolom, buka dialog dan Menu Lanjutan. | Label, nilai, hint, tombol, dan dialog terbaca. Kontras teks kontrol yang diperiksa minimal 4,5:1. Dropdown tidak melebar keluar layar. Simpan/Publish Classic dapat disentuh. Mengganti tema editor tidak mengganti warna slide pilihan author. |
| ST-04 | Flutter Modern. Buka episode berjudul panjang pada 320 px, aktifkan teks 2×, buka keyboard di composer, simpan dan buka Test Rig. | Judul terlihat, kontrol simpan tetap dapat dipakai, status draf tidak menutupi editor, dan preview serta aksi utama dapat dijangkau. |
| ST-05 | Web Classic dan Modern. Pakai judul panjang tanpa spasi. Periksa tema terang dan gelap, viewport 320/390/1024/1440 px dan zoom 125%. Coba beberapa aksen Modern. | Halaman tidak memiliki scroll horizontal akibat toolbar atau judul. Tombol kembali dan aksi utama tetap dapat dijangkau. Kontras teks tombol yang diukur minimal 4,5:1. |
| ST-06 | Ganti platform saat menguji episode yang sama. Pada jalur biasa, masuk dengan author kedua dan buka episode author pertama. | Draf dan revisi yang berhasil disimpan dapat dimuat di platform lain. Akun kedua tidak memperoleh akses edit atau dokumen author milik akun pertama. |

### AU Classic

#### Fitur dan perubahan Classic

| Fitur | Perilaku yang tersedia |
| --- | --- |
| Playground dan impor | Tamu dapat membuat slide contoh. Draf lokal dapat dibawa melalui masuk/daftar, pemilihan seri dan episode, serta sinkronisasi Cast. Draf yang dibawa dibersihkan setelah render konfirmasi berhasil. |
| Composer | Bar Cast, editor pesan, kanvas dan strip panel berada dalam satu ruang kerja. Author dapat menempel outline, menambah dan mengedit pesan, mengatur pengirim, menggunakan reply, reaksi, pemisah waktu, indikator audio, pesan ditarik, dan memecah chat ke slide baru sesuai skin. |
| Cast dan aset seri | Panel menyimpan referensi karakter seri. Nama, handle, avatar dan atribut karakter mengikuti perubahan Cast pada editor. Nama kontak khusus panel dapat dipertahankan. Album aset serta template panel dapat dipakai di episode lain pada seri yang sama. |
| Panel siap pakai | Tambah, duplikat, hapus, atur urutan, undo/redo, pulihkan draf lokal, dan konversi naskah Classic lama. Retry create memakai identitas panel klien agar request ulang tidak menggandakan panel. |
| Skema | 11 kategori, 13 mode, 46 skin, 18 skin terlarang, dan render lebar 1080 px. Rasio `4:5`, `1:1`, `3:4`, `9:16`. Batas skema mencakup 100 panel per episode, 40 karakter per seri, serta 40 pesan per panel. Periksa variasi skin di kontrak pusat. |
| Rute hasil jadi | Author yang sudah memiliki screenshot atau gambar dapat memakai editor unggah gambar. Episode yang disusun di Studio dirender klien dan hasilnya diunggah untuk Reader carousel. |
| Pemeriksaan dan ekspor | QC Carousel menampilkan urutan hasil render sebelum terbit. Export ZIP memakai hasil tersimpan. Promo ZIP dibuat lokal dari kanvas untuk promosi. Pemeriksaan render di Go menahan publish jika ada panel belum dirender atau pemeriksaannya gagal. |

Pola composer mengambil referensi alur iFake untuk penulisan chat dan hasil gambar. Cakupan tema dan kontrol mengikuti kontrak Altverse serta kemampuan skin yang dipilih. [Skema Classic](../contracts/classic-panel-schema.json), [token render](../contracts/classic-panel-tokens.json), [layanan panel](../backend_golang/services/classic_studio_service.go), [aturan publish](../backend_golang/services/episode_content_guard.go), [referensi iFake](research/2026-11-16-ifake-reference-research.md).

| ID | Langkah uji | Hasil yang diharapkan |
| --- | --- | --- |
| CL-01 | Dari Playground tanpa login, buat satu slide, muat ulang, lalu teruskan melalui masuk/daftar ke seri dan episode Classic. | Slide muncul kembali setelah reload. Setelah memilih episode, isi, tema, rasio, dan Cast terimpor. Draf lokal baru dibersihkan setelah render sukses. |
| CL-02 | Saat menyimpan impor Playground pada jaringan uji, gagalkan satu render upload. Buka kembali lalu coba simpan lagi. | UI memperlihatkan kegagalan dan draf masih dapat dipulihkan. Setelah retry, hanya ada satu panel untuk tiap panel yang dibuat. |
| CL-03 | Tambah dua karakter, pilih satu sebagai pengirim, masukkan teks dan gambar, atur reaksi, reply, separator, dan status bar. Pindahkan pesan tengah ke slide kedua, duplikat, reorder, lalu undo/redo. | Pembicara, media, urutan pesan dan panel, serta pengaturan yang disalin cocok dengan kanvas. Reload setelah simpan mempertahankan urutan terakhir. |
| CL-04 | Ubah nama/avatar Cast yang dipakai beberapa panel. Atur nama kontak lokal pada satu panel, gunakan satu aset dan template seri di episode lain. | Panel yang merujuk `char_key` mengikuti identitas Cast pada editor. Override panel tetap berlaku. Aset dan template seri dapat dipilih dari episode lain pada seri yang sama. Reader melihat perubahan visual setelah slide terkait dirender ulang. |
| CL-05 | Buat sampel chat, post, narasi, profile, story, story notes, call, lockscreen, live, inbox, corpo, cover, dan image. Periksa pengaturan dan kanvas pada Web/Flutter. | Picker dan kontrol cocok dengan mode/skin. Skin terlarang dan data di luar batas ditolak dengan pesan yang dapat dipahami. Isi yang valid tampil dalam QC. |
| CL-06 | Jalankan QC Carousel, simpan dan render masing-masing rasio dasar. Periksa gambar dan ZIP server, lalu buat Promo ZIP lokal. | Urutan sesuai editor. Ukuran `4:5` adalah 1080×1350, `1:1` 1080×1080, `3:4` 1080×1440, `9:16` 1080×1920. ZIP dapat dibuka. Promo ZIP dapat dibuat dari kanvas lokal tanpa operasi simpan ke storage server. |
| CL-07 | Coba publish draf yang panelnya belum berhasil dirender. Pulihkan dengan Simpan & Render, publish, lalu buka sebagai reader. Pada episode uji yang sudah terbit, ubah satu panel, periksa QC, kemudian Simpan & Render. Ulangi pengamatan reader saat mengubah urutan atau menghapus panel uji. | Publish pertama ditahan sampai render lengkap. Setelah berhasil, carousel memuat slide benar. Pada episode terbit, Simpan & Render, perubahan urutan, dan penghapusan panel dapat langsung memperbarui halaman pembaca. |
| CL-08 | Dari Kelola Episode pilih editor gambar, unggah dua screenshot, atur urutan, dan publish data uji. Di episode lain, coba Konversi Naskah Lama jika opsi tersedia. | Episode unggah gambar menampilkan gambar dalam urutan yang disimpan. Konversi menghasilkan panel editable untuk naskah Classic yang didukung. Jalur halaman/Classic menolak episode Modern. |

### AU Modern Studio

#### Fitur dan perubahan Modern

| Fitur | Perilaku yang tersedia |
| --- | --- |
| Wizard | Web memakai `Detail → Karakter → Tulis cerita → Coba baca → Terbitkan`. Flutter memakai `Detail cerita → Karakter → Tulis cerita → Coba sebagai pembaca → Terbitkan`. Pengaturan perangkat dan layar utama ada pada bagian Detail. Adegan dan konten aplikasi ada di bagian Tulis cerita. |
| Ponsel virtual | Lockscreen, jam/tanggal/cuaca fiksi, wallpaper, PIN dan petunjuk, home, dock, widget, dan ikon app dapat disusun. Status aplikasi `active`, `hidden`, `locked` dipertahankan saat disimpan. Preview Web tampil berdampingan pada layar lebar dan dapat dialihkan pada layar sempit. Flutter memakai Test Rig dalam wizard. |
| Karakter dan chat | Kelola karakter dan peran sebagai lawan bicara. Gunakan aplikasi chat utama, aplikasi kedua bila paket mengizinkan, pilihan nama reader, dan placeholder nama di cerita yang mendukungnya. |
| Adegan dan cabang | Pilih awal cerita, tambah, edit dan susun adegan, buat opsi tujuan dan poin, serta periksa cabang/ending di Flow Map. Palet author memuat 17 tipe kanonik. Kontrak menerima 21 tipe termasuk alias lama untuk kompatibilitas. |
| Konten app dan media | Editor memuat katalog 26 app cerita, di antaranya chat, Notes, Mail, Instagram, X, Photos, Calendar, Weather dan Music. Gambar dan audio bisa diproses via upload Go. Video memakai URL yang sudah tersedia. |
| Draf, konflik, duplikat | Simpan draf meski isinya belum lengkap, tampilkan revisi draf/terbit, pulihkan salinan perangkat, dan tangani konflik sebelum menimpa. Duplikat dan Episode lanjutan memiliki pilihan alur masing-masing, serta menghasilkan episode baru dengan revisi tersendiri. |
| Terbit dan uji baca | Test Rig memakai dokumen editor. Publish mengirim revisi draf hasil simpan, memvalidasi dokumen, lalu memindahkan snapshot reader jika valid. Perubahan yang belum tersimpan, revisi usang, dan kegagalan upload/publish mempertahankan snapshot sebelumnya. |

Dokumen v2 menyimpan `phone` dan `script` per episode. Server menautkan snapshot draf dan terbit secara terpisah. Jalur legacy masih dapat dibaca menggunakan kontrak kompatibilitas. [Kontrak Modern](../contracts/au-modern-contract.json), [fixture bersama](../contracts/modern-studio-fixture.json), [layanan snapshot](../backend_golang/services/modern_studio_service.go), [matriks scene dan app](research/2026-11-19-modern-capability-matrix.md).

| ID | Langkah uji | Hasil yang diharapkan |
| --- | --- | --- |
| MO-01 | Buat Modern Studio. Atur wallpaper, jam, PIN 4–8 digit dan petunjuk, widget, dock, status app, serta dua karakter. Simpan lalu buka di platform lain. | Data perangkat, status, karakter, dan revisi tetap sama. Ikon `hidden` dan `locked` mengikuti perilaku cerita pada Reader. |
| MO-02 | Buat `chat → choice` dengan dua tujuan berbeda. Masukkan respons pilihan, poin, dan dua ending. Uji semua jalur via Test Rig dan lihat Flow Map. | Awal cerita, pengungkapan chat, pilihan, target, poin, dan ending yang muncul cocok dengan dokumen. Test Rig memakai revisi editor tanpa mengubah snapshot publik. |
| MO-03 | Tambahkan `photo` dan `send_photo`. Gunakan gambar yang hanya terpasang pada adegan untuk pilihan foto wajib. Di Test Rig coba foto yang salah lalu pilih yang benar. | Foto wajib juga muncul di picker. Foto yang salah tidak memajukan cerita. Foto benar dapat dipratinjau, dikirim, dan melanjutkan adegan. |
| MO-04 | Buat rangkaian interaktif `call`, `write_note`, `note_unlock`, `post_on_x`, `mail`, `narasi`, dan `blackout`. Coba terima/tolak panggilan, kata pembuka keliru/benar, aksi posting, serta ending. | Cabang hanya maju setelah aksi yang diminta. Catatan, feed, dan mail berubah sesuai aksi di ponsel cerita. Uji `tweet` legacy dan pastikan meminta aksi posting yang sama. |
| MO-05 | Simpan draf dengan pilihan kosong, tanpa tujuan, foto tanpa media, panggilan belum terisi, atau PIN belum selesai. Buka layar terbit dan pilih pesan validasi. | Draf yang belum lengkap dapat disimpan sesuai validasi draf. Publish ditahan oleh validasi terbit, dan pesan menunjuk langkah, adegan atau kontrol yang dapat diperbaiki. |
| MO-06 | Buka episode di dua editor. Simpan versi pertama, lalu simpan atau terbitkan dari editor kedua dengan revisi lama. Uji juga mengubah draf ketika simpan sedang berjalan. | Konflik meminta author memeriksa revisi dan menyediakan pilihan pemulihan yang tersedia. Editor tidak mengklaim versi usang berhasil terbit. Reader tetap melihat snapshot terbit terakhir sampai publish yang baru berhasil. |
| MO-07 | Buat Duplikat episode dan Episode lanjutan dari episode tersimpan. Ubah hasilnya lalu muat ulang sumber. | Kedua aksi membuat draf terpisah dengan revisi awal 1. Duplikat menyalin phone dan script. Episode lanjutan membawa pengaturan phone, BGM, dan harga, serta memulai script baru dengan adegan Pembuka dan Penutup. Episode sumber mempertahankan isi aslinya. |
| MO-08 | Sebagai Free, coba simpan 16 adegan atau aktifkan chat kedua. Ulangi sebagai Pro. | Go menolak kondisi Free dengan pesan yang menjelaskan batas dan akses Author Pro. Revisi server tetap pada versi terakhir yang sah. Pro dapat melewati batas khusus Free dan tetap mengikuti validasi dokumen. |
| MO-09 | Uji app inti (`chat`, `notes`, `mail`, `instagram`, `social`, `photos`, `calendar`, `weather`) dengan satu item masing-masing. Buka app di editor, Test Rig, dan Reader. | Item tersimpan dapat dibaca dan kontrol inti bekerja sesuai jenis app. Catat variasi UI dan field menurut matriks per platform, terutama Stories/Reels dan app ber-UI generik. |
| MO-10 | Lampirkan audio serta URL video yang masih aktif, lalu uji media gagal. Amati ukuran frame dan keterbacaan ponsel pada desktop dan HP. | Audio dan video bisa dijalankan dengan mekanisme platform yang tersedia. Web memakai elemen video. Flutter dapat membuka URL video melalui browser dalam aplikasi. Gagal memuat media tetap memberikan alur UI yang bisa ditinggalkan. |

#### Modern dengan tautan eksternal

Author dapat mengecek dan menyimpan tautan HTTPS per episode, memasang BGM, lalu melihat status dan alasan review. Sumber baru atau sumber yang berubah kembali ke draf dan `pending_review`. Admin dapat meninjau antrean, mengonfirmasi hak sumber yang terdeteksi duplikat, memberi alasan penolakan, dan mengatur kebijakan domain. Go memvalidasi URL, origin, redirect, domain, serta revisi sumber. Mode native dan sumber eksternal saling terpisah pada save, clone, dan publish. [Layanan sumber](../backend_golang/services/external_episode_service.go), [review Admin](../backend_golang/controllers/admin/external_link_controller.go), [form Flutter](../frontend/lib/features/author/screens/modern_external_episode_screen.dart).

| ID | Langkah uji | Hasil yang diharapkan |
| --- | --- | --- |
| MO-11 | Simpan sumber eksternal milik QC dengan fragment yang diperlukan. Coba terbitkan saat `pending_review`. Minta admin menolak dengan alasan, perbaiki URL, lalu review dan terbitkan. | Sumber yang menunggu review tidak dapat terbit. Alasan penolakan terlihat. Setelah sumber disetujui dan episode terbit, URL navigasi tetap membawa fragment asli yang diperlukan. |
| MO-12 | Coba URL HTTP, domain internal Altverse, dan perubahan tautan ketika halaman edit lama masih terbuka. Uji review sumber yang sudah berubah dari layar admin sebelumnya. | Input yang tidak diizinkan ditolak dengan pesan yang jelas. Perubahan source mempunyai revisi baru. Pengedit atau Admin yang memakai revisi sebelumnya mendapat konflik. |

### Reader dan discoverability

Reader menentukan jenis tampilan dari format dan sumber episode. Classic mendukung tampilan gambar dan carousel berurutan dengan masterlist, bookmark panel, komentar panel, serta tautan `panel_uid`. Modern membangun ponsel virtual dari snapshot terbit dan memulihkan progres episode pada revisi yang sesuai. Sumber eksternal memakai iframe sandbox atau fallback ke situs asal di Web, serta WebView dengan batas navigasi origin di Flutter. FYP, pencarian, lanjut baca, detail seri, daftar episode, dan status unlock membentuk jalur masuk Reader. [Pemilih Reader Web](../web_app/components/reader/reading-view.tsx), [Reader Flutter](../frontend/lib/features/reader/screens/reading_screen.dart), [Discover Go](../backend_golang/controllers/reader/discover_controller.go).

| ID | Langkah uji | Hasil yang diharapkan |
| --- | --- | --- |
| RD-01 | Temukan seri terbit melalui FYP atau cari judulnya. Uji sort terbaru, buka detail dan daftar episode. Buka juga satu draf dari akun reader/tamu. | Hasil terbaru dapat dipilih, navigasi membawa ID seri/episode sesuai, status akses konsisten, dan draf tidak dapat dibaca oleh reader/tamu. |
| RD-02 | Baca Classic Studio terbit, geser semua panel, bookmark panel tengah, buka kembali dari bookmark/deep link di perangkat atau browser bersih, lalu buka masterlist. | Panel muncul berurutan. Tautan `panel_uid` membuka panel target tanpa bergantung pada progres lokal. Status bookmark awal terbaca benar. Masterlist menuju episode yang dipilih. |
| RD-03 | Buka Modern canonical ber-PIN melalui akun reader dan tamu pada episode yang memang dapat dibaca tamu. Coba PIN salah lalu PIN benar. | Sebelum PIN, respons menyediakan metadata lockscreen dan revisi yang dibutuhkan. Setelah verifikasi benar, client mendapat dokumen reader dari snapshot yang diperiksa, membuka home, lalu memulihkan progres yang sesuai. PIN salah tidak membuka cerita. |
| RD-04 | Baca satu cabang Modern hingga tengah, keluar, lalu buka lewat Lanjut Baca dan cek pilihan/skor/posisi. Terbitkan revisi baru pada data QC dan buka lagi. | Lanjut Baca kembali ke episode yang tepat. Progres yang tersimpan diterapkan pada revisi terbit yang cocok. Simpan progres dari revisi lama ditolak setelah rilis revisi baru. |
| RD-05 | Uji episode berbayar dengan reader yang belum membuka akses, lalu unlock dengan saldo QC dan muat ulang daftar. | Media cerita menunggu akses. Unlock memperbarui status episode dan saldo sesuai harga. Episode berstatus draf atau seri draf tidak dapat dibeli. |
| RD-06 | Buka dua sumber eksternal QC yang berbeda kebijakan embed. Periksa kartu sumber, tombol buka sumber, balik ke episode, laporan, serta BGM. Di Flutter pindah ke belakang dan kembali. | Web mencoba iframe bila diizinkan dan menyediakan fallback ketika diblokir. WebView membatasi navigasi pada origin sumber. Keluar atau kehilangan akses membersihkan sumber dan media. Reader tetap bisa kembali ke navigasi Altverse. |
| RD-07 | Untuk satu sumber eksternal, bandingkan keluar sebelum dan sesudah 15 detik. Ulangi dengan tamu dan reader login pada data QC. | View yang memenuhi syarat memakai token dan waktu server serta diperiksa ulang aksesnya. Tamu tidak memperoleh XP dan view tamu dideduplikasi per IP, episode, dan hari WIB. |
| RD-08 | Uji musik pada Classic unggah, Classic Studio, Modern Studio dan Modern eksternal. Coba putar, jeda sukarela, kembali dari background, pindah episode, dan keluar reader. | Kontrol musik memakai file BGM episode yang benar. Sumber eksternal menunggu tindakan Putar. Jeda sukarela bertahan setelah resume. Saat pindah episode atau keluar, trek lama berhenti. |

### Titik periksa API dan migrasi

Rute di bawah relatif terhadap `/api/v1`. Jalankan alur biasa agar role, serial, dan episode yang dikirim sama dengan UI.

| Alur | Endpoint yang merekam perilaku |
| --- | --- |
| Studio Classic | `GET /author/classic/schema`, `GET /author/episodes/:id/classic-studio`, `GET/PUT /author/series/:id/classic-templates`, keluarga `/author/series/:id/classic-characters` dan `/author/series/:id/classic-assets`. |
| Panel Classic | `POST /author/episodes/:id/panels`, `PATCH /author/episodes/:id/panels/reorder`, `POST /author/panels/:panelId/render-upload`, `GET /author/episodes/:id/export-zip`. |
| Studio Modern dan media | `GET /author/au/schema`, `GET/PUT /author/episodes/:id/modern-studio`, `POST /author/episodes/:id/modern-studio/duplicate`, `POST /author/uploads/media`, `POST /author/episodes/:id/publish`. |
| Sumber eksternal | `POST /author/episodes/check-external-url`, `PUT/PATCH /author/episodes/:id`, `GET /admin/episodes/external-links`, `POST /admin/episodes/:id/external-link/review`. |
| Baca dan progres | `GET /episodes/:id/read`, `GET /reader/series/:id/episodes/:episodeId`, `POST /reader/series/:id/verify-passcode`, `GET/PUT /reader/series/:id/episodes/:episodeId/au-progress`, `POST /reader/series/:id/episodes/:episodeId/external-read`. |
| Penemuan dan panel sosial | `GET /reader/fyp`, `GET /reader/search`, `GET /reader/series/:id/episodes`, `GET /reader/series/:id/masterlist`, `GET/POST /reader/panels/:panelUid/comments`, `POST/DELETE /reader/panels/:panelUid/bookmark`. |

Perubahan data terkait berada pada migrasi additive `000026` untuk snapshot Modern, `000027` untuk `client_uid` panel Classic, `000028` untuk template seri Classic, dan `000029` untuk sumber eksternal. Perbaikan UI `716e363` tidak membutuhkan migrasi baru. [Rute Go](../backend_golang/routes/api.go), [rute Admin](../backend_golang/routes/admin_routes.go), [migrasi](../backend_golang/migrations/).

### Bukti dan cakupan yang masih terbuka

| Tanggal dan lingkungan | Bukti yang tercatat | Cakupan |
| --- | --- | --- |
| 19 Nov, integrasi lokal | Go 986 tes, Web 277 tes, Flutter 306 tes, dan real E2E Go/PostgreSQL/Redis/DevStorage. | Snapshot dan PIN, review/paywall sumber eksternal, BGM, serta satu roundtrip Classic. Browser HTTPS lokal pada 390 dan 1440 px memuat PNG 1080×1350 beserta reader/masterlist. [Handoff 19 November](AU_STUDIO_HANDOFF_2026-11-19.md). |
| 20 Nov, API live | Lulus save/reload dan batas Free Modern, Cast dan panel Classic, larangan skin, unggah render, Reader Classic, dan ZIP. | Transport dan alur episode uji. [Audit live](LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md). |
| 21 Nov, regresi Studio | 567 tes Flutter dan analyzer bersih, 322 tes Web, build produksi, 14 kombinasi Chromium dengan 35 state. Overflow dan kontrol terukur di bawah kontras 4,5:1 turun menjadi nol. | Perbaikan UI pada state yang dicatat. Chromium memakai fixture API. [Audit UI dan rilis](STUDIO_UI_AUDIT_2026-11-21.md), [skrip Chromium](../web_app/tests/studio_ui_browser.py). |
| 21 Nov, Web publik | Login, Playground, kedua shell Studio, dan sampel aset memberi HTTP 200. Kedua API author Studio memberi 401 tanpa sesi. | Rilis Web `2026.11.21.1`. Pemeriksaan publik memakai GET tanpa sesi. [Bukti rilis](STUDIO_UI_AUDIT_2026-11-21.md). |

Kasus manual di atas masih perlu dicatat per build dan perangkat. Cakupan yang masih perlu diperdalam meliputi HP fisik, Safari, codec video/audio, dan kombinasi skin, modal serta scene.

- Paritas visual serta kelengkapan fitur iPhone virtual terhadap Jeanverseis belum terverifikasi. Beberapa aplikasi memakai tampilan generik di Flutter, misalnya Wallet, Maps, Clock dan FaceTime. Voice memos membaca audio authored. UI kamera, navigasi peta, alarm, pembayaran, dan panggilan adalah bagian dari pengalaman cerita yang disimulasikan. [Matriks kemampuan](research/2026-11-19-modern-capability-matrix.md).
- PIN canonical menyembunyikan payload cerita sampai validasi. Setelah PIN benar, graph lengkap tersedia pada klien. Graph per cabang belum memiliki otorisasi server terpisah. Jalur GET legacy tetap memakai payload kompatibilitas. Progres pada dua perangkat di revisi sama mengikuti penulisan terakhir. [Matriks PIN dan progres](research/2026-11-19-modern-capability-matrix.md#batas-akses-pin-dan-progres).
- Tautan eksternal mengikuti kebijakan situs asal. Paywall mengatur kapan Altverse mengirim URL. URL publik yang sudah diketahui tetap bisa dibuka di luar Altverse. Saat QC, gunakan sumber terkontrol untuk membedakan perubahan isi situs dan kegagalan integrasi. [Handoff sumber eksternal](AU_STUDIO_HANDOFF_2026-11-19.md#pekerjaan-yang-tetap-terbuka).

## QRIS manual, pengelolaan seri, dan Author Pro

Snapshot 21 November 2026 WIB. Perubahan utama ada di `77ca294`, perbaikan state layar Flutter di `ae688cb`, dan pemeriksaan rilis Web di `716e363`. Gunakan matriks di bawah untuk mencatat hasil per platform dan build. Hasil uji sebelumnya dicatat di bagian bukti pengujian. [Handoff pembaruan 19 November](AU_STUDIO_HANDOFF_2026-11-19.md), [audit mobile 20 November](LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md), [audit rilis Web dan APK](STUDIO_UI_AUDIT_2026-11-21.md).

### Yang berubah dan dampaknya bagi pengguna

| Area | Perilaku yang dapat diperiksa |
| --- | --- |
| Top-up koin | Wallet menampilkan paket dan nominal. Pilih paket, periksa ringkasannya, lalu tekan tombol lanjut bayar. Setelah server memberi nomor pesanan dan nominal, modal QRIS menampilkan kode, nominal, salin nomor pesanan, simpan QR, dan aksi bukti. Order baru memakai QRIS manual. Jalur rekonsiliasi lama tetap tersedia untuk transaksi historis. |
| Pembelian Author Pro | Halaman Pro menampilkan paket, status aktif, dan sisa waktu dari API. Pengajuan setelah konfirmasi membuat order `pending`. Status menyediakan order Pro pending terbaru agar bisa dilanjutkan setelah halaman ditutup. Paket, harga, dan durasi berasal dari server. |
| Bukti dan WhatsApp | Pilih screenshot, lihat pratinjau pilihan, lalu tekan tombol kirim. Setelah bukti tersimpan, status menampilkan “Bukti terkirim. Menunggu verifikasi.” dan **Chat WhatsApp Admin** dapat digunakan. Tautan membuka draf chat dengan identitas pesanan dan nominal. Pengguna melampirkan sendiri screenshot yang sama di chat. |
| Kirim ulang | UI menjelaskan bahwa bukti baru mengganti bukti sebelumnya untuk order itu. Selama upload, aksi ganda dan perpindahan modal dibatasi. Jika upload gagal, pilihan dapat dicoba lagi dan bukti tersimpan tetap berlaku. Wallet/Pro dapat memulihkan status bukti order pending dari server. |
| Verifikasi | Admin membuka **Keuangan**, menemukan order, lalu memuat bukti dari endpoint Admin. Persetujuan mengubah status sekali saja. Top-up koin memberi saldo sesuai order. Pembelian Pro mengaktifkan atau memperpanjang Pro dan mencatat transaksi bernilai nol koin. Pesanan yang ditolak menjadi `failed` dengan saldo dan masa Pro tetap. |
| Pengelolaan seri | Author bisa membuka kembali seri dari Kelola Seri/Karya Saya untuk mengubah judul, sinopsis, cover, dan beberapa genre. Form Web juga mengirim rating usia, tautan referensi, dan data karakter sesuai isian editor. Format AU Classic/Modern dikunci setelah seri dibuat. Perubahan judul dapat menghasilkan slug baru. |
| Katalog gagal di Flutter | Paket buatan klien sebagai fallback telah dilepas. Jika katalog gagal, checkout baru menunggu paket valid. Riwayat Wallet yang berhasil dimuat tetap tampil, termasuk akses lanjut bayar dan kirim bukti pada order pending. |

### Kontrak yang diperiksa di kode

Rute di bawah relatif terhadap `/api/v1`. Web User mengakses API melalui proxy aplikasi. Untuk QA integrasi siapkan dua akun Author dengan kepemilikan berbeda, satu akun Reader, dan satu akun Admin. Gunakan database dan storage sandbox dengan screenshot sintetis A dan B yang mudah dibedakan. Catat saldo awal, status Pro awal, ID order, jenis paket serta nominal. Nilai harga dan durasi QC mengikuti katalog sandbox.

| Operasi | Rute dan hasil |
| --- | --- |
| Paket dan order koin | `GET /reader/topup/packages` mengambil katalog. `POST /reader/topup/create` atau alias `POST /topup` menerima `package_id` dan `payment_method: manual_qris`. `GET /topup/:order_id` menampilkan status dan `GET /reader/topup/history` mengambil riwayat. Create lulus dengan 201, metode atau paket yang ditolak memberi 422. Katalog order menentukan nominal dan koin yang dikreditkan. |
| Paket dan order Pro | `GET /author/pro/status` mengembalikan status, masa berlaku, hari tersisa, katalog, dan order pending terbaru. `POST /author/pro/subscribe` dengan `package_id` membuat order 201. ID paket tidak valid memberi 400, dan `proof_url` yang diisi pada create memberi 422. |
| Bukti | `POST /topup/:order_id/proof` dengan multipart `file`. Jalur kompatibilitas `POST /reader/topup/proof` menerima `order_id` di form. API memverifikasi kepemilikan, status pending, dan format/ukuran berdasarkan pipeline media. Order hilang atau berbeda pemilik memberi 404, order selesai 409, dan tenggat ganti bukti 429 dengan `Retry-After`. |
| Keuangan Admin | `GET /admin/topups`, `GET /admin/topups/:id`, `GET /admin/topups/:id/proof` dan `POST /admin/topups/:id/process` dengan `approved` bernilai `true` atau `false`. `:id` adalah ID internal baris order. Daftar mendukung filter `pending/success/failed` dan pencarian. Preview resmi meminta sesi Admin dan mengirim `Cache-Control: private, no-store`. Approve memerlukan objek gambar yang ada di storage. |
| Edit seri | `GET /public/genres`, `GET /author/series/:id`, `PUT /author/series/:id`, dan upload cover melalui `POST /author/uploads/media` dengan jenis `cover`. `synopsis` adalah field utama, `description` diterima sebagai alias. `genre_ids` mengganti himpunan kategori jika dikirim. Pada repository Go, metadata dan asosiasi genre diperbarui dalam satu transaksi. |

Bukti aktif terikat order dan pemilik. Server memakai hasil pengolahan gambar untuk deduplikasi dalam order. Jika file aktif yang sama masih tersedia, pengiriman ulang mengembalikan bukti yang sama. Bukti berbeda menunggu jeda 10 detik sejak pembaruan bukti sebelumnya. Validasi ulang di bawah kunci baris mencegah upload ganda dan persaingan dengan keputusan Admin. Setelah objek baru berhasil disimpan, transaksi mengubah pointer aktif. Objek lama yang sudah lepas referensi dijadwalkan untuk dibersihkan. Kegagalan hapus tetap tercatat bagi worker GC, yang memeriksa ulang referensi setiap order termasuk order selesai. [Penggantian bukti Go](../backend_golang/controllers/reader/wallet_proof_replace.go), [GC storage](../backend_golang/pkg/r2gc/gc.go), [validasi referensi bukti](../backend_golang/pkg/r2/proof.go).

### Aturan Free dan Pro yang diverifikasi dari kode

| Fitur | Aturan Go | Hasil yang dicari di UI |
| --- | --- | --- |
| Episode Modern per seri | Free maksimal tiga episode. Create dan clone memeriksa batas di server. Pro aktif melewati kuota Free. | Saat episode keempat ditolak, author mengetahui batas tiga episode Modern dan langkah membuka paket Pro. |
| Isi episode Modern | Free maksimal tiga checkpoint dan 15 adegan. Audio panggilan kustom pada `call`, `incoming_call`, dan `facetime` serta aplikasi chat kedua mengikuti aturan Pro. Jalur simpan/publish canonical memeriksa batas. Publish legacy ikut memeriksa konfigurasi ponsel dan script tersimpan. | Pesan menyebut aturan spesifik. Author bisa mengurangi jumlah item, menghapus opsi Pro, atau melihat paket. |
| Penjadwalan episode | Perubahan ke status `scheduled` mensyaratkan Pro aktif dan waktu tayang yang valid. | Jika Free, pesan menyebut bahwa penjadwalan otomatis khusus Pro dan publish manual tetap bisa digunakan sesuai syarat episode. |
| Analitik | Rentang 30 dan 90 hari serta ekspor CSV memerlukan Pro aktif. Free memakai rentang 7 hari. | Author Free mendapat penjelasan ringkas saat membuka rentang atau ekspor Pro. Uji lagi setelah upgrade dan saat masa berlaku lewat. |
| Penarikan | Fee ditentukan backend berdasarkan pengaturan platform dan status Pro. Standar kode 20% Free, 0% Pro. | Informasi potongan, rupiah bersih, dan hasil backend memakai konfigurasi lingkungan yang sama. |
| Status langganan | `author_pro_until` harus berada di masa depan. Order pending mempertahankan status sebelumnya. Approve Pro menambah durasi ke tanggal aktif yang masih berlaku atau menghitung dari waktu verifikasi jika sudah kedaluwarsa. | Muat ulang status setelah verifikasi. Uji upgrade baru, perpanjangan, penolakan, dan akun yang masa aktifnya habis. |

Skenario 19 November membuat tiga **episode di satu seri Modern**, kemudian memastikan episode keempat ditolak sampai Pro disetujui. Handoff awal sudah dikoreksi sesuai fixture. Tabel paket Web masih menampilkan “Maks. 1 Karya”. Alur pembuatan seri yang diperiksa belum menerapkan batas tersebut. Gunakan aturan episode di atas sebagai ekspektasi uji. Klaim harga episode, banner, dan prioritas FYP pada tabel paket memerlukan pencocokan dengan aturan produk. [Pembatasan episode](../backend_golang/services/episode_service.go), [pembatasan draft dan clone](../backend_golang/services/modern_studio_service.go), [pembatasan seri](../backend_golang/services/series_service.go), [tabel paket Web](../web_app/app/author/pro/page.tsx).

### Matriks penerimaan

`P0` melindungi saldo, status Pro, kepemilikan, atau bukti. `P1` menilai alur dan kemudahan penggunaan. Rekam per kasus dengan ID, platform, role, versi, input sintetis, hasil aktual, serta status lulus/gagal/terblokir. Gunakan order terpisah untuk skenario approve, reject, dan bentrok.

| ID | Prioritas | Langkah QC | Hasil yang diharapkan |
| --- | --- | --- | --- |
| QR-01 | P1 | Buka Wallet dan Pro pada Web dan Flutter. Pilih varian. Batalkan konfirmasi, lalu pilih ulang dan tekan lanjut bayar sekali. Ulangi dengan ketukan cepat pada tombol bayar. | Setelah konfirmasi, satu alur submit membuat satu order dan modal memakai ID serta nominal dari respons 201. Pembatalan menutup konfirmasi tanpa membuat order. |
| QR-02 | P1 | Buka modal pada layar sempit di tema terang dan gelap. Gulir panel, salin nomor order, dan simpan QR sesuai kemampuan perangkat. | Nominal terbaca, tombol bukti/WhatsApp tetap terlihat dan dapat dijangkau. Gambar QR cocok dengan nominal order. Flutter dapat melanjutkan saat pembuka WhatsApp menyediakan fallback salin tautan. |
| QR-03 | P0 | Buka order tanpa bukti. Pilih screenshot A lalu gagal upload dengan fixture koneksi putus. Pulihkan koneksi, kirim A, dan klik WhatsApp tanpa mengirim pesan sungguhan. | Chat tetap nonaktif sampai API berhasil menyimpan bukti. Pesan gagal menyarankan coba lagi. Setelah sukses, status menunggu verifikasi dan draf chat menyebut order/nominal. Saldo serta Pro belum berubah. |
| QR-04 | P0 | Kirim A pada order pending lalu kirim lagi A. Kirim B dalam 10 detik, tunggu sesuai `Retry-After`, lalu coba B lagi. | Kirim ulang A memakai pointer yang sama dan `reused=true`. Ganti B terlalu cepat memberi 429 dan A tetap aktif. Setelah berhasil, `replaced=true`, B tampil sebagai bukti aktif, dan UI menjelaskan penggantian. |
| QR-05 | P0 | Simulasikan kegagalan PUT/DB/hapus dengan fixture storage. Ulangi penggantian sambil membuka order berbeda atau melakukan verifikasi dari Admin. | Pointer order tidak berpindah sampai commit sukses. A tetap bisa dibaca jika upload/ganti gagal. Preview tidak memunculkan foto dari order lain. Objek gagal atau lama dibersihkan otomatis ketika tidak direferensikan. |
| QR-06 | P0 | Gunakan pesanan uji milik akun A. Coba unggah dari akun B dan buka pratinjau Admin dengan akun tanpa peran Admin. Sesudah keputusan final, coba lagi dari akun A. | Upload lintas akun memperoleh 404. Endpoint pratinjau menegakkan peran Admin. Upload pada order yang telah diproses memperoleh 409. |
| QR-07 | P0 | Dari Admin, coba setujui order tanpa screenshot valid. Unggah gambar, buka preview, setujui sekali, lalu ulangi tindakan. Pada order lain lakukan penolakan. | Approve pertama tanpa bukti ditolak 422. Preview memuat gambar terbaru. Approve valid menambah saldo satu kali serta satu mutasi ledger, dan pengulangan mendapat 409. Reject membuat status `failed` tanpa menambah saldo. |
| QR-08 | P1 | Tutup modal order yang memiliki bukti lalu buka dari riwayat Wallet atau kartu pembayaran Pro. Gagalkan hanya katalog paket pada Flutter. | Bukti yang tersimpan memulihkan status dan tombol chat untuk order yang tepat. Saat katalog gagal dimuat, layar menyediakan pemulihan dan order lama tetap dapat dibuka. |
| QR-09 | P1 | Di Admin buka preview A, ganti bukti jadi B dari owner, lalu segarkan detail/daftar. Periksa juga respons gagal saat memuat B. | State gambar mengikuti ID dan pointer terbaru. A disembunyikan ketika B dimuat, dan kegagalan B menampilkan pesan yang relevan. |
| SR-01 | P1 | Buat seri Classic dan Modern di fixture. Buka lagi dari Web dan Flutter, ubah judul, sinopsis, cover, dan pilih dua kategori. Reload UI serta buka dari klien lain. | Metadata dan dua genre tersimpan serta tampil kembali. Cover baru termuat. ID seri, episode, dan jenis Studio tetap sesuai. Periksa halaman reader untuk seri yang sudah dipublikasikan. |
| SR-02 | P0 | Dalam fixture, ubah salah satu kategori dari dua pilihan, lalu uji simpan ketika asosiasi genre gagal. Uji validasi judul kosong/lebih dari 512 karakter dan kegagalan upload cover. | Himpunan baru mengganti pilihan sebelumnya. Kegagalan transaksi menyajikan pesan coba lagi tanpa hasil edit parsial. Judul atau upload yang gagal bisa dikoreksi tanpa merusak data seri lama. |
| SR-03 | P0 | Dalam fixture, cek form edit menahan perubahan format Classic/Modern. Periksa request format berbeda dan edit dari Author lain lewat jalur uji API. | Perpindahan format ditolak dengan pesan agar membuat seri baru. Kepemilikan ditegakkan server. Seri serta episodenya tetap aktif pada format awal. |
| SR-04 | P1 | Pada Flutter, buka sheet edit dengan katalog genre gagal, lalu pilih **Coba muat ulang kategori**. Setelah pulih, coba simpan tanpa genre. Bandingkan hasil dengan Web jika semua genre sengaja dihapus. | Flutter menyediakan retry dan meminta minimal satu kategori. Web mengirim himpunan pilihan, termasuk array kosong bila semua dilepas. Catat jika produk menghendaki aturan identik lintas platform. |
| PRO-01 | P0 | Siapkan Free dengan tiga episode di satu seri Modern. Uji create dan clone episode keempat, buat order Pro, ulangi sebelum approve, lalu setujui order dengan bukti dan uji create lagi. | Saat Free/pending, create dan clone ditolak 403 dengan pesan batas Modern. Setelah approve, episode keempat bisa dibuat, Pro tampil aktif, dan saldo author tidak bertambah. |
| PRO-02 | P0 | Uji batas 3/4 checkpoint, 15/16 adegan, chat kedua, serta panggilan dengan audio kustom pada masing-masing fitur secara terpisah. Bandingkan akun Free, Pro aktif dan Pro kedaluwarsa. | Batas angka Free berlaku inklusif. Pelanggaran ditolak dengan alasan spesifik. Pro aktif dapat menyimpan opsi yang diizinkan dan tetap tunduk pada validasi format. Masa Pro lewat mempertahankan data lama dan penegakan aturan kembali berlaku pada perubahan yang diperiksa. |
| PRO-03 | P1 | Bandingkan publish biasa/scheduled, analitik 7/30/90 hari, dan ekspor CSV pada akun Free dan Pro. Periksa perhitungan fee penarikan dengan konfigurasi QC. | Hasil backend cocok dengan halaman. Jalur 403 Pro menyebut fitur dan tindakan selanjutnya. Pengguna tetap bisa memilih jalur Free yang tersedia. |
| PRO-04 | P0 | Siapkan dua order Pro berbeda untuk akun dengan Pro aktif dan satu dengan Pro kedaluwarsa. Setujui satu per skenario. Lakukan reject dan ulangi approval pada order yang sudah final. | Perpanjangan menambah durasi ke tanggal akhir yang masih aktif. Jika sudah habis, durasi dihitung dari waktu approve. Reject dan pengulangan tidak memberi perpanjangan atau saldo ekstra. |

### Bukti uji dan batas cakupan

- E2E HTTP lokal dengan Go, PostgreSQL, Redis, dan DevStorage pada 19 November mencatat kelulusan edit multi-genre, QRIS dengan retry identik/cooldown/penggantian dan approval, serta upgrade yang membuka episode Modern keempat. JSON hasil ada di `scratch/real-runtime-qc-20261119/api-report.json`. Pada 20 November, smoke live yang tercatat juga meluluskan buat/edit seri, upload cover R2, dua kategori dan baca ulang dengan data seri tetap draft. [Handoff 19 November](AU_STUDIO_HANDOFF_2026-11-19.md), [audit live](LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md).
- Suite Go memuat pengujian duplikasi/cooldown, persaingan permintaan, kegagalan PUT/commit/delete, retensi bukti yang masih direferensikan, approval/reject, rollback, format AU terkunci, dan kegagalan ganti genre. [Tes bukti](../backend_golang/controllers/reader/wallet_proof_replace_test.go), [tes Finance](../backend_golang/controllers/admin/finance_controller_test.go), [tes genre](../backend_golang/services/series_genre_update_test.go), [tes GC bukti](../backend_golang/pkg/r2gc/proof_gc_test.go).
- Suite Web/Flutter menguji konfirmasi checkout, klik ganda, kegagalan upload dan retry, aktivasi WhatsApp setelah bukti, serta pemulihan order. Widget Flutter mencakup footer pada viewport kecil. Admin memiliki regresi gambar ketika pointer order berubah. [Tes Web QRIS](../web_app/lib/payment-flow.test.ts), [tes Flutter QRIS](../frontend/test/author_pro_qris_test.dart), [tes gambar Admin](../web_admin/lib/proof-image.test.mjs), [tes pilihan genre Flutter](../frontend/test/series_genre_selector_test.dart).
- Pemeriksaan UI Studio 21 November mencatat 567 tes Flutter dan 322 tes Web lulus secara keseluruhan. Uji Chromium pada rilis ini fokus pada Studio. Status rilis tersebut tidak mencatat transaksi uang produksi, pengiriman pesan WhatsApp, atau pemasangan APK dan pemindaian QRIS pada HP fisik. Ketiganya membutuhkan hasil QC tersendiri. [Bukti rilis](STUDIO_UI_AUDIT_2026-11-21.md).
- Privasi endpoint Admin, kepemilikan upload, dan namespace storage terlihat di kode. Akses langsung ke objek screenshot mengikuti konfigurasi bucket/domain. Konfirmasi kebijakan akses terhadap bukti sintetis di lingkungan QC diperlukan sebelum memberi status lulus privasi storage. [Pembentukan URL objek](../backend_golang/pkg/r2/r2.go), [stream Admin](../backend_golang/controllers/admin/coin_controller.go).

### Peta berkas

| Stack | Sumber utama |
| --- | --- |
| Web User | [Wallet](../web_app/app/wallet/page.tsx), [Author Pro](../web_app/app/author/pro/page.tsx), [modal pembayaran](../web_app/components/shared/qris-payment-modal.tsx), [Kelola Seri](../web_app/app/author/series/page.tsx), [pesan Modern](../web_app/lib/modern-feedback.ts). |
| Flutter | [Wallet](../frontend/lib/features/reader/screens/wallet_screen.dart), [Author Pro](../frontend/lib/features/author/screens/author_pro_screen.dart), [modal pembayaran](../frontend/lib/core/utils/qris_helper.dart), [Kelola Seri](../frontend/lib/features/author/screens/series_management_screen.dart), [sheet edit seri](../frontend/lib/features/author/widgets/edit_series_sheet.dart), [pilihan genre](../frontend/lib/features/author/widgets/series_genre_selector.dart), [pesan Modern](../frontend/lib/features/author/modern/modern_errors.dart). |
| Go | [Rute API](../backend_golang/routes/api.go), [Wallet](../backend_golang/controllers/reader/wallet_controller.go), [Author Pro dan analitik](../backend_golang/controllers/author/dashboard_controller.go), [controller seri](../backend_golang/controllers/author/series_controller.go), [repository seri](../backend_golang/repositories/series_repository.go), [pengaturan produk](../backend_golang/pkg/platformsettings/platformsettings.go). |
| Web Admin | [Keuangan](../web_admin/app/dashboard/finance/page.tsx), [pengaturan paket](../web_admin/app/dashboard/settings/page.tsx), [rute Admin](../backend_golang/routes/admin_routes.go), [verifikasi order/bukti](../backend_golang/controllers/admin/coin_controller.go). |

## AI Author Studio dan Router

**Snapshot 21 November 2026 WIB.** Panduan ini mencakup fitur AI penulis
di Web dan Flutter, otorisasi serta pekerja Go, dan kontrol provider di Web
Admin. Hasil pengujian terdahulu ada di bagian bukti. Kasus AI dan RT di bawah
merupakan instruksi penerimaan yang dapat diulang QA.

### Perubahan yang masuk

| Commit | Perubahan | Dampak bagi produk |
| --- | --- | --- |
| `e09f25b` | Bible seri, job persisten, snapshot privat, konteks native/eksternal, kuota, compiler, Apply/Undo dan kontrak bersama | Author mempunyai ingatan yang terpisah per seri dan dapat meninjau usulan sebelum draf ditulis. |
| `6f3c99a` | UI AI lintas Web/Flutter, dependensi host Classic/Modern, pengaturan dan penggunaan di Admin | Author bekerja dari Studio yang sudah dipakai dan admin dapat mengatur batas fitur. |
| `127471e`, `b0a19cb` | Recap episode aktif yang terkonfirmasi masuk paket model, recovery request, DTO placement datar, penanda inline tersimpan, penjagaan revisi, adopsi Classic legacy dan layout AI layar kecil | Reload tetap mengenali panel/adegan target, respons lama tidak menimpa form baru, dan kanvas lama tetap bisa dirender dalam urutan yang benar. |
| `3000307`, `2f37fea` | Pool provider/key tersimpan, round robin, failover, lease antar instance, dan CRUD di Admin | Operator menambah, menjeda atau mengganti key melalui Admin. Seleksi berikutnya membaca konfigurasi yang sudah disimpan tanpa restart. |
| `6b1af0d` | Adapter Responses dan Chat dengan role system, delapan status pool, preservasi health saat dijeda, klasifikasi limit harian | Admin dapat membedakan pool sibuk, cooldown, kuota habis, key invalid, dan konfigurasi yang dijeda. Chat mengabaikan blueprint tambahan yang tidak diminta. |
| `5809042` | Contoh prompt inline dibentuk dari satu panel atau adegan yang dipilih | Compiler dapat menerima polesan satu unit dengan struktur, ID dan media tetap terjaga. |
| `cd19014` | Header privat Web BFF untuk hasil dan error | Respons proxy API termasuk data author tetap memiliki kebijakan cache privat. |
| `716e363` | Perbaikan tema dan layout host Classic/Modern | Aksi dan isi editor lebih terbaca pada layar kecil di Web dan Flutter. |

### Cara kerja untuk penulis

Alur berikut mengikuti source lokal terbaru yang sudah diuji, belum rilis 5.
UI AI mendukung English default dan pilihan Bahasa Indonesia. Istilah API
`blueprint` tetap dipakai pada kontrak, sedangkan UI memakai **Episode plan /
Rencana episode** agar lebih mudah dipahami author.

1. Buka episode Classic native atau Modern native, lalu buka bantuan AI dari
   toolbar atau menu Studio. Host menyimpan dokumen native terbaru sebelum
   mengambil konteks AI. Classic tidak merender dan mengunggah ulang gambar hanya
   karena membuka AI; draf yang bersih melewati penulisan ulang. Save yang gagal
   menampilkan informasi pemulihan dan menghentikan pengambilan state yang usang.
   Buka **Series memory / Ingatan seri** untuk memeriksa Bible.
2. Periksa konteks. Bible menyimpan premis, tone, aturan dunia, catatan paten,
   karakter dan konflik terbuka per pasangan author dan seri. Timeline membaca
   episode sebelumnya secara numerik termasuk nomor pecahan. Sumber episode
   aktif ditampilkan terpisah. Perubahan data asli membatalkan konteks usang.
3. Pilih tujuan: mencari ide, melanjutkan cerita, merencanakan episode, atau
   memoles slide/adegan terpilih. Tulis arahan, lalu kirim saat siap. Berganti
   tujuan mempertahankan arahan yang belum dikirim. Contoh arahan dan pertanyaan
   AI hanya membantu mengisi editor; keduanya tidak menjalankan job sendiri.
   Kelanjutan dan rencana episode memakai brief author untuk menyusun maksimal
   12 bagian, mengikuti kapasitas episode yang masih tersedia. Ubah judul,
   urutkan dan lengkapi bagian, lalu setujui. Perubahan rencana membatalkan
   persetujuan sebelumnya.
4. Buat draf untuk ditinjau setelah menyetujui rencana. Classic menambahkan
   panel ke akhir atau mengisi kanvas kosong. Modern menyambungkan rangkaian
   adegan ke titik/cabang yang dipilih secara eksplisit. Polesan satu target
   mencakup seluruh slide atau adegan terpilih beserta dialognya, sambil
   mempertahankan identitas unit, karakter, media, dan relasi yang sudah ada.
   Kapasitas nol dapat berasal dari jumlah adegan atau batas fitur akun. Periksa
   jumlah adegan serta fitur Author Free/Pro sebelum menambah bagian. Ide atau
   polesan tetap mengikuti guard tier, konteks, kuota dan compiler masing-masing.
   Kuota yang ditampilkan mengikuti aksi yang dipilih.
5. Periksa seluruh teks, pembicara, media dan sambungan pada proposal; buka
   ekspansi lokal untuk transkrip panjang. Bagian yang tidak dapat dipratinjau
   lengkap tidak dapat dikonfirmasi atau diterapkan. Centang pemeriksaan, lalu
   pilih aksi menerapkan usulan ke draf. Go memeriksa pemilik,
   kecocokan revisi sesi, Bible dan kanvas, fingerprint sumber, struktur
   hasil, serta tier. Web/Flutter memuat ulang draf tersimpan dari server.
6. Periksa di preview sebelum terbit. Modern memakai snapshot reader terpisah,
   sehingga Apply dan Undo mengubah draf. Di Classic, Apply dan Undo mengubah
   panel dan render eksplisit memperbarui gambar. Pada episode Classic yang
   sudah terbit, Simpan & Render, reorder, dan hapus halaman langsung
   memengaruhi reader. Undo tersedia selama draf hasil Apply masih cocok.

Untuk episode Classic yang berasal dari foto, digest memberi ringkasan,
akhir, kandidat nama tokoh, dan informasi gambar yang diperiksa. Cakupan
visual berstatus `partial`. Untuk Modern eksternal yang hanya menyediakan
metadata atau halaman kosong, UI meminta **recap** manual, tiga pemandu isi,
atau screenshot privat. Author harus mengoreksi dan mengonfirmasi ringkasan
sebelum menjadi sumber konteks. Bridge foto/link mengarahkan author ke Studio
native bila ingin membuat kanvas. Pembelajaran dari link memakai halaman publik
tanpa masuk akun atau menjalankan JavaScript. Jika isi remote berubah tanpa
perubahan URL atau revisi lokal, periksa ulang recap secara manual.

Screenshot dibatasi 5 MB per berkas, 5 aktif per episode, dan 20 per akun
dalam 24 jam. Server mengembalikan ID opaque. Payload besar dan screenshot
disimpan privat terenkripsi. Digest dengan input identik dapat memakai hasil
cache, dan screenshot yang kedaluwarsa diproses oleh cleanup. Paket model
maksimal 24.000 karakter dengan peringatan cakupan bila riwayat diringkas.
Catatan paten dan Blueprint ditangani sebagai isi yang harus dipertahankan.
Saran perubahan ingatan dan nama tokoh perlu ditinjau author sebelum dimasukkan
ke Bible atau Cast.

Job melewati `queued`, `running`, dan status akhir `succeeded`, `failed` atau
`cancelled`. UI memulihkan job dari request ID setelah reload atau respons
hilang. Kuota direservasi per job saat dibuat, termasuk generasi dan inline,
serta tidak dikembalikan otomatis saat job dibatalkan. Pengaturan bawaan per
hari WIB adalah chat 25/250, generasi atau inline 3/35, dan digest 5/50
untuk Free/Pro. Admin dapat mengubah nilai ini. Ambil kuota efektif dari state
sebelum menguji batas. Limit output, prompt, dan vision merupakan pengaturan
terpisah. Jika provider belum dikonfigurasi atau AI dinonaktifkan, author masih
dapat mengedit ingatan dan recap manual. [Default dan validasi pengaturan](../backend_golang/pkg/platformsettings/platformsettings.go)

### Matriks QC author

Jalankan skenario UI pada Web dan Flutter, dengan akun A Free, B Pro, dan
C sebagai author dari seri lain. Siapkan seri Classic dengan satu upload lama
dan satu panel native, serta seri Modern dengan dua pilihan cabang dan satu
episode eksternal yang bisa dibuka oleh lingkungan QC. Pakai data fiktif.
Untuk kasus concurrency, limit dan output model yang sengaja ditolak, gunakan
lingkungan tes dengan provider fixture. Tandai kasus fisik sebagai belum
diuji sampai ada bukti dari APK yang dipasang di perangkat.

| ID | Tindakan QA | Hasil yang diharapkan |
| --- | --- | --- |
| AI-01 | Masuk dari Studio Classic dan Modern, edit kanvas lalu buka AI dan mulai chat. Pindah episode atau seri sebelum respons state kembali. | Draf aktif tersimpan sebelum job membaca kanvas. Form lama dan respons terlambat tidak muncul pada episode baru. |
| AI-02 | Atur catatan paten berbeda pada dua seri. Buat episode 1, 1.5, 2, dan 3. Buka AI pada episode 2 dengan akun pemilik, lalu periksa akses dengan akun C. | Timeline berisi 1 dan 1.5 dalam urutan tersebut, sumber aktif terpisah, episode 3 absen. Akun C tidak dapat membaca memori, job, proposal, atau lampiran. |
| AI-03 | Kirim chat yang berpijak pada Bible. Buat Blueprint, edit judul dan urutannya, simpan, setujui, siapkan proposal. Ubah Blueprint lagi, lalu coba terapkan usulan lama. | Tampilan membedakan chat, Blueprint, dan proposal. Chat tidak mengganti Blueprint tanpa permintaan. Usulan generasi lama harus disiapkan ulang. |
| AI-04 | Classic dengan dua panel. Siapkan dan terapkan usulan yang menambah panel. Buka kembali draf dan preview, lalu Undo. Ulangi dan render sebelum Undo. | Panel lama, pemeran dan urutan tetap. Undo sebelum edit/render memulihkan draf. Sesudah render Undo usang ditolak. Reader berubah ketika halaman render tersimpan. |
| AI-05 | Modern terbit. Siapkan dan terapkan usulan pada satu cabang. Periksa preview draf dan reader, lalu Undo. Ulangi, terapkan, dan terbitkan. | Cabang lain, scene ID dan media tetap. Reader lama bertahan selama Apply/Undo. Hasil baru terlihat pada penerbitan berikutnya. |
| AI-06 | Pilih panel/scene berisi pesan dan media, minta polesan singkat, reload saat proposal siap, lalu terapkan. | Target yang dipilih tetap dikenali saat reopen. Hanya tulisan yang dimaksud berubah. Output multiunit atau perubahan relasi ditolak tanpa menulis draf. |
| AI-07 | Mulai job, refresh/putus koneksi sebelum respons awal, lalu pulihkan dari UI. Pada fixture, ulangi request dengan body identik dan dengan body berubah. | Job yang sama dipulihkan dengan satu reservasi kuota. ID yang dipakai untuk payload berbeda menghasilkan konflik 409. |
| AI-08 | Saat proposal menunggu, ubah kanvas atau episode terdahulu. Coba terapkan proposal lama. Buat proposal baru, Apply lalu ubah kanvas sebelum Undo. | Pemeriksaan revisi/konteks mencegah penimpaan. UI meminta muat ulang atau buat ulang proposal. Undo tidak menghapus perubahan baru. |
| AI-09 | Digest foto dengan nama tokoh yang telah ditentukan. Bandingkan ringkasan dan akhir dengan gambar. Koreksi satu nama sebelum konfirmasi. Ulangi digest identik. | Coverage tampil sebagai pembacaan sebagian. Ringkasan belum terkonfirmasi sebelum disetujui author. Nama tidak otomatis menambah Cast. Input identik dapat memakai cache tanpa biaya/kuota tambahan. |
| AI-10 | Pada episode Modern eksternal dengan konten kosong/tidak terbaca, coba belajar dari link lalu isi recap manual. Untuk sengaja menguji batas file, gunakan fixture yang melebihi ukuran, berkas keenam, dan receipt kedaluwarsa. | Link tetap eksternal. UI meminta recap saat konten belum cukup. Berkas berlebih atau usang mendapat pesan yang menjelaskan tindakan berikutnya. Attachment yang sah tetap privat. |
| AI-11 | Dengan Free dan Pro, baca kuota efektif dan capai batas berbeda memakai provider fixture. Uji prompt 500/501 setelah batas staging diatur 500, termasuk karakter Unicode. | Web, Flutter dan Go memakai hitungan yang selaras. Permintaan setelah kuota habis ditolak aman dengan 429. Job, draf, dan kuota akun lain tidak berubah. |
| AI-12 | Matikan fitur atau jalankan fixture yang pool-nya kosong. Buka UI, coba job, simpan recap dan Bible manual. | Pesan menjelaskan AI sementara tidak dapat digunakan. Draf dan ingatan masih dapat dibuka. Server tidak membuat output pengganti fiktif. |
| AI-13 | Jalankan job yang tertunda pada akun A, mulai job untuk akun B, lalu batalkan A. Uji layar 320 px dengan keyboard dan teks besar. | Akun B dapat berproses selama slot tersedia. Status A dapat dilihat dan dibatalkan bila job masih berjalan. Aksi AI dapat dijangkau dan form tidak mengalami overflow. |
| AI-14 | Buka AI pada Web/Flutter, tulis arahan mendekati batas, lalu ganti Cari ide, Lanjutkan cerita, Rencanakan episode dan Poles bagian. Pilih contoh arahan tanpa mengirim. | Pergantian tujuan tidak mengirim job atau menghapus arahan. Contoh hanya mengisi editor dan tidak memotong teks diam-diam. Submit eksplisit memakai arahan author yang sama melalui chat/blueprint atau satu target inline yang benar. |
| AI-15 | Uji pertanyaan klarifikasi kosong dan tiga pertanyaan lama, kuota setiap jenis, job aktif, konteks belum lengkap, target belum dipilih, episode penuh, dan provider tidak tersedia. Gagalkan job setelah diterima. | Tombol dan kuota mengikuti jenis aksi. Pertanyaan hanya membantu mengisi arahan. Kapasitas nol dapat berasal dari jumlah adegan atau batas fitur paket akun. Penambahan dihentikan dengan penjelasan yang tepat; ide dan polesan tetap mengikuti capability, tier, konteks, kuota, dan compiler masing-masing. Error/antrean tampil ramah dalam EN/ID; arahan tetap dapat dipulihkan dan tidak ada retry otomatis yang ambigu. |
| AI-16 | Tinjau panggilan berisi lebih dari 40 baris, semua panel/adegan, speaker, gambar/audio, email, post Classic, narasi dan cabang. Buka seluruh pratinjau dan coba satu bagian yang tidak terbaca. | Tidak ada baris/panel yang dibuang diam-diam. Ekspansi lokal tidak memakai kuota; nama serta judul sambungan terbaca dan fallback tidak memamerkan ID. Bagian yang tidak terbaca menonaktifkan acknowledgement dan Apply. Teks cerita author tidak diterjemahkan otomatis. |
| AI-17 | Lanjutkan kanvas yang sudah berisi cerita; uji Modern Free mendekati batas, kapasitas nol, plan kosong/placeholder, dan request generate yang mencoba menimpa alur. | Backend menghitung kapasitas dari validator yang sudah ada, membatasi penambahan tanpa mengganti isi lama, dan menolak rencana/output yang tidak bermakna. Batas provider tetap terpisah dari kuota author; CAS, persetujuan plan, tinjauan, Apply dan Undo tetap berlaku. Uji konkuren penghapusan akun menolak job atau save terlambat; tidak ada referensi ingatan/sesi yang hidup kembali. |
| AI-18 | Buka/reload AI Classic saat draf bersih dan kotor, termasuk slide baru, gagalkan save, lanjutkan diskusi/polish, lalu uji digest sumber gambar dan publikasi. | Draf native disimpan serta dibaca ulang tanpa render/upload setiap diskusi; UID, urutan, isi dan fingerprint terjaga. Save gagal menghentikan state GET dan job. Single-flight mencegah save ganda. Dirty render flags tetap ada; pembacaan gambar yang memerlukan render dan publikasi tetap memakai Save & Render. |

### Cara kerja untuk Admin

Buka **Settings → Provider & rotasi API key**. Admin mengatur nama provider,
format, endpoint HTTPS, model, dukungan gambar, timeout serta batas output.
Key punya label, status aktif, batas konkurensi, dan `revision` sendiri.
Key yang baru dimasukkan bisa dipilih bila provider dan key aktif. Label
**Belum diuji** berubah ketika hasil provider atau probe selesai. Uji koneksi
memeriksa kontrak respons kecil `{"ok":true}` dan bisa memakai token provider.
Probe memakai jalur operator di luar kuota author. Ukur kualitas cerita lewat
hasil episode uji dan lihat saldo melalui panel provider.

| Format | Penggunaan di backend |
| --- | --- |
| `openai_compatible` | Chat Completions dengan instruksi `developer`, JSON Schema dan `store:false`. |
| `openai_compatible_system` | Chat Completions dengan instruksi `system` eksplisit. |
| `openai_responses` | Responses dengan skema output dan hanya menerima status `completed`. |
| `anthropic` | Messages dengan structured output. |
| `gemini` | `generateContent` dengan schema dan gambar inline sesuai model. |

Router memilih key yang memenuhi syarat menurut terakhir dipakai, melalui
lease PostgreSQL lintas instance yang mematuhi batas konkurensi per key.
Kebutuhan vision menyaring model/provider yang tidak mendukung gambar.
Satu job dapat mencoba maksimal tiga key berbeda. Pembatasan rate/kuota,
izin, autentikasi, atau inkompatibilitas yang dikenal dapat memicu perpindahan.
Setelah penolakan yang jelas, router memprioritaskan provider lain dan dapat
memilih key lain pada provider yang sama bila pilihan lain tidak tersedia.
Timeout setelah pengiriman, 5xx, kegagalan baca ambigu, atau policy refusal
berakhir sesuai klasifikasi tanpa mengulang pemrosesan berbayar otomatis.
Ini mempertahankan satu job dan satu reservasi kuota author saat failover.

Respons terminal yang secara eksplisit terpotong karena batas keluaran juga
dapat berpindah ke provider berbeda dalam batas percobaan dan timeout yang
sama. Key lain dari provider tersebut dilewati untuk job itu. Hasil parsial
tidak diterapkan; budget token dan jumlah percobaan tidak dinaikkan otomatis.
Tambahan percobaan dapat menambah pemakaian token upstream. Semua pemakaian
yang dilaporkan dicatat per key, termasuk ketika permintaannya gagal.

Status key yang masih dapat dipakai dipisahkan dari hasil permintaan terakhir.
`incomplete_output` dan `provider_refused` dicatat sebagai kegagalan permintaan,
sementara key tetap dapat berstatus `ready`. Admin menampilkan hasil terakhir
tersebut; status aktif tidak lagi berarti permintaan terakhir pasti berhasil.
Perbaikan statistik berlaku pada penyelesaian setelah rilis, tanpa menulis
ulang penghitung historis yang tidak memiliki bukti respons lengkap.

| Status pool | Arti yang dapat diperiksa |
| --- | --- |
| `ready` | Ada key yang dapat menerima request. |
| `degraded` | Sebagian kapasitas tersedia dan ada key yang sedang bermasalah atau menunggu. |
| `busy` | Slot konkurensi pada key yang dapat melayani sedang penuh. |
| `limited` | Key yang dapat dipulihkan sedang dibatasi sementara oleh provider. |
| `exhausted` | Seluruh key yang dapat dipulihkan tercatat mengalami kuota atau saldo habis. |
| `unavailable` | Tidak ada rute tersedia akibat kombinasi kendala atau kegagalan key/provider. |
| `paused` | Provider/key dinonaktifkan secara operasional. Health terakhir tetap tersedia. |
| `unconfigured` | Pool belum berisi key atau masih memakai mode legacy. |

Admin melihat mask key, status, cooldown WIB jika diketahui, in-flight,
request sukses/gagal dan penggunaan token. Cooldown yang sudah lewat berarti
key dapat dicoba lagi. Waktu reset harian hanya bisa dinyatakan bila provider
memang melaporkannya. Mode managed aktif setelah pendaftaran key pertama dan
tetap aktif setelah key dijeda atau dihapus. Penghentian pool karenanya tidak
mengalihkan traffic ke konfigurasi legacy secara diam-diam.

Key merupakan input tulis saja dan disimpan sebagai ciphertext AES-GCM.
UI serta API memberikan mask, tanpa nilai lengkap, ciphertext, token lease,
atau pesan mentah provider. Audit mutasi menyimpan aksi dan status tanpa body
route AI. Endpoint dan protokol terkunci selama credential masih terikat.
Untuk pindah endpoint atau protokol, buat provider baru lalu masukkan key
lewat Admin. Perubahan model, budget, status, dan penggantian key menggunakan
cek revisi. Respons request lama tidak menurunkan status key pengganti.
Perubahan berlaku untuk pemilihan berikutnya setelah data tersimpan. Request
yang telah terkirim masih mungkin selesai.

### Matriks QC router dan keamanan

Jalankan test perubahan pool, key, cooldown dan kegagalan melalui staging
terisolasi. Pakai mock yang mendukung skenario terkontrol di bawah.
Untuk pemeriksaan live, baca ringkasan Admin dan jalankan smoke author yang
terbatas pada seri QA. Rekam label key dan mask sesuai kebutuhan.

| ID | Tindakan QA | Hasil yang diharapkan |
| --- | --- | --- |
| RT-01 | Tambah provider dan dua key, ubah model/timeout, jalankan probe. Periksa desktop dan viewport 390 px. | Daftar dan status terpampang tanpa overflow. Probe membedakan HTTP sukses dari `ok:true`. Key dapat dipilih tanpa restart setelah provider dan key aktif. |
| RT-02 | Dengan 2 key yang memenuhi syarat, kirim tiga job berurutan, lalu uji permintaan serentak dari beberapa instance. | Urutan fixture a-b-a. In-flight tidak melewati batas per key. Jika slot penuh, pool menunjukkan sibuk. |
| RT-03 | Set fixture key A mengembalikan 429 dengan `Retry-After`, key B provider lain sukses. | A masuk cooldown dan B melanjutkan job yang sama. Hanya satu job dan reservasi kuota author. Ringkasan mencatat pool masih melayani bila B eligible. |
| RT-04 | Gunakan fixture 4xx `daily_limit_free` untuk semua rute yang dapat dipulihkan, lalu kembalikan satu rute. | Admin membedakan kuota habis dan cooldown biasa, serta selaras saat satu rute kembali eligible. Author mendapat pesan layanan tanpa error mentah vendor. |
| RT-05 | Simulasikan 401/403, konfigurasi model inkompatibel, lalu respons 5xx ambigu atau policy refusal pada skenario terpisah. | Admin dapat membedakan key invalid, akses ditolak, model tidak sesuai dan hasil ambigu. Penolakan yang jelas boleh pindah rute. Kasus ambigu atau refusal tidak direplay secara otomatis. |
| RT-06 | Ganti key ketika respons request lama tertahan. Gunakan dua tab untuk menyimpan rencana edit lama, lalu uji tambah key dengan revisi provider lama dan duplicate key. | Respons lama tidak mengubah health key baru. Konflik revisi/duplikasi tampil 409 dengan pesan aman. Form membimbing pemuatan ulang. |
| RT-07 | Jeda provider/key yang masih sehat, baca statusnya, lalu hapus semua key di pool fixture. | Health terakhir tetap dapat dibaca saat dijeda. Rute baru dilewati. Sesudah penghapusan, mode managed tetap aktif dan environment fallback tidak dinyalakan kembali. |
| RT-08 | Uji lima format dengan fixture valid. Tandai satu provider sebagai vision dan coba digest gambar serta chat teks. | Adapter memakai format yang dipilih. Hanya provider vision yang cocok mendapat digest gambar. Output JSON dan struktur dievaluasi sebelum digunakan. |
| RT-09 | Periksa GET/CRUD response, salinan DOM, storage, cache, dan log audit pada staging dengan credential canary fiktif. Uji hak guest, author dan Admin. | Mask saja dapat dibaca. Tidak ada nilai penuh di hasil submit, log, BFF atau klien author. Hanya Admin yang bisa mengelola key. Respons konfigurasi credential bersifat privat dan no-store. |
| RT-10 | Tahan provider lama di fixture, edit konfigurasi yang diizinkan, dan uji rute baru. Jalankan rangkaian tes transport/repository yang sudah ada. | Revisi lama tidak merusak cooldown baru. Endpoint/protokol tetap terikat selama ada key. TLS, egress publik, penanganan redirect, dan pembatasan role sesuai tes yang ada. |

### Endpoint, skema dan berkas sumber

Semua endpoint berikut memakai prefix `/api/v1`. Gunakan kontrak di repo
untuk nama field, revisi, batas input, dan kode error.

| Area | Endpoint | Sumber |
| --- | --- | --- |
| Studio state dan dialog | `GET /author/episodes/:id/ai/state`, `POST .../chat`, `PUT .../blueprint`. Pembuatan Blueprint dari model dikirim melalui chat dengan intent Blueprint. | [Routes author](../backend_golang/routes/api.go), [kontrak AI Studio](../contracts/ai-studio-contract.json) |
| Proposal dan draf | `POST /author/episodes/:id/ai/{prepare,inline-assist,apply,undo}` | [Apply/Undo](../backend_golang/services/ai_apply_service.go), [compiler](../backend_golang/pkg/aiauthor/compile.go), [inline](../backend_golang/pkg/aiauthor/inline.go) |
| Perolehan sumber dan memori | `POST /author/episodes/:id/ai/{digest,recap,attachments}`, `GET/PATCH /author/series/:id/ai/memory` | [Konteks aktif](../backend_golang/services/ai_current_context.go), [digest](../backend_golang/services/ai_digest_service.go), [cleanup](../backend_golang/services/ai_cleanup_service.go) |
| Job dan recovery | `GET/DELETE /author/episodes/:id/ai/jobs/:jobId`, `GET .../jobs/by-request/:requestId` | [Job](../backend_golang/services/ai_jobs.go), [worker](../backend_golang/services/ai_job_runner.go) |
| UI lintas platform | AI host Classic dan Modern, ingatan seri dan bridge sumber | [Web drawer](../web_app/components/studio/ai/ai-story-partner.tsx), [Web client](../web_app/lib/ai-studio-client.ts), [Flutter sheet](../frontend/lib/features/author/widgets/ai_story_partner_sheet.dart), [Flutter client](../frontend/lib/features/author/ai/ai_studio_client.dart) |
| Admin dan routing | `GET/PUT /admin/settings`, `GET /admin/ai/usage`, `GET/POST /admin/ai/providers`, `PUT/DELETE .../providers/:id`, `POST .../providers/:id/keys`, `PUT/DELETE .../keys/:id`, `POST .../keys/:id/test` | [Admin routes](../backend_golang/routes/admin_routes.go), [panel Admin](../web_admin/components/shared/ai-provider-routing-panel.tsx), [router](../backend_golang/pkg/aiauthor/router.go), [pool view](../backend_golang/services/ai_routing_pool.go), [kontrak router](../contracts/ai-provider-routing-contract.json) |
| PostgreSQL | `000030` menambah memori, sesi, job, kuota, lampiran, objek privat, dan Apply. `000031` menambah konfigurasi routing, provider, credential, dan lease. | [Migrasi 000030](../backend_golang/migrations/000030_create_ai_studio_series_memory.up.sql), [migrasi 000031](../backend_golang/migrations/000031_create_ai_provider_routing.up.sql) |

### Tes kode yang bisa diulang

Jalankan dari direktori yang disebutkan. Contoh memakai dependensi lokal yang
sudah terpasang. Tes PostgreSQL opt-in memakai database khusus QC dan
persiapan yang tercatat dalam handoff router.

| Direktori | Perintah | Fokus |
| --- | --- | --- |
| `backend_golang` | `rtk proxy go test ./pkg/aiauthor ./services ./repositories ./middleware ./controllers/admin` | Compiler, prompt, router, pool, revisi, otorisasi, transport dan repo. |
| `web_app` | `rtk proxy node --experimental-strip-types --test lib/ai-studio-logic.test.ts lib/ai-studio-components.test.cjs` | DTO, recovery, guard, preview dan integrasi host AI. |
| `web_admin` | `rtk proxy node --experimental-strip-types --test lib/ai-provider-routing.test.ts lib/ai-studio-settings.test.ts` | Proyeksi aman, label pool, format provider dan pengaturan kuota. |
| `frontend` | `rtk proxy flutter test --no-pub test/ai_studio_client_test.dart test/ai_studio_logic_test.dart test/ai_studio_host_integration_test.dart test/ai_story_partner_sheet_test.dart` | HTTP client, state, host dan layout sheet AI. |

### Bukti dan pekerjaan verifikasi

| Lingkungan dan waktu | Hasil tercatat | Batas yang perlu dipertahankan |
| --- | --- | --- |
| Local AI Studio sebelum router, 20 November WIB | 20 kasus HTTP (13 baseline dan 7 audit), browser Web ke Go/DB/storage untuk Modern dan Classic sampai reader. Browser recovery membuat satu POST. Classic diuji dengan render browser dan hash aset. | Provider loopback memakai keluaran terkontrol. Flutter memakai analyzer, widget/unit dan build Android. [Handoff dan bukti](AI_AUTHOR_STUDIO_HANDOFF_2026-11-20.md), [audit Studio](AI_AUTHOR_STUDIO_REVIEW_2026-11-20.md) |
| Local router final, 20 November WIB | 1.236 tes Go, 22 Admin, 313 Web, 351 Flutter, dan 12 kasus HTTP router final. Tes lokal mencakup konkurensi PostgreSQL, fallback, guards, keamanan, dan responsive Admin. | Angka ini adalah snapshot untuk batch router. Hasil dari suite berbeda atau rerun tidak dijumlahkan. [Bukti router](AI_PROVIDER_ROUTING_HANDOFF_2026-11-20.md) |
| Import dan E2E live, 20 November WIB | Awalnya 0 provider/0 key dan `provider_unconfigured`. Setelah import oleh owner, 5 provider/16 key. Token Harbor (5) dan AnyModel (4) aktif. XingchiAPI (5) dijeda berdasarkan paket, sedangkan OneAI (1) dan Google Gemini AI Studio (1) gagal probe live dan tetap dijeda. Audit E2E mencatat 57 dari 59 pemeriksaan inti lulus. | Status provider adalah hasil observasi saat import. Periksa panel saat QC terbaru. Akses, biaya, kualitas, dan kuota provider bisa berubah. [Audit live](LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md), [penerimaan lokal](AI_PROVIDER_LOCAL_ACCEPTANCE_2026-11-20.md) |
| Perbaikan setelah live dan rilis Web berikutnya | Inline Modern dilindungi compiler saat gagal di live. Prompt diperbaiki dan satu hasil provider nyata diterima compiler Go lokal. Rilis API yang memuat fix sudah dicatat. Web `2026.11.21.1` lulus pemeriksaan UI browser dan rute publik. | Instruksi uji ulang ini berasal dari snapshot lama; tiga job AI penerimaan rilis 5 berhasil, sebagaimana [bukti QC-10](#rilis-qc-10-terverifikasi-dan-perubahan-lokal-yang-ditahan). AI-09 perlu memeriksa nama aktor dan kebenaran cerita karena satu digest live sebelumnya salah menafsirkan aktor. Uji APK pada perangkat fisik masih terbuka. [Audit live](LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md), [rilis API](DEPLOY_FIREBASE_GOOGLE_2026-11-20.md), [rilis Web](STUDIO_UI_AUDIT_2026-11-21.md) |

Laporkan setiap kasus dengan ID, lingkungan/tag, waktu WIB, peran akun,
seri dan episode fixture, langkah, hasil aktual, serta bukti tersunting.
Untuk bug job, sertakan request ID dan status tanpa prompt privat.
Untuk bug pool, sertakan status, label provider/key, cooldown dan kode error
aman. Prosedur instalasi, backup, master enkripsi dan import berada di runbook
DevOps. Gunakan penyimpanan rahasia yang sudah ditetapkan untuk material key.
[Runbook DevOps](DEVOPS_AI_ROUTER_DEPLOY_2026-11-20.md)

## Akun, notifikasi, dan stabilitas layar

Snapshot 21 November 2026 WIB. Perubahan utama berada di `5809042`, `ae688cb`, dan `cd19014`. Perbaikan editor pada `716e363` punya matriks tersendiri. [QC Author Studio dan Reader](#studio-classic-modern-dan-reader)

### Perubahan yang bisa diperiksa

| Area | Masalah yang ditemukan | Implementasi sekarang |
| --- | --- | --- |
| Google Web | `400 origin_mismatch` dari Google sebelum kredensial mencapai Altverse. | Owner menyimpan origin `https://altverse.web.id` pada OAuth Web client. Google Identity Services memberi ID token ke BFF `/api/auth/login` dengan mode Google. BFF meneruskan ke `POST /api/v1/auth/google` dan menyimpan sesi lewat cookie. |
| Google Android | ID build lama bisa menimpa konfigurasi runtime. Tombol bisa muncul pada platform yang belum siap. | Client ID runtime diprioritaskan. Tombol mengikuti kesiapan platform. Pembatalan picker ditangani sebagai pembatalan pengguna. Kesalahan konfigurasi punya pesan yang bisa dipahami. |
| Notifikasi Android | Plugin dan registrasi background belum terhubung. Produksi sebelumnya fallback ke sender tanpa pengiriman saat file Firebase tidak terbaca. | Firebase terhubung pada lifecycle aplikasi dan sender FCM aktif melalui credential server yang dipasang read-only. Android meminta izin dan membuat channel `altverse_high_importance`. Integrasi menangani foreground, background, cold start, serta tap notifikasi. |
| Target FCM dan sesi | Request registrasi terlambat bisa berjalan melewati logout. Kesalahan payload bisa memicu pembersihan target yang masih valid. | Registrasi yang sudah mulai ditunggu sebelum DELETE dan pergantian bearer. Target FID baru dan token lama didukung. Penghapusan target otomatis mengikuti kode FCM `UNREGISTERED` terstruktur. |
| Navigasi notifikasi | Event realtime dan catch-up bisa menduplikasi hitungan. Metadata tap yang tertinggal perlu diperiksa terhadap akun aktif. | Notifikasi dideduplikasi dengan ID. Sebelum navigasi dari tap yang tersimpan, aplikasi memeriksa notifikasi pada sesi aktif. Kegagalan pemeriksaan atau status sudah dibaca dapat membuka inbox sebagai fallback aman. |
| Profile abu-abu | Widget meng-cast `xp` angka menjadi Map sebelum layar selesai dibangun. Editor profil juga mengasumsikan `social_links` selalu objek. | Profile menangani XP flat Go dan bentuk nested lama. Parser editor menerima objek yang valid dan menangani bentuk lain dengan aman. Tile swatch tema punya ruang untuk label. |
| Loading dan tampilan kosong | Beberapa layar menahan loading setelah API gagal atau memperlihatkan empty state untuk kegagalan jaringan. | Data kosong dan error dipisahkan pada layar yang diaudit. `TierBenefit` dan `DailyReward` mengakhiri loading serta menawarkan coba lagi. Leaderboard menjaga status per tab. |
| Daftar pembelian dan koleksi | Library bisa kehilangan metadata seri. Pembelian perlu membaca respons Go dengan struktur `EpisodeUnlock`. | API memuat metadata seri yang diperlukan kartu Library. Flutter menangani envelope koleksi, hasil unlock nested, dan `coins_spent`. |
| Author dan layar kecil | Teks panjang, keyboard, angka JSON, respons terlambat, dan jaringan gagal bisa merusak layout atau state. | Dashboard, Analytics, pengelolaan seri, editor halaman, notifikasi author, panduan, hub Studio, Author Pro dan withdrawal diperbaiki sesuai masalah yang ditemukan. Layar bersama seperti onboarding, bantuan, laporan, dan pemilih peran mendapat perbaikan layout atau state sesuai kasusnya. |
| Pergantian akun atau role | Widget dan respons async dapat membawa data sesi sebelumnya. | Tab aplikasi dibentuk ulang berdasarkan akun dan role. Hasil auth/role yang terlambat diperiksa sebelum dipakai. Preferensi notifikasi disimpan berurutan dan dikembalikan ke nilai sebelumnya jika server menolak. |
| Wallet dan Author Pro | Paket lokal bisa ditampilkan ketika katalog server gagal. Riwayat Wallet bisa ikut hilang walau berhasil dimuat. | Checkout memakai paket server yang valid. Riwayat yang tersedia tetap terlihat, termasuk transaksi pending yang bisa dilanjutkan. |
| Cache Web | Proxy membentuk respons baru dan kehilangan policy privat. Policy HTML umum juga bisa menimpa header API. | Proxy mengirim `no-store, private` dan `Pragma: no-cache`. Aturan Next.js memisahkan `/api/*` dari header cache halaman. HTML publik yang dicek memakai `no-cache, must-revalidate`. |

### Skenario penerimaan

Siapkan APK rilis lama `1.0.2+3` dari `377a118` untuk baseline; patch Google terbaru belum tersedia dalam APK. Untuk QC perangkat, siapkan Android API 24+, dua akun QC berbeda, akun Google uji, dan lingkungan uji dengan data Reader dan Author. Gunakan notifikasi yang ditujukan ke akun uji. Uji kondisi API gagal melalui fixture atau staging.

| ID | Langkah | Hasil yang diharapkan |
| --- | --- | --- |
| AUTH-01 | Buka halaman login Web dari domain produksi. Pilih Google, lanjutkan dengan akun uji, lalu buka halaman yang memerlukan sesi. Muat ulang halaman. | Picker berfungsi tanpa `origin_mismatch`. Sesi tetap aktif sesuai kebijakan aplikasi. Respons JSON login tidak mengekspos token autentikasi mentah. |
| AUTH-02 | Ulangi Google pada APK final. Batalkan percobaan pertama, lalu ulangi dan selesaikan. | Pembatalan mengembalikan pengguna ke form. Percobaan berikutnya bisa login dan menampilkan akun yang dipilih. |
| AUTH-03 | Dalam staging, uji Web dengan konfigurasi Google yang tidak tersedia. Pada APK, uji respons disabled atau platform tanpa konfigurasi. | Jalur login utama tetap berfungsi. Tombol Google menyesuaikan kesiapan platform dan kegagalan tampil dalam bahasa pengguna. |
| AUTH-04 | Login Reader A, buka Profile dan Home, lalu keluar dan login Reader B. Ulangi untuk Author di Dashboard. Dengan fixture, tunda respons akun A sampai akun B aktif. | Profil, konten, dan navigasi mengikuti akun aktif. Respons lama tidak memulihkan sesi atau data akun A. |
| AUTH-05 | Pindah role dan buka lagi tab yang sebelumnya tampil. Ulangi sambil request sesi ditunda pada fixture. | Shell dan halaman memakai role terbaru. Data privat dan navigasi role sebelumnya tidak muncul. |
| AUTH-06 | Pada fixture Flutter, tunda inisialisasi/pemilih akun Google, batalkan atau putuskan alur, lalu selesaikan callback lama setelah timeout/logout. Ulangi dengan perubahan akun. | Loading berakhir dengan pesan dan pilihan mencoba lagi. Tidak ada pemilih native kedua yang berjalan bersamaan, callback lama tidak membuat sesi, dan error mentah SDK tidak bocor. Login Google pada perangkat fisik tetap perlu diperiksa. |
| AUTH-07 | Daftar melalui email dan Google tanpa mencentang persetujuan, centang lalu batalkan lagi. Kirim nilai consent hilang, false, string, dan angka melalui API fixture. | Petunjuk persetujuan terlihat pada langkah akhir; kedua jalur pembuatan akun hanya menerima `tos_accepted=true` dan `age_confirmed=true`. Login Google akun yang sudah ada tetap dapat digunakan tanpa membuat akun baru diam-diam. |
| PUSH-01 | Instal APK, login, beri izin OS, dan periksa `GET /api/v1/notifications/device-token` untuk akun uji. Ulangi dengan izin ditolak. | Registrasi terlihat sebagai metadata yang disamarkan saat izin dan konfigurasi siap. Penolakan izin tidak menghalangi login atau akses inbox. |
| PUSH-02 | Biarkan aplikasi terbuka. Picu satu notifikasi terarah. Buka inbox dan cek jumlah belum dibaca. | Satu event menghasilkan satu item dan pembaruan hitungan yang sesuai. Peristiwa yang diterima kembali tidak menggandakan item. |
| PUSH-03 | Kirim satu notifikasi saat aplikasi di-background. Ulangi setelah swipe dari recent apps. Ketuk notifikasi pada masing-masing kondisi. | Perilaku delivery dicatat terpisah untuk masing-masing perangkat dan keadaan OS. Saat pesan diterima, tap membuka tujuan berizin atau inbox. Catat `force stop` dari Settings sebagai kondisi tersendiri karena OS dapat menunda penerimaan sampai aplikasi dibuka lagi. |
| PUSH-04 | Logout akun A setelah target perangkat terdaftar. Masuk sebagai B dan picu event uji untuk A lalu B. Uji juga logout saat registrasi tertunda pada fixture. | Binding A tidak dipakai lagi sesudah logout berhasil. Pengguna B hanya mendapat data B. Urutan registrasi yang sudah berjalan dan DELETE tidak memasang kembali binding A. |
| PUSH-05 | Pada staging, matikan push dari Settings, paksa simpan gagal lalu ulangi berhasil. Tutup layar saat penyimpanan valid berjalan, lalu buka kembali. | Kegagalan memulihkan toggle sebelumnya dan dapat dicoba ulang. Hasil simpan yang berhasil terbaca kembali. Operasi akun lama tidak menimpa akun baru. |
| UI-01 | Buka profil sendiri dan profil publik dengan fixture XP flat dan nested. Berpindah Home lalu kembali ke Profile. Uji bentuk `social_links` kosong atau nonobjek. | Halaman tetap tampil dan progres benar. Fixture `xp: 10` dari target `100` menampilkan `10 / 100 XP`. Editor tetap bisa dibuka. |
| UI-02 | Jawab permintaan DailyReward, TierBenefit, Library, koleksi, atau satu tab Leaderboard dengan 503. Ulangi dengan 200 setelah menekan coba lagi. | Loading berhenti dan error dapat ditindaklanjuti. Tab yang sukses tetap dapat digunakan. Respons koleksi kosong yang valid tampil sebagai kosong. |
| UI-03 | Pada layar 320 px dan teks 1,3×, buka onboarding, Settings, pemilih warna, dan layar author yang ditangani. Masukkan judul panjang dan buka keyboard. | Label, tombol, dan konten tetap terlihat atau dapat dijangkau dengan scroll. Tidak ada layar abu-abu atau overflow. |
| UI-04 | Buka Wallet dengan katalog gagal tetapi riwayat sukses dan memiliki transaksi pending. Ulangi pada Author Pro. | Checkout baru hanya tersedia untuk paket server yang valid. Wallet menampilkan riwayat yang berhasil dan pengguna dapat melanjutkan transaksi pending. |
| WEB-01 | Periksa header respons `/api/auth/session`, `/api/proxy/wallet`, dan `/api/proxy/auth/google/config` melalui browser. Periksa juga HTML halaman. | API privat mempertahankan `Cache-Control: no-store, private`. Halaman HTML dapat direvalidasi. Keluar dan masuk dengan akun lain menampilkan data sesi baru. |

### Acuan teknis

| Area | Implementasi dan tes |
| --- | --- |
| OAuth Web dan API | [BFF login](../web_app/app/api/auth/login/route.ts), [tombol Google](../web_app/components/shared/google-sign-in-button.tsx), [rute Go](../backend_golang/routes/api.go) |
| OAuth Flutter dan sesi | [GoogleAuthClient](../frontend/lib/core/services/google_auth_client.dart), [AuthProvider](../frontend/lib/core/services/auth_provider.dart), [tes pergantian akun](../frontend/test/auth_account_race_test.dart), [tes alur Google](../frontend/test/google_auth_flow_test.dart) |
| Notifikasi | [Bootstrap Firebase](../frontend/lib/main.dart), [FirebasePushService](../frontend/lib/core/services/firebase_push_service.dart), [PushTokenService](../frontend/lib/core/services/push_token_service.dart), [pemeriksaan pemilik notifikasi](../frontend/lib/core/services/push_notification_ownership.dart), [sender Go](../backend_golang/services/fcm_push_sender.go), [tes lifecycle](../frontend/test/push_lifecycle_test.dart) |
| Ketahanan layar | [Profile Reader](../frontend/lib/features/reader/screens/reader_profile_screen.dart), [MasterScreen](../frontend/lib/shared/widgets/master_screen.dart), [tes Reader](../frontend/test/reader_screen_audit_test.dart), [tes Author](../frontend/test/author_screen_resilience_test.dart), [tes preferensi](../frontend/test/notification_preferences_lifecycle_test.dart), [tes proyeksi Library](../backend_golang/repositories/episode_unlock_library_test.go) |
| Cache | [Proxy Web](../web_app/app/api/proxy/%5B...path%5D/route.ts), [Next config](../web_app/next.config.ts), [regresi cache](../web_app/lib/bff-cache-policy.test.cjs) |

### Bukti dan kondisi yang terbuka

- Audit layar sebelumnya mencatat 555 tes Flutter lulus, analyzer bersih, serta `go test ./...` dan `go vet ./...` lulus. Batch terbaru mencatat 567 tes Flutter dan 322 tes Web lulus. Hasil berasal dari batch yang berbeda. [Audit layar](LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md), [audit UI terbaru](STUDIO_UI_AUDIT_2026-11-21.md)
- API dan BFF Google memberi HTTP 200 dengan login aktif. Server FCM melakukan `validate_only` dengan HTTP 200. Uji `AUTH-01`, `AUTH-02`, dan delivery fisik `PUSH-01` sampai `PUSH-04` masih menunggu hasil perangkat atau sesi pengguna. [Bukti deploy](DEPLOY_FIREBASE_GOOGLE_2026-11-20.md)
- APK release lolos pemeriksaan tanda tangan. Pada snapshot ini iOS masih memerlukan konfigurasi Firebase Runner, provisioning dan APNs yang sesuai, serta build dan uji di perangkat Apple. [Handoff push](PUSH_NOTIFICATION_HANDOFF_2026-11-20.md)

## Hardening keamanan akun dan Android

Bagian ini menindaklanjuti [rencana hardening](plans/2026-11-21-playstore-readiness-and-security-plan.md). Go berada pada `b57f30a` dan perbaikan media `51dbfe8`, Web/Admin pada `a4f626f`, serta Flutter pada `8a996d5` dan shortcut Bantuan/Laporan `49531cb`. Cakupan mempertahankan QRIS manual, teks Kebijakan Privasi, dan alur FCM FID. Publish ke Play Console dan konfigurasi akun Cloudflare memiliki kebutuhan eksternal yang dijelaskan pada [runbook penerapan](PLAYSTORE_INFRA_CHECKLIST_2026-11-21.md).

### Inventaris perubahan hardening

| Task rencana | Hasil implementasi | Batas yang perlu diperiksa |
| --- | --- | --- |
| 1: Skema akun dan laporan | Migrasi additive `000032` menambah cutoff sesi, waktu persetujuan, konfirmasi usia, penanda metode password, dan waktu anonimisasi. Enum `panel_comment` membedakan laporan komentar panel dari komentar episode. Indeks partial mendukung pencarian pending. | Laporan lama tidak dihapus. Pembuatan laporan baru memakai transaksi row lock pelapor dan pemeriksaan pending, sehingga duplikat serentak ditahan tanpa mengganti histori. |
| 2: JWT dan WebSocket | Middleware Auth dan OptionalAuth memeriksa akun aktif serta epoch sesi dari PostgreSQL. Logout-all, ban, reset password, dan penghapusan mencabut sesi. Refresh diserialisasi dengan row lock dan satu refresh hanya dapat dirotasi sekali. `/ws` menerima ticket Redis sekali pakai 30 detik. JWT query ditolak. | Redis gagal menahan autentikasi, dengan respons layanan yang sesuai. WS menerima pemberitahuan pencabutan dan memeriksa sesi koneksi. APK lama memerlukan pembaruan. |
| 3: Hapus akun | `GET /api/v1/auth/account` menentukan bentuk konfirmasi. `DELETE` memvalidasi password atau sesi Google terverifikasi yang masih baru dan teks `HAPUS`. Identitas akun/peran dianonimkan, login/push/refresh dicabut, job AI dibatalkan, attachment privat kedaluwarsa dan payload privat dilepas ke GC. | Riwayat finansial/audit dan konten publik yang dijelaskan pada halaman penghapusan tetap tersimpan. Avatar/banner R2 lama belum dihapus otomatis karena pointer belum mempunyai bukti kepemilikan storage yang cukup. |
| 4: Report dan moderasi | Server memvalidasi target masih ada, menolak laporan akun sendiri, dan memberi 409 pada pending duplikat. Komentar panel memakai namespace tersendiri di klien dan Admin. Filter frasa teks berlaku pada komentar, judul/sinopsis, bio, dan output AI sebelum disimpan. | Filter terbatas pada pola frasa yang diuji. Ia tidak menilai setiap konteks, bahasa, atau media gambar. Report dan review Admin tetap diperlukan. |
| 5: Endpoint dan privasi | Diagnostics memerlukan Admin. Supporter menggunakan pengeluaran dan tidak fallback ke saldo dompet. Profil publik menyembunyikan tanggal Pro serta daftar bookmark/pembelian/following privat. Following hanya pemilik. ILIKE meng-escape wildcard, OAuth capacity menggusur satu state tertua, CORS produksi menolak wildcard/HTTP, dan Redis outage memakai limiter lokal terbatas untuk jalur sensitif. | Keterbatasan limiter lokal adalah per proses selama Redis tidak tersedia. TTL access token contoh deploy diturunkan menjadi 60 menit. |
| 5: PIN dan media | PIN attempt dibatasi per seri dan subjek login/IP. Payload Modern legacy disembunyikan sebelum PIN, lalu phone/script dikirim setelah verifikasi episode. Proxy Go memeriksa referensi halaman/render serta akses sebelum cache atau 304. Proxy Web meneruskan session dan tidak fallback CDN saat akses ditolak. | Upload publik terdaftar yang belum menjadi halaman tetap tersedia sebagai foto inspector/aset Modern. Referensi halaman mengalahkan pengecualian upload itu. Cover, audio, serta URL CDN/R2 publik tetap mengikuti kebijakan storage. |
| 6 dan 7: Web | `/terms`, `/eula`, dan `/delete-account` tersedia, persetujuan 13+ dipasang saat pendaftaran, Author/Wallet menunggu hidrasi sesi, guest diarahkan dengan next yang aman, dan DELETE BFF meneruskan body serta membersihkan cookie sukses. Web/Admin robots dan sitemap diperbarui. | Konfirmasi umur bersifat pernyataan pengguna. Halaman penghapusan dapat dibuka publik, sedangkan aksi penghapusan tetap memerlukan sesi. |
| 8 dan 9: Android | R8 dan resource shrinking aktif, transport cleartext serta backup dimatikan, adaptive icon, query mailto, App Links, dan permission storage API 24-28 ditambahkan. JWT/refresh/user cache berpindah ke secure storage dengan migrasi dan pembersihan preferensi lama secara berurutan. WS ticket mengganti JWT di URL. | Fingerprint App Links saat ini milik upload certificate lokal. Sertifikat Play App Signing tetap perlu didaftarkan setelah tersedia. API minimum 24 dan target 36 diverifikasi pada APK. |
| 10 dan 11: Flutter | Settings menampilkan versi platform, retry preferensi, penghapusan akun, dan akses langsung dari Author. Report tersedia pada komentar, profil non-self, dan episode Modern. Tautan eksternal dibatasi HTTPS, register/onboarding meminta persetujuan, dan seri 17+/18+ meminta konfirmasi sebelum baca. Legacy PIN memuat payload hasil verifikasi. | Lifecycle Google, OS notification dan permission storage masih memerlukan perangkat nyata. Dua layar payment WebView lama yang tidak terhubung dihapus dari source. |
| 12: Operasi | Tool `cmd/qc_inventory` menginventaris akun QC berdasarkan username persis dengan transaksi read-only. Runbook MX, Cloudflare Access, versi signing dan langkah penerapan disiapkan. | Tidak ada penghapusan massal data QC. MX belum ditemukan pada pemeriksaan DNS, dan Cloudflare Access belum dikonfigurasi pada sesi ini. |
| 13: Verifikasi dan artefak | Go full suite dan vet lulus. Web 331 tes serta build produksi Web/Admin lulus. Flutter full suite 574 tes, regresi tambahan shortcut navigasi dan analyzer lulus. APK/AAB ditandatangani dengan R8 mapping tersedia. Rilis server aktif dan 25 pemeriksaan publik lulus. | Tes login Google dan push fisik belum dijalankan karena tidak ada perangkat ADB. |

### Kasus QC keamanan dan penerapan

Gunakan fixture PostgreSQL/Redis lokal atau staging khusus. Penghapusan hanya pada akun QC yang dibuat untuk uji tersebut. Bukti menampilkan ID, kode HTTP, dan status yang disamarkan. Jangan menyalin bearer, ticket, password, file Firebase, atau key AI ke screenshot audit.

| ID | Langkah uji | Hasil yang diharapkan |
| --- | --- | --- |
| SEC-01 | Buat sesi A, lakukan logout-all, lalu coba JWT dan refresh lama serta OptionalAuth. Login lagi segera pada akun sama. Ulangi saat Admin ban dan reset password. | JWT dan refresh lama ditolak. OptionalAuth memperlakukan sesi dicabut sebagai anonim. Login baru setelah logout-all berhasil tanpa kesalahan pembulatan waktu. Akun banned tidak mendapat sesi aktif. |
| SEC-02 | Minta `POST ws/ticket`, buka WS, gunakan ticket yang sama lagi dan gunakan JWT query. Uji ticket setelah 30 detik dan ticket yang dibuat sebelum pencabutan sesi. | Ticket hanya dapat dipakai sekali dalam TTL. Query JWT, replay, kedaluwarsa, dan sesi dicabut ditolak. Koneksi akun yang dicabut berhenti menerima data akun. |
| SEC-03 | Pada akun uji password, baca opsi penghapusan, kirim password salah lalu benar. Uji endpoint dengan sesi lama setelah sukses. | Konfirmasi salah tidak mengubah akun. Sukses menganonimkan identitas dan mencabut sesi serta target notifikasi. Riwayat finansial tetap ada. UI keluar dari akun setelah konfirmasi server. |
| SEC-04 | Pada akun Google-only, coba penghapusan tanpa login Google baru. Lakukan login Google pada akun yang sama, lalu masukkan HAPUS. | Server meminta autentikasi ulang bila bukti Google usang. Konfirmasi hanya diterima dari sesi akun yang sah. Input body tidak dapat mengaku sudah reauth. |
| SEC-05 | Laporkan target hilang, diri sendiri, komentar episode dan panel yang kebetulan memiliki ID sama. Kirim delapan laporan identik bersamaan. Buka detail di Admin dan lakukan tindakan pada target QC. | Target hilang 404, diri sendiri 400, duplikat 409. Tepat satu laporan pending dibuat. Namespace panel dan episode tetap terpisah, dan Admin menampilkan pemilik serta isi target yang benar. |
| SEC-06 | Kirim teks uji moderasi dan teks cerita/pencegahan yang sah pada judul, bio, komentar serta output AI fixture. | Frasa pelanggaran yang didukung filter ditolak dengan pesan aman. Contoh narasi dan edukasi yang diuji tetap diterima. Draft tidak diganti oleh output AI yang ditolak. |
| SEC-07 | Dengan konfigurasi staging, buka diagnostics tanpa sesi lalu dengan Admin. Periksa supporter kosong, profil akun lain, dan following akun lain. Cari teks mengandung `%`, `_`, dan backslash. | Diagnostics membutuhkan Admin. Supporter kosong tetap kosong. Data privat tidak muncul pada profil publik, following ditolak 403, dan karakter pencarian diperlakukan literal. |
| SEC-08 | Dengan dua subjek pada seri sama, gagalkan PIN A hingga dibatasi lalu gunakan PIN benar pada B. Periksa respons GET Modern legacy dan verifikasi PIN salah/benar dengan episode_id. | A tidak mengunci B. Sebelum PIN, script/app payload tersembunyi. PIN salah tidak mengirim cerita. PIN benar mengembalikan payload episode yang telah lolos akses. |
| SEC-09 | Buka gambar halaman premium, halaman preview yang sah, halaman gratis, dan draft lewat proxy. Ganti episode yang tadi ter-cache menjadi draft. Ulangi dengan If-None-Match dan sesi berbeda. | Pemeriksaan akses terjadi sebelum respons cache/304. Anonymous tidak mendapat halaman premium akhir atau draft. Owner/unlocked mendapat halaman yang diizinkan. Respons gambar yang dilindungi private/no-store. |
| SEC-10 | Putuskan Redis pada fixture, kirim request sensitif lebih dari kuota, dan coba subjek baru. Penuhi OAuth state capacity dengan login uji. | Limiter fallback tetap membatasi dan memiliki kapasitas memori. OAuth hanya menggusur state tertua, sehingga login lain yang valid masih dapat diselesaikan. |
| SEC-11 | Pada Android, mulai dari sesi preferensi lama lalu upgrade APK. Restart, refresh, logout, dan periksa storage uji. Buka App Link seri/episode/panel dari cold start. | Token lama dimigrasikan ke secure storage dan key preferensi dihapus. Logout tidak dipulihkan write terlambat. Link memulihkan sesi sebelum memuat tujuan serta mempertahankan episode dan panel yang dimaksud. |
| SEC-12 | Buka halaman legal/delete tanpa sesi, akses Wallet/Author sebagai guest, daftar tanpa persetujuan, lalu lakukan account deletion menggunakan browser fixture. Periksa manifest/signature APK dan AAB. | Halaman legal tersedia, guest diarahkan dengan next lokal aman, pendaftaran menunggu persetujuan, DELETE meneruskan body, cookie dihapus saat sukses, dan manifest/signature sesuai metadata release. |
| SEC-13 | Hapus akun author QC melalui kata sandi dan HAPUS/reauth Google. Tunda cleanup saat dialog Settings diganti halaman login; ulangi dari Settings yang dibuka lewat router dan push. Jalankan reservasi/Apply AI serta save ingatan/sesi bersamaan dengan penghapusan akun. | Seri/episode milik akun tidak lagi publik, sesi dicabut, dan Web/Flutter berhenti pada halaman yang sah. Dialog lama tidak mem-pop halaman login baru. Histori finansial/audit dipertahankan; akun yang dihapus sendiri tidak dapat dipulihkan dengan tombol unban. Lock akun lebih dahulu menjaga Reserve/Apply dari deadlock dan mencegah save ingatan/sesi lama menghidupkan kembali referensi akun yang sudah dihapus. |
| SEC-14 | Dari Admin fixture pilih ban 1/7/30 hari, waktu custom yang salah dan benar, lalu cek katalog, FYP cache, saran pencarian, profil, Reader dan media proxy. Uji expiry serta pulihkan akses, lalu bandingkan ban permanen. | Waktu lampau ditolak. Ban sementara memakai `suspended` dan `banned_until` RFC3339, menyembunyikan karya selama aktif dan berakhir otomatis tanpa menerbitkan ulang konten yang ditakedown. Sesi lama tetap dicabut; akun perlu login lagi. Ban permanen memerlukan pemulihan Admin. |
| SEC-15 | Selesaikan laporan lewat Resolve Saja, Dismiss, Hapus Target dan Ban Pelaku pada fixture. Coba dismissal dengan aksi destruktif, pengiriman ulang dan dua reviewer bersamaan. Gagalkan refresh daftar sesudah respons sukses. | Resolve/Dismiss saja tidak menghapus konten atau memblokir akun. Dismissal destruktif ditolak tanpa perubahan; tindakan review tidak berulang. Takedown menyembunyikan target dan ban pelaku menyembunyikan seluruh karyanya. Baris/detail Admin segera mengikuti status server dan tidak menawarkan aksi kedua yang usang. |

### Bukti hardening dan batas sign-off

- [Rute dan middleware Go](../backend_golang/routes/api.go), [lifecycle akun](../backend_golang/services/auth_lifecycle.go), [tiket WS](../backend_golang/ws/ticket.go), [migrasi 000032](../backend_golang/migrations/000032_playstore_safety_and_auth_hardening.up.sql), [guard media](../backend_golang/controllers/shared/episode_media_guard.go).
- Fixture nyata PostgreSQL/Redis memeriksa consent, refresh serentak, revokasi, anonimisasi, report duplikat serentak, dan akses media sebelum cache. File uji: [akun](../backend_golang/controllers/shared/account_delete_test.go), [WS](../backend_golang/ws/hub_ticket_test.go), [report](../backend_golang/controllers/reader/social_report_fixture_test.go), [media](../backend_golang/controllers/shared/episode_media_guard_fixture_test.go). Fixture opt-in dikunci pada alamat database lokal pengujian.
- Build container dari arsip commit server yang bersih lulus untuk ketiga image. Image Web yang sama lulus Chromium untuk halaman legal, guest guard, consent, penghapusan akun fixture, dan 14 kombinasi Studio.
- [APK hardening](../scratch/playstore-readiness-20261121/altverse-1.0.1-playstore.apk), [AAB hardening](../scratch/playstore-readiness-20261121/altverse-1.0.1-playstore.aab), dan [metadata verifikasi](../scratch/playstore-readiness-20261121/release-verification.json). Artefak Flutter tetap menyertakan patch Settings lama yang dipertahankan di working tree. Artefak pada baris ini adalah bukti historis. APK/AAB QC-10 yang sudah tersedia adalah `1.0.2+3` dari `377a118`; patch mobile berikutnya belum dibangun dan menunggu izin owner.
- Tidak ada bukti delivery push fisik, login Google dari APK yang dipasang, upload Play Console, atau MX mailbox aktif. APK/AAB berhasil dibangun tidak menutup kebutuhan pemeriksaan perangkat dan konfigurasi distribusi. [Runbook operasional dan sumber aturan primer](PLAYSTORE_INFRA_CHECKLIST_2026-11-21.md)

### Rilis hardening dan hasil server

Rilis `2026.11.21.2` aktif pada **14.58.32 WIB**, commit server `51dbfe8`. Backup PostgreSQL berada pada `/opt/altverse/releases/2026.11.21.2/db.before.dump` dengan mode `0600`. Backup konfigurasi tersimpan pada direktori rilis yang berizin terbatas. Migrasi additive diterapkan sebelum pergantian container. Redis dan tunnel dipertahankan.

Pemeriksaan publik menguji 25 kondisi: diagnostics anonim 401, legal/robots/App Links 200, registrasi akun QC 201, opsi hapus akun 200, privasi profil, following akun lain 403, target report hilang 404, self-report 400, ticket WS 200 lalu handshake 101, replay ticket 401, JWT query 401, password hapus salah 400, penghapusan akun 200, serta penolakan access/refresh lama 401. Akun QC ID 30 sudah dianonimkan melalui endpoint penghapusan itu sendiri. Pemeriksaan server mengonfirmasi identitas anonim dan tidak ada refresh, social-account, atau device credential tersisa untuk akun tersebut. Tidak ada penghapusan massal data.

Semua container aplikasi teramati berjalan dengan restart count 0 dan API sehat. Pool AI tetap memuat 5 provider/16 credential. Pemeriksaan log sejak deploy tidak menemukan pola `panic:` atau `FATAL`. Bukti lokal aman: [hasil deploy](../scratch/playstore-readiness-20261121/server-deploy.json), [uji publik](../scratch/playstore-readiness-20261121/public-acceptance.json), dan [pemeriksaan server](../scratch/playstore-readiness-20261121/server-postcheck.json).

Percobaan penerapan awal berhenti sebelum migrasi/pergantian layanan karena izin file backup hasil container. Izin dan kepemilikan backup diperbaiki sebelum percobaan yang berhasil. Regresi foto inspector juga ditemukan melalui review silang sebelum perubahan aktif, diperbaiki dan diuji PostgreSQL nyata, lalu masuk ke rilis akhir.

## Rekonsiliasi temuan QC-10

Sumber audit adalah berkas `QC-AUDIT-10-2026-11-21 (1).md` yang diberikan owner. Temuannya berasal dari produksi sebelum/peralihan rilis `2026.11.21.2`; hasil lama tidak diganti seolah-olah pengujian baru. Tabel berikut menjelaskan perubahan pada source dan hal yang harus diuji ulang setelah rilis. Uji lokal memakai fixture tersendiri, tanpa mengubah seri asli owner atau memproses transaksi nyata.

| Temuan | Penyebab dan perbaikan | Bukti atau batas penutupan |
| --- | --- | --- |
| Q10-01, Q10-10, Q10-21 | Daftar author dimuat ulang setelah sesi tersedia, menerima envelope array yang didukung, dan memakai error/retry tersendiri. Hub membedakan loading, daftar kosong, serta episode gagal dimuat. | Browser memeriksa akses langsung, reload, respons 503, dan retry sukses. Reader tidak dapat menjalankan request author. |
| Q10-02 | Duplikat Classic membawa `panel_uid` serta metadata render panel asal. Salinan sekarang mendapat identitas baru dan render ulang, sehingga create/update/reorder tidak menulis panel yang sama. | Browser mutable fixture menyimpan dan me-render panel hasil duplikat dengan UID berbeda; regresi Web/Flutter memeriksa identitas. |
| Q10-03 | API menolak variasi transkrip panggilan berupa array yang tidak sama dengan tipe validator. Normalisasi validasi kini menerima teks dan array terurut tanpa merusak representasi yang tersimpan. | Regresi Go/Web/Flutter mencakup transkrip teks, baris, objek, dan penolakan transkrip kosong. |
| Q10-04 | Keberhasilan HTTP provider belum memeriksa kontrak tindakan AI, dan status job gagal tidak melepaskan reservasi kuota. Validator kini berjalan sebelum route dinyatakan berhasil; keluaran selesai yang tidak valid mendapat fallback terbatas. Transisi running ke failed dan refund kuota berjalan atomik/idempoten. Status konfigurasi juga dipisahkan dari kesehatan runtime melalui capabilities.available, availability, dan retry_at, lalu dikonsumsi Web/Flutter. | PostgreSQL lokal menguji 12 penyelesaian gagal bersamaan, satu refund, retry dengan request ID sama, lease kedaluwarsa dan keberhasilan tanpa refund. Respons ambigu, timeout, refusal, dan lifecycle Responses tidak diulang sembarangan. Pemakaian historis job yang sudah gagal tidak ditulis ulang. |
| Q10-05 | Identitas merchant/NMID dan deadline belum diteruskan ke modal Web. API kini menyertakan `created_at`, `expires_at`, serta `server_time` untuk top-up dan Pro, termasuk history/pending. Deadline dihitung tetap 24 jam dari waktu order dibuat. | Web dan Flutter menampilkan countdown absolut. Timestamp yang kosong tidak diganti dengan 24 jam baru. QRIS manual tidak dapat dibatalkan pada aplikasi bank oleh timer ini. |
| Q10-06 | Pemilihan foto tersembunyi membuat aksi pertama tidak jelas. Modal Web kini menyediakan label pemilih foto, preview, validasi jenis/ukuran file, serta tombol pengiriman terpisah yang mempertahankan gambar saat gagal. | Browser memilih berkas, mengirim bukti, dan membuka WhatsApp hanya setelah bukti diterima. Uji concurrency/cooldown sebelumnya tetap berlaku. |
| Q10-07 | Layout author hanya memeriksa keberadaan sesi. Gate sekarang mensyaratkan role author sebelum child editor/request ditampilkan. Perubahan role juga membersihkan cache akun. | Browser reader diarahkan ke beranda tanpa request author; server tetap menerapkan AuthorOnly. |
| Q10-08 | Refresh dapat memperpanjang sesi Admin tanpa batas absolut. JWT sekarang membawa waktu autentikasi awal dan membatasi sesi Admin 8 jam termasuk rotasi refresh. UI menyembunyikan sesi lama, dan API tetap memverifikasi token. | Tes memeriksa token legacy, akses/refresh, expiry database, rotasi dan sesi Reader yang tidak ikut dipendekkan. Session Admin yang melewati batas harus login lagi setelah rilis. |
| Q10-09 | Impor Playground hanya membuat karya baru. Dialog kini menawarkan karya Classic yang sudah ada serta episode baru/draft kosong, memvalidasi ownership/isi, memberi namespace cast, dan memulihkan retry pembuatan episode yang tertunda. | Regresi Web/Flutter menahan episode berisi/published, menghindari penimpaan cast, dan memakai kembali draft kosong yang cocok. |
| Q10-11, Q10-19 | Komposer pilihan mengandalkan tombol keyboard virtual. Keyboard fisik kini mengubah state balasan dan mengaktifkan kirim sesuai aturan pilihan. | Browser desktop/mobile mengetik, mengirim balasan, dan memeriksa penyimpanan progres; regresi kedua klien lulus. |
| Q10-12 | Playground membuat kembali draft contoh saat kunjungan biasa, dan banner tidak mendengar penghapusan draft. Penyimpanan contoh kini menunggu tindakan pengguna; banner mengikuti perubahan storage/draft. | Regresi memastikan impor sukses/reset tidak menumbuhkan draft contoh baru hanya karena halaman dibuka. |
| Q10-13 | Katalog kosong dan sampul 1x1 adalah keadaan data audit. Kartu seri kini menampilkan fallback judul saat sampul 1x1, bukan ruang kosong. | Seri yang dihapus owner tidak dipulihkan. Episode tidak dipublikasikan otomatis; sampul asli perlu diganti oleh pemilik bila memang tidak valid. Tidak ada bacaan/revenue palsu yang dibuat sebagai perbaikan. |
| Q10-14 | Total episode menghitung hanya published; sekarang total memasukkan draft milik author dan memisahkan published. Search menahan respons lama, wallet membedakan loading/error/kosong, status Free/Pro ditampilkan, dan AI ownership 404 menggunakan kode not_found. | Fixture PostgreSQL memeriksa draft/published/soft-delete/author lain. Typo dalam hasil model perlu review author; identitas akun Google picker mengikuti sesi Google pengguna. |
| Q10-15 | Konten chat lebih tinggi dari area capture. Kanvas menyesuaikan konten, memberi peringatan keterbacaan, serta menyediakan pemisahan slide; reader mendukung tampilan penuh. | Browser menguji chat padat, pecah slide, dan render seluruh hasil. Bitmap lama yang sudah terpotong tetap perlu dirender ulang dari draft asli karena piksel yang hilang tidak dapat dipulihkan oleh reader. |
| Q10-16 | Progres tamu dapat ditimpa state awal sebelum hidrasi dokumen berizin. Penyimpanan kini terikat identitas/revisi dan dipulihkan setelah PIN diverifikasi. | Browser reload meminta PIN lagi lalu melanjutkan state dan balasan sebelumnya. PIN tetap diperiksa server; kode/dokumen terlindungi tidak disimpan untuk melewati gerbang akses. |
| Q10-17 | Kata pembuka catatan memang rahasia tersendiri, bukan PIN ponsel. Label dan petunjuk kini membedakan kedua fungsi di Web/Flutter. | Perilaku tidak menggabungkan dua rahasia atau membuka catatan otomatis. Author dapat menyamakan nilainya secara sengaja. |
| Q10-18 | Editor akhir membuat entri ending yang bertabrakan dengan ID adegan terminal. Penyuntingan terminal kini mengubah metadata adegan yang benar dan menormalkan alias lama. | Regresi menerima blackout/ending terminal yang sesuai dan tetap menolak tabrakan ID adegan nonterminal. |
| Q10-20 | Anggota grup memakai fallback angka 3. Jumlah kini berasal dari peserta/kontak/pembicara aktual. | Fixture grup lima karakter menampilkan 5 anggota pada Studio dan hasil render. |
| Q10-22 | Semua widget dirender, placeholder tanggal kosong dihilangkan, nilai suhu 0 tetap valid, dan post X masuk riwayat. Sebelum PIN, notifikasi generik ditampilkan tanpa membocorkan narasi. View tamu diterima dengan IP, dan Web mengirim event setelah konten dibuka. Featured berhenti berputar saat pointer/fokus berada di kartu. | Browser 390/1440 px memeriksa widget, input, dan progres. View dideduplikasi per proses selama 30 menit dan dikirim secara best-effort. Bentuk huruf I/l mengikuti font skin dan tidak diubah menjadi isi teks lain. |
| Q10-23 | Cache daftar Finance diperbarui segera saat approve/reject diterima, lalu query terkait diinvalidasi. | Baris tidak menawarkan approve kedua sambil menunggu fetch ulang. Bukti pengganti memakai pesan sukses dan status tersimpan tanpa perubahan saldo sebelum verifikasi. |
| Q10-24 | Sumber cerita eksternal adalah mode episode tersendiri, bukan adegan YouTube/Safari. Studio kini menjelaskan dan menautkan langsung pembuatan episode eksternal, di Web dan Flutter. | URL tetap harus diperiksa lewat form sumber eksternal; review/publish memakai kontrak backend yang sudah ada. Draft native tidak dikonversi atau ditimpa tanpa pilihan author. |
| Q10-25 | Field URL media Modern belum mengikuti validasi kontrak secara konsisten. HTTP, alamat lokal, credential URL, dan halaman aplikasi internal ditolak; referensi aset media publik yang sah tetap diterima. | Regresi Go/Web/Flutter membedakan media/tautan adegan dan sumber cerita eksternal. Fragment tautan yang sah tetap dipertahankan. |

### Countdown QRIS Web dan Flutter

Untuk top-up koin maupun Author Pro, order yang sama selalu memakai deadline dari `created_at + 24 jam`, termasuk saat dibuka ulang dari history atau pending order. Klien menghitung selisih timestamp setiap tick dan saat kembali aktif. Saat waktu habis, QR serta ajakan pembayaran baru disembunyikan. Unggah/ganti bukti dan WhatsApp tetap dapat digunakan untuk pembayaran yang sudah terlanjur dikirim. Timer tidak mengubah order menjadi sukses/gagal dan tidak menambah saldo atau masa Pro. Server tetap memerlukan verifikasi bukti.

Order lama yang masih tersimpan juga mendapat deadline dari waktu pembuatan aslinya setelah backend baru aktif; membuka ulang tidak membuat deadline baru. Tanpa timestamp valid, UI tidak mengarang hitung mundur. Perbedaan jam perangkat tetap perlu diperiksa pada QC fisik.

### Bukti regresi QC-10

- Browser Classic: duplikasi dengan UID baru, empat render-upload, lima anggota, chat padat dan split. [Hasil](../scratch/qc10-fixes-20261121/classic-browser.json)
- Browser Modern: ukuran 390/1440 px, keyboard fisik, widget, serta progres setelah PIN. [Hasil](../scratch/qc10-fixes-20261121/modern-browser.json)
- Browser akun/pembayaran: gate Reader/Author, reload Hub, error/retry daftar, merchant/NMID, countdown, unggah bukti, dan expiry. [Hasil](../scratch/qc10-fixes-20261121/workflows-browser.json)
- Go: `go test ./... -count=1` serta `go vet ./...` lulus. Fixture PostgreSQL lokal memeriksa refund kuota bersamaan, lease gagal, serta jumlah episode draft/published. Log lengkap disimpan pada `.tasks/qc10-go-final.log` dan `.tasks/qc10-go-postgres-final.log`.
- Pengujian browser dan widget tidak menggantikan login Google, penerimaan FCM, atau pemindaian QRIS pada HP fisik. Status distribusi/build terbaru dicatat sesudah artefak final diverifikasi.

## Rilis QC-10 terverifikasi dan perubahan lokal yang ditahan

### Status yang menjadi acuan saat melanjutkan

| Area | Fakta terverifikasi | Tindakan berikutnya |
| --- | --- | --- |
| Produksi yang sudah aktif | API, Web, Admin `2026.11.21.5`, source `377a118`, sejak 21 November 2026 pukul 17.43.40 WIB. Ketiga image dibangun di server, API sehat, restart count 0 saat postcheck. Skema sampai `000032`. | Tetap memakai rilis ini selama penahanan. Tidak ada rilis 6 yang diklaim. |
| Penerimaan rilis 5 | 60/60 pemeriksaan API dan 15/15 smoke publik lulus. Akun QA ID 34 dianonimkan melalui endpoint resmi dan postcheck mengonfirmasi pencabutan sesi. | Bukti ini berlaku untuk rilis 5, bukan patch lokal Google atau moderasi yang muncul sesudahnya. |
| Artefak Android yang sudah ada | APK/AAB `1.0.2+3` dari `377a118`, package `com.altverse.app`, min SDK 24/target 36. APK v2, AAB JAR, R8, transport dan backup diverifikasi; metadata mencatat patch Settings lama yang dipertahankan. | **Belum memuat perbaikan Google/consent/delete `c9b2226`.** Jangan menganggap instalasi artefak ini menguji patch baru tersebut. |
| Mobile auth baseline | Commit `c9b2226`, 597 tes penuh dan 75 tes terarah lulus, analyzer penuh bersih pada baseline tersebut. UX AI dan perubahan bilingual lokal yang berikutnya mengikuti bukti stage sendiri. | Belum dibangun menjadi APK/AAB baru karena instruksi owner. |
| Backend, Web, Admin lokal | Source `working-tree 2026-11-21T20:31:00+07:00`, basis `c9b2226`. Go 1,359 tes dalam 38 package dan vet lulus; PostgreSQL milik pengujian pada loopback 50 tes/5 package lulus; Web 375 tes penuh terbaru lulus; Admin 31 tes lulus; kedua TypeScript global bersih. Build produksi Web/Admin yang terdahulu adalah baseline, bukan build untuk UX AI terbaru. | Migrasi `000033` (moderasi) dan `000034` (i18n paralel) masih lokal, keduanya belum diterapkan. Build image, penerapan migrasi dan deploy menunggu izin baru. |
| AI author UX lokal | Web/Classic 65 regresi terarah lulus; Flutter AI 67 tes terarah lulus; browser lokal memeriksa 390/1280 serta EN/ID pada sukses, provider tidak tersedia, batas adegan/fitur akun dan kuota habis, ditambah 2 skenario workspace Classic asli. Flutter 617 tes penuh terbaru lulus; analyzer global bersih dan hash source Dart tidak berubah selama pengujian akhir. | Bukti source/fixture lokal; belum ada image server atau APK/AAB baru untuk stage ini. |

**Instruksi terakhir owner menahan build APK/AAB, build image server dan deploy.** Dokumentasi serta pengujian lokal tetap dilanjutkan. Tidak ada izin otomatis untuk melanjutkan rilis hanya karena pengujian source sudah lulus. Perubahan bilingual yang sedang dikerjakan terpisah mengikuti standar dan plan miliknya, bukan bukti bahwa seluruh aplikasi sudah beralih bahasa.

### Perubahan lokal setelah rilis 5

1. **Login Google Flutter:** jalur canceled/interrupted sebelumnya dapat kembali tanpa pesan. SDK juga dapat menggolongkan kesalahan konfigurasi sebagai pembatalan, sehingga memilih akun lalu tidak melihat perubahan bukan bukti tunggal salah konfigurasi OAuth. UI baru menampilkan progres dan error yang aman, memberi batas tunggu inisialisasi 30 detik, autentikasi native 90 detik, serta request auth 40 detik. Operasi native yang belum selesai tetap dijaga setelah timeout; token/callback lama tidak boleh menulis sesi baru. Paket dan sertifikat APK cocok dengan catatan konfigurasi lokal, tetapi pasangan OAuth di Console dan login fisik belum dinyatakan lulus.
   Pengujian integrasi locale juga menemukan teks tombol Google Bahasa Indonesia yang meluap pada layar sempit; layout tombol pada source lokal sudah diperbaiki dan diverifikasi lewat fixture. Perubahan label tes mengikuti dictionary sebenarnya, tanpa mengubah default bahasa produk atau menghapus assertion login.
2. **Persetujuan pendaftaran:** Flutter menampilkan kembali checkbox/petunjuk pada langkah akhir, Web menjelaskan alasan tombol belum aktif. Email dan Google signup memerlukan persetujuan usia minimum 13 tahun serta Syarat Layanan/EULA. Backend memeriksa boolean sebenarnya pada DTO dan service; menghilangkan `signup` bukan jalur untuk membuat akun Google tanpa persetujuan.
3. **Penghapusan akun dan layar kosong:** empat regresi Flutter membuktikan dialog lama dapat mem-pop halaman login yang baru menggantikannya. Dialog sekarang memeriksa kepemilikan route sebelum menutup. Web membersihkan state lokal dan mengalihkan setelah DELETE sukses tanpa request logout kedua; logout biasa mempunyai timeout. Backend mengunci akun dan karya miliknya, menyembunyikan seri/episode serta melepas referensi konten terkait dalam transaksi penghapusan, sambil mempertahankan catatan finansial/audit.
4. **Moderasi sementara dan laporan:** `000033` menambah `banned_until`. Admin menawarkan ban sementara 1/7/30 hari atau tanggal custom, ban permanen, dan pemulihan. Predicate aktif yang sama melindungi seri, episode, profil, katalog, FYP cache dan media proxy. Waktu ban selesai otomatis membuka kembali kelayakan akses, tetapi tidak menghidupkan token lama atau menerbitkan ulang konten yang ditakedown. Resolve/Dismiss saja tetap sekadar menutup laporan; tindakan hapus/ban harus dipilih. Review diserialisasi dan pengiriman ulang ditolak. Cache baris/detail Admin diperbarui segera setelah respons berhasil.
5. **UX AI author Web/Flutter:** empat tujuan eksplisit (ide, kelanjutan, rencana episode, polesan target) menjaga arahan yang belum terkirim. Rencana memakai brief author, pertanyaan terstruktur membantu mengisi editor, dan ringkasan/konteks yang sudah cukup menjadi bagian sekunder. Kuota chat/apply/digest tidak tertukar. Antrean, kapasitas dan kegagalan ditampilkan dengan langkah lanjut yang jelas. Preview mempertahankan semua panel/adegan, transkrip panjang, nama, media dan cabang, dengan ekspansi lokal serta blok Apply bila tidak terbaca. Tidak ada approval, Apply, perubahan kanon atau permintaan generasi tersembunyi.
6. **Kontrak dan save Classic:** backend menghitung `canvas.max_new_units` dari batas jumlah adegan dan validasi fitur Free/Pro yang sudah ada, lalu memberi optional `character_names`; klien lama tetap mendapat default aman. Prompt generasi membedakan append dari penggantian dan menolak plan placeholder. Web Classic menyimpan dokumen/fingerprint sebelum bantuan AI tanpa render gambar berulang; Save & Render masih wajib saat publikasi dan dipertahankan untuk digest yang membaca gambar. Semua guard pemilik, revision, idempotency, pembacaan ulang dan Undo tetap dipakai. Pengujian PostgreSQL lokal juga mereproduksi lalu memperbaiki inversi lock Reserve/Apply terhadap penghapusan akun, serta save ingatan/sesi lama yang dapat memulihkan referensi yang sudah dihapus: transaksi AI kini mengunci akun lebih dahulu, memeriksa pembatasan saat lock dipegang, lalu mengunci seri/episode. Backend melaporkan 38 tes repository AI terarah serta 19 tes AI/quota PostgreSQL lokal lulus; angka ini tidak dijumlahkan dengan suite yang memuat tes yang sama.

Snapshot lokal diidentifikasi dengan waktu `2026-11-21T20:31:00+07:00`, basis `c9b2226`, dan [manifest SHA-256 berkas yang direview](../scratch/qc10-fixes-20261121/reviewed-working-tree.json) ketika mode working-tree dipakai. Manifest ini tidak menyatakan seluruh working tree bersih, tidak memasukkan kredensial, serta tidak menandai perubahan i18n paralel sebagai sudah dirilis.

**Dependensi source bersama:** UX AI memakai fondasi locale lokal Web/Flutter dan predicate `User.IsRestricted` yang berbagi berkas dengan pekerjaan i18n. Karena sebagian fondasi tersebut belum dikomit terpisah, stage ini harus ditinjau sebagai snapshot working tree yang memiliki hash berkas, bukan dianggap commit AI mandiri yang aman di-cherry-pick. Manifest mencatat hash dependensi tersebut secara terpisah. [Standar bilingual](I18N_LANGUAGE_STANDARD.md) dan [plan i18n](plans/2026-11-21-bilingual-i18n-en-default-plan.md) tetap menjadi acuan pekerjaan bahasa; hasil browser AI EN/ID tidak mengklaim seluruh layar aplikasi sudah melalui audit visual. Migrasi locale `000034` juga masih lokal dan tidak mengubah fakta bahwa produksi rilis 5 baru diverifikasi sampai `000032`.

Implementasi: [Google client](../frontend/lib/core/services/google_auth_client.dart), [AuthProvider](../frontend/lib/core/services/auth_provider.dart), [Settings](../frontend/lib/features/shared/screens/settings_screen.dart), [Web consent](../web_app/app/register/page.tsx), [Web account deletion](../web_app/components/shared/account-deletion-form.tsx), [moderasi akun](../backend_golang/services/account_moderation.go), [predicate publik](../backend_golang/pkg/accountstate/visibility.go), [Admin pengguna](../web_admin/app/dashboard/users/page.tsx), [Admin laporan](../web_admin/app/dashboard/reports/page.tsx), dan [migrasi lokal 000033](../backend_golang/migrations/000033_account_moderation_visibility.up.sql).

### Kronologi dan bukti rilis QC-10

Putaran pertama pada rilis `2026.11.21.3` menemukan perbedaan presisi timestamp Go dan PostgreSQL saat deadline Pro dibaca ulang. Commit `6893695` menormalkan waktu pembuatan kedua jalur QRIS ke UTC microsecond dan dirilis sebagai `2026.11.21.4`. Putaran kedua masih mencatat inline `invalid_output`, sementara diskusi, digest, countdown dan refund kuota berhasil. Kedua hasil gagal dipertahankan.

Probe cerita sintetis terpisah menemukan satu provider mencapai batas keluaran 6.000 token, sedangkan provider lain menghasilkan adegan yang lolos parser dan compiler. Tidak ada respons mentah dari kegagalan live lama, sehingga penyebab spesifiknya tidak ditebak. Commit `377a118` memperbaiki pelaporan `ErrIncomplete`, statistik/hasil terakhir Admin, serta fallback ke provider berbeda hanya untuk truncation terminal yang pasti. Hasil parsial tidak diterapkan. Batas percobaan, timeout dan budget tetap berlaku; satu job memakai satu reservasi kuota author, walaupun fallback dapat menambah penggunaan token upstream. Respons ambigu dan refusal tidak diulang sembarangan. Penghitung historis tidak direkayasa ulang.

Penerimaan akhir rilis 5 memakai akun QA milik pengujian ID 34: Modern array-call save/CAS/publish di bawah induk draft, duplikasi Classic terpisah, tiga job AI nyata (diskusi, digest, inline), deadline top-up/Pro dan read-back, serta pencabutan sesi setelah anonimisasi. Tidak ada pembayaran, approve order, publikasi seri induk atau perubahan pool. Seri/episode privat serta order pending tersimpan sebagai audit. Akun QA putaran pertama ID 31 dan kedua ID 32 juga dianonimkan; histori finansial dan revenue QC tidak dipalsukan atau dibersihkan massal.

Bukti rilis: [deploy server](../scratch/qc10-fixes-20261121/server-deploy.json), [API akhir 60/60](../scratch/qc10-fixes-20261121/live-acceptance.json), [putaran pertama](../scratch/qc10-fixes-20261121/live-acceptance-round1.json), [putaran kedua](../scratch/qc10-fixes-20261121/live-acceptance-round2.json), [smoke 15/15](../scratch/qc10-fixes-20261121/public-smoke.json), [postcheck akun 34](../scratch/qc10-fixes-20261121/server-postcheck.json), [probe batas keluaran](../scratch/qc10-fixes-20261121/inline-output-limit-result.log), [probe inline valid](../scratch/qc10-fixes-20261121/inline-wire-result.log), [tes perbaikan AI](../scratch/qc10-fixes-20261121/inline-final-tests.json), serta [metadata APK/AAB lama](../scratch/qc10-fixes-20261121/release-verification.json).

Bukti lokal baru: [consent Web](../scratch/qc10-fixes-20261121/registration-consent-browser.json), [Admin moderasi](../scratch/qc10-fixes-20261121/moderation-admin-browser.json), [browser AI EN/ID dan pratinjau lengkap](../scratch/qc10-fixes-20261121/ai-web-ux/browser-results.json), [workspace Classic save native dan render](../scratch/qc10-fixes-20261121/ai-web-ux/classic-native-browser.json), [audit konfigurasi Android sebelum fix login](../scratch/qc10-fixes-20261121/google-android-config-audit-before-login-fix.json), [handoff Flutter](../.tasks/qc10-mobile-auth-consent-delete-handoff.md), dan [handoff Web/Admin](../.tasks/qc10-auth-web-admin-handoff.md). Seluruh aksi moderasi dan AI pada bukti browser baru adalah fixture lokal; tidak ada request provider, laporan atau ban pelanggan yang dikirim.

Hasil source yang dibekukan: [rekap verifikasi akhir lintas stack](../scratch/qc10-fixes-20261121/held-stage-final-verification.json), [Go/vet/PostgreSQL lokal](../scratch/qc10-fixes-20261121/held-source-tests.json), [log Go](../.tasks/qc10-held-go-tests.log), [log PostgreSQL 50 tes](../.tasks/qc10-held-owned-postgres.log), [Flutter penuh dan hash seluruh source Dart](../scratch/qc10-fixes-20261121/ai-final-flutter-checks.json), [log Flutter penuh](../scratch/qc10-fixes-20261121/ai-final-flutter-tests.log), [Web/Admin dan TypeScript](../scratch/qc10-fixes-20261121/ai-final-web-checks.json), [log Web](../scratch/qc10-fixes-20261121/ai-final-web-tests.log), dan [log Admin](../scratch/qc10-fixes-20261121/ai-final-admin-tests.log). Analyzer Flutter akhir mencatat `No issues found!` pada rekap verifikasi. Tes PostgreSQL tersebut memakai database milik pengujian di loopback, bukan perubahan migrasi atau data produksi. Tidak ada build APK/AAB, build image, deploy, request provider live, atau perubahan migrasi live pada stage verifikasi ini.

Batas terbuka: tidak ada perangkat ADB, sehingga login Google/FCM fisik dan scan QRIS nyata belum terverifikasi. Play Console/App Signing, mailbox/MX/Access dan kebijakan storage langsung tetap mengikuti runbook. Bitmap Classic lama yang sudah terpotong perlu Simpan & Render ulang dari draft oleh pemilik. Pemeriksaan source/fixture bukan klaim bebas bug untuk setiap perangkat, provider atau data lama.

## Jejak commit untuk audit kode

| Commit | Perubahan |
| --- | --- |
| `77ca294` | Integrasi Studio Classic/Modern, Reader, seri, Free/Pro, QRIS manual, slot tautan eksternal, dan moderasi. |
| `96525d1` | Handoff Studio, riset dan matriks kemampuan, serta bukti QC awal. |
| `e09f25b` | Model, endpoint, job, memori, compiler, kuota, dan pengaturan AI. |
| `6f3c99a` | UI penulisan AI di Web dan Flutter. |
| `3a3d970` | Riset arsitektur AI, handoff, dan cara menjalankan. |
| `127471e` | Pemulihan request AI dan ketepatan konteks sumber. |
| `b0a19cb` | Pemulihan, review proposal, dan tampilan Studio di mobile. |
| `11fcf9a` | Bukti review alur, kode, dan UI AI Studio. |
| `3000307` | Routing provider dan key terenkripsi dari konfigurasi Admin. |
| `2f37fea` | Panel CRUD provider dan key dengan secret write-only. |
| `6710a08` | Handoff routing, kontrol keamanan, pemasangan, dan bukti. |
| `6b1af0d` | Format provider tambahan dan kesehatan routing yang terlihat di Admin. |
| `5ad9216` | Runbook rilis dan cara impor provider melalui paket terenkripsi. |
| `5809042` | Parsing Profile, Google mobile, Firebase push, prompt inline AI, serta cache privat proxy. |
| `ae688cb` | Ketahanan layar, state per akun dan role, preferensi, dan metadata Library. |
| `be61142` | Override Firebase, bukti pemeriksaan live, dan handoff mobile. |
| `cd19014` | Policy Next.js agar respons privat mempertahankan `no-store, private`. |
| `c6823a3` | Bukti rilis API/Web dan konfigurasi Google/Firebase. |
| `716e363` | Perbaikan tema, kontras, dan tata letak kedua Studio serta regresi browser dan widget. |
| `f3d29ef` | Bukti rilis Web `2026.11.21.1` dan artefak APK `1.0.1+2`. |
| `b57f30a`, `a4f626f`, `8a996d5`, `49531cb`, `51dbfe8` | Hardening akun/sesi, media, Web dan Android. |
| `d24a461` | Validasi kontrak output AI, availability dan refund kuota gagal. |
| `342e1ba` | Perbaikan Classic/Modern lintas klien dan regresi Studio/Reader. |
| `1d4857d` | Deadline QRIS, gate Author, sesi Admin dan penghitung episode. |
| `6893695` | Presisi timestamp order pada insert dan read-back PostgreSQL. |
| `377a118` | Rilis 5: fallback truncation terminal, pesan author serta statistik/hasil terakhir Admin. |
| `c9b2226` | Lokal: feedback dan guard Google, consent, serta lifecycle dialog penghapusan Flutter; belum ada APK baru. |
| `working-tree 2026-11-21T20:31:00+07:00` | Lokal: backend/Web/Admin untuk consent, erasure karya dan moderasi sementara; belum deploy. |

```sh
git log --reverse --oneline 3034454..f3d29ef
git diff --name-status 3034454..f3d29ef
git show --stat 716e363
```

Catatan pada dokumen bertanggal lebih awal tetap berfungsi sebagai bukti saat pengujian dilakukan. Gunakan tabel rilis di halaman ini dan rujukan buktinya untuk melihat stage akhir batch. [Indeks dokumentasi](README.md)
