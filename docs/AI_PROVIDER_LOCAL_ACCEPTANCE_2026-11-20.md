# Penerimaan provider AI dan inventory key, 20 November 2026

Dokumen ini memuat penerimaan lokal sebelum impor. Snapshot produksi setelah impor mencatat Token Harbor dan AnyModel aktif, sementara XingchiAPI, OneAI, dan Gemini dijeda. [Status impor dan QC router](QC_ALTVERSE_2026-11-21.md#ai-author-studio-dan-router)

Status: diuji dari mesin lokal dengan credential owner yang diberikan langsung.
Pendaftaran hanya dilakukan pada Go/PostgreSQL/Redis QC lokal. Tidak ada deploy,
login produksi, import credential produksi, atau perubahan database produksi.
Jalankan [runbook DevOps](DEVOPS_AI_ROUTER_DEPLOY_2026-11-20.md) setelah rilis
disepakati. Hasil ini merupakan snapshot, bukan janji provider selalu tersedia.

## Inventory yang harus dibawa saat deploy

Seluruh **16 key dari 5 provider** masuk paket import terenkripsi. Target awal
paket: **11 key aktif**, **5 key Xingchi dijeda**. Secret asli tidak dicetak di
dokumen atau disimpan di Git; label berikut merujuk tepat pada key di paket.

| Provider | Label key | Model terpilih | Format | Keputusan paket |
| --- | --- | --- | --- | --- |
| Token Harbor | `tokenharbor_15`, `tokenharbor_16`, `tokenharbor_17`, `tokenharbor_18`, `tokenharbor_19` | `deepseek-v4.1-flash:free` | `openai_compatible` | 5 aktif; masing-masing lolos JSON Studio dan probe setelah registrasi |
| AnyModel | `anymodel_1`, `anymodel_2`, `anymodel_3`, `anymodel_4` | `am/free` | `openai_compatible` | 4 aktif; masing-masing lolos JSON Studio dan probe setelah registrasi |
| OneAI | `oneai_1` | `gemini-4-neon:free` | `openai_compatible_system` | 1 aktif; probe dan job author terisolasi berhasil; pernah menolak satu request author |
| Google Gemini AI Studio | `gemini_studio_1` | `gemini-3.1-flash-lite` | `gemini` | 1 aktif; katalog, JSON Studio, vision, probe, dan job author berhasil |
| XingchiAPI | `xingchi_2`, `xingchi_3`, `xingchi_5`, `xingchi_1`, `xingchi_4` | `gpt-6.1-sol` | `openai_responses` | 5 dijeda; seluruhnya ditolak `403 client_not_allowed` sebelum dan sesudah registrasi |

Nama pada katalog adalah ID yang dilaporkan gateway. Pengujian tidak membuktikan
identitas model di balik gateway, harga, saldo tersisa, atau retensi data vendor.
Suffix `:free` bukan bukti billing nol. Seluruh prompt pengujian bersifat fiktif.

### Konfigurasi provider

| Provider | Endpoint lengkap | Vision yang diuji |
| --- | --- | --- |
| Token Harbor | `https://tokenharbor.ai/v1/chat/completions` | Ya |
| AnyModel | `https://anymodel.org/v1/chat/completions` | Ya |
| OneAI | `https://api.oneaiapikey.com/v1/chat/completions` | Tidak; request gambar ditolak, flag tetap false |
| Google Gemini AI Studio | `https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent` | Ya |
| XingchiAPI | `https://api.xingchiapi.com/v1/responses` | Belum; flag false |

Paket memakai batas output 6.000 token, timeout provider 90 detik, dan konkurensi
2 per key. Router tetap membatasi total waktu, jumlah percobaan, kemampuan
gambar, serta kuota author. Endpoint/protokol tidak bisa dialihkan selama key
terikat; perubahan tujuan harus melalui provider baru dan input ulang key.

## Lokasi secret dan cara import

Paket final pada komputer owner:

```text
C:\Users\zoan\.codex\secrets\altverse-ai-release-20261120-20273f5b\providers.dpapi
```

Ini berisi nilai lengkap seluruh 16 API key serta konfigurasi di atas, dienkripsi
dengan Windows DPAPI `CurrentUser`. Folder dibatasi untuk owner, SYSTEM, dan
Administrators. Enkripsi diuji round-trip. File tidak berada dalam repository.
SHA-256 ciphertext final dicatat dalam artefak lokal
`scratch/ai-provider-acceptance-20261120/credential-handoff.json`.

**Jalankan import dari akun Windows owner yang membuat paket.** Menyalin file ke
Linux/server atau akun Windows lain tidak memberikan kemampuan dekripsi. DevOps
dapat mendampingi owner menjalankan importer setelah backend dan Admin produksi
siap. Nilai key tidak perlu disalin ke dokumen, shell history, atau chat DevOps.
Cadangkan paket dan konteks pemulihan DPAPI owner secara aman; file terenkripsi
tanpa profil/kunci DPAPI owner tidak cukup untuk pemulihan.

Dari root repository pada Windows, periksa inventory terlebih dahulu:

```powershell
rtk proxy powershell -NoProfile -File deploy/import-ai-providers.ps1 -VaultPath C:\Users\zoan\.codex\secrets\altverse-ai-release-20261120-20273f5b\providers.dpapi
```

Default **PLAN** hanya membaca/dekripsi/validasi di memori dan menampilkan
metadata. Tidak login, mengirim request, atau mengubah konfigurasi. Jalankan
tanpa transcript, debug tracing, screen recording, atau logging input secret.

Sesudah DevOps menyelesaikan rilis dan pemeriksaan HTTPS/proxy:

```powershell
rtk proxy powershell -NoProfile -File deploy/import-ai-providers.ps1 -VaultPath C:\Users\zoan\.codex\secrets\altverse-ai-release-20261120-20273f5b\providers.dpapi -ApiBase https://api.altverse.web.id/api/v1 -Apply
```

`-Apply` meminta email dan password Admin lewat prompt. Password tidak menjadi
argumen proses. Script memeriksa role, membuat konfigurasi baru dalam keadaan
dijeda, menguji key yang memang diminta aktif, lalu mengaktifkannya hanya jika
`data.ok` benar-benar boolean true. Provider baru aktif setelah seluruh probe
aktif yang diwajibkan berhasil. Key Xingchi yang dijeda tetap didaftarkan, tetapi
tidak diprobe/diaktifkan oleh importer. Periksa izinnya melalui provider sebelum
melakukan uji eksplisit dan aktivasi manual; jangan menyamar sebagai client lain.

Konflik revisi/metadata menghentikan import tanpa overwrite atau retry. Label
yang sudah ada dengan metadata/mask sama dilewati dengan pemberitahuan bahwa
kesamaan secret belum diverifikasi. Jika import terputus setelah sebagian data
tersimpan, periksa state di Admin; jangan menghapus pool atau mengulang secara
buta. Tidak ada transaksi tunggal lintas seluruh import.

Key tetap dapat ditambah, diganti, dijeda, atau dihapus melalui Admin. Tidak ada
endpoint untuk membaca kembali nilai lengkap key yang sudah disimpan.

## Bukti pengujian provider

Uji awal mengharuskan tepat sembilan field kontrak Studio, tipe field benar,
tanpa field tambahan, serta nonce acak pada `reply_text`. HTTP 200 tanpa JSON
yang sesuai dinyatakan gagal. Untuk vision, enam angka acak hanya digambar ke
PNG, tidak dimasukkan ke prompt atau schema, lalu hasil dibandingkan.

- Token Harbor: kelima key lolos pada `deepseek-v4.1-flash:free`. Kandidat
  `mimo-v2.6-flash:free` memberi 200 tetapi gagal kontrak; tidak dipilih.
- AnyModel: keempat key lolos `am/free`; satu uji budget 1.024 berhenti karena
  panjang output, lalu lolos dengan 2.048. Satu chat author nyata mengirim
  blueprint yang tidak diminta dan menimbulkan kegagalan validasi downstream;
  perbaikan pemisahan action chat/blueprint dicatat dalam handoff implementasi.
- OneAI: `developer` ditolak oleh template model. Role `system` eksplisit lolos;
  karena itu tersedia format `openai_compatible_system`. `qwen3.8-27b:free`
  ditolak; `qwen4-max:free`/`gpt-6-luna:free` sempat `503 models_busy`. Satu
  request author ditolak konfigurasi dan berhasil fallback pada job yang sama.
  Setelah uji eksplisit ulang, job author terisolasi OneAI berhasil. Ini tidak
  membuktikan semua model OneAI kompatibel.
- Gemini: key terbaru dapat membaca katalog resmi Google (200). Katalog juga
  memuat model yang ternyata memberi 404 saat inferensi. Kandidat
  `gemini-3.5-flash` lolos Studio/vision tetapi probe sempat 503/timeout.
  Konfigurasi final `gemini-3.1-flash-lite` lolos Studio, vision, probe lewat Go,
  dan job author. Gangguan provider tidak dilabeli key mati.
- Xingchi: katalog 200 dengan satu model. Chat Completions ditolak
  `400 chat_completions_disabled`; Responses ditolak `403 client_not_allowed`
  pada kelima key, termasuk probe melalui Go. Tidak ada bypass izin client.

Probe per-key sesudah registrasi memeriksa objek `{"ok":true}` melalui adapter
server sebenarnya; keberhasilan HTTP envelope saja tidak cukup. Konkurensi
probe Admin dibatasi dua. Percobaan awal lima probe paralel membentur guard
lokal dan diulang terjadwal; ini tidak disalahartikan sebagai limit vendor.

Uji job author memakai series/episode lokal yang tidak diterbitkan. Dua percobaan
awal membentur timeout empat detik milik fixture lama; setelah fixture
disetel 90 detik, pemakaian bergiliran antarkey/provider dan fallback aman
diamati. Riwayat gagal dipertahankan dalam artefak, tidak dihapus dari statistik.

## Bukti kode, UI, dan batas penerimaan

| Pemeriksaan | Hasil yang diamati |
| --- | --- |
| Seluruh package Go, PostgreSQL QC opt-in | 1.236 tes lulus pada source final |
| `go vet ./...` | Exit 0 |
| Web author/reader | 313/313 tes lulus, 21 suite |
| Flutter | 351 tes lulus; analyzer `No issues found` |
| Admin | 22/22 tes; TypeScript, lint, dan build lulus |
| Routing HTTP terkontrol | 12/12 lulus, termasuk action chat dengan blueprint cacat; 15 request loopback fiktif, tanpa tambahan request/lease provider asli |
| Browser fixture | 20 skenario pool; 14 pemeriksaan CRUD/keamanan per desktop/mobile, termasuk kedua protokol baru |
| Snapshot Go di browser | 5 provider/16 key tampil pada desktop/mobile; mask, model, dan kesehatan key dijeda dipertahankan |
| Importer | 49 checks credential-free, termasuk HTTP loopback nyata, DPAPI, 409, ukuran respons, dan redirect |

Artefak lokal bebas nilai key:

- `scratch/ai-provider-acceptance-20261120/provider-test-results.json`
- `scratch/ai-provider-acceptance-20261120/ordinary-author-jobs.json`
- `scratch/ai-provider-acceptance-20261120/admin-state.json`
- `scratch/ai-provider-acceptance-20261120/credential-handoff.json`
- `scratch/ai-provider-acceptance-20261120/admin-browser-snapshot/`
- `.tasks/web-app-tests-final-router-20261120.log`
- `.tasks/flutter-test-final-router-20261120.log`
- `.tasks/flutter-analyze-final-router-20261120.log`

Browser snapshot adalah pengujian render baca-saja atas DTO Go sebenarnya,
bukan login browser ke production. Tes Flutter bukan uji perangkat fisik.
Uji vision PNG kecil tidak menjamin semua screenshot cerita terbaca dengan baik.
Kualitas seluruh proposal Classic/Modern dari setiap model tidak diklaim oleh
tes nonce/probe; compiler dan validasi author tetap menolak proposal tidak aman.

## Catatan keamanan untuk DevOps

Audit menemukan field credential R2 terisi pada template tracked
`deploy/.env.example`; field itu kini dikosongkan. Pengosongan file tidak
mencabut credential atau menghapus riwayat Git. Owner/DevOps perlu merotasi
credential R2 tersebut melalui Cloudflare dan memperbarui secret server dengan
prosedur yang menjaga akses object lama. Jangan mengubah master enkripsi AI
ketika melakukan rotasi akses R2. Nilai lama tidak dicetak dalam laporan ini.
