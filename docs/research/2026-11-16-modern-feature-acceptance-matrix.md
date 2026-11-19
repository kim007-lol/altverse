# Matriks Acceptance AU Modern: Jeanverseis ke Altverse

Tanggal: 16 November 2026. Tujuan: memeriksa kesetaraan alur author sampai detail input, penyimpanan, dan hasil baca di Go, Next.js, Flutter. Ini checklist penelitian dan acceptance, bukan laporan bahwa seluruh fitur sudah dicoba melalui UI.

## Status bukti yang jujur

- **E-src**: pemeriksaan kode Altverse sudah dijalankan. Detail bukti file:baris berada pada docs/research/2026-11-16-modern-studio-code-audit.md. E-src bukan tanda fitur lulus.
- **E-test**: tes lokal yang disebut dalam bagian verifikasi sudah dijalankan; cakupannya terbatas.
- **P-ui**: langkah UI Jeanverseis serta Altverse belum dijalankan pada sesi ini. Tidak ada baris di bawah yang berstatus UI lulus.
- **P-persist**: save/reopen melalui server nyata belum diuji. Kesimpulan jalur Go berasal dari source, bukan perubahan data langsung.
- **P-visual**: screenshot/perbandingan visual rendered belum diuji oleh pemilik matriks ini.
- **R7**: referensi recon 7 November dalam docs/REFERENSI-AU-JEANVERSEIS.md.
- **R16-src**: source authenticated Studio/chunk publik yang dilaporkan parent pada 16 November; belum interaksi rendered.
- **R16-guide**: guide resmi aktif yang dibaca parent pada 16 November; mencakup urutan penulisan, aplikasi, preview, publish, recovery.
- **Target**: skenario robustness/adaptasi Altverse yang dibutuhkan agar fitur reference aman dan konsisten, bukan klaim bahwa kontrol persis itu sudah diamati di Jeanverseis.

Batas sesi dari parent: akun reference tidak mempunyai slot draft baru; proyek yang sudah ada tidak boleh ditimpa. Provider browser Chrome/IAB belum berhasil tersedia. Karena itu matriks menyiapkan cerita asli lokal dan langkah yang harus dilaksanakan setelah tersedia draft baru yang boleh diedit. Tidak ada publish, save ke reference, penghapusan, perubahan paket, atau penimpaan cerita dalam pekerjaan matriks ini.

Definisi lulus satu fitur: input author -> canonical document -> Go/R2 -> reopen editor -> Test Rig -> Web reader -> Flutter reader semuanya sesuai. Ikon, nama di schema, atau helper test lulus tidak cukup. Kolom reader menyatakan hasil yang diharapkan, bukan kemampuan yang sudah selesai.

Singkatan: W = Next.js Web; F = Flutter; G = Go. Status dasar semua baris adalah P-ui/P-persist/P-visual kecuali cakupan E-src/E-test disebut eksplisit. Fixture F01-F18 adalah permintaan cakupan untuk cerita asli lokal, belum bukti input nyata.

## 1. Pintu masuk, library, dan identitas

| ID / status | Perilaku Jean/reference | Input author Altverse yang diperlukan | Persistensi Go yang diperlukan | Web / Flutter reader yang diharapkan | Acceptance dan fixture |
|---|---|---|---|---|---|
| L01 E-src; P-ui | R16-src: library Sample/Draft/Published | Filter benar-benar mengubah daftar; judul/status/cover jelas | Status draft/published dan izin author konsisten | Hanya snapshot published tersedia untuk pembaca umum | Buka tiap filter; item tidak berubah status hanya karena filter. F01 |
| L02 E-src; P-ui | R16-src: template/sample | Preview sample; buat salinan baru untuk menulis | ID baru; tidak menulis ulang sample/sumber | Tidak memunculkan sample sebagai episode baru tanpa publish | Input ke salinan tidak mengubah template. F01 |
| L03 E-src; P-ui | R16-src: Duplicate | Duplikat cerita/episode beserta konten | ID baru; foreign keys sah; shared media pointer aman | Progres pembaca sumber tidak ikut ke duplikat | Bandingkan graph/cast/apps, IDs baru yang diperlukan, dan tidak ada hilangnya media. F17 |
| L04 E-src; P-ui | R16-src: Create continuation | Episode lanjutan dalam serial yang dipilih | Pisahkan baseline serial dari snapshot/override episode | Episode lama tetap sama setelah edit kelanjutan | Ganti jam, wallpaper, owner, notes di episode 2; episode 1 tetap pada snapshotnya. F17 |
| L05 E-src; P-ui | R7/R16-guide: lima langkah | Detail -> Characters -> Write -> Try -> Publish | Tidak membutuhkan request mutasi hanya untuk berpindah langkah | Belum ada efek pembaca sebelum publish | Stepper, header, panel, fokus input, back/next cocok pada W/F. F01 |
| L06 E-src; P-ui | R7: internal ID berbeda dari slug | Internal identity stabil; slug publik terpisah | ID tidak berubah karena title/slug berubah | Resume memakai identity/revision yang tepat | Rename title tidak memulai progres pembaca dari nol. F01/F15 |
| L07 E-src; P-ui | R7: title/city/district/description | Form lengkap dan helper text tanpa JSON manual | meta dipertahankan penuh, trim/limit jelas | Journal/info cerita menampilkan data yang ditulis | Karakter multiline dan Unicode selamat save/reopen lintas platform. F01 |
| L08 E-src; P-ui | Target: batas input | Counter dan validasi title/description/slug | Server dan W/F menyetujui batas yang sama | Tidak ada judul terpotong diam-diam pada data | Uji batas-1/batas/batas+1. Kontrak lokal max_slug 63 sementara FS memvalidasi 80: konflik harus diselesaikan. F01/F16 |
| L09 E-src; P-ui | Target: serial/episode Altverse | Pilih/buat serial dan episode valid sebelum editor | Tidak ada orphan draft; author ownership | Reader route menuju serial/episode benar | Refresh/deep-link editor tetap memuat konteks yang sama. F01 |
| L10 P-ui | R16-src: quota/plan gating | Tampilkan batas sebelum aksi tambah/duplikasi | Server quota menjadi keputusan final | Gating author tidak mengubah hak baca episode lama | Kuota penuh tidak menimpa proyek lain dan tidak membuat shell kosong. Fixture lokal saja sampai slot tersedia. F18 |

## 2. Perangkat, lockscreen, dan home manager

