package repositories

import (
	"errors"
	"strings"
	"time"

	"aureader/backend/models"

	"gorm.io/gorm"
)

// ErrTipRecipientNotAuthor menandakan target tip bukan user ber-role author.
var ErrTipRecipientNotAuthor = errors.New("recipient is not an author")

// ErrTipDailyLimit menandakan pengirim sudah mencapai batas tip harian.
var ErrTipDailyLimit = errors.New("tip daily limit reached")

// tipDailyCapLockBase memisahkan advisory lock batas tip dari pemakaian lock
// lain di masa depan; kunci efektif = base + user id.
const tipDailyCapLockBase int64 = 4_200_000_000_000

type TransactionRepository interface {
	CreateTransaction(tx *models.Transaction) error
	FindTransactionsByUserID(userID uint64, page, perPage int) ([]models.Transaction, int64, error)
	CreateTopUp(topup *models.TopUp) error
	FindTopUpByOrderID(orderID string) (*models.TopUp, error)
	UpdateTopUp(topup *models.TopUp) error
	// FailTopUp atomically fails only a pending order; settled/failed orders are no-ops.
	FailTopUp(orderID, transactionID string) error
	// SettleTopUp flips a pending top-up to success and credits the user's coins
	// atomically and idempotently. Returns true only when this call performed the
	// credit (false if a prior/concurrent webhook already settled it).
	SettleTopUp(orderID, transactionID string) (credited bool, err error)
	CreateWithdrawal(w *models.Withdrawal) error
	FindWithdrawalsByUserID(userID uint64, page, perPage int) ([]models.Withdrawal, int64, error)
	UpdateWithdrawal(w *models.Withdrawal) error
	// HoldAndCreateWithdrawal menahan `coins` dari saldo user lalu menyimpan
	// pengajuan, keduanya dalam satu transaksi. Returns false bila saldo kurang
	// (tidak ada baris yang diubah), sehingga penarikan tanpa saldo ditolak.
	HoldAndCreateWithdrawal(w *models.Withdrawal, coins int) (held bool, err error)
	// ProcessWithdrawal atomically transitions a pending withdrawal to its final
	// state. Returns false when the row was not pending (already processed), so
	// callers can reject double-processing instead of paying out twice. Penarikan
	// yang ditolak mengembalikan coin yang ditahan.
	ProcessWithdrawal(id uint64, approved bool, notes string) (processed bool, err error)
	FindWithdrawalByID(id uint64) (*models.Withdrawal, error)
	FindPendingWithdrawals(page, perPage int) ([]models.Withdrawal, int64, error)
	// TransferTip memindahkan coin dari sender ke author dalam satu transaksi:
	// cek batas harian (atomik per pengirim), debit bersyarat (saldo cukup), cek
	// role penerima, kredit, dan dua baris ledger. Returns false when the sender
	// balance is insufficient; ErrTipDailyLimit when the daily cap is reached.
	TransferTip(fromUserID, toUserID uint64, coins int, referenceID, description string, maxTipsPerDay int, since time.Time) (bool, error)
}

type transactionRepository struct{ db *gorm.DB }

func NewTransactionRepository(db *gorm.DB) TransactionRepository {
	return &transactionRepository{db: db}
}

// Urutan daftar ledger/penarikan yang bisa di-offset. created_at saja tidak
// cukup karena dua baris bisa punya timestamp identik (batch, transaksi dalam
// satu detik yang sama); id (primary key BIGSERIAL) menutupnya.
const (
	ledgerNewestFirstOrder = "created_at DESC, id DESC"
	queueOldestFirstOrder  = "created_at ASC, id ASC"
)

func (r *transactionRepository) CreateTransaction(tx *models.Transaction) error {
	return r.db.Create(tx).Error
}

func (r *transactionRepository) FindTransactionsByUserID(userID uint64, page, perPage int) ([]models.Transaction, int64, error) {
	var txs []models.Transaction
	var total int64
	q := r.db.Model(&models.Transaction{}).Where("user_id = ?", userID)
	if err := q.Count(&total).Error; err != nil {
		return nil, 0, err
	}
	offset := (page - 1) * perPage
	err := q.Order(ledgerNewestFirstOrder).Offset(offset).Limit(perPage).Find(&txs).Error
	return txs, total, err
}

func (r *transactionRepository) CreateTopUp(topup *models.TopUp) error {
	return r.db.Create(topup).Error
}

func (r *transactionRepository) FindTopUpByOrderID(orderID string) (*models.TopUp, error) {
	var topup models.TopUp
	err := r.db.Where("midtrans_order_id = ?", orderID).First(&topup).Error
	return &topup, err
}

func (r *transactionRepository) UpdateTopUp(topup *models.TopUp) error {
	return r.db.Save(topup).Error
}

func (r *transactionRepository) FailTopUp(orderID, transactionID string) error {
	// Check the persisted state in the UPDATE, never a potentially stale read.
	// UpdateColumns limits writes to these fields, without touching paid_at or timestamps.
	return r.db.Model(&models.TopUp{}).
		Where("midtrans_order_id = ? AND status = 'pending'", orderID).
		UpdateColumns(map[string]any{
			"status":                  "failed",
			"midtrans_transaction_id": transactionID,
		}).Error
}

