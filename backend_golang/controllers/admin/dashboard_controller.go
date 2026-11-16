package admin

import (
	"context"
	"log"
	"runtime/debug"
	"sync"
	"time"

	"aureader/backend/helper"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type DashboardController struct {
	db *gorm.DB
}

func NewDashboardController(db *gorm.DB) *DashboardController {
	return &DashboardController{db: db}
}

// dashboardQueryTimeout plafon SATU agregat. Query yang sebelumnya jalan
// berurutan sekarang berjalan paralel, jadi latensi endpoint turun dari jumlah
// seluruh query menjadi yang terberat - dan context deadline-lah yang membuat
// Postgres benar-benar membatalkan query lambat (mis. COUNT penuh di
// trx_top_ups) alih-alih membiarkannya menggantung sampai admin menyerah.
const dashboardQueryTimeout = 5 * time.Second

// dashboardMaxWorkers batas agregat yang berjalan bersamaan. Pool Postgres cuma
// 25 koneksi (internal/database/postgres.go); sembilan goroutine sekaligus per
// request dashboard, berlipat saat beberapa admin membuka halaman di detik yang
// sama, akan memakan pool itu dan menahan request lain di belakangnya.
const dashboardMaxWorkers = 4

// dayCount baru registrasi per hari pada 7 hari terakhir.
type dayCount struct {
	Day   string `gorm:"column:day"   json:"day"`
	Count int64  `gorm:"column:count" json:"count"`
}

// recentTopup sepuluh transaksi top-up terakhir.
type recentTopup struct {
	ID        uint64  `gorm:"column:id"         json:"id"`
	OrderID   string  `gorm:"column:order_id"   json:"order_id"`
	OrderType string  `gorm:"column:order_type" json:"order_type"`
	ProDays   int     `gorm:"column:pro_days"   json:"pro_days"`
	AmountIDR float64 `gorm:"column:amount_idr" json:"amount_idr"`
	Coins     int     `gorm:"column:coins"      json:"coins"`
	Status    string  `gorm:"column:status"     json:"status"`
	CreatedAt string  `gorm:"column:created_at" json:"created_at"`
}

// dashboardMetrics hasil seluruh agregat. Tidak ada dua goroutine yang menulis
// field yang sama, dan fieldnya baru dibaca setelah WaitGroup.Wait() - edge
// happens-before dari WaitGroup itulah yang membuat pembacaan ini aman, bukan
// kebetulan urutan eksekusi.
type dashboardMetrics struct {
	totalUsers         int64
	totalAuthors       int64
	totalSeries        int64
	totalEpisodes      int64
	totalRevenueIDR    float64
	pendingWithdrawals int64
	pendingReports     int64
	userGrowth         []dayCount
	recentTopups       []recentTopup
}

// payload merangkai metrik menjadi body JSON. Nama kunci dan tipenya tidak
// boleh berubah: ../web_admin/app/dashboard/page.tsx membacanya satu per satu.
func (m dashboardMetrics) payload() gin.H {
	return gin.H{
		"total_users":         m.totalUsers,
		"total_authors":       m.totalAuthors,
		"total_series":        m.totalSeries,
		"total_episodes":      m.totalEpisodes,
		"total_revenue_idr":   m.totalRevenueIDR,
		"pending_withdrawals": m.pendingWithdrawals,
		"pending_reports":     m.pendingReports,
		"user_growth":         m.userGrowth,
		"recent_topups":       m.recentTopups,
	}
}

// dashboardAggregate satu query independen pada dashboard. run menerima sesi
// *gorm.DB milik goroutine itu sendiri dan menulis hasilnya ke satu field
// dashboardMetrics yang dipegang handler.
type dashboardAggregate struct {
	name string
	run  func(db *gorm.DB) error
}

// runDashboardAggregates menjalankan semua agregat di goroutine terpisah dengan
// deadline per query, dibatasi dashboardMaxWorkers yang aktif bersamaan.
//
// Soal race: yang dibagi antar goroutine hanya ConnPool (sql.DB - memang safe
// for concurrent use). newSession dipanggil sekali per goroutine dan harus
// mengembalikan *gorm.DB dengan Statement sendiri: h.db.WithContext menyalin
// Statement (Clauses map + SQL buffer + Vars) sebelum dipakai, sedangkan rantai
// langsung di atas h.db yang sudah pernah dipakai (clone == 0) akan menulis
// Statement yang sama dari dua goroutine sekaligus.
//
// Kegagalan satu agregat tidak menghentikan agregat lain dan tidak mengubah
// bentuk respon: field-nya tinggal nol/kosong, persis seperti saat query ini
// masih jalan berurutan dan error-nya dibuang.
func runDashboardAggregates(ctx context.Context, newSession func(context.Context) *gorm.DB, aggregates []dashboardAggregate) {
	var wg sync.WaitGroup
	slots := make(chan struct{}, dashboardMaxWorkers)

	for _, agg := range aggregates {
		wg.Add(1)
		go func(agg dashboardAggregate) {
			defer wg.Done()
			slots <- struct{}{}
			defer func() { <-slots }()

			// Goroutine ini di luar jangkauan middleware recovery Gin: panic di
			// sini mematikan seluruh proses API, bukan hanya request tersebut.
			defer func() {
				if r := recover(); r != nil {
					log.Printf("[DASHBOARD] agregat %s panic: %v\n%s", agg.name, r, debug.Stack())
				}
			}()

			queryCtx, cancel := context.WithTimeout(ctx, dashboardQueryTimeout)
			defer cancel()

			if err := agg.run(newSession(queryCtx)); err != nil {
				log.Printf("[DASHBOARD] agregat %s gagal: %v", agg.name, err)
			}
		}(agg)
	}

	wg.Wait()
}

// GetOverview returns platform-wide health metrics for the admin dashboard.
func (h *DashboardController) GetOverview(c *gin.Context) {
	var m dashboardMetrics

	aggregates := []dashboardAggregate{
		{"total_users", func(db *gorm.DB) error {
			return db.Table("usr_users").
				Where("deleted_at IS NULL AND role != 'admin'").
				Count(&m.totalUsers).Error
		}},
		{"total_authors", func(db *gorm.DB) error {
			return db.Table("usr_users").
				Where("deleted_at IS NULL AND role = 'author'").
				Count(&m.totalAuthors).Error
		}},
		{"total_series", func(db *gorm.DB) error {
			return db.Table("cnt_series").Where("deleted_at IS NULL").Count(&m.totalSeries).Error
		}},
		{"total_episodes", func(db *gorm.DB) error {
			return db.Table("cnt_episodes").Where("deleted_at IS NULL").Count(&m.totalEpisodes).Error
		}},
		// Status pembayaran ada di trx_top_ups, bukan di ledger trx_transactions
		// (ledger tidak punya kolom status). Query lama selalu error dan revenue = 0.
		{"total_revenue_idr", func(db *gorm.DB) error {
			return db.Table("trx_top_ups").
				Where("status = 'success'").
				Select("COALESCE(SUM(amount_idr), 0)").Scan(&m.totalRevenueIDR).Error
		}},
		{"pending_withdrawals", func(db *gorm.DB) error {
			return db.Table("trx_withdrawals").Where("status = 'pending'").Count(&m.pendingWithdrawals).Error
		}},
		{"pending_reports", func(db *gorm.DB) error {
			return db.Table("soc_reports").Where("status = 'pending'").Count(&m.pendingReports).Error
		}},
		// New user registrations per day for the last 7 days.
		{"user_growth", func(db *gorm.DB) error {
			return db.Raw(`
				SELECT TO_CHAR(created_at, 'YYYY-MM-DD') AS day, COUNT(*) AS count
				FROM usr_users
				WHERE created_at >= NOW() - INTERVAL '7 days' AND deleted_at IS NULL
				GROUP BY day ORDER BY day ASC
			`).Scan(&m.userGrowth).Error
		}},
		// Top-up transactions in the last 7 days.
		{"recent_topups", func(db *gorm.DB) error {
			return db.Raw(`
				SELECT id, midtrans_order_id AS order_id,
				       CASE WHEN midtrans_order_id LIKE 'PRO-%' THEN 'author_pro' ELSE 'coin' END AS order_type,
				       CASE WHEN midtrans_order_id LIKE 'PRO-%' THEN coins_requested ELSE 0 END AS pro_days,
				       amount_idr, coins_requested AS coins, status,
				       TO_CHAR(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') AS created_at
				FROM trx_top_ups
				ORDER BY trx_top_ups.created_at DESC, trx_top_ups.id DESC LIMIT 10
			`).Scan(&m.recentTopups).Error
		}},
	}

	// Sembilan agregat jalan paralel, maksimal dashboardMaxWorkers bersamaan:
	// latensi endpoint didominasi agregat terberat, bukan jumlah seluruhnya.
	runDashboardAggregates(c.Request.Context(), h.db.WithContext, aggregates)

	helper.OK(c, "Dashboard overview fetched", m.payload())
}