| ID / status | Perilaku Jean/reference | Input author Altverse yang diperlukan | Persistensi Go yang diperlukan | Web / Flutter reader yang diharapkan | Acceptance dan fixture |
|---|---|---|---|---|---|
| D01 E-src; P-ui | R7: nama device dan pemilik | Nama HP terpisah dari identitas owner | device.name dan owner reference | Label perangkat dan pemilik tepat | Rename device tidak mengganti cast ID. F02/F03 |
| D02 E-src; P-ui | R7: browser page title | Judul halaman khusus | device.page_title tidak dibuang | W tab title benar; F padanan informasi jelas | Teks lengkap selamat roundtrip; tidak berubah menjadi episode default. F02 |
| D03 E-src; P-ui | R7: tanggal dan startMinute | Date picker/input dan jam 24h | start_date/start_minute; timezone cerita bukan waktu nyata | Jam/tanggal sama pada W/F dan preview | Uji 00:00, 09:41, 23:59; midnight tidak fallback 23:15. F02 |
| D04 E-src/E-test; P-ui | R7: passcode empat digit; Altverse mendukung 4-8 | Numeric PIN, opsional, clue terpisah | Secret tersimpan di author doc; reader hanya metadata aman | Salah PIN menampilkan clue; benar membuka; panjang tepat | Uji kosong, 4 digit, 8 digit, huruf, spasi, leading zero; jangan log PIN fixture asli dalam evidence. F02 |
| D05 E-src/E-test; P-ui | Target: ubah PIN saat preview terbuka | Edit PIN tanpa menutup editor | Snapshot preview mengikuti draft terbaru | Test Rig terkunci ulang; unrelated edit tidak reset progress | Cakupan hook Web sudah diuji, verifikasi rendered W/F masih pending. F02/F14 |
| D06 E-src; P-ui | R7: wallpaper upload/pilih | Upload lokal, pilih aset existing, hapus pilihan | R2 pointer/URL; jangan simpan binary di DB | Crop/fit/orientation sama; fallback tidak menutupi pilihan author | Potret, landscape, transparan, file gagal; simpan/reopen tidak kehilangan gambar. F02/F12 |
| D07 E-src; P-ui | R7: daftar wallpaper | Pilih wallpaper aktif dari banyak aset | Seluruh wallpapers[] tetap tersimpan | Pilihan aktif sama di W/F; aset lain tetap ada | Mengganti satu pilihan tidak mengganti array menjadi satu item. F02 |
| D08 E-src; P-ui/P-visual | R7: iPhone/Android | Pilihan frame jelas | device.frame dipertahankan | Frame/layout yang dipilih terwujud, bukan selalu iOS | Widget ada tetapi belum aktif; renderer harus ikut sebelum kontrol diaktifkan. F02 |
| D09 E-src; P-ui/P-visual | R7: light/dark | Toggle appearance | device.appearance | Seluruh app readable di dua theme | Background, bubble, input, icon, status bar, modal, disabled states diuji. F02 |
| D10 E-src; P-ui/P-visual | R7: font device | Pilih default/Inter/Lora atau pilihan final | device.font_family | Font terpilih pada permukaan yang ditentukan | Periksa font fallback, Unicode, wrap panjang, numerals dan layout. F02 |
| D11 E-src; P-ui | R7: unread per kontak | Counter per contact ID | device.unread keyed stable ID | Badge/inbox sesuai nilai author | Rename contact tidak mereset badge; nol tidak tampil sebagai unread. F03/F04 |
| D12 E-src; P-ui | R16-src: apps/dock/hidden | Tiga zona terpisah, label dan jumlah slot | home_screen.apps/dock/hidden | Urutan dan zona sama di W/F | Pindah satu app diikuti save/reopen dan rendered reader. F04 |
| D13 E-src; P-ui | R16-src: up/down | Reorder tiap zona, boundary disabled | Simpan urutan array, bukan sort alfabet | Ikon tampil pada slot yang dipilih | Naik item pertama/turun item terakhir tidak merusak daftar. F04 |
| D14 E-src; P-ui | R7: maksimum home/dock | Tambah/move dengan batas 12/4 lokal | Validasi tidak menerima overflow/duplicate | Tidak ada icon terpotong di screen kecil | Isi penuh; pindah ke zona penuh memberi pesan dan tetap mempertahankan sumber. F04/F16 |
| D15 E-src; P-ui | R7: hide menjaga content | Hide/show icon; helper bukan privasi | Visibility disimpan; app content tetap | Ikon hilang; konten tetap tersedia untuk scene yang sah | Hidden app tidak dibuang saat save platform lain. app_status saat ini belum survive normalisasi. F04/F16 |
| D16 E-src; P-ui | Altverse: locked app | Lock app dengan PIN sesuai konsep final | Status lock benar-benar disimpan | Preview dan published reader memberi gate yang sama | Uji sebelum/sesudah unlock, setelah restart/reopen. F04 |
| D17 E-src; P-ui | R7: calendar/weather widgets | Tambah/remove/reorder widget | home_screen.widgets | Data widget berasal cerita | Widget tidak menggunakan prakiraan/jam device nyata. F04/F11 |
| D18 P-visual | User: ponsel iOS realistis terbaru | Editor tetap jelas, device preview akurat | Tidak ada kebutuhan DB visual khusus | Status bar, safe area, keyboard, sheet, app navigation sesuai referensi desain final | Parent memegang research desain; label iOS 26 pada kode bukan bukti kelulusan. F14 |

## 3. Cast dan identitas kontak

