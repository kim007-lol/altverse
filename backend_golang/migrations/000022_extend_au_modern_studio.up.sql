-- AU Modern Author Studio: kolom pendukung skema formatVersion 2 dan
-- sinkronisasi progres baca.
--
-- Semua perubahan ADDITIVE. Tidak ada tabel yang dihapus, tidak ada baris yang
-- diubah, tidak ada kolom yang diganti namanya. Dokumen lama di phone_config
-- dan au_script tetap utuh; normalizer di pkg/modernau yang menaikkannya
-- ke formatVersion 2 saat dibaca.
--
--   * cnt_series.au_schema_version   : versi skema phone_config yang tersimpan.
--                                      0 berarti dokumen v1 lama.
--   * cnt_episodes.au_schema_version : versi skema au_script yang tersimpan.
--   * cnt_series.au_published_slug   : slug publik cerita AU Modern. Dipisah
--                                      dari meta.id internal supaya alamat
--                                      publik bisa berubah tanpa merusak
--                                      progres pembaca.
--   * cnt_series.au_revision         : penghitung revisi struktur cerita.
--   * trc_reading_histories.au_state : posisi baca lengkap (checkpoint, scene,
--                                      pesan terbaca, PIN, catatan terbuka,
--                                      atau offset gulir untuk AU Klasik).
--                                      Nullable: kosong berarti klien masih
--                                      memakai state lokalnya.

ALTER TABLE cnt_series
    ADD COLUMN IF NOT EXISTS au_schema_version INTEGER NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS au_published_slug VARCHAR(63),
    ADD COLUMN IF NOT EXISTS au_revision       INTEGER NOT NULL DEFAULT 0;

ALTER TABLE cnt_episodes
    ADD COLUMN IF NOT EXISTS au_schema_version INTEGER NOT NULL DEFAULT 0;

ALTER TABLE trc_reading_histories
    ADD COLUMN IF NOT EXISTS au_state JSONB;

CREATE INDEX IF NOT EXISTS idx_cnt_series_au_published_slug
    ON cnt_series (au_published_slug)
    WHERE au_published_slug IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_cnt_series_au_type_status
    ON cnt_series (au_type, status)
    WHERE au_type = 'modern';