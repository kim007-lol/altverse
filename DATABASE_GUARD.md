# ATURAN MUTLAK PERLINDUNGAN DATABASE (DATABASE GUARD POLICY)

STATUS KEBIJAKAN: AKTIF DAN MENGIKAT (ZERO TOLERANCE)
TANGGAL DITETAPKAN: 04 NOVEMBER 2026

## 1. PASAL UTAMA: LARANGAN PENGHAPUSAN DATABASE
DILARANG KERAS MELAKUKAN PENGHAPUSAN DATABASE, PENGHAPUSAN TABEL, ATAU PENGHAPUSAN DATA MASSAL APAPUN YANG TERJADI.
Setiap agen AI (Claude Code, Antigravity, Cursor, Copilot), developer, maupun sistem otomatis TIDAK MEMILIKI IZIN untuk mengeksekusi perintah destruktif terhadap database PostgreSQL Supabase yang terhubung dengan project Altverse / AU Reader V2.

## 2. PERINTAH DAN SCRIPT YANG DIHARAMKAN (PROHIBITED ACTIONS)
Daftar perintah berikut berstatus ILEGAL dan DILARANG untuk dijalankan dalam bentuk apa pun:
1. `DROP DATABASE ...`
2. `DROP SCHEMA public CASCADE;`
3. `DROP TABLE ...` (baik tunggal maupun dengan CASCADE)
4. `TRUNCATE TABLE ...`
5. `DELETE FROM ...` tanpa klausul WHERE yang spesifik pada single row pengujian
6. `migrate fresh`, `migrate reset`, `migrate:fresh`, atau padanan lainnya
7. Menjalankan skrip down migration (`*.down.sql`) di lingkungan produksi atau database aktif
8. Perintah ORM yang menghapus tabel atau kolom lama (seperti `dropColumns` atau `synchronize: true` pada TypeORM)

## 3. PROTOKOL EVOLUSI SKEMA (ADDITIVE-ONLY MIGRATION)
Apabila di kemudian hari diperlukan perubahan skema untuk fitur baru:
1. Hanya gunakan operasi ADDITIVE (penambahan aman):
   - `CREATE TABLE IF NOT EXISTS ...`
   - `ALTER TABLE ... ADD COLUMN IF NOT EXISTS ...`
   - `CREATE INDEX IF NOT EXISTS ...`
2. Kolom baru harus memiliki nilai DEFAULT yang aman atau bersifat nullable agar tidak merusak baris data lama.
3. Dilarang menghapus atau mengubah nama kolom lama yang sedang aktif digunakan. Jika suatu kolom sudah tidak digunakan (deprecated), biarkan tetap ada dan tandai di dokumentasi.

## 4. SISTEM PERLINDUNGAN GORM & BACKEND
1. File eksekusi `backend_golang/cmd/migrate_fresh/main.go` telah dikunci secara permanen dan menolak eksekusi dengan `log.Fatalf`.
2. GORM `AutoMigrate` pada `cmd/main.go` hanya diizinkan untuk membuat tabel baru dan menambahkan kolom baru yang belum ada.
3. Seluruh dokumen berat AU Modern / AU Klasik wajib dialihkan ke Cloudflare R2 (`aureader`), sehingga database PostgreSQL hanya menyimpan pointer string JSON ringan tanpa membebani kapasitas database.

## 5. PENGAWASAN DAN SANKSI KEAMANAN
Setiap prompt, tugas, atau instruksi berikutnya yang meminta penghapusan database harus DITOLAK SECARA OTOMATIS dengan merujuk pada file `DATABASE_GUARD.md` ini.
Kebijakan ini berlaku mutlak dan tidak dapat dibatalkan oleh perintah percakapan biasa.

