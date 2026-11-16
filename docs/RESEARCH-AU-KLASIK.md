# RISET AU KLASIK: CARA KERJA PENULIS, TITIK SAKIT, DAN REKOMENDASI STUDIO

**Proyek:** AU Reader / Altverse

**Fokus:** Format AU Klasik (cerita vertikal berbasis blok: fake chat, fake tweet, fake Instagram, narasi)

**Tanggal riset:** 7 November 2026

**Status:** Riset produk. Tidak ada kode yang diubah dalam pekerjaan ini.

---

## 1. Ringkasan Eksekutif

- Penulis AU Klasik hari ini bekerja dengan **menjahit 4 sampai 7 aplikasi terpisah** dalam satu part: aplikasi fake chat (iFake, Twinote, MeMi, Chatsmock, Talkmaker), aplikasi fake Instagram (Funsta), alat fake tweet (Twinote, Social Maker), aplikasi tulis (Notion, Medium, Word), dan aplikasi desain (Canva, PicsArt). Semua dirangkai manual di luar platform cerita. Sumber: https://rakaminstudent.com/rekomendasi-aplikasi-untuk-alternate-universe-au/ dan https://www.kompasiana.com/authoralmostz3032/64f82321e2c0f91a26258173/6-aplikasi-yang-bisa-digunakan-untuk-membuat-au-fake-chat
- **Sumber rasa sakit paling tajam adalah revisi dan konsistensi.** Begitu satu part sudah diekspor jadi gambar dan diposting, memperbaiki salah urutan atau salah nama karakter berarti mengulang proses ekspor gambar dari awal, karena file sumber sering terpisah dari hasil akhir. Ini adalah inferensi dari alur kerja yang dilaporkan, bukan klaim yang dipetik langsung.
- Penulis sendiri mengeluh bahwa **format ini lebih sulit daripada fiksi biasa.** Penulis AU bernama Ayu (karya *2,578.0 KM*) berkata: "it was harder to write on Twitter as you can't describe everything only from Tweets, fake chats, Instagram stories." Sumber: https://www.cxomedia.id/art-and-culture/20220131165807-24-173526/alternate-universe-phenomenon-on-twitter
- Riset akademik Indonesia menegaskan perbedaan dua kanal: di **X/TikTok** cerita disampaikan lewat "potongan fake WhatsApp atau fake social media" dalam bentuk utas, sedangkan di **Wattpad** cerita hampir seluruhnya narasi prosa. Sumber: https://ojs.uajy.ac.id/index.php/latte/article/download/10465/3870
- **Karakter adalah aset paling bermasalah di seri panjang.** Penulis memakai metode *face claim* (menempelkan wajah idola nyata ke karakter fiksi). Pembaca bahkan memanggil idola dengan nama karakter AU-nya, fenomena yang disebut "latah". Ini membuat konsistensi visual dan penamaan karakter menjadi krusial lintas puluhan part. Sumber: https://ojs.uajy.ac.id/index.php/latte/article/download/10465/3870
- Sudah ada **pesaing langsung** untuk format ini: `austories.com`, arsip komunitas AU berbasis panel gambar. Ia menyimpan cerita sebagai "ordered stream of image panels", punya Creator Studio, menyimpan posisi baca otomatis, komentar per-panel, dan bookmark per-panel, tanpa iklan dan tanpa potongan. Ini tolok ukur terdekat yang harus kita lampaui. Sumber: https://www.austories.com/how-to-use-austories
- Platform mapan memberi pelajaran yang jelas dan murah ditiru: **Wattpad** punya revision history untuk memulihkan versi lama, statistik baca (termasuk "Engaged Readers" = pembaca unik dengan 5+ menit baca), komentar inline menyisip di paragraf, dan mode "Continue Reading". Sumber: https://support.wattpad.com/hc/en-us/articles/206763703-Checking-your-revision-history dan https://support.wattpad.com/hc/en-us/articles/4437003467924-Story-Statistics-FAQ
- **AO3** membuktikan kekuatan tag, peringatan konten, pseud, bookmark, dan koleksi. **Webtoon/Tapas** membuktikan format gulir vertikal adalah norma membaca, dan Canvas membuktikan penulis independen mau menerbitkan sendiri bila prosesnya ringan. Sumber: https://en.wikipedia.org/wiki/Archive_of_Our_Own dan https://en.wikipedia.org/wiki/Webtoon_(platform)
- Studio Klasik kita saat ini sudah menangani 4 jenis blok (chat, tweet, narasi, gambar), bank karakter nama+handle, penyusunan ulang drag, sisip blok, pratinjau pembaca, dan simpan/publish manual. Yang belum ada dan paling terasa: **avatar karakter yang konsisten, ekspor kembali ke gambar untuk diposting di X, autosave, dan riwayat versi.** Sumber internal: `frontend/lib/features/author/screens/classic_studio_screen.dart`, `frontend/lib/features/reader/widgets/modern_phone_player.dart`
- **Ekspor ulang ke gambar adalah fitur penentu migrasi.** Selama penulis masih perlu memposting carousel gambar di X/TikTok untuk menjangkau audiens lama, platform yang bisa mengembalikan hasil ke gambar akan memenangkan mereka. Ini inferensi strategis, bukan data terukur.

