package reader

import (
	"crypto/sha512"
	"crypto/subtle"
	"encoding/hex"
	"errors"
	"fmt"
	"log"
	"math"
	"strconv"
	"strings"
	"time"

	"aureader/backend/config"
	"aureader/backend/controllers"
	"aureader/backend/dto"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/l10n"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"gorm.io/gorm"
)

// coinPriceIDR maps coin package amounts to IDR price matching canonical defaults.
var coinPriceIDR = map[int]float64{
	10:   15000,
	50:   70000,
	100:  15000,
	300:  42000,
	500:  65000,
	1000: 120000,
	2500: 275000,
}

// Kurs penarikan author dan minimum penarikan dibaca dari platform settings
// (sys_settings) supaya perubahan admin langsung berlaku. Default kanonik:
// 1 coin = Rp 80 (bagi hasil 80/20) dan minimum 1.000 coin = Rp 80.000.
// Nilai tidak pernah diambil dari body klien.

// jakartaLocation dipakai untuk batas hari reward/streak. Server bisa berjalan
// di UTC; tanpa ini "hari" berganti pukul 07.00 WIB dan klaim bisa dobel.
var jakartaLocation = time.FixedZone("WIB", 7*60*60)

// errDailyAlreadyClaimed dikembalikan dari dalam transaksi klaim harian saat
// baris (user, source, hari) sudah ada: penanda klaim atomik.
var errDailyAlreadyClaimed = errors.New("daily reward already claimed")

func jakartaToday(now time.Time) time.Time {
	t := now.In(jakartaLocation)
	return time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, jakartaLocation)
}

// resolveTopUpPackage menerima `package_id` (mis. "pkg_100") dari daftar
// paket atau `coins_package` langsung, lalu mengembalikan total coin yang
// dikreditkan (termasuk bonus paket) beserta harga resminya. Harga selalu
// diambil dari server, bukan dari body klien.
func resolveTopUpPackage(req dto.TopUpRequest) (coins, bonus int, price float64, ok bool) {
	if req.PackageID != "" {
		for _, pkg := range platformsettings.Current().CoinPackages {
			if pkg.ID != req.PackageID {
				continue
			}
			if pkg.Coins <= 0 || pkg.PriceIDR <= 0 {
				return 0, 0, 0, false
			}
			return pkg.Coins + pkg.Bonus, pkg.Bonus, float64(pkg.PriceIDR), true
		}
		for _, p := range topupPackageList {
			id, _ := p["id"].(string)
			if id != req.PackageID {
				continue
			}
			base, _ := p["coins"].(int)
			extra, _ := p["bonus"].(int)
			priceIDR, _ := p["price_idr"].(int)
			if base <= 0 || priceIDR <= 0 {
				return 0, 0, 0, false
			}
			// Coin yang dikreditkan = isi paket + bonus. Bonus sebelumnya
			// ditampilkan di UI tetapi tidak pernah masuk saldo.
			return base + extra, extra, float64(priceIDR), true
		}
		return 0, 0, 0, false
	}
	if req.CoinsPackage > 0 {
		for _, pkg := range platformsettings.Current().CoinPackages {
			if pkg.Coins == req.CoinsPackage && pkg.PriceIDR > 0 {
				return pkg.Coins + pkg.Bonus, pkg.Bonus, float64(pkg.PriceIDR), true
			}
		}
		priceIDR, known := coinPriceIDR[req.CoinsPackage]
		if !known {
			return 0, 0, 0, false
		}
		return req.CoinsPackage, 0, priceIDR, true
	}
	return 0, 0, 0, false
}

// resolveWithdrawalAmount menormalkan jumlah penarikan ke (coin, IDR). Klien
// Flutter mengirim coin; klien lain boleh mengirim IDR langsung.
func resolveWithdrawalAmount(req dto.WithdrawalRequest, rate float64, minCoins int) (int, float64, error) {
	if rate <= 0 {
		return 0, 0, errorhandler.NewValidation("Kurs penarikan belum dikonfigurasi.")
	}
	var coins int
	var idr float64

	switch {
	case req.AmountCoins > 0:
		coins = req.AmountCoins
		idr = float64(coins) * rate
	case req.AmountIDR > 0:
		idr = req.AmountIDR
		coins = int(math.Ceil(idr / rate))
	default:
		return 0, 0, errorhandler.NewValidation("Masukkan jumlah coin yang ingin ditarik.")
	}

	if coins < minCoins {
		return 0, 0, errorhandler.NewValidation(
			fmt.Sprintf("Minimal penarikan %d coin.", minCoins))
	}
	return coins, idr, nil
}

