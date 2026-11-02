-- Pasangan 000018: kembalikan indeks kolom tunggal lama, buang indeks komposit.
CREATE INDEX IF NOT EXISTS idx_soc_follows_followed_id   ON soc_follows (followed_id);
CREATE INDEX IF NOT EXISTS idx_soc_comments_parent_id    ON soc_comments (parent_id);
CREATE INDEX IF NOT EXISTS idx_soc_comments_user_id      ON soc_comments (user_id);
CREATE INDEX IF NOT EXISTS idx_ntf_notifications_user_id ON ntf_notifications (user_id);
CREATE INDEX IF NOT EXISTS idx_trc_reading_histories_last_read
    ON trc_reading_histories (user_id, last_read_at DESC);

DROP INDEX IF EXISTS idx_trc_reading_histories_user_last_read;
DROP INDEX IF EXISTS idx_ntf_notifications_user_created;
DROP INDEX IF EXISTS idx_soc_comments_user_created;
DROP INDEX IF EXISTS idx_soc_comments_parent_created;
DROP INDEX IF EXISTS idx_soc_comments_episode_top;
DROP INDEX IF EXISTS idx_soc_bookmarks_user_created;
DROP INDEX IF EXISTS idx_soc_follows_follower_created;
DROP INDEX IF EXISTS idx_soc_follows_followed_created;
