-- Kolom profil tambahan yang dikirim klien Flutter dari layar profil:
--   username    → nama tampilan/handle yang bisa diedit
--   theme_color → warna tema yang dipilih pengguna (hex, mis. #4F46E5)
--   banner_url  → banner profil author (objek di R2)
-- Semua nullable; baris lama tidak terpengaruh.
ALTER TABLE usr_users
    ADD COLUMN IF NOT EXISTS username    VARCHAR(255),
    ADD COLUMN IF NOT EXISTS theme_color VARCHAR(20),
    ADD COLUMN IF NOT EXISTS banner_url  VARCHAR(512);

CREATE INDEX IF NOT EXISTS idx_usr_users_username ON usr_users (username);