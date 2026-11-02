-- Indeks parsial untuk katalog publik (reader browse/detail).
--
-- Predikat di bawah ini ditulis SAMA PERSIS dengan SQL yang dikirim
-- repositories ke Postgres. Indeks parsial hanya bisa dipakai kalau predikat
-- query mengimplikasikan predikat indeks, jadi satu kata yang berbeda bentuk
-- (mis. `!=` vs `<>`, atau `status = 'ongoing'` vs `status <> 'draft'`) membuat
-- indeksnya mati.
--
-- repositories/series_repository.go FindAll, untuk Status == SeriesVisibleStatus
-- ("published") menghasilkan:
--     WHERE deleted_at IS NULL AND status <> 'draft'
--     ORDER BY <updated_at|created_at|total_views|total_likes> DESC, id DESC
-- Dipakai endpoint discover/home (controllers/reader/discover_controller.go)
-- dengan keempat preset urutan di repositories.seriesOrderPresets, sehingga
-- satu indeks komposit per preset.
CREATE INDEX IF NOT EXISTS idx_cnt_series_public_updated
    ON cnt_series (updated_at DESC, id DESC)
    WHERE deleted_at IS NULL AND status <> 'draft';

CREATE INDEX IF NOT EXISTS idx_cnt_series_public_newest
    ON cnt_series (created_at DESC, id DESC)
    WHERE deleted_at IS NULL AND status <> 'draft';

CREATE INDEX IF NOT EXISTS idx_cnt_series_public_views
    ON cnt_series (total_views DESC, id DESC)
    WHERE deleted_at IS NULL AND status <> 'draft';

CREATE INDEX IF NOT EXISTS idx_cnt_series_public_likes
    ON cnt_series (total_likes DESC, id DESC)
    WHERE deleted_at IS NULL AND status <> 'draft';

-- repositories/episode_repository.go FindPublishedBySeriesID menghasilkan:
--     WHERE series_id = ? AND status = 'published' AND deleted_at IS NULL
--     ORDER BY episode_number ASC OFFSET/LIMIT
-- series_id equality di depan lalu kolom urutan; UNIQUE (series_id,
-- episode_number) sudah menjamin keunikan sehingga tidak perlu tiebreaker lagi.
-- Indeks ini tidak menggantikan idx_cnt_episodes_series_id karena indeks lama
-- dipakai daftar episode author (filter tanpa status = 'published').
CREATE INDEX IF NOT EXISTS idx_cnt_episodes_public_series_number
    ON cnt_episodes (series_id, episode_number ASC)
    WHERE status = 'published' AND deleted_at IS NULL;
