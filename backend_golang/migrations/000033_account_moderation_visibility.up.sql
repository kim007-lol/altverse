-- A timed suspension must not share the account-erasure tombstone.
ALTER TABLE usr_users ADD COLUMN IF NOT EXISTS banned_until timestamptz;
CREATE INDEX IF NOT EXISTS idx_usr_users_banned_until
    ON usr_users (banned_until) WHERE banned_until IS NOT NULL;
