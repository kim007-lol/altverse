# Audit Kode AU Modern Studio dan Reader

Tanggal: 16 November 2026. Cakupan: working tree lokal Go, Next.js, Flutter. Status: penelitian dan audit, belum implementasi.

## Kesimpulan

Altverse sudah mempunyai editor checkpoint, simulasi HP, PIN, beberapa konten aplikasi, save/publish, kontrak v2, serta runtime cabang dasar. Namun alur author aktif belum setara dengan Jeanverseis. Masalah terbesar bukan tampilan: editor aktif menulis ulang subset dokumen lama, sehingga save/reopen berisiko menghilangkan flow v2, konfigurasi perangkat, konten aplikasi, dan karakter. Memasang widget v2 tanpa memperbaiki jalur dokumen tidak menyelesaikan masalah ini.

Urutan paling aman adalah menjamin preservasi dokumen dan menetapkan kepemilikan HP serial/episode, kemudian menyamakan editor, adapter reader, dan Test Rig. Klaim bahwa katalog skema atau tes hijau berarti seluruh opsi siap dibaca tidak didukung oleh kode.

## Metode dan batas bukti

- Audit sumber aktual, termasuk perubahan working tree yang sudah ada, bukan hanya HEAD Git. Berkas yang sudah diubah pihak lain tidak disentuh.
- Dasar target: docs/REFERENSI-AU-JEANVERSEIS.md, docs/AU_STUDIO_KNOWLEDGE_DAN_STATUS.md, dan rencana 7 serta 9 November 2026. Dokumen diperlakukan sebagai maksud produk, bukan bukti implementasi.
- Label **working** berarti jalur yang bersangkutan tersambung pada kode atau tes terarah; **partial** berarti ada bagian tersambung tetapi kontrak/persistensi/paritas belum lengkap; **missing** berarti tidak ada jalur author aktif yang ditemukan.
- Temuan bug berlabel **static** adalah penelusuran fungsi dan payload, belum reproduksi melalui akun/server nyata. Tes berlabel **executed** dijalankan pada 16 November 2026.
- Tidak ada perubahan aplikasi, migrasi, data produksi, save/publish nyata, atau akses nilai cookie/secret. Satu-satunya berkas yang dibuat audit ini adalah laporan ini.

Singkatan lokasi: WS = web_app/app/author/episodes/[id]/modern-studio/page.tsx; WP = web_app/components/reader/modern-phone-player.tsx; FS = frontend/lib/features/author/screens/modern_studio_screen.dart; FP = frontend/lib/features/reader/widgets/modern_phone_player.dart. Nomor sesudah titik dua adalah nomor baris pada working tree yang diperiksa.

## Temuan prioritas

### P0-1. Save dari editor aktif tidak mempertahankan dokumen v2

**Static, kedua platform.** WS:231 membaca hanya script.checkpoints. WS:255 membangun phone baru dari state form terbatas, dan WS:284 membangun script baru berisi checkpoints serta empat array aplikasi. Tidak ada spread dokumen asli, format_version, flow, meta, home_screen, atau map apps. FS:175 membaca field phone datar; FS:253 membaca hanya checkpoints. Bila tidak ada checkpoint, FS:271 bahkan membuat percakapan contoh. FS:287 dan FS:323 kemudian membangun payload pengganti.

Backend tidak menggabungkan data lama yang tidak dikirim: backend_golang/services/series_service.go:466 menyimpan pengganti phone dan episode_service.go:547 menyimpan pengganti script. Perlindungan normalizer v2 yang mengembalikan JSON utuh di backend_golang/pkg/modernau/normalize.go:45 tidak dapat menyelamatkan field yang sudah dibuang editor sebelum request.

Dampak: author membuka cerita yang hanya mempunyai flow, mengubah satu field, lalu Simpan; alur cabang asli tidak dikirim lagi. Konfigurasi/isi aplikasi yang tidak dikenal form ikut hilang. Ini harus diperbaiki sebelum migrasi massal UI atau membuka authoring baru.

Pembedaan penting: normalizer TypeScript mempertahankan v2 apa adanya (web_app/lib/au-schema.ts:447,530), tetapi WS hanya mengimpor validatePasscode, bukan memakai model itu sebagai state editor (WS:23). Model Dart juga belum dipakai FS. Selain itu, PhoneDoc.toJson dan ScriptDoc.toJson Dart membangun map field yang dikenal saja (frontend/lib/features/author/models/au_modern_schema.dart:869,942). Menghubungkan model Dart tanpa penyimpanan field tambahan masih dapat membuang extension/future fields.

### P0-2. Reload biasa sudah mengubah konfigurasi dan cast

**Static.** Go menormalisasi phone ke device/apps v2 ketika save (series_service.go:468); author membaca dokumen R2 apa adanya (series_service.go:129), tanpa proyeksi reader. WS:187 membaca dev.clock dan dev.date, padahal field v2 adalah start_minute/start_date; WS:224 hanya membaca array aplikasi datar. WS:195 memetakan semua chat_app selain messages ke whatsapp. State secondaryChatApp dan allowReaderName mempunyai default tetapi tidak dihidrasi dari dokumen pada efek load WS:149-240.

