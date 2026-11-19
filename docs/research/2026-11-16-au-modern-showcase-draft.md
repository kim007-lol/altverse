# Arsip Hujan, 23:17 - draf showcase AU Modern

Status: DRAF LOKAL, belum diunggah, belum diuji, belum diterbitkan. Seluruh tokoh, percakapan, tempat, dan akun di bawah ini orisinal dan fiktif. Dokumen ini menyatakan isi cerita dan perilaku yang ingin diuji, bukan JSON/schema runtime atau klaim bahwa semua fitur sudah didukung.

Premis: Atap Ruang Sela bocor pada malam terakhir sebelum ruang musik komunitas itu ditutup. Laras dan Raka mencari rekaman pertama Mira. Mereka harus memilih siapa yang berhak mendengarnya sebelum baterai alat pemindah habis. Jam 23:17 adalah waktu rekaman dimulai, bukan kode transaksi.

## Konteks, tokoh, dan dua HP

| ID | Tokoh dewasa | Peran dan identitas fiktif |
| --- | --- | --- |
| C-LARAS | Laras, 26 | Pengelola arsip; pemilik HP Episode 1; akun sosial @laras.arsip. |
| C-RAKA | Raka, 27 | Fotografer, teman Laras; pemilik HP Episode 2; akun @raka.jendela. |
| C-NAYA | Naya, 28 | Perawat rekaman; kontak email naya@ruangsela.invalid. |
| C-BIMA | Bima, 30 | Penjaga ruang komunitas; mengenal dua pintu masuk. |
| C-MIRA | Mira, 27 | Pemilik suara dalam rekaman; menentukan izin penggunaan karyanya. |

Tanggal cerita: 16 November 2026 di Kota Nara, tempat rekaan. Episode 1 memakai HP Laras, pukul 23:17, baterai 24%, hujan, wallpaper IMG-01. Episode 2 memakai HP Raka, pukul 23:26, baterai 12%, wallpaper IMG-02. Nama perangkat dan avatar berubah sesuai POV; pengirim diri sendiri selalu pemilik HP aktif. Kedua HP memiliki lima kontak di atas, termasuk profil diri, tanpa nomor telepon sungguhan.

POV per episode adalah target uji. Jika konfigurasi HP runtime masih per seri, kelak gunakan dua fixture/seri uji terpisah atau dukungan override yang disepakati; jangan mengganti konfigurasi Episode 1 diam-diam. Alur Episode 2 tidak bergantung pada transfer state lintas episode yang belum dibuktikan.

## Episode 1: Lampu di Dalam Lemari

Urutan teks dalam satu baris mengikuti nomor L01, L02, dan seterusnya. Setiap kiriman adalah bubble terpisah. Aksi baca, ketik, kirim, pilih foto, dan jawab panggilan adalah aksi dalam HP cerita.