func (r *transactionRepository) SettleTopUp(orderID, transactionID string) (bool, error) {
	var credited bool
	err := r.db.Transaction(func(tx *gorm.DB) error {
		// Atomic state transition: only the first caller flips pending -> success,
		// so duplicate/concurrent webhooks can't double-credit.
		res := tx.Model(&models.TopUp{}).
			Where("midtrans_order_id = ? AND status <> 'success'", orderID).
			Updates(map[string]any{
				"status":                  "success",
				"midtrans_transaction_id": transactionID,
				"paid_at":                 gorm.Expr("NOW()"),
			})
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return nil // already settled - idempotent no-op
		}

		var topup models.TopUp
		if err := tx.Where("midtrans_order_id = ?", orderID).First(&topup).Error; err != nil {
			return err
		}

		// Credit coins with an atomic increment (no read-modify-write race).
		if err := tx.Model(&models.User{}).Where("id = ?", topup.UserID).
			UpdateColumn("coins", gorm.Expr("coins + ?", topup.CoinsRequested)).Error; err != nil {
			return err
		}

		ref := orderID
		if err := tx.Create(&models.Transaction{
			UserID:      topup.UserID,
			Type:        "topup",
			Coins:       topup.CoinsRequested,
			AmountIDR:   topup.AmountIDR,
			ReferenceID: &ref,
		}).Error; err != nil {
			return err
		}
		credited = true
		return nil
	})
	return credited, err
}

func (r *transactionRepository) CreateWithdrawal(w *models.Withdrawal) error {
	return r.db.Create(w).Error
}

// HoldAndCreateWithdrawal menahan coin dari saldo dan menyimpan pengajuan dalam
// satu transaksi. Update bersyarat (coins >= ?) yang membuatnya aman dari race:
// dua pengajuan bersamaan tidak bisa menahan saldo yang sama dua kali.
func (r *transactionRepository) HoldAndCreateWithdrawal(w *models.Withdrawal, coins int) (bool, error) {
	held := false
	err := r.db.Transaction(func(tx *gorm.DB) error {
		res := tx.Model(&models.User{}).
			Where("id = ? AND coins >= ?", w.UserID, coins).
			UpdateColumn("coins", gorm.Expr("coins - ?", coins))
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return nil // saldo tidak cukup - tidak ada yang diubah
		}
		held = true
		return tx.Create(w).Error
	})
	return held, err
}

func (r *transactionRepository) FindWithdrawalsByUserID(userID uint64, page, perPage int) ([]models.Withdrawal, int64, error) {
	var withdrawals []models.Withdrawal
	var total int64
	q := r.db.Model(&models.Withdrawal{}).Where("user_id = ?", userID)
	if err := q.Count(&total).Error; err != nil {
		return nil, 0, err
	}
	offset := (page - 1) * perPage
	err := q.Order(ledgerNewestFirstOrder).Offset(offset).Limit(perPage).Find(&withdrawals).Error
	return withdrawals, total, err
}

func (r *transactionRepository) UpdateWithdrawal(w *models.Withdrawal) error {
	return r.db.Save(w).Error
}

func (r *transactionRepository) ProcessWithdrawal(id uint64, approved bool, notes string) (bool, error) {
	status := "failed"
	if approved {
		status = "success"
	}
	updates := map[string]any{
		"status":       status,
		"processed_at": gorm.Expr("NOW()"),
	}
	if notes != "" {
		updates["notes"] = notes
	}
	processed := false
	err := r.db.Transaction(func(tx *gorm.DB) error {
		// Conditional transition: only a still-pending row is updated, so a second
		// call (double-click / retry) affects zero rows and is not processed again.
		res := tx.Model(&models.Withdrawal{}).
			Where("id = ? AND status = 'pending'", id).
			Updates(updates)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected != 1 {
			return nil
		}
		processed = true

		// Ditolak → kembalikan coin yang ditahan saat pengajuan. Dilakukan di
		// transaksi yang sama supaya status dan saldo tidak pernah terpisah.
		if !approved {
			var w models.Withdrawal
			if err := tx.Select("user_id", "coins").First(&w, id).Error; err != nil {
				return err
			}
			if w.Coins > 0 {
				return tx.Model(&models.User{}).Where("id = ?", w.UserID).
					UpdateColumn("coins", gorm.Expr("coins + ?", w.Coins)).Error
			}
		}
		return nil
	})
	return processed, err
}

func (r *transactionRepository) FindWithdrawalByID(id uint64) (*models.Withdrawal, error) {
	var w models.Withdrawal
	err := r.db.Preload("User").First(&w, id).Error
	return &w, err
}