FS:175-227 hanya membaca konfigurasi datar. Akibatnya dokumen v2 yang kembali dari server dapat muncul sebagai nilai default HP. Aplikasi yang berada di apps tidak dibaca loader FS:240-250.

Cast Flutter mempunyai putus sambungan lain: FS:313 sengaja tidak memasukkan characters ke phone karena disimpan dalam kolom serial tersendiri. Namun navigasi Modern di frontend/lib/features/author/screens/episode_management_screen.dart:707 hanya memberikan initialPhoneConfig dan initialAuScript; _characters yang sudah dimuat pada :65 tidak diberikan. FS:229 hanya membaca cfg.characters dan lalu menggunakan cast default. Test Rig FS:662 juga tidak memberikan parameter characters kepada player. Menyimpan kembali dapat mengganti cast serial yang benar dengan cast default. Web reader juga mengambil characters terpisah tetapi tidak memberikannya pada ModernPhonePlayer (web_app/components/reader/reading-view.tsx:546); WP hanya mencari cfg/script.characters pada :275. Web menyalin cast ke phone saat save, sehingga perilakunya bergantung pada asal dokumen, berbeda dari Flutter.

### P0-3. Pilihan app hidden/locked hilang melalui backend

**Static.** Kedua editor menyediakan active/locked/hidden melalui app_status (WS:890-926; FS:1094-1130). Preview membacanya langsung (WP:239,595,794; FP:1220-1239). Tetapi normalizer hanya menggunakan app_status untuk menebak ID chat (backend_golang/pkg/modernau/normalize.go:196-246); status setiap aplikasi tidak disimpan. Proyeksi reader kemudian membangun app_status sebagai map chat -> nama chat app (backend_golang/pkg/modernau/project.go:99), bukan status visibility/lock.

Dampak: aplikasi yang tampak tersembunyi/terkunci di Test Rig dapat tampak aktif setelah save dan read. Jangan menyebut hide sebagai proteksi privasi; target Jeanverseis sendiri hanya menjadikannya penataan ikon.

### P1-1. HP bersifat milik serial, walaupun diedit dari episode

**Static, keputusan produk perlu eksplisit.** WS:305 dan FS:369 menulis phone_config + characters ke serial. WS:317 dan FS:382 menulis hanya au_script ke episode. Reader mengambil phone serial (backend_golang/controllers/reader/reading_controller.go:408-414). Model input Episode tidak mempunyai phone override (backend_golang/services/episode_service.go:19-40).

Dampak: mengubah pemilik, PIN, wallpaper, feed IG/X, notes, atau photos ketika membuka episode B dapat mengubah pengalaman episode A. Duplikasi array aplikasi di script tidak memberikan isolasi konsisten: WP:256-261 membaca konten aplikasi dari phone config. FP:3386,3519,3625,3707 memprioritaskan phone config dan baru memakai array script bila key phone null/absent; jadi fallback Flutter ada, tetapi konten phone serial tetap menang ketika terisi. Template/continuation perlu batas yang jelas antara dunia/HP bersama dan snapshot isi episode.

Save juga terdiri atas dua request berurutan. Bila serial berhasil dan episode gagal, phone global sudah berubah tetapi script belum (WS:303-329; FS:359-404). Publish selalu memanggil save dulu (WS:340; FS:413), sehingga kegagalan ini juga relevan saat publikasi.

### P1-2. Branching di editor aktif adalah pilihan balasan linear

**Static.** WS:1212 memberi label Branching, tetapi WS:489 membuat pilihan hanya dengan text tanpa to, point, atau responses. Klik pilihan pada checkpoint hanya menjalankan advanceScene (WP:1981). FS:2496-2514 juga membuat pilihan text/options tanpa destination; FP:3056 selalu maju. Story Map WS:1125 dan FS:1805 adalah daftar checkpoint berurutan, bukan graph scene dan edge.

AuFlowEditor ada tetapi tidak dipakai di FS; pencarian seluruh frontend/lib hanya menemukan definisinya di widgets/au_flow_editor.dart. Widget itu sendiri baru menyediakan tambah scene chat dan pengubahan target untuk choices yang sudah ada (:40-51,143-170), belum sebuah editor lengkap messages, choice responses, points, endings, photo/call.

Dampak: dua pilihan yang seharusnya menuju kejadian berbeda justru meneruskan urutan yang sama. Template memberi next_scene namun runtime checkpoint tidak memakainya (WS:427; FS:536). Pada flow type reply_choices, Flutter juga melewati _chooseFlow karena cabang render khusus :3019-3058 memanggil advance; canonical type choice memakai _chooseFlow pada :3277.

### P1-3. Runtime graph ada, tetapi konten flow dan ending belum lengkap pada layar reader

**Static dengan helper tested.** TS createFlowRuntime (web_app/lib/au-schema.ts:799) dan Dart FlowRuntime (frontend/lib/features/reader/widgets/modern_player_flow.dart:39) mendukung start, next, choice.to, points, dan satu resolvedEnding berdasarkan ambang. Keduanya memilih ending pertama menurut urutan kunci bila threshold positif tercapai, bukan pemilihan ending lengkap; single_ending dan ending_presentation tidak menentukan presentasi.

