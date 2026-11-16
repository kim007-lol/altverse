-- Profil per-peran: satu email boleh punya profil Reader DAN profil Author yang
-- benar-benar terpisah (nama tampilan, bio, avatar, banner, tautan sosial).
--
-- Latar masalah: sebelumnya nama/bio/avatar hanya ada sebagai kolom di
-- usr_users, dan role hanyalah satu nilai enum yang bisa berubah. Akibatnya
-- identitas penulis dan pembaca saling menimpa, dan penulis yang sedang berada
-- di mode reader ditolak saat menerima tip ("Penerima tip bukan author").
--
-- Model baru:
--   * usr_users tetap menjadi akun login (email, password, coins, level, XP).
--   * usr_role_profiles menyimpan identitas tampilan per (user, role). Satu
--     akun boleh punya 0..2 baris: satu 'reader', satu 'author'.
--   * Baris 'author' yang ADA berarti akun itu penulis sejati, terlepas dari
--     role mana yang sedang aktif. Inilah yang dipakai untuk memutuskan
--     boleh-tidaknya menerima tip dan tampil sebagai penulis.
--
-- Migrasi ini murni additive: hanya CREATE TABLE / CREATE INDEX IF NOT EXISTS
-- dan backfill, tanpa DROP/TRUNCATE. Kolom lama di usr_users TIDAK dihapus
-- (dipakai sebagai fallback sampai backfill selesai), sehingga rollback aplikasi
-- tetap aman.

CREATE TABLE IF NOT EXISTS usr_role_profiles (
    id           BIGSERIAL    PRIMARY KEY,
    user_id      BIGINT       NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
    role         usr_role     NOT NULL,
    display_name VARCHAR(255),
    username     VARCHAR(255),
    bio          TEXT,
    avatar_url   VARCHAR(512),
    banner_url   VARCHAR(512),
    pen_name     VARCHAR(255),
    social_links JSONB,
    created_at   TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at   TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    -- Satu akun hanya boleh punya satu profil per role.
    CONSTRAINT uq_usr_role_profiles_user_role UNIQUE (user_id, role)
);

CREATE INDEX IF NOT EXISTS idx_usr_role_profiles_user_id ON usr_role_profiles (user_id);
CREATE INDEX IF NOT EXISTS idx_usr_role_profiles_role    ON usr_role_profiles (role);

-- Backfill: profil reader dibuat untuk setiap akun yang belum punya, memakai
-- identitas existing. COALESCE(name, '') memakai name sebagai display_name.
INSERT INTO usr_role_profiles (user_id, role, display_name, username, bio, avatar_url, banner_url, pen_name, social_links)
SELECT
    u.id,
    'reader'::usr_role,
    u.name,
    u.username,
    u.bio,
    u.avatar_url,
    u.banner_url,
    u.pen_name,
    u.social_links
FROM usr_users u
WHERE u.deleted_at IS NULL
  AND NOT EXISTS (
      SELECT 1 FROM usr_role_profiles p WHERE p.user_id = u.id AND p.role = 'reader'
  );

-- Backfill: profil author dibuat HANYA untuk akun yang memang penulis, yaitu
-- yang punya pen_name, atau yang pernah menerbitkan serial. Akun pembaca murni
-- tidak mendapat profil author, sehingga tidak bisa tiba-tiba menerima tip.
INSERT INTO usr_role_profiles (user_id, role, display_name, username, bio, avatar_url, banner_url, pen_name, social_links)
SELECT DISTINCT
    u.id,
    'author'::usr_role,
    COALESCE(NULLIF(u.pen_name, ''), u.name),
    u.username,
    u.bio,
    u.avatar_url,
    u.banner_url,
    u.pen_name,
    u.social_links
FROM usr_users u
WHERE u.deleted_at IS NULL
  AND (
      (u.pen_name IS NOT NULL AND u.pen_name <> '')
      OR EXISTS (SELECT 1 FROM cnt_series s WHERE s.author_id = u.id AND s.deleted_at IS NULL)
  )
  AND NOT EXISTS (
      SELECT 1 FROM usr_role_profiles p WHERE p.user_id = u.id AND p.role = 'author'
  );
