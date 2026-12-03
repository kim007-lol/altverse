ALTER TABLE classic_characters
    DROP COLUMN IF EXISTS contact_aliases,
    DROP COLUMN IF EXISTS default_theme,
    DROP COLUMN IF EXISTS gender;