func (r *transactionRepository) FindPendingWithdrawals(page, perPage int) ([]models.Withdrawal, int64, error) {
	var withdrawals []models.Withdrawal
	var total int64
	q := r.db.Model(&models.Withdrawal{}).Where("status = 'pending'")
	if err := q.Count(&total).Error; err != nil {
		return nil, 0, err
	}
	offset := (page - 1) * perPage
	err := q.Preload("User").Order(queueOldestFirstOrder).Offset(offset).Limit(perPage).Find(&withdrawals).Error
	return withdrawals, total, err
}

// TransferTip menjalankan pemindahan coin tip secara atomik. Batas harian
// dihitung di dalam transaksi setelah mengambil advisory lock per pengirim,
// sehingga dua tip bersamaan tidak bisa sama-sama lolos pada tip terakhir.
// Debit memakai klausa `coins >= ?` sehingga saldo tidak pernah negatif, dan
// kegagalan di tengah proses (mis. kredit author error) akan membatalkan
// seluruh transaksi - tidak ada saldo yang hangus.
func (r *transactionRepository) TransferTip(fromUserID, toUserID uint64, coins int, referenceID, description string, maxTipsPerDay int, since time.Time) (bool, error) {
	transferred := false
	err := r.db.Transaction(func(tx *gorm.DB) error {
		// Hitung-lalu-tulis batas harian harus diserialisasi per pengirim.
		// Advisory lock transaksional berlaku lintas instance aplikasi dan
		// dilepas otomatis saat commit/rollback.
		if maxTipsPerDay > 0 {
			lockKey := tipDailyCapLockBase + int64(fromUserID)
			if err := tx.Exec("SELECT pg_advisory_xact_lock(?)", lockKey).Error; err != nil {
				return err
			}
			var tipsToday int64
			if err := tx.Model(&models.Transaction{}).
				Where("user_id = ? AND type = 'purchase' AND reference_id LIKE 'TIP-%' AND created_at >= ?",
					fromUserID, since).
				Count(&tipsToday).Error; err != nil {
				return err
			}
			if tipsToday >= int64(maxTipsPerDay) {
				return ErrTipDailyLimit
			}
		}

		var recipient struct {
			Name    string  `gorm:"column:name"`
			PenName *string `gorm:"column:pen_name"`
			Role    string  `gorm:"column:role"`
		}
		if err := tx.Raw(
			"SELECT name, pen_name, role FROM usr_users WHERE id = ? AND deleted_at IS NULL FOR UPDATE",
			toUserID,
		).Scan(&recipient).Error; err != nil {
			return err
		}
		if recipient.Name == "" {
			return gorm.ErrRecordNotFound
		}
		// Penerima tip harus punya PROFIL AUTHOR (baris usr_role_profiles, atau
		// usr_users.role='author', atau toleransi transisi pen_name / serial).
		// Kolom usr_users.role bisa bernilai 'reader' saat penulis berganti mode,
		// namun juga bisa bernilai 'author' pada akun yang baru switch role,
		// sehingga keduanya diterima agar author tidak pernah ditolak sebagai
		// "Penerima tip bukan author".
		var profileCount int64
		if err := tx.Model(&models.UserRoleProfile{}).
			Where("user_id = ? AND role = ?", toUserID, models.RoleAuthor).
			Count(&profileCount).Error; err != nil {
			return err
		}
		if profileCount == 0 && recipient.Role != models.RoleAuthor {
			// Toleransi transisi: akun lama yang belum ter-backfill tapi punya
			// pen_name atau serial terbit tetap dianggap penulis.
			hasLegacy := recipient.PenName != nil && strings.TrimSpace(*recipient.PenName) != ""
			if !hasLegacy {
				var seriesCount int64
				if err := tx.Model(&models.Series{}).
					Where("author_id = ? AND deleted_at IS NULL", toUserID).
					Count(&seriesCount).Error; err != nil {
					return err
				}
				hasLegacy = seriesCount > 0
			}
			if !hasLegacy {
				return ErrTipRecipientNotAuthor
			}
		}

		res := tx.Model(&models.User{}).
			Where("id = ? AND deleted_at IS NULL AND coins >= ?", fromUserID, coins).
			UpdateColumn("coins", gorm.Expr("coins - ?", coins))
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return nil // saldo tidak cukup - transaksi tidak mengubah apa pun
		}

		if err := tx.Model(&models.User{}).
			Where("id = ? AND deleted_at IS NULL", toUserID).
			UpdateColumn("coins", gorm.Expr("coins + ?", coins)).Error; err != nil {
			return err
		}

		ref := referenceID
		sentDesc := description
		receivedDesc := description
		if err := tx.Create(&models.Transaction{
			UserID:      fromUserID,
			Type:        "purchase",
			Coins:       -coins,
			ReferenceID: &ref,
			Description: &sentDesc,
		}).Error; err != nil {
			return err
		}
		if err := tx.Create(&models.Transaction{
			UserID:      toUserID,
			Type:        "reward",
			Coins:       coins,
			ReferenceID: &ref,
			Description: &receivedDesc,
		}).Error; err != nil {
			return err
		}

		transferred = true
		return nil
	})
	return transferred, err
}
