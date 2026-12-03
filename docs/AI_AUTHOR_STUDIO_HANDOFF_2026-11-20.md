# Handoff AI Author Studio

Dokumen ini menyimpan hasil implementasi lokal sebelum rilis dan pemasangan pool provider. [Penggunaan AI di produksi dan temuan audit live](QC_ALTVERSE_2026-11-21.md#ai-author-studio-dan-router)
Pengerjaan dan riset dimulai 19 November 2026; verifikasi akhir berlanjut pada
20 November 2026, WIB. Branch: `kim007-lol/feat/author-studio-cross-platform`.

Audit lanjutan 20 November menelusuri kode, alur browser, UI layar kecil, dan
reader; temuan serta perbaikannya tercatat di
[laporan audit AI Author Studio](AI_AUTHOR_STUDIO_REVIEW_2026-11-20.md).
Tabel verifikasi di bawah sudah mencakup perbaikan audit tersebut.

Update sesudah audit: [handoff routing provider dan secret Admin](AI_PROVIDER_ROUTING_HANDOFF_2026-11-20.md)
menjadi acuan terbaru untuk API key/provider dinamis, rotasi, keamanan, dan hasil
uji sesudah router. Tabel audit di dokumen ini adalah snapshot sebelum router.

## Hasil produk

AU Classic dan AU Modern memiliki AI Story Partner pada Web Next.js dan Flutter.
Go menjadi otoritas untuk konteks, otorisasi, kuota, job, proposal, Apply, dan Undo.
Admin dapat mengubah kuota/kill-switch serta melihat kesiapan dan penggunaan AI.

Alur author:

1. Simpan perubahan kanvas sebelum membuka AI; draf bersih tidak disimpan ulang.
2. Diskusi menggunakan konteks series, sumber episode aktif, dan akhir episode sebelumnya.
3. Susun Blueprint, periksa/edit urutan dan isi, lalu setujui.
4. Siapkan proposal; untuk Modern pilih sambungan/cabang yang jelas.
5. Periksa isi proposal, centang peninjauan, kemudian Terapkan ke draf.
6. Buka draf hasil server. Classic perlu Simpan/Render eksplisit sebelum terbit.
7. Batalkan hasil AI terakhir hanya selama draf hasil penerapan belum berubah.

Tidak ada publikasi otomatis. AI tidak mengganti fakta paten, pemeran, atau mode
episode eksternal secara diam-diam. Usulan ingatan tetap usulan hingga author
memperbarui ingatan/ringkasannya sendiri.

Snapshot terbit yang terpisah berlaku pada AU Modern: Apply/Undo hanya mengubah
draf Modern. AU Classic memakai halaman reader langsung dari `cnt_pages`.
Apply/Undo Classic hanya mengubah panel dan tidak mengganti gambar reader;
render eksplisit, reorder, atau hapus lewat Studio native langsung memperbarui
halaman reader episode yang sudah terbit tanpa menunggu Publish berikutnya.
Undo AI berhenti tersedia setelah render atau perubahan kanvas berikutnya.
Proposal inline baru menyimpan `target_id` di proposal publik dan session agar
klien tetap mengenali unit yang diedit setelah Studio dibuka ulang. Proposal
generasi tidak mengirim field itu; proposal lama mungkin belum memilikinya.

## Memori dan kontinuitas

- Bible terpisah per `author_id + series_id`: premis, tone, aturan dunia,
  catatan paten, catatan karakter, dan konflik terbuka.
- Nomor episode diurutkan numerik, termasuk nomor pecahan. Episode mendatang
  tidak menjadi konteks episode lampau.
- Sumber native dibaca dari kanvas nyata, bukan hanya riwayat diskusi AI.
- `context.current_source` menjelaskan sumber episode aktif secara terpisah dari
  ledger episode terdahulu. Recap aktif yang segar dan sudah dikonfirmasi masuk
  paket provider; recap usang/tidak terkonfirmasi tidak menjadi kanon. Sumber
  gambar saja meminta recap, sedangkan campuran teks/gambar memberi peringatan
  coverage tanpa memblokir semua pekerjaan teks.
- Classic membaca panel, pemeran live, upload, dan halaman legacy yang belum
  terwakili. Gambar render panel native tidak di-OCR ulang sebagai upload lama.
- Modern membaca `phone + script.flow`, termasuk beberapa cabang/akhir.
- Fingerprint sumber aktual diperiksa sebelum dan setelah job, serta sebelum
  Apply. Perubahan episode terdahulu juga dapat membatalkan proposal yang usang.
- Pembacaan episode terdahulu dibatasi empat operasi paralel dan tetap mengikuti
  urutan kronologis; tidak ada cache lintas author yang melonggarkan otorisasi.
- Paket provider dibatasi 24.000 karakter. Bible/Blueprint/unit terpilih tidak
  dipotong untuk memaksakan keberhasilan. Percakapan/cuplikannya dipadatkan dahulu,
  lalu timeline bila masih perlu, dengan `context_coverage.warnings` yang terlihat.

Memori persisten bukan jaminan model mengingat atau menafsirkan setiap fakta
dengan sempurna. Author tetap perlu meninjau kontinuitas dan kualitas cerita.

## Bridge Learning untuk foto dan link

### Classic upload dan campuran panel

Digest mengambil gambar yang diotorisasi dari penyimpanan aplikasi. Sampling
memprioritaskan awal/akhir dan mencatat `images_examined`, `total_images`,
`sampled_image_indices`, serta halaman yang dianalisis. Kualitas tetap `partial`
untuk pembacaan visual, termasuk bila semua gambar diproses.

Hasil digest berisi ringkasan, akhir, dan nama tokoh yang terdeteksi. Author dapat
mengoreksi dan mengonfirmasinya. Nama tidak otomatis menjadi pemeran baru;
penambahan tokoh dilakukan melalui Cast agar author menentukan identitasnya.

Digest Once menggunakan sumber, versi extractor/prompt, urutan screenshot, dan
kebijakan sampling. Request baru dengan identitas sama menggunakan cache tanpa
provider atau kuota tambahan; retry request yang sama juga idempotent.

### Modern eksternal

Pengambil HTML menggunakan pembatasan SSRF yang sama dengan validator link,
timeout, batas 128 KiB, pemeriksaan redirect, tanpa cookie/login/JavaScript.
Metadata atau SPA kosong menghasilkan `needs_recap`, bukan cerita rekaan.

Alternatif yang tersedia: tempel ringkasan, isi tiga pemandu, atau screenshot
privat. Ringkasan/akhir memiliki batas 1.600/2.400 karakter dan harus dikonfirmasi.
Episode link tetap episode link; author membuka/membuat episode Studio untuk
generasi native.

Batas sumber eksternal: isi remote di balik URL dan revision lokal yang tetap
tidak otomatis diketahui berubah. Periksa/koreksi recap jika situs asal diedit.
Sumber berlogin/PIN tidak dilewati. Hasil ekstraksi eksternal tidak menjadi kanon
tanpa konfirmasi author.

## Keandalan, privasi, dan kuota

- Job PostgreSQL persisten: queued/running/succeeded/failed/cancelled, request ID,
  lease, pemulihan polling, serta audit token. Lease running yang hilang gagal
  secara terminal; panggilan berbayar tidak diulang otomatis setelah hasil ambigu.
- Worker dibatasi empat job serentak per proses. Author yang lambat tidak menahan
  author lain; scheduler cleanup terpisah tetap berjalan saat generasi dimatikan.
- Retry memakai identitas request yang sama. ID yang dipakai untuk payload berbeda
  ditolak. Klien membekukan body dan guards yang sama selama retry. Pointer request
  disimpan tanpa prompt, lalu endpoint `GET .../ai/jobs/by-request/:requestId`
  memulihkan job setelah respons hilang/reload tanpa generasi atau kuota tambahan.
- Capabilities memuat batas prompt server `max_prompt_chars`; Web/Flutter memakai
  hitungan karakter Unicode yang selaras. Proposal memuat placement datar dan
  `target_id` opsional untuk mengenali inline setelah dibuka ulang.
- Kuota dibaca dari user DB terkini dan direservasi atomik. Apply memeriksa ulang
  tier dengan lock; mengubah tampilan UI bukan cara melewati Free/Pro.
- Kuota generasi direservasi ketika job dibuat. Pembatalan tidak mengembalikan
  reservasi tersebut; provider mungkin sudah mulai memproses.
- Screenshot maksimal 5 MB/file, 5 aktif/episode, 20/akun dalam 24 jam.
  `request_id + SHA-256` mendukung retry upload tanpa membuat slot baru.
- Screenshot dan payload AI besar disimpan sebagai object `ai-private/`
  terenkripsi AES-GCM. ID opaque dikembalikan; key/URL object privat tidak dikirim.
- Registri key ditulis sebelum upload. Screenshot kedaluwarsa dan snapshot yang
  tidak lagi direferensikan dibersihkan dalam batch; pointer kegagalan delete
  dipertahankan untuk retry. Grace orphan 24 jam melindungi write yang berjalan.
- Bible/session/recap/job/Undo yang masih dirujuk tidak dihapus oleh sweep orphan.
- Objek Modern baru pada konflik CAS yang terbukti rollback atau duplikasi
  pemenang dibersihkan. Hasil commit DB yang ambigu tidak memicu penghapusan buta.
- Instruksi di dalam cerita, OCR, dan HTML diperlakukan sebagai data tidak tepercaya.
  Model tidak mendapat tool database, publikasi, atau browsing.
- `store:false` digunakan pada adapter OpenAI-compatible; itu bukan janji zero
  retention oleh penyedia. Adapter native Claude/Gemini mengikuti kebijakan akun
  provider masing-masing. Kebijakan penyedia tetap harus ditinjau pemilik.

Urutan lock untuk jalur terkait diselaraskan Series -> Episode -> User.
Penyisipan Modern menjaga ID/edge lama, menolak cabang ambigu/orphan/loop tanpa
jalan keluar, serta memeriksa cast/media/Notes yang dirujuk. Inline mempertahankan
struktur, media, pengirim, ID dan edge; hanya tulisan yang berubah.

## Peta source

| Area | Lokasi |
| --- | --- |
| Kontrak/fixture bersama | `contracts/ai-studio-contract.json`, `contracts/ai-studio-fixture.json` |
| Provider, enkripsi, extractor, compiler | `backend_golang/pkg/aiauthor/` |
| Model dan migrasi additive | `backend_golang/models/ai_studio.go`, `migrations/000030_create_ai_studio_series_memory.up.sql` |
| Bootstrap skema | `backend_golang/internal/database/ai_schema.go`, `ai_schema.sql` |
| Kepemilikan, kuota, job, CAS, cache | `backend_golang/repositories/ai_*.go` |
| State, konteks, prompt, digest, job, apply/undo, cleanup | `backend_golang/services/ai_*.go` |
| HTTP author/admin | `backend_golang/controllers/author/ai_studio_controller.go`, `controllers/admin/ai_studio_controller.go` |
| Routing dan konfigurasi | `backend_golang/routes/{api,admin_routes}.go`, `config/config.go`, `cmd/main.go` |
| Web client, state, drawer | `web_app/lib/ai-studio-*.ts`, `web_app/components/studio/ai/` |
| Admin settings/pemakaian | `web_admin/components/shared/ai-studio-settings-panel.tsx`, `web_admin/lib/ai-studio-settings.ts` |
| Flutter model/client/sheet | `frontend/lib/features/author/ai/`, `widgets/ai_story_partner_sheet.dart` |
| Riset dan keputusan | [Riset arsitektur](research/2026-11-19-ai-author-studio-architecture.md) |
| Rencana yang direkonsiliasi | [Rencana implementasi](plans/2026-11-19-ai-author-studio-series-memory-plan.md) |

## Konfigurasi untuk mengaktifkan model nyata

Contoh nama variabel tersedia di `backend_golang/.env.example`:

```dotenv
AI_STUDIO_API_KEY=
AI_STUDIO_MODEL=
AI_STUDIO_ENDPOINT=https://api.openai.com/v1/chat/completions
AI_STUDIO_ENCRYPTION_KEY=
AI_STUDIO_TIMEOUT_SECONDS=90
AI_STUDIO_ALLOW_LOCAL_ENDPOINT=false
```

Gunakan model yang mendukung Structured Outputs dan vision jika digest gambar
diaktifkan. Tidak ada pemilihan model "terbaru" atau secret bawaan. Endpoint lokal
hanya dapat diizinkan secara eksplisit di lingkungan nonproduction.

Gunakan secret enkripsi acak khusus, disarankan minimal 32 karakter; simpan backup
secara aman. Bila kosong, wiring memakai JWT secret yang dikonfigurasi. Mengganti
secret enkripsi/JWT fallback tanpa migrasi key membuat object lama tidak terbaca;
rotasi enkripsi bukan operasi otomatis pada versi ini.

Tanpa konfigurasi provider, generasi/digest berbayar ditutup dengan pesan yang
jelas; ingatan dan recap manual tetap tersedia bila penyimpanan privat tersedia.
Master secret enkripsi tetap server-only. Provider/model/API key kini dapat
diatur melalui Admin menurut handoff routing terbaru; API key bersifat write-only
dan tidak dapat dibaca kembali dalam bentuk lengkap.

Sebelum deployment: backup normal, tinjau migrasi additive `000030` beserta
bootstrap yang identik, isi konfigurasi server, dan jalankan smoke test pada
lingkungan tujuan. Sesi ini hanya menggunakan database/container QC milik sesi;
tidak menjalankan migrasi pada database aktif dan tidak melakukan deploy/push.

## Bukti verifikasi

Hasil final di bawah diamati setelah perbaikan terkait. Sebagian log lokal memakai
nama tanggal 19 karena runner dibuat sebelum pergantian hari.

| Pemeriksaan | Hasil | Bukti lokal |
| --- | --- | --- |
| Go seluruh package | 1.082 lulus, 34 package | `.tasks/go-20261119-final.log` |
| Go static check | `go vet ./...` exit 0 | Transkrip tool 20 November; literal batas kuota memakai nama field eksplisit |
| Web unit/transport/component | 313/313 lulus | Log final Web dan `scratch/ai-web-qc-20261119/audit-web-final-20261120.json` |
| Web TypeScript/lint/build | Lulus; lint tanpa error, 42 warning pada file yang diperiksa | `scratch/ai-web-qc-20261119/final-web-{types,lint,build}-20261120.log` |
| Flutter analyzer/full tests | 0 issues; 351/351 lulus | `.tasks/flutter-analyze-20261120-audit.log`, `flutter-test-20261120-audit.log` |
| Android debug APK | Lulus, 192.869.406 byte | `.tasks/android-build-20261120-audit.log`, `frontend/build/app/outputs/flutter-apk/app-debug.apk` |
| Admin unit/types/lint/build | 6/6 lulus; types/lint/build lulus | `scratch/ai-web-qc-20261119/final-admin-{types,lint,build}-20261120.log` |
| HTTP nyata lokal | 20 skenario lulus: 13 baseline dan 7 audit lanjutan | `scratch/ai-runtime-qc-20261119/api-report.json`, `scratch/ai-review-qc-20261120/http-review-report.json` |
| Browser fixture desktop/mobile/Admin | Lulus, tanpa page error/overflow tak terduga | `scratch/ai-web-qc-20261119/` |
| Browser Web ke Go/DB/storage nyata | Modern desktop/mobile dan Classic sampai publish/reader lulus | `audit-web-final-20261120.json`, `classic-actual-report.json`, `classic-actual-published-reader.png` |
| Render Classic setelah compiler terakhir | Pesan keluar di kanan, 1080 x 1350, hash cocok | `classic-latest-outgoing-report.json`, `classic-latest-outgoing-render.webp` |
| Recovery browser | Respons hilang, reload, job dipulihkan dengan 1 POST generasi; tanpa prompt tersimpan | `request-recovery-report.json` |
| Inline browser | Proposal inline tersimpan dibuka ulang dan diterapkan tanpa mengubah ID/isi/urutan adegan lain | `inline-restored-report.json` |
| Preview Web layar kecil | Host ponsel tinggi 698 px; posisi 73..771 di antara header 61 dan navigasi 792 pada viewport 390 x 844 | `mobile-preview-geometry.json`, `mobile-preview-geometry.png` |

HTTP nyata memakai Go, PostgreSQL, Redis dan DevStorage sesungguhnya; model
diganti provider loopback yang jelas ditandai sebagai fixture. Sepuluh skenario utama
meliputi isolasi dan nomor pecahan, kontinuitas edit manual, job/retry/Blueprint,
Apply/Undo Modern, error/cancel, inline/cabang/reader, race episode terdahulu,
digest foto/cache/Classic, screenshot/link, serta kuota Free/Pro/Admin. Tiga skenario
tambahan membuktikan cleanup file screenshot yang kedaluwarsa, idempotensi upload
dan cap aktif, serta author cepat selesai ketika author lain masih menunggu
provider. Author Free juga berhasil melalui generasi dan Apply dasar pada server
yang sama; pengujian tidak hanya memeriksa penolakan kuotanya.

Tujuh kasus audit tambahan membuktikan recap episode aktif benar-benar dikirim
ke provider, batas prompt dinamis, adopsi Classic legacy dengan empat GET serentak,
campuran upload/panel pending dan urutan reader, recovery request tanpa charge
tambahan, serta isolasi snapshot terbit Modern selama Apply/Undo. Pengujian
menjalankan server final, bukan hanya membaca dokumen. Detail dan batas cakupan
ada pada laporan audit.

Warning lint Web yang tersisa mencakup `any`, lifecycle/ref, gambar, dan unused;
tidak ada error lint/build pada pemeriksaan akhir. Audit ini tidak mengklaim
seluruh warning lama di codebase telah diselesaikan.

Uji Classic HTTP memakai PNG fixture untuk membuktikan transport dan validasi
hash render. Uji browser terpisah menjalankan kanvas DOM asli, unggah render,
publish dan reader. Regenerasi setelah perbaikan compiler terakhir membuktikan
`senderId: "me"` menghasilkan `isMe: true`, bubble kanan dan status Terkirim.
Header generik Karakter pada fixture tidak berisi pemeran yang dipilih; itu bukan
bukti kualitas penamaan karakter oleh model nyata. Flutter diuji melalui analyzer, unit/widget,
dan build Android; perangkat fisik tidak diuji dalam sesi ini. Tidak ada panggilan
model berbayar, sehingga kualitas narasi/OCR model nyata dan biaya nyata belum
diukur. Tidak ada klaim bahwa software atau keluaran model bebas semua bug.

## Pemeriksaan akhir dan commit

- `e09f25b`: backend, kontrak bersama, memori, private storage, job, kuota,
  compiler, Apply/Undo, dan pengujiannya.
- `6f3c99a`: integrasi Web/Flutter/Admin dan regresi host/polling/cache.
- Dokumentasi riset, konfigurasi, hasil akhir, dan indeks disimpan dalam commit
  `3a3d970` setelah kedua commit kode tersebut.
- `127471e`: perbaikan audit Go/kontrak, konteks episode aktif, recovery job,
  kompatibilitas inline, adopsi Classic legacy, dan penyelarasan writer/lock.
- `b0a19cb`: perbaikan audit Web/Flutter, retry/form/recap, review proposal,
  viewport/keyboard, serta kejelasan perubahan reader Classic.
- Identitas commit: `kim007-lol`. Tidak melakukan push/deploy.
- Perubahan yang sudah ada di luar tugas AI tidak disertakan dalam commit ini.

Bug yang ditemukan dan ditutup melalui pengujian meliputi splitter SQL komentar,
urutan hasil DB tanpa tie-break, konteks lama yang berubah saat job berjalan,
pesan Classic tanpa arah, tombol Publish ketika state awal belum selesai dimuat,
redirect Publish tab baru, retry screenshot ganda, stale-cache AI, serta satu
job lambat yang semula menahan seluruh antrean. Regresi worker diulang 20 kali;
race detector Go tidak dijalankan karena lingkungan build memakai CGO disabled.

Layanan QC dimatikan setelah pengujian; data/artefak pengujian dipertahankan.
Tidak ada database produksi/aktif yang direset, dihapus, atau dimigrasikan.
