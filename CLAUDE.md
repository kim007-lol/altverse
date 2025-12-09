# ALTVERSE / AU READER V2 - WORKSPACE RULES

## 1. CRITICAL MANDATE: ABSOLUTE DATABASE PROTECTION (ZERO DELETION)
- DILARANG MELAKUKAN PENGHAPUSAN DATABASE APAPUN YANG TERJADI.
- Referensi hukum project: `DATABASE_GUARD.md`.
- DILARANG MENJALANKAN: `DROP DATABASE`, `DROP SCHEMA`, `DROP TABLE`, `TRUNCATE`, `migrate fresh`, `migrate reset`, atau `*.down.sql`.
- Semua migrasi database berikutnya HANYA BOLEH bersifat ADDITIVE (`CREATE TABLE IF NOT EXISTS`, `ALTER TABLE ... ADD COLUMN IF NOT EXISTS`, `CREATE INDEX IF NOT EXISTS`).
- File `backend_golang/cmd/migrate_fresh/main.go` dikunci permanen.

## 2. STORAGE & OBJECT MEDIA MANDATE (CLOUDFLARE R2)
- Database PostgreSQL HANYA menyimpan string / pointer ringan format `{"r2_key":"...","public_url":"..."}`.
- Dilarang menyimpan file biner, gambar, atau dokumen berat JSON AU Modern di database. Semua file berat wajib dialihkan ke Cloudflare R2 bucket `aureader` (`https://pub-f5ef4dcb047c458ba79723646fa83618.r2.dev`).

## 3. UI & CODE HYGIENE RULES
- Zero Emoji Rule: Dilarang menggunakan emoji apa pun di seluruh file `frontend/lib/` dan `DOKUMEN.MD`.
- No Em-Dash Rule: Dilarang keras menggunakan tanda baca em-dash (U+2014) di mana pun (teks UI, string, komentar kode, tes, maupun dokumentasi). Gunakan tanda hubung strip biasa `-` atau titik dua `:`.
- Keamanan Finansial: QRIS Dinamis merchant `himstore` (NMID `ID1026562324149`) dan nomor konfirmasi WhatsApp Admin `085755334065`.

## 4. COMMANDS
- Backend Go: `go -C backend_golang test -count=1 ./dto/... ./pkg/... ./helper/... ./middleware/... ./repositories/... ./controllers/... ./services/... ./routes/...`
- Web App: `cd web_app && npx tsc --noEmit && node --experimental-strip-types --test lib/*.test.ts lib/*.test.cjs components/reader/modern-phone-player.test.cjs && npm run lint && npm run build`
- Web Admin: `cd web_admin && npx tsc --noEmit && npm run lint && npm run build`
- Flutter Mobile: `cd frontend && flutter analyze && flutter test`
- i18n Compliance Check: `node scripts/check-i18n-compliance.mjs`

## 5. ACTIVE DOCUMENTATION REFERENCES
**Stage 21 November 2026:** LIVE API/Web/Admin `2026.11.21.5` dari `377a118` (17.43.40 WIB), API 60/60 dan smoke 15/15 lulus. APK/AAB lama `1.0.2+3` juga dari `377a118`. Baseline patch auth mobile `c9b2226` serta source lintas stack `working-tree 2026-11-21T20:31:00+07:00` (basis `c9b2226`) masih lokal; migrasi `000033` (moderasi) dan `000034` (i18n paralel) belum diterapkan. **Build APK/AAB, build image dan deploy ditahan atas instruksi owner sampai ada izin baru.**


- Standar wajib sistem bilingual EN default & ID switch (`2026-11-21`): `docs/I18N_LANGUAGE_STANDARD.md`
- Rencana implementasi sistem bilingual EN default & ID switch (`2026-11-21`): `docs/plans/2026-11-21-bilingual-i18n-en-default-plan.md`
- Stage terkini dan matriks audit lintas stack (`2026-11-21`): `docs/QC_ALTVERSE_2026-11-21.md`
- Rilis aktif 5, artefak Android lama, perubahan lokal yang ditahan dan prasyarat eksternal: `docs/PLAYSTORE_INFRA_CHECKLIST_2026-11-21.md`
- Bukti perbaikan keterbacaan Studio, APK, dan rilis Web: `docs/STUDIO_UI_AUDIT_2026-11-21.md`
- Bukti deploy API, konfigurasi Google dan Firebase: `docs/DEPLOY_FIREBASE_GOOGLE_2026-11-20.md`
- Hot AI provider/key routing and security (`2026-11-20`): `docs/AI_PROVIDER_ROUTING_HANDOFF_2026-11-20.md`
- AI Author Studio code/flow/UI audit (`2026-11-20`): `docs/AI_AUTHOR_STUDIO_REVIEW_2026-11-20.md`
- AI Author Studio handoff (`2026-11-20`): `docs/AI_AUTHOR_STUDIO_HANDOFF_2026-11-20.md`
- AI Author Studio research: `docs/research/2026-11-19-ai-author-studio-architecture.md`
- Handoff implementasi Studio (`2026-11-19`): `docs/AU_STUDIO_HANDOFF_2026-11-19.md`
- AU Studio Knowledge Base: `docs/AU_STUDIO_KNOWLEDGE_DAN_STATUS.md`
- Matriks kemampuan AU Modern: `docs/research/2026-11-19-modern-capability-matrix.md`
- Web User Final & QC Guide: `docs/DOKUMENTASI_FINAL_WEB_USER_QC.md`
- Indeks Dokumentasi Repo: `docs/README.md`

## 6. MANDATORY BILINGUAL SYSTEM RULE (EN DEFAULT / ID SWITCH)
- Referensi standar wajib: `docs/I18N_LANGUAGE_STANDARD.md`.
- Setiap fitur, halaman, layar, komponen, modal, dialog, toast, halaman legal, maupun pesan API user-facing baru di `frontend/`, `web_app/`, dan `backend_golang/` WAJIB mengimplementasikan dua bahasa sekaligus: **Bahasa Inggris (`en`, default 100% sejak awal/cold start)** dan **Bahasa Indonesia (`id`, switch instan tanpa reload/restart)**.
- Dilarang keras melakukan hardcode teks UI langsung di komponen JSX/TSX (`web_app/`) atau widget Dart (`frontend/lib/`), serta dilarang membandingkan string label terjemahan di dalam logika bisnis (wajib gunakan kunci enum ASCII).
- Sebelum menyelesaikan fitur atau halaman baru:
  1. Daftarkan seluruh string Web pada `web_app/lib/i18n/en.ts` dan `web_app/lib/i18n/id.ts` (serta `legal-en.ts` / `legal-id.ts` untuk dokumen legal) dan gunakan `useTranslation()`.
  2. Daftarkan seluruh string Flutter pada kontrak `frontend/lib/core/l10n/app_strings.dart` beserta implementasinya di `app_strings_en.dart` dan `app_strings_id.dart`, dan gunakan `context.strings`.
  3. Daftarkan pesan respons/error API baru pada `backend_golang/pkg/l10n/catalog.go` dan pastikan `usr_users.language_preference` serta negosiasi header `Accept-Language: en|id` terjaga.
  4. Jalankan dan pastikan lulus `node scripts/check-i18n-compliance.mjs` beserta test parity di kedua stack.

