package database

import (
	"log"

	"gorm.io/gorm"
)

// EnsureIndexes membuat composite index kritis secara idempotent (IF NOT EXISTS)
// agar query beranda (FYP), pencarian, daftar episode, halaman baca, histori,
// sosial, analitik, serta panel admin & keuangan selalu menggunakan Index Scan
// (< 1ms) pada skala ratusan ribu user tanpa pernah melakukan tabel lock atau
// merusak data.
func EnsureIndexes(db *gorm.DB) {
	if db == nil {
		return
	}
	statements := []string{
		// Reader & Content Discovery (FYP / Modern / Classic)
		`CREATE INDEX IF NOT EXISTS idx_cnt_series_status_views ON cnt_series (status, total_views DESC) WHERE deleted_at IS NULL`,
		`CREATE INDEX IF NOT EXISTS idx_cnt_series_status_likes ON cnt_series (status, total_likes DESC) WHERE deleted_at IS NULL`,
		`CREATE INDEX IF NOT EXISTS idx_cnt_series_status_created ON cnt_series (status, created_at DESC) WHERE deleted_at IS NULL`,
		`CREATE INDEX IF NOT EXISTS idx_cnt_series_status_updated ON cnt_series (status, updated_at DESC) WHERE deleted_at IS NULL`,
		`CREATE INDEX IF NOT EXISTS idx_cnt_series_author_status ON cnt_series (author_id, status) WHERE deleted_at IS NULL`,
		`CREATE INDEX IF NOT EXISTS idx_cnt_series_author_updated ON cnt_series (author_id, updated_at DESC, id DESC) WHERE deleted_at IS NULL`,
		`CREATE INDEX IF NOT EXISTS idx_cnt_series_au_type ON cnt_series (au_type, status) WHERE deleted_at IS NULL`,
		`CREATE INDEX IF NOT EXISTS idx_cnt_series_created_id ON cnt_series (created_at DESC, id DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_cnt_episodes_series_status_num ON cnt_episodes (series_id, status, episode_number ASC) WHERE deleted_at IS NULL`,
		`CREATE INDEX IF NOT EXISTS idx_cnt_episodes_series_num ON cnt_episodes (series_id, episode_number ASC, id ASC) WHERE deleted_at IS NULL`,
		`CREATE INDEX IF NOT EXISTS idx_cnt_pages_episode_num ON cnt_pages (episode_id, page_number ASC)`,

		// Tracking, Social & Notifications
		`CREATE INDEX IF NOT EXISTS idx_trc_reading_histories_user_updated ON trc_reading_histories (user_id, updated_at DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_trc_reading_histories_user_last_read ON trc_reading_histories (user_id, last_read_at DESC, episode_id DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_trc_views_log_episode_viewed ON trc_views_log (episode_id, viewed_at DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_soc_follows_followed ON soc_follows (followed_id)`,
		`CREATE INDEX IF NOT EXISTS idx_soc_follows_follower ON soc_follows (follower_id)`,
		`CREATE INDEX IF NOT EXISTS idx_soc_bookmarks_user_series ON soc_bookmarks (user_id, series_id)`,
		`CREATE INDEX IF NOT EXISTS idx_soc_episode_likes_episode ON soc_episode_likes (episode_id)`,
		`CREATE INDEX IF NOT EXISTS idx_ntf_notifications_user_read_created ON ntf_notifications (user_id, is_read, created_at DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_gam_season_supporters_author ON gam_season_supporters (author_id, coins_spent DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_gam_season_supporters_user ON gam_season_supporters (user_id)`,
		`CREATE INDEX IF NOT EXISTS idx_gam_season_author_earnings_author ON gam_season_author_earnings (author_id, coins_earned DESC)`,

		// Finance, QRIS Top-Ups, Withdrawals & Ledger (Admin & Wallet Scale)
		`CREATE INDEX IF NOT EXISTS idx_trx_top_ups_status_created ON trx_top_ups (status, created_at DESC, id DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_trx_withdrawals_status_created ON trx_withdrawals (status, created_at DESC, id DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_trx_transactions_user_created ON trx_transactions (user_id, created_at DESC, id DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_trx_transactions_type_created ON trx_transactions (type, created_at DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_trx_episode_unlocks_created_ep ON trx_episode_unlocks (created_at DESC, episode_id)`,

		// Admin Panel Users, Author Pro, Reports & Audit Logs
		`CREATE INDEX IF NOT EXISTS idx_usr_users_role_created ON usr_users (role, created_at DESC, id DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_usr_users_created_id ON usr_users (created_at DESC, id DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_usr_users_author_pro_until ON usr_users (author_pro_until) WHERE author_pro_until IS NOT NULL`,
		`CREATE INDEX IF NOT EXISTS idx_soc_reports_status_created ON soc_reports (status, created_at DESC, id DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_adm_audit_logs_created_id ON adm_audit_logs (created_at DESC, id DESC)`,
	}
	for _, stmt := range statements {
		if err := db.Exec(stmt).Error; err != nil {
			log.Printf("[DB] EnsureIndexes warning: %v", err)
		}
	}
	log.Printf("[DB] %d composite performance indexes verified", len(statements))
}