---

## 2. Bagaimana Penulis AU Klasik Bekerja Hari Ini

### 2.1 Alur kerja nyata (direkonstruksi dari sumber)

Alur yang konsisten muncul dari banyak sumber Indonesia:

1. **Tulis cerita dan alur** dulu di aplikasi tulis: Notion, Medium, Write.as, MS Word, atau Google Doc. Bahkan ada yang langsung menulis di platform cerita seperti Wattpad atau Joylada. Sumber: https://rakaminstudent.com/rekomendasi-aplikasi-untuk-alternate-universe-au/ dan https://search.yahoo.com/search?p=penulis+AU+twitter+kesulitan+aplikasi+edit+fake+chat+revisi (hasil Lemon8: Word, Wattpad, Joylada).
2. **Buat aset visual terpisah** memakai sekumpulan aplikasi:
   - Fake chat: iFake, Chatsmock, Talkmaker, MeMi Message, WhatsFun, Make It, TheFake, UpMocker. Sumber: https://x.com/writemenfess/status/1954456995341488403 (balasan dari @octanmodoru, @athalahubby, @letskyfalls) dan https://rakaminstudent.com/rekomendasi-aplikasi-untuk-alternate-universe-au/
   - Fake tweet: Twinote, Social Maker. Sumber: https://rakaminstudent.com/rekomendasi-aplikasi-untuk-alternate-universe-au/
   - Fake Instagram: Funsta. Sumber: https://rakaminstudent.com/rekomendasi-aplikasi-untuk-alternate-universe-au/
   - Fake Instagram post/story versi web: Zeoob. Sumber: https://www.liputan6.com/hot/read/5589406/cara-membuat-fake-instagram-post-dan-story-untuk-keperluan-au-praktis-dan-mudah
3. **Desain header, cover, dan kadang karakter** di Canva atau PicsArt, kadang menggambar manual di Ibis Paint X. Sumber: https://rakaminstudent.com/rekomendasi-aplikasi-untuk-alternate-universe-au/
4. **Jahit semua jadi urutan** dan posting sebagai utas (thread) di X, atau carousel gambar di TikTok/Instagram. Sumber: https://kumparan.com/tips-dan-trik/3-cara-membuat-au-di-twitter-yang-sedang-viral-21F7Tlh9yVZ dan https://ojs.uajy.ac.id/index.php/latte/article/download/10465/3870
5. **Promosi** memakai tagar dan akun basis komunitas seperti `#AUrecommendation` dan "Local AU Base". Sumber: https://journal.yp3a.org/index.php/mukasi/article/view/6199

### 2.2 Berapa banyak alat yang dijinjing

Dari kutipan balasan nyata di X, satu penulis menyebut kombinasi: **Twinote + Chatsmock + iFake + Talkmaker + Funsta + Medium + AO3**. Penulis lain menyebut **Canva + Twinote + iFake + Funsta + Story Plotter + Wattpad**. Artinya **6 sampai 7 aplikasi dalam satu alur** sebelum satu part terbit. Sumber: https://x.com/writemenfess/status/1954456995341488403

Beberapa alat juga terkunci platform: WhatsFun dan Make It hanya di App Store, Funsta hanya di Play Store, iFake butuh premium untuk fitur lengkap (mulai Rp 28.000/bulan), MeMi Pro (mulai Rp 30.000/pekan). Sumber: https://rakaminstudent.com/rekomendasi-aplikasi-untuk-alternate-universe-au/

### 2.3 Fakta penting tentang sifat format di X