| Scene ID | Jenis dan teks asli | Selesai menuju |
| --- | --- | --- |
| E1-S00 | Lockscreen. Notifikasi Raka: "Laras, kamu masih di luar?" Petunjuk PIN: "Empat angka pada judul kaset terakhir." Judul kaset 23:17 terlihat pada wallpaper; PIN latihan 2317. | E1-S01 setelah PIN benar. |
| E1-S01 | Chat Raka. L01 Raka: "Lampu ruang rekaman masih menyala." L02 Laras: "Aku di halte. Hujannya belum turun pelan." L03 Raka: "Atap dekat lemari mulai bocor." L04 Laras: "Kaset Mira ada di rak mana?" L05 Raka: "Rak bawah. Kotaknya kosong." L06 Laras: "Tunggu aku. Jangan pindahkan labelnya dulu." L07 Raka: "Bima punya kunci cadangan." L08 Laras: "Aku masuk lewat mana?" Sebelum L05, tampilkan indikator mengetik; draf Raka "Aku sudah terlambat" diketik lalu dihapus tanpa terkirim. | E1-S02. |
| E1-S02 | Pilihan balasan Laras: A "Aku lewat pintu depan." B "Aku lewat lorong samping." | A -> E1-S03A; B -> E1-S03B. |
| E1-S03A | Chat Bima. L01 Laras: "Aku di pintu depan." L02 Bima: "Tarik pegangan kirinya. Yang kanan macet." L03 Laras: "Sudah masuk. Aku menunggu Raka di meja resepsionis." | E1-S04. |
| E1-S03B | Grup "Jaga Ruang Sela" dengan Laras, Raka, Bima. L01 Laras: "Aku lewat lorong samping." L02 Bima: "Lantainya basah. Tunggu aku di bangku biru." L03 Raka: "Aku jemput dari dalam." L04 Laras: "Aku lihat lampu senter kalian." | E1-S04. |
| E1-S04 | Gerbang kirim foto. Raka: "Foto label di pintu lemari. Bukan wajah orang di dalam." Galeri menawarkan IMG-03 dan IMG-04. Memilih IMG-03 menampilkan pratinjau lalu tombol Kirim; IMG-04 menghasilkan balasan "Itu jendelanya. Labelnya ada di pintu lemari." Membatalkan tetap di pemilih. | E1-S05 hanya setelah IMG-03 dikirim. |
| E1-S05 | Panggilan audio masuk Raka, AUD-01. Naskah: "Aku menemukan amplop di bawah alat pemutar. Ada namamu. Tunggu, aku bacakan: untuk orang yang masih menyalakan lampu." Jika Ditolak, Raka mengirim naskah yang sama sebagai pesan bertanda pesan pengganti. | E1-S06 untuk kedua jalur. |
| E1-S06 | Email diterima dari Naya, subjek "Sebelum arsip dipindahkan". Isi: "Laras, salinan itu milik Mira. Jangan unggah sebelum dia memberi izin. Kata pembuka catatan ada pada benda yang memantulkan lampu di foto lorong: JENDELA. Aku menunggu kabar kalian." | E1-S07 setelah email dibuka. |
| E1-S07 | Tulis Note "Daftar yang kubawa". Contoh isi yang boleh disalin atau diganti: "Kunci dari Bima. Amplop untuk Mira. Pertanyaan yang belum sempat kami jawab." Simpan minimal satu karakter; teks masukan pembaca tetap menjadi isi note. | E1-S08. |
| E1-S08 | Buka note terkunci "Lampu jendela" dengan kata JENDELA, abaikan besar-kecil huruf. Isi terbuka: "Mira menitipkan salinan pertama kepada Raka. Label 23:17 menandai latihan ketika kami lupa pulang. Sebelum membagikannya, tanyakan lagi kepadanya." Kata salah menampilkan "Kata pembuka belum cocok" tanpa menghapus note atau input. | E1-S09. |
| E1-S09 | Instagram fiktif @naya.suara, IMG-05, caption: "Kotak kosong belum tentu kehilangan. Kadang seseorang sedang menjaganya." Dua komentar: Bima "Lampunya masih hidup." Mira "Aku bisa dihubungi malam ini." Membuka profil menampilkan bio dan grid, lalu kembali ke postingan ini. | E1-S10 setelah pembaca kembali/lanjut. |
| E1-S10 | Chat Raka. L01 Raka: "Salinannya ada di tasku." L02 Laras: "Kenapa kamu tidak bilang dari tadi?" L03 Raka: "Karena ada satu bagian yang cuma boleh Mira jelaskan." L04 Laras: "Hubungi dia. Aku tunggu di sini." Kartu akhir episode: "23:26. Layar Raka bergetar." | Selesai Episode 1; tombol menuju Episode 2. |

## Episode 2: Bagian yang Tidak Kami Putar

Episode ini mulai dari kondisi bersama: Laras sudah berada di Ruang Sela, Raka membawa salinan, dan izin publikasi belum diberikan. Perbedaan rute masuk Episode 1 tidak mengubah premis ini.

