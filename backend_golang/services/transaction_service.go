package services

import (
	"errors"
	"fmt"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

type CreateTopUpInput struct {
	CoinsRequested int
	AmountIDR      float64
	OrderID        string
	PaymentURL     string
}

type WithdrawalInput struct {
	Coins         int
	AmountIDR     float64
	BankName      string
	AccountNumber string
	AccountName   string
}

type TransactionService interface {
	GetHistory(userID uint64, page, perPage int) ([]models.Transaction, int64, error)
	CreateTopUp(userID uint64, input CreateTopUpInput) (*models.TopUp, error)
	// HandleMidtransCallback menyelesaikan pesanan. fraudStatus hanya relevan
	// untuk transaksi berstatus capture ("accept" baru boleh dikreditkan).
	HandleMidtransCallback(orderID, transactionID, status, fraudStatus string) error
	RequestWithdrawal(userID uint64, input WithdrawalInput) (*models.Withdrawal, error)
	GetWithdrawals(userID uint64, page, perPage int) ([]models.Withdrawal, int64, error)
	GetPendingWithdrawals(page, perPage int) ([]models.Withdrawal, int64, error)
	ProcessWithdrawal(withdrawalID uint64, approved bool, notes string) error
	// SendTip memindahkan coin ke author secara atomik dan mencatat ledger.
	SendTip(fromUserID, toUserID uint64, coins int, message string) error
}

type transactionService struct {
	txRepo      repositories.TransactionRepository
	userRepo    repositories.UserRepository
	activitySvc ActivityService
}

func NewTransactionService(
	txRepo repositories.TransactionRepository,
	userRepo repositories.UserRepository,
	activitySvc ActivityService,
) TransactionService {
	return &transactionService{txRepo: txRepo, userRepo: userRepo, activitySvc: activitySvc}
}

func (s *transactionService) GetHistory(userID uint64, page, perPage int) ([]models.Transaction, int64, error) {
	return s.txRepo.FindTransactionsByUserID(userID, page, perPage)
}

func (s *transactionService) CreateTopUp(userID uint64, input CreateTopUpInput) (*models.TopUp, error) {
	payURL := input.PaymentURL
	topup := &models.TopUp{
		UserID:          userID,
		CoinsRequested:  input.CoinsRequested,
		AmountIDR:       input.AmountIDR,
		MidtransOrderID: input.OrderID,
		PaymentURL:      &payURL,
		Status:          "pending",
	}
	if err := s.txRepo.CreateTopUp(topup); err != nil {
		return nil, errorhandler.NewInternalError("failed to create top-up")
	}
	return topup, nil
}

func (s *transactionService) HandleMidtransCallback(orderID, transactionID, status, fraudStatus string) error {
	topup, err := s.txRepo.FindTopUpByOrderID(orderID)
	if err != nil {
		return errorhandler.NewNotFound("Pesanan top-up tidak ditemukan.")
	}

	switch status {
	case "settlement", "capture":
		// Kartu kredit bisa berstatus capture dengan fraud_status challenge/deny.
		// Hanya "accept" yang boleh dikreditkan; challenge dibiarkan pending
		// sampai Midtrans mengirim status final.
		if status == "capture" {
			switch fraudStatus {
			case "accept", "":
				// lanjut kredit
			case "deny", "failure":
				if topup.Status == "success" {
					return nil
				}
				topup.Status = "failed"
				topup.MidtransTransactionID = &transactionID
				return s.txRepo.UpdateTopUp(topup)
			default: // challenge
				return nil
			}
		}
		// Atomic + idempotent: credits exactly once even under duplicate webhooks.
		if _, err := s.txRepo.SettleTopUp(orderID, transactionID); err != nil {
			return errorhandler.NewInternalError("failed to settle top-up")
		}
	case "cancel", "deny", "expire":
		if topup.Status == "success" {
			return nil // never downgrade an already-credited order
		}
		topup.Status = "failed"
		topup.MidtransTransactionID = &transactionID
		_ = s.txRepo.UpdateTopUp(topup)
	}

	return nil
}

func (s *transactionService) RequestWithdrawal(userID uint64, input WithdrawalInput) (*models.Withdrawal, error) {
	w := &models.Withdrawal{
		UserID:        userID,
		Coins:         input.Coins,
		AmountIDR:     input.AmountIDR,
		BankName:      input.BankName,
		AccountNumber: input.AccountNumber,
		AccountName:   input.AccountName,
		Status:        "pending",
	}
	// Coin ditahan saat pengajuan, bukan saat disetujui — supaya author tidak
	// bisa mengajukan penarikan melebihi saldo berkali-kali.
	held, err := s.txRepo.HoldAndCreateWithdrawal(w, input.Coins)
	if err != nil {
		return nil, errorhandler.NewInternalError("failed to request withdrawal")
	}
	if !held {
		return nil, errorhandler.NewInsufficientCoin()
	}
	return w, nil
}

func (s *transactionService) GetWithdrawals(userID uint64, page, perPage int) ([]models.Withdrawal, int64, error) {
	return s.txRepo.FindWithdrawalsByUserID(userID, page, perPage)
}

func (s *transactionService) GetPendingWithdrawals(page, perPage int) ([]models.Withdrawal, int64, error) {
	return s.txRepo.FindPendingWithdrawals(page, perPage)
}

func (s *transactionService) ProcessWithdrawal(withdrawalID uint64, approved bool, notes string) error {
	// Atomic state transition guards against double-processing (paying out twice).
	processed, err := s.txRepo.ProcessWithdrawal(withdrawalID, approved, notes)
	if err != nil {
		return errorhandler.NewInternalError("failed to process withdrawal")
	}
	if !processed {
		return errorhandler.NewConflict("Penarikan tidak ditemukan atau sudah diproses.")
	}
	return nil
}

// SendTip memvalidasi penerima dan menjalankan transfer coin + ledger dalam
// satu transaksi. Sebelumnya controller melakukan deduct lalu credit terpisah
// tanpa ledger dan tanpa cek role, sehingga kegagalan kredit bisa menghanguskan
// coin pengirim dan tip bisa dikirim ke user biasa.
func (s *transactionService) SendTip(fromUserID, toUserID uint64, coins int, message string) error {
	if coins <= 0 {
		return errorhandler.NewValidation("Jumlah tip tidak valid.")
	}
	if fromUserID == toUserID {
		return errorhandler.NewBadRequest("Tidak bisa memberi tip ke diri sendiri.")
	}

	ref := fmt.Sprintf("TIP-%d-%d", fromUserID, time.Now().UnixNano())
	desc := fmt.Sprintf("Tip dari user #%d", fromUserID)
	if message != "" {
		desc += ": " + message
	}

	// Batas tip harian dievaluasi di dalam transaksi repository (advisory lock
	// per pengirim). Pengecekan di controller sebelumnya bisa dilewati dua
	// request bersamaan pada tip terakhir.
	settings := platformsettings.Current()
	transferred, err := s.txRepo.TransferTip(
		fromUserID, toUserID, coins, ref, desc,
		settings.MaxTipsPerDay, jakartaStartOfDay(time.Now()),
	)
	if err != nil {
		switch {
		case errors.Is(err, repositories.ErrTipDailyLimit):
			return errorhandler.NewBadRequest(
				fmt.Sprintf("Batas %d tip per hari sudah tercapai.", settings.MaxTipsPerDay))
		case errors.Is(err, repositories.ErrTipRecipientNotAuthor):
			return errorhandler.NewBadRequest("Penerima tip bukan author.")
		case errors.Is(err, gorm.ErrRecordNotFound):
			return errorhandler.NewNotFound("Penerima tip tidak ditemukan.")
		default:
			return errorhandler.NewInternalError("Gagal mengirim tip.")
		}
	}
	if !transferred {
		return errorhandler.NewInsufficientCoin()
	}
	if s.activitySvc != nil {
		// Tip 100% masuk ke author, jadi coins_spent = coins_earned = coins.
		s.activitySvc.RecordSupport(fromUserID, toUserID, coins, coins)
	}
	return nil
}