- Alat andalan lama, **Social Dummy, ditarik dari App Store pada 30 Desember 2020** setelah Apple memperketat aturan aplikasi prank/messaging. Aplikasi yang sudah terpasang berhenti dapat pembaruan dan servernya berpotensi mati. Sumber: https://rigorousthemes.com/blog/best-social-dummy-alternatives/
- Ini menjelaskan keluhan berulang di komunitas: banyak panduan lama menunjuk ke alat yang sudah mati. Seorang penulis di r/FanFiction mencari alat fake tweet untuk "3+ akun" karena "many guides link to dead tools". Sumber snippet: https://www.reddit.com/r/FanFiction/comments/uv4meb/social_media_au_apps/ (halaman diblokir saat riset, klaim dari cuplikan mesin pencari).
- Format SMAU (Social Media AU) di luar negeri bertumbuh lewat utas bersarang (nested threads) seperti menu DVD, dengan polling pembaca, dan puncaknya pada *Outcast* karya @flirtaus (Januari 2018, lebih dari 500.000 pengikut, memakai polling tiap malam). Sumber: https://electricliterature.com/fans-on-twitter-are-creating-a-new-kind-of-story-youve-never-seen-before/

---

## 3. Titik Sakit yang Nyata

Diurutkan dari yang paling parah. Tanda "inferensi" berarti tidak ada kutipan langsung yang menyebutkannya, tetapi tersimpulkan kuat dari alur kerja yang terdokumentasi.

**1. Revisi berarti mengulang semuanya (paling parah).**
Setelah blok diekspor jadi gambar dan dijahit jadi carousel, memperbaiki salah urutan, salah nama, atau salah avatar memaksa penulis membuka ulang aplikasi fake chat, mengatur ulang, mengekspor ulang, dan menyusun ulang seluruh gambar. Tidak ada hubungan otomatis antara file sumber dan hasil posting. Sumber tidak langsung: alur kerja terfragmentasi di https://x.com/writemenfess/status/1954456995341488403 ; ini inferensi untuk bagian dampak revisinya.

**2. Konsistensi avatar dan nama karakter lintas puluhan part.**
Karakter dibangun dengan *face claim*: wajah idola nyata ditempel ke nama karakter fiksi. Pembaca "hanya membaca AU yang memakai face claim idola yang mereka sukai", dan avatar menentukan apakah pembaca mau masuk atau tidak. Menjaga wajah, nama, warna gelembung POV, dan gaya mengetik tetap konsisten selama 40 part adalah beban manual besar. Sumber: https://ojs.uajy.ac.id/index.php/latte/article/download/10465/3870

**3. Menjahit 6-7 alat dan berpindah app store.**
Tidak ada satu pun lingkungan tempat menulis dan merender visual hidup bersama. Sebagian alat hanya iOS, sebagian hanya Android, sehingga kolaborator dengan perangkat berbeda tidak bisa berbagi alur yang sama. Sumber: https://rakaminstudent.com/rekomendasi-aplikasi-untuk-alternate-universe-au/

**4. Tidak ada pratinjau sebagai pembaca sebelum posting.**
Penulis baru tahu hasilnya terlihat benar atau tidak setelah diposting ke X. Kesalahan urutan baru ditemukan saat pembaca mengeluh. Sumber tidak langsung: tidak ada sumber yang menyebut alat pratinjau; ini konsisten dengan seluruh alur kerja yang dijelaskan. Inferensi.

**5. Alat mati dan hilangnya sumber.**
Social Dummy tutup tanpa peringatan, sehingga banyak tutorial menunjuk ke alat mati. Ketika developer menghentikan server, pengguna kehilangan kemampuan membuka file sumber. Sumber: https://rigorousthemes.com/blog/best-social-dummy-alternatives/ dan https://www.reddit.com/r/FanFiction/comments/uv4meb/social_media_au_apps/

**6. Kehilangan draf.**
Pelajaran dari Wattpad: kehilangan draf adalah masalah nyata dan berulang, sampai ada bagian bantuan khusus "Data Loss" berisi "Lost text from your story draft?" dan "Checking your revision history". Sumber: https://support.wattpad.com/hc/en-us/categories/115001245386-Writing

**7. Urutan part kacau.**
Wattpad sendiri mengakui masalah "story parts appearing out of order in the table of contents" dan "story parts appearing duplicated". Masalah pengurutan bukan hal sepele bahkan di platform besar. Sumber: https://support.wattpad.com/hc/en-us/categories/115001245386-Writing

**8. Beban komunikasi ke pembaca.**
Penulis harus aktif menjawab reply, quote tweet, dan polling untuk menjaga komunitas. Interaksi ini juga memengaruhi alur cerita karena pembaca memberi masukan. Ini menambah beban kerja di luar menulis. Sumber: https://repository.mercubuana.ac.id/95008/1/01%20COVER.pdf

