# QC AI Author Studio dan Provider Router Altverse

**Snapshot 21 November 2026 WIB.** Panduan ini mencakup fitur AI penulis
di Web dan Flutter, otorisasi serta pekerja Go, dan kontrol provider di Web
Admin. Hasil pengujian terdahulu ada di bagian bukti. Kasus AI dan RT di bawah
merupakan instruksi penerimaan yang dapat diulang QA.

## Perubahan yang masuk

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

## Cara kerja untuk penulis

1. Buka episode Classic native atau Modern native. Simpan kanvas yang sedang
   diedit. Buka **Teman AI** dari toolbar atau menu Studio. Buka **Ingatan seri**
   dari pengelolaan seri/episode untuk memeriksa Bible.
2. Periksa konteks. Bible menyimpan premis, tone, aturan dunia, catatan paten,
   karakter dan konflik terbuka per pasangan author dan seri. Timeline membaca
   episode sebelumnya secara numerik termasuk nomor pecahan. Sumber episode
   aktif ditampilkan terpisah. Perubahan data asli membatalkan konteks usang.
3. Diskusikan arah cerita. Buat Blueprint untuk memecah alur menjadi maksimal
   12 bagian. Ubah judul dan bagian, urutkan ulang, lalu setujui. Mengedit
   Blueprint setelah persetujuan mengharuskan persetujuan dan usulan generasi baru.
4. Siapkan proposal. Classic menambahkan panel ke akhir atau mengisi kanvas
   kosong. Modern dapat menyambungkan rangkaian adegan ke titik/cabang terpilih.
   **Inline** memoles teks panel atau adegan aktif dengan mempertahankan
   identitas unit, karakter, media, dan relasi yang sudah ada.
5. Periksa hasil dan konfirmasi **Terapkan ke draf**. Go memeriksa pemilik,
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
dapat mengedit ingatan dan recap manual. [Default dan validasi pengaturan](../../backend_golang/pkg/platformsettings/platformsettings.go)

## Matriks QC author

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

## Cara kerja untuk Admin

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

## Matriks QC router dan keamanan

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

## Endpoint, skema dan berkas sumber

Semua endpoint berikut memakai prefix `/api/v1`. Gunakan kontrak di repo
untuk nama field, revisi, batas input, dan kode error.

| Area | Endpoint | Sumber |
| --- | --- | --- |
| Studio state dan dialog | `GET /author/episodes/:id/ai/state`, `POST .../chat`, `PUT .../blueprint`. Pembuatan Blueprint dari model dikirim melalui chat dengan intent Blueprint. | [Routes author](../../backend_golang/routes/api.go), [kontrak AI Studio](../../contracts/ai-studio-contract.json) |
| Proposal dan draf | `POST /author/episodes/:id/ai/{prepare,inline-assist,apply,undo}` | [Apply/Undo](../../backend_golang/services/ai_apply_service.go), [compiler](../../backend_golang/pkg/aiauthor/compile.go), [inline](../../backend_golang/pkg/aiauthor/inline.go) |
| Perolehan sumber dan memori | `POST /author/episodes/:id/ai/{digest,recap,attachments}`, `GET/PATCH /author/series/:id/ai/memory` | [Konteks aktif](../../backend_golang/services/ai_current_context.go), [digest](../../backend_golang/services/ai_digest_service.go), [cleanup](../../backend_golang/services/ai_cleanup_service.go) |
| Job dan recovery | `GET/DELETE /author/episodes/:id/ai/jobs/:jobId`, `GET .../jobs/by-request/:requestId` | [Job](../../backend_golang/services/ai_jobs.go), [worker](../../backend_golang/services/ai_job_runner.go) |
| UI lintas platform | AI host Classic dan Modern, ingatan seri dan bridge sumber | [Web drawer](../../web_app/components/studio/ai/ai-story-partner.tsx), [Web client](../../web_app/lib/ai-studio-client.ts), [Flutter sheet](../../frontend/lib/features/author/widgets/ai_story_partner_sheet.dart), [Flutter client](../../frontend/lib/features/author/ai/ai_studio_client.dart) |
| Admin dan routing | `GET/PUT /admin/settings`, `GET /admin/ai/usage`, `GET/POST /admin/ai/providers`, `PUT/DELETE .../providers/:id`, `POST .../providers/:id/keys`, `PUT/DELETE .../keys/:id`, `POST .../keys/:id/test` | [Admin routes](../../backend_golang/routes/admin_routes.go), [panel Admin](../../web_admin/components/shared/ai-provider-routing-panel.tsx), [router](../../backend_golang/pkg/aiauthor/router.go), [pool view](../../backend_golang/services/ai_routing_pool.go), [kontrak router](../../contracts/ai-provider-routing-contract.json) |
| PostgreSQL | `000030` menambah memori, sesi, job, kuota, lampiran, objek privat, dan Apply. `000031` menambah konfigurasi routing, provider, credential, dan lease. | [Migrasi 000030](../../backend_golang/migrations/000030_create_ai_studio_series_memory.up.sql), [migrasi 000031](../../backend_golang/migrations/000031_create_ai_provider_routing.up.sql) |

