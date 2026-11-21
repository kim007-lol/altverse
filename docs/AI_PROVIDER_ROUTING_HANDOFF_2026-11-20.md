# Handoff provider AI, rotasi key, dan keamanan Admin

Router dirilis dan impor pool tercatat pada 20 November. Snapshot impor, provider yang dijeda, dan bukti uji fallback tersedia di [QC AI Author dan Router](QC_ALTVERSE_2026-11-21.md#ai-author-studio-dan-router).

Tanggal: 20 November 2026, WIB.
Branch: `kim007-lol/feat/author-studio-cross-platform`.
Status: implementasi dan verifikasi lokal selesai; belum dipush/deploy.

Pembaruan penerimaan 20 November: tersedia lima format, ringkasan kondisi pool,
`health_status` yang tetap terlihat saat dijeda, serta importer DPAPI untuk
seluruh credential owner. Lihat [inventory dan bukti provider nyata](AI_PROVIDER_LOCAL_ACCEPTANCE_2026-11-20.md)
dan [runbook DevOps](DEVOPS_AI_ROUTER_DEPLOY_2026-11-20.md). Tabel pengujian di
bawah mencatat baseline sebelumnya; verifikasi tambahan terbaru dicatat pada
bagian akhir dokumen ini. Tidak ada deployment produksi pada sesi ini.

## Hasil yang dapat digunakan

Admin dapat menambah provider dan beberapa API key, mengganti key, menjeda,
mengaktifkan kembali, menguji koneksi, dan menghapusnya. Perubahan disimpan secara
terenkripsi dan dibaca pada pemilihan rute berikutnya. Tidak perlu restart Go,
Next.js, Flutter, atau database untuk setiap perubahan konfigurasi.

Fondasinya tetap memerlukan satu rilis awal. Bootstrap additive memasang tabel
dan indeks `000031`; penambahan provider/key berikutnya tidak memerlukan SQL atau
migrasi manual. Database tetap menyimpan konfigurasi terenkripsi, metadata
kesehatan, dan lease. Dokumen cerita besar tetap memakai penyimpanan object.

Alur author dan endpoint Web/Flutter tidak berubah. Rotasi berlangsung di server,
di dalam job yang sama; key provider tidak pernah dikirim kepada author/reader.

## Alur Admin

1. Buka Settings, bagian **Provider & rotasi API key**.
2. Tambah nama provider, format API, endpoint HTTPS, ID model, kemampuan gambar,
   batas output, dan timeout. Provider kosong tidak mematikan fallback lama.
3. Tambah label key, API key, dan batas permintaan bersamaan. Form membawa revisi
   provider yang dilihat Admin; tujuan yang sudah berubah menghasilkan 409.
4. Key baru langsung eligible bila provider/key aktif. Status awal **Belum diuji**;
   pemakaian atau uji koneksi mengisi status berdasarkan respons sebenarnya.
5. Daftar menampilkan mask empat karakter terakhir, status, waktu pemulihan WIB,
   statistik, dan jumlah request yang masih berjalan. Saldo provider tidak ditebak.
6. Gunakan Pengaturan / ganti key untuk mengganti secret. Respons lama tidak boleh
   mengubah status key pengganti. Penghapusan/jeda berlaku pada pemilihan baru;
   request yang sudah terkirim mungkin tetap selesai.

Setelah key pertama berhasil didaftarkan, mode pool Admin bersifat sticky.
Menjeda/menghapus semua key tidak diam-diam menghidupkan kembali key environment.
Ini mencegah tindakan Admin dilewati oleh fallback tersembunyi.

Uji koneksi adalah tindakan Admin eksplisit yang dapat memakai token provider.
Tes mematuhi batas output provider dan memeriksa objek `{"ok":true}`. Tes tidak
membaca saldo dan tidak memakai kuota author. Pengelolaan/probe memiliki batas
input, rate limit yang ada, pembatasan probe bersamaan, dan jeda per-key.

## Protokol dan routing

| Format | Permintaan | Catatan |
| --- | --- | --- |
| OpenAI compatible | Chat Completions, developer/user messages, strict JSON Schema, `store:false`, gambar inline | Endpoint custom harus benar-benar kompatibel; mengganti key saja tidak mengubah protokol |
| OpenAI compatible (system role) | Chat Completions dengan instruksi `system` eksplisit | Untuk model kompatibel lama; tidak ada downgrade role otomatis atau pengulangan berbayar tersembunyi |
| OpenAI Responses | `/v1/responses`, `instructions`, `input`, strict `text.format`, `store:false` | Hanya output `completed` diterima; refusal/incomplete/hasil ambigu tidak diulang otomatis |
| Anthropic | Messages, Bearer API key, `anthropic-version: 2026-10-21`, `output_config.format`, gambar inline | Gunakan key yang scope workspace-nya sesuai; custom workspace headers tidak disediakan |
| Gemini | `generateContent`, `x-goog-api-key`, `responseJsonSchema`, `inlineData` | Endpoint disimpan sebagai template model; edit model dipakai oleh request berikutnya |

Provider dengan protokol lain memerlukan adapter tambahan atau endpoint yang
kompatibel. Dukungan gambar dan structured output juga bergantung pada model
yang dipilih; tidak ada klaim bahwa semua model setiap vendor cocok.

Pemilihan memakai last-use round robin di PostgreSQL, `SKIP LOCKED`, dan lease
yang membatasi konkurensi per key lintas instance Go. Vision menyaring provider
yang cocok. Batas output provider menjadi cap, bukan syarat minimum yang membuat
model berbudget lebih kecil tidak bisa dipakai.

Satu job mencoba maksimal tiga key berbeda. Sesudah penolakan yang jelas,
provider lain diprioritaskan, lalu key lain pada provider yang sama bila hanya
itu yang tersedia. Identitas job/request dan reservasi kuota author tetap satu.

Penolakan autentikasi/izin, billing, limit, atau konfigurasi yang terklasifikasi
dapat memilih rute berikutnya. `Retry-After`, reset headers, dan retry hints vendor
dihormati, termasuk jeda panjang. Limit sementara berbeda dari kuota habis,
kredensial ditolak, dan model yang tidak cocok.

Timeout setelah pengiriman, putus saat membaca respons, serta HTTP 5xx tidak
diulang berbayar secara buta. Status **Hasil belum pasti** atau gangguan dicatat;
permintaan berikutnya dapat memakai rute sehat lain. Penolakan kebijakan model
bersifat terminal dan tidak dicoba ke provider lain.

## Perlindungan secret

- API key hanya merupakan input Admin yang write-only. Browser Admin harus
  memilikinya sesaat untuk mengirim input, lalu field dan referensi transport
  dibersihkan. Ini tidak berarti secret dapat disembunyikan dari operator yang
  sedang mengetiknya atau dari browser Admin yang sudah terkompromi.
- Tidak ada endpoint reveal/copy full key. Respons, query cache, browser storage,
  DOM setelah submit, error publik, serta author Web/Flutter tidak memuat key.
  Secret writes memakai jalur async tanpa React Query mutation cache; error Axios
  diterjemahkan menjadi pesan tetap dan payload aslinya dilepas.
- Small credential ciphertext menggunakan AES-GCM dengan nonce acak, AAD yang
  terikat provider/key, dan derivasi master key terpisah dari private story data.
  Deduplikasi memakai HMAC internal. Ciphertext/hash/UID tidak dimasukkan ke DTO.
- Semua body mutasi `/admin/ai/*` dilewati sebelum capture audit, termasuk JSON
  rusak atau terlalu besar. Aksi, target, Admin, dan status tetap diaudit. JSON
  audit lain meredaksi field secret; input yang tidak dapat di-parse dihilangkan.
- Metadata provider/label diperiksa terhadap key terkait agar salah tempel tidak
  membuat key muncul di GET. Error SQL credential disenyapkan dan error upstream
  mentah tidak diteruskan. Secret yang dipantulkan dalam JSON/ID respons ditolak
  atau dibuang.
- Endpoint dan protokol terikat selama provider masih memiliki key. Untuk tujuan
  API baru, buat provider baru dan masukkan key kembali. Model/budget/status tetap
  dapat diedit. Ini mencegah write-only vault dipakai untuk mengalihkan secret
  tersimpan ke host/path lain.
- HTTPS wajib. Header forwarded hanya dipercaya dari peer proxy yang ditetapkan;
  spoof dari peer lain ditolak. Pengecualian HTTP hanya loopback development.
  Respons credential memakai `no-store, private` dan `Pragma: no-cache`.
- Egress memeriksa DNS ketika dial, mem-pin IP yang diperiksa, menolak alamat
  privat/metadata, tidak memakai proxy, dan tidak mengikuti redirect.

## Konkurensi dan perbaikan hasil review

Provider/key revision mencegah 401 terlambat merusak replacement. Completion
ordering juga melindungi cooldown 429 dari sukses lama dan melindungi sukses
terbaru dari kegagalan autentikasi lama, sambil tetap menghitung statistik.

Review menemukan deadlock konkret antara Acquire yang memegang key lalu
memerlukan FK `KEY SHARE` provider, dan Finish yang memegang provider lalu
menunggu key. Lock provider kini memakai `NO KEY UPDATE`, kompatibel dengan FK.
Regresi PostgreSQL nyata menggunakan barrier untuk memaksa interleaving tersebut.

Browser nyata menemukan duplicate key dipetakan ke 503 karena GORM sudah
menerjemahkan PostgreSQL 23505 menjadi `gorm.ErrDuplicatedKey`. Mapper sekarang
mengenali keduanya sebagai 409 tanpa detail driver atau secret. Browser diuji
ulang sampai lulus.

Form tambah key yang usang kini ditolak melalui `expected_provider_revision`.
Metadata guard berada dalam transaksi dan lock induk yang sama dengan perubahan,
sehingga pengecekan secret/tujuan tidak dapat dilewati oleh edit paralel.

## Konfigurasi dan rilis

1. Pertahankan master `AI_STUDIO_ENCRYPTION_KEY` server yang sudah dipakai.
   Jika sebelumnya kosong, implementasi memakai JWT secret sebagai fallback.
   Jangan mengganti master/fallback setelah ada data tanpa migrasi enkripsi.
2. Deploy Go, Web Admin, dan client release yang sesuai. Bootstrap `000031`
   additive dijalankan server sebelum listener. Tidak ada reset/down migration.
3. Isi `TRUSTED_PROXIES` dengan IP/CIDR reverse proxy sebenarnya bila TLS
   berakhir di proxy. Default secret-route hanya mempercayai terminator loopback;
   jangan memperluasnya ke seluruh internet. Proxy harus menimpa forwarded proto.
4. Provider/API key/model kini dapat diisi melalui Admin. `AI_STUDIO_API_KEY`,
   `AI_STUDIO_MODEL`, dan `AI_STUDIO_ENDPOINT` hanya fallback legacy sebelum
   key Admin pertama. Master secret, koneksi DB, dan object storage tetap server-only.
5. Coba key/model nyata secara terbatas, nilai kualitas Bahasa Indonesia, gambar,
   biaya, timeout, dan hasil reader; kemudian aktifkan untuk author sesuai kuota.

`store:false` hanya dikirim pada adapter OpenAI-compatible. Itu bukan janji zero
retention. Claude/Gemini mengikuti kebijakan akun/provider masing-masing dan tidak
menerima field OpenAI tersebut. Privasi provider nyata perlu dinilai pemilik.

## Verifikasi akhir yang diamati

| Pemeriksaan | Hasil dan bukti lokal |
| --- | --- |
| Go seluruh package | 1.152 lulus dalam 34 package, termasuk tiga tes PostgreSQL opt-in; `.tasks/ai-routing-go-final-20261120.log` |
| Go static check | `go vet ./...` exit 0 |
| PostgreSQL konkurensi | 16 Acquire paralel mematuhi cap 2; FK lock barrier, urutan health, key/provider revision lulus melalui repo sebenarnya |
| Web author/reader | 313/313 tes lulus; `.tasks/web-test-20261119-final.log` |
| Flutter | 351/351 tes lulus dan analyzer No issues; `.tasks/flutter-test-20261119-final.log`, `flutter-analyze-20261119-final.log` |
| Admin | 15/15 tes, typecheck, build lulus; scoped lint 0 error/0 warning |
| Routing HTTP nyata | 9/9 kasus lulus; `scratch/ai-routing-qc-20261120/report.json` |
| Regresi author HTTP | 13/13 kasus lulus setelah routing; `scratch/ai-runtime-qc-20261119/api-report.json` |
| Browser Admin nyata | Desktop/mobile CRUD ke Go/PostgreSQL lulus, duplicate 409, tidak ada full canary pada respons/DOM/storage, zero JS errors |
| Browser responsive | Kartu mobile 358 px pada viewport 390 px, dari 102 px sebelumnya; desktop 896 px tetap; `scratch/ai-routing-admin-qc-20261120/final-summary.json` |

Sembilan kasus routing HTTP mencakup transisi legacy/managed, RR a-b-a, 429 ke
provider lain dengan satu job, invalid/replacement, replacement ketika request
lama berjalan, dua protokol native, pembatasan role/secret, revocation, dan
penolakan payload rusak/besar tanpa bocor ke audit yang telah dipastikan tersimpan.

Seluruh backend HTTP memakai Go/PostgreSQL/Redis/DevStorage lokal sebenarnya,
dengan provider loopback dan canary key fiktif. Tiga tes PostgreSQL opt-in juga
mengunci database `altverse_qc` pada loopback, tidak membaca `.env`, dan tidak
melakukan bootstrap/reset database. Awal pengujian menemukan port Docker QC
berubah; runner kini mengambil port publik container berlabel milik QC langsung.

Pengulangan regresi lama mencapai kuota akun QC lama dan ditolak sesuai aturan.
Pengujian diulang dengan akun baru tanpa menaikkan batas. Cleanup screenshot
bersifat dua fase: object dihapus, kemudian tombstone direklamasi pada tick
berikutnya. Runner menunggu kedua fase; riwayat timing/kegagalan fixture disimpan.

## Peta file dan batas bukti

- `contracts/ai-provider-routing-contract.json`: kontrak Admin dan invariants.
- `backend_golang/pkg/aiauthor/{router,routing_*,endpoint,protocol}*.go`: engine,
  klasifikasi error, protokol, dan transport aman.
- `backend_golang/{models,repositories,services}/ai_routing*.go`: crypto,
  metadata, CRUD, selection, lease, dan health.
- `backend_golang/controllers/admin/ai_routing_controller.go`: batas HTTP.
- `backend_golang/middleware/{admin_audit,ai_provider_security}.go`: audit/TLS.
- `backend_golang/internal/database/ai_routing_schema.*` dan migration `000031`.
- `web_admin/components/shared/ai-provider-routing-panel.tsx` serta
  `web_admin/lib/ai-provider-routing*.ts`: form, safe projection, dan tests.
- Layout/Sidebar Admin hanya berubah class responsive; perubahan autentikasi
  yang sudah ada sebelum tugas ini dipertahankan dan tidak ikut commit fitur.

Tidak ada key nyata atau panggilan model berbayar, sehingga akses akun vendor,
kualitas keluaran model, harga, dan billing nyata belum diverifikasi. Flutter
tidak diuji pada perangkat fisik pada tugas ini; endpoint author tetap sama.
Tidak ada klaim software bebas seluruh bug atau semua protokol pihak ketiga
otomatis kompatibel. Tidak ada push/deployment/database produksi yang disentuh.

Commit kode menggunakan identitas `kim007-lol`:

- `3000307`: routing, credential control plane, crypto, protokol, audit/TLS,
  bootstrap additive, dan regresi Go/PostgreSQL.
- `2f37fea`: panel Admin write-only dan perbaikan class responsive yang dipilih
  terpisah dari perubahan autentikasi yang sudah ada.

Helper Admin, API, provider fiktif, PostgreSQL dan Redis milik QC sudah dimatikan
dengan nol job aktif. Data/artefak dipertahankan. Perubahan lokal lain di luar
scope ini tetap tidak dimasukkan ke commit fitur.

## Pembaruan penerimaan provider nyata dan rilis final

Commit tambahan aplikasi: `6b1af0d`, identitas `kim007-lol`. Tidak ada push
atau deploy. Helper API/provider, PostgreSQL, dan Redis QC sudah dihentikan
dengan nol job aktif; data konfigurasi terenkripsi dan artefak tetap disimpan.

Pengujian 20 November menambahkan format Responses dan Chat system role, status
pool dengan delapan state, kesehatan key yang bertahan saat dijeda, serta
klasifikasi `daily_limit_free` sebagai kuota habis pada 4xx. Body 5xx yang
menyebut kuota tidak boleh mengaktifkan retry berbayar.

Seluruh 16 key owner didaftarkan pada QC lokal: 11 target aktif dan lima
Xingchi dijeda karena pembatasan izin aplikasi. Model, endpoint, label, paket
DPAPI lengkap, dan prosedur import ada pada laporan penerimaan provider.
Paket berada di luar repository dan importer default PLAN tanpa jaringan.
Import produksi belum dijalankan. Key tidak perlu dipindah ke browser
author/reader, env client, atau dokumentasi plaintext.

Job author nyata menemukan chat gagal akibat blueprint tambahan yang tidak
diminta. `aiBlueprintForAction` kini memproses blueprint hanya untuk action
`blueprint`, sehingga chat tidak mengganti rencana author atau gagal karena
field tambahan tersebut. Blueprint eksplisit tetap divalidasi, dimulai belum
disetujui, dan memakai revisi berikutnya. Ini bukan perubahan kebijakan retry.

Verifikasi source final: **1.236 tes Go**, **22 tes Admin**, **313 tes Web**,
**351 tes Flutter**, analyzer Flutter bersih, `go vet` bersih, TypeScript/lint
dan build Admin berhasil. **12/12 kasus HTTP terkontrol** lulus, termasuk
reproduksi blueprint chat, Responses/system role, RR, fallback, stale revision,
dan batas secret. Suite itu hanya membuat 15 panggilan loopback fiktif;
counter request/lease seluruh provider asli tidak berubah, flag provider/key
dipulihkan, dan tidak ada lease aktif. Importer lolos **49 checks** credential-free.

Browser menguji 20 skenario pool, CRUD/protokol desktop/mobile, dan snapshot
DTO Go asli tanpa error/overflow. Ini tidak menggantikan uji perangkat Flutter
fisik atau membuktikan seluruh output model pihak ketiga selalu valid.

Template `deploy/.env.example` sebelumnya memuat credential R2; kedua field
sudah dikosongkan. Penghapusan nilai template tidak mencabut credential atau
riwayat Git. DevOps perlu merotasi akses R2 tanpa mengubah master AI secara
sembarang, sebagaimana dijelaskan di runbook.

## Referensi protokol primer

- [OpenAI rate limits](https://developers.openai.com/api/docs/guides/rate-limits)
- [Claude API overview](https://platform.claude.com/docs/en/api/overview)
- [Claude structured outputs](https://platform.claude.com/docs/en/build-with-claude/structured-outputs)
- [Claude API errors](https://platform.claude.com/docs/en/api/errors)
- [Gemini structured output](https://ai.google.dev/gemini-api/docs/structured-output)
- [Gemini generateContent](https://ai.google.dev/api/generate-content)
