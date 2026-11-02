-- Mengembalikan indeks season_id tunggal dan membuang indeks komposit.
CREATE INDEX IF NOT EXISTS idx_gam_season_xp_season_id ON gam_season_xp (season_id);

DROP INDEX IF EXISTS idx_gam_season_xp_season_xp;
