# Rencana implementasi AI Author Studio dan memori per series

Tanggal rencana: 19 November 2026. Status akhir 20 November: implementasi lokal
dan verifikasi integrasi selesai. Lihat [handoff dan hasil akhir](../AI_AUTHOR_STUDIO_HANDOFF_2026-11-20.md).
Dokumen ini menggantikan rancangan awal tiga tabel/JSONB dan migrasi
`000027` yang belum dieksekusi untuk AI. Migrasi AI yang dipilih adalah `000030`.

Keputusan dan sumber primer: [riset arsitektur](../research/2026-11-19-ai-author-studio-architecture.md).
Kontrak lintas stack: `contracts/ai-studio-contract.json` dan `ai-studio-fixture.json`.
Hasil akhir harus dibaca dari handoff pengujian, bukan diasumsikan dari checklist ini.

## Tujuan dan keputusan

- Satu series memiliki Story Bible sendiri; episode mengambil konteks episode
  sebelumnya dalam urutan nomor numerik, termasuk nomor pecahan.
- Diskusi -> Blueprint disetujui -> proposal -> Terapkan eksplisit ke draf.
- Memori/model tidak mengganti fakta paten author secara otomatis.
- Native Classic/Modern diekstrak dari kanvas aktual; sumber foto/link melalui
  digest terkonfirmasi, atau ringkasan/screenshot/tiga pertanyaan pemandu.
- Payload besar memakai R2 terenkripsi; DB hanya metadata terbatas dan pointer.
- Job AI persisten, kuota atomik, idempotensi request, CAS apply/undo di server.
- Tidak ada publikasi otomatis, perpindahan mode eksternal otomatis, maupun
  klaim bahwa model akan selalu mengingat seluruh konteks tanpa kesalahan.

## Tahap A: Batas AI yang dapat diuji

Pemilik: root, `backend_golang/pkg/aiauthor/`.

1. Provider HTTP terkonfigurasi, keluaran terstruktur, timeout/batas/refusal,
   tanpa paid retry otomatis dan tanpa output generatif palsu.
2. PrivateStore AES-GCM dengan scope author/series/episode dan validasi object key.
3. Ekstraksi native, cabang Modern, HTML aman, fingerprint, sampling gambar.
4. Compiler Classic memakai validator asli dan cast/media yang diotorisasi.
5. Compiler Modern menyisip ke satu edge dan mempertahankan field lain.
6. Inline assistance hanya mengganti teks unit terpilih.

## Tahap B: Go, persistence, dan API

Pemilik: agen backend.

1. Model dan migrasi additive `000030_create_ai_studio_series_memory.up.sql`.
2. Repository otorisasi/CAS, lease job, reservasi kuota dengan user terkini,
   idempotensi request dan penggunaan token.
3. State/memory/recap/Blueprint, freshness berdasarkan kanvas aktual.
4. Worker untuk chat, Blueprint, generate, inline, dan digest.
5. Apply/undo atomik, pengecekan source/session/memory revision.
6. Intake attachment privat, expiry/cleanup, endpoint Admin penggunaan.
7. Wiring main/config/schema dan pengujian integrasi.

Endpoint menggunakan prefix `/api/v1`; daftar authoritative di kontrak bersama.
Payload client memuat `request_id`, `expected_session_revision`,
`expected_memory_revision`, dan `expected_canvas_fingerprint` sesuai operasi.
Pemilihan cabang memakai `anchor_scene_id` dan `anchor_choice_index`.

## Tahap C: Next.js Web dan Admin

Pemilik: agen Web/Admin.

1. Client DTO mengikuti respons Go, job polling/cancel/reopen idempotent.
2. Drawer Diskusi, Blueprint, dan Ingatan Series.
3. Save-before-AI, invalidasi ketika kanvas lokal berubah, preview dan explicit apply.
4. Native Classic/Modern serta entry point foto/link/kelola episode/series.
5. Bridge recap/screenshot dan informasi kualitas/cakupan/konfirmasi.
6. Admin kill-switch, kuota Free/Pro, kesiapan provider, dan statistik penggunaan.
7. Unit/transport/component, types, lint, build, dan browser QC.

## Tahap D: Flutter

Pemilik: agen Flutter.

1. Model/client mengikuti DTO yang sama, durable job pointer dan polling.
2. Sheet tiga tab, Blueprint editable, memory, recap, private attachment.
3. Host Classic/Modern/foto/link/episode/series dan targeted inline assistance.
4. Save-before-AI, generation/session guards, apply/reload/undo server.
5. Pesan error yang menjelaskan langkah pemulihan, kuota, dan provider readiness.
6. Model/client/widget tests, analyzer, full tests, dan APK debug.

## Tahap E: Integrasi dan handoff

Pemilik: root bersama ketiga agen.

1. Telaah otorisasi, fingerprint, CAS, kuota, retry, privacy, cleanup, dan lock order.
2. Pengujian nyata lokal dengan Go/Postgres/Redis/DevStorage dan provider terkontrol.
3. Jalur Classic/Modern, konteks lintas episode, gambar/link, apply/undo dan reader.
4. Jalankan pemeriksaan empat stack setelah edit terakhir.
5. Dokumentasikan hasil yang benar-benar teramati dan prasyarat provider/deployment.
6. Commit terpilih menggunakan identitas yang sudah diotorisasi; tidak push/deploy
   atau memigrasikan database aktif sebagai bagian implementasi lokal ini.

## Perbedaan dari rencana awal

| Rencana awal | Implementasi yang dipilih |
| --- | --- |
| JSONB penuh untuk Bible, ledger, dan seluruh chat | Metadata DB kecil + payload privat terenkripsi R2 |
| Migrasi AI `000027` | Migrasi additive AI `000030` |
| Async queue in-memory untuk pekerjaan AI | Job DB persisten, lease, idempotensi dan status polling |
| Langsung Apply sesudah Blueprint | Generate proposal dahulu, lalu konfirmasi Terapkan |
| Anggap checkpoint terakhir sebagai akhir Modern | Baca `phone + script.flow`, akui banyak cabang/akhir |
| Digest otomatis berbayar saat membuka episode | Ekstraksi native deterministik; digest berbayar tindakan eksplisit |
| Hasil OCR langsung menjadi canon | Proposal ringkasan dengan kualitas/cakupan dan konfirmasi author |
| 20 jenis adegan / 24 aplikasi | Ikuti katalog source aktual, 21 diterima / 17 author / 26 aplikasi |
| Structured JSON dianggap bebas halusinasi | Bentuk JSON, validitas bisnis, dan kebenaran cerita diuji terpisah |
| "Ingat permanen" berarti semua riwayat dikirim setiap kali | Memori persisten dengan konteks terbatas dan cakupan transparan |

## Kriteria selesai

- Semua API yang ditampilkan UI terpasang dan respons client/server selaras.
- Author lain/series lain tidak dapat membaca atau menerapkan konteks/proposal.
- Retry request yang sama tidak membuat pekerjaan/pemakaian ganda.
- Stale canvas/session/memory ditolak dengan pesan yang dapat ditindaklanjuti.
- Gambar/link yang belum dipahami tidak diisi cerita rekaan dari metadata.
- Penerapan tidak menghapus karya lama, tidak merusak cabang, dan bisa di-undo
  selama belum ada edit berikutnya.
- Free/Pro diverifikasi server; UI menampilkan batas dan langkah pemulihan.
- Pemeriksaan akhir dan batas pengujian dicatat apa adanya.
