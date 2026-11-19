-- Additive AI Studio metadata only; encrypted payloads remain in R2.
CREATE TABLE IF NOT EXISTS ai_series_memories (
 series_id BIGINT PRIMARY KEY REFERENCES cnt_series(id), author_id BIGINT NOT NULL REFERENCES usr_users(id),
 revision BIGINT NOT NULL DEFAULT 1, payload_ref VARCHAR(512) NOT NULL DEFAULT '',
 created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(), updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE TABLE IF NOT EXISTS ai_episode_memories (
 episode_id BIGINT PRIMARY KEY REFERENCES cnt_episodes(id), series_id BIGINT NOT NULL REFERENCES cnt_series(id),
 author_id BIGINT NOT NULL REFERENCES usr_users(id), source_hash CHAR(64) NOT NULL, source_kind VARCHAR(32) NOT NULL,
 summary VARCHAR(1600) NOT NULL DEFAULT '', tail_text VARCHAR(2400) NOT NULL DEFAULT '',
 quality VARCHAR(16) NOT NULL DEFAULT 'sparse', confirmed BOOLEAN NOT NULL DEFAULT FALSE,
 payload_ref VARCHAR(512) NOT NULL DEFAULT '', updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE TABLE IF NOT EXISTS ai_episode_sessions (
 episode_id BIGINT PRIMARY KEY REFERENCES cnt_episodes(id), series_id BIGINT NOT NULL REFERENCES cnt_series(id),
 author_id BIGINT NOT NULL REFERENCES usr_users(id), revision BIGINT NOT NULL DEFAULT 1,
 stage VARCHAR(24) NOT NULL DEFAULT 'brainstorm', payload_ref VARCHAR(512) NOT NULL DEFAULT '',
 last_apply_id VARCHAR(36) NOT NULL DEFAULT '', created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(), updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE TABLE IF NOT EXISTS ai_generation_logs (
 id VARCHAR(36) PRIMARY KEY, author_id BIGINT NOT NULL REFERENCES usr_users(id), series_id BIGINT NOT NULL REFERENCES cnt_series(id),
 episode_id BIGINT NOT NULL REFERENCES cnt_episodes(id), request_id VARCHAR(128) NOT NULL, request_hash CHAR(64) NOT NULL,
 action VARCHAR(16) NOT NULL, bucket VARCHAR(16) NOT NULL, quota_day DATE NOT NULL, status VARCHAR(16) NOT NULL DEFAULT 'queued',
 input_ref VARCHAR(512) NOT NULL, result_ref VARCHAR(512) NOT NULL DEFAULT '', session_revision BIGINT NOT NULL,
 memory_revision BIGINT NOT NULL, canvas_fingerprint CHAR(64) NOT NULL,
 error_code VARCHAR(32) NOT NULL DEFAULT '', message VARCHAR(512) NOT NULL DEFAULT '', input_tokens BIGINT NOT NULL DEFAULT 0,
 output_tokens BIGINT NOT NULL DEFAULT 0, model VARCHAR(128) NOT NULL DEFAULT '', provider_request_id VARCHAR(128) NOT NULL DEFAULT '',
 lease_until TIMESTAMPTZ, started_at TIMESTAMPTZ, finished_at TIMESTAMPTZ,
 created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(), updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
 UNIQUE (author_id, request_id)
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_ai_one_active_user ON ai_generation_logs(author_id) WHERE status IN ('queued','running');
CREATE INDEX IF NOT EXISTS idx_ai_jobs_queue ON ai_generation_logs(status, created_at);
CREATE INDEX IF NOT EXISTS idx_ai_usage_time ON ai_generation_logs(created_at, action, author_id);
ALTER TABLE ai_generation_logs ADD COLUMN IF NOT EXISTS digest_hash VARCHAR(64) NOT NULL DEFAULT '';
CREATE INDEX IF NOT EXISTS idx_ai_digest_cache ON ai_generation_logs(author_id, series_id, digest_hash) WHERE action = 'digest' AND status = 'succeeded';
CREATE TABLE IF NOT EXISTS ai_usage_daily (
 author_id BIGINT NOT NULL REFERENCES usr_users(id), day DATE NOT NULL, bucket VARCHAR(16) NOT NULL,
 used INT NOT NULL DEFAULT 0, PRIMARY KEY(author_id, day, bucket)
);
CREATE TABLE IF NOT EXISTS ai_private_attachments (
 id VARCHAR(36) PRIMARY KEY, author_id BIGINT NOT NULL REFERENCES usr_users(id),
 series_id BIGINT NOT NULL REFERENCES cnt_series(id), episode_id BIGINT NOT NULL REFERENCES cnt_episodes(id),
 payload_ref VARCHAR(512) NOT NULL, mime VARCHAR(64) NOT NULL, expires_at TIMESTAMPTZ NOT NULL, created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_ai_attachment_expiry ON ai_private_attachments(expires_at);
ALTER TABLE ai_private_attachments ADD COLUMN IF NOT EXISTS request_id VARCHAR(128) NOT NULL DEFAULT '';
ALTER TABLE ai_private_attachments ADD COLUMN IF NOT EXISTS content_hash VARCHAR(64) NOT NULL DEFAULT '';
CREATE UNIQUE INDEX IF NOT EXISTS idx_ai_attachment_request ON ai_private_attachments(author_id, request_id) WHERE request_id <> '';
CREATE TABLE IF NOT EXISTS ai_private_objects (payload_ref VARCHAR(512) PRIMARY KEY, author_id BIGINT NOT NULL, series_id BIGINT NOT NULL, episode_id BIGINT NOT NULL, created_at TIMESTAMPTZ NOT NULL DEFAULT NOW());
CREATE INDEX IF NOT EXISTS idx_ai_private_object_age ON ai_private_objects(created_at);
CREATE TABLE IF NOT EXISTS ai_draft_applies (
 id VARCHAR(36) PRIMARY KEY, author_id BIGINT NOT NULL REFERENCES usr_users(id),
 series_id BIGINT NOT NULL REFERENCES cnt_series(id), episode_id BIGINT NOT NULL REFERENCES cnt_episodes(id),
 request_id VARCHAR(128) NOT NULL, proposal_id VARCHAR(36) NOT NULL, before_ref VARCHAR(512) NOT NULL,
 after_fingerprint CHAR(64) NOT NULL, undone BOOLEAN NOT NULL DEFAULT FALSE, created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
 UNIQUE(author_id, request_id), UNIQUE(episode_id, proposal_id)
);