| ID / status | Perilaku Jean/reference | Input author Altverse yang diperlukan | Persistensi Go yang diperlukan | Web / Flutter reader yang diharapkan | Acceptance dan fixture |
|---|---|---|---|---|---|
| C01 E-src; P-ui | R7: owner/companion | Pilih role dari roster, bukan string lepas | Stable ID; referensi owner/companion | Pemilik tampil pada bubble kanan, profile, lockscreen | Perganti owner tanpa membuat karakter duplikat. F03 |
| C02 E-src; P-ui | R7: display name terpisah dari ID | Edit nama tanpa edit ID | display/people map utuh | Semua label terkait berubah konsisten | Chat, call, post, group, ending ikut rename tanpa rusak branch. F03 |
| C03 E-src; P-ui | R7: avatar per karakter | Upload/pilih/remove avatar | R2 reference dan identity | Avatar sama di W/F pada semua permukaan | Gagal upload mempertahankan avatar sebelumnya; alt/fallback masuk akal. F03/F12 |
| C04 E-src; P-ui | R7: bio karakter | Field bio multiline | Canonical bio mapping; dynamic source meta tidak hilang | Info/journal menampilkan bio yang tepat | Simpan dari platform yang belum punya bio tidak menghapusnya. F03/F16 |
| C05 E-src; P-ui | R7: groups | Buat grup, nama/icon/jumlah/anggota sesuai schema final | Stable group ID; cast references | Group header/sender berbeda dari chat pribadi | Dua grup dengan nama mirip tidak tercampur. F03/F05 |
| C06 E-src; P-ui | Target: satu sumber cast | Roster dimuat sebelum editor dan preview | Terpisah/embedded diputuskan konsisten | W/F resolve cast yang sama | Flutter navigation dan Test Rig harus menerima cast tersimpan, tidak kembali ke default. F03/F16 |
| C07 E-src; P-ui | Target: invalid reference | Hapus/merge karakter dengan penjelasan referensi | Server menolak dangling references atau migrasi eksplisit | Tidak muncul raw ID misterius | Rename aman; delete yang merusak scene diberi gate yang konkret. F03/F16 |
| C08 E-src; P-ui | Altverse: nama pembaca kustom | Toggle dan placeholder reader_name/name | Boolean false tidak berubah true saat reload | Interpolasi konsisten, input aman sebagai teks | Nama panjang, Unicode, tanda kurung, string menyerupai HTML; tidak mengeksekusi markup. F03/F15 |

## 4. Menulis pesan dan adegan secara rinci

| ID / status | Perilaku Jean/reference | Input author Altverse yang diperlukan | Persistensi Go yang diperlukan | Web / Flutter reader yang diharapkan | Acceptance dan fixture |
|---|---|---|---|---|---|
| M01 E-src; P-ui | R16-src: Scenes dan Flow map | Dua view untuk dokumen yang sama | Satu source graph, stable scene IDs | Urutan/branch tidak berubah karena view | Ubah di Scenes, pindah map, kembali; edit tetap. F06 |
| M02 E-src; P-ui | R16-src: linear scene | Buat otomatis chat dengan title/contact/app | Adapt linear ke canonical scene dengan messages[] | Semua messages dimainkan berurutan | Jangan ubah multi-message menjadi satu sc.text; gap aktif sudah terbukti static. F06 |
| M03 E-src; P-ui | R7: messages[].sender me/them | Pilih pengirim per message | Sender pada message, bukan hanya scene | Bubble sisi/alignment/name/avatar tepat | Ganti me/them pada pesan tengah tanpa mengubah pesan tetangga. F06 |
| M04 E-src; P-ui | R7: multi-message scene | Add/edit/remove/reorder baris pesan | Order array stabil dan messages preserved | Urutan pesan tepat setelah reload | Tiga pesan awal dengan marker unik muncul sebelum choice. F06 |
| M05 P-ui | Target: interaksi composer | Enter/newline mengikuti perilaku yang diamati; input focus jelas | Tidak duplicate write | Tidak ada pesan ganda akibat key repeat | Rekam behavior Enter/Shift+Enter/paste pada reference sebelum meniru. F06 |
| M06 P-ui | Target: teks multiline/panjang | Paste multiline; whitespace yang bermakna | UTF-8 utuh; limit konsisten | Wrap/newline tidak hilang atau overflow | URL panjang, nama panjang, kutip, bullet, line break, bahasa campuran. F06 |
| M07 P-ui | R16-src: reply time | Input waktu respons sesuai kontrol reference | Nilai waktu dan satuannya didefinisikan | W/F menggunakan timing yang sama | Uji kosong/nol/normal/batas; distinguish waktu label vs delay playback. F07 |
| M08 E-src; P-ui | R7/R16-src: media/attachments | Sisip gambar via upload/library; label media | Asset reference, mime/size, label mapping preserved | Gambar dimuat pada pesan yang benar | Dua attachment berbeda tidak bertukar; broken media tidak menghentikan cerita. F12 |
| M09 E-src; P-ui | R7: mediaLabels | Label dalam dialog dapat merujuk aset | Dictionary map terpisah dari teks | Label dirender sebagai media sesuai source | Label unknown tampil fallback yang jelas dan tidak diam-diam dihapus. F12/F16 |
| M10 E-src; P-ui | Altverse: drafts/type-and-erase | Beberapa draft sebelum pesan final | drafts[] seluruhnya disimpan | Timing/reveal sama; bukan hanya drafts.first | Draft1 -> erase -> draft2 -> erase -> final; reader_name interpolasi. F06 |
| M11 E-src; P-ui | Altverse: atmosphere transition | Teks transisi dan pilihan SFX | atmosphere fields preserved | Efek berlaku saat initial/advance/choice entry | First scene dan target choice tidak melewati efek; mute bekerja. F06/F14 |
| M12 E-src; P-ui | R16-src: scene type selector delapan jenis | linear/choice/photo/call/x/note/instagram/mail | Explicit mapping dengan canonical Altverse | Efek semantic sama, tidak sekadar rename enum | Periksa semua tipe hasil save dari kedua editor. F06-F11 |
| M13 E-src; P-ui | R7: scene title/contact | Judul adegan, kontak tujuan, app | Stable references dan title | Kontak/app header cocok seluruh pesan | Dua kontak di app berbeda tidak memakai chat fallback yang sama. F06 |
| M14 E-src; P-ui | R7: scene next | Destination picker dengan label dan ID | Valid target; legacy next_scene alias eksplisit | Advance menuju destination benar | Reorder scene tidak mengubah destination. F07 |
| M15 E-src; P-ui | Target: insert/duplicate scene | Sisip di tengah/duplicate dengan ID baru | Tidak menimpa scene ID; edge policy eksplisit | Reader tidak mengalami loop tak sengaja | Duplicate scene yang punya choices; old path tetap utuh. F07/F16 |
| M16 E-src; P-ui | Target: delete scene | Lihat incoming/outgoing dependencies | No dangling destination setelah save/publish | Error jelas sebelum cerita dibaca | Hapus target branch; restore/retarget atau blok publish. F16 |
| M17 E-src; P-ui | Target: chat theme selection | Utama/sekunder dan app per scene | whatsapp/line/kakao/imessage canonical, alias aman | Default memakai app utama; app eksplisit menang | secondary none tidak berubah LINE saat load Flutter. F04/F06 |
| M18 P-ui | Target: empty/invalid input | Validasi field menurut scene type | Validasi Go sesuai W/F | Tidak ada bubble kosong akibat dokumen rusak | Scene photo tidak wajib text jika media sah; choice wajib pilihan/target sesuai policy. F16 |

