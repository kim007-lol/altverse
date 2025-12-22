package database

import (
	"log"

	"gorm.io/gorm"
)

// EnsureIndexes is the offline compatibility entry point for schema, indexes,
// and counter reconciliation. Stop concurrent writers before calling it.
// HTTP startup calls EnsureSchema synchronously and EnsureRuntimeIndexes in the
// background instead; it must not reconcile counters against live increments.
func EnsureIndexes(db *gorm.DB) {
	if db == nil {
		return
	}
	EnsureSchema(db)
	EnsureIndexesAndCounters(db)
}

// EnsureIndexesAndCounters is retained for offline callers only.
func EnsureIndexesAndCounters(db *gorm.DB) {
	EnsureRuntimeIndexes(db)
	reconcileCounters(db)
}

// EnsureRuntimeIndexes creates performance indexes without reconciling counters.
// CONCURRENTLY allows ordinary writes during index builds, but still consumes
// resources and may wait for other transactions; query plans/latency are not
// guaranteed. Pass a non-transactional DB: PostgreSQL disallows concurrent index
// builds inside a transaction. IF NOT EXISTS does not validate existing indexes.
func EnsureRuntimeIndexes(db *gorm.DB) {
	if db == nil {
		return
	}
	statements := []string{
		// Reader & Content Discovery (FYP / Modern / Classic)
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cnt_series_status_views ON cnt_series (status, total_views DESC) WHERE deleted_at IS NULL`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cnt_series_status_likes ON cnt_series (status, total_likes DESC) WHERE deleted_at IS NULL`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cnt_series_status_created ON cnt_series (status, created_at DESC) WHERE deleted_at IS NULL`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cnt_series_status_updated ON cnt_series (status, updated_at DESC) WHERE deleted_at IS NULL`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cnt_series_author_status ON cnt_series (author_id, status) WHERE deleted_at IS NULL`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cnt_series_author_updated ON cnt_series (author_id, updated_at DESC, id DESC) WHERE deleted_at IS NULL`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cnt_series_au_type ON cnt_series (au_type, status) WHERE deleted_at IS NULL`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cnt_series_created_id ON cnt_series (created_at DESC, id DESC)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cnt_episodes_series_status_num ON cnt_episodes (series_id, status, episode_number ASC) WHERE deleted_at IS NULL`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cnt_episodes_series_num ON cnt_episodes (series_id, episode_number ASC, id ASC) WHERE deleted_at IS NULL`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cnt_pages_episode_num ON cnt_pages (episode_id, page_number ASC)`,

		// Tracking, Social & Notifications
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_trc_reading_histories_user_updated ON trc_reading_histories (user_id, updated_at DESC)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_trc_reading_histories_user_last_read ON trc_reading_histories (user_id, last_read_at DESC, episode_id DESC)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_trc_views_log_episode_viewed ON trc_views_log (episode_id, viewed_at DESC)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_trc_views_log_viewed_ep ON trc_views_log (viewed_at DESC, episode_id)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_soc_follows_followed ON soc_follows (followed_id)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_soc_follows_follower ON soc_follows (follower_id)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_soc_bookmarks_user_series ON soc_bookmarks (user_id, series_id)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_soc_bookmarks_series_user ON soc_bookmarks (series_id, user_id)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_soc_comments_ep_parent_created ON soc_comments (episode_id, parent_id, created_at DESC) WHERE deleted_at IS NULL`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cnt_series_genres_genre_series ON cnt_series_genres (genre_id, series_id)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_cnt_episodes_pub_time ON cnt_episodes (status, published_at DESC, created_at DESC, series_id) WHERE deleted_at IS NULL`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_soc_episode_likes_episode ON soc_episode_likes (episode_id)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_ntf_notifications_user_read_created ON ntf_notifications (user_id, is_read, created_at DESC)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_gam_season_supporters_author ON gam_season_supporters (author_id, coins_spent DESC)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_gam_season_supporters_user ON gam_season_supporters (user_id)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_gam_season_author_earnings_author ON gam_season_author_earnings (author_id, coins_earned DESC)`,

		// Finance, QRIS Top-Ups, Withdrawals & Ledger (Admin & Wallet Scale)
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_trx_top_ups_status_created ON trx_top_ups (status, created_at DESC, id DESC)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_trx_withdrawals_status_created ON trx_withdrawals (status, created_at DESC, id DESC)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_trx_transactions_user_created ON trx_transactions (user_id, created_at DESC, id DESC)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_trx_transactions_type_created ON trx_transactions (type, created_at DESC)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_trx_episode_unlocks_created_ep ON trx_episode_unlocks (created_at DESC, episode_id)`,

		// Admin Panel Users, Author Pro, Reports & Audit Logs
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_usr_users_role_created ON usr_users (role, created_at DESC, id DESC)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_usr_users_created_id ON usr_users (created_at DESC, id DESC)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_usr_users_author_pro_until ON usr_users (author_pro_until) WHERE author_pro_until IS NOT NULL`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_soc_reports_status_created ON soc_reports (status, created_at DESC, id DESC)`,
		`CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_adm_audit_logs_created_id ON adm_audit_logs (created_at DESC, id DESC)`,
	}
	failed := 0
	for _, stmt := range statements {
		if err := db.Exec(stmt).Error; err != nil {
			failed++
			log.Printf("[DB] EnsureIndexes warning: %v", err)
		}
	}
	log.Printf("[DB] Index statements: %d succeeded, %d failed (total %d)", len(statements)-failed, failed, len(statements))
}

