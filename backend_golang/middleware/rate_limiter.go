package middleware

import (
	"fmt"
	"log"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"

	"aureader/backend/helper"

	"github.com/gin-gonic/gin"
	"github.com/redis/go-redis/v9"
	"github.com/ulule/limiter/v3"
	ginlimiter "github.com/ulule/limiter/v3/drivers/middleware/gin"
	"github.com/ulule/limiter/v3/drivers/store/memory"
	redisstore "github.com/ulule/limiter/v3/drivers/store/redis"
)

// Bucket adalah satu keranjang rate limit. Dulu seluruh engine dibungkus satu
// limiter global (60 request/menit per IP), akibatnya reader yang membuka
// episode 30 halaman - tiap halaman adalah request /images - kehabisan kuota
// sebelum halaman ke-20 dan dapat 429 di tengah baca. Sekarang setiap kelas
// traffic punya keranjang sendiri.
type Bucket string

const (
	// BucketAPI: panggilan JSON reader/author yang sudah login.
	BucketAPI Bucket = "api"
	// BucketAuth: login/register/refresh - sensitif, tapi cukup longgar untuk
	// retry manusiawi (salah password lalu benar).
	BucketAuth Bucket = "auth"
	// BucketUpload: unggah aset episode; tiap request mahal (kompresi/ffmpeg).
	BucketUpload Bucket = "upload"
	// BucketWebhook: notifikasi Midtrans; memblokir ini = order user gagal.
	BucketWebhook Bucket = "webhook"
	// BucketImage: halaman komik + musik lewat proxy. Sengaja paling besar.
	BucketImage Bucket = "image"
	// BucketAdmin: dashboard admin (query berat, tapi pemakainya sedikit).
	BucketAdmin Bucket = "admin"
	// BucketTrack: analitik best-effort dari klien.
	BucketTrack Bucket = "track"
	// BucketWrite: mutasi sosial/konten (komentar, like, follow, bookmark, report) - anti spam bot.
	BucketWrite Bucket = "write"
	// BucketFinancial: transaksi koin/uang (unlock, tip, topup, withdrawal, pro) - anti drain/race bot.
	BucketFinancial Bucket = "financial"
	// BucketPasscode: tebak PIN episode AU modern - anti brute-force.
	BucketPasscode Bucket = "passcode"
	// BucketSearch: kueri pencarian & sugesti - anti scraping / LIKE ILIKE DoS.
	BucketSearch Bucket = "search"
)

// perMinute adalah kuota default tiap keranjang (request per menit per key).
var perMinute = map[Bucket]int{
	BucketAPI:       600,
	BucketAuth:      10,
	BucketUpload:    60,
	BucketWebhook:   120,
	BucketImage:     1200,
	BucketAdmin:     300,
	BucketTrack:     600,
	BucketWrite:     30,
	BucketFinancial: 10,
	BucketPasscode:  5,
	BucketSearch:    45,
}

// period default "M" (menit). RATE_LIMIT_PERIOD boleh mengubah ini untuk
// keranjang API, keranjang lain tetap per menit.
var (
	limiterMu       sync.Mutex
	limiterStore    limiter.Store = memory.NewStore()
	limiterPeriod   string        = "M"
	limiterHandlers               = map[Bucket]gin.HandlerFunc{}
	limiterAPICount               = perMinute[BucketAPI]
)

