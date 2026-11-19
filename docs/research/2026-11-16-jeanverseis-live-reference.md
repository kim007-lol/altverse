# Jeanverseis Modern Studio: riset alur aktif dan adaptasi Altverse

Tanggal pemeriksaan: 16 November 2026, WIB.
Tahap: riset referensi dan desain integrasi. Bukan laporan implementasi selesai.

## Metode dan batas bukti

- Cookie yang diberikan user diperiksa hanya ke origin au.jeanverseis.com pada GET /api/auth/get-session. HTTP 200 dengan session dan user aktif. Expiry yang dilaporkan server: 23 November 2026 17:21:25 WIB. Tidak ada nilai cookie/token, identitas akun, atau isi cerita privat disimpan dalam laporan.
- GET /studio dengan sesi itu mengembalikan HTTP 200 dan payload halaman studio. Aset JavaScript yang direferensikan halaman dibaca untuk menemukan kontrol author dan bentuk interaksinya.
- Panduan publik resmi /guide dan tujuh screenshot panduannya diambil langsung. Screenshot adalah ilustrasi resmi, bukan hasil pengoperasian editor oleh audit ini.
- Provider computer-use tidak menyediakan browser atau aplikasi pada sesi ini. Tidak ada klaim sudah mengklik seluruh wizard, menguji touch/keyboard, membuat karya, menyimpan workspace, membeli plan, atau mempublikasikan ke Jeanverseis.
- Tidak perlu menebak expiry berdasarkan umur recon lama. Hasil pemeriksaan sesi langsung lebih kuat daripada dugaan cookie kedaluwarsa.

## Sumber primer dan bukti lokal

| Bukti | Sumber | Penggunaan |
| --- | --- | --- |
| Panduan resmi | https://au.jeanverseis.com/guide | Alur create, setup, write, apps, preview, save/publish, recovery |
| Halaman studio terautentikasi | https://au.jeanverseis.com/studio | Mengonfirmasi sesi dapat mengakses entry studio |
| Bundle editor yang dirujuk halaman | https://au.jeanverseis.com/_next/static/chunks/7836-0179512a583fedbd.js | Kontrol adegan, pilihan, tujuan, ending, homescreen, library |
| Bundle UI/terjemahan | https://au.jeanverseis.com/_next/static/chunks/1542-eecb0933499c0cbe.js | Kosakata navigasi dan kontrol |
| Screenshot resmi | reference-images/jeanverseis/ | 7 PNG dengan URL asal dan SHA-256 pada provenance.json |

Build ID yang teramati pada payload halaman: SIs_IbZGIA_6ZaBr4i1X2. Nama chunk dapat berubah pada deployment berikutnya. Respons session mentah dan payload workspace tidak disimpan.

## Alur author yang perlu dicocokkan

Panduan resmi membagi perjalanan menjadi tujuh aktivitas. Author membuat cerita kosong atau memakai contoh, mengatur identitas HP dan kode buka, menulis percakapan beserta pilihan/ending, mengisi aplikasi pendukung, mencoba semua jalur, menyimpan dan menerbitkan, lalu memulihkan pekerjaan jika sinkronisasi gagal.

Pembedaan pentingnya: percakapan cerita utama dan riwayat obrolan aplikasi memiliki tujuan berbeda. Penulis menghubungkan adegan melalui tujuan eksplisit. Pratinjau membantu memeriksa jalur, petunjuk, dan media. Simpan draft dan terbitkan versi untuk reader merupakan dua tindakan terpisah. Perubahan setelah publikasi memerlukan tindakan update publikasi. Kontrol recovery mempertahankan pekerjaan saat konflik atau gangguan koneksi.

## Struktur interaksi yang teramati

### Library dan pembuatan cerita