**9. Keterbatasan format itu sendiri.**
Menulis tanpa narasi panjang disebut sebagai "konstriksi". Sebuah utas r/FanFiction berjudul "What are your thoughts on Social Media AUs?" menyebut penulis "have a harder time making SocMed AUs ... because of all the constrictions", dan adegan dialog-saja "really difficult". Sumber snippet: https://www.reddit.com/r/FanFiction/comments/18ealrs/what_are_your_thoughts_on_social_media_aus/ (dari cuplikan mesin pencari; halaman diblokir).

---

## 4. Anatomi Cerita AU Klasik

Ini inventaris tipe blok yang benar-benar dipakai di lapangan. Sumber utama: https://ojs.uajy.ac.id/index.php/latte/article/download/10465/3870 ; https://www.kompasiana.com/tutihandayani5360/66738206ed641539ac3cfe1c/nulis-au-otodidak-tips-dan-trik-menulis-alternate-universe-agar-gen-z-tertarik-membaca ; https://repository.mercubuana.ac.id/95008/1/01%20COVER.pdf ; https://www.austories.com/how-to-use-austories ; dan implementasi kita saat ini.

| Blok | Deskripsi riil | Sudah ada di Studio kita? |
|---|---|---|
| **Bubble chat** | Inti format. Dua POV dengan warna berbeda (contoh: pink dan hitam) sebagai pemisah pandangan. Kutipan: "dengan satu tokoh laki-laki dan satu perempuan, masing-masing punya warna latar berbeda". Sumber: https://www.kompasiana.com/tutihandayani5360/66738206ed641539ac3cfe1c/ | Ya (`type: chat`, dengan `side`, `time`) |
| **Pesan dihapus** | "Pesan ini telah dihapus", dipakai untuk drama. | Ya (`deleted: true`) |
| **Voice note** | Durasi ditampilkan (mis. 0:24). | Ya (`voice_note: true`) |
| **Grup chat** | Chat lebih dari dua tokoh. Sumber: https://www.kompasiana.com/authoralmostz3032/64f82321e2c0f91a26258173/6-aplikasi-yang-bisa-digunakan-untuk-membuat-au-fake-chat | Belum (hanya lawan bicara tunggal) |
| **Fake tweet / X post** | Dengan jumlah like, retweet, dan terkadang quote retweet. | Ya (`type: tweet`, ada `qrt_text`) |
| **Fake Instagram post** | Feed dan story, dengan like dan caption. Sumber: https://www.liputan6.com/hot/read/5589406/cara-membuat-fake-instagram-post-dan-story-untuk-keperluan-au-praktis-dan-mudah | Belum (ada blok gambar generik, bukan IG) |
| **Fake Instagram story** | Layar penuh dengan teks dan stiker. Sumber sama. | Belum |
| **Fake WhatsApp story / status** | Disebut eksplisit sebagai media penguat suasana. Sumber: https://www.kompasiana.com/tutihandayani5360/66738206ed641539ac3cfe1c/ | Belum |
| **Narasi / paragraf** | Jarang di X, dominan di Wattpad. Penulis X mengaku lebih suka narasi karena "I could explain everything". Sumber: https://www.cxomedia.id/art-and-culture/20220131165807-24-173526/alternate-universe-phenomenon-on-twitter | Ya (`type: narasi`, ada banner lokasi/waktu) |
| **Header / cover part** | Dua puluh enam ribu like pada satu cover, jadi ini aset bermakna. Sumber: https://repository.mercubuana.ac.id/95008/1/01%20COVER.pdf | Belum (cover hanya di level series) |
| **Daftar lagu / playlist** | Penulis menyusun daftar lagu "untuk meningkatkan pengalaman emosional dan kedekatan pembaca dengan latar serta tema cerita". Sumber: https://repository.mercubuana.ac.id/95008/1/01%20COVER.pdf | Ya sebagian (musik per episode; belum daftar multi-lagu) |
| **Gambar murni (image-only page)** | Kadang adegan terlalu sulit dinarasikan. Bahkan novel terbit kadang masih memuat gambar khas AU. Sumber: https://ojs.uajy.ac.id/index.php/latte/article/download/10465/3870 | Ya (`type: image`) |
| **Peringatan konten / trigger warning** | Norma umum di budaya fanwork. AO3 memformalkan Archive Warnings. Sumber: https://en.wikipedia.org/wiki/Archive_of_Our_Own | Belum (perlu blok khusus) |
| **Catatan penulis (author note)** | Pembuka atau penutup part. Sumber: https://en.wikipedia.org/wiki/Archive_of_Our_Own (budaya author's note) | Belum |
| **Penanda lompat waktu (time skip)** | Umum di cerita berseri panjang. | Belum (belum ada blok khusus) |
| **Pembatas "read more" / cut** | Norma utas X; memaksa pembaca melanjutkan. Sumber: https://electricliterature.com/fans-on-twitter-are-creating-a-new-kind-of-story-youve-never-seen-before/ (nested threads) | Belum |
| **Komentar pembaca per blok** | austories sudah menyediakan "comment on an episode or on an individual panel". Sumber: https://www.austories.com/how-to-use-austories | Belum (komentar di level episode) |