type WalletController struct {
	txSvc    services.TransactionService
	userSvc  services.UserService
	notifSvc services.NotificationService
	userRepo repositories.UserRepository
	// notifRepo hanya dipakai untuk dedupe notifikasi daily_reward
	// (ExistsRecent); penulisannya tetap lewat notifSvc supaya preferensi
	// user tetap dihormati.
	notifRepo repositories.NotificationRepository
	db        *gorm.DB
	storage   *r2.Client
}

func (h *WalletController) SetStorage(storage *r2.Client) {
	h.storage = storage
}

func NewWalletController(
	txSvc services.TransactionService,
	userSvc services.UserService,
	notifSvc services.NotificationService,
	userRepo repositories.UserRepository,
	db *gorm.DB,
	notifRepo repositories.NotificationRepository,
) *WalletController {
	return &WalletController{
		txSvc:     txSvc,
		userSvc:   userSvc,
		notifSvc:  notifSvc,
		userRepo:  userRepo,
		db:        db,
		notifRepo: notifRepo,
	}
}

func translateTransactions(locale string, txs []models.Transaction) []models.Transaction {
	if locale == "" || len(txs) == 0 {
		return txs
	}
	for i := range txs {
		if txs[i].Description != nil && *txs[i].Description != "" {
			tr := l10n.TranslateMessage(locale, *txs[i].Description)
			txs[i].Description = &tr
		}
	}
	return txs
}

