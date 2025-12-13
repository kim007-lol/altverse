package author

import (
	"bytes"
	"encoding/csv"
	"fmt"
	"log"
	"math"
	"strings"
	"sync"
	"time"

	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/l10n"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// DashboardController melayani ringkasan statistik author: dashboard, jumlah
// seri per status, dan analitik. Semua angka dihitung dari tabel yang sudah ada
// (cnt_series, cnt_episodes, soc_follows, soc_episode_likes, trc_views_log) -
// tidak ada tabel atau aturan baru.
type DashboardController struct {
	db      *gorm.DB
	storage *r2.Client // nil bila R2 tidak dikonfigurasi
}

func NewDashboardController(db *gorm.DB, storage *r2.Client) *DashboardController {
	return &DashboardController{db: db, storage: storage}
}

// rangeDays menerjemahkan query ?range=7d|30d|90d menjadi jumlah hari.
func rangeDays(raw string) int {
	switch raw {
	case "30d":
		return 30
	case "90d":
		return 90
	default:
		return 7
	}
}

type authorStats struct {
	TotalViews        int64
	TotalSeries       int64
	CompletedSeries   int64
	Followers         int64
	PublishedEpisodes int64
	TotalEpisodes     int64
	TotalLikes        int64 // like seri (denormalisasi) + like episode
}

// statsFor mengumpulkan semua angka author dalam satu query tunggal berbasis
// scalar subquery berindeks (author_id, followed_id, series_id) agar hanya
// memakai 1 koneksi dan 1 network round-trip ke PostgreSQL.
func (h *DashboardController) statsFor(authorID uint64) authorStats {
	var row struct {
		TotalViews        int64 `gorm:"column:total_views"`
		TotalSeries       int64 `gorm:"column:total_series"`
		SeriesLikes       int64 `gorm:"column:series_likes"`
		CompletedSeries   int64 `gorm:"column:completed_series"`
		Followers         int64 `gorm:"column:followers"`
		PublishedEpisodes int64 `gorm:"column:published_episodes"`
		TotalEpisodes     int64 `gorm:"column:total_episodes"`
		EpisodeLikes      int64 `gorm:"column:episode_likes"`
	}
	if err := h.db.Raw(`
		SELECT
			COALESCE((
				SELECT SUM(e.total_views)
				FROM cnt_episodes e
				JOIN cnt_series s2 ON s2.id = e.series_id
				WHERE s2.author_id = ? AND s2.deleted_at IS NULL AND e.deleted_at IS NULL
			), 0) AS total_views,
			(SELECT COUNT(*) FROM cnt_series WHERE author_id = ? AND deleted_at IS NULL) AS total_series,
			COALESCE((SELECT SUM(total_likes) FROM cnt_series WHERE author_id = ? AND deleted_at IS NULL), 0) AS series_likes,
			(SELECT COUNT(*) FROM cnt_series WHERE author_id = ? AND status = 'completed' AND deleted_at IS NULL) AS completed_series,
			(SELECT COUNT(*) FROM soc_follows WHERE followed_id = ?) AS followers,
			(
				SELECT COUNT(*) FROM cnt_episodes e
				JOIN cnt_series s ON s.id = e.series_id
				WHERE s.author_id = ? AND e.status = 'published' AND e.deleted_at IS NULL AND s.deleted_at IS NULL
			) AS published_episodes,
			(
				SELECT COUNT(*) FROM cnt_episodes e
				JOIN cnt_series s ON s.id = e.series_id
				WHERE s.author_id = ? AND e.deleted_at IS NULL AND s.deleted_at IS NULL
			) AS total_episodes,
			(
				SELECT COUNT(*) FROM soc_episode_likes el
				JOIN cnt_episodes e ON e.id = el.episode_id
				JOIN cnt_series s ON s.id = e.series_id
				WHERE s.author_id = ? AND e.deleted_at IS NULL AND s.deleted_at IS NULL
			) AS episode_likes
	`, authorID, authorID, authorID, authorID, authorID, authorID, authorID, authorID).Scan(&row).Error; err != nil {
		log.Printf("[author.DashboardController.statsFor] author_id=%d err=%v", authorID, err)
	}

	return authorStats{
		TotalViews:        row.TotalViews,
		TotalSeries:       row.TotalSeries,
		CompletedSeries:   row.CompletedSeries,
		Followers:         row.Followers,
		PublishedEpisodes: row.PublishedEpisodes,
		TotalEpisodes:     row.TotalEpisodes,
		TotalLikes:        row.SeriesLikes + row.EpisodeLikes,
	}
}

func (h *DashboardController) authorProMeta(authorID uint64) (bool, *time.Time, int) {
	if h.db == nil {
		return false, nil, 0
	}
	var row struct {
		AuthorProUntil *time.Time `gorm:"column:author_pro_until"`
	}
	h.db.Table("usr_users").Select("author_pro_until").Where("id = ?", authorID).Scan(&row)
	if row.AuthorProUntil != nil && row.AuthorProUntil.After(time.Now()) {
		rem := time.Until(*row.AuthorProUntil).Hours() / 24
		days := int(math.Ceil(rem))
		if days < 1 {
			days = 1
		}
		return true, row.AuthorProUntil, days
	}
	return false, row.AuthorProUntil, 0
}

// Dashboard mengembalikan kartu statistik di layar utama author beserta status Author Pro.
func (h *DashboardController) Dashboard(c *gin.Context) {
	authorID := uint64(middleware.GetUserID(c))
	var (
		s        authorStats
		isPro    bool
		until    *time.Time
		daysLeft int
		wg       sync.WaitGroup
	)
	wg.Add(2)
	go func() {
		defer wg.Done()
		s = h.statsFor(authorID)
	}()
	go func() {
		defer wg.Done()
		isPro, until, daysLeft = h.authorProMeta(authorID)
	}()
	wg.Wait()

	helper.OK(c, "Dashboard fetched", gin.H{
		"stats": gin.H{
			"total_views":        s.TotalViews,
			"followers":          s.Followers,
			"total_series":       s.TotalSeries,
			"total_episodes":     s.TotalEpisodes,
			"published_episodes": s.PublishedEpisodes,
			"total_likes":        s.TotalLikes,
		},
		"author_pro": gin.H{
			"is_active": isPro,
			"until":     until,
			"days_left": daysLeft,
		},
	})
}

// SeriesCounts memberi jumlah seri per status untuk badge di menu author.
func (h *DashboardController) SeriesCounts(c *gin.Context) {
	authorID := uint64(middleware.GetUserID(c))

	type row struct {
		Status string `gorm:"column:status"`
		Total  int64  `gorm:"column:total"`
	}
	rows := make([]row, 0)
	h.db.Table("cnt_series").
		Select("status, COUNT(*) AS total").
		Where("author_id = ? AND deleted_at IS NULL", authorID).
		Group("status").Scan(&rows)

	// Semua status enum cnt_series_status dikirim walau 0 supaya klien tidak
	// perlu menangani key yang hilang.
	out := gin.H{"draft": int64(0), "ongoing": int64(0), "completed": int64(0), "hiatus": int64(0)}
	var total int64
	for _, r := range rows {
		out[r.Status] = r.Total
		total += r.Total
	}
	out["total"] = total

	helper.OK(c, "Series counts fetched", out)
}

// tierSteps menjaga syarat naik tier tetap sama dengan /wallet/tier-progress,
// hanya nama field-nya mengikuti yang dibaca layar analitik.
var tierSteps = []struct {
	Tier string
	Req  gin.H
}{
	{"silver", gin.H{"followers": int64(100), "published_episodes": int64(5)}},
	{"gold", gin.H{"followers": int64(1000), "total_views": int64(50000)}},
	{"diamond", gin.H{"followers": int64(5000), "total_views": int64(200000)}},
	{"popular", gin.H{"followers": int64(10000), "has_archived_series": true}},
}

// tierBenefitsFor menjaga daftar benefit tetap sama dengan endpoint
// /wallet/tier-progress di paket gamification.
func tierBenefitsFor(tier string) []string {
	return services.AuthorTierBenefits(tier)
}

// tierProgressFor menyusun benefit tier sekarang plus syarat tier berikutnya
// dalam bentuk {required, current} yang dibaca _buildProgressBars di klien.
func tierProgressFor(tier string, s authorStats) gin.H {
	out := gin.H{"benefits": tierBenefitsFor(tier)}

	next := -1
	for i, step := range tierSteps {
		if step.Tier == tier {
			next = i + 1
			break
		}
	}
	if tier == "bronze" {
		next = 0
	}
	if next < 0 || next >= len(tierSteps) {
		return out // tier tertinggi atau tier tak dikenal: tidak ada progress
	}

	step := tierSteps[next]
	current := gin.H{}
	for stat := range step.Req {
		switch stat {
		case "followers":
			current[stat] = s.Followers
		case "published_episodes":
			current[stat] = s.PublishedEpisodes
		case "total_views":
			current[stat] = s.TotalViews
		case "has_archived_series":
			current[stat] = s.CompletedSeries > 0
		}
	}
	out[step.Tier] = gin.H{"required": step.Req, "current": current}
	return out
}

// AnalyticsOverview: ringkasan + tier. engagement_rate = likes / views × 100
// (0 kalau belum ada view), dibulatkan 1 desimal untuk tampilan.
func (h *DashboardController) AnalyticsOverview(c *gin.Context) {
	authorID := uint64(middleware.GetUserID(c))
	var (
		s    authorStats
		tier string
		wg   sync.WaitGroup
	)
	wg.Add(2)
	go func() {
		defer wg.Done()
		s = h.statsFor(authorID)
	}()
	go func() {
		defer wg.Done()
		tier, _, _ = services.EvaluateAndSyncAuthorTier(h.db, authorID, nil)
	}()
	wg.Wait()

	engagement := 0.0
	if s.TotalViews > 0 {
		engagement = float64(s.TotalLikes) / float64(s.TotalViews) * 100
		engagement = float64(int(engagement*10+0.5)) / 10
	}
	tier = services.NormalizeAuthorTier(tier)

	helper.OK(c, "Analytics overview fetched", gin.H{
		"total_views":        s.TotalViews,
		"followers":          s.Followers,
		"total_likes":        s.TotalLikes,
		"total_series":       s.TotalSeries,
		"total_episodes":     s.TotalEpisodes,
		"published_episodes": s.PublishedEpisodes,
		"engagement_rate":    engagement,
		"author_tier":        tier,
		"next_tier":          services.NextAuthorTier(tier),
		"tier_progress":      tierProgressFor(tier, s),
	})
}

// AnalyticsTrend mengembalikan jumlah view per hari untuk rentang yang dipilih.
// Hari tanpa view tetap dikirim sebagai 0 supaya panjang array = jumlah hari.
func (h *DashboardController) AnalyticsTrend(c *gin.Context) {
	authorID := uint64(middleware.GetUserID(c))
	rawRange := c.Query("range")
	if rawRange == "30d" || rawRange == "90d" {
		isPro, _, _ := h.authorProMeta(authorID)
		if !isPro {
			helper.Forbidden(c, "Rentang analitik 30 dan 90 hari khusus untuk akun Author Pro.")
			return
		}
	}
	days := rangeDays(rawRange)
	since := time.Now().AddDate(0, 0, -(days - 1)).Truncate(24 * time.Hour)

	type row struct {
		Day   time.Time `gorm:"column:day"`
		Total int64     `gorm:"column:total"`
	}
	rows := make([]row, 0)
	h.db.Raw(`
		SELECT DATE_TRUNC('day', v.viewed_at) AS day, COUNT(*) AS total
		FROM trc_views_log v
		JOIN cnt_episodes e ON e.id = v.episode_id
		JOIN cnt_series s ON s.id = e.series_id
		WHERE s.author_id = ? AND s.deleted_at IS NULL AND v.viewed_at >= ?
		GROUP BY 1 ORDER BY 1
	`, authorID, since).Scan(&rows)

	byDay := make(map[string]int64, len(rows))
	for _, r := range rows {
		byDay[r.Day.Format("2006-01-02")] = r.Total
	}

	views := make([]int64, 0, days)
	labels := make([]string, 0, days)
	for i := range days {
		d := since.AddDate(0, 0, i).Format("2006-01-02")
		views = append(views, byDay[d])
		labels = append(labels, d)
	}

	helper.OK(c, "Analytics trend fetched", gin.H{
		"views":  views,
		"labels": labels,
		"range":  c.Query("range"),
	})
}

type topSeriesRow struct {
	ID            uint64  `gorm:"column:id"             json:"id"`
	Title         string  `gorm:"column:title"          json:"title"`
	CoverURL      *string `gorm:"column:cover_url"      json:"cover_url"`
	TotalViews    int64   `gorm:"column:total_views"    json:"total_views"`
	EpisodesCount int64   `gorm:"column:episodes_count" json:"episodes_count"`
}

func (h *DashboardController) topSeries(authorID uint64, limit int) []topSeriesRow {
	rows := make([]topSeriesRow, 0)
	h.db.Raw(`
		SELECT s.id, s.title, s.cover_url,
		       COALESCE((SELECT SUM(e.total_views) FROM cnt_episodes e
		                  WHERE e.series_id = s.id AND e.deleted_at IS NULL), 0) AS total_views,
		       (SELECT COUNT(*) FROM cnt_episodes e
		         WHERE e.series_id = s.id AND e.deleted_at IS NULL) AS episodes_count
		FROM cnt_series s
		WHERE s.author_id = ? AND s.deleted_at IS NULL
		ORDER BY total_views DESC
		LIMIT ?
	`, authorID, limit).Scan(&rows)
	return rows
}

// TopSeries: 10 seri dengan view terbanyak.
func (h *DashboardController) TopSeries(c *gin.Context) {
	helper.OK(c, "Top series fetched", h.topSeries(uint64(middleware.GetUserID(c)), 10))
}

type topEpisodeRow struct {
	ID            uint64  `gorm:"column:id"             json:"id"`
	EpisodeTitle  string  `gorm:"column:episode_title"  json:"episode_title"`
	EpisodeNumber float64 `gorm:"column:episode_number" json:"episode_number"`
	SeriesTitle   string  `gorm:"column:series_title"   json:"series_title"`
	ViewCount     int64   `gorm:"column:view_count"     json:"view_count"`
}

func (h *DashboardController) topEpisodes(authorID uint64, limit int) []topEpisodeRow {
	rows := make([]topEpisodeRow, 0)
	h.db.Raw(`
		SELECT e.id, e.title AS episode_title, e.episode_number,
		       s.title AS series_title, e.total_views AS view_count
		FROM cnt_episodes e
		JOIN cnt_series s ON s.id = e.series_id
		WHERE s.author_id = ? AND e.deleted_at IS NULL AND s.deleted_at IS NULL
		ORDER BY e.total_views DESC
		LIMIT ?
	`, authorID, limit).Scan(&rows)
	return rows
}

// TopEpisodes: 10 episode dengan view terbanyak. Kolom aslinya `total_views`,
// dialias jadi view_count sesuai yang dibaca klien.
func (h *DashboardController) TopEpisodes(c *gin.Context) {
	helper.OK(c, "Top episodes fetched", h.topEpisodes(uint64(middleware.GetUserID(c)), 10))
}

// ExportAnalytics: GET author/analytics/export?range=7d → CSV ringkasan +
// seri/episode teratas, diunggah ke R2, balas {download_url, filename}.
func (h *DashboardController) ExportAnalytics(c *gin.Context) {
	authorID := uint64(middleware.GetUserID(c))
	isPro, _, _ := h.authorProMeta(authorID)
	if !isPro {
		helper.Forbidden(c, "Ekspor laporan CSV analitik khusus untuk akun Author Pro.")
		return
	}
	if h.storage == nil {
		helper.ServiceUnavailable(c, "Fitur ekspor belum bisa dipakai saat ini. Coba lagi nanti.")
		return
	}

	days := rangeDays(c.Query("range"))
	stats := h.statsFor(authorID)

	var buf bytes.Buffer
	w := csv.NewWriter(&buf)

	writeRow := func(cells ...string) { _ = w.Write(cells) }

	if helper.RequestLocale(c) == "en" {
		writeRow("AltVerse Analytics Report")
		writeRow("Period", fmt.Sprintf("Last %d days", days))
		writeRow("Generated", time.Now().Format("02 January 2006 15:04"))
		writeRow()

		writeRow("Summary")
		writeRow("Metric", "Value")
		writeRow("Total views", fmt.Sprint(stats.TotalViews))
		writeRow("Followers", fmt.Sprint(stats.Followers))
		writeRow("Total likes", fmt.Sprint(stats.TotalLikes))
		writeRow("Total series", fmt.Sprint(stats.TotalSeries))
		writeRow("Published episodes", fmt.Sprint(stats.PublishedEpisodes))
		writeRow()

		writeRow("Top Series")
		writeRow("Rank", "Title", "Episode Count", "Total Views")
		for i, s := range h.topSeries(authorID, 10) {
			writeRow(fmt.Sprint(i+1), s.Title, fmt.Sprint(s.EpisodesCount), fmt.Sprint(s.TotalViews))
		}
		writeRow()

		writeRow("Top Episodes")
		writeRow("Rank", "Episode Title", "Series", "Total Views")
		for i, e := range h.topEpisodes(authorID, 10) {
			writeRow(fmt.Sprint(i+1), e.EpisodeTitle, e.SeriesTitle, fmt.Sprint(e.ViewCount))
		}
	} else {
		writeRow("Laporan Analitik AltVerse")
		writeRow("Periode", fmt.Sprintf("%d hari terakhir", days))
		writeRow("Dibuat", time.Now().Format("02 January 2006 15:04"))
		writeRow()

		writeRow("Ringkasan")
		writeRow("Metrik", "Nilai")
		writeRow("Total pembaca", fmt.Sprint(stats.TotalViews))
		writeRow("Pengikut", fmt.Sprint(stats.Followers))
		writeRow("Total suka", fmt.Sprint(stats.TotalLikes))
		writeRow("Jumlah seri", fmt.Sprint(stats.TotalSeries))
		writeRow("Episode terbit", fmt.Sprint(stats.PublishedEpisodes))
		writeRow()

		writeRow("Seri Teratas")
		writeRow("Peringkat", "Judul", "Jumlah Episode", "Total Pembaca")
		for i, s := range h.topSeries(authorID, 10) {
			writeRow(fmt.Sprint(i+1), s.Title, fmt.Sprint(s.EpisodesCount), fmt.Sprint(s.TotalViews))
		}
		writeRow()

		writeRow("Episode Teratas")
		writeRow("Peringkat", "Judul Episode", "Seri", "Total Pembaca")
		for i, e := range h.topEpisodes(authorID, 10) {
			writeRow(fmt.Sprint(i+1), e.EpisodeTitle, e.SeriesTitle, fmt.Sprint(e.ViewCount))
		}
	}

	w.Flush()
	if err := w.Error(); err != nil {
		helper.InternalError(c, "Laporan gagal disiapkan. Coba lagi nanti.")
		return
	}

	filename := "analitik-" + time.Now().Format("2006-01-02") + ".csv"
	key := fmt.Sprintf("exports/%d-%s-%s", authorID, time.Now().Format("20060102-150405"), filename)
	if err := h.storage.Put(c.Request.Context(), key, buf.Bytes(), "text/csv"); err != nil {
		helper.InternalError(c, "Laporan gagal diunggah. Coba lagi nanti.")
		return
	}

	helper.OK(c, "Analytics exported", gin.H{
		"download_url": h.storage.PublicURL(key),
		"filename":     filename,
	})
}

// AuthorProStatus mengembalikan status langganan Author Pro, daftar paket harga
// tunai (Rupiah, termasuk Lifetime), serta instruksi QRIS manual Admin.
func (h *DashboardController) AuthorProStatus(c *gin.Context) {
	authorID := uint64(middleware.GetUserID(c))
	isPro, until, daysLeft := h.authorProMeta(authorID)
	uniqueCode := int((authorID*7+uint64(time.Now().YearDay()))%899 + 100)

	locale := helper.RequestLocale(c)
	rawPkgs := platformsettings.Current().AuthorProPackages
	pkgs := make([]platformsettings.AuthorProPackage, len(rawPkgs))
	copy(pkgs, rawPkgs)
	if locale != "" {
		for i := range pkgs {
			pkgs[i].Name = l10n.TranslateMessage(locale, pkgs[i].Name)
			pkgs[i].Badge = l10n.TranslateMessage(locale, pkgs[i].Badge)
		}
	}

	var pendingOrder *gin.H
	if h.db != nil {
		var topup models.TopUp
		if err := h.db.Where("user_id = ? AND midtrans_order_id LIKE 'PRO-%' AND status = 'pending'", authorID).
			Order("created_at DESC, id DESC").First(&topup).Error; err == nil && topup.ID > 0 {
			pendingOrder = &gin.H{
				"order_id":      topup.MidtransOrderID,
				"duration_days": topup.CoinsRequested,
				"amount_idr":    topup.AmountIDR,
				"proof_url":     topup.PaymentURL,
				"status":        topup.Status,
				"created_at":    topup.CreatedAt,
				"expires_at":    models.ManualQRISExpiresAt(topup.CreatedAt),
				"server_time":   time.Now().UTC(),
			}
		}
	}

	qrisInstruction := l10n.TranslateMessage(locale, "Scan QRIS Dinamis melalui m-Banking atau e-Wallet (nominal harga paket otomatis muncul saat di-scan), lalu unggah foto bukti transfer di aplikasi untuk diverifikasi admin.")

	helper.OK(c, "Author Pro status fetched", gin.H{
		"is_author_pro":    isPro,
		"author_pro_until": until,
		"days_left":        daysLeft,
		"is_lifetime":      daysLeft > 3650,
		"unique_code":      uniqueCode,
		"packages":         pkgs,
		"pending_order":    pendingOrder,
		"qris_info": gin.H{
			"merchant_name": "himstore",
			"nmid":          "ID1026562324149",
			"instruction":   qrisInstruction,
		},
	})
}

// SubscribeAuthorPro mencatat pengajuan langganan Author Pro via QRIS ke dalam
// antrean trx_top_ups agar Admin dapat melihat bukti transfer dan menyetujui
// langsung dari halaman Keuangan (/dashboard/finance).
func (h *DashboardController) SubscribeAuthorPro(c *gin.Context) {
	authorID := uint64(middleware.GetUserID(c))
	var req struct {
		PackageID   string `json:"package_id"`
		PaymentNote string `json:"payment_note"`
		ProofURL    string `json:"proof_url"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if strings.TrimSpace(req.ProofURL) != "" {
		helper.UnprocessableEntity(c, gin.H{"proof_url": "Buat pesanan terlebih dahulu, lalu unggah screenshot bukti pembayaran melalui pesanan tersebut."})
		return
	}

	pkgs := platformsettings.Current().AuthorProPackages
	var selected *platformsettings.AuthorProPackage
	for i := range pkgs {
		if pkgs[i].ID == strings.TrimSpace(req.PackageID) {
			selected = &pkgs[i]
			break
		}
	}
	if selected == nil {
		helper.BadRequest(c, "Paket Author Pro tidak valid. Pilih paket yang tersedia.", nil)
		return
	}
	note := strings.TrimSpace(req.PaymentNote)
	if note == "" {
		note = "Konfirmasi QRIS Author Pro"
	}

	basePrice := selected.PriceIDR
	refCode := fmt.Sprintf("PRO-%d-%dd-%d", authorID, selected.DurationDays, time.Now().Unix())
	proofURL := ""

	if h.db == nil {
		helper.ServiceUnavailable(c, "Pemesanan Author Pro belum tersedia. Coba lagi nanti.")
		return
	}
	topup := models.TopUp{
		UserID:          authorID,
		CoinsRequested:  selected.DurationDays,
		AmountIDR:       float64(basePrice),
		MidtransOrderID: refCode,
		PaymentURL:      &proofURL,
		Status:          "pending",
		CreatedAt:       time.Now().UTC().Truncate(time.Microsecond),
	}
	if err := h.db.Create(&topup).Error; err != nil {
		helper.InternalError(c, "Pesanan Author Pro gagal dibuat. Jangan melakukan pembayaran; coba lagi nanti.")
		return
	}

	locale := helper.RequestLocale(c)
	packageName := selected.Name
	paymentNote := note
	if locale != "" {
		packageName = l10n.TranslateMessage(locale, packageName)
		paymentNote = l10n.TranslateMessage(locale, paymentNote)
	}

	helper.Created(c, "Pengajuan Author Pro berhasil dibuat. Silakan unggah foto bukti transfer di aplikasi untuk diverifikasi admin.", gin.H{
		"order_id":           refCode,
		"reference_code":     refCode,
		"package_id":         selected.ID,
		"package_name":       packageName,
		"duration_days":      selected.DurationDays,
		"is_lifetime":        selected.IsLifetime || selected.DurationDays >= 3650,
		"base_price_idr":     basePrice,
		"total_transfer_idr": basePrice,
		"qris_merchant":      "himstore",
		"qris_nmid":          "ID1026562324149",
		"payment_note":       paymentNote,
		"proof_url":          proofURL,
		"status":             "pending_verification",
		"created_at":         topup.CreatedAt,
		"expires_at":         models.ManualQRISExpiresAt(topup.CreatedAt),
		"server_time":        time.Now().UTC(),
	})
}
