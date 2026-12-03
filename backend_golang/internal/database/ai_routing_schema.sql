-- Additive-only, idempotent foundation for hot AI routing configuration.
CREATE TABLE IF NOT EXISTS ai_routing_settings (
 id SMALLINT PRIMARY KEY CHECK (id = 1), managed BOOLEAN NOT NULL DEFAULT FALSE,
 updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
INSERT INTO ai_routing_settings (id, managed) VALUES (1, FALSE) ON CONFLICT (id) DO NOTHING;
CREATE TABLE IF NOT EXISTS ai_provider_configs (
 id BIGSERIAL PRIMARY KEY, name VARCHAR(80) NOT NULL, kind VARCHAR(32) NOT NULL,
 endpoint VARCHAR(512) NOT NULL, model VARCHAR(128) NOT NULL,
 enabled BOOLEAN NOT NULL DEFAULT TRUE, supports_vision BOOLEAN NOT NULL DEFAULT FALSE,
 max_output_tokens INTEGER NOT NULL DEFAULT 6000 CHECK (max_output_tokens BETWEEN 64 AND 16000),
 timeout_seconds INTEGER NOT NULL DEFAULT 90 CHECK (timeout_seconds BETWEEN 10 AND 120),
 revision BIGINT NOT NULL DEFAULT 1,
 created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(), updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(), deleted_at TIMESTAMPTZ
);
CREATE TABLE IF NOT EXISTS ai_provider_credentials (
 id BIGSERIAL PRIMARY KEY, provider_id BIGINT NOT NULL REFERENCES ai_provider_configs(id),
 uid VARCHAR(36) NOT NULL UNIQUE, label VARCHAR(80) NOT NULL,
 ciphertext TEXT NOT NULL, key_hash CHAR(64) NOT NULL, masked_key VARCHAR(24) NOT NULL,
 enabled BOOLEAN NOT NULL DEFAULT TRUE, max_concurrent INTEGER NOT NULL DEFAULT 2 CHECK (max_concurrent BETWEEN 1 AND 16),
 revision BIGINT NOT NULL DEFAULT 1, status VARCHAR(32) NOT NULL DEFAULT 'unknown', last_code VARCHAR(32) NOT NULL DEFAULT '',
 cooldown_until TIMESTAMPTZ, last_used_at TIMESTAMPTZ, last_success_at TIMESTAMPTZ, last_failure_at TIMESTAMPTZ,
 consecutive_failures INTEGER NOT NULL DEFAULT 0,
 total_requests BIGINT NOT NULL DEFAULT 0, successes BIGINT NOT NULL DEFAULT 0, failures BIGINT NOT NULL DEFAULT 0,
 input_tokens BIGINT NOT NULL DEFAULT 0, output_tokens BIGINT NOT NULL DEFAULT 0,
 created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(), updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(), deleted_at TIMESTAMPTZ
);
CREATE UNIQUE INDEX IF NOT EXISTS uq_ai_provider_active_key ON ai_provider_credentials(provider_id,key_hash) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_ai_provider_eligible_keys ON ai_provider_credentials(enabled,last_used_at,id) WHERE deleted_at IS NULL;
CREATE TABLE IF NOT EXISTS ai_routing_leases (
 token VARCHAR(36) PRIMARY KEY, key_id BIGINT NOT NULL REFERENCES ai_provider_credentials(id),
 provider_id BIGINT NOT NULL REFERENCES ai_provider_configs(id), key_revision BIGINT NOT NULL, provider_revision BIGINT NOT NULL,
 started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(), expires_at TIMESTAMPTZ NOT NULL,
 finished_at TIMESTAMPTZ, status VARCHAR(32) NOT NULL DEFAULT 'running'
);
CREATE INDEX IF NOT EXISTS idx_ai_routing_live_leases ON ai_routing_leases(key_id,expires_at) WHERE finished_at IS NULL;