Catatan tentang aplikasi chat yang ditiru: sumber Indonesia menyebut WhatsApp, SMS, Instagram DM, dan LINE sebagai target yang paling sering dibuat. Sumber: https://rakaminstudent.com/rekomendasi-aplikasi-untuk-alternate-universe-au/ ; https://www.kompasiana.com/authoralmostz3032/64f82321e2c0f91a26258173/6-aplikasi-yang-bisa-digunakan-untuk-membuat-au-fake-chat (menyebut SMS, WhatsApp, Instagram).

---

## 5. Apa yang Diberikan Platform Mapan dan Mana yang Murah Ditiru

| Platform | Fitur author yang terbukti | Murah ditiru bagi kita? |
|---|---|---|
| **Wattpad** | Revision history untuk memulihkan versi lama (web + iOS). Sumber: https://support.wattpad.com/hc/en-us/articles/206763703-Checking-your-revision-history | Ya, sedang. Kita belum punya. |
| **Wattpad** | Statistik baca: Total Reads, Unique Readers, Engaged Readers (pembaca unik dengan 5+ menit dalam 365 hari). Sumber: https://support.wattpad.com/hc/en-us/articles/4437003467924-Story-Statistics-FAQ | Ya, sedang. Kita punya tracking per part. |
| **Wattpad** | Komentar inline menyisip di paragraf saat membaca. Sumber: https://wip.mitpress.mit.edu/pub/2r4ndzw0/release/1 | Ya, sedang. Cocok untuk blok kita. |
| **Wattpad** | Continuous reading dan library offline. Sumber: https://support.wattpad.com/hc/en-us/categories/115001254883-Reading | Ya, kecil. |
| **Wattpad** | Paid Stories dengan koin. Sumber: https://en.wikipedia.org/wiki/Wattpad | Sudah kita punya (koin, unlock). |
| **AO3** | Sistem tag luas (rating, peringatan, fandom, relationship, karakter) plus Tag Wrangling. Sumber: https://en.wikipedia.org/wiki/Archive_of_Our_Own | Ya, kecil sampai sedang. |
| **AO3** | Pseud, bookmark dengan catatan sendiri, reading queue, koleksi. Sumber: https://en.wikipedia.org/wiki/Archive_of_Our_Own | Sebagian. Kita sudah punya bookmark/collection. |
| **AO3** | Kode sumber terbuka (otwarchive, GPL-2.0). Sumber: https://github.com/otwcode/otwarchive | Tidak langsung. Tidak ada API publik. |
| **Webtoon** | Gulir vertikal sebagai norma, "infinite canvas", tiap episode satu strip panjang, beberapa memuat musik dan animasi. Sumber: https://en.wikipedia.org/wiki/Webtoon | Ya, kita sudah berbasis gulir. |
| **Webtoon Canvas** | Penerbitan mandiri, pembayaran berbasis page view, kontes berhadiah besar. Sumber: https://en.wikipedia.org/wiki/Webtoon_(platform) | Ya, kecil. Bagus untuk retensi. |
| **Tapas** | Creator Dashboard untuk unggah dan "scheduling feature to upload and schedule your episodes ahead of time", saran membuat buffer episode. Sumber: https://r.jina.ai/https://creators.tapas.io/getting-started | Ya, sedang. Penjadwalan rilis murah. |
| **austories.com** | Arsip AU berbasis panel gambar: "read as an ordered stream of image panels", simpan posisi otomatis, komentar dan bookmark per panel, follow series, tanpa iklan dan tanpa potongan. Sumber: https://www.austories.com/how-to-use-austories | Ini pesaing langsung. Fitur bacaannya murah ditiru. |
| **Aplikasi fake chat komersial** | Kontrol nama kontak, avatar, gelembung, timestamp, centang biru, voice note, baterai, operator. Sumber: https://www.zeoob.com/ | Sebagian. Kita tidak perlu mesin screenshot; kita render native. |

---

## 6. Rekomendasi Fitur untuk Studio Klasik Kita (Diurutkan)

Diurutkan berdasarkan besarnya rasa sakit yang dihilangkan. Estimasi usaha: kecil, sedang, besar.