| Scene ID | Jenis dan teks asli | Selesai menuju |
| --- | --- | --- |
| E2-S00 | HP Raka, lockscreen 23:26. Petunjuk: "Empat digit waktu pada kartu arsip." PIN latihan 2317. Notifikasi Mira: "Aku bisa bicara sekarang." | E2-S01. |
| E2-S01 | Chat Laras. L01 Laras: "Aku sudah menaruh amplop di meja." L02 Raka: "Tulisannya masih bisa dibaca?" L03 Laras: "Bisa. Ada noda kopi di sudutnya." L04 Raka: "Kopi malam pertama kita merekam." L05 Laras: "Mira menunggu teleponmu." L06 Raka: "Aku takut dia meminta semuanya dihapus." L07 Laras: "Tanyakan dulu." L08 Raka: "Baik. Aku dengarkan sampai selesai." | E2-S02. |
| E2-S02 | Panggilan video Mira, VID-01. Naskah: "Rekaman itu boleh kalian dengar. Bagian terakhir merekam ibuku menyebut namaku. Aku ingin bagian itu tetap di antara kita. Kalau perlu cuplikan publik, tanyakan bagian mana sebelum menekan kirim." Terima memutar media jika kelak tersedia; Tolak membuka pesan transkrip dari Mira. | E2-S03 untuk kedua jalur. |
| E2-S03 | Email masuk Naya, subjek "Pemindahan salinan". Isi: "Alatnya masih punya satu kesempatan memindah. Kabari aku: salinan privat, cuplikan berizin, atau hentikan pemindahan." Aksi kirim email dari raka@ruangsela.invalid ke naya@ruangsela.invalid, subjek "Kami bersama Mira", isi awal "Laras sudah di sini. Kami memilih bersama." Pembaca boleh menyunting, lalu kirim ke kotak Terkirim simulasi. | E2-S04 setelah kirim lokal berhasil. |
| E2-S04 | Pilihan keputusan Raka: A "Minta izin untuk cuplikan publik." B "Simpan salinannya untuk kami." C "Hentikan pemindahan. Bawa semua orang keluar." | A -> E2-S05A; B -> E2-S05B; C -> E2-S05C. |
| E2-S05A | Chat Mira. L01 Raka: "Boleh unggah dua belas detik bunyi hujan pembuka? Tanpa suara orang." L02 Mira: "Boleh dua belas detik pembuka itu. Jangan sertakan bagian lain." L03 Raka: "Caption-nya akan menyebut izinmu. Aku kirim pratinjaunya dulu." L04 Mira: "Pratinjau itu sesuai. Silakan." | E2-S06A. |
| E2-S06A | Tulis post X fiktif @raka.jendela dengan IMG-06. Teks: "Dua belas detik hujan dari Ruang Sela. Cuplikan pembuka ini dibagikan dengan izin Mira. Suara pribadi tetap kami simpan. #ArsipHujan #CeritaFiksi" Pratinjau mendahului kirim; Batal kembali ke komposer. Post hanya masuk feed simulasi setelah Kirim. | E2-END-A. |
| E2-S05B | Note Raka "Untuk yang ada di ruangan ini": "Kami memindahkan rekaman lengkap ke arsip privat. Tidak semua yang selamat harus diperdengarkan kepada semua orang." Email Naya: "Salinan privat sudah diterima dalam cerita. Daftar akses: Mira, Laras, Raka. Tidak ada tautan publik." | E2-END-B. |
| E2-S05C | Chat grup. L01 Raka: "Hentikan pemindahan. Kita keluar bersama." L02 Bima: "Aku membawa buku dan amplopnya." L03 Laras: "Nama lagu masih tertulis di sini." L04 Mira: "Kalau rekamannya hilang, aku masih ingat nadanya." Tidak ada tindakan teknis listrik yang harus ditiru pembaca. | E2-END-C. |
| E2-END-A | Akhir "Jendela Menyala". "Di luar, hujan terdengar lagi dari layar-layar kecil. Dua belas detik. Sisanya tinggal bersama orang yang berhak menyimpannya." Feed X berisi satu post berizin; arsip pribadi tidak tampil. | Terminal; Baca Ulang / Daftar Episode. |
| E2-END-B | Akhir "Ruang yang Kami Jaga". "Laras menutup kotak. Raka menuliskan lima nama di sampulnya. Untuk pertama kalinya malam itu, tidak ada yang perlu mereka kirim kepada dunia." Note privat dan email tersedia; feed publik tidak bertambah. | Terminal; Baca Ulang / Daftar Episode. |
| E2-END-C | Akhir "Pagi Tanpa Rekaman". "Mereka keluar membawa amplop yang mulai kering. Besok Mira akan memainkan lagu itu lagi. Kali ini, Laras berjanji datang sebelum nada pertama." Pemindahan tidak selesai; buku tetap selamat; tidak ada post atau email salinan berhasil. | Terminal; Baca Ulang / Daftar Episode. |

## Tabel cabang dan gerbang

