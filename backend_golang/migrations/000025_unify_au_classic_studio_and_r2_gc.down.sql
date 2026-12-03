-- CATATAN: file .down.sql hanya dokumentasi dan referensi rollback manual.
-- Semua pernyataan hanya menyentuh objek baru yang dibuat oleh migrasi 000025.

DROP INDEX IF EXISTS idx_cnt_series_title_trgm;

DROP TABLE IF EXISTS classic_render_jobs;
DROP TABLE IF EXISTS classic_panel_comments;
DROP TABLE IF EXISTS classic_panel_bookmarks;

DROP INDEX IF EXISTS idx_cnt_pages_panel_uid;
ALTER TABLE cnt_pages
    DROP COLUMN IF EXISTS mime_type,
    DROP COLUMN IF EXISTS height,
    DROP COLUMN IF EXISTS width,
    DROP COLUMN IF EXISTS panel_uid,
    DROP COLUMN IF EXISTS panel_id;

DROP INDEX IF EXISTS idx_classic_panels_cast_refs;
DROP INDEX IF EXISTS idx_classic_panels_ep_pos;
DROP TABLE IF EXISTS classic_panels;

DROP INDEX IF EXISTS idx_classic_series_assets_series;
DROP TABLE IF EXISTS classic_series_assets;

ALTER TABLE cnt_episodes
    DROP COLUMN IF EXISTS classic_settings,
    DROP COLUMN IF EXISTS classic_aspect_ratio;

DROP INDEX IF EXISTS idx_classic_characters_series;
DROP TABLE IF EXISTS classic_characters;

DROP INDEX IF EXISTS idx_sys_media_gc_due;
DROP INDEX IF EXISTS idx_sys_media_sha256_active;
DROP TABLE IF EXISTS sys_media_objects;

