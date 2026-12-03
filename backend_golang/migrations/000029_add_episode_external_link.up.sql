-- Additive only. Native episodes retain their existing behavior.
ALTER TABLE cnt_episodes
  ADD COLUMN IF NOT EXISTS modern_source_type VARCHAR(20) NOT NULL DEFAULT 'studio',
  ADD COLUMN IF NOT EXISTS external_url VARCHAR(1024),
  ADD COLUMN IF NOT EXISTS external_url_normalized VARCHAR(1024),
  ADD COLUMN IF NOT EXISTS external_embeddable BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS external_review_status VARCHAR(20) NOT NULL DEFAULT 'approved',
  ADD COLUMN IF NOT EXISTS external_review_reason VARCHAR(1024),
  ADD COLUMN IF NOT EXISTS external_revision BIGINT NOT NULL DEFAULT 0;
CREATE INDEX IF NOT EXISTS idx_cnt_episodes_ext_url_norm
  ON cnt_episodes (external_url_normalized)
  WHERE external_url_normalized IS NOT NULL AND deleted_at IS NULL;
