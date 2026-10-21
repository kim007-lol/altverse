-- Jumlah coin yang ditahan saat pengajuan penarikan. Diperlukan supaya
-- pengajuan bisa ditolak dengan pengembalian saldo yang tepat, dan supaya
-- tidak ada jalur di mana coin tidak pernah dipotong.
ALTER TABLE trx_withdrawals
    ADD COLUMN IF NOT EXISTS coins INT NOT NULL DEFAULT 0;