| Cabang/gate | Pilihan atau syarat | Tujuan | Larangan perilaku |
| --- | --- | --- | --- |
| E1-S00 / E2-S00 | PIN 2317 | E1-S01 / E2-S01 | PIN salah tidak membuka HP. |
| E1-S02 | A / B | E1-S03A / E1-S03B, lalu E1-S04 | Jangan tampilkan balasan rute lain. |
| E1-S04 | IMG-03 + Kirim | E1-S05 | Foto lain, batal, atau belum ada media tidak menyelesaikan gate. |
| E1-S05 | Terima / Tolak | Audio / pesan pengganti, lalu E1-S06 | Informasi inti tidak hilang bila panggilan ditolak. |
| E1-S07 / E1-S08 | Note tersimpan / JENDELA | E1-S08 / E1-S09 | Teks pembaca tidak diganti contoh; petunjuk tidak menghilangkan kunci otomatis. |
| E2-S02 | Terima / Tolak | Video / transkrip, lalu E2-S03 | Kedua jalur menyatakan izin publik belum diberikan. |
| E2-S03 | Kirim email simulasi | E2-S04 | Jangan mengirim email internet atau membuka cabang sebelum kirim berhasil. |
| E2-S04 | A / B / C | E2-S05A / E2-S05B / E2-S05C | Cabang lain tidak ikut dieksekusi. |
| E2-S06A | Post dikirim | E2-END-A | Batal tidak menghasilkan post; ulang buka tidak menggandakan post. |
| E2-S05B / E2-S05C | Selesai baca | E2-END-B / E2-END-C | Tidak menjalankan E2-S06A. |

Rute uji lengkap: T-A = Episode 1 pintu depan + terima audio, Episode 2 terima video + publik. T-B = lorong samping + tolak audio, lalu tolak video + privat. T-C = salah PIN sekali, salah foto sekali, kata note salah sekali, lalu rute valid + keputusan keluar. Semua berakhir tanpa referensi scene yang belum didefinisikan.

## Isi aplikasi yang bisa dijelajahi

Konten awal di bawah ini tersedia sebelum ending; konten ending hanya dibuka oleh cabangnya. Ini daftar kebutuhan konten, bukan daftar aplikasi runtime yang telah terverifikasi.

