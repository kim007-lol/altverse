package database

import (
	"log"

	"gorm.io/gorm"
)

// ensureClassicStudioSchema applies idempotent additive DDL for unified AU Classic
// studio tables, cnt_episodes settings, cnt_pages panel linkage, and R2 dedup registry.
func ensureClassicStudioSchema(db *gorm.DB) {
	statements := []struct {
		name string
		sql  string
	}{
		{
			name: "sys_media_objects",
			sql: `CREATE TABLE IF NOT EXISTS sys_media_objects (
				id BIGSERIAL PRIMARY KEY,
				r2_key VARCHAR(512) NOT NULL UNIQUE,
				sha256 CHAR(64) NOT NULL,
				mime_type VARCHAR(64) NOT NULL,
				byte_size BIGINT NOT NULL DEFAULT 0,
				width INT NOT NULL DEFAULT 0,
				height INT NOT NULL DEFAULT 0,
				ref_count INT NOT NULL DEFAULT 1,
				status VARCHAR(20) NOT NULL DEFAULT 'active',
				grace_until TIMESTAMPTZ,
				created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
				updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
			)`,
		},
		{
			name: "idx_sys_media_sha256_active",
			sql:  `CREATE INDEX IF NOT EXISTS idx_sys_media_sha256_active ON sys_media_objects (sha256) WHERE status = 'active'`,
		},
		{
			name: "idx_sys_media_gc_due",
			sql:  `CREATE INDEX IF NOT EXISTS idx_sys_media_gc_due ON sys_media_objects (status, grace_until) WHERE status = 'pending_gc'`,
		},
		{
			name: "classic_characters",
			sql: `CREATE TABLE IF NOT EXISTS classic_characters (
				id BIGSERIAL PRIMARY KEY,
				series_id BIGINT NOT NULL REFERENCES cnt_series(id) ON DELETE CASCADE,
				char_key VARCHAR(64) NOT NULL,
				display_name VARCHAR(120) NOT NULL,
				full_name VARCHAR(160),
				handle VARCHAR(80),
				avatar_r2_key VARCHAR(512),
				avatar_crop JSONB,
				avatar_color VARCHAR(16) NOT NULL DEFAULT '#38BDF8',
				role_color VARCHAR(16),
				role_tag VARCHAR(32),
				verified_tier VARCHAR(16) NOT NULL DEFAULT 'none',
				is_protagonist BOOLEAN NOT NULL DEFAULT FALSE,
				sort_order INT NOT NULL DEFAULT 0,
				created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
				updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
				UNIQUE (series_id, char_key)
			)`,
		},
		{
			name: "idx_classic_characters_series",
			sql:  `CREATE INDEX IF NOT EXISTS idx_classic_characters_series ON classic_characters (series_id, sort_order)`,
		},
		{
			name: "cnt_episodes_classic_columns",
			sql: `ALTER TABLE cnt_episodes
				ADD COLUMN IF NOT EXISTS classic_aspect_ratio VARCHAR(10) NOT NULL DEFAULT '4:5',
				ADD COLUMN IF NOT EXISTS classic_settings JSONB NOT NULL DEFAULT '{}'::jsonb`,
		},
		{
			name: "classic_series_assets",
			sql: `CREATE TABLE IF NOT EXISTS classic_series_assets (
				id BIGSERIAL PRIMARY KEY,
				series_id BIGINT NOT NULL REFERENCES cnt_series(id) ON DELETE CASCADE,
				char_key VARCHAR(64),
				asset_type VARCHAR(24) NOT NULL DEFAULT 'scene',
				label VARCHAR(120),
				r2_key VARCHAR(512) NOT NULL,
				width INT NOT NULL DEFAULT 0,
				height INT NOT NULL DEFAULT 0,
				created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
			)`,
		},
		{
			name: "idx_classic_series_assets_series",
			sql:  `CREATE INDEX IF NOT EXISTS idx_classic_series_assets_series ON classic_series_assets (series_id, asset_type)`,
		},
		{
			name: "classic_panels",
			sql: `CREATE TABLE IF NOT EXISTS classic_panels (
				id BIGSERIAL PRIMARY KEY,
				panel_uid VARCHAR(36) NOT NULL UNIQUE,
				episode_id BIGINT NOT NULL REFERENCES cnt_episodes(id) ON DELETE CASCADE,
				position INT NOT NULL,
				source_kind VARCHAR(16) NOT NULL DEFAULT 'studio',
				mode VARCHAR(32) NOT NULL DEFAULT 'chat',
				skin VARCHAR(48) NOT NULL DEFAULT 'imessage_glass',
				schema_version INT NOT NULL DEFAULT 2,
				doc_json JSONB NOT NULL DEFAULT '{}'::jsonb,
				doc_hash CHAR(64) NOT NULL DEFAULT '',
				rendered_doc_hash CHAR(64) NOT NULL DEFAULT '',
				render_r2_key VARCHAR(512),
				render_checksum CHAR(64),
				render_width INT NOT NULL DEFAULT 0,
				render_height INT NOT NULL DEFAULT 0,
				render_status VARCHAR(16) NOT NULL DEFAULT 'pending',
				render_error TEXT,
				cast_refs TEXT[] NOT NULL DEFAULT '{}',
				page_id BIGINT UNIQUE,
				created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
				updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
				UNIQUE (episode_id, position)
			)`,
		},
		{
			name: "idx_classic_panels_ep_pos",
			sql:  `CREATE INDEX IF NOT EXISTS idx_classic_panels_ep_pos ON classic_panels (episode_id, position)`,
		},
		{
			name: "idx_classic_panels_cast_refs",
			sql:  `CREATE INDEX IF NOT EXISTS idx_classic_panels_cast_refs ON classic_panels USING GIN (cast_refs)`,
		},
		{
			name: "cnt_pages_classic_columns",
			sql: `ALTER TABLE cnt_pages
				ADD COLUMN IF NOT EXISTS panel_id BIGINT REFERENCES classic_panels(id) ON DELETE SET NULL,
				ADD COLUMN IF NOT EXISTS panel_uid VARCHAR(36),
				ADD COLUMN IF NOT EXISTS width INT NOT NULL DEFAULT 0,
				ADD COLUMN IF NOT EXISTS height INT NOT NULL DEFAULT 0,
				ADD COLUMN IF NOT EXISTS mime_type VARCHAR(64)`,
		},
		{
			name: "idx_cnt_pages_panel_uid",
			sql:  `CREATE INDEX IF NOT EXISTS idx_cnt_pages_panel_uid ON cnt_pages (panel_uid) WHERE panel_uid IS NOT NULL`,
		},
		{
			name: "classic_panel_bookmarks",
			sql: `CREATE TABLE IF NOT EXISTS classic_panel_bookmarks (
				user_id BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
				panel_id BIGINT NOT NULL REFERENCES classic_panels(id) ON DELETE CASCADE,
				created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
				PRIMARY KEY (user_id, panel_id)
			)`,
		},
		{
			name: "classic_panel_comments",
			sql: `CREATE TABLE IF NOT EXISTS classic_panel_comments (
				id BIGSERIAL PRIMARY KEY,
				panel_id BIGINT NOT NULL REFERENCES classic_panels(id) ON DELETE CASCADE,
				user_id BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
				parent_id BIGINT REFERENCES classic_panel_comments(id) ON DELETE CASCADE,
				body TEXT NOT NULL,
				created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
				deleted_at TIMESTAMPTZ
			)`,
		},
		{
			name: "idx_classic_panel_comments_panel",
			sql:  `CREATE INDEX IF NOT EXISTS idx_classic_panel_comments_panel ON classic_panel_comments (panel_id, created_at)`,
		},
		{
			name: "classic_render_jobs",
			sql: `CREATE TABLE IF NOT EXISTS classic_render_jobs (
				id BIGSERIAL PRIMARY KEY,
				panel_id BIGINT NOT NULL REFERENCES classic_panels(id) ON DELETE CASCADE,
				reason VARCHAR(32) NOT NULL,
				status VARCHAR(20) NOT NULL DEFAULT 'queued',
				attempts INT NOT NULL DEFAULT 0,
				last_error TEXT,
				created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
				updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
			)`,
		},
		{
			name: "cnt_universes",
			sql: `CREATE TABLE IF NOT EXISTS cnt_universes (
				id BIGSERIAL PRIMARY KEY,
				author_id BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
				name VARCHAR(160) NOT NULL,
				premise TEXT NOT NULL DEFAULT '',
				cover_url TEXT NOT NULL DEFAULT '',
				created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
				updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
				deleted_at TIMESTAMPTZ
			)`,
		},
		{
			name: "idx_cnt_universes_author_deleted",
			sql:  `CREATE INDEX IF NOT EXISTS idx_cnt_universes_author_deleted ON cnt_universes (author_id, deleted_at)`,
		},
		{
			name: "cnt_series_universe_pen_name",
			sql: `ALTER TABLE cnt_series
				ADD COLUMN IF NOT EXISTS universe_id BIGINT REFERENCES cnt_universes(id) ON DELETE SET NULL,
				ADD COLUMN IF NOT EXISTS pen_name VARCHAR(120) NOT NULL DEFAULT ''`,
		},
		{
			name: "idx_cnt_series_universe_id",
			sql:  `CREATE INDEX IF NOT EXISTS idx_cnt_series_universe_id ON cnt_series (universe_id)`,
		},
		{
			name: "cnt_universe_characters",
			sql: `CREATE TABLE IF NOT EXISTS cnt_universe_characters (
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
			)`,
		},
		{
			name: "idx_cnt_universe_characters_universe_sort",
			sql:  `CREATE INDEX IF NOT EXISTS idx_cnt_universe_characters_universe_sort ON cnt_universe_characters (universe_id, sort_order, id)`,
		},
	}

	for _, st := range statements {
		if err := db.Exec(st.sql).Error; err != nil {
			log.Printf("[DB] Classic studio schema %s warning: %v", st.name, err)
		}
	}
}