- Bundle memuat pencarian/filter draft, published, dan sample, pengurutan, duplicate, dan create continuation.
- Screenshot create-story menunjukkan satu input judul, pilihan mulai kosong atau contoh, dan satu aksi membuat cerita. Metadata lanjutan tidak dipaksakan menjadi form awal panjang.
- Adaptasi Altverse: library utama tetap Serial -> Episode. Continuation menjadi episode berikutnya dalam serial yang sama; profil karakter dapat dipakai ulang. Jangan menjadikan setiap episode proyek serial baru.
- Playground harus memiliki handoff identitas draft yang jelas. Login berulang tidak boleh membuat episode/slide ganda.

### Story settings, karakter, dan ponsel

- Screenshot phone-settings memperlihatkan kontrol kode dan clue, bingkai, tampilan terang/gelap, nama perangkat, judul browser, waktu cerita, dan personalisasi nama reader.
- Pengaturan tanggal/pemilik/home screen dan pengaturan lanjutan dikelompokkan dalam bagian yang dapat dibuka. Ini mengurangi panjang form utama.
- Bundle editor memberi tiga penempatan aplikasi: home, dock, hidden, dengan kontrol urutan. Menyembunyikan ikon tidak berarti menghapus konten aplikasinya.
- Adaptasi Altverse: simpan default serial dan konfigurasi HP per episode secara jelas agar episode yang berganti POV tidak mengubah episode terdahulu. Kontrol UI harus menyatakan lingkup perubahan sebelum author menyimpan.

### Menulis adegan dan jalur

- Screenshot write-story menunjukkan navigator Scenes/Flow map, adegan aktif, pengaturan scene, percakapan, suasana, dan tujuan berikutnya.
- Bubble memiliki pengirim, isi, waktu, dan opsi pesan. Penambahan pesan dipisahkan dari penambahan scene.
- Bundle aktif menawarkan jenis scene linear, choice, photo, call, x, note, instagram, dan mail. Ini lebih baru daripada asumsi referensi lama yang hanya memuat choice/call/photo.
- Pilihan reader memiliki teks balasan, daftar respons karakter, tujuan setelah balasan, dan pengaruh ending. Satu scene dapat memuat beberapa pesan sebelum pilihan.
- Reorder alur linear dan perubahan tujuan cabang adalah dua operasi berbeda. Memindahkan kartu visual harus menjaga hubungan jalur.
- Ending mempunyai tujuan/presentasi tersendiri. Jangan memaksa semua akhir menjadi satu layar hitam jika kontrak karya menentukan berakhir di percakapan atau aplikasi tertentu.
- Adaptasi Altverse: scene ID stabil, message ID stabil, next/choice target eksplisit, serta satu representasi kanonik untuk editor, penyimpanan, preview, dan reader.

### Isi aplikasi yang bisa dijelajahi

- Screenshot app-content menampilkan kartu aplikasi dengan jumlah konten, aksi edit, dan toggle tampil di HP; chat kedua memiliki area konfigurasi sendiri.
- Penyusunan isi aplikasi harus tersedia sebagai editor nyata. Katalog nama/ikon saja belum memberi kemampuan author mengisi cerita.
- Gallery, wallpaper, chat history, notes, feed sosial, audio dan aplikasi lainnya memerlukan relasi aset serta karakter yang konsisten.
- Adaptasi Altverse: tampilkan kemampuan yang benar-benar didukung reader. Setiap aplikasi harus memiliki status dukungan yang dapat diuji di Go, Flutter, dan Web, dengan pelestarian data saat dibuka platform lain.

### Preview, simpan, publikasi, recovery

- Gunakan scene preview dan full reader preview sebagai dua tindakan yang mudah ditemukan.
- Author harus bisa menguji semua pilihan, pemicu telepon/media, dan ending tanpa mengubah progres reader nyata.
- Status draft lokal, sinkron ke server, siap diterbitkan, dan versi reader harus dapat dibedakan.
- Adaptasi yang direkomendasikan: snapshot publikasi per episode. Reader memakai revisi yang diterbitkan; penyuntingan draft tidak langsung mengganti cerita yang sedang dimainkan.
- Saat konflik, sediakan pemulihan yang menjaga kedua versi sebelum menimpa. Jangan menghapus draft lokal hanya karena server punya isi lama.

