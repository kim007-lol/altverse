package admin

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"path"
	"strconv"
	"strings"
	"time"

	"aureader/backend/controllers"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/r2"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type CoinController struct {
	db       *gorm.DB
	userSvc  services.UserService
	notifSvc services.NotificationService
	storage  *r2.Client
}

func NewCoinController(db *gorm.DB, userSvc services.UserService, notif ...services.NotificationService) *CoinController {
	var ns services.NotificationService
	if len(notif) > 0 {
		ns = notif[0]
	}
	return &CoinController{db: db, userSvc: userSvc, notifSvc: ns}
}

func (h *CoinController) WithStorage(storage *r2.Client) *CoinController {
	h.storage = storage
	return h
}

// errAdminInsufficientCoins dikembalikan dari dalam transaksi supaya pesan 400
// bisa dibedakan dari kegagalan database biasa.
var errAdminInsufficientCoins = errors.New("insufficient coins to deduct")

// errTopUpAlreadyProcessed menandakan pesanan top-up sudah berstatus success/failed.
var errTopUpAlreadyProcessed = errors.New("top-up already processed")

// AdjustCoins manually adds or deducts coins for a user.
// Body: {amount: int (positive=add, negative=deduct), reason: string}
//
// Saldo dan catatan ledger ditulis dalam satu transaksi. Versi lama menulis
// saldo tanpa cek error lalu menyisipkan ledger dengan kolom yang tidak ada
// (status/coins_requested/notes), sehingga penyesuaian admin tidak tercatat.
func (h *CoinController) AdjustCoins(c *gin.Context) {
	userID := c.Param("id")

	var req struct {
		Amount int    `json:"amount"  binding:"required"`
		Reason string `json:"reason"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if req.Amount == 0 {
		helper.BadRequest(c, "amount tidak boleh 0", nil)
		return
	}
	if req.Reason == "" {
		if req.Amount > 0 {
			req.Reason = "Suntik Koin Manual Admin"
		} else {
			req.Reason = "Pengurangan Koin Manual Admin"
		}
	}

	adminID := uint64(middleware.GetUserID(c))
	newBalance := 0

	err := h.db.Transaction(func(tx *gorm.DB) error {
		var target models.User
		if err := tx.Select("id", "coins").
			Where("id = ? AND deleted_at IS NULL", userID).
			First(&target).Error; err != nil {
			return err
		}

		if req.Amount < 0 {
			deduct := -req.Amount
			res := tx.Model(&models.User{}).
				Where("id = ? AND deleted_at IS NULL AND coins >= ?", target.ID, deduct).
				UpdateColumn("coins", gorm.Expr("coins - ?", deduct))
			if res.Error != nil {
				return res.Error
			}
			if res.RowsAffected == 0 {
				return errAdminInsufficientCoins
			}
		} else {
			if err := tx.Model(&models.User{}).
				Where("id = ? AND deleted_at IS NULL", target.ID).
				UpdateColumn("coins", gorm.Expr("coins + ?", req.Amount)).Error; err != nil {
				return err
			}
		}

		// trx_transactions hanya punya kolom type/coins/amount_idr/reference_id/
		// description. Nilai negatif menandakan pemotongan; enum yang tersedia
		// adalah topup|purchase|withdrawal|refund|reward.
		ref := fmt.Sprintf("ADM-%d-%d", adminID, time.Now().UnixNano())
		note := fmt.Sprintf("Penyesuaian koin admin #%d: %s", adminID, req.Reason)
		txType := "reward"
		if req.Amount < 0 {
			txType = "purchase"
		}
		if err := tx.Create(&models.Transaction{
			UserID:      target.ID,
			Type:        txType,
			Coins:       req.Amount,
			AmountIDR:   0,
			ReferenceID: &ref,
			Description: &note,
		}).Error; err != nil {
			return err
		}

		return tx.Raw("SELECT coins FROM usr_users WHERE id = ?", target.ID).
			Scan(&newBalance).Error
	})
	if err != nil {
		switch {
		case errors.Is(err, errAdminInsufficientCoins):
			helper.BadRequest(c, "saldo user tidak cukup untuk pemotongan ini", nil)
		case errors.Is(err, gorm.ErrRecordNotFound):
			helper.NotFound(c, "user not found")
		default:
			helper.InternalError(c, "failed to adjust coins")
		}
		return
	}

	if targetID, parseErr := strconv.ParseUint(userID, 10, 64); parseErr == nil && h.notifSvc != nil {
		amt := req.Amount
		bal := newBalance
		reason := req.Reason
		helper.SafeGo("admin-adjust-coins-notif", func() {
			title := "Saldo Koin Ditambahkan"
			body := fmt.Sprintf("Admin menambahkan +%d Koin ke akunmu (%s). Saldo saat ini: %d Koin.", amt, reason, bal)
			if amt < 0 {
				title = "Penyesuaian Saldo Koin"
				body = fmt.Sprintf("Saldo koinmu disesuaikan %d Koin (%s). Saldo saat ini: %d Koin.", amt, reason, bal)
			}
			_, _ = h.notifSvc.Create(services.CreateNotificationInput{
				UserID: targetID,
				Type:   "announcement",
				Title:  title,
				Body:   body,
				Data:   map[string]any{"category": "coin_adjusted", "adjustment": amt, "new_total": bal},
			})
		})
	}

	helper.OK(c, "Coins adjusted", gin.H{
		"user_id":    userID,
		"adjustment": req.Amount,
		"new_total":  newBalance,
		"reason":     req.Reason,
	})
}

// GetCoinHistory returns coin transaction history for a user.
func (h *CoinController) GetCoinHistory(c *gin.Context) {
	userID := c.Param("id")

	type txRow struct {
		ID        uint64  `gorm:"column:id"          json:"id"`
		Type      string  `gorm:"column:type"        json:"type"`
		Status    string  `gorm:"column:status"      json:"status"`
		Coins     int     `gorm:"column:coins"       json:"coins"`
		AmountIDR float64 `gorm:"column:amount_idr"  json:"amount_idr"`
		Notes     string  `gorm:"column:notes"       json:"notes"`
		CreatedAt string  `gorm:"column:created_at"  json:"created_at"`
	}

	// Ledger tidak menyimpan status; semua baris di sini adalah mutasi yang
	// sudah terjadi, jadi status dikembalikan sebagai "success" agar kontrak
	// UI admin tetap sama.
	// ORDER BY ditutup id DESC: dua entri ledger bisa berbagi timestamp yang
	// sama, dan tanpa tiebreak unik "50 terbaru" bisa berbeda tiap refresh.
	var rows []txRow
	h.db.Raw(`
		SELECT id, type, 'success' AS status, coins, amount_idr,
		       COALESCE(description, '') AS notes,
		       TO_CHAR(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') AS created_at
		FROM trx_transactions
		WHERE user_id = ?
		ORDER BY created_at DESC, id DESC LIMIT 50
	`, userID).Scan(&rows)

	helper.OK(c, "Coin history fetched", gin.H{"data": rows})
}

// ListTopUps returns QRIS / coin top-up orders for admin verification.
// Query params: page, per_page, status (pending|success|failed), search (order_id/name/email)
func (h *CoinController) ListTopUps(c *gin.Context) {
	page, perPage := controllers.PaginationParams(c)
	status := c.Query("status")
	search := c.Query("search")

	type topUpRow struct {
		ID             uint64     `gorm:"column:id"               json:"id"`
		UserID         uint64     `gorm:"column:user_id"          json:"user_id"`
		UserName       string     `gorm:"column:user_name"        json:"user_name"`
		UserEmail      string     `gorm:"column:user_email"       json:"user_email"`
		OrderID        string     `gorm:"column:order_id"         json:"order_id"`
		OrderType      string     `gorm:"column:order_type"       json:"order_type"`
		ProDays        int        `gorm:"column:pro_days"         json:"pro_days"`
		CoinsRequested int        `gorm:"column:coins_requested"  json:"coins_requested"`
		AmountIDR      float64    `gorm:"column:amount_idr"       json:"amount_idr"`
		ProofURL       *string    `gorm:"column:proof_url"        json:"proof_url"`
		Status         string     `gorm:"column:status"           json:"status"`
		PaidAt         *time.Time `gorm:"column:paid_at"          json:"paid_at"`
		CreatedAt      time.Time  `gorm:"column:created_at"       json:"created_at"`
	}

	baseQuery := func() *gorm.DB {
		q := h.db.Table("trx_top_ups t").
			Joins("LEFT JOIN usr_users u ON u.id = t.user_id")

		switch status {
		case "pending", "success", "failed":
			q = q.Where("t.status = ?", status)
		}
		if search != "" {
			like := "%" + search + "%"
			q = q.Where("t.midtrans_order_id ILIKE ? OR u.name ILIKE ? OR u.email ILIKE ?", like, like, like)
		}
		return q
	}

	var total int64
	baseQuery().Count(&total)

	var rows []topUpRow
	baseQuery().
		Select(`t.id, t.user_id, COALESCE(u.name, '') AS user_name, COALESCE(u.email, '') AS user_email,
		        t.midtrans_order_id AS order_id,
		        CASE WHEN t.midtrans_order_id LIKE 'PRO-%' THEN 'author_pro' ELSE 'coin' END AS order_type,
		        CASE WHEN t.midtrans_order_id LIKE 'PRO-%' THEN t.coins_requested ELSE 0 END AS pro_days,
		        t.coins_requested, t.amount_idr, t.payment_url AS proof_url,
		        t.status, t.paid_at, t.created_at`).
		Order("t.created_at DESC, t.id DESC").
		Offset((page - 1) * perPage).Limit(perPage).
		Scan(&rows)

	helper.Paginated(c, "Top-ups fetched", rows, page, perPage, total)
}

func extractProofKey(raw string) string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return ""
	}
	if strings.HasPrefix(strings.ToLower(trimmed), "r2://") {
		trimmed = strings.TrimPrefix(trimmed[5:], "/")
	} else if strings.HasPrefix(strings.ToLower(trimmed), "http://") || strings.HasPrefix(strings.ToLower(trimmed), "https://") {
		if u, err := url.Parse(trimmed); err == nil {
			trimmed = strings.TrimPrefix(u.Path, "/")
		}
	}
	trimmed = strings.TrimPrefix(trimmed, "/")
	for _, pfx := range []string{"api/v1/images/", "api/images/", "images/"} {
		if strings.HasPrefix(trimmed, pfx) {
			trimmed = strings.TrimPrefix(trimmed, pfx)
			break
		}
	}
	if strings.Contains(trimmed, "..") || strings.ContainsAny(trimmed, "\\?#") {
		return ""
	}
	if strings.HasPrefix(trimmed, "proofs/") {
		return trimmed
	}
	return ""
}

// GetTopUpDetail returns a single QRIS top-up / Author Pro order with user & ledger context.
func (h *CoinController) GetTopUpDetail(c *gin.Context) {
	topupID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid topup id", nil)
		return
	}
	type detailRow struct {
		ID                    uint64     `gorm:"column:id"                      json:"id"`
		UserID                uint64     `gorm:"column:user_id"                 json:"user_id"`
		UserName              string     `gorm:"column:user_name"               json:"user_name"`
		UserEmail             string     `gorm:"column:user_email"              json:"user_email"`
		OrderID               string     `gorm:"column:order_id"                json:"order_id"`
		OrderType             string     `gorm:"column:order_type"              json:"order_type"`
		ProDays               int        `gorm:"column:pro_days"                json:"pro_days"`
		CoinsRequested        int        `gorm:"column:coins_requested"         json:"coins_requested"`
		AmountIDR             float64    `gorm:"column:amount_idr"              json:"amount_idr"`
		ProofURL              *string    `gorm:"column:proof_url"               json:"proof_url"`
		Status                string     `gorm:"column:status"                  json:"status"`
		MidtransTransactionID *string    `gorm:"column:midtrans_transaction_id" json:"transaction_id"`
		PaidAt                *time.Time `gorm:"column:paid_at"                 json:"paid_at"`
		CreatedAt             time.Time  `gorm:"column:created_at"              json:"created_at"`
		UpdatedAt             time.Time  `gorm:"column:updated_at"              json:"updated_at"`
	}
	var row detailRow
	res := h.db.Table("trx_top_ups t").
		Joins("LEFT JOIN usr_users u ON u.id = t.user_id").
		Select(`t.id, t.user_id, COALESCE(u.name, '') AS user_name, COALESCE(u.email, '') AS user_email,
		        t.midtrans_order_id AS order_id,
		        CASE WHEN t.midtrans_order_id LIKE 'PRO-%' THEN 'author_pro' ELSE 'coin' END AS order_type,
		        CASE WHEN t.midtrans_order_id LIKE 'PRO-%' THEN t.coins_requested ELSE 0 END AS pro_days,
		        t.coins_requested, t.amount_idr, t.payment_url AS proof_url, t.status,
		        t.midtrans_transaction_id, t.paid_at, t.created_at, t.updated_at`).
		Where("t.id = ?", topupID).
		Take(&row)
	if res.Error != nil {
		if errors.Is(res.Error, gorm.ErrRecordNotFound) {
			helper.NotFound(c, "Top-up order not found")
			return
		}
		helper.InternalError(c, "failed to load top-up order")
		return
	}
	hasProof := row.ProofURL != nil && strings.TrimSpace(*row.ProofURL) != ""
	helper.OK(c, "Top-up detail fetched", gin.H{
		"order":     row,
		"has_proof": hasProof,
		"proof_api": fmt.Sprintf("/admin/topups/%d/proof", row.ID),
	})
}

// GetTopUpProof streams an uploaded payment proof securely to an authenticated admin.
func (h *CoinController) GetTopUpProof(c *gin.Context) {
	if h.storage == nil {
		helper.ServiceUnavailable(c, "penyimpanan objek (R2) belum dikonfigurasi")
		return
	}
	topupID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid topup id", nil)
		return
	}
	var topup models.TopUp
	if err := h.db.Where("id = ?", topupID).First(&topup).Error; err != nil {
		helper.NotFound(c, "Top-up order not found")
		return
	}
	if topup.PaymentURL == nil || strings.TrimSpace(*topup.PaymentURL) == "" {
		helper.NotFound(c, "Bukti transfer belum diunggah")
		return
	}
	key := extractProofKey(*topup.PaymentURL)
	if key == "" {
		helper.NotFound(c, "Path bukti transfer tidak valid")
		return
	}
	stream, openErr := h.storage.Open(c.Request.Context(), key, 0, 0)
	if openErr != nil || stream == nil {
		helper.NotFound(c, "File bukti transfer tidak ditemukan di penyimpanan")
		return
	}
	defer stream.Body.Close()

	ct := strings.TrimSpace(stream.ContentType)
	if ct == "" {
		switch strings.ToLower(path.Ext(key)) {
		case ".png":
			ct = "image/png"
		case ".webp":
			ct = "image/webp"
		default:
			ct = "image/jpeg"
		}
	}
	c.Header("Cache-Control", "private, no-store")
	c.Header("X-Content-Type-Options", "nosniff")
	c.Status(http.StatusOK)
	c.Header("Content-Type", ct)
	if stream.Size > 0 {
		c.Header("Content-Length", strconv.FormatInt(stream.Size, 10))
	}
	_, _ = io.Copy(c.Writer, stream.Body)
}

func (h *CoinController) requireUploadedTopUpProof(ctx context.Context, raw *string) error {
	missing := func() error {
		return errorhandler.NewValidation("Bukti pembayaran belum ada atau tidak valid. Unggah screenshot bukti melalui pesanan ini sebelum menyetujui pembayaran.")
	}
	if raw == nil || strings.TrimSpace(*raw) == "" {
		return missing()
	}
	value := strings.TrimSpace(*raw)
	key := extractProofKey(value)
	if key == "" {
		return missing()
	}
	if h.storage == nil {
		return errorhandler.NewServiceUnavailable("Bukti pembayaran belum dapat diperiksa. Coba lagi nanti.")
	}
	// Only the authenticated proof upload endpoint may attach a new proof.
	// Historical stored keys/URLs remain readable, but checkout URLs or an
	// unrelated host with a matching path must not count as an uploaded file.
	if value != key && value != "r2://"+key && value != h.storage.PublicURL(key) {
		return missing()
	}
	proofCtx, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()
	head, err := h.storage.Head(proofCtx, key)
	if err != nil {
		if r2.IsObjectMissing(err) {
			return missing()
		}
		return errorhandler.NewServiceUnavailable("Bukti pembayaran belum dapat diperiksa. Coba lagi nanti.")
	}
	if head.Size <= 0 || !strings.HasPrefix(strings.ToLower(strings.TrimSpace(head.ContentType)), "image/") {
		return missing()
	}
	return nil
}

// ProcessTopUp approves or rejects a pending QRIS order (Coin Top-Up or Author Pro) atomically.
// POST /admin/topups/:id/process  Body: {"approved": true|false}
func (h *CoinController) ProcessTopUp(c *gin.Context) {
	topupID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid topup id", nil)
		return
	}

	var req struct {
		Approved *bool `json:"approved" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	adminID := uint64(middleware.GetUserID(c))
	var processedTopup models.TopUp

	err = h.db.Transaction(func(tx *gorm.DB) error {
		var topup models.TopUp
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ?", topupID).First(&topup).Error; err != nil {
			return err
		}
		if topup.Status != "pending" {
			return errTopUpAlreadyProcessed
		}
		processedTopup = topup

		if *req.Approved {
			if err := h.requireUploadedTopUpProof(c.Request.Context(), topup.PaymentURL); err != nil {
				return err
			}
			txID := fmt.Sprintf("QRIS-ADM-%d-%d", adminID, time.Now().UnixNano())
			res := tx.Model(&models.TopUp{}).
				Where("id = ? AND status = 'pending'", topup.ID).
				Updates(map[string]any{
					"status":                  "success",
					"midtrans_transaction_id": txID,
					"paid_at":                 gorm.Expr("NOW()"),
				})
			if res.Error != nil {
				return res.Error
			}
			if res.RowsAffected == 0 {
				return errTopUpAlreadyProcessed
			}

			isAuthorProOrder := strings.HasPrefix(topup.MidtransOrderID, "PRO-")
			if isAuthorProOrder {
				proDays := topup.CoinsRequested
				if proDays <= 0 {
					proDays = 30
				}
				if err := tx.Exec(`
					UPDATE usr_users
					SET author_pro_until = CASE
						WHEN author_pro_until IS NOT NULL AND author_pro_until > NOW()
						THEN author_pro_until + (? * INTERVAL '1 day')
						ELSE NOW() + (? * INTERVAL '1 day')
					END
					WHERE id = ?
				`, proDays, proDays, topup.UserID).Error; err != nil {
					return err
				}

				ref := topup.MidtransOrderID
				desc := fmt.Sprintf("Langganan Author Pro (%d hari) disetujui admin (#%s)", proDays, topup.MidtransOrderID)
				return tx.Create(&models.Transaction{
					UserID:      topup.UserID,
					Type:        "topup",
					Coins:       0,
					AmountIDR:   topup.AmountIDR,
					ReferenceID: &ref,
					Description: &desc,
				}).Error
			}

			if err := tx.Model(&models.User{}).
				Where("id = ?", topup.UserID).
				UpdateColumn("coins", gorm.Expr("coins + ?", topup.CoinsRequested)).Error; err != nil {
				return err
			}

			ref := topup.MidtransOrderID
			desc := fmt.Sprintf("Top-up QRIS disetujui admin (#%s)", topup.MidtransOrderID)
			return tx.Create(&models.Transaction{
				UserID:      topup.UserID,
				Type:        "topup",
				Coins:       topup.CoinsRequested,
				AmountIDR:   topup.AmountIDR,
				ReferenceID: &ref,
				Description: &desc,
			}).Error
		}

		res := tx.Model(&models.TopUp{}).
			Where("id = ? AND status = 'pending'", topup.ID).
			Update("status", "failed")
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return errTopUpAlreadyProcessed
		}
		return nil
	})
	if err != nil {
		switch {
		case errors.Is(err, gorm.ErrRecordNotFound):
			helper.NotFound(c, "top-up order not found")
		case errors.Is(err, errTopUpAlreadyProcessed):
			helper.Conflict(c, "Pesanan top-up ini sudah diproses sebelumnya.")
		default:
			var appErr *errorhandler.AppError
			if errors.As(err, &appErr) {
				controllers.HandleErr(c, appErr)
			} else {
				helper.InternalError(c, "Pembayaran belum berhasil diproses. Coba lagi.")
			}
		}
		return
	}

	if h.notifSvc != nil && processedTopup.UserID > 0 {
		tu := processedTopup
		approved := *req.Approved
		helper.SafeGo("process-topup-notification", func() {
			isPro := strings.HasPrefix(tu.MidtransOrderID, "PRO-")
			if approved {
				if isPro {
					durLabel := fmt.Sprintf("%d hari", tu.CoinsRequested)
					if tu.CoinsRequested >= 3650 {
						durLabel = "Lifetime (Selamanya)"
					}
					_, _ = h.notifSvc.Create(services.CreateNotificationInput{
						UserID: tu.UserID,
						Type:   "announcement",
						Title:  "Author Pro Aktif!",
						Body:   fmt.Sprintf("Pembayaran QRIS #%s berhasil diverifikasi. Langganan Author Pro (%s) kamu kini aktif!", tu.MidtransOrderID, durLabel),
						Data:   map[string]any{"category": "author_pro_activated", "order_id": tu.MidtransOrderID, "days": tu.CoinsRequested},
					})
				} else {
					_, _ = h.notifSvc.Create(services.CreateNotificationInput{
						UserID: tu.UserID,
						Type:   "announcement",
						Title:  "Top-Up Koin Berhasil!",
						Body:   fmt.Sprintf("Pembayaran QRIS #%s telah disetujui. +%d Koin sudah masuk ke dompetmu!", tu.MidtransOrderID, tu.CoinsRequested),
						Data:   map[string]any{"category": "topup_approved", "order_id": tu.MidtransOrderID, "coins": tu.CoinsRequested},
					})
				}
			} else {
				_, _ = h.notifSvc.Create(services.CreateNotificationInput{
					UserID: tu.UserID,
					Type:   "announcement",
					Title:  "Pembayaran QRIS Belum Dapat Diverifikasi",
					Body:   fmt.Sprintf("Pesanan #%s ditolak karena bukti transfer belum sesuai. Jika sudah membayar, hubungi Admin lewat halaman Bantuan dengan menyertakan nomor pesanan dan bukti transfer. Jangan membayar ulang.", tu.MidtransOrderID),
					Data:   map[string]any{"category": "topup_rejected", "order_id": tu.MidtransOrderID},
				})
			}
		})
	}

	statusStr := "failed"
	if *req.Approved {
		statusStr = "success"
	}
	helper.OK(c, "Top-up processed", gin.H{
		"topup_id": topupID,
		"status":   statusStr,
	})
}