## Tes kode yang bisa diulang

Jalankan dari direktori yang disebutkan. Contoh memakai dependensi lokal yang
sudah terpasang. Tes PostgreSQL opt-in memakai database khusus QC dan
persiapan yang tercatat dalam handoff router.

| Direktori | Perintah | Fokus |
| --- | --- | --- |
| `backend_golang` | `rtk proxy go test ./pkg/aiauthor ./services ./repositories ./middleware ./controllers/admin` | Compiler, prompt, router, pool, revisi, otorisasi, transport dan repo. |
| `web_app` | `rtk proxy node --experimental-strip-types --test lib/ai-studio-logic.test.ts lib/ai-studio-components.test.cjs` | DTO, recovery, guard, preview dan integrasi host AI. |
| `web_admin` | `rtk proxy node --experimental-strip-types --test lib/ai-provider-routing.test.ts lib/ai-studio-settings.test.ts` | Proyeksi aman, label pool, format provider dan pengaturan kuota. |
| `frontend` | `rtk proxy flutter test --no-pub test/ai_studio_client_test.dart test/ai_studio_logic_test.dart test/ai_studio_host_integration_test.dart test/ai_story_partner_sheet_test.dart` | HTTP client, state, host dan layout sheet AI. |

## Bukti dan pekerjaan verifikasi

| Lingkungan dan waktu | Hasil tercatat | Batas yang perlu dipertahankan |
| --- | --- | --- |
| Local AI Studio sebelum router, 20 November WIB | 20 kasus HTTP (13 baseline dan 7 audit), browser Web ke Go/DB/storage untuk Modern dan Classic sampai reader. Browser recovery membuat satu POST. Classic diuji dengan render browser dan hash aset. | Provider loopback memakai keluaran terkontrol. Flutter memakai analyzer, widget/unit dan build Android. [Handoff dan bukti](../AI_AUTHOR_STUDIO_HANDOFF_2026-11-20.md), [audit Studio](../AI_AUTHOR_STUDIO_REVIEW_2026-11-20.md) |
| Local router final, 20 November WIB | 1.236 tes Go, 22 Admin, 313 Web, 351 Flutter, dan 12 kasus HTTP router final. Tes lokal mencakup konkurensi PostgreSQL, fallback, guards, keamanan, dan responsive Admin. | Angka ini adalah snapshot untuk batch router. Hasil dari suite berbeda atau rerun tidak dijumlahkan. [Bukti router](../AI_PROVIDER_ROUTING_HANDOFF_2026-11-20.md) |
| Import dan E2E live, 20 November WIB | Awalnya 0 provider/0 key dan `provider_unconfigured`. Setelah import oleh owner, 5 provider/16 key. Token Harbor (5) dan AnyModel (4) aktif. XingchiAPI (5) dijeda berdasarkan paket, sedangkan OneAI (1) dan Google Gemini AI Studio (1) gagal probe live dan tetap dijeda. Audit E2E mencatat 57 dari 59 pemeriksaan inti lulus. | Status provider adalah hasil observasi saat import. Periksa panel saat QC terbaru. Akses, biaya, kualitas, dan kuota provider bisa berubah. [Audit live](../LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md), [penerimaan lokal](../AI_PROVIDER_LOCAL_ACCEPTANCE_2026-11-20.md) |
| Perbaikan setelah live dan rilis Web berikutnya | Inline Modern dilindungi compiler saat gagal di live. Prompt diperbaiki dan satu hasil provider nyata diterima compiler Go lokal. Rilis API yang memuat fix sudah dicatat. Web `2026.11.21.1` lulus pemeriksaan UI browser dan rute publik. | Ulangi AI-06 lewat endpoint produksi setelah rilis dan catat bukti. AI-09 perlu memeriksa nama aktor dan kebenaran cerita karena satu digest live sebelumnya salah menafsirkan aktor. Uji APK pada perangkat fisik masih terbuka. [Audit live](../LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md), [rilis API](../DEPLOY_FIREBASE_GOOGLE_2026-11-20.md), [rilis Web](../STUDIO_UI_AUDIT_2026-11-21.md) |

Laporkan setiap kasus dengan ID, lingkungan/tag, waktu WIB, peran akun,
seri dan episode fixture, langkah, hasil aktual, serta bukti tersunting.
Untuk bug job, sertakan request ID dan status tanpa prompt privat.
Untuk bug pool, sertakan status, label provider/key, cooldown dan kode error
aman. Prosedur instalasi, backup, master enkripsi dan import berada di runbook
DevOps. Gunakan penyimpanan rahasia yang sudah ditetapkan untuk material key.
[Runbook DevOps](../DEVOPS_AI_ROUTER_DEPLOY_2026-11-20.md)