WP:394 dan FP:1333 membungkus current scene sebagai satu item. Renderer bubble membaca sc.text/content (WP:1939) atau sc['text'] (FP:2846), bukan memainkan scene.messages[]. Karena struktur inti Jeanverseis menyimpan beberapa pesan dalam scene.messages, scene sah dapat menampilkan bubble kosong dan pilihan tanpa percakapan pembukanya. Tidak ada handler foto scene yang memakai scene.photo di layar Modern yang diaudit.

resolvedEnding tidak dibaca komponen player. Layar ending menggunakan text scene/default saja (WP:3562; FP:1373,1495); title, summary, lines, message/panel presentation dari map endings belum dirender. Choice responses dasar ada (WP:1960-2035; FP:1361), tetapi Web choice menuju call hanya mengecek ending, tidak applySceneEffects pada target (:1975), sedangkan Flutter _chooseFlow memicu call (:1377).

### P1-4. Progres graph belum bisa dilanjutkan

**Static.** Payload lokal/server menyimpan checkpoint_idx, revealed_messages, PIN, app, notes; tidak menyimpan current flow scene ID, points, resolved ending, atau lintasan choice (WP:483-527; FP:1112-1123,1158-1168). Membuka ulang membangun runtime dari scene start lagi. State pilihan lokal berbasis indeks checkpoint juga bukan identitas graph yang stabil.

Koreksi dokumen status: working tree Web sekarang sudah GET au-progress saat localStorage kosong (WP:441-467) dan tesnya lulus. Jadi pernyataan KB bahwa Web sama sekali belum GET progress sudah tidak sesuai kode yang diaudit. Tetapi prioritas lokal mengabaikan server jika ada state lokal, dan tidak satu pun jalur itu memulihkan graph/revision.

## Matriks alur author aktif

| Area target | Next.js aktif | Flutter aktif | Implikasi / bukti |
|---|---|---|---|
| Identitas cerita/meta | partial: episode title display; setup HP | partial: judul berasal route | Tidak ada editor lengkap meta.id/title/city/district/description di studio; metadata serial dikelola layar terpisah. WS:61,156; FS:22-27. |
| Wizard lima langkah setara reference | partial: Setup, Cast, Checkpoints, Apps, Test Rig | partial: Setup, Cast, Tulis, Apps, Publish | Konstanta kModernStudioSteps benar, tetapi TabBar nyata masih Apps di langkah 4. FS:13,652-680. Tombol chip di publish membuka Test Rig (:2574). WS:41. |
| Device dasar | working dalam sesi: owner/jam/tanggal/PIN/clue/wallpaper/theme | working dalam sesi: field sejenis | Save/reopen v2 partial sebagaimana P0. |
| Device lengkap | missing: name/page title/frame/font dan unread editor | missing di screen aktif; widget tersendiri ada | AuDeviceEditor:115-264 belum diimpor FS. |
| Home/dock/widgets | missing | missing di screen aktif; reorder/hide widget tersedia | Pemain juga memakai daftar ikon tetap. WS hanya status; WP:720-794; FP:2430-2520. |
| Cast | partial: tambah/avatar/role | partial: tambah/edit/role | Belum identitas owner/companion/groups/display yang stabil; jalur Flutter load/test rig putus. WS:933-1036; FS:1145-1290. |
| Isi aplikasi | partial: empat editor IG, X, notes, photos | partial: empat editor yang sama | Bukan katalog aplikasi lengkap. WS:1477-1705; FS:1901. |
| Flow/choice | partial: checkpoint/reorder/pilihan linear | partial: checkpoint/reorder/pilihan linear | Belum editor start/next/to/points/responses penuh. |
| Ending | partial: blackout scene | partial: ending scene | Tidak ada editor katalog ending, threshold/presentation. |
| Test Rig | working: player sama, sticky/mobile toggle | working: player sama via mode | Tidak menguji output hasil normalisasi/proyeksi server; tidak menjamin saved reader sama. WS:1735; FS:662. |
| Manual save | working requests; partial semantics | working requests; partial semantics | Pengganti dokumen, dua request, tanpa merge atau autosave lokal. |
| Autosave/recovery | missing | missing | Tidak ada draft IndexedDB/local draft autosave di dua screen aktif. State form hanya state komponen. |
| Publish | working handler save lalu endpoint | working handler save lalu endpoint | Tidak ada proof Test Rig completed atau validator graph di screen; kegagalan server ditampilkan. |
| Slug/revision | missing dalam WS | partial: dua field dan request | Flutter tidak memuat au_published_slug terpisah; revision phone v2 tidak dihidrasi dari device, sedangkan Web rebuild tanpa revision. FS:97,217,311,367,2590. |

## Opsi UI dan dukungan reader yang sebenarnya

Tabel ini memisahkan kontrol aktif, widget belum terpasang, dan kontrol reference yang akan ditambahkan. Jangan menampilkan label supported hanya karena nama ada dalam contracts/au-modern-contract.json.

