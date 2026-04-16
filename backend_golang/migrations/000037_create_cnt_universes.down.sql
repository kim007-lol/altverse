DROP INDEX IF EXISTS idx_cnt_series_universe_id;

ALTER TABLE cnt_series
    DROP COLUMN IF EXISTS pen_name,
    DROP COLUMN IF EXISTS universe_id;

DROP INDEX IF EXISTS idx_cnt_universes_author_deleted;
DROP TABLE IF EXISTS cnt_universes;
