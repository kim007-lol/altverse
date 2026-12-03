-- Image rollback should retain this additive column and its moderation data.
-- Run a schema rollback only after reviewing active timed suspensions.
DROP INDEX IF EXISTS idx_usr_users_banned_until;
ALTER TABLE usr_users DROP COLUMN IF EXISTS banned_until;
