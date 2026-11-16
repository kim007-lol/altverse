# Dokumentasi Altverse (AU Reader V2)

Indeks dokumen. Semua dokumen ada di dalam `docs/`, tidak lagi berserakan di
root repo.

## Dokumen aktif (sumber kebenaran)

| Dokumen | Isi |
| --- | --- |
| [CODEBASE_DEEPDIVE.md](CODEBASE_DEEPDIVE.md) | Audit arsitektur menyeluruh: peta repo, lapisan backend, model data, alur uang, gamifikasi, media, kontrak API, dan catatan perbaikan Fase 1-9. |
| [ARSITEKTUR_DAN_ALUR_AU_MODERN.md](ARSITEKTUR_DAN_ALUR_AU_MODERN.md) | Dokumentasi arsitektur lengkap sistem AU Modern (Kontrak Skema v2, Backend Go + Cloudflare R2, Author Studio & Reader Player pada Flutter serta Web Next.js). |
| [LAPORAN_AUDIT_DAN_PANEL_ADMIN.md](LAPORAN_AUDIT_DAN_PANEL_ADMIN.md) | Laporan audit keamanan dan status panel admin. |

> Kode di `backend_golang/`, `frontend/`, dan `web_admin/` tetap sumber
> kebenaran tertinggi. Dokumen di sini menjelaskan, bukan menggantikan.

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