## 5. Pilihan, percabangan, dan ending

| ID / status | Perilaku Jean/reference | Input author Altverse yang diperlukan | Persistensi Go yang diperlukan | Web / Flutter reader yang diharapkan | Acceptance dan fixture |
|---|---|---|---|---|---|
| B01 E-src/E-test; P-ui | R7: scene start | Pilih adegan awal | flow.start mengarah ID valid | Mulai di scene terpilih, bukan array pertama | Ubah urutan array tanpa mengubah start. F07 |
| B02 E-src; P-ui | R16-src: pilihan balasan | Text pilihan dan urutan | choices[] stabil | Pilihan muncul sesudah messages pembuka selesai | Jangan tersedia sebelum seluruh konteks dialog terbaca. F07 |
| B03 E-src/E-test; P-ui | R16-src: next scene after reply | Destination tiap pilihan | choices[].to valid dan preserved | Dua tombol menuju dua isi yang berbeda | Marker kiri A, kanan B; keduanya tidak maju linear ke scene sama. F07 |
| B04 E-src; P-ui | R16-src: responses per pilihan | Tambah/edit/reorder response me/them/media | choices[].responses[] lengkap | Response path terpilih saja muncul berurutan | Tidak menampilkan response opsi lain; last response selesai sebelum target gate. F07/F12 |
| B05 E-src/E-test; P-ui | R7/R16-src: ending influence/points | Nilai poin/pengaruh dengan label yang benar | point dan agregasi didefinisikan; jangan hardcode satu ending | Point accumulator sesuai pilihan | Jalur skor di bawah/sama/di atas threshold. F07/F08 |
| B06 E-src; P-ui | Target: choice gating | Pilihan belum dipilih tidak dapat dilewati begitu saja | Runtime state mencatat choice once | Tidak maju lewat Next untuk bypass wajib memilih | Double-tap tidak menggandakan poin/response. F07 |
| B07 E-src; P-ui | Target: graph error inspection | Highlight dangling IDs, duplicate IDs, unreachable/start error | Validation consistent | Reader tidak diberi graph invalid | Tampilkan nama adegan dan field yang harus diperbaiki. F16 |
| B08 E-src; P-ui | R7: ending dictionary | Tambah/rename/edit ending title/summary/lines | Map ending utuh dan ID stabil | Teks ending author ditampilkan, bukan blackout default | Tiga ending dengan marker berbeda. F08 |
| B09 E-src; P-ui | R7: single/multiple ending | Mode single dan konfigurasi threshold | Semantik deterministik dan tervalidasi | W/F memilih ending sama | Nol threshold tidak membuat ending selalu null; behavior reference perlu UI verification. F08 |
| B10 E-src; P-ui | R16-guide: ending chat/contact | Pilih contact target dan pesan ending | Reference contact/message lengkap | Ending menjadi pesan pada kontak yang benar | Owner/companion/group target tidak tercampur. F08 |
| B11 E-src; P-ui | R16-guide: ending existing Note | Pilih Note yang sudah ada | Stable note ID; tidak menduplikasi note | Note target terbuka/terungkap sesuai alur | Mengedit judul note tidak merusak ending reference. F08/F10 |
| B12 E-src; P-ui | R16-guide: ending Instagram | Pilih konten IG yang relevan | Stable app object reference | IG target yang tepat ditampilkan | Bukan hanya membuka feed awal atau fallback demo. F08/F10 |
| B13 E-src; P-ui | R7: endingPresentation | Pilih penyajian yang memang didukung | Nilai preserved dan versioned | Reader menghormati presentation | Scene ending text dan resolved ending map tidak saling mengabaikan. F08 |
| B14 E-src; P-ui | R7: incoming call gate | Caller/transcript/media dan next | Type call/alias normalized | Choice langsung menuju call memunculkan call pada W/F | Reject/accept/back/reopen tidak melewati scene wajib tanpa aturan. F09 |
| B15 E-src; P-ui | R16-src: wait for photo | Media target dan next | Photo gate reference lengkap | Foto terlihat sebelum next aktif sesuai reference | Image URL benar; konten scene.photo tidak berubah bubble kosong. F09/F12 |
| B16 E-src; P-ui | R16-guide: email receive/send | Sender/recipient/subject/body/attachment/direction | Mail scene tersedia pada contract atau adapter explicit | Aksi menerima/mengirim terwujud dan memajukan alur | Contract lokal saat ini belum memiliki scene mail; jangan membuang field. F11 |
| B17 E-src; P-ui | Target: replay/reset | Restart dari awal dengan konfirmasi | State runtime di-reset untuk revisi yang sama | points/choices/notes/app effects kembali baseline | Ulangi jalur A lalu B; ending A tidak bocor ke run B. F15 |
| B18 E-src; P-ui | Target: resume branch | Lanjutkan sesi lama | Current scene ID, message index, points, path, revision | Tutup/buka di tengah response kembali tepat | Current runtime tidak selalu mulai dari start lagi. F15 |

## 6. Aplikasi: konten eksplorasi, bukan pengganti cerita utama

