package admin

import (
	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/pkg/platformsettings"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type FinanceController struct{ db *gorm.DB }

func NewFinanceController(db *gorm.DB) *FinanceController { return &FinanceController{db: db} }

// GetOverview returns platform financial summary.
// Query param: period = 7d | 30d | 90d | all (default: 30d)
func (h *FinanceController) GetOverview(c *gin.Context) {
	period := c.DefaultQuery("period", "30d")
	interval := periodToInterval(period)

	type dailyRevenue struct {
		Day     string  `gorm:"column:day"     json:"day"`
		Revenue float64 `gorm:"column:revenue" json:"revenue"`
		Count   int     `gorm:"column:count"   json:"count"`
	}

	// Pendapatan top-up dibaca dari trx_top_ups (satu-satunya tabel yang punya
	// status pembayaran). Query lama memakai trx_transactions.status yang tidak
	// ada, sehingga semua angka revenue selalu 0.
	var dailyRevenues []dailyRevenue
	h.db.Raw(`
		SELECT TO_CHAR(created_at, 'YYYY-MM-DD') AS day,
		       SUM(amount_idr) AS revenue, COUNT(*) AS count
		FROM trx_top_ups
		WHERE status = 'success' AND created_at >= NOW() - ?::interval
		GROUP BY day ORDER BY day ASC
	`, interval).Scan(&dailyRevenues)

	var totalRevenue float64
	var totalTopups int64
	for _, d := range dailyRevenues {
		totalRevenue += d.Revenue
		totalTopups += int64(d.Count)
	}

	var wdStats struct {
		TotalWithdrawn   float64 `gorm:"column:total_withdrawn"`
		PendingWithdrawn float64 `gorm:"column:pending_withdrawn"`
	}
	h.db.Raw(`
		SELECT COALESCE(SUM(amount_idr) FILTER (WHERE status = 'success' AND created_at >= NOW() - ?::interval), 0) AS total_withdrawn,
		       COALESCE(SUM(amount_idr) FILTER (WHERE status = 'pending'), 0) AS pending_withdrawn
		FROM trx_withdrawals
	`, interval).Scan(&wdStats)

	helper.OK(c, "Finance overview fetched", gin.H{
		"period":           period,
		"total_revenue":    totalRevenue,
		"total_topups":     totalTopups,
		"total_withdrawn":  wdStats.TotalWithdrawn,
		"pending_withdraw": wdStats.PendingWithdrawn,
		"net_retained":     totalRevenue - wdStats.TotalWithdrawn,
		"daily_revenue":    dailyRevenues,
	})
}

// GetAuthorEarnings returns top authors by coins received from tips/unlocks.
// Query param: period = 7d | 30d | 90d | all (default: 30d, sama seperti
// GetOverview)
func (h *FinanceController) GetAuthorEarnings(c *gin.Context) {
	page, perPage := controllers.PaginationParams(c)
	interval := periodToInterval(c.DefaultQuery("period", "30d"))

	type row struct {
		AuthorID       uint64  `gorm:"column:author_id"       json:"author_id"`
		Name           string  `gorm:"column:name"            json:"name"`
		PenName        *string `gorm:"column:pen_name"        json:"pen_name"`
		AvatarURL      *string `gorm:"column:avatar_url"      json:"avatar_url"`
		AuthorTier     string  `gorm:"column:author_tier"     json:"author_tier"`
		TotalEarned    int     `gorm:"column:total_earned"    json:"total_earned"`
		TotalIDR       float64 `gorm:"column:total_idr"       json:"total_idr"`
		WithdrawnCoins int     `gorm:"column:withdrawn_coins" json:"withdrawn_coins"`
		WithdrawnIDR   float64 `gorm:"column:withdrawn_idr"   json:"withdrawn_idr"`
		CurrentCoins   int     `gorm:"column:current_coins"   json:"current_coins"`
		CurrentIDR     float64 `gorm:"column:current_idr"     json:"current_idr"`
	}

	// Penghasilan author dihitung dari sumber yang benar-benar bergerak:
	// royalti unlock (persentase dari platform settings) + tip masuk (ledger
	// reward ber-referensi TIP-). gam_season_author_earnings tidak bisa dipakai
	// sebagai sumber karena hanya mencatat musim aktif.
	st := platformsettings.Current()
	royaltyPercent := st.RoyaltyPercent()

	// Default jendela waktu: 30 hari terakhir. Tanpa batas, CTE ini memindai
	// SELURUH riwayat trx_episode_unlocks + trx_transactions dua kali (count +
	// halaman) dan query-nya hanya tumbuh selamanya. Klien yang butuh all-time
	// mengirim period=all, persis seperti pada GetOverview.
	earningsCTE := `
		WITH earnings AS (
			SELECT s.author_id, (u.coins_spent * ? / 100) AS coins
			FROM trx_episode_unlocks u
			JOIN cnt_episodes e ON e.id = u.episode_id
			JOIN cnt_series s ON s.id = e.series_id
			WHERE u.created_at >= NOW() - ?::interval
			UNION ALL
			SELECT t.user_id AS author_id, t.coins AS coins
			FROM trx_transactions t
			WHERE t.type = 'reward' AND t.reference_id LIKE 'TIP-%' AND t.coins > 0
			  AND t.created_at >= NOW() - ?::interval
		)
	`

	var total int64
	h.db.Raw(earningsCTE+`
		SELECT COUNT(DISTINCT e.author_id)
		FROM earnings e
		JOIN usr_users u ON u.id = e.author_id AND u.deleted_at IS NULL
	`, royaltyPercent, interval, interval).Scan(&total)

	var rows []row
	h.db.Raw(earningsCTE+`
		SELECT e.author_id, u.name, u.pen_name, u.avatar_url, u.author_tier,
		       COALESCE(SUM(e.coins), 0) AS total_earned,
		       COALESCE(SUM(e.coins), 0) * ? AS total_idr,
		       COALESCE((SELECT SUM(w.coins) FROM trx_withdrawals w WHERE w.user_id = e.author_id AND w.status IN ('pending', 'success')), 0) AS withdrawn_coins,
		       COALESCE((SELECT SUM(w.amount_idr) FROM trx_withdrawals w WHERE w.user_id = e.author_id AND w.status = 'success'), 0) AS withdrawn_idr,
		       u.coins AS current_coins,
		       u.coins * ? AS current_idr
		FROM earnings e
		JOIN usr_users u ON u.id = e.author_id AND u.deleted_at IS NULL
		GROUP BY e.author_id, u.name, u.pen_name, u.avatar_url, u.author_tier, u.coins
		ORDER BY total_earned DESC
		LIMIT ? OFFSET ?
	`, royaltyPercent, interval, interval, st.CoinToIDRRate, st.CoinToIDRRate, perPage, (page-1)*perPage).Scan(&rows)

	helper.Paginated(c, "Author earnings fetched", rows, page, perPage, total)
}

// GetTopSpenders returns readers ranked by total coins spent.
func (h *FinanceController) GetTopSpenders(c *gin.Context) {
	type row struct {
		UserID       uint64  `gorm:"column:user_id"       json:"user_id"`
		Name         string  `gorm:"column:name"          json:"name"`
		AvatarURL    *string `gorm:"column:avatar_url"    json:"avatar_url"`
		CoinsSpent   int     `gorm:"column:coins_spent"   json:"coins_spent"`
		CurrentCoins int     `gorm:"column:current_coins" json:"current_coins"`
	}

	// gam_season_supporters tidak pernah diisi; hitung dari ledger purchase
	// (unlock + tip). Pemotongan manual admin ber-referensi ADM- tidak dihitung
	// sebagai belanja reader.
	var rows []row
	h.db.Raw(`
		SELECT t.user_id, u.name, u.avatar_url, -SUM(t.coins) AS coins_spent, u.coins AS current_coins
		FROM trx_transactions t
		JOIN usr_users u ON u.id = t.user_id AND u.deleted_at IS NULL
		WHERE t.type = 'purchase' AND t.coins < 0
		  AND (t.reference_id IS NULL OR t.reference_id NOT LIKE 'ADM-%')
		GROUP BY t.user_id, u.name, u.avatar_url, u.coins
		ORDER BY coins_spent DESC LIMIT 20
	`).Scan(&rows)

	helper.OK(c, "Top spenders fetched", gin.H{"data": rows})
}

func periodToInterval(p string) string {
	switch p {
	case "7d":
		return "7 days"
	case "90d":
		return "90 days"
	case "all":
		return "36500 days" // ~100 years
	default:
		return "30 days"
	}
}