| Aplikasi / objek | HP Laras | HP Raka / tujuan uji |
| --- | --- | --- |
| Home, ikon, status, notifikasi | Wallpaper IMG-01; label utama Chat, Arsip, Kamera; jam 23:17; notifikasi E1-S00. | IMG-02; label Chat, Foto, Musik; jam 23:26. Uji identitas dan susunan ikon berbeda. |
| Kontak dan profil sosial | Lima profil C-* dengan bio singkat, avatar pending AV-*; Laras menyimpan Raka sebagai "Raka - kamera". | Raka menyimpan Laras sebagai "Laras - arsip". Nomor hanya label kontak fiktif, bukan nomor nyata. |
| Riwayat chat pribadi | Riwayat kemarin: Raka "Besok kita bereskan rak terakhir." Laras "Sisakan kotak yang bertuliskan 23:17." | Mira "Aku akan menjawab kalau kamu bertanya dengan jujur." Raka "Aku akan menelepon." |
| Grup dan aplikasi chat kedua | "Jaga Ruang Sela": Bima "Kunci depan di kantong jaketku." Naya "Jangan campur label kaset." | Grup sama, POV berganti; aplikasi chat kedua memuat percakapan Naya "Emailku sudah masuk." |
| Galeri dan album | Album "Lorong": IMG-03, IMG-04; album "Dinding": IMG-05. | Album "Ruang Sela": IMG-06, IMG-07. Membuka foto tidak otomatis mengirimnya. |
| Notes | "Daftar yang kubawa" dari E1-S07; "Lampu jendela" terkunci sampai E1-S08. | "Urutan foto": "Jendela, amplop, tangan yang memegang kotak." Note ending B mengikuti cabang. |
| Instagram / X / Threads opsional | Profil @naya.suara dengan E1-S09 dan satu foto rak kosong. | @raka.jendela: bio "Memotret yang hampir terlewat." Post awal "Ruang Sela, sore sebelum hujan." E2-S06A baru muncul setelah kirim. |
| Email | Inbox E1-S06; arsip "Jadwal beres-beres": "Bertemu pukul 22:45 di Ruang Sela." | Inbox dan Terkirim E2-S03; email hasil privat hanya ending B. |
| Weather | Kota Nara, hujan, 22 C, prakiraan naratif "Hujan mereda setelah tengah malam". | Hujan ringan, 21 C. Data fiktif statis; tidak memakai lokasi pembaca. |
| Calendar | 16 November 2026, 22:45, "Bereskan Ruang Sela"; 17 November, 09:00, "Kembalikan kunci ke Bima". | 17 November, 08:30, "Temui Mira, bawa amplop". Ketuk membuka catatan acara. |
| Maps | Peta rekaan: Halte Kaca -> Ruang Sela, jalan 6 menit; pintu depan dan lorong samping diberi label. | Posisi naratif Ruang Sela. Tidak meminta GPS, alamat asli, atau navigasi nyata. |
| Clock | Alarm 07:30 "Bawa buku catatan"; world clock lokal Kota Nara. | Timer cerita "Baterai pemindah" 03:00 sebagai elemen naratif; alarm 08:00 "Jangan terlambat lagi". |
| Music | Lagu orisinal pending AUD-02 "Lampu Jendela", artis fiktif Mira; cover IMG-07. | Audio cuplikan pending AUD-03 "Hujan pembuka, 12 detik"; kontrol play/pause hanya bila aset tersedia. |
| Browser | Halaman fiktif "Ruang Sela - catatan malam terakhir": "Buku boleh dipinjam. Nama pemilik harus tetap di sampul." | Halaman "Cara merawat arsip komunitas" berisi catatan fiksi singkat; semua tautan internal simulasi. |
| Voice Memo | Memo pending AUD-04 "Hitungan rak": transkrip "Rak satu buku. Rak dua foto. Rak tiga belum selesai." | Memo pending AUD-05 "Pertanyaan untuk Mira": "Bagian mana yang ingin kamu simpan sendiri?" |
| Camera | Viewfinder ilustrasi pending IMG-08; tombol ambil menghasilkan foto simulasi IMG-03 untuk dipilih. | Viewfinder IMG-09; hasil IMG-06. Tidak mengakses kamera pembaca tanpa jalur izin terpisah. |
| Phone / panggilan | Riwayat "Bima, 22:58, 00:32"; incoming E1-S05. | Riwayat "Laras, 23:12, tak terjawab"; incoming video E2-S02. |
| Settings / Files opsional | Pengaturan tema terang/gelap, nama HP "Arsip Laras"; file teks "Daftar kotak.txt". | Nama HP "Foto Raka"; folder "Salinan privat" hanya menampilkan teks status sesuai ending. |
| Wallet / toko / video opsional | Kartu jelas bertuliskan "SIMULASI FIKSI - poin Ruang Sela: 7"; fungsi hanya membuka catatan "Tukar satu poin dengan pinjam buku". | Wishlist toko fiktif "Map arsip tahan air"; video pending VID-02 "Rak sebelum hujan". Tanpa rekening, QR pembayaran, nominal rupiah, bukti transfer, atau checkout nyata. |

## Manifest aset: semua belum dibuat

Tidak ada path, URL, file media, atau rekaman playable yang tersedia dari draf ini. Teks naskah/transkrip di dokumen sudah ditulis; berkas audiovisualnya masih pending. Gunakan placeholder berlabel di mockup, jangan menandainya selesai atau mengklaim audio/video sedang diputar.

