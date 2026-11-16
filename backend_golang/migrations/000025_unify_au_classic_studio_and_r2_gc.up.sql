-- Migrasi additive AU Classic Unified Studio, Live-Linked Cast,
-- Registry Deduplikasi Media (SHA-256) & Garbage Collection R2.

-- 1. Registry objek media untuk deduplikasi SHA-256 & Garbage Collection R2
CREATE TABLE IF NOT EXISTS sys_media_objects (
    id          BIGSERIAL PRIMARY KEY,
    r2_key      VARCHAR(512) NOT NULL UNIQUE,
    sha256      CHAR(64) NOT NULL,
    mime_type   VARCHAR(64) NOT NULL,
    byte_size   BIGINT NOT NULL DEFAULT 0,
    width       INT NOT NULL DEFAULT 0,
    height      INT NOT NULL DEFAULT 0,
    ref_count   INT NOT NULL DEFAULT 1,
    status      VARCHAR(20) NOT NULL DEFAULT 'active',
    grace_until TIMESTAMPTZ,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_sys_media_sha256_active ON sys_media_objects (sha256) WHERE status = 'active';
CREATE INDEX IF NOT EXISTS idx_sys_media_gc_due ON sys_media_objects (status, grace_until) WHERE status = 'pending_gc';

-- 2. Live-Linked Cast per Series AU Classic
CREATE TABLE IF NOT EXISTS classic_characters (
    id             BIGSERIAL PRIMARY KEY,
    series_id      BIGINT NOT NULL REFERENCES cnt_series(id) ON DELETE CASCADE,
    char_key       VARCHAR(64) NOT NULL,
    display_name   VARCHAR(120) NOT NULL,
    full_name      VARCHAR(160),
    handle         VARCHAR(80),
    avatar_r2_key  VARCHAR(512),
    avatar_crop    JSONB,
    avatar_color   VARCHAR(16) NOT NULL DEFAULT '#38BDF8',
    role_color     VARCHAR(16),
    role_tag       VARCHAR(32),
    verified_tier  VARCHAR(16) NOT NULL DEFAULT 'none',
    is_protagonist BOOLEAN NOT NULL DEFAULT FALSE,
    sort_order     INT NOT NULL DEFAULT 0,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (series_id, char_key)
);
CREATE INDEX IF NOT EXISTS idx_classic_characters_series ON classic_characters (series_id, sort_order);

-- 3. Pengaturan AU Classic per Episode
ALTER TABLE cnt_episodes
    ADD COLUMN IF NOT EXISTS classic_aspect_ratio VARCHAR(10) NOT NULL DEFAULT '4:5',
    ADD COLUMN IF NOT EXISTS classic_settings     JSONB NOT NULL DEFAULT '{}'::jsonb;

-- 3b. Album Aset / Bank Visual per Series
CREATE TABLE IF NOT EXISTS classic_series_assets (
    id         BIGSERIAL PRIMARY KEY,
    series_id  BIGINT NOT NULL REFERENCES cnt_series(id) ON DELETE CASCADE,
    char_key   VARCHAR(64),
    asset_type VARCHAR(24) NOT NULL DEFAULT 'scene',
    label      VARCHAR(120),
    r2_key     VARCHAR(512) NOT NULL,
    width      INT NOT NULL DEFAULT 0,
    height     INT NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_classic_series_assets_series ON classic_series_assets (series_id, asset_type);

-- 4. Panel Studio & Slide Upload terpadu (1 baris = 1 foto carousel)
CREATE TABLE IF NOT EXISTS classic_panels (
    id                BIGSERIAL PRIMARY KEY,
    panel_uid         VARCHAR(36) NOT NULL UNIQUE,
    episode_id        BIGINT NOT NULL REFERENCES cnt_episodes(id) ON DELETE CASCADE,
    position          INT NOT NULL,
    source_kind       VARCHAR(16) NOT NULL DEFAULT 'studio',
    mode              VARCHAR(32) NOT NULL DEFAULT 'chat',
    skin              VARCHAR(48) NOT NULL DEFAULT 'imessage_glass',
    schema_version    INT NOT NULL DEFAULT 2,
    doc_json          JSONB NOT NULL DEFAULT '{}'::jsonb,
    doc_hash          CHAR(64) NOT NULL DEFAULT '',
    rendered_doc_hash CHAR(64) NOT NULL DEFAULT '',
    render_r2_key     VARCHAR(512),
    render_checksum   CHAR(64),
    render_width      INT NOT NULL DEFAULT 0,
    render_height     INT NOT NULL DEFAULT 0,
    render_status     VARCHAR(16) NOT NULL DEFAULT 'pending',
    render_error      TEXT,
    cast_refs         TEXT[] NOT NULL DEFAULT '{}',
    page_id           BIGINT UNIQUE,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (episode_id, position)
);
CREATE INDEX IF NOT EXISTS idx_classic_panels_ep_pos ON classic_panels (episode_id, position);
CREATE INDEX IF NOT EXISTS idx_classic_panels_cast_refs ON classic_panels USING GIN (cast_refs);

-- 5. Tambahan metadata pada cnt_pages agar reader, paywall & sosial per panel sinkron 1:1
ALTER TABLE cnt_pages
    ADD COLUMN IF NOT EXISTS panel_id   BIGINT REFERENCES classic_panels(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS panel_uid  VARCHAR(36),
    ADD COLUMN IF NOT EXISTS width      INT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS height     INT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS mime_type  VARCHAR(64);
CREATE INDEX IF NOT EXISTS idx_cnt_pages_panel_uid ON cnt_pages (panel_uid) WHERE panel_uid IS NOT NULL;

-- 6. Aksi Reader per Panel (diikat ke panel_id)
CREATE TABLE IF NOT EXISTS classic_panel_bookmarks (
    user_id    BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
    panel_id   BIGINT NOT NULL REFERENCES classic_panels(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, panel_id)
);

CREATE TABLE IF NOT EXISTS classic_panel_comments (
    id         BIGSERIAL PRIMARY KEY,
    panel_id   BIGINT NOT NULL REFERENCES classic_panels(id) ON DELETE CASCADE,
    user_id    BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
    parent_id  BIGINT REFERENCES classic_panel_comments(id) ON DELETE CASCADE,
    body       TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_classic_panel_comments_panel ON classic_panel_comments (panel_id, created_at);

-- 7. Antrean re-render (opsional audit / worker saat cast berubah massal)
CREATE TABLE IF NOT EXISTS classic_render_jobs (
    id         BIGSERIAL PRIMARY KEY,
    panel_id   BIGINT NOT NULL REFERENCES classic_panels(id) ON DELETE CASCADE,
    reason     VARCHAR(32) NOT NULL,
    status     VARCHAR(20) NOT NULL DEFAULT 'queued',
    attempts   INT NOT NULL DEFAULT 0,
    last_error TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 8. Optimasi pencarian judul karya skala tinggi
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE INDEX IF NOT EXISTS idx_cnt_series_title_trgm ON cnt_series USING gin (LOWER(title) gin_trgm_ops) WHERE deleted_at IS NULL;