1. **Bank karakter dengan avatar tersimpan di R2 (konsistensi visual).** Setiap karakter menyimpan nama, handle, avatar/wajah, dan warna POV, dipakai ulang otomatis di semua chat dan tweet di seluruh series. Sumber sakit: https://ojs.uajy.ac.id/index.php/latte/article/download/10465/3870 (face claim, fenomena latah). **Usaha: sedang.** Alasan: ini akar masalah terbesar di seri panjang, dan skema kita sudah menyimpan karakter di level series.

2. **Ekspor part kembali ke gambar (PNG/PDF atau carousel siap X).** Satu klik mengubah kanvas blok menjadi deretan gambar berurutan yang bisa langsung diposting di X, TikTok, atau Instagram. **Usaha: besar.** Alasan: selama audiens lama ada di X, kemampuan "keluar" menghilangkan penghalang migrasi terbesar.

3. **Autosave dan riwayat versi per episode.** Simpan otomatis berkala plus snapshot pada tiap publish, dengan kemampuan lihat dan pulihkan versi lama. Sumber sakit: https://support.wattpad.com/hc/en-us/categories/115001245386-Writing (Data Loss, revision history). **Usaha: sedang.** Alasan: langsung menjawab "revisi nightmare" dan kehilangan draf.

4. **Pratinjau pembaca satu klik dan pratinjau per blok.** Sudah ada mode pratinjau global; tambahkan tombol "lihat sebagai pembaca" yang menampilkan part utuh persis seperti di reader, termasuk progres. **Usaha: kecil.** Alasan: menutup celah "baru tahu salah setelah posting".

5. **Tipe blok baru: Instagram post, Instagram story, WhatsApp status, grup chat.** Menutup kesenjangan dengan alat eksternal yang paling sering dipakai. Sumber: https://www.liputan6.com/hot/read/5589406/cara-membuat-fake-instagram-post-dan-story-untuk-keperluan-au-praktis-dan-mudah. **Usaha: sedang.** Alasan: mengurangi jumlah alat yang dijinjing dari 6-7 menjadi satu.

6. **Blok struktural: header part, catatan penulis, peringatan konten, penanda lompat waktu, pembatas "read more".** **Usaha: kecil.** Alasan: elemen ini sudah jadi norma komunitas dan murah dibuat, sekaligus membuat part terasa rapi.

7. **Duplikasi blok dan multi-pilih untuk pindah massal.** Saat ini ada drag, geser atas/bawah, dan pindah ke nomor tertentu. Tambahkan duplikat blok dan pemilihan beberapa blok sekaligus untuk dipindah. **Usaha: kecil.** Alasan: mempercepat penataan urutan part panjang.

8. **Penghitung blok dan estimasi waktu baca per part.** Analog dari statistik Wattpad, langsung di editor. **Usaha: kecil.** Alasan: memberi kontrol panjang part, relevan karena AU menuntut part pendek.

9. **Penjadwalan rilis part (buffer episode).** Jalankan pola Tapas. Sumber: https://r.jina.ai/https://creators.tapas.io/getting-started. **Usaha: sedang.** Alasan: penulis bisa menyiapkan beberapa part di muka, meningkatkan retensi penulis.

10. **Komentar pembaca per blok (inline), bukan hanya per episode.** Jalankan pola austories. Sumber: https://www.austories.com/how-to-use-austories. **Usaha: sedang.** Alasan: interaksi per blok meningkatkan rasa komunitas dan cocok dengan sifat cerita berbasis blok.

11. **Fitur reader: ukuran font, mode gelap terpisah, penanda paragraf, navigasi part, estimasi waktu baca.** Sudah ada penyimpanan posisi gulir dan bilah progres. Sumber ekspektasi: https://support.wattpad.com/hc/en-us/categories/115001254883-Reading. **Usaha: kecil.** Alasan: ekspektasi dasar pembaca gulir vertikal.

12. **Template episode contoh yang tidak memakai slot cerita.** Onboarding penulis baru tanpa takut menghabiskan kuota. **Usaha: kecil.** Alasan: menurunkan hambatan mencoba, seperti praktik template sampel.

13. **Daftar lagu per episode (playlist), bukan satu lagu.** Sudah ada pemutar musik satu lagu. Sumber kebutuhan: https://repository.mercubuana.ac.id/95008/1/01%20COVER.pdf. **Usaha: kecil.** Alasan: penulis AU memakai daftar lagu untuk membangun suasana.

14. **Tag dan peringatan konten tingkat series selaras dengan AO3.** Membantu penemuan dan keamanan. Sumber: https://en.wikipedia.org/wiki/Archive_of_Our_Own. **Usaha: kecil.** Alasan: fondasi sistem penemuan.

**Tiga teratas yang paling direkomendasikan:** bank karakter ber-avatar (sedang), ekspor kembali ke gambar (besar), autosave dan riwayat versi (sedang).

