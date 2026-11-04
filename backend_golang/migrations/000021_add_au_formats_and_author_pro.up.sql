-- AU Klasik & AU Modern: format serial, konfigurasi HP, naskah episode, Author Pro.
--
-- Sengaja hanya kolom, tanpa tabel baru:
--   * cnt_series.au_type       : 'classic' (default, semua serial lama) | 'modern'.
--   * cnt_series.phone_config  : wallpaper, jam cerita, status aplikasi, passcode + clue.
--                                Berisi passcode, jadi TIDAK PERNAH diserialisasi ke
--                                klien pembaca (models.Series.PhoneConfig json:"-").
--   * cnt_series.characters    : bank karakter [{name, handle, avatar_url, bubble_color}].
--   * cnt_episodes.au_script   : classic = daftar blok; modern = daftar checkpoint.
--                                Server memotong per checkpoint saat mengirim ke pembaca.
--   * usr_users.author_pro_until : Pro aktif selama nilainya > NOW(). Satu kolom, tanpa
--                                boolean terpisah yang bisa tidak sinkron. Bukan
--                                author_tier, yang sudah dipakai tier gamifikasi.

ALTER TABLE cnt_series
    ADD COLUMN IF NOT EXISTS au_type      VARCHAR(20) NOT NULL DEFAULT 'classic',
    ADD COLUMN IF NOT EXISTS phone_config JSONB,
    ADD COLUMN IF NOT EXISTS characters   JSONB;

ALTER TABLE cnt_series
    ADD CONSTRAINT chk_cnt_series_au_type CHECK (au_type IN ('classic', 'modern'));

ALTER TABLE cnt_episodes
    ADD COLUMN IF NOT EXISTS au_script JSONB;

ALTER TABLE usr_users
    ADD COLUMN IF NOT EXISTS author_pro_until TIMESTAMP WITH TIME ZONE;