// reconcileCounters requires an offline window without concurrent writers.
func reconcileCounters(db *gorm.DB) {
	if db == nil {
		return
	}
	// Sinkronisasi total_views dan total_likes pada cnt_series dari agregat tabel relasionalnya
	if err := db.Exec(`
		UPDATE cnt_series s
		SET total_views = COALESCE((
			SELECT SUM(e.total_views)
			FROM cnt_episodes e
			WHERE e.series_id = s.id AND e.deleted_at IS NULL
		), 0)
	`).Error; err != nil {
		log.Printf("[DB] Sync total_views warning: %v", err)
	}

	if err := db.Exec(`
		UPDATE cnt_series s
		SET total_likes = COALESCE((
			SELECT COUNT(*)
			FROM soc_series_likes sl
			WHERE sl.series_id = s.id
		), 0)
	`).Error; err != nil {
		log.Printf("[DB] Sync total_likes warning: %v", err)
	}
	log.Printf("[DB] cnt_series total_views & total_likes counters synchronized")
}

// EnsureSchema melakukan DDL skema additive dan seed data yang dipakai query.
// Bagian ini WAJIB berjalan sinkron sebelum listener HTTP menyala supaya request
// pertama tidak pernah menemui kolom atau tabel yang belum ada. Additive-only:
// tidak ada DROP/TRUNCATE.
func EnsureSchema(db *gorm.DB) {
	if db == nil {
		return
	}

	// Kolom au_state pada histori baca: query reader memilih kolom ini, jadi
	// harus ada sebelum request pertama.
	if err := db.Exec(`ALTER TABLE trc_reading_histories ADD COLUMN IF NOT EXISTS au_state JSONB`).Error; err != nil {
		log.Printf("[DB] Add au_state column warning: %v", err)
	}

	// Memastikan seluruh misi hanya memberi XP (koin hanya bisa didapat lewat top up berbayar)
	if err := db.Exec(`UPDATE gam_missions SET coin_reward = 0 WHERE coin_reward > 0`).Error; err != nil {
		log.Printf("[DB] Sync mission coin_reward warning: %v", err)
	}

	// Schema & Seed: Nameplate System & Rare Tournament Badges (tanpa emoji, icon bawaan)
	if err := db.Exec(`ALTER TABLE usr_users ADD COLUMN IF NOT EXISTS nameplate_id VARCHAR(50) DEFAULT 'default'`).Error; err != nil {
		log.Printf("[DB] Add nameplate_id column warning: %v", err)
	}

	if err := db.Exec(`
		CREATE TABLE IF NOT EXISTS usr_user_nameplates (
			user_id BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
			nameplate_id VARCHAR(50) NOT NULL,
			earned_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
			is_equipped BOOLEAN NOT NULL DEFAULT FALSE,
			PRIMARY KEY (user_id, nameplate_id)
		)
	`).Error; err != nil {
		log.Printf("[DB] Create usr_user_nameplates warning: %v", err)
	}

	// Profil per-peran: satu akun boleh punya profil Reader dan profil Author
	// yang terpisah. Baris role='author' yang ada menandai akun itu penulis
	// sejati, terlepas dari role yang sedang aktif - inilah yang dipakai untuk
	// memutuskan boleh-tidaknya menerima tip.
	if err := db.Exec(`
		CREATE TABLE IF NOT EXISTS usr_role_profiles (
			id           BIGSERIAL    PRIMARY KEY,
			user_id      BIGINT       NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
			role         usr_role     NOT NULL,
			display_name VARCHAR(255),
			username     VARCHAR(255),
			bio          TEXT,
			avatar_url   VARCHAR(512),
			banner_url   VARCHAR(512),
			pen_name     VARCHAR(255),
			social_links JSONB,
			created_at   TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
			updated_at   TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
			CONSTRAINT uq_usr_role_profiles_user_role UNIQUE (user_id, role)
		)
	`).Error; err != nil {
		log.Printf("[DB] Create usr_role_profiles warning: %v", err)
	}

	if err := db.Exec(`CREATE INDEX IF NOT EXISTS idx_usr_role_profiles_user_id ON usr_role_profiles (user_id)`).Error; err != nil {
		log.Printf("[DB] Index usr_role_profiles user_id warning: %v", err)
	}
	if err := db.Exec(`CREATE INDEX IF NOT EXISTS idx_usr_role_profiles_role ON usr_role_profiles (role)`).Error; err != nil {
		log.Printf("[DB] Index usr_role_profiles role warning: %v", err)
	}

	// Backfill profil reader untuk setiap akun aktif yang belum punya.
	// Field spesifik role (bio, avatar_url, banner_url, social_links) hanya disalin
	// bila akun memang sedang berstatus reader; pen_name tidak pernah diisi untuk reader.
	if err := db.Exec(`
		INSERT INTO usr_role_profiles (user_id, role, display_name, username, bio, avatar_url, banner_url, pen_name, social_links)
		SELECT u.id, 'reader'::usr_role, u.name, u.username,
		       CASE WHEN u.role = 'reader' THEN u.bio ELSE NULL END,
		       CASE WHEN u.role = 'reader' THEN u.avatar_url ELSE NULL END,
		       CASE WHEN u.role = 'reader' THEN u.banner_url ELSE NULL END,
		       NULL,
		       CASE WHEN u.role = 'reader' THEN u.social_links ELSE NULL END
		FROM usr_users u
		WHERE u.deleted_at IS NULL
		  AND NOT EXISTS (SELECT 1 FROM usr_role_profiles p WHERE p.user_id = u.id AND p.role = 'reader')
	`).Error; err != nil {
		log.Printf("[DB] Backfill reader profiles warning: %v", err)
	}

	// Bersihkan pen_name pada baris profil reader yang sudah terlanjur terisi dari backfill lama.
	if err := db.Exec(`UPDATE usr_role_profiles SET pen_name = NULL WHERE role = 'reader' AND pen_name IS NOT NULL`).Error; err != nil {
		log.Printf("[DB] Clean reader pen_name warning: %v", err)
	}

	// Backfill profil author hanya untuk akun yang memang penulis (punya
	// pen_name atau pernah menerbitkan serial). Pembaca murni tidak mendapat
	// profil author, jadi tidak mungkin tiba-tiba menerima tip.
	if err := db.Exec(`
		INSERT INTO usr_role_profiles (user_id, role, display_name, username, bio, avatar_url, banner_url, pen_name, social_links)
		SELECT DISTINCT u.id, 'author'::usr_role,
		       COALESCE(NULLIF(u.pen_name, ''), u.name), u.username,
		       CASE WHEN u.role = 'author' THEN u.bio ELSE NULL END,
		       CASE WHEN u.role = 'author' THEN u.avatar_url ELSE NULL END,
		       CASE WHEN u.role = 'author' THEN u.banner_url ELSE NULL END,
		       u.pen_name,
		       CASE WHEN u.role = 'author' THEN u.social_links ELSE NULL END
		FROM usr_users u
		WHERE u.deleted_at IS NULL
		  AND (
		      (u.pen_name IS NOT NULL AND u.pen_name <> '')
		      OR EXISTS (SELECT 1 FROM cnt_series s WHERE s.author_id = u.id AND s.deleted_at IS NULL)
		  )
		  AND NOT EXISTS (SELECT 1 FROM usr_role_profiles p WHERE p.user_id = u.id AND p.role = 'author')
	`).Error; err != nil {
		log.Printf("[DB] Backfill author profiles warning: %v", err)
	}

	// Kolom tautan referensi eksternal / Wattpad untuk series (AU Classic / Modern).
	if err := db.Exec(`ALTER TABLE cnt_series ADD COLUMN IF NOT EXISTS source_url VARCHAR(1024)`).Error; err != nil {
		log.Printf("[DB] Add cnt_series.source_url column warning: %v", err)
	}

	if err := db.Exec(`
		CREATE TABLE IF NOT EXISTS gam_season_reward_payouts (
			id                BIGSERIAL    PRIMARY KEY,
			season_id         BIGINT       NOT NULL REFERENCES gam_seasons(id) ON DELETE CASCADE,
			category          VARCHAR(32)  NOT NULL,
			rank              INT          NOT NULL,
			user_id           BIGINT       NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
			score             INT          NOT NULL DEFAULT 0,
			coins_awarded     INT          NOT NULL DEFAULT 0,
			pro_days_awarded  INT          NOT NULL DEFAULT 0,
			badge_slug        VARCHAR(128) NOT NULL DEFAULT '',
			nameplate_id      VARCHAR(64)  NOT NULL DEFAULT '',
			reward_expires_at TIMESTAMP WITH TIME ZONE,
			created_at        TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
			CONSTRAINT uq_gam_season_reward_payouts UNIQUE (season_id, category, user_id)
		)
	`).Error; err != nil {
		log.Printf("[DB] Create gam_season_reward_payouts warning: %v", err)
	}
	if err := db.Exec(`CREATE INDEX IF NOT EXISTS idx_gam_season_payouts_spotlight ON gam_season_reward_payouts (category, rank, reward_expires_at DESC)`).Error; err != nil {
		log.Printf("[DB] Index gam_season_reward_payouts spotlight warning: %v", err)
	}

	if err := db.Exec(`
		INSERT INTO gam_badges (name, slug, description, condition_type, condition_value, icon_url, created_at)
		VALUES
		('Season Champion', 'season-champion', 'Juara 1 Turnamen Musim Global', 'tournament_rank', 1, 'crown', NOW()),
		('Podium Perak', 'season-runner-up', 'Peringkat 2 Turnamen Musim Global', 'tournament_rank', 2, 'award', NOW()),
		('Podium Perunggu', 'season-bronze', 'Peringkat 3 Turnamen Musim Global', 'tournament_rank', 3, 'award', NOW()),
		('Top 10 Global', 'top-10-global', 'Peringkat 4-10 Turnamen Musim Global', 'tournament_rank', 10, 'award', NOW()),
		('Author of the Season', 'author-of-the-season', 'Kreator AU Terbaik #1 Musim Ini', 'author_rank', 1, 'sparkles', NOW()),
		('Elite Author', 'elite-author', 'Kreator AU Peringkat #2 Musim Ini', 'author_rank', 2, 'sparkles', NOW()),
		('Podium Author', 'rising-author', 'Kreator AU Peringkat #3 Musim Ini', 'author_rank', 3, 'sparkles', NOW()),
		('Top 10 Author', 'top-author', 'Kreator AU Top 10 Musim Ini', 'author_rank', 10, 'award', NOW()),
		('Emperor Supporter', 'emperor-supporter', 'Top Donatur Utama Musim Ini', 'supporter_rank', 1, 'gem', NOW()),
		('Royal Supporter', 'royal-supporter', 'Top 3 Donatur Musim Ini', 'supporter_rank', 3, 'gem', NOW()),
		('Top Supporter', 'top-supporter', 'Top 10 Donatur Musim Ini', 'supporter_rank', 10, 'gem', NOW())
		ON CONFLICT (slug) DO UPDATE SET
			name = EXCLUDED.name,
			description = EXCLUDED.description,
			condition_type = EXCLUDED.condition_type,
			condition_value = EXCLUDED.condition_value,
			icon_url = EXCLUDED.icon_url
	`).Error; err != nil {
		log.Printf("[DB] Seed rare badges warning: %v", err)
	}

	if err := db.Exec(`CREATE EXTENSION IF NOT EXISTS pg_trgm`).Error; err != nil {
		log.Printf("[DB] Extension pg_trgm warning: %v", err)
	} else if err := db.Exec(`CREATE INDEX IF NOT EXISTS idx_cnt_series_title_trgm ON cnt_series USING gin (LOWER(title) gin_trgm_ops) WHERE deleted_at IS NULL`).Error; err != nil {
		log.Printf("[DB] Trigram index cnt_series warning: %v", err)
	}
	ensureClassicStudioSchema(db)
}