| ID / status | Perilaku Jean/reference | Input author Altverse yang diperlukan | Persistensi Go yang diperlukan | Web / Flutter reader yang diharapkan | Acceptance dan fixture |
|---|---|---|---|---|---|
| A01 E-src; P-ui | R16-guide: main Scenes terpisah Apps > Chats & groups | Editor history/inbox terpisah dialog kejadian | conversations/history map, stable IDs | Eksplorasi arsip tidak memajukan main flow | Buka grup arsip sementara main scene menunggu pilihan; state tak berubah. F05 |
| A02 E-src; P-ui | R7: chat today/history | Pesan lama, date divider, timestamps | Preserve ordering/timestamps/source day | Histori dan pesan live menyatu tanpa overwrite | Marker ARSIP tetap saat marker LIVE ditambahkan. F05/F06 |
| A03 E-src; P-ui | R7: chat variants | WhatsApp/LINE/Kakao/iMessage sesuai plan | App ID alias tidak tercampur app_status | Tema/inbox/header benar di W/F | Test ID kakao dan legacy kakaotalk; messages alias imessage. F04/F05 |
| A04 P-ui | R7: WhatsApp Status | Isi/status contact dan media jika tersedia | App content tidak dibuang saat editor lain save | Tampilan status sesuai author | Jangan menyimpulkan status didukung hanya dari label paket. F10 |
| A05 E-src; P-ui | R7: mail content | Folder/thread/rows sesuai model aktual | mail map/array dipertahankan | Inbox/detail email dapat dijelajahi | Main mail scene menambah/membuka email yang benar. F11 |
| A06 E-src; P-ui | R7: maps places/recents | Nama tempat, detail, riwayat | apps.maps lengkap | Lokasi author, bukan lokasi aktual pengguna | Pilih recent membuka place yang tepat; tidak mengubah main flow. F11 |
| A07 E-src; P-ui | R7: clock alarms/world clocks | Multiple alarms/cities | apps.clock utuh | Jam cerita/world clock sesuai data author | Disabled alarm tetap tersimpan; format waktu konsisten. F11 |
| A08 E-src; P-ui | R7: music title/note/tracks/playlistUrl | List tracks dan metadata, playlist link | apps.music utuh dan URL divalidasi | Reader memainkan/menampilkan yang didukung secara jelas | Jangan selalu menampilkan soundtrack generik. F11/F12 |
| A09 E-src; P-ui | R7: Notes | Title/body/ID/locked flag | Note IDs stabil, semua content preserved | Locked/unlocked note benar | note_unlock memilih note tertentu, bukan selalu default ID 1. F10 |
| A10 E-src; P-ui | R7: phone calls/busy/declined/after/other | Call log dan respons scripted | Seluruh phone object utuh | Call log/dialer/gate memakai data author | Nomor/kontak lain mendapat scripted result, bukan tindakan telepon perangkat nyata. F09 |
| A11 E-src; P-ui | R7: camera photo/video/start | Aset foto/video memory | R2 pointer metadata; no bytes DB | Camera memory yang ditulis muncul | Foto/video berbeda dari album galeri; unsupported media fallback jelas. F12 |
| A12 E-src; P-ui | R7: Photos sections/savedStory | Album, item, caption, order | sections[] bukan dibuang menjadi flat subset | Album/detail/zoom sesuai content | Ubah satu caption tanpa kehilangan album lain/savedStory. F10/F12 |
| A13 E-src; P-ui | R7: X self/posts | Profile dan post fields | apps.social.self/posts preserved | Profile/avatar/handle/post author | Post scene menambah pada profile yang benar. F10 |
| A14 E-src; P-ui | R7: X profiles/messages/notifications/linkedPosts | Editor masing-masing koleksi | Preserve full social structure | Interaksi membuka objek terkait | Tidak mengganti dengan fallback dummy atau angka hardcoded. F10 |
| A15 E-src; P-ui | R7: browser articles/searches | Artikel dan search history | apps.browser utuh | Reader dapat membaca artikel/history | Safari tidak hanya menjadi menu lompat checkpoint. F11 |
| A16 E-src; P-ui | R7: weather narrative/hours/days | Kota/temp/condition/summary, hourly/daily | Semua weather fields utuh | Data fiksi author; widget konsisten | Edit cuaca tidak mengambil API prakiraan nyata. F11 |
| A17 E-src; P-ui | R7: calendar events per date | Multiple events dan tanggal | apps.calendar utuh | Agenda sesuai author | Bukan hanya story date dan judul checkpoint aktif. F11 |
| A18 E-src; P-ui | R7: Instagram profile/posts | Username/name/bio/avatar/counts/media/caption | apps.instagram lengkap | Feed dan profil author | Kosong berarti kosong, bukan menampilkan karakter/demo asing. F10 |
| A19 E-src; P-ui | R7: IG reels/stories | Koleksi media + metadata yang memang tersedia | Preserve reels/stories arrays | Reader sesuai tipe media | Navigasi, progress, close/back tidak mengubah main flow tanpa trigger. F10/F12 |
| A20 P-ui | R7: voice memos | List memo, title, duration/audio jika source mendukung | Map app ber-version; media pointer | Play/pause/scrub/akhir sesuai dukungan | Voice Memos tidak ada di contract lokal saat ini; keputusan capability diperlukan. F11/F12 |
| A21 P-ui | R7: journal | Detail/journal story yang tersedia | Meta/content journal tidak hilang | Info cerita dapat dibaca ulang | Jangan campur bio karakter dengan deskripsi utama. F01/F11 |
| A22 E-src; P-ui | R7: TikTok | Editor fields aktual setelah UI diverifikasi | apps.tiktok preserved | Konten yang didukung tampil, bukan icon-only | Plan-gated: tandai pending bila akun tidak punya akses, jangan klaim diuji. F10/F18 |
| A23 E-src; P-ui | R7: YouTube | Video, title/channel/stats/URL sesuai model source | apps.youtube dan media pointer | Video benar jika playable; fallback jelas | Layar dengan tombol Play dekoratif belum lulus. F10/F12 |
| A24 E-src; P-ui | R7: Shopee | Produk/order/delivery fields sesuai source | apps.shopee lengkap | Status/riwayat author terbaca | Resi tidak selalu hardcoded; tidak membuat transaksi nyata. F10 |
| A25 E-src; P-ui | R7: bank/e-wallet | Saldo/riwayat/transfer fiksi sesuai source | apps.bank/wallet preserved | Data cerita yang ditulis author | Tidak memakai jumlah default atau membuka pembayaran nyata. F10 |
| A26 E-src; P-ui | Altverse: FaceTime | Caller/video/avatar/transcript | facetime fields/aliases | W/F hasil panggilan konsisten | W punya state khusus, F belum; perlu parity sebelum control didukung penuh. F09 |
| A27 E-src; P-ui | Target: catalog capabilities | Status tiap app editor/renderer/plan jelas | Kontrak metadata capability tidak sekadar nama app | App disabled/missing dinyatakan jelas | Contract lokal 24 apps, TS 25 termasuk settings; beda katalog harus disengaja/didokumentasi. F18 |
| A28 P-ui | R7: planned apps | Jangan tampilkan planned sebagai fitur hidup | Preserve unknown jika draft berasal versi baru | Unsupported label dan fallback tidak merusak cerita | Weverse/POV/transport/dating/custom-domain bukan klaim tersedia dari recon lama. F18 |

