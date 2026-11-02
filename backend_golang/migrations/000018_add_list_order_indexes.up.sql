-- Indeks urutan untuk daftar sosial / notifikasi / riwayat baca.
--
-- Pasangan dari fase "pagination deterministik": setiap ORDER BY di repository
-- sekarang ditutup kolom unik, dan indeks di bawah ini meniru (filter equality,
-- urutan hasil) supaya Postgres bisa mengambil baris sudah terurut dari indeks
-- alih-alih sort penuh lalu OFFSET.
--
-- 1+2. repositories/social_repository.go GetFollowers / GetFollowing
--      WHERE followed_id = ? ORDER BY created_at DESC, follower_id DESC
--      WHERE follower_id  = ? ORDER BY created_at DESC, followed_id  DESC
--    created_at pada soc_follows tidak unik (dua follow bisa terjadi di detik
--    yang sama), jadi kolom PK lawan-nya dipakai sebagai tiebreaker — dan
--    sekaligus penutup indeks. Primary key (follower_id, followed_id) tidak
--    memuat created_at sehingga tidak bisa dipakai untuk urutan ini.
CREATE INDEX IF NOT EXISTS idx_soc_follows_followed_created
    ON soc_follows (followed_id, created_at DESC, follower_id DESC);

CREATE INDEX IF NOT EXISTS idx_soc_follows_follower_created
    ON soc_follows (follower_id, created_at DESC, followed_id DESC);

-- idx_soc_follows_followed_id dibuang: kolom kepemimpinannya (followed_id)
-- sudah ada di indeks komposit di atas, dan CountFollowers (COUNT per
-- followed_id) tetap dilayani.
DROP INDEX IF EXISTS idx_soc_follows_followed_id;

-- 3. repositories/social_repository.go GetBookmarks
--      WHERE user_id = ? ORDER BY created_at DESC, series_id DESC
CREATE INDEX IF NOT EXISTS idx_soc_bookmarks_user_created
    ON soc_bookmarks (user_id, created_at DESC, series_id DESC);

-- 4. repositories/social_repository.go FindCommentsByEpisodeID
--      WHERE episode_id = ? AND parent_id IS NULL AND deleted_at IS NULL
--      ORDER BY is_pinned DESC, created_at ASC, id ASC
--    Predikat parsial ditulis sama persis dengan klausa WHERE query di atas;
--    komentar balasan (parent_id IS NOT NULL) memang tidak ikut dipindai karena
--    diambil lewat Preload("Replies").
CREATE INDEX IF NOT EXISTS idx_soc_comments_episode_top
    ON soc_comments (episode_id, is_pinned DESC, created_at ASC, id ASC)
    WHERE parent_id IS NULL AND deleted_at IS NULL;

-- 5. Preload("Replies") pada query yang sama:
--      WHERE parent_id IN (...) ORDER BY created_at ASC, id ASC
--    Tanpa ORDER BY eksplisit urutan balasan serah; indeks ini menutup keduanya.
--    Tidak dibuat parsial karena models.Comment.DeletedAt bertipe *time.Time,
--    yang tidak memicu soft-delete otomatis GORM, jadi query Preload tidak
--    pernah mengirim `deleted_at IS NULL` — predikat parsial tidak akan
--    pernah terimplikasi.
CREATE INDEX IF NOT EXISTS idx_soc_comments_parent_created
    ON soc_comments (parent_id, created_at ASC, id ASC);

DROP INDEX IF EXISTS idx_soc_comments_parent_id;

-- 6. controllers/reader/social_controller.go GetMyComments
--      WHERE user_id = ? AND deleted_at IS NULL
--      ORDER BY created_at DESC, id DESC OFFSET/LIMIT
CREATE INDEX IF NOT EXISTS idx_soc_comments_user_created
    ON soc_comments (user_id, created_at DESC, id DESC);

DROP INDEX IF EXISTS idx_soc_comments_user_id;

-- 7. repositories/notification_repository.go ListByUser
--      WHERE user_id = ? [AND "type" IN (...)] ORDER BY created_at DESC, id DESC
--    idx_ntf_notifications_is_read (user_id, is_read) tetap ditinggalkan untuk
--    CountUnread; yang dibuang hanya idx_ntf_notifications_user_id karena kolom
--    kepemimpinannya tertutup indeks komposit ini.
CREATE INDEX IF NOT EXISTS idx_ntf_notifications_user_created
    ON ntf_notifications (user_id, created_at DESC, id DESC);

DROP INDEX IF EXISTS idx_ntf_notifications_user_id;

-- 8. repositories/tracking_repository.go FindReadingHistoriesByUser
--      WHERE user_id = ? ORDER BY last_read_at DESC, episode_id DESC
--    Primary key (user_id, episode_id) tidak memuat last_read_at.
CREATE INDEX IF NOT EXISTS idx_trc_reading_histories_user_last_read
    ON trc_reading_histories (user_id, last_read_at DESC, episode_id DESC);

DROP INDEX IF EXISTS idx_trc_reading_histories_last_read;
