# Audit kode, alur, dan UI AI Author Studio

Hasil berikut merekam audit lokal sebelum pemasangan router. Bukti live setelah impor dan kasus yang perlu diulang tercatat pada [QC AI Author dan Router](QC_ALTVERSE_2026-11-21.md#ai-author-studio-dan-router).

Tanggal: 20 November 2026, WIB. Branch:
`kim007-lol/feat/author-studio-cross-platform`.

Audit ini melanjutkan implementasi AI Author Studio. Pemeriksaan meliputi Go,
Next.js Web, Flutter, kontrak bersama, dan integrasinya dengan editor serta reader
Classic/Modern. Hasil pemeriksaan dan perbaikan tetap lokal, belum dideploy.
Rangkuman konfigurasi dan hasil seluruh suite ada di
[handoff AI Author Studio](AI_AUTHOR_STUDIO_HANDOFF_2026-11-20.md).

## Alur produk yang diperiksa

1. Author membuka episode yang tepat dan menyimpan perubahan kanvas yang kotor.
2. AI membaca Bible series, episode terdahulu secara numerik, dan sumber episode
   aktif. Sumber gambar/link yang belum dipahami meminta recap terkonfirmasi.
3. Author berdiskusi, menyusun/mengedit Blueprint, lalu menyetujuinya.
4. Generasi membuat proposal untuk ditinjau. Modern menyambungkan edge/cabang
   terpilih; Classic menambahkan panel di akhir. Inline hanya memoles unit target.
5. Apply memeriksa ulang revisi, sumber, kepemilikan, dan batas tier pada server.
   Host mengambil draf hasil server, lalu menampilkan preview native.
6. Classic merender gambar melalui jalur native. Modern menggunakan dokumen native
   yang juga dikonsumsi reader. Publikasi tetap tindakan author tersendiri.
7. Undo AI hanya tersedia selama hasil penerapan belum berubah. Render Classic
   membatalkan kelayakan Undo AI sebelumnya.
8. Respons job yang hilang dapat ditemukan kembali memakai request ID, termasuk
   setelah halaman dibuka ulang, tanpa otomatis membuat generasi berbayar baru.

## Temuan nyata dan perbaikannya

| Temuan | Dampak | Perbaikan dan bukti |
| --- | --- | --- |
| Web membaca placement proposal sebagai objek `target` bersarang, sementara Go mengirim field datar | Proposal cabang yang dibuka ulang gagal Apply atau salah menampilkan sambungan | Web mengonsumsi DTO nyata; regresi memakai field datar, bukan mock DTO yang berbeda |
| Proposal inline baru tidak menyimpan penanda target publik; mode kosong legacy berbeda dengan `append` | Reopen dapat terlihat seperti menambah adegan, atau Apply ditolak | `proposal.target_id` opsional ditambahkan; Go menormalisasi input inline sebelum hash dan menerima mode legacy setara hanya untuk inline yang terbukti dari input job tersimpan; Web/Flutter memisahkan review inline |
| Retry mempertahankan ID tetapi mengambil form/guard yang sudah berubah | Retry ambigu bisa menjadi payload berbeda dan gagal konflik | Body dan guard request dibekukan bersama identitasnya; pointer recovery disimpan tanpa prompt; endpoint `jobs/by-request/:requestId` terikat author dan episode |
| Form jawaban/recap dapat tertinggal setelah identitas author atau series berubah | Data dari konteks lain dapat muncul di form | Form direset dan disamarkan secara sinkron saat identitas berubah; regresi pergantian konteks ditambahkan |
| Recap episode aktif tidak masuk paket provider karena bukan episode terdahulu | AI tidak mengetahui cerita dari gambar yang baru dikonfirmasi author | State dan paket provider memiliki `current_source`; recap segar dan terkonfirmasi digunakan, recap usang/tidak terkonfirmasi tidak menjadi kanon; HTTP membuktikan penanda recap masuk ke input provider |
| Halaman Classic legacy belum terwakili sebagai panel Studio | Foto lama tidak terlihat dan render panel AI baru bisa berbenturan dengan nomor halaman lama | Adopsi metadata transactional/idempotent menjaga page ID, key gambar, urutan, dan UID panel; empat GET bersamaan menghasilkan panel yang sama; append pada posisi 3 berhasil dirender |
| Endpoint halaman lama mengalokasikan posisi terpisah dari panel pending | Campuran upload foto dan panel AI dapat bentrok atau berubah urutan | Create/Delete/Reorder memakai writer/allocator native dan lock induk yang sama; HTTP menguji upload, reorder, delete, render, dan urutan reader |
| Mutasi Cast dan panel memakai urutan lock berbeda | Potensi deadlock saat edit pemeran bersamaan dengan AI/native panel | Lock induk Series diambil dahulu, kemudian Episode/panel; regresi repositori memeriksa urutannya |
| Flutter menampilkan pemilih sambungan Modern pada Classic | Author Classic mendapat pilihan yang tidak relevan | Pemilih khusus Modern; Classic menjelaskan penambahan panel ke akhir |
| Blueprint kotor masih dapat menerapkan proposal generasi lama | Draf tidak sesuai Blueprint yang baru diedit | Apply generasi diblok sampai proposal disiapkan ulang; inline memakai target/placement proposal tersimpan dan tetap independen dari Blueprint generasi |
| Pemulihan konflik Modern dapat datang setelah author mengedit lagi atau berpindah episode | Respons terlambat berpotensi menimpa perubahan baru | Host memeriksa identitas dan perubahan lokal sebelum menerima hasil reload |
| Bridge AI pada editor foto/link mengesankan dapat langsung menulis kanvas native | Pengguna mendapat tindakan Apply yang tidak cocok dengan host | Host foto/link menampilkan pembelajaran sumber dan CTA menuju Studio yang sesuai |
| Batas prompt dan form tidak selalu mengikuti server | Pengguna dapat mengetik terlalu panjang lalu baru ditolak server | `max_prompt_chars` dikirim melalui capabilities; Web/Flutter menghitung karakter Unicode dan memakai batas yang sama; uji HTTP mengubah batas ke 500, menolak 501, menerima 500, lalu mengembalikannya ke 1.500 |
| Hasil auxiliary model dan informasi digest kurang dibatasi/terlihat | Form bisa penuh saran berlebihan; pengguna salah menganggap semua gambar sudah dipahami | Go membatasi/deduplikasi chips, pertanyaan, dan nama; UI menunjukkan coverage, halaman sampling, kualitas, serta kebutuhan konfirmasi |
| Screenshot kedaluwarsa dan kegagalan izin picker tidak ditangani lengkap | Retry mengulang referensi lama atau membuka picker dua kali | Receipt memakai `expires_at`; retry file kedaluwarsa memakai identitas baru; izin gagal ditampilkan dan peluncuran picker dikunci |
| Flutter overflow pada layar 320 x 560 dengan keyboard 320 px saat job berjalan | Header/status menutupi isi atau menimbulkan layout error | Header/status dibuat ringkas; regresi widget menguji ukuran dan keyboard tersebut |
| Preview ponsel Web lebih tinggi daripada area di antara header dan navigasi bawah | Bagian atas ponsel terpotong saat pengguna mencoba menekan tombol bawah | Tinggi preview dibatasi khusus Studio pada layar kecil; komponen reader bersama mempertahankan default |
| Toast Simpan & Render menutupi tombol Terbitkan | Hover saat mencoba klik menahan toast dan menghalangi langkah berikutnya | Toast sukses diberi ID stabil dan dipindahkan ke kanan bawah; alur browser diuji ulang |
| UI Classic belum menjelaskan kapan reader berubah | Author bisa mengira semua perubahan menunggu klik Terbitkan lagi | Web/Flutter menjelaskan bahwa render, pengurutan, dan penghapusan halaman tersimpan pada episode terbit langsung terlihat oleh reader |

## Perbedaan publikasi yang harus dipertahankan secara akurat

**Modern** memiliki snapshot terbit terpisah. HTTP pada episode yang sudah terbit
membuktikan Apply dan Undo AI hanya mengubah draf; dokumen yang diterima reader
tetap sama sampai publikasi berikutnya.

**Classic** tidak memiliki snapshot halaman terbit terpisah pada desain native
saat ini. Apply dan Undo AI mengubah dokumen panel, tanpa menulis `cnt_pages`.
Simpan & Render menulis halaman reader langsung; Reorder dan Delete native juga
memengaruhi halaman live. Perilaku ini diuji pada episode terbit dan dijelaskan
di UI serta kontrak. Audit ini tidak memperkenalkan arsitektur revisi Classic baru.

Sumber kode utama: `repositories/classic_studio_repository.go`,
`repositories/ai_apply_repository.go`, `services/episode_service.go`, dan
`repositories/episode_repository.go` di `backend_golang/`.

## Bukti pengujian

Suite Go, Web, Admin, Flutter, TypeScript, lint, build Web, dan APK dijalankan
setelah perbaikan terkait. Jumlah final dicatat pada tabel verifikasi di handoff.
Regresi baru mencakup DTO produksi, retry/recovery, pergantian konteks, sumber
aktif, placement inline/cabang, Blueprint kotor, picker, dan layout keyboard.

Tujuh pemeriksaan HTTP audit tambahan di
`scratch/ai-review-qc-20261120/http-review-report.json` lulus:

1. Batas prompt dari konfigurasi server tersedia pada capabilities.
2. Recap episode bergambar aktif yang dikonfirmasi benar-benar masuk paket provider.
3. Adopsi legacy bersamaan menjaga ID/key/UID; AI append dan render tidak berbenturan;
   perilaku reader live Classic dan penolakan Undo sesudah render sesuai kode.
4. Upload halaman lama bersama panel pending, reorder, delete, render, dan urutan
   reader tetap konsisten; referensi gambar yang masih dipakai tetap tersedia.
5. Pencarian job dengan request ID mengembalikan job yang sama, menolak author atau
   episode lain, dan tidak menambah pemanggilan provider atau reservasi kuota.
6. Batas prompt dinamis benar-benar berlaku di API dan dikembalikan setelah tes.
7. Apply/Undo pada Modern terbit mempertahankan snapshot reader.

Browser memakai Web Next.js, HTTPS lokal, Go, PostgreSQL, Redis, dan DevStorage
nyata milik pengujian. Provider AI diganti fixture loopback terkontrol. Alur
desktop/mobile Modern serta Classic diuji sampai host native dan reader.
Recovery respons hilang juga diuji dengan reload browser dan satu POST generasi.
Artefak tersimpan di `scratch/ai-web-qc-20261119/`.

Pengulangan terakhir mencapai kuota harian akun QC yang sama, yaitu 35 dari 35
untuk bucket Apply/generasi, dan menerima HTTP 429 sesuai aturan. Kasus isolasi
snapshot Modern kemudian diulang dengan akun QC baru dan lulus, tanpa menaikkan
batas tier. Riwayat eksekusi tetap disimpan pada report lokal.

## Batas bukti dan kelanjutan

- Tidak ada panggilan model berbayar; kualitas narasi, OCR, latensi, dan biaya
  provider nyata belum diukur. Fixture hanya membuktikan integrasi dan guard.
- Flutter diverifikasi melalui analyzer, unit/widget, dan build APK. Tidak ada
  pengujian pada perangkat fisik atau emulator Android/iOS pada audit ini.
- Browser layar kecil bukan bukti perilaku Safari/iOS fisik. Perubahan viewport
  dan keyboard memiliki regresi tersendiri, tetapi cakupannya tetap terbatas.
- `target_id` bersifat additive. Proposal baru menyimpannya; proposal lama yang
  belum memiliki metadata ini tetap ditangani melalui jalur kompatibilitas server.
- Tidak ada deployment/push atau migrasi database produksi. Data QC terpisah dan
  disimpan untuk reproduksi. Hasil pengujian bukan jaminan tidak ada bug lain.
