-- Musik latar opsional per episode. music_url menyimpan path/URL objek di R2,
-- music_title label yang ditampilkan ke pembaca. Keduanya nullable.
ALTER TABLE cnt_episodes
    ADD COLUMN IF NOT EXISTS music_url   VARCHAR(512),
    ADD COLUMN IF NOT EXISTS music_title VARCHAR(255);
