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

## 5. ACTIVE DOCUMENTATION REFERENCES
- Stage terkini dan matriks audit lintas stack (`2026-11-21`): `docs/QC_ALTVERSE_2026-11-21.md`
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

