package admin

import (
	"fmt"
	"strconv"

	"aureader/backend/controllers"
	"aureader/backend/dto"
	"aureader/backend/helper"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type WithdrawalController struct {
	txSvc    services.TransactionService
	db       *gorm.DB
	notifSvc services.NotificationService
}

func NewWithdrawalController(txSvc services.TransactionService, db *gorm.DB, notif ...services.NotificationService) *WithdrawalController {
	var ns services.NotificationService
	if len(notif) > 0 {
		ns = notif[0]
	}
	return &WithdrawalController{txSvc: txSvc, db: db, notifSvc: ns}
}

// normalizeWithdrawalStatusFilter menerima kosakata UI (rejected/completed/
// processing) maupun enum DB (failed/success/pending). Tanpa pemetaan ini,
// filter "rejected" tidak pernah menemukan baris karena DB menyimpan "failed".
func normalizeWithdrawalStatusFilter(status string) string {
	switch status {
	case "rejected":
		return "failed"
	case "completed":
		return "success"
	case "processing":
		return "pending"
	default:
		return status
	}
}

// ListWithdrawals returns withdrawal requests with author name.
// Query param: status = pending | success | rejected (default: all)
func (h *WithdrawalController) ListWithdrawals(c *gin.Context) {
	page, perPage := controllers.PaginationParams(c)
	status := normalizeWithdrawalStatusFilter(c.Query("status"))

	type row struct {
		ID            uint64  `gorm:"column:id"             json:"id"`
		UserID        uint64  `gorm:"column:user_id"        json:"user_id"`
		AuthorName    string  `gorm:"column:author_name"    json:"author_name"`
		AmountIDR     float64 `gorm:"column:amount_idr"     json:"amount_idr"`
		BankName      string  `gorm:"column:bank_name"      json:"bank_name"`
		AccountNumber string  `gorm:"column:account_number" json:"account_number"`
		AccountName   string  `gorm:"column:account_name"   json:"account_name"`
		Status        string  `gorm:"column:status"         json:"status"`
		Notes         *string `gorm:"column:notes"          json:"notes"`
		CreatedAt     string  `gorm:"column:created_at"     json:"created_at"`
	}

	query := h.db.Table("trx_withdrawals w").
		Select("w.id, w.user_id, u.name AS author_name, w.amount_idr, w.bank_name, w.account_number, w.account_name, w.status, w.notes, TO_CHAR(w.created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD\"T\"HH24:MI:SS\"Z\"') AS created_at").
		Joins("LEFT JOIN usr_users u ON u.id = w.user_id")

	if status != "" {
		query = query.Where("w.status = ?", status)
	}

	var total int64
	countQ := h.db.Table("trx_withdrawals")
	if status != "" {
		countQ = countQ.Where("status = ?", status)
	}
	countQ.Count(&total)

	var rows []row
	// `w.id DESC` menutup ORDER BY supaya daftar pending withdrawal stabil
	// ketika beberapa request masuk pada timestamp yang sama.
	query.Order("w.created_at DESC, w.id DESC").
		Offset((page - 1) * perPage).Limit(perPage).
		Scan(&rows)

	helper.Paginated(c, "Withdrawals fetched", rows, page, perPage, total)
}

func (h *WithdrawalController) Process(c *gin.Context) {
	withdrawalID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid withdrawal id", nil)
		return
	}

	var req dto.ProcessWithdrawalRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	if err := h.txSvc.ProcessWithdrawal(withdrawalID, req.Approved, req.Notes); err != nil {
		controllers.HandleErr(c, err)
		return
	}

	if h.notifSvc != nil && h.db != nil {
		wID := withdrawalID
		approved := req.Approved
		notes := req.Notes
		helper.SafeGo("withdrawal-processed-notification", func() {
			var wInfo struct {
				UserID    uint64  `gorm:"column:user_id"`
				Coins     int     `gorm:"column:coins"`
				AmountIDR float64 `gorm:"column:amount_idr"`
				BankName  string  `gorm:"column:bank_name"`
			}
			h.db.Table("trx_withdrawals").Select("user_id, coins, amount_idr, bank_name").Where("id = ?", wID).Scan(&wInfo)
			if wInfo.UserID == 0 {
				return
			}
			if approved {
				body := fmt.Sprintf("Penarikan Rp %.0f (%d Koin) ke %s telah disetujui dan ditransfer oleh Admin.", wInfo.AmountIDR, wInfo.Coins, wInfo.BankName)
				if notes != "" {
					body += " Catatan: " + notes
				}
				_, _ = h.notifSvc.Create(services.CreateNotificationInput{
					UserID: wInfo.UserID,
					Type:   "announcement",
					Title:  "Penarikan Dana Berhasil Ditransfer!",
					Body:   body,
					Data:   map[string]any{"category": "withdrawal_processed", "withdrawal_id": wID, "approved": true},
				})
			} else {
				body := fmt.Sprintf("Pengajuan penarikan Rp %.0f (%d Koin) ditolak dan koin telah dikembalikan ke saldomu.", wInfo.AmountIDR, wInfo.Coins)
				if notes != "" {
					body += " Alasan: " + notes
				}
				_, _ = h.notifSvc.Create(services.CreateNotificationInput{
					UserID: wInfo.UserID,
					Type:   "announcement",
					Title:  "Pengajuan Penarikan Ditolak",
					Body:   body,
					Data:   map[string]any{"category": "withdrawal_processed", "withdrawal_id": wID, "approved": false},
				})
			}
		})
	}

	helper.NoContent(c, "Withdrawal processed")
}
