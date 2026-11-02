-- Buang indeks parsial katalog publik (pasangan 000016).
DROP INDEX IF EXISTS idx_cnt_episodes_public_series_number;
DROP INDEX IF EXISTS idx_cnt_series_public_likes;
DROP INDEX IF EXISTS idx_cnt_series_public_views;
DROP INDEX IF EXISTS idx_cnt_series_public_newest;
DROP INDEX IF EXISTS idx_cnt_series_public_updated;