// InitRateLimits mengganti store in-memory dengan Redis bila tersedia, sehingga
// batas ikut tersebar ke semua instance (dengan memory store, dua pod saling
// tidak tahu dan user bisa dapat 2x kuota).
//
// apiRequests/period datang dari config (RATE_LIMIT_REQUESTS / RATE_LIMIT_PERIOD)
// dan hanya mengatur keranjang API; keranjang lain memakai konstanta di atas.
func InitRateLimits(rdb *redis.Client, apiRequests int, period string) {
	limiterMu.Lock()
	defer limiterMu.Unlock()

	if apiRequests > 0 {
		limiterAPICount = apiRequests
	}
	if v := os.Getenv("RATE_LIMIT_AUTH"); v != "" {
		if n, err := strconv.Atoi(v); err == nil && n > 0 {
			perMinute[BucketAuth] = n
		}
	}
	if p := normalizePeriod(period); p != "" {
		limiterPeriod = p
	}

	if rdb != nil {
		store, err := redisstore.NewStore(rdb)
		if err != nil {
			log.Printf("[RATELIMIT] redis store gagal (%v), kembali ke store in-memory", err)
			limiterStore = memory.NewStore()
		} else {
			limiterStore = store
			log.Printf("[RATELIMIT] store: redis")
		}
	}

	// Store berubah → handler lama pakai instance limiter yang lama.
	limiterHandlers = map[Bucket]gin.HandlerFunc{}
	ResetPenaltyBox()
}

func normalizePeriod(period string) string {
	switch p := strings.ToUpper(strings.TrimSpace(period)); p {
	case "S", "M", "H":
		return p
	default:
		return ""
	}
}

// countForLocked / periodLocked adalah versi tanpa lock. limiterMu adalah mutex
// biasa (bukan reentrant), jadi Limit() - yang sudah memegang lock - wajib
// memakai versi ini. Versi ber-lock dipakai oleh test dan diagnostik.
func countForLocked(b Bucket) int {
	if b == BucketAPI && limiterAPICount > 0 {
		return limiterAPICount
	}
	if n, ok := perMinute[b]; ok {
		return n
	}
	return perMinute[BucketAPI]
}

func periodLocked(b Bucket) string {
	if b == BucketAPI {
		return limiterPeriod
	}
	return "M"
}

// countFor membaca kuota aktif satu keranjang. Dipakai juga oleh test dan
// endpoint diagnostik supaya angkanya tidak dobel di kepala programmer.
func countFor(b Bucket) int {
	limiterMu.Lock()
	defer limiterMu.Unlock()
	return countForLocked(b)
}

// PeriodFor memberi periode efektif satu keranjang (API ikut env, lain "M").
func PeriodFor(b Bucket) string {
	limiterMu.Lock()
	defer limiterMu.Unlock()
	return periodLocked(b)
}

// retryAfterSeconds memberi lamanya jendela satu keranjang, dipakai sebagai
// nilai Retry-After. Ini worst case: kuota reset di ujung jendela, jadi klien
// yang menunggu selama ini pasti lolos.
func retryAfterSeconds(b Bucket) int {
	switch PeriodFor(b) {
	case "S":
		return 1
	case "H":
		return 3600
	default:
		return 60
	}
}

// Limit mengembalikan middleware untuk satu keranjang. Instance-nya dibuat
// sekali per bucket lalu dipakai bersama: membuat store baru tiap panggilan
// akan membuat setiap rute punya penghitung sendiri, dan batasnya jadi fiksi.
func Limit(b Bucket) gin.HandlerFunc {
	limiterMu.Lock()
	defer limiterMu.Unlock()

	if mw, ok := limiterHandlers[b]; ok {
		return mw
	}

	rate, err := limiter.NewRateFromFormatted(strconv.Itoa(countForLocked(b)) + "-" + periodLocked(b))
	if err != nil {
		// Jangan panic karena salah ketik env: lebih baik keranjang ini tidak
		// membatasi apa pun daripada seluruh API mati saat boot.
		log.Printf("[RATELIMIT] format tidak valid untuk bucket %s: %v (limiter diabaikan)", b, err)
		mw := func(c *gin.Context) { c.Next() }
		limiterHandlers[b] = mw
		return mw
	}

	instance := limiter.New(limiterStore, rate)
	fallback := newLocalRateFallback()
	reject := func(c *gin.Context) {
		if b == BucketAuth || b == BucketPasscode || b == BucketFinancial || b == BucketWrite {
			RecordStrike(c.ClientIP())
		}
		helper.TooManyRequests(c, retryAfterSeconds(b))
		c.Abort()
	}
	mw := ginlimiter.NewMiddleware(
		instance,
		ginlimiter.WithKeyGetter(keyForBucket(b)),
		ginlimiter.WithLimitReachedHandler(reject),
		ginlimiter.WithErrorHandler(func(c *gin.Context, err error) {
			switch b {
			case BucketAuth, BucketPasscode, BucketFinancial, BucketWrite, BucketAdmin, BucketUpload:
				if !fallback.allow(subjectKey(c), rate, time.Now()) {
					reject(c)
					return
				}
			}
			c.Next()
		}),
	)
	limiterHandlers[b] = mw
	return mw
}

