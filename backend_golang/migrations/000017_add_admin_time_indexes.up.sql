-- Indeks waktu untuk listing admin: user baru + tabel trx_* per user.
--
-- Semua ORDER BY di query ini sudah ditutup kolom unik (fase perbaikan
-- pagination), jadi indeks kompositnya meniru urutan itu persis supaya
-- Postgres bisa menghindari langkah sort dan tetap deterministik.
--
-- 1. controllers/admin/user_controller.go ListUsers
--      ORDER BY created_at DESC, id DESC OFFSET/LIMIT
--    + controllers/admin/dashboard_controller.go user_growth
--      WHERE created_at >= NOW() - INTERVAL '7 days' AND deleted_at IS NULL
--    Indeks di created_at melayani keduanya: sort "user terbaru" sekaligus
--    range scan registrasi 7 hari.
CREATE INDEX IF NOT EXISTS idx_usr_users_created ON usr_users (created_at DESC, id DESC);

-- 2. repositories/transaction_repository.go FindTransactionsByUserID
--    dan controllers/admin/coin_controller.go GetCoinHistory
--      WHERE user_id = ? ORDER BY created_at DESC, id DESC [LIMIT 50]
CREATE INDEX IF NOT EXISTS idx_trx_transactions_user_created
    ON trx_transactions (user_id, created_at DESC, id DESC);

-- idx_trx_transactions_user_id dibuang: kolom kepemimpinannya (user_id) sudah
-- ada di indeks komposit, jadi yang lama tidak menambah apa pun.
DROP INDEX IF EXISTS idx_trx_transactions_user_id;

-- 3. repositories/transaction_repository.go FindWithdrawalsByUserID
--      WHERE user_id = ? ORDER BY created_at DESC, id DESC
CREATE INDEX IF NOT EXISTS idx_trx_withdrawals_user_created
    ON trx_withdrawals (user_id, created_at DESC, id DESC);

-- Catatan: idx_trx_withdrawals_user_id sengaja TIDAK dibuang walau secara
-- teori tertutup kolom kepemimpinan indeks baru. models.Withdrawal ikut
-- di-AutoMigrate di cmd/main.go dan kolom UserID-nya bertag `index`, jadi
-- kalau dihapus akan dibuat ulang pada setiap boot.

-- 4. repositories/transaction_repository.go FindPendingWithdrawals
--      WHERE status = 'pending' ORDER BY created_at ASC, id ASC
--    dan controllers/admin/withdrawal_controller.go ListWithdrawals
--      WHERE status = ? ORDER BY created_at DESC, id DESC
--    Satu indeks ASC cukup: daftar pending dibaca forward, sedangkan filter
--    status lain dibaca mundur (b-tree scan backwards menghasilkan DESC).
--    Parsial karena antrean yang perlu diurut hanya yang masih pending;
--    idx_trx_withdrawals_status tetap ditinggalkan untuk agregat 'success'.
CREATE INDEX IF NOT EXISTS idx_trx_withdrawals_pending_created
    ON trx_withdrawals (created_at ASC, id ASC)
    WHERE status = 'pending';

CREATE INDEX IF NOT EXISTS idx_trx_withdrawals_success_created
    ON trx_withdrawals (created_at)
    WHERE status = 'success';

-- 5. controllers/admin/dashboard_controller.go recent_topups
--      ORDER BY created_at DESC LIMIT 10 (tanpa filter status)
CREATE INDEX IF NOT EXISTS idx_trx_top_ups_created
    ON trx_top_ups (created_at DESC, id DESC);

-- 6. controllers/admin/finance_controller.go revenue harian + total top-up
--      WHERE status = 'success' AND created_at >= NOW() - ?::interval
CREATE INDEX IF NOT EXISTS idx_trx_top_ups_success_created
    ON trx_top_ups (created_at)
    WHERE status = 'success';

-- 7. repositories/episode_unlock_repository.go ListByUser
--      WHERE user_id = ? ORDER BY created_at DESC, id DESC
CREATE INDEX IF NOT EXISTS idx_trx_episode_unlocks_user_created
    ON trx_episode_unlocks (user_id, created_at DESC, id DESC);

DROP INDEX IF EXISTS idx_trx_episode_unlocks_user_id;
