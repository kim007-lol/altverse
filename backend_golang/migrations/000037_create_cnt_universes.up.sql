CREATE TABLE IF NOT EXISTS cnt_universes (
    id BIGSERIAL PRIMARY KEY,
    author_id BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
    name VARCHAR(160) NOT NULL,
    premise TEXT NOT NULL DEFAULT '',
    cover_url TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_cnt_universes_author_deleted
    ON cnt_universes (author_id, deleted_at);

ALTER TABLE cnt_series
    ADD COLUMN IF NOT EXISTS universe_id BIGINT REFERENCES cnt_universes(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS pen_name VARCHAR(120) NOT NULL DEFAULT '';

CREATE INDEX IF NOT EXISTS idx_cnt_series_universe_id
    ON cnt_series (universe_id);