| Kontrol / field | Asal kontrol | Web reader | Flutter reader | Tindakan integrasi yang dibutuhkan |
|---|---|---|---|---|
| owner, story_clock/date, city, weather_temp/cond, PIN/clue, satu wallpaper, appearance | dua screen aktif | working jalur flat | working jalur flat | Pastikan hidrasi v2 dan preview lewat adapter sama; midnight 00:00 perlu diuji karena project.go:60 hanya memproyeksi StartMinute > 0. |
| secondary_chat_app, scene.app | dua screen aktif | partial: scene.app mengubah skin; variabel secondaryChatAppKey tidak dipakai setelah WP:266 | partial: fallback skin justru memilih secondary bila ada (FP:2791) | Tentukan app utama/sekunder dan default eksplisit. Bukan dua inbox independen. |
| chat_app line/kakao/imessage | Flutter/kontrak; Web utama terbatas | partial: config diubah jadi WhatsApp kecuali messages (WP:221); scene.app mendukung beberapa skin | partial: skin scene ada, namun ikon/label home menyederhanakan WhatsApp/Messages | Pakai ID canonical dan alias adapter. Flutter menulis kakaotalk, WS/kontrak memakai kakao. |
| app_status active/locked/hidden | dua screen aktif | working di preview, hilang setelah normalisasi | sama | Kontrak persistensi status harus diperbaiki sebelum migrasi home manager. |
| device.name/page_title/frame/font_family | AuDeviceEditor belum terpasang, reference | name/page_title tidak dikonsumsi; frame/font tidak diproyeksi | sama, fixed iOS | Renderer dukung pilihan atau kontrol menyatakan batas dukungan. Jangan hanya pasang widget. |
| start_date/start_minute | AuDeviceEditor/model | reader produksi memakai proyeksi flat; raw preview tidak membaca field canonical ini | mengandalkan flat | Satu adapter config untuk Test Rig dan reader. |
| home_screen.apps/dock/hidden/widgets, unread | AuHomeScreenEditor/model/reference | tidak mengatur susunan daftar ikon tetap atau badge | sama | Render dari layout author; hidden harus mempertahankan konten. |
| cast owner/companion/people/display/groups | model/reference | map reader tidak memahami kelompok people/display sebagai roster datar (WP:287) | player mengharapkan characters list (FP:851,1264) | Adapter cast canonical dengan ID stabil dan sumber tunggal. |
| choices text | dua screen aktif | label dan maju linear | label dan maju linear | Label Branching sekarang melebihi implementasi. |
| choices.to/point/responses, scene.next/start | model/widget/reference | helper ada, graph UI sebagian | helper ada, graph UI sebagian | Sambungkan editor lengkap dan runtime nyata; jangan konversi ke checkpoints secara lossy. |
| scene.messages[].text/sender/drafts | model/reference | tidak dimainkan sebagai pesan scene | tidak dimainkan sebagai pesan scene | Antrean pesan, sender resolution, typing/reveal, lalu gate pilihan. |
| scene.photo / attachment media | model/reference | tidak ada renderer foto scene Modern | tidak ada renderer foto scene Modern | Buat adapter media/asset yang cocok R2; pertahankan field belum didukung. |
| reply time, message attachments, ending influence | reference terbaru yang dilaporkan parent | belum jalur lengkap | belum jalur lengkap | Definisi field canonical dan acceptance per reader sebelum mengaktifkan kontrol. |
| call | dua screen aktif | working dasar; choice menuju call tidak langsung menjalankan efek | working dasar | Gate wajib belum menjadi kontrak lengkap antar semua jalur. |
| facetime | WS aktif | partial: layar panggilan khusus | missing sebagai state khusus | Jangan menganggap Flutter parity hanya karena icon tersedia. WP:3145; FP:2034. |
| post_on_x | dua screen aktif | partial: composer X | partial: kartu di chat | Kedua renderer tidak memberikan perilaku yang sama. WP:654,2842; FP:2877. |
| write_note / note_text | WS aktif | partial: pindah Notes, tidak menambahkan note_text ke daftar | missing perilaku tulis note | WP:657 hanya setScreen; notes berasal config :260. |
| open_instagram | WS aktif | partial: pindah feed umum; text scene bukan post baru | missing perpindahan khusus | Kontrol harus menunjuk konten IG yang jelas. WP:659; FP:2034. |
| bank/youtube/shopee | dua screen aktif | partial: layar dekoratif, YouTube bukan media player | partial: kartu dekoratif dalam chat | Bukan editor isi penuh tiap app. WP:2980,3047,3100; FP:2923,2957,2990. |
| narasi | WS aktif | fallback bubble chat | fallback bubble chat untuk dokumen lintas platform | Buat interstitial sesuai label bila tetap ditawarkan. |
| note_unlock | dua screen aktif | partial: default note_id 1 karena form Web tidak memasok ID | working dasar: Flutter form memasok note_id | WS:459-494; WP:667; FS:2508. |
| blackout / ending | WS memakai blackout, Flutter ending | kedua type menutup | auto advance hanya ending; blackout lintas Web jatuh ke bubble | FP:1518, WP:672. Satukan alias di adapter runtime. |
| atmosphere.transition_text / sound_effect | dua screen aktif | partial: overlay/SFX pada advance; first scene tidak otomatis dijalankan | partial: kartu teks, sound_effect tidak dimainkan | WP:627; FP:2868,3141. |
| drafts[] | dua screen aktif | partial: animasi saat advance | partial: hanya teks drafts.first | WP:604; FP:3164-3182. |
| endings.title/summary/lines, single_ending, ending_threshold, ending_presentation | model/reference | missing presentasi lengkap | missing presentasi lengkap | Helper resolvedEnding bukan UI akhir. |
| apps.chat.conversations/history/media_labels | reference/model | tidak dipakai sebagai arsip chat | tidak dipakai sebagai arsip chat | Reader sekarang membentuk chat dari scenes. |
| rich mail/maps/clock/music/browser/weather/calendar/camera/voice/journal dan app tambahan | reference/kontrak | mayoritas tidak ada; weather/calendar/music/safari hanya subset/dekorasi/checkpoints | sama secara umum | Per-app capabilities harus dibuktikan; tidak cukup mengaktifkan ikon. project.go:97-115 hanya menyalurkan chat, notes, photos, IG posts, social posts. |
| IG reels/stories/profile, X profiles/notifications/messages | reference lengkap | sebagian UI memakai data demo/fallback | bukan editor lengkap | Feed empat array tidak mewakili struktur app penuh. WP:2130-2195 memakai fallback untuk beberapa permukaan IG. |
| flow current ID/points/visited choices/revision | kebutuhan resume reader | missing persistence | missing persistence | Tambah state graph dan migration/reset berdasarkan revision; jangan hanya checkpoint index. |