type localRateWindow struct {
	count int64
	until time.Time
}

type localRateFallback struct {
	mu      sync.Mutex
	windows map[string]localRateWindow
	sweepAt time.Time
}

func newLocalRateFallback() *localRateFallback {
	return &localRateFallback{windows: make(map[string]localRateWindow)}
}

func (f *localRateFallback) allow(key string, rate limiter.Rate, now time.Time) bool {
	f.mu.Lock()
	defer f.mu.Unlock()
	if !now.Before(f.sweepAt) {
		for key, window := range f.windows {
			if !now.Before(window.until) {
				delete(f.windows, key)
			}
		}
		f.sweepAt = now.Add(time.Second)
	}
	window, exists := f.windows[key]
	if !exists && len(f.windows) >= 8192 {
		return false
	}
	if !now.Before(window.until) {
		window = localRateWindow{until: now.Add(rate.Period)}
	}
	if window.count >= rate.Limit {
		return false
	}
	window.count++
	f.windows[key] = window
	return true
}

// keyForBucket memastikan tiap keranjang punya kunci sendiri, dan memakai ID
// user bila request sudah terautentikasi. Satu IP kos/kantor yang dipakai 30
// orang tidak boleh menghabiskan kuota reader lain.
func keyForBucket(b Bucket) ginlimiter.KeyGetter {
	return func(c *gin.Context) string {
		return string(b) + ":" + subjectKey(c)
	}
}

func subjectKey(c *gin.Context) string {
	if id := GetUserID(c); id > 0 {
		return fmt.Sprintf("u%d", id)
	}
	if auth := c.GetHeader("Authorization"); strings.HasPrefix(auth, "Bearer ") {
		tokenStr := strings.TrimSpace(strings.TrimPrefix(auth, "Bearer "))
		if tokenStr != "" {
			if claims, err := helper.ParseToken(tokenStr); err == nil && claims != nil && claims.Type == helper.AccessToken && claims.UserID > 0 {
				return fmt.Sprintf("u%d", claims.UserID)
			}
		}
	}
	// Unverified headers must not create new buckets; only authenticated context
	// or the client IP resolved by Gin's trusted-proxy policy identifies a subject.
	return c.ClientIP()
}

// ConcurrencyThrottle membatasi jumlah request aktif (in-flight) secara simultan
// menggunakan semaphore channel non-blocking. Mencegah lonjakan trafik ekstrem
// (mis. 100.000 request serentak atau kompresi gambar masif) menghabiskan RAM
// (OOM) atau koneksi database (load shedding anti-crash).
func ConcurrencyThrottle(maxConcurrent int) gin.HandlerFunc {
	if maxConcurrent <= 0 {
		maxConcurrent = 1024
	}
	sem := make(chan struct{}, maxConcurrent)
	return func(c *gin.Context) {
		select {
		case sem <- struct{}{}:
			defer func() { <-sem }()
			c.Next()
		default:
			helper.TooManyRequests(c, 2)
			c.Abort()
		}
	}
}

// Yang tidak ada lagi: RateLimit(), StrictRateLimit(), DefaultRateLimit(),
// UploadRateLimit(), WebhookRateLimit(), Throttle(). Fungsi-fungsi itu dibuat
// tapi tidak pernah dipakai (atau dipakai di root), dan masing-masing panggilan
// membuat store baru sehingga kuotanya tidak pernah benar-benar terhitung.
// Satu-satunya pintu sekarang adalah Limit(bucket).
