CREATE TABLE IF NOT EXISTS cnt_universe_characters (
    id BIGSERIAL PRIMARY KEY,
    universe_id BIGINT NOT NULL REFERENCES cnt_universes(id) ON DELETE CASCADE,
    char_key VARCHAR(64) NOT NULL,
    display_name VARCHAR(120) NOT NULL,
    full_name VARCHAR(160),
    handle VARCHAR(80),
    avatar_r2_key TEXT,
    avatar_color VARCHAR(24) NOT NULL DEFAULT '#D97706',
    role_tag VARCHAR(60),
    verified_tier VARCHAR(16) NOT NULL DEFAULT 'none',
    is_protagonist BOOLEAN NOT NULL DEFAULT FALSE,
    gender VARCHAR(24) NOT NULL DEFAULT 'unspecified',
    default_theme VARCHAR(16) NOT NULL DEFAULT 'auto',
    contact_aliases JSONB NOT NULL DEFAULT '{}'::jsonb,
    sort_order INT NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (universe_id, char_key)
);

CREATE INDEX IF NOT EXISTS idx_cnt_universe_characters_universe_sort
    ON cnt_universe_characters (universe_id, sort_order, id);
