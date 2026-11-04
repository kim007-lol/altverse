ALTER TABLE usr_users DROP COLUMN IF EXISTS author_pro_until;
ALTER TABLE cnt_episodes DROP COLUMN IF EXISTS au_script;
ALTER TABLE cnt_series DROP CONSTRAINT IF EXISTS chk_cnt_series_au_type;
ALTER TABLE cnt_series
    DROP COLUMN IF EXISTS characters,
    DROP COLUMN IF EXISTS phone_config,
    DROP COLUMN IF EXISTS au_type;