## 7. Media, rincian form, dan interaksi editor

| ID / status | Perilaku Jean/reference | Input author Altverse yang diperlukan | Persistensi Go yang diperlukan | Web / Flutter reader yang diharapkan | Acceptance dan fixture |
|---|---|---|---|---|---|
| I01 E-src; P-ui | Target: upload native Altverse | File picker/progress/retry/cancel | Multipart Go -> validated R2 -> lightweight reference | Media sama di semua consumers | Upload gagal tidak mengganti referensi lama menjadi kosong. F12 |
| I02 P-ui | Target: multiple attachments | Reorder/remove/add attachment | IDs/order/metadata preserved | Urutan media benar | Hapus item tengah tidak menghapus file yang dipakai scene lain. F12/F16 |
| I03 P-ui | Target: reuse asset | Pilih asset existing di dua app | Reference integrity/refcounts sesuai sistem | Asset tetap tampil pada kedua lokasi | Menghapus satu pemakaian tidak merusak yang lain. F12 |
| I04 P-ui | Target: media URL migration | Import source assets ke R2 milik project dengan izin | Jangan simpan path assets/... yang tidak resolvable | Semua media bisa dibaca dari snapshot | Fixture asli memakai aset asli/placeholder lokal jelas, tidak hotlink aset privat reference. F12 |
| I05 E-src; P-ui | Target: input dirty state | Indikator unsaved, perubahan field, cancel/back | Draft revision tidak maju tanpa edit sah | Reader tidak berubah saat form dibatalkan | Cancel modal tidak commit; Save tidak double-submit. F13 |
| I06 P-ui | Target: keyboard/focus/accessibility | Labels/focus/tab order/error focus | Tidak ada perubahan data akibat focus | Form dapat diselesaikan keyboard/touch | Mobile keyboard tidak menutup tombol/pesan validasi; screen reader label jelas. F14 |
| I07 P-ui | Target: numeric/list parsing | Counter/timing/points typed input | Nilai bukan NaN/string ambigu | Semantik angka sama W/F | Kosong, negatif, decimal, overflow, locale separators ditangani eksplisit. F07/F16 |
| I08 P-ui | Target: confirm destructive editor action | Konfirmasi template overwrite/reset/delete item | Mutasi hanya objek yang diotorisasi | Snapshot published tetap aman | Dialog menyebut objek konkret; Cancel menjaga semua input. F16 |
| I09 P-ui | Target: constrained viewport | Layout ponsel/desktop; editor/preview toggle | Tidak ada hilang state saat orientation/resize | Preview rasio/scroll readable | Uji teks panjang, zoom, screen keyboard, portrait/landscape. F14 |
| I10 P-ui | Target: feedback errors | Error persis field/request, retry bisa dilakukan | Failed writes tidak dianggap saved | Reader tetap menggunakan versi sah | Simulasikan validation error/timeout/401/conflict tanpa error generik yang menutupi perubahan. F13/F16 |

## 8. Save, recovery, versi, publish, dan kelanjutan

| ID / status | Perilaku Jean/reference | Input author Altverse yang diperlukan | Persistensi Go yang diperlukan | Web / Flutter reader yang diharapkan | Acceptance dan fixture |
|---|---|---|---|---|---|
| S01 E-src; P-ui/P-persist | R7: autosave lokal | Status saving/saved/unsynced akurat | Local draft ID/account/revision; belum harus server write | Tidak mengubah published reader | Tutup tab/app setelah edit, buka kembali, draft pulih utuh. F13 |
| S02 E-src; P-ui/P-persist | R7: sync server | Save now/manual retry | Canonical full document disimpan R2 | Preview setelah reopen sama | Semua field, unknown extensions, media refs survive. F13/F16 |
| S03 E-src; P-ui/P-persist | R16-guide: Retry sync | Tombol retry untuk draft gagal | Idempotent save; revision conflict jelas | Published A tetap utuh | Timeout lalu retry tidak membuat duplicate episode/project. F13 |
| S04 P-ui/P-persist | R16-guide: Keep changes as new draft | Recovery membuat draft baru | ID baru; sumber tidak ditimpa | Progres/snapshot sumber terpisah | Buat salinan dari konflik tanpa kehilangan edit lokal. Pending quota reference. F13/F17 |
| S05 E-src; P-ui/P-persist | R7: akun berubah, local draft tetap | Pesan identity conflict, pilihan recovery | Draft cache per akun/serial/episode | Tidak memuat progres/draft akun lain | Login akun B tidak menulis draft A. F13/F15 |
| S06 P-ui/P-persist | R7: IndexedDB blocked multi-tab | Status blocked dan petunjuk konkret | Coordination/optimistic concurrency | Tidak ada last-write-wins diam-diam | Dua tab mengedit scene sama; conflict dapat dipulihkan. F13 |
| S07 E-src; P-ui/P-persist | Target: no-op roundtrip | Buka lalu save tanpa edit | Deep semantic equality, preserve absent/null/false/0 | Reader tidak berubah | V2 flow-only tetap flow-only; tidak dibuat checkpoint contoh. F16 |
| S08 E-src; P-ui/P-persist | Target: patch satu field | Edit satu judul | Unedited siblings/extensions preserved | Perubahan terbatas pada maksud author | JSON semantic diff hanya field target/revision sah. F16 |
| S09 E-src; P-ui/P-persist | Target: partial request failure | Save status tidak mengaku semua sukses | Transaksi dokumen/revision atau recovery konsisten | Tidak ada phone baru + script lama | Gagalkan request kedua setelah series save; kondisi dapat dipulihkan. F13 |
| S10 E-src; P-ui/P-persist | R16-guide: draft terpisah published | Label Save draft berbeda Publish/Update published | Draft pointer dan published snapshot terpisah | Reader melihat A selama draft B diedit | Gap saat ini: PATCH au_script yang sama membuat published content berubah. F13 |
| S11 E-src; P-ui/P-persist | R16-guide: Publish snapshot | Review status, publish setelah validation | Atomic snapshot phone/cast/script/revision | Reader mendapat satu versi konsisten | Broken target/assets ditolak; A tetap utuh jika publish B gagal. F13/F16 |
| S12 E-src; P-ui/P-persist | R16-guide: Update published story | Aksi eksplisit update, status current revision | Advance published pointer sesudah sukses | New readers mendapat B; existing state policy jelas | Save B saja tidak terlihat; Update B baru mengubah live. F13/F15 |
| S13 E-src; P-ui/P-persist | R7: slug validation/immutability | Slug availability, contoh, error spesifik | Format/uniqueness/immutability policy satu sumber | Link lama berperilaku sesuai policy | First publish, duplicate slug, rename after publish diuji; jangan mengasumsikan sama dari field UI saja. F01/F13 |
| S14 E-src; P-ui/P-persist | R7: revision saat struktur berubah | Revision otomatis/explicit sesuai keputusan | Document revision dan published revision beda bila draft maju | Resume migrasi/reset jelas | Rename teks tidak harus reset; hapus scene yang sedang dibaca tidak crash. F15/F16 |
| S15 E-src; P-ui/P-persist | Target: eligibility Altverse | Status series/episode, harga, author access tetap native | Publish gate/entitlements tidak dilewati | Reader tetap memakai akses/purchase yang sudah berlaku | Flow editor tidak mengganti aturan native dengan model gratis reference. F18 |
| S16 E-src; P-ui/P-persist | R16-src: continuation | Copy/baseline yang jelas untuk episode selanjutnya | Distinct IDs/snapshot; no mutation episode lama | Episode 1 dan 2 menyambung dengan benar | State ending episode 1 menjadi input episode 2 hanya menurut aturan explicit. F17 |
| S17 E-src; P-ui/P-persist | Target: backward compatibility | Buka dokumen v1 checkpoint | Normalisasi additive tanpa data loss | Dokumen lama tetap readable | Save dari editor baru tidak mengubah sisi/sender/opsi/media lama. F16 |
| S18 E-src; P-ui/P-persist | Target: future fields | Platform lama membuka doc yang lebih kaya | Unknown fields preserved at all levels | Pembaca yang mendukung tetap melihatnya | sentinel di root/device/app/scene/message/choice/ending tetap setelah W->F->W. F16 |

