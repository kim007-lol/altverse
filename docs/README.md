# Dokumentasi Altverse (AU Reader V2)

Indeks dokumen. Semua dokumen ada di dalam `docs/`, tidak lagi berserakan di
root repo.

## Dokumen aktif (sumber kebenaran)

Mulai dari [panduan audit QC Altverse 21 November](QC_ALTVERSE_2026-11-21.md) untuk melihat stage rilis, daftar perubahan, dan matriks penerimaan. Dokumen bertanggal lebih awal menyimpan bukti dari stage masing-masing.

| Dokumen | Isi |
| --- | --- |
| [Panduan audit QC Altverse](QC_ALTVERSE_2026-11-21.md) | Versi Web, API, Admin dan APK, inventaris commit, bukti pengujian, serta panduan QC per area. |
| [QC Author Studio dan Reader](qc/AU_STUDIO_2026-11-21.md) | Classic, Modern, discovery, reader, publikasi, dan regresi UI. |
| [QC QRIS, seri, dan Author Pro](qc/QRIS_SERI_DAN_AUTHOR_PRO_2026-11-21.md) | Pembayaran manual, bukti, seri dan kategori, verifikasi Admin, serta aturan paket. |
| [QC AI Author dan Router](qc/AI_AUTHOR_DAN_ROUTER_2026-11-21.md) | Alur penulisan, memori, provider, rotasi, fallback, dan kesehatan. |
| [QC akun, notifikasi, dan layar](qc/AKUN_NOTIFIKASI_DAN_LAYAR_2026-11-21.md) | Google, Firebase, isolasi akun, regresi layar, serta cache. |
| [Audit keterbacaan dan layout Studio AU](STUDIO_UI_AUDIT_2026-11-21.md) | Perbaikan Classic dan Modern di Flutter dan Web, bukti uji tema dan layar sempit, APK, serta status rilis. |
| [Hasil deploy Firebase dan Google](DEPLOY_FIREBASE_GOOGLE_2026-11-20.md) | Bukti API/Web terbaru, FCM aktif, client Google baru, rollback, validasi server, dan batas uji perangkat. |
| [Audit live dan perbaikan mobile](LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md) | Hasil endpoint publik/server, episode AI Modern/Classic, penyebab blank Profile, Google origin mismatch, notifikasi, perbaikan source, dan batas pengujian. |
| [Handoff notifikasi background](PUSH_NOTIFICATION_HANDOFF_2026-11-20.md) | Firebase Flutter/Go, keamanan sesi perangkat, credential read-only, minimum platform, dry-run, serta matriks uji perangkat. |
| [Runbook deploy AI Router untuk DevOps](DEVOPS_AI_ROUTER_DEPLOY_2026-11-20.md) | Urutan backup, master enkripsi, migrasi additive, build Go/Admin, proxy HTTPS, import credential, smoke, dan rollback. |
| [Penerimaan provider dan inventory seluruh key](AI_PROVIDER_LOCAL_ACCEPTANCE_2026-11-20.md) | Hasil uji kelima provider, 16 label key, model/format, paket terenkripsi owner, serta perintah import saat deploy. |
| [Provider AI, rotasi key, dan keamanan Admin](AI_PROVIDER_ROUTING_HANDOFF_2026-11-20.md) | Hot provider/key management, lima protokol, visibilitas pool, rotasi/failover, secret terenkripsi, dan hasil uji Go/PostgreSQL/browser. |
| [Audit kode, alur, dan UI AI Author Studio](AI_AUTHOR_STUDIO_REVIEW_2026-11-20.md) | Temuan nyata dan perbaikan audit Go/Web/Flutter, recovery, recap aktif, Classic legacy, UI layar kecil, serta bukti author sampai reader. |
| [Handoff AI Author Studio 20 November](AI_AUTHOR_STUDIO_HANDOFF_2026-11-20.md) | Implementasi lokal AI lintas Go/Web/Flutter/Admin, workflow author, memori, privasi, konfigurasi provider, dan bukti pengujian. |
| [Riset arsitektur AI Author Studio](research/2026-11-19-ai-author-studio-architecture.md) | Sumber primer, memori per series, workflow Blueprint/proposal, privasi, kontinuitas multi-sumber, dan batas evaluasi AI. |
| [Rencana AI Author Studio](plans/2026-11-19-ai-author-studio-series-memory-plan.md) | Rencana lintas Go, Web/Admin, Flutter yang diperbarui dengan job persisten, R2 terenkripsi, dan apply/undo server. |
| [AU_STUDIO_KNOWLEDGE_DAN_STATUS.md](AU_STUDIO_KNOWLEDGE_DAN_STATUS.md) | Arsitektur, riwayat, dan tujuan AU Studio, dengan rujukan status rilis 21 November. |
| [AU_STUDIO_HANDOFF_2026-11-18.md](AU_STUDIO_HANDOFF_2026-11-18.md) | Handoff teknis sesi 18 November 2026: konteks owner, riset iFake/Jeanverseis, implementasi aktual, test terakhir, gap, dan urutan kerja berikutnya. |
| [AU_STUDIO_HANDOFF_2026-11-19.md](AU_STUDIO_HANDOFF_2026-11-19.md) | Snapshot implementasi 19 November untuk Go, Next.js, dan Flutter, beserta bukti lokal dan browser. |
| [Matriks kemampuan AU Modern](research/2026-11-19-modern-capability-matrix.md) | Matriks bukti per 21 scene dan 26 aplikasi, meliputi Go, Web, Flutter, gating, keterbatasan dan perilaku yang belum diuji. |
| [DOKUMENTASI_FINAL_WEB_USER_QC.md](DOKUMENTASI_FINAL_WEB_USER_QC.md) | Panduan serah-terima & checklist QC aplikasi Web User (`web_app`), termasuk Google Sign-In/Sign-Up serta perbaikan QC-8 & QC-9. |
| [ARSITEKTUR_DAN_ALUR_AU_MODERN.md](ARSITEKTUR_DAN_ALUR_AU_MODERN.md) | Rancangan mendalam arsitektur AU Modern (Kontrak Skema v2, Backend Go + Cloudflare R2, Author Studio & Reader Player). |
| [CODEBASE_DEEPDIVE.md](CODEBASE_DEEPDIVE.md) | Snapshot audit codebase awal (29 Okt - 3 Nov 2026): peta repo, model data, alur uang, gamifikasi, & verifikasi Fase 1-9 + A-G. |
| [LAPORAN_AUDIT_DAN_PANEL_ADMIN.md](LAPORAN_AUDIT_DAN_PANEL_ADMIN.md) | Laporan milestone 5 November 2026: audit skala, panel admin (`web_admin`), QRIS/Author Pro, & FCM. |