## Prioritas preservasi skema yang tepat

1. Simpan dokumen mentah canonical PhoneDoc dan ScriptDoc beserta unknown fields sebagai state dasar. Ubah hanya field yang author edit. V2 tidak boleh turun ke payload form datar lalu dibangun kembali.
2. Wajib selamat tanpa perubahan: format_version/revision; semua meta; device termasuk home_screen/unread; seluruh map apps; identities cast; flow.start/scenes/messages/choices/responses/next/endings/playback/single_ending/ending_threshold/ending_presentation; extension fields. R2 pointers/URLs harus tetap sama saat tidak diedit.
3. Hentikan fallback contoh untuk dokumen valid yang belum dapat dibaca editor. Template hanya dibuat pada cerita baru atau tindakan eksplisit. Dokumen asing/unsupported membuka mode aman dengan data tetap tersimpan.
4. Satu adapter v1 -> canonical v2; pisahkan adapter canonical -> reader view. Jangan simpan kembali reader view ke author document. Tampilkan Test Rig melalui adapter reader yang sama agar hidden/locked, cast, midnight, dan app data tidak berbeda.
5. Dart harus mempertahankan unknown map pada seluruh tingkat relevan, bukan hanya apps. Tes roundtrip model berisi field yang dikenal saja tidak cukup. TS/Go raw v2 passthrough yang sudah ada tetap dipertahankan.
6. Setelah itu, perbaiki alias enum sumber Jeanverseis ke Altverse secara eksplisit: linear -> urutan messages, choice -> pilihan destination, photo -> media gate, call -> panggilan, x -> post_on_x, note -> write_note, instagram -> open_instagram, mail -> konten/email scene. Adapter harus menangani perilaku, bukan hanya mengganti string.

## Roadmap integrasi yang disarankan

### Fase 0: lindungi draft dan tetapkan ownership

Perbaiki P0-1 sampai P0-3 terlebih dahulu. Putuskan satu kontrak yang jelas: baseline HP/cast serial ditambah state/snapshot episode, atau seluruh HP memang global dan UI menjelaskannya sebelum edit. Untuk target continuation yang dekat reference, baseline serial dengan override/snapshot episode paling mudah menjaga episode lama. Tambahan backend bersifat additive, dokumen besar tetap R2 dan DB hanya pointer. Tetap pertahankan akses/unlock/publish Altverse.

Gate: fixture v2 lengkap di-load dan disimpan tanpa edit dari Web dan Flutter menghasilkan dokumen ekuivalen secara semantik; edit satu label tidak mengubah field lain. Kegagalan save episode tidak boleh meninggalkan perubahan phone yang tidak dimaksudkan pada serial.

### Fase 1: samakan alur author, bukan jumlah tab

Tempatkan library serial/episode Altverse sebagai pintu masuk, dengan Draft/Published, template, Duplicate, dan Create continuation yang menghasilkan konteks serial/episode valid. Setelah masuk editor, gunakan lima langkah reference: Detail cerita, Karakter, Tulis cerita, Coba sebagai pembaca, Terbitkan. Device/home manager menjadi bagian detail/advanced; per-app editors berada dalam tahap menulis. Stepper yang ditampilkan dan panel yang dibuka harus sama di Web/Flutter.

Gate: author membuat cerita, memilih pemilik HP, menulis dua adegan bercabang, mencoba, menyimpan, membuka ulang, membuat kelanjutan, dan publish tanpa perlu menyunting JSON atau kembali ke dashboard untuk field yang tergolong isi cerita.

