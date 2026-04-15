-- Tambahan metadata karakter AU Classic untuk Profil & POV (gender, tema HP tokoh, dan nama kontak di HP tokoh lain).
ALTER TABLE classic_characters
    ADD COLUMN IF NOT EXISTS gender VARCHAR(20) NOT NULL DEFAULT 'unspecified',
    ADD COLUMN IF NOT EXISTS default_theme VARCHAR(16) NOT NULL DEFAULT 'auto',
    ADD COLUMN IF NOT EXISTS contact_aliases JSONB NOT NULL DEFAULT '{}'::jsonb;