func (h *WalletController) GetTransactions(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	page, perPage := controllers.PaginationParams(c)
	txs, total, err := h.txSvc.GetHistory(userID, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Paginated(c, "Transactions fetched", translateTransactions(helper.RequestLocale(c), txs), page, perPage, total)
}

func (h *WalletController) CreateTopUp(c *gin.Context) {
	var req dto.TopUpRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	method := strings.TrimSpace(req.PaymentMethod)
	if method != "" && method != "manual_qris" {
		helper.UnprocessableEntity(c, gin.H{"payment_method": "Metode pembayaran tidak dikenali. Pilih QRIS dari halaman Top-Up."})
		return
	}

	coins, bonus, amountIDR, ok := resolveTopUpPackage(req)
	if !ok {
		helper.UnprocessableEntity(c, gin.H{"package_id": "Paket coin tidak dikenali. Pilih paket dari daftar."})
		return
	}

	userID := uint64(middleware.GetUserID(c))
	orderID := fmt.Sprintf("AU-%s-%d", uuid.NewString()[:8], time.Now().Unix())

	if _, err := h.userRepo.FindByID(userID); err != nil {
		helper.InternalError(c, "Gagal memuat data pengguna.")
		return
	}

	// All new top-ups use manual QRIS and wait for screenshot/admin review.
	// Gateway configuration is retained only for historical reconciliation.
	paymentURL := ""

	topup, err := h.txSvc.CreateTopUp(userID, services.CreateTopUpInput{
		CoinsRequested: coins,
		AmountIDR:      amountIDR,
		OrderID:        orderID,
		PaymentURL:     paymentURL,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	helper.Created(c, "Top-up created", gin.H{
		"order_id":    topup.MidtransOrderID,
		"payment_url": topup.PaymentURL,
		"amount_idr":  topup.AmountIDR,
		"coins":       topup.CoinsRequested,
		"bonus":       bonus,
		"created_at":  topup.CreatedAt,
		"expires_at":  models.ManualQRISExpiresAt(topup.CreatedAt),
		"server_time": time.Now().UTC(),
	})
}

func (h *WalletController) MidtransWebhook(c *gin.Context) {
	var payload struct {
		OrderID       string `json:"order_id"`
		TransactionID string `json:"transaction_id"`
		Status        string `json:"transaction_status"`
		FraudStatus   string `json:"fraud_status"`
		StatusCode    string `json:"status_code"`
		GrossAmount   string `json:"gross_amount"`
		SignatureKey  string `json:"signature_key"`
	}
	if err := c.ShouldBindJSON(&payload); err != nil {
		helper.BadRequest(c, "invalid payload", nil)
		return
	}

	// Verify the Midtrans signature before trusting any status. Without this,
	// anyone could POST a forged "settlement" for a known order_id and mint coins.
	if !verifyMidtransSignature(payload.OrderID, payload.StatusCode, payload.GrossAmount, payload.SignatureKey) {
		helper.Unauthorized(c, "Tanda tangan webhook tidak valid.")
		return
	}

	// Nominal yang dilaporkan harus menutupi harga pesanan; coin yang dikredit
	// selalu CoinsRequested, jadi jangan sampai pembayaran kurang tetap lunas.
	var topup models.TopUp
	if err := h.db.Where("midtrans_order_id = ?", payload.OrderID).First(&topup).Error; err != nil {
		helper.NotFound(c, "Pesanan top-up tidak ditemukan.")
		return
	}
	paid, err := strconv.ParseFloat(payload.GrossAmount, 64)
	if err != nil || paid < topup.AmountIDR {
		helper.BadRequest(c, "Nominal pembayaran tidak cocok dengan pesanan.", nil)
		return
	}

	if err := h.txSvc.HandleMidtransCallback(payload.OrderID, payload.TransactionID, payload.Status, payload.FraudStatus); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "OK")
}

// verifyMidtransSignature checks the SHA512 signature Midtrans sends:
// sha512(order_id + status_code + gross_amount + server_key).
//
// Fail-closed: tanpa server key, webhook DITOLAK. Sebelumnya fungsi ini
// mengembalikan true saat key kosong, sehingga siapa pun yang tahu sebuah
// order_id (dikembalikan endpoint top-up ke klien sendiri) bisa POST
// "settlement" palsu dan mencetak coin tanpa membayar.
func verifyMidtransSignature(orderID, statusCode, grossAmount, signature string) bool {
	serverKey := config.App.MidtransServerKey
	if serverKey == "" {
		log.Println("[WEBHOOK] MIDTRANS_SERVER_KEY kosong - webhook ditolak. " +
			"Isi server key untuk menerima notifikasi pembayaran.")
		return false
	}
	if signature == "" {
		return false
	}
	sum := sha512.Sum512([]byte(orderID + statusCode + grossAmount + serverKey))
	expected := hex.EncodeToString(sum[:])
	return subtle.ConstantTimeCompare([]byte(expected), []byte(signature)) == 1
}

// withdrawalView adalah bentuk yang dibaca layar riwayat penarikan di klien:
// nama field memakai kosakata klien (amount_coins, bank_account_*) dan status
// diterjemahkan dari enum trx_status ke kata yang dikenal UI.
type withdrawalView struct {
	ID                uint64     `json:"id"`
	AmountCoins       int        `json:"amount_coins"`
	AmountIDR         float64    `json:"amount_idr"`
	BankName          string     `json:"bank_name"`
	BankAccountNumber string     `json:"bank_account_number"`
	BankAccountName   string     `json:"bank_account_name"`
	Status            string     `json:"status"`
	Notes             *string    `json:"notes"`
	CreatedAt         time.Time  `json:"created_at"`
	ProcessedAt       *time.Time `json:"processed_at"`
}

func newWithdrawalView(w models.Withdrawal) withdrawalView {
	return withdrawalView{
		ID:                w.ID,
		AmountCoins:       w.Coins,
		AmountIDR:         w.AmountIDR,
		BankName:          w.BankName,
		BankAccountNumber: w.AccountNumber,
		BankAccountName:   w.AccountName,
		Status:            withdrawalStatusLabel(w.Status),
		Notes:             w.Notes,
		CreatedAt:         w.CreatedAt,
		ProcessedAt:       w.ProcessedAt,
	}
}

// withdrawalStatusLabel menerjemahkan enum trx_status (pending|success|failed|
// cancelled) ke kosakata yang dipakai klien (processing|completed|rejected).
// Tanpa ini klien menampilkan label mentah seperti "success" berwarna merah.
func withdrawalStatusLabel(status string) string {
	switch status {
	case "success":
		return "completed"
	case "failed", "cancelled":
		return "rejected"
	default:
		return "processing"
	}
}

func (h *WalletController) RequestWithdrawal(c *gin.Context) {
	var req dto.WithdrawalRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	req.Normalize()
	if missing := req.MissingFields(); len(missing) > 0 {
		helper.UnprocessableEntity(c, gin.H{"detail": "Lengkapi dulu: " + strings.Join(missing, ", ") + "."})
		return
	}

	settings := platformsettings.Current()
	coins, amountIDR, err := resolveWithdrawalAmount(req, settings.CoinToIDRRate, settings.MinWithdrawalCoins())
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	userID := uint64(middleware.GetUserID(c))
	// Fee diambil saat penarikan: Free kena PlatformFeePercent, Author Pro 0%.
	// amountIDR dari resolveWithdrawalAmount adalah nilai kotor; yang dicatat dan
	// dibayar admin adalah nilai bersih.
	profile, err := h.userSvc.GetProfile(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	fee := settings.WithdrawalFeePercent(profile.IsAuthorPro())
	amountIDR = math.Round(amountIDR * (100 - fee) / 100)
	w, err := h.txSvc.RequestWithdrawal(userID, services.WithdrawalInput{
		Coins:         coins,
		AmountIDR:     amountIDR,
		BankName:      req.BankName,
		AccountNumber: req.AccountNumber,
		AccountName:   req.AccountName,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Created(c, "Withdrawal requested", newWithdrawalView(*w))
}

func (h *WalletController) GetWithdrawals(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	page, perPage := controllers.PaginationParams(c)
	withdrawals, total, err := h.txSvc.GetWithdrawals(userID, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	// Klien riwayat penarikan membaca field amount_coins/bank_account_* dan
	// status completed|processing|rejected, bukan enum mentah dari DB.
	views := make([]withdrawalView, 0, len(withdrawals))
	for _, w := range withdrawals {
		views = append(views, newWithdrawalView(w))
	}
	helper.Paginated(c, "Withdrawals fetched", views, page, perPage, total)
}

// GetWalletSummary returns coin balance plus recent transactions in one payload,
// matching the Flutter GET /wallet contract.
func (h *WalletController) GetWalletSummary(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	coins, err := h.userSvc.GetCoins(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	page, perPage := controllers.PaginationParams(c)
	txs, total, err := h.txSvc.GetHistory(userID, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	// Aturan uang dikirim bersama saldo supaya aplikasi tidak perlu mengelas
	// kurs/minimum/fee. Nilai ini hanya dibaca; request penarikan tetap
	// divalidasi ulang di server memakai settings yang sama.
	st := platformsettings.Current()
	profile, err := h.userSvc.GetProfile(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	isPro := profile.IsAuthorPro()
	daysLeft := 0
	if isPro && profile.AuthorProUntil != nil {
		rem := time.Until(*profile.AuthorProUntil).Hours() / 24
		if rem > 0 {
			daysLeft = int(math.Ceil(rem))
		}
	}
	helper.OK(c, "Wallet fetched", gin.H{
		"coins":                  coins,
		"transactions":           translateTransactions(helper.RequestLocale(c), txs),
		"total":                  total,
		"page":                   page,
		"per_page":               perPage,
		"coin_to_idr_rate":       st.CoinToIDRRate,
		"min_withdrawal_coins":   st.MinWithdrawalCoins(),
		"min_withdrawal_idr":     st.MinWithdrawalIDR,
		"platform_fee_percent":   st.PlatformFeePercent,
		"royalty_percent":        st.RoyaltyPercent(),
		"withdrawal_fee_percent": st.WithdrawalFeePercent(isPro),
		"is_author_pro":          isPro,
		"author_pro_until":       profile.AuthorProUntil,
		"author_pro_days_left":   daysLeft,
		"max_tips_per_day":       st.MaxTipsPerDay,
	})
}

// TopUpStatus lets the client poll whether an order was paid.
func (h *WalletController) TopUpStatus(c *gin.Context) {
	orderID := c.Param("order_id")
	userID := uint64(middleware.GetUserID(c))

	// Pesanan baru menunggu verifikasi QRIS manual setelah bukti diunggah.
	// Riwayat Midtrans lama tetap dapat dibaca; endpoint ini hanya melaporkan
	// status tersimpan dan tidak memberi kredit berdasarkan polling klien.
	var topup models.TopUp
	if err := h.db.Where("midtrans_order_id = ? AND user_id = ?", orderID, userID).First(&topup).Error; err != nil {
		helper.NotFound(c, "Top-up tidak ditemukan")
		return
	}

	helper.OK(c, "Top-up status fetched", gin.H{
		"order_id":  topup.MidtransOrderID,
		"status":    topup.Status,
		"coins":     topup.CoinsRequested,
		"proof_url": topup.PaymentURL,
		"paid_at":   topup.PaidAt,
	})
}

// GetTopupHistory returns the user's QRIS/top-up orders (including pending & proof_url).
func (h *WalletController) GetTopupHistory(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	page, perPage := controllers.PaginationParams(c)

	type topupItem struct {
		ID             uint64     `gorm:"column:id"              json:"id"`
		OrderID        string     `gorm:"column:order_id"        json:"order_id"`
		Coins          int        `gorm:"column:coins_requested" json:"coins"`
		CoinsRequested int        `gorm:"column:coins_requested" json:"coins_requested"`
		AmountIDR      float64    `gorm:"column:amount_idr"      json:"amount_idr"`
		Status         string     `gorm:"column:status"          json:"status"`
		ProofURL       *string    `gorm:"column:proof_url"       json:"proof_url"`
		PaidAt         *time.Time `gorm:"column:paid_at"         json:"paid_at"`
		CreatedAt      time.Time  `gorm:"column:created_at"      json:"created_at"`
		ExpiresAt      time.Time  `gorm:"-" json:"expires_at"`
		ServerTime     time.Time  `gorm:"-" json:"server_time"`
	}

	var total int64
	h.db.Table("trx_top_ups").Where("user_id = ?", userID).Count(&total)

	var items []topupItem
	h.db.Table("trx_top_ups").
		Select("id, midtrans_order_id AS order_id, coins_requested, amount_idr, status, payment_url AS proof_url, paid_at, created_at").
		Where("user_id = ?", userID).
		Order("created_at DESC, id DESC").
		Offset((page - 1) * perPage).Limit(perPage).
		Scan(&items)
	for i := range items {
		items[i].ExpiresAt = models.ManualQRISExpiresAt(items[i].CreatedAt)
		items[i].ServerTime = time.Now().UTC()
	}

	helper.Paginated(c, "Top-up history fetched", items, page, perPage, total)
}

// UploadTopUpProof uploads a transfer receipt photo to Cloudflare R2 (prefix proofs/)
// and attaches its public URL to the user's pending QRIS order (Coin or Author Pro).
func (h *WalletController) UploadTopUpProof(c *gin.Context) {
	if h.storage == nil {
		helper.ServiceUnavailable(c, "Unggah bukti belum tersedia. Coba lagi nanti.")
		return
	}
	userID := uint64(middleware.GetUserID(c))
	orderID := strings.TrimSpace(c.Param("order_id"))
	if orderID == "" {
		orderID = strings.TrimSpace(c.PostForm("order_id"))
	}
	if orderID == "" {
		helper.BadRequest(c, "order_id wajib diisi", nil)
		return
	}

	var topup models.TopUp
	if err := h.db.Where("midtrans_order_id = ? AND user_id = ?", orderID, userID).First(&topup).Error; err != nil {
		helper.NotFound(c, "Pesanan pembayaran tidak ditemukan.")
		return
	}
	if topup.Status != "pending" {
		helper.Conflict(c, "Pesanan ini sudah diproses. Bukti baru tidak dapat diunggah.")
		return
	}

	policy := platformsettings.Current().Media()
	file, err := helper.ReadUpload(c, "file", policy.IngestLimit(media.KindImage))
	if err != nil {
		helper.RejectUpload(c, err, policy)
		return
	}

	processed, mime, rep, err := media.ProcessImage(c.Request.Context(), file.Filename, file.Declared, file.Bytes, policy)
	if err != nil {
		if helper.IsRejectedUpload(err) {
			helper.RejectUpload(c, err, policy)
			return
		}
		helper.InternalError(c, "Bukti belum berhasil diunggah. Coba lagi.")
		return
	}

	result, err := h.replacePreparedTopUpProof(c.Request.Context(), &topup, processed, mime, rep)
	if err != nil {
		var cooldown *proofCooldownError
		if errors.As(err, &cooldown) {
			helper.TooManyRequests(c, cooldown.RetryAfter)
			return
		}
		var appErr *errorhandler.AppError
		if errors.As(err, &appErr) {
			controllers.HandleErr(c, appErr)
		} else {
			helper.InternalError(c, "Bukti belum berhasil disimpan. Coba lagi.")
		}
		return
	}

	helper.OK(c, "Bukti pembayaran terbaru sudah tersimpan. Mengunggah bukti baru menggantikan bukti sebelumnya.", gin.H{
		"order_id":            topup.MidtransOrderID,
		"proof_url":           result.URL,
		"path":                result.Key,
		"stored_bytes":        rep.StoredByte,
		"original_bytes":      rep.OriginalByte,
		"reused":              result.Reused,
		"replaced":            result.Replaced,
		"retry_after_seconds": int(proofReplacementCooldown / time.Second),
	})
}

// topupPackageList is the canonical fallback list synced with platformsettings.Defaults().CoinPackages.
var topupPackageList = []map[string]any{
	{"id": "pkg_100", "name": "Starter Pack", "coins": 100, "price_idr": 15000, "bonus": 0},
	{"id": "pkg_300", "name": "Popular Pack", "coins": 300, "price_idr": 42000, "bonus": 30},
	{"id": "pkg_500", "name": "Value Pack", "coins": 500, "price_idr": 65000, "bonus": 75},
	{"id": "pkg_1000", "name": "Mega Pack", "coins": 1000, "price_idr": 120000, "bonus": 200},
	{"id": "pkg_2500", "name": "Sultan Pack", "coins": 2500, "price_idr": 275000, "bonus": 600},
}

// GetTopupPackages returns available coin packages for the wallet top-up screen,
// reading dynamically from platformsettings so admin changes appear immediately.
func (h *WalletController) GetTopupPackages(c *gin.Context) {
	pkgs := platformsettings.Current().CoinPackages
	if len(pkgs) > 0 {
		helper.OK(c, "Topup packages fetched", pkgs)
		return
	}
	helper.OK(c, "Topup packages fetched", topupPackageList)
}

// GetDailyStatus returns user stats + daily reward state for the reward screen.
// Response: {level, exp_points, coins, streak, can_claim, next_claim_at}
func (h *WalletController) GetDailyStatus(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	user, err := h.userRepo.FindByID(userID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	today := jakartaToday(time.Now())
	todayStr := today.Format("2006-01-02")

	var claimedCount int64
	h.db.Table("gam_daily_xp_logs").
		Where("user_id = ? AND source = 'daily_reward' AND log_date = ?", userID, todayStr).
		Count(&claimedCount)

	canClaim := claimedCount == 0
	streak := computeDailyStreak(h.db, userID, today, !canClaim)
	nextClaimAt := today.Add(24 * time.Hour)

	if canClaim {
		// Notifikasi "hadiah harian tersedia" (bukan "sudah diklaim"): dikirim
		// saat hadiahnya MENJADI tersedia. SafeGo karena layar status tidak boleh
		// menunggu, atau gagal, karena notifikasi, dan dedupe per hari di
		// notifyDailyAvailable menahan spam saat user me-refresh layar.
		helper.SafeGo("daily-reward-notification", func() {
			h.notifyDailyAvailable(userID, today, streak)
		})
	}

	helper.OK(c, "Daily status fetched", gin.H{
		"level":         user.Level,
		"exp_points":    user.ExpPoints,
		"coins":         user.Coins,
		"streak":        streak,
		"can_claim":     canClaim,
		"next_claim_at": nextClaimAt.Format(time.RFC3339),
	})
}

// notifyDailyAvailable menaikkan notifikasi daily_reward, maksimal satu baris
// per hari per user. `since` selalu awal hari WIB (batas yang sama dengan
// claimedCount di GetDailyStatus), jadi "hari" yang sama tidak pernah dapat dua
// pengingat meskipun layarnya dimuat 50 kali.
func (h *WalletController) notifyDailyAvailable(userID uint64, dayStart time.Time, streak int) {
	if h.notifSvc == nil || h.notifRepo == nil || userID == 0 {
		return
	}

	already, err := h.notifRepo.ExistsRecent(userID, "daily_reward", dayStart)
	if err != nil {
		// Fail-closed: tanpa tahu apakah pengingat sudah ada, mengirim berarti
		// berisiko menuliskan satu baris per refresh. Notifikasi harian adalah
		// pengingat opsional, bukan pesan penting: hilang lebih baik daripada spam.
		log.Printf("[NOTIF] dedupe daily_reward gagal untuk user %d: %v", userID, err)
		return
	}
	if already {
		return
	}

	body := "Klaim hadiah harian kamu hari ini sebelum tengah malam WIB."
	if streak > 0 {
		body = fmt.Sprintf("Streak %d harimu sedang jalan. Klaim hadiah harian sebelum tengah malam WIB.", streak)
	}

	_, _ = h.notifSvc.Create(services.CreateNotificationInput{
		UserID: userID,
		Type:   "daily_reward",
		Title:  "Hadiah harian tersedia!",
		Body:   body,
		Data: map[string]any{
			"date":   dayStart.Format("2006-01-02"),
			"streak": streak,
		},
	})
}

// ClaimDailyReward grants XP (and occasionally coins) for the user's daily check-in.
// XP = streak × 10; coins = 10 on every 7th-day milestone.
//
// Klaim ditandai oleh satu baris unik (user_id, source, log_date) yang disisipkan
// dengan ON CONFLICT DO NOTHING. Hanya pemanggil yang benar-benar menyisipkan
// baris tersebut yang memberi hadiah, sehingga dua request bersamaan tidak bisa
// mengklaim dua kali. XP, level, season XP, coin, dan ledger ditulis dalam
// transaksi yang sama.
func (h *WalletController) ClaimDailyReward(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))

	today := jakartaToday(time.Now())
	todayStr := today.Format("2006-01-02")

	streak := computeDailyStreak(h.db, userID, today, false) + 1
	xpEarned := streak * 10
	if xpEarned > 200 {
		xpEarned = 200
	}

	// Koin hanya bisa diperoleh melalui top up berbayar / suntik admin; hadiah harian hanya memberi XP
	coinsEarned := 0

	newLevel := 1
	newTotalXP := 0
	// oldLevel = level yang tersimpan SEBELUM klaim. Baris gam_user_xp bisa saja
	// belum ada untuk user baru, dan itu berarti level 1.
	oldLevel := 1
	err := h.db.Transaction(func(tx *gorm.DB) error {
		res := tx.Exec(`
			INSERT INTO gam_daily_xp_logs (user_id, source, xp_earned, log_date, created_at)
			VALUES (?, 'daily_reward', ?, ?, NOW())
			ON CONFLICT (user_id, source, log_date) DO NOTHING`,
			userID, xpEarned, todayStr)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return errDailyAlreadyClaimed
		}

		if err := tx.Raw(`
			INSERT INTO gam_user_xp (user_id, total_xp, current_level, created_at, updated_at)
			VALUES (?, ?, 1, NOW(), NOW())
			ON CONFLICT (user_id)
			DO UPDATE SET total_xp = gam_user_xp.total_xp + EXCLUDED.total_xp, updated_at = NOW()
			RETURNING total_xp`,
			userID, xpEarned).Scan(&newTotalXP).Error; err != nil {
			return err
		}

		// current_level di titik ini masih level lama; beberapa baris berikut
		// yang menimpanya. Klaim harian adalah jalur KEDUA yang menaikkan level
		// (tidak melewati XPService.AwardXP), jadi old-vs-new juga harus dicek
		// di sini; kalau tidak, level_up reader yang rajin check-in tidak pernah
		// terkirim.
		var persistedLevels []int
		if err := tx.Model(&models.UserXP{}).Where("user_id = ?", userID).
			Pluck("current_level", &persistedLevels).Error; err != nil {
			return err
		}
		if len(persistedLevels) > 0 && persistedLevels[0] > 0 {
			oldLevel = persistedLevels[0]
		}

		newLevel = services.CalculateLevel(newTotalXP)

		if err := tx.Model(&models.UserXP{}).Where("user_id = ?", userID).
			UpdateColumn("current_level", newLevel).Error; err != nil {
			return err
		}
		// Sinkronkan kolom denormalisasi di usr_users (dibaca profil/leaderboard).
		if err := tx.Model(&models.User{}).Where("id = ?", userID).
			Updates(map[string]any{"level": newLevel, "exp_points": newTotalXP}).Error; err != nil {
			return err
		}

		var season models.Season
		if err := tx.Where("is_active = true").First(&season).Error; err == nil {
			if err := tx.Exec(`
				INSERT INTO gam_season_xp (user_id, season_id, xp, created_at, updated_at)
				VALUES (?, ?, ?, NOW(), NOW())
				ON CONFLICT (user_id, season_id)
				DO UPDATE SET xp = gam_season_xp.xp + EXCLUDED.xp, updated_at = NOW()`,
				userID, season.ID, xpEarned).Error; err != nil {
				return err
			}
		} else if !errors.Is(err, gorm.ErrRecordNotFound) {
			return err
		}

		if coinsEarned > 0 {
			if err := tx.Model(&models.User{}).Where("id = ?", userID).
				UpdateColumn("coins", gorm.Expr("coins + ?", coinsEarned)).Error; err != nil {
				return err
			}
			ref := "DAILY-" + todayStr
			desc := fmt.Sprintf("Hadiah harian hari ke-%d", streak)
			if err := tx.Create(&models.Transaction{
				UserID:      userID,
				Type:        "reward",
				Coins:       coinsEarned,
				ReferenceID: &ref,
				Description: &desc,
			}).Error; err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		if errors.Is(err, errDailyAlreadyClaimed) {
			helper.BadRequest(c, "sudah klaim hari ini", nil)
			return
		}
		helper.InternalError(c, "failed to claim daily reward")
		return
	}

	// Level naik? Beritahu setelah transaksi commit, supaya kegagalan atau
	// rollback tidak pernah mengumbar level yang tidak tersimpan. Insert atomik
	// di atas sudah menjamin klaim (dan karena itu notifikasi ini) maksimal sekali
	// per hari per user.
	if services.LevelUpEvent(oldLevel, newLevel) {
		helper.SafeGo("daily-level-up-notification", func() {
			h.notifyDailyLevelUp(userID, oldLevel, newLevel, newTotalXP)
		})
	}

	helper.OK(c, "Daily reward claimed", gin.H{
		"xp_earned":    xpEarned,
		"coins_earned": coinsEarned,
		"streak":       streak,
		"level":        newLevel,
		"exp_points":   newTotalXP,
	})
}

// notifyDailyLevelUp menaikkan level_up hasil klaim harian. Guard LevelUpEvent
// ada di dalam juga, supaya fungsi ini benar-benar "tidak pernah mengirim"
// untuk transisi 2→2 apa pun pemanggilnya. Best-effort: error diabaikan, klaim
// sudah sukses dan hadiahnya sudah di DB.
func (h *WalletController) notifyDailyLevelUp(userID uint64, oldLevel, newLevel, totalXP int) {
	if h.notifSvc == nil || userID == 0 || !services.LevelUpEvent(oldLevel, newLevel) {
		return
	}
	_, _ = h.notifSvc.Create(services.LevelUpNotification(userID, "daily_reward", oldLevel, newLevel, totalXP))
}

// computeDailyStreak counts consecutive days ending on or before `ref`.
// If includingRef is true, ref day itself counts; otherwise start from ref-1.
func computeDailyStreak(db *gorm.DB, userID uint64, ref time.Time, includingRef bool) int {
	start := ref
	if !includingRef {
		start = ref.Add(-24 * time.Hour)
	}
	streak := 0
	for {
		dayStr := start.Format("2006-01-02")
		var count int64
		db.Table("gam_daily_xp_logs").
			Where("user_id = ? AND source = 'daily_reward' AND log_date = ?", userID, dayStr).
			Count(&count)
		if count == 0 {
			break
		}
		streak++
		start = start.Add(-24 * time.Hour)
		if streak >= 365 {
			break
		}
	}
	return streak
}

// SendTip transfers coins from the current reader to an author and
// records a tip_received notification for the author.
// Body: {author_id: int, amount: int, message?: string}
func (h *WalletController) SendTip(c *gin.Context) {
	var req struct {
		AuthorID uint64 `json:"author_id" binding:"required"`
		Amount   int    `json:"amount"    binding:"required,min=1"`
		Message  string `json:"message"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	senderID := uint64(middleware.GetUserID(c))

	// Debit, cek batas tip harian, role check, kredit, dan ledger berjalan dalam
	// satu transaksi repository. Jalur lama melakukan deduct lalu credit terpisah
	// tanpa ledger, dan pengecekan batas di sini bisa dilewati dua request
	// bersamaan pada tip terakhir.
	if err := h.txSvc.SendTip(senderID, req.AuthorID, req.Amount, req.Message); err != nil {
		controllers.HandleErr(c, err)
		return
	}

	// Fetch sender reader identity for the notification body.
	senderName := "Someone"
	if h.db != nil || h.userRepo != nil {
		var roleRepo repositories.RoleProfileRepository
		if h.db != nil {
			roleRepo = repositories.NewRoleProfileRepository(h.db)
		}
		if label := services.ResolveActorIdentityFromRepos(h.userRepo, roleRepo, senderID, models.RoleReader).PrimaryName(); label != "" {
			senderName = label
		}
	}

	// Notify the author (fire and forget).
	helper.SafeGo("tip-notification", func() {
		data := map[string]any{
			"user_id":     senderID,
			"sender_name": senderName,
			"amount":      req.Amount,
			"action_url":  fmt.Sprintf("/u/%d", senderID),
		}
		if req.Message != "" {
			data["message"] = req.Message
		}
		_, _ = h.notifSvc.Create(services.CreateNotificationInput{
			UserID: req.AuthorID,
			Type:   "tip_received",
			Title:  "Kamu menerima tip!",
			Body:   fmt.Sprintf("%s mengirimmu %d koin", senderName, req.Amount),
			Data:   data,
		})
	})

	remainingCoins, _ := h.userSvc.GetCoins(senderID)
	helper.OK(c, "Tip sent successfully", gin.H{
		"coins_sent":      req.Amount,
		"coins_remaining": remainingCoins,
	})
}