### Fase 2: editor v2 penuh dan capabilities reader

Sambungkan device/home/cast ke state canonical. Bangun Scenes dan Flow map dari satu graph yang sama. Tambahkan editor messages, attachment, response timing, next scene, choice destination/points/responses, dan endings. Per-app editors menggunakan struktur canonical, tidak mengubah semua aplikasi menjadi satu form teks. Urutkan aplikasi berdasarkan kemampuan aktual reader dan tambahkan adapter/renderer sejalan dengan kontrol yang diaktifkan.

Gate: setiap kontrol mempunyai bukti input -> save -> reopen -> Test Rig -> Web reader -> Flutter reader. Field belum didukung tetap dipertahankan dan statusnya jelas; jangan dihapus saat platform lain menyimpan.

### Fase 3: runtime cerita dan parity

Gunakan transisi yang sama untuk initial scene, advance, choice target, call accept, photo gate, dan restart. Mainkan scene.messages sebelum choices. Tampilkan ending yang benar dari katalog, serta pulihkan graph ID/points/choice path berdasarkan revision. Cocokkan perilaku call, blackout, note writing, X posting, dual chat, dan effects di Web/Flutter.

Gate: fixture lintas platform yang sama menghasilkan urutan pesan, cabang, app changes, dan ending yang sama. Unit tests helper tetap berguna tetapi harus dilengkapi rendered player checks.

### Fase 4: autosave, publish, dan continuation

Tambahkan penyimpanan draft lokal dengan identitas akun/serial/episode dan revision, sinkronisasi server dengan conflict detection, status save yang dapat dipercaya, dan retry untuk partial failure. Publish memvalidasi seluruh graph serta referensi aset, lalu menggunakan snapshot yang diuji Test Rig. Jangan mengubah/menimpa episode sebelumnya ketika membuat kelanjutan. Pertahankan kebijakan monetisasi, akses pembaca, R2, dan format lama Altverse.

## Acceptance scenarios sebelum menyebut parity selesai

| ID | Skenario | Hasil wajib |
|---|---|---|
| A01 | Buka v2 hanya-flow, klik save tanpa edit di kedua studio | Tidak ada checkpoint contoh; graph, endings, apps, meta, extension fields tetap utuh. |
| A02 | Edit satu nama device pada dokumen v2 lengkap | Diff hanya field dimaksud plus revision/timestamp yang sah; unknown fields tetap ada. |
| A03 | Save lalu reopen dengan jam 00:00, date, PIN 8 digit, LINE/Kakao, secondary none, reader name false | Semua nilai sama pada editor dan reader kedua platform. |
| A04 | Cast ID tetap; rename orang lalu reload Flutter | References menampilkan nama baru; ID dan avatar tidak berubah; cast tidak kembali ke Ares/Laras. |
| A05 | Home/dock reorder; hide Notes; lock IG | Save/reopen/preview/read konsisten; konten app tersembunyi tetap tersimpan. |
| A06 | Dua episode dengan pemilik/wallpaper/notes berbeda | Edit episode B tidak diam-diam mengubah episode A; ownership yang dipilih dapat dijelaskan dari UI. |
| A07 | Dua choice menuju scene berbeda, masing-masing memiliki dua response dan point | Kedua cabang benar, respons tampil berurutan, skor dan target sama di Web/Flutter. |
| A08 | Scene berisi messages[] tanpa top-level text | Semua messages tampil, sender benar, choice hanya terbuka sesudah pesan. |
| A09 | Pilihan langsung menuju call/photo/mail/ending | Efek/gate yang benar dipicu pada kedua reader; tidak perlu tap advance tambahan. |
| A10 | Ending threshold serta single ending, title/summary/lines/message presentation | Ending yang dimaksud ditampilkan; tidak hanya default blackout. |
| A11 | Tutup/buka lagi di tengah cabang dan pindah perangkat | Scene ID, poin, pilihan, note unlock, dan PIN state pulih sesuai akun/revision. |
| A12 | Putus jaringan setelah save serial tetapi sebelum save episode | UI mengakui partial failure dan recovery; tidak ada publikasi campuran versi. |
| A13 | Edit aplikasi kaya pada Web, simpan perubahan kecil dari Flutter | Konten app lain dan field belum didukung Flutter tetap utuh. |
| A14 | Test Rig lalu published reader pada snapshot sama | Tidak ada perbedaan akibat normalizer/projection; tidak mencemari progress reader asli. |
| A15 | Duplicate dan Create continuation | ID cerita/episode baru, ownership jelas, media references valid, progress pembaca cerita lama tidak ikut. |

## Verifikasi yang dijalankan

**Executed, local:** rtk proxy node --experimental-strip-types --test lib/au-schema.test.ts components/reader/modern-phone-player.test.cjs dari web_app. Hasil 51/51 lulus, 9 suites. Harness Web adalah shallow hook harness, bukan browser DOM, dan sengaja tidak menjalankan efek fetch studio (modern-phone-player.test.cjs:2,110). Karena itu hasil ini tidak membuktikan hidrasi v2 atau roundtrip save.

