DROP INDEX IF EXISTS idx_usr_users_username;

ALTER TABLE usr_users
    DROP COLUMN IF EXISTS username,
    DROP COLUMN IF EXISTS theme_color,
    DROP COLUMN IF EXISTS banner_url;