## 9. Test Rig dan reader parity

| ID / status | Perilaku Jean/reference | Input author Altverse yang diperlukan | Persistensi Go yang diperlukan | Web / Flutter reader yang diharapkan | Acceptance dan fixture |
|---|---|---|---|---|---|
| R01 E-src/E-test; P-ui | R16-guide: Try as reader | Buka preview dari draft aktif | Tidak perlu publish; schema adapter sama | Preview memakai data tersimpan/sementara yang benar | Field editor yang diubah tampil tanpa reset seluruh state yang tidak perlu. F14 |
| R02 E-src/E-test; P-ui | Target: preview isolated | Exit/restart tidak mengubah route/draft | isTestRig tidak menulis reader progress | Test Rig tidak mencemari sesi baca | Hook Web sudah diuji; rendered network log W/F masih pending. F14 |
| R03 E-src; P-ui | Target: snapshot parity | Preview snapshot hasil proyeksi canonical | Go projection identik dengan adapter preview | Hidden/PIN/cast/apps/jam sama dengan published reader | Membandingkan raw legacy preview saja tidak cukup. F14/F16 |
| R04 E-src; P-ui | R7: free exploration | Navigate home/app/back/notification | State scene terpisah navigation app | Eksplorasi tidak advance tanpa scene action | Main choice tetap menunggu setelah berpindah empat app. F05/F14 |
| R05 E-src; P-ui | Target: all entry paths | Initial scene, advance, choice, resume | Runtime transition satu semantik | Effects/call/photo/ending konsisten | Target choice memicu efek yang sama seperti next biasa. F07/F09 |
| R06 E-src/E-test; P-ui | Target: checkpoint resume | Save posisi lokal/server | Versioned progress; account isolation | Resume checkpoint tepat | Web fallback GET tersedia hanya jika local empty; test ini lulus, konflik local/remote belum. F15 |
| R07 E-src; P-ui | Target: graph resume | Scene/message pointer/points/path | Payload progress graph lengkap | W->F dan F->W lanjut di cabang yang sama | Gap saat ini menyimpan indeks checkpoint saja. F15 |
| R08 E-src; P-ui | Target: exit/back | Tombol kembali dan konfirmasi yang jelas | Save progress sesuai policy | Kembali ke serial benar, tidak kehilangan draft | Preview Back berbeda dari keluar reader produksi. F14/F15 |
| R09 P-visual | User: realism dan kecil-detail | HP UI referensi desain terbaru | N/A | W/F app skins/icon typography/spacing animasi konsisten | Golden screenshots per state, ukuran, theme, device; parent menentukan reference desain. F14 |
| R10 P-ui | Target: keyboard/audio/accessibility | Reader controls dapat dioperasikan | No unauthorized hardware actions | Audio obey mute; reduced motion; focus/back usable | FaceTime/phone/bank fiksi tidak membuka panggilan/pembayaran nyata. F09/F14 |

## 10. Permintaan cakupan cerita asli lokal

Parent sedang menyusun cerita asli lokal. Matriks ini tidak menyalin cerita reference dan tidak meminta menulis ke workspace yang penuh. Gunakan marker pencarian unik agar setiap field dapat ditelusuri; nama/narasi bebas mengikuti konsep cerita parent. Berikut paket coverage yang harus disertakan atau ditandai tidak tercakup.

