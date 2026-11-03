-- Tautan akun eksternal (hari ini: Google) ke akun usr_users.
--
-- Login Google bermuara pada satu keputusan akun (services.LoginWithGoogle):
--   (a) pasangan (provider, provider_user_id) sudah tertaut → pemiliknya login;
--   (b) email belum dipakai akun mana pun → akun reader baru lahir + baris di sini;
--   (c) email sudah dipakai akun kata sandi → DITOLAK 403 secara default,
--       karena id_token tidak boleh mengambil alih akun yang punya password.
--
-- Yang disimpan hanya identitas (sub Google), BUKAN token. Access/refresh token
-- Google tidak pernah ditulis ke kolom mana pun dalam skema ini.
--
-- Nama constraint mengikuti model (models/social_account.go) supaya SQL murni
-- dan AutoMigrate menghasilkan indeks yang sama, bukan dua indeks kembar.

CREATE TABLE IF NOT EXISTS usr_social_accounts (
    id               BIGSERIAL    PRIMARY KEY,
    user_id          BIGINT       NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
    provider         VARCHAR(32)  NOT NULL,
    provider_user_id VARCHAR(255) NOT NULL,
    -- Email milik identitas Google saat pertama ditautkan; disimpan sebagai bukti
    -- saat penautan terjadi, tidak dipakai untuk mencocokkan login berikutnya.
    email            VARCHAR(255) NOT NULL,
    created_at       TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at       TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),

    -- Satu identitas Google hanya boleh tertaut ke SATU akun. Constraint inilah
    -- yang juga menjadi jaring pengaman balapan dua login pertama yang datang
    -- bersamaan: yang kalah ditolak database, bukan membuat tautan ganda.
    CONSTRAINT uq_social_accounts_provider_sub UNIQUE (provider, provider_user_id)
);

-- Nama indeks sengaja sama dengan yang dibuat AutoMigrate (gorm tag `index` →
-- idx_<tabel>_<kolom>). Satu user boleh punya beberapa tautan (mis. Google
-- hari ini, provider lain nanti), dan pencarian per user dipakai saat audit.
CREATE INDEX IF NOT EXISTS idx_usr_social_accounts_user_id
    ON usr_social_accounts (user_id);
