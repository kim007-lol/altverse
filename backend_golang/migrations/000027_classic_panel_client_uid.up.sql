-- Optional creation idempotency key. Existing rows remain NULL.
ALTER TABLE classic_panels ADD COLUMN IF NOT EXISTS client_uid VARCHAR(128);
CREATE UNIQUE INDEX IF NOT EXISTS idx_classic_panels_episode_client_uid ON classic_panels (episode_id, client_uid) WHERE client_uid IS NOT NULL;