| Fixture | Konten minimum yang diminta | Bukti/hasil yang perlu direkam | Status |
|---|---|---|---|
| F01 Identitas | Judul/deskripsi/city/district, internal ID stabil, slug calon berbeda; series + episode | JSON asli, route/context, capture tiap langkah | Pending local fixture final; P-ui |
| F02 Phone | Jam 00:00 dan variasi 09:41/23:59, date, PIN test dengan leading zero, clue, 2 wallpaper, theme/frame/font/name/pageTitle | Nilai sebelum/sesudah reload, screenshot lockscreen/home | Pending |
| F03 Cast | Owner, companion, 2 orang, 1 grup; stable IDs; avatar/bio; reader_name | Rename satu orang; semua references tetap ID yang sama | Pending |
| F04 Home | Home/dock penuh, satu hidden app yang tetap berisi data, satu locked, weather/calendar widgets, unread | Order arrays serta screenshot W/F per zone | Pending |
| F05 Arsip | Grup arsip + chat personal lama berisi petunjuk, berbeda dari main story | Buka arsip tanpa mengubah scene ID/score | Pending |
| F06 Messages | Scene dengan minimal 3 messages me/them, multiline, timestamp, 2 drafts, transition, attachment | Urutan rendered text dan media sebelum pilihan | Pending |
| F07 Graph | Tiga jalur pilihan dengan marker berbeda, point values berbeda, responses dua arah, reconvergence, reorder scene | Traversal A/B/C, scene sequence, points, response order | Pending |
| F08 Endings | Minimal 3 ending: contact chat, existing Note, IG target; threshold/single-ending variations | Endpoint path dan screenshot ending yang sebenarnya | Pending |
| F09 Gates | Choice langsung menuju call, photo gate, FaceTime Altverse jika diuji; caller/transcript/media | Before/after accept/reject/close dan target scene | Pending |
| F10 Social/content | IG profile/posts/stories/reels, X profile/posts/messages, notes locked/unlocked, albums; TikTok/YouTube/Shopee/bank bila bisa | Marker data author per permukaan; tidak ada fallback demo tak diinginkan | Pending; gated reference apps tetap pending bila tak berhak |
| F11 Utility/email | Mail receive/send, maps, clock, music, weather, calendar, browser; voice/journal coverage bila tersedia | Isi utility tetap terbaca setelah save platform lain | Pending |
| F12 Media | Avatar, portrait/landscape image, multi attachment, reusable asset, audio/video jika dukungan ada; invalid media case lokal | References, dimensions, MIME/size, safe fallback; no private reference assets | Pending |
| F13 Save/recovery | Published marker VERSION_A; local draft marker VERSION_B; timeout/conflict/retry scenarios | Reader tetap A sampai Update published B berhasil | Pending; jangan publish tanpa scope/slot yang sah |
| F14 Preview/visual | Semua layar phone dan setiap jenis scene pada desktop/mobile/light/dark | Screenshots/video, input path, app version/viewport | Pending provider browser/device |
| F15 Progress | Tutup saat message ke-2, setelah choice, selama call gate, sebelum ending; pindah W/F | Local/server payload graph, revision, resumed scene/score | Pending |
| F16 Preservation/invalid | v1 fixture; v2 flow-only; unknown sentinel pada tiap tingkat; dangling edge; absent/null/false/0/empty variants | Semantic diff serta error yang spesifik | Pending runtime; source gaps sudah E-src |
| F17 Duplicate/continue | Duplikat dan episode 2 dengan phone state berbeda serta cast sama | Source tidak berubah; new IDs; episode 1 snapshot tetap | Pending slot dan implementasi |
| F18 Quota/capability | Batas app/scene/checkpoint sesuai plan, known unsupported app/scene | Aksi diblokir tanpa loss; capability labels jujur | Pending hands-on; tidak membeli/upgrade paket otomatis |

Satu cerita lengkap dapat dibagi menjadi beberapa episode fixture bila melewati batas Altverse yang berlaku. Kontrak lokal mendefinisikan free max_scenes 15 dan max_checkpoints 3; test fixture tidak boleh mengasumsikan semua akun bebas batas. Pengujian seluruh aplikasi juga tidak dapat disebut selesai jika reference memblokir aplikasi berbayar pada akun Free. Buat daftar coverage yang belum bisa dibuka, bukan memakai sample/cerita lama sebagai tempat overwrite.

Struktur jalur yang disarankan untuk menjaga fixture mudah diaudit: start messages -> choice A/B/C -> call/photo/email gate -> reconverge -> aksi aplikasi -> choice final -> ending contact/Note/IG. Histori eksplorasi berada di Apps > Chats & groups dan tidak dimasukkan menjadi scene main story hanya supaya terlihat ada.

## 11. Evidence yang wajib diambil ketika UI tersedia

Untuk setiap baris yang dijalankan, catat ID case, waktu, platform/browser/app version, ukuran viewport, account plan tanpa data rahasia, story/episode test ID, input persis, expected, observed, screenshot/video, status pass/fail/blocked, serta JSON before/after yang disanitasi. Jika blocked, catat kontrol dan penyebab konkret. Hindari menangkap token/cookie/header sesi/PIN rahasia pada screenshot/log.

Urutan uji minimal: create draft baru yang diotorisasi -> details/device/home -> cast -> main scenes -> exploration apps -> branch/ending -> preview setiap jalur -> manual save/reopen -> cross-platform edit -> local recovery -> publish snapshot -> update draft tanpa publish -> update published -> duplicate/continuation. Stop pada quota/provider blocker dan pertahankan data yang sudah ada.

Syarat kecil-detail: ambil keadaan kosong/terisi/loading/error/disabled/selected untuk setiap control; periksa fokus dan caret, placeholder/helper text, label, counter, urutan tab, menu overflow, dropdown keyboard, modal close/cancel, double-tap, picker upload, hover/focus/pressed, wrap/truncation, scroll restore, back navigation, dan informasi saved/unsaved. Daftar ini adalah checklist observasi, bukan klaim semua state tersebut ada dalam reference.

## 12. Apa yang sudah executed

| Verifikasi | Hasil | Batas kesimpulan |
|---|---|---|
| Source audit WS/FS/WP/FP, normalizer, projection, save/read repository chain | E-src; selesai; lihat laporan audit terkait | Static, tidak berarti UI atau data produksi sudah direproduksi |
| Node: lib/au-schema.test.ts + components/reader/modern-phone-player.test.cjs | E-test; 51/51 lulus, 9 suites | Schema/helper/shallow hook; efek fetch studio sengaja tidak dijalankan harness |
| Flutter: modern_player_flow_test.dart + modern_studio_wizard_test.dart + au_modern_player_test.dart | E-test; 23/23 lulus | Dua test di file campuran menguji Classic; wizard test hanya konstanta; bukan full v2 server roundtrip |
| Hands-on membuat cerita Jeanverseis | Pending | Draft quota dan provider browser belum memungkinkan; tidak menyentuh cerita yang sudah ada |
| Hands-on all-feature Altverse save/reopen/publish dan W/F visual parity | Pending | Belum dijalankan sebagai bagian matriks ini |

Kesenjangan yang sudah mempunyai bukti E-src dan harus menjadi gate pertama: v2 roundtrip loss; wrong/default hydration; cast Flutter tidak diteruskan; app_status tidak survive Go normalization; UI branching masih linear; messages[] tidak dimainkan; ending map tidak dirender penuh; main vs exploration belum terpisah; graph progress belum dipulihkan; save pada published episode menulis document yang dibaca reader. Semua penilaian UI/Persist tetap pending sampai evidence nyata direkam.
