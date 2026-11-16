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
- Backend: `cd backend_golang && go test ./...`
- Frontend: `cd frontend && flutter test`
- Frontend Analyzer: `cd frontend && dart analyze lib`