> Kode dan kontrak di `contracts/`, `backend_golang/`, `web_app/`, `frontend/`, dan `web_admin/` tetap sumber kebenaran tertinggi. Rencana di `plans/` dan `superpowers/` dipakai sebagai konteks evolusi desain.

## Root repo (sengaja tidak dipindahkan)

| Dokumen | Alasan tetap di root |
| --- | --- |
| [README.md](../README.md) | Titik masuk repo; dibaca lebih dulu oleh siapa pun. |
| [CHANGELOG.md](../CHANGELOG.md) | Konvensi standar: changelog selalu di root. |
| [CLAUDE.md](../CLAUDE.md) | Dibaca otomatis oleh agen AI dari root. |
| [DATABASE_GUARD.md](../DATABASE_GUARD.md) | Kebijakan mengikat; dirujuk `CLAUDE.md` dan `cmd/migrate_fresh/main.go`. Sengaja mudah ditemukan. |

## Rencana & spec

- `plans/` : rencana kerja bertanggal.
- `superpowers/` : spec dan rencana dari alur brainstorming.

## Arsip

- [archive/legacy-laravel/](archive/legacy-laravel/) : 36 dokumen era backend
  Laravel/PHP. Stack-nya sudah digantikan backend Go, dan isinya merujuk path
  yang tidak ada lagi (`backend/app/Http/...`, `composer`, `Sanctum`). Disimpan
  hanya sebagai catatan sejarah keputusan produk. **Jangan** dipakai sebagai
  acuan implementasi.