---

## 7. Yang TIDAK Perlu Kita Bangun, dan Kenapa

- **Mesin screenshot pixel-perfect meniru WhatsApp/iMessage/LINE asli.** Kita sudah merender bubble secara native. Meniru antarmuka asli secara presisi membawa risiko merek dan hukum, dan tidak menambah nilai karena hasil kita sudah lebih baik dengan tema sendiri.
- **Alat desain grafis bebas (pesaing Canva).** Bukan inti cerita dan mahal untuk dibuat. Cukup sediakan header dan cover berformat dan biarkan Canva menangani sisanya, atau tawarkan template sederhana.
- **Generator fake tweet berbasis web terpisah.** Sudah tercakup oleh blok tweet di dalam studio. Tidak perlu produk terpisah.
- **Mesin simulasi aplikasi pihak ketiga berjumlah besar.** Itu wilayah AU Modern, bukan Klasik. Jangan campur.
- **Peniruan angka engagement streaming/live.** Membuat angka like palsu bergerak bukan kebutuhan inti dan menambah kompleksitas tanpa retensi.
- **Aplikasi mobile khusus pembuat screenshot.** Nilai tambahnya rendah dibanding mengintegrasikan render ke studio utama.
- **API publik atau kode inti terbuka sekarang.** Menambah permukaan serangan dan beban dukungan. Ini bisa ditinjau nanti, bukan prioritas.

---

## 8. Sumber Referensi

Sumber akademik:
- https://ojs.uajy.ac.id/index.php/latte/article/download/10465/3870 (LATTE, 2024/2025, transformasi AU ke novel, face claim, perbedaan X vs Wattpad, hambatan)
- https://repository.mercubuana.ac.id/95008/1/01%20COVER.pdf (Mercy Buana, 2025, pola komunikasi pembaca AU di X, reply, quote tweet, polling, hashtag, playlist)
- https://journal.yp3a.org/index.php/mukasi/article/view/6199 (MUKASI, 2026, AU vs kreativitas menulis Gen Z, #AUrecommendation, Local AU Base)
- https://ejournal.umm.ac.id/index.php/JICC/article/view/32830 (pola komunikasi penulis dan pembaca AU di X)
- https://id.scribd.com/document/970513071/Fenomena-Penggemar-Au-Di-Twitter (motif fangirl AU, penggemar pasif vs aktif)
- https://lontar.ui.ac.id/detail?id=9999920537166 (hiperrealitas fanfiction Indonesia di X)
- https://wip.mitpress.mit.edu/pub/2r4ndzw0/release/1 (Digital Social Reading, MIT Press, komentar inline Wattpad vs AO3, statistik baca)

Panduan dan artikel komunitas (Indonesia dan internasional):
- https://www.cxomedia.id/art-and-culture/20220131165807-24-173526/alternate-universe-phenomenon-on-twitter (wawancara penulis Ayu, sulit menulis di X, alasan memilih narasi)
- https://kumparan.com/tips-dan-trik/3-cara-membuat-au-di-twitter-yang-sedang-viral-21F7Tlh9yVZ (langkah membuat AU di X, utas)
- https://www.kompasiana.com/tutihandayani5360/66738206ed641539ac3cfe1c/nulis-au-otodidak-tips-dan-trik-menulis-alternate-universe-agar-gen-z-tertarik-membaca (tips otodidak, warna POV, kesulitan narasi)
- https://www.kompasiana.com/authoralmostz3032/64f82321e2c0f91a26258173/6-aplikasi-yang-bisa-digunakan-untuk-membuat-au-fake-chat (enam aplikasi fake chat)
- https://rakaminstudent.com/rekomendasi-aplikasi-untuk-alternate-universe-au/ (daftar lengkap aplikasi fake chat, sosial, tulis, desain, beserta batasan)
- https://ruangbuku.id/artikel/cara-membuat-fake-chat-au-yang-realistis-dan-menarik-untuk-dibaca/ (teknik menulis fake chat, revisi)
- https://www.liputan6.com/hot/read/5589406/cara-membuat-fake-instagram-post-dan-story-untuk-keperluan-au-praktis-dan-mudah (Zeoob untuk fake IG)
- https://www.idntimes.com/life/inspiration/10-cerita-alternate-universe-di-twitter-seru-wajib-simak-01-xtcvb-mfd6vd (contoh AU Indonesia, format room chat)
- https://x.com/writemenfess/status/1954456995341488403 (kutipan langsung penulis AU menyebut aplikasi)
- https://electricliterature.com/fans-on-twitter-are-creating-a-new-kind-of-story-youve-never-seen-before/ (SMAU, Outcast, nested threads, tantangan format)
- https://ao3wiki.com/glossary/smau/ (definisi SMAU, format screenshot, konvensi)
- https://fanlore.org/wiki/Social_Media_AU (definisi SMAU; halaman diblokir bot saat riset, dipakai dari cuplikan)
- https://www.reddit.com/r/FanFiction/comments/uv4meb/social_media_au_apps/ (keluhan alat mati; dari cuplikan)
- https://www.reddit.com/r/FanFiction/comments/18ealrs/what_are_your_thoughts_on_social_media_aus/ (AU terasa lebih sulit karena konstriksi; dari cuplikan)
- https://www.reddit.com/r/FanFiction/comments/c1unld/social_media_fic_templates/ (kesulitan format sosial untuk AO3; dari cuplikan)
- https://rigorousthemes.com/blog/best-social-dummy-alternatives/ (sejarah Social Dummy, alternatif, batasan alat)

