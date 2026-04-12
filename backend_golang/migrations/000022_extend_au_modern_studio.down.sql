-- CATATAN: file .down.sql TIDAK PERNAH dijalankan di proyek ini.
-- Lihat DATABASE_GUARD.md. File ini hanya dokumentasi supaya bentuk perubahan
-- migrasi 000022 bisa dibaca tanpa membuka file up-nya.
--
-- Semua pernyataan di bawah hanya menyentuh objek yang DIBUAT oleh 000022,
-- tidak pernah menyentuh tabel atau data yang sudah ada sebelumnya.

ALTER TABLE trc_reading_histories DROP COLUMN IF EXISTS au_state;

DROP INDEX IF EXISTS idx_cnt_series_au_type_status;
DROP INDEX IF EXISTS idx_cnt_series_au_published_slug;

ALTER TABLE cnt_episodes DROP COLUMN IF EXISTS au_schema_version;

ALTER TABLE cnt_series
    DROP COLUMN IF EXISTS au_revision,
    DROP COLUMN IF EXISTS au_published_slug,
    DROP COLUMN IF EXISTS au_schema_version;