## Hubungan dengan audit source code Altverse

Lihat 2026-11-16-modern-studio-code-audit.md untuk lokasi file/baris. Beberapa temuan penting yang sudah dilaporkan auditor:

1. Kedua studio aktif membaca checkpoint dan membangun ulang payload lama; flow v2 dapat hilang saat disimpan.
2. Widget modular device/home/flow belum terpasang di layar author aktif.
3. app_status yang ditulis UI dapat hilang dalam normalisasi/proyeksi Go.
4. Konfigurasi HP ditulis pada serial, sehingga lingkup edit berbeda dari harapan ganti HP/POV per episode.
5. Dukungan skema/renderer tidak berarti seluruh fitur dapat dibuat atau diedit lewat UI.
6. Klaim lama bahwa Web tidak menarik progres server sudah tidak tepat untuk working tree yang diaudit: fallback GET saat state lokal kosong telah ditemukan. Jangan mengerjakan ulang hanya karena dokumen lama mengatakannya belum ada.

## Kontrak adaptasi tiga teknologi

| Lapisan | Tanggung jawab | Bukti selesai |
| --- | --- | --- |
| Go | Dokumen kanonik, validasi referensi scene/karakter/aset, versi, penyimpanan, draft/published snapshot dan proyeksi reader | Fixture kompleks melewati save/read tanpa kehilangan field; jalur invalid ditolak dengan lokasi masalah |
| Flutter | UI langkah author, editor scene/message/choice/apps, pemulihan draft, virtual iPhone, reader/Test Rig | Fixture dari Web dapat diedit dan disimpan; pilihan dan media menghasilkan kejadian yang sama |
| Next.js | Perilaku editor setara dengan adaptasi touch/desktop, preview dan hasil publikasi yang sama | Fixture dari Flutter dapat diedit dan dipublikasikan tanpa kehilangan data |
| contracts | Skema, capability matrix dan fixture lintas runtime | Semua runtime menguji fixture yang sama, termasuk field opsional dan versi lama |

Aturan pelestarian: perubahan kecil pada nama perangkat tidak boleh menghapus graph, isi aplikasi, lampiran pesan, ending, atau field yang belum memiliki kontrol edit. Normalizer harus menaikkan format secara eksplisit dan menjaga semantik, bukan membangun dokumen baru dari subset field yang kebetulan terlihat.

## Keputusan UI yang diminta owner

- Alur, pengelompokan kontrol, dan kemudahan menyusun cerita mengacu Jeanverseis aktif.
- Virtual phone mengikuti referensi iPhone/iOS terbaru yang diverifikasi, dengan kedalaman bingkai, material, ikon, gesture dan transisi realistis. Rincian ada pada 2026-11-16-ios-phone-visual-reference.md.
- Web dan Flutter memakai token visual serta fixture yang sama, dengan pola input disesuaikan ukuran layar.
- Branding Altverse, serial/episode, reader, akun, dan Author Pro tetap menjadi sistem produk sendiri.

## Penerimaan akhir yang harus dibuktikan

Buat cerita dengan 2 episode berbeda HP, 3 karakter, 2 percakapan eksploratif, satu chat utama multi-pesan, 2 pilihan yang menuju jalur berbeda, panggilan, foto, clue aplikasi, dan 2 ending. Simpan di Web, buka dan edit di Flutter, buka lagi di Web, jalankan seluruh jalur pada kedua reader. Publikasikan versi pertama, ubah draft, pastikan reader tetap memakai versi pertama sampai update publikasi. Bandingkan pratinjau dan reader serta pemulihan setelah aplikasi ditutup. Uji pada browser/perangkat nyata sebelum menyatakan paritas perilaku dan visual selesai.