Alat dan pesaing:
- https://www.zeoob.com/ (generator fake post/chat, fitur dan ekspor)
- https://dizwa.com/simulators/ (daftar simulator)
- https://upmocker.com/ (generator fake chat/post/comment)
- https://www.austories.com/ dan https://www.austories.com/how-to-use-austories (pesaing langsung arsip AU panel gambar)
- https://r.jina.ai/https://creators.tapas.io/getting-started (saran buffer dan scheduling Tapas)

Platform mapan:
- https://en.wikipedia.org/wiki/Wattpad (paid stories, komentar paragraf, Wattys)
- https://en.wikipedia.org/wiki/Archive_of_Our_Own (tag, peringatan, pseud, bookmark)
- https://en.wikipedia.org/wiki/Webtoon dan https://en.wikipedia.org/wiki/Webtoon_(platform) (gulir vertikal, Canvas)
- https://github.com/otwcode/otwarchive (kode sumber AO3)
- https://support.wattpad.com/hc/en-us/articles/206763703-Checking-your-revision-history (riwayat versi)
- https://support.wattpad.com/hc/en-us/articles/4437003467924-Story-Statistics-FAQ (statistik baca)
- https://support.wattpad.com/hc/en-us/categories/115001245386-Writing (topik bantuan, data loss, urutan part kacau)

---

## 9. Catatan Keterbatasan

- **Mesin pencari sangat terdegradasi selama riset.** WebSearch mengembalikan hasil kosong untuk hampir semua kueri. Sebagian besar penemuan bergantung pada Yahoo Search dan sedikit Bing, dengan hasil yang tidak stabil dan sering meleset untuk kueri Indonesia. Ini membatasi cakupan.
- **Beberapa sumber utama tidak bisa dibuka langsung:** AO3 sedang "down for maintenance", Fanlore dan Reddit memblokir bot, kumparan.com mengembalikan 403. Klaim yang bersumber dari ini ditandai sebagai klaim dari cuplikan mesin pencari.
- **Semua angka komunitas tidak terverifikasi.** Tidak ditemukan data kuantitatif yang sah tentang ukuran komunitas AU Klasik Indonesia, jumlah penulis, atau tingkat drop-off. Klaim seperti "89.5K likes" dan "6.000 eksemplar" adalah kutipan dari artikel berita tunggal, bukan data independen.
- **Tidak ditemukan sumber yang secara eksplisit membandingkan "AU Klasik" dan "AU Modern" sebagai istilah.** Istilah ini tampaknya konvensi internal kita dan komunitas kita, bukan istilah akademik. Pemetaan dua format didasarkan pada deskripsi di `DOKUMEN.MD` dan artikel berita tentang AU Modern, bukan riset komunitas.
- **Tidak ada kutipan langsung penulis tentang "revisi nightmare".** Bagian revisi dan konsistensi avatar adalah inferensi kuat dari alur kerja terfragmentasi yang terdokumentasi, bukan keluhan yang dikutip kata per kata. Setiap tempat yang bersifat inferensi sudah ditandai di badan laporan.
- **Proses penulis yang dijelaskan berasal dari panduan dan artikel media**, bukan dari observasi langsung 1:1 komunitas. Penelitian akademik Indonesia yang dikutip (LATTE, MUKASI, Mercu Buana) memakai etnografi virtual namun sampelnya kecil (7 penulis pada satu studi).
- **Fitur studio yang disebut "sudah ada" diverifikasi dengan membaca kode** di `frontend/lib/features/author/screens/classic_studio_screen.dart` dan `frontend/lib/features/reader/widgets/modern_phone_player.dart`, bukan dari dokumentasi produk.
