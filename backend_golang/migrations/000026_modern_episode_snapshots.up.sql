-- Additive only. Documents remain in R2; these columns store lightweight pointers.
ALTER TABLE cnt_episodes ADD COLUMN IF NOT EXISTS modern_draft JSONB;
ALTER TABLE cnt_episodes ADD COLUMN IF NOT EXISTS modern_published JSONB;
ALTER TABLE cnt_episodes ADD COLUMN IF NOT EXISTS modern_revision BIGINT NOT NULL DEFAULT 0;
ALTER TABLE cnt_episodes ADD COLUMN IF NOT EXISTS modern_published_revision BIGINT NOT NULL DEFAULT 0;