**Executed, local:** rtk proxy flutter test test/modern_player_flow_test.dart test/modern_studio_wizard_test.dart test/au_modern_player_test.dart dari frontend. Hasil 23/23 lulus; dua kasus pada file campuran juga menguji Classic. Tes wizard hanya memeriksa konstanta string (frontend/test/modern_studio_wizard_test.dart:5), bukan bahwa semua panel wizard nyata sesuai. Tes widget studio memeriksa tambah checkpoint/Test Rig, bukan server roundtrip. Log fixture menunjukkan GET schema/Classic endpoint menerima HTTP 400 dalam lingkungan test; tidak ada save/publish server yang dilakukan.

**Runtime belum diverifikasi:** sesi author nyata load/save/reopen/publish, browser visual comparison, Flutter device nyata, dan pembacaan silang dua perangkat. Temuan static di atas tidak boleh dilabeli runtime confirmed hanya karena helper tests lulus.

## Delta reference terbaru yang perlu masuk desain

Parent audit melaporkan inspeksi authenticated /studio serta chunk publik 7836-0179512a583fedbd.js pada 16 November 2026, bukan interaksi UI rendered. Dibanding dokumen recon 7 November, source sekarang menunjukkan library Sample/Draft/Published, Duplicate, Create continuation, Scenes/Flow map, serta tipe scene linear/choice/photo/call/x/note/instagram/mail. Choice mencakup reply time, responses dengan attachments, next scene after reply, dan ending influence. Home manager mempunyai apps/dock/hidden dan up/down.

Ini adalah arahan target dari bukti source reference yang dibawa parent, bukan temuan bahwa Altverse sudah memilikinya. Peta adaptasi harus mempertahankan alur author tersebut sambil memanfaatkan serial/episode, API Go, R2, monetisasi, dan dua reader Altverse yang sudah ada.

## Addendum: pemisahan draft/published dan cerita utama/eksplorasi

Parent juga menemukan guide resmi Jeanverseis yang aktif pada 16 November 2026. Menurut pembacaan guide oleh parent, cerita utama di Scenes terpisah dari riwayat eksplorasi pada Apps > Chats & groups; email mempunyai scene receive/send; ending dapat disajikan sebagai chat/contact, Notes yang sudah ada, atau Instagram. Autosave menyimpan draft; perubahan baru terlihat pembaca sesudah Update published story. Recovery menawarkan Retry sync atau Keep changes as new draft. Bukti ini berasal dari guide/source reference, bukan verifikasi UI rendered oleh audit kode ini.

### P0-4. Tombol Simpan draf Altverse tidak mengisolasi perubahan dari episode yang sudah published

**Static, Go + kedua editor.** WS:317 dan FS:382 melakukan PATCH au_script tanpa menurunkan status published maupun menulis draft document terpisah. backend_golang/services/episode_service.go:528 hanya mengubah status jika input.Status dikirim. Ketika au_script dikirim, :547-564 menyimpan pointer baru dan :586-587 memasukkannya ke field au_script yang sama. Reader membaca field tersebut pada backend_golang/controllers/reader/reading_controller.go:417-426. Phone juga langsung mengganti series.PhoneConfig (series_service.go:466-481), yang dipakai reader pada reading_controller.go:411-413.

Dengan demikian, untuk episode yang sudah published, klik Simpan draf dapat mengubah data yang akan diterima pembaca tanpa menekan Publish lagi. Cache dapat memengaruhi kapan perubahan terlihat, tetapi tidak ada snapshot published terpisah pada jalur kode ini. Ini berbeda secara substansial dari model draft/published reference dan perlu ditangani sebelum menambahkan autosave server, karena autosave akan mempercepat penyebaran edit yang belum siap.

Prioritas integrasi: simpan pointer draft dan pointer published/snapshot secara terpisah dengan perubahan additive, tetap menyimpan dokumen besar di R2. Reader mengambil published snapshot beserta phone/cast snapshot yang sesuai; publish/update-published memajukan pointer secara konsisten setelah validasi. Jangan membuat autosave menulis pointer reader yang sedang live. Isi existing episode harus tetap readable selama editor menyimpan draft baru.

Acceptance A16: publish versi A, edit menjadi B, tekan Simpan draf/autosave, buka pembaca baru; pembaca tetap mendapat A. Setelah Update published story berhasil, pembaca baru mendapat B. Jika proses update gagal, snapshot A tetap lengkap, tanpa phone versi B dicampur script A.

### Cerita utama dan eksplorasi HP belum dipisahkan sebagai dua sumber konten yang lengkap

**Static.** WP:397 dan FP:1328-1343 membentuk percakapan dari active flow/checkpoint scenes. Editor aplikasi WS:1477 dan FS:1901 hanya mengelola Instagram, X, notes, photos. Tidak ada editor aktif Apps > Chats & groups untuk inbox/histori awal yang independen dari urutan cerita. Go dapat menyimpan ChatApp dan memproyeksikannya sebagai chat (project.go:100), tetapi player Modern yang diaudit tidak mengonsumsi conversations/history sebagai arsip chat.

