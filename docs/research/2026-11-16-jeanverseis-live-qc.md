# Jeanverseis: uji author dan reader langsung

Status: draft uji dibuat melalui UI browser dengan sesi user. Chromium terisolasi disiapkan memakai Playwright setelah user meminta mengatur alat sendiri. Tidak ada cookie atau kata sandi di laporan.

## Artefak

Draft bernama **QC Altverse - Arsip Hujan 23:17**. Draft tidak diterbitkan. Terdapat 4 scene: Opening, Reply choices 2, Incoming call 3, Send a photo 4; dua pilihan menuju call dan photo, lalu ending Arsip yang Pulang. Cast Laras/Raka/Naya. Gambar ARSIP HUJAN adalah gambar fiksi original yang dibuat lokal untuk uji upload.

## Yang benar-benar dijalankan

- Create story dari Library, Start blank, judul, lalu editor otomatis membuka Write story. Autosave dan tombol Save now mencapai Saved to server.
- Story settings: city/description, PIN2317/clue, perangkat, tanggal16Nov2026, jam23:17, pemilik Laras; home placement hidden/visible dan reorder Gallery.
- Characters: rename Contact menjadi Raka; tambah Naya. Avatar upload belum dicoba.
- Scene multi-message: pesan Raka dan Laras, waktu pesan23:17, reply question, dua pilihan, jalur terpisah, call transcript dua baris, photo gate memakai aset Gallery.
- Flow map: buka graph, Edit scene membuka dialog dan Back to map. Reorder graph bercabang dibatasi UI; linear memakai kontrol urutan.
- Notes: judul, preview, tanggal, isi. Mail: sender,subject,body,unread,date. Calendar: grid bulan, modal event waktu23:30 pada tanggal cerita. Safari: artikel summary/category/type/source/date/body. Weather: current, hourly, daily. X: post dan reply. Instagram: profile,post caption,story caption; tab Reels/DMs ditinjau, tidak dibuat video/DM kedua.
- Clock: alarm23:17. Maps: tempat fiksi. Journal: satu entry. Music: judul library/catatan, tanpa media playback. WhatsApp: arsip hari terpisah, unread2, status teks; tab stickers dibuka tetapi upload sticker belum diuji. Gallery: upload PNG original, album, tambah wallpaper. Camera: pengaturan dibaca, kamera fisik tidak diizinkan/dicoba.
- Reader: buka Test Rig lockscreen, PIN benar, home icons/widgets, chat arsip+utama, pilih reply lalu keyboard terpandu menyelesaikan teks, eksplisit Send. Call back -> Accept -> timer/live captions -> ending. Photo scene preview -> attachments -> Photos -> pilih aset -> recipient preview -> Send photo, status Photo sent dan kelanjutan. Ending reader tampil lewat Read your ending.
- Publish dialog dibuka: draft/published dibedakan. Public username qc-altverse-author disimpan untuk akun uji; kontrol menjelaskan namespace tidak dapat diubah. Tombol Publish locally tidak ditekan.

## Gating dan batas uji

Type-and-erase ditandai Creator; voice note/call audio Starter; FaceTime Creator; chat kedua Creator/Studio; Voice Memos Starter; YouTube/Shopee/Bank/TikTok Creator. +Post on X dan +Write a note scene dicoba dan ditolak pesan paket Creator. Tidak ada bypass atau pembelian. Notes/IG ending locations juga Creator.

Tidak semua fitur diklaim diuji: audio/video media sungguhan, kamera fisik, drag touch pada HP asli, semua kombinasi scene, publikasi publik dan recovery konflik antarperangkat belum dijalankan di Jeanverseis. Fitur terkunci diteruskan ke checklist Altverse sebagai persyaratan, bukan hasil uji.

## Koreksi observasi awal

Sebelum browser tersedia, GET workspace pernah melaporkan used2/limit2. Browser terautentikasi kemudian menampilkan0/2 dan Create story berhasil secara normal. Karena bukti UI+save aktual lebih baru, kuota2/2 tidak dipakai sebagai blocker final. Tidak menghapus atau mengganti karya sebelumnya.

## Perbandingan dengan Altverse live

Lihat 2026-11-16-altverse-live-modern-qc.md: akun author baru dan draft series50/episode44 dibuat. Setelah save dan sesi baru, waktu/tanggal serta X/Notes hilang, sementara cast/scene sebagian bertahan. Ini direproduksi di UI live. Fix lokal diarahkan ke dokumen kanonik lossless dan snapshot episode.

Screenshot sendiri: reference-images/jeanverseis-live/01-reader-chat-ending.png,02-reader-home.png,03-story-flow.png,04-complete-draft-scenes.png. Screenshot menyembunyikan sidebar akun dan tidak memuat credentials.