| Asset ID | Brief produksi orisinal / transkrip | Status |
| --- | --- | --- |
| AV-LARAS, AV-RAKA, AV-NAYA, AV-BIMA, AV-MIRA | Lima ilustrasi avatar orang dewasa fiktif dengan wajah berbeda; tanpa meniru wajah orang nyata. | PENDING CREATION, kelima file belum ada. |
| IMG-01 / IMG-02 | Wallpaper Laras: jendela berhujan dan kaset berlabel 23:17; Raka: refleksi lampu pada meja kamera. | PENDING CREATION, dua file belum ada. |
| IMG-03 / IMG-04 | Foto benar: label lemari "23:17 - salinan pertama"; pengecoh: jendela tanpa label. | PENDING CREATION, dua file belum ada. |
| IMG-05 / IMG-06 / IMG-07 | Kotak kaset kosong; lampu lorong tanpa wajah untuk X; cover lagu berupa amplop dan kaca hujan. | PENDING CREATION, tiga file belum ada. |
| IMG-08 / IMG-09 | Ilustrasi viewfinder Laras/Raka yang konsisten dengan foto hasilnya. | PENDING CREATION, dua file belum ada. |
| AUD-01 | Suara Raka untuk E1-S05, sesuai naskah scene; sekitar 12-18 detik. | PENDING CREATION, audio belum ada. |
| AUD-02 / AUD-03 | Musik instrumental orisinal "Lampu Jendela", 30 detik; rekaman hujan orisinal 12 detik tanpa suara orang. | PENDING CREATION, dua audio belum ada. |
| AUD-04 / AUD-05 | Dua voice memo sesuai transkrip baris Voice Memo; tanpa suara tiruan individu nyata. | PENDING CREATION, dua audio belum ada. |
| VID-01 / VID-02 | Video Mira membaca E2-S02 dengan performer/animasi fiktif berizin; video rak kosong sebelum hujan. | PENDING CREATION, dua video belum ada. |

## Ekspektasi uji kecil dan sumber teksnya

| Test ID | Sumber asli | Hasil yang diharapkan kelak |
| --- | --- | --- |
| U01 | E1-S00, E2-S00; identitas dua HP | PIN salah bertahan di lockscreen; benar membuka HP yang tepat; POV tidak tertukar. |
| U02 | E1-S01 L01-L08 | Delapan bubble tampil berurutan dengan sender tepat; draf terhapus tidak masuk riwayat; mengetik selesai sebelum L05. |
| U03 | E1-S02 dan E1-S03A/B | Satu pilihan menghasilkan satu balasan/rute; keduanya bertemu di E1-S04. |
| U04 | E1-S04, IMG-03/04 | Foto salah memberi koreksi; batal tidak maju; foto benar terkirim satu kali setelah konfirmasi. |
| U05 | E1-S05 | Terima dan Tolak mempertahankan isi informasi dengan bentuk berbeda; tidak ada autoplay media yang belum ada. |
| U06 | E1-S07 | Simpan kosong ditolak; teks pembaca bertahan setelah keluar-masuk aplikasi dan resume. |
| U07 | E1-S06, E1-S08 | JENDELA membuka note; kata salah tidak membuka; isi tersimpan tidak terhapus. |
| U08 | E1-S09; baris profil sosial | Buka postingan/profil lalu kembali mempertahankan posisi; tidak menjalankan scene lain. |
| U09 | E2-S02 | Video/transkrip selesai sebelum E2-S03; dialog itu sendiri belum memberi izin unggahan publik. |
| U10 | E2-S03 | Email hanya tersimpan dalam simulasi; Terkirim menampilkan teks suntingan pembaca dan alamat .invalid. |
| U11 | E2-S05A, E2-S06A | Post baru tersedia setelah dialog izin dan tombol Kirim; Batal tidak membuat post. |
| U12 | E2-S04, E2-END-A/B/C | Tiga akhir berbeda dan terminal; A tidak membuat email sukses B; C tidak mengklaim salinan berhasil. |
| U13 | Tabel aplikasi; Notes/Files/feed ending | Aplikasi awal tetap bisa dijelajahi; materi ending terkunci sampai cabangnya; tidak membocorkan pilihan lain. |
| U14 | Rute T-A/T-B/T-C | Keluar-masuk pada pilihan, gate foto, dan sesudah post melanjutkan state tanpa menggandakan pesan/aksi. |
| U15 | Manifest aset | Media pending ditandai belum tersedia; mockup memakai placeholder/transkrip; uji playback menunggu berkas nyata. |
| U16 | Wallet/maps/browser/camera | Semua data tetap fiktif; tidak ada uang, kiriman internet, GPS, checkout, atau akses kamera nyata dari aksi cerita. |

Pelaksanaan berikutnya: petakan setiap kebutuhan ke kontrak Go, editor Flutter/Next.js, dan kedua reader; tandai didukung/perlu adapter/belum ada sebelum mengubah data. Buat aset, siapkan fixture terisolasi yang sah, lalu jalankan T-A/T-B/T-C. Dokumen ini belum membuktikan dukungan fitur, keberhasilan save, rendering, atau publish.