Target yang mengikuti reference: author menulis dialog kejadian utama di Scenes; percakapan lama, grup, dan petunjuk eksplorasi disusun di Apps > Chats & groups. Reader dapat menjelajah arsip tanpa memajukan kejadian utama, sementara scene baru menambahkan pesan ke kontak/app yang benar. Satu daftar checkpoint tidak cukup mewakili kedua fungsi tersebut.

Acceptance A17: buat satu histori grup dan satu scene utama ke kontak berbeda. Membuka histori grup tidak mengubah current scene, choice, atau score. Ketika scene dijalankan, pesan muncul pada kontak yang benar tanpa menghapus histori.

Acceptance A18: scene receive/send email dan ending yang menunjuk Note/IG/contact menampilkan objek aplikasi yang sudah ditulis author, bukan teks generik atau duplikasi objek baru. Objek target divalidasi sebelum publish dan tetap tersimpan ketika diedit dari platform lain.

Urutan penyampaian integrasi lintas tim: preservasi roundtrip -> kelengkapan kontrol penulis -> kontrak/proyeksi Go -> paritas reader -> pemisahan draft/published. Pemisahan snapshot tetap menjadi gate sebelum autosave server diaktifkan pada cerita yang sudah terbit. Kebutuhan UI HP yang realistis mengikuti iOS terbaru dicatat sebagai target desain oleh parent; laporan ini tidak menyatakan bahwa label iOS 26 yang ada sudah membuktikan akurasi visual tersebut.

## Pemeriksaan adversarial terakhir: jalur lengkap

Diperiksa ulang setelah laporan utama. Tiga klaim utama tetap **high-confidence static**, dengan batas bahwa tidak ada transaksi save/read produksi yang dijalankan.

1. **Flow hilang saat save tidak dipulihkan helper backend.** WS:284-293 dan FS:323-330 menghasilkan script tanpa flow. Controller author meneruskan req.AuScript secara langsung (backend_golang/controllers/author/episode_controller.go:128). normalizeAndValidateScript hanya menomori checkpoint, menormalisasi, dan memvalidasi (services/au_modern_helper.go:36-49). normBuildScript mengambil Flow hanya dari source['flow'] (pkg/modernau/normalize.go:369-378); normBuildFlow(nil) mengembalikan nil (:406-409). Tidak ada load/merge flow lama. episode_service.go:560-564 mengganti pointer dan :596 memanggil UpdateFields. Bila save ditolak validator, dokumen lama tetap tersimpan; klaim kehilangan berlaku ketika save payload subset diterima, bukan pada semua request gagal.
2. **Scene.messages tidak diratakan sebelum layar reader.** Hydrate hanya resolve isi R2 (episode_service.go:132-153). Endpoint baca mengirim json.RawMessage(ep.AuScript) pada reading_controller.go:426. Opsi checkpoint hanya memotong array checkpoint (:531-540), bukan flatten messages. ProjectToV1View yang dipanggil reader berlaku untuk phone (:441), bukan script. Bahkan helper projectScript yang tersedia hanya meneruskan doc.Flow pada pkg/modernau/project.go:140-142. Normalizer mempertahankan array Messages terpisah (normalize.go:515-518), tanpa menyusunnya menjadi scene.text.
   - Web: reading-view.tsx:216 parse JSON, :550 pass auScript; WP:212 parse, :309 createFlowRuntime; runtime.current mengembalikan scene (au-schema.ts:850-853), WP:394-400 membungkus satu scene, WP:1939 membaca text/content. normalizeScriptDoc v2 passthrough tidak memecah pesan (:530-534).
   - Flutter: reading_screen.dart:504 mengambil au_script, :865 hanya parseJsonMap; parseJsonMap (FP:4414-4423) hanya decode; FlowRuntime.fromJson menyimpan raw scene map (modern_player_flow.dart:48-54), FP:1333-1335 membungkus current scene, FP:2846 membaca top-level text. Tidak ada flatten sebelum renderer.
3. **Repository tidak mengubah save menjadi draft atau mengalihkan ke published column.** Episode Update hanya menambahkan fields['status'] bila request.Status tidak nil (episode_service.go:577); kedua tombol save mengirim au_script tanpa status. Repository UpdateFields menjalankan GORM Updates(fields) pada baris episode yang sama (repositories/episode_repository.go:284-292). Satu perlakuan khusus status hanya menambah published_at jika status published memang dikirim (:289-290); tidak ada reset draft. Model hanya mempunyai AuScript pada models/content.go:90, dan tidak ditemukan hook model BeforeSave/BeforeUpdate maupun draft/published script column yang mengalihkan jalur ini. Publish sendiri hanya mengubah status melalui UpdateFields (episode_service.go:632), bukan membuat snapshot baru.

Koreksi kecil hasil adversarial review: Flutter reader memang mempunyai fallback konten app dari au_script jika key phone tidak tersedia. Ini dicatat di P1-1; fallback tersebut tidak menghapus masalah ownership karena phone serial masih mendapat prioritas dan Web tidak menggunakan fallback yang sama.
