-- Pasangan 000017: kembalikan indeks lama, buang indeks waktu admin.
CREATE INDEX IF NOT EXISTS idx_trx_transactions_user_id ON trx_transactions (user_id);
CREATE INDEX IF NOT EXISTS idx_trx_episode_unlocks_user_id ON trx_episode_unlocks (user_id);

DROP INDEX IF EXISTS idx_trx_top_ups_success_created;
DROP INDEX IF EXISTS idx_trx_top_ups_created;
DROP INDEX IF EXISTS idx_trx_withdrawals_success_created;
DROP INDEX IF EXISTS idx_trx_withdrawals_pending_created;
DROP INDEX IF EXISTS idx_trx_withdrawals_user_created;
DROP INDEX IF EXISTS idx_trx_transactions_user_created;
DROP INDEX IF EXISTS idx_usr_users_created;
