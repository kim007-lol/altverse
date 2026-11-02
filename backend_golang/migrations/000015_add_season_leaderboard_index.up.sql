-- Indeks komposit untuk papan peringkat musim.
--
-- Melayani dua query leaderboard yang selama ini melakukan sort penuh:
--   1. repositories/gamification_repository.go -> GetSeasonLeaderboard
--        WHERE season_id = ? ORDER BY xp DESC, user_id ASC OFFSET/LIMIT
--   2. controllers/admin/season_controller.go -> GetSeasonLeaderboard
--        WHERE sx.season_id = ? ... ORDER BY sx.xp DESC, sx.user_id ASC LIMIT 50
--
-- season_id diletakkan paling depan (predikat equality), lalu kolom urutan yang
-- sudah dibuat deterministik oleh fase perbaikan pagination: xp DESC ditutup
-- user_id ASC. user_id adalah bagian dari primary key (user_id, season_id) jadi
-- nilainya unik dalam satu musim; Postgres bisa membaca baris siap urutan dari
-- indeks tanpa langkah sort, dan halaman berikutnya tidak bisa melompat.
--
-- Indeks lama idx_gam_season_xp_season_id dibuang karena kolom kepemimpinannya
-- (season_id) sudah ada di indeks baru: yang lama hanya duplikat yang
-- memperlambat INSERT/UPDATE tanpa menambah kemampuan baca.
CREATE INDEX IF NOT EXISTS idx_gam_season_xp_season_xp
    ON gam_season_xp (season_id, xp DESC, user_id ASC);

DROP INDEX IF EXISTS idx_gam_season_xp_season_id;
