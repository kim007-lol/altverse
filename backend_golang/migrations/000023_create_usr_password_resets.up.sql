-- Permintaan reset kata sandi (fitur lupa password).
--
-- Token asli yang dikirim lewat email tidak pernah disimpan: kolom token_hash
-- hanya memuat SHA-256 hex dari token acak 32 byte (services/password_reset).
-- Token sekali pakai dan kedaluwarsa cepat; permintaan baru menandai semua
-- permintaan pending milik user yang sama sebagai terpakai.
--
-- Migrasi additive: hanya membuat tabel dan indeks baru, tidak mengubah tabel
-- yang sudah ada. Nama constraint/index mengikuti model (models/password_reset.go)
-- supaya SQL murni dan AutoMigrate menghasilkan objek yang sama.

CREATE TABLE IF NOT EXISTS usr_password_resets (
    id         BIGSERIAL    PRIMARY KEY,
    user_id    BIGINT       NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
    -- SHA-256 hex = 64 karakter. Unik supaya pencarian token saat konfirmasi
    -- memakai indeks dan tidak mungkin ada dua baris dengan hash sama.
    token_hash VARCHAR(64)  NOT NULL,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    -- NULL berarti belum dipakai; konfirmasi sukses mengisinya dan token
    -- tidak bisa dipakai lagi.
    used_at    TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),

    CONSTRAINT uq_usr_password_resets_token_hash UNIQUE (token_hash)
);

-- Nama indeks sengaja sama dengan yang dibuat AutoMigrate (gorm tag `index` →
-- idx_<tabel>_<kolom>). Dipakai untuk menandai permintaan pending sebelumnya
-- saat user meminta link baru.
CREATE INDEX IF NOT EXISTS idx_usr_password_resets_user_id
    ON usr_password_resets (user_id);