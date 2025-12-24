package middleware

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/redis/go-redis/v9"
	"github.com/ulule/limiter/v3"
	"github.com/ulule/limiter/v3/drivers/store/memory"

	"aureader/backend/config"
	"aureader/backend/helper"
)

// limitedEngine meniru bentuk produksi: satu bucket dipasang pada sekelompok
// rute, dan "user_id" diisi lewat middleware palsu seperti middleware.Auth.
func limitedEngine(b Bucket, userID uint, routes ...string) *gin.Engine {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	_ = r.SetTrustedProxies(nil)
	if userID > 0 {
		r.Use(func(c *gin.Context) { c.Set("user_id", userID); c.Next() })
	}
	for _, p := range routes {
		r.GET(p, Limit(b), func(c *gin.Context) { c.String(http.StatusOK, "ok") })
	}
	return r
}

func hit(r *gin.Engine, ip, path string) int {
	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, path, nil)
	req.RemoteAddr = ip + ":40000"
	r.ServeHTTP(w, req)
	return w.Code
}

func hitWithBody(r *gin.Engine, ip, path string) (int, string, http.Header) {
	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, path, nil)
	req.RemoteAddr = ip + ":40000"
	r.ServeHTTP(w, req)
	return w.Code, w.Body.String(), w.Header()
}

func TestBucketsAreIndependent(t *testing.T) {
	InitRateLimits(nil, 5, "M")
	ip := "203.0.113.11"

	api := limitedEngine(BucketAPI, 0, "/x")
	for i := 0; i < 5; i++ {
		if c := hit(api, ip, "/x"); c != http.StatusOK {
			t.Fatalf("request API %d = %d, ingin 200", i+1, c)
		}
	}
	if c := hit(api, ip, "/x"); c != http.StatusTooManyRequests {
		t.Fatalf("API lewat kuota harus 429, dapat %d", c)
	}

	// Inilah bug yang diperbaiki: dulu seluruh engine memakai satu limiter
	// global, jadi reader yang membuka episode panjang kehabisan kuota JSON di
	// tengah baca. Keranjang image tetap penuh meski API sudah habis.
	img := limitedEngine(BucketImage, 0, "/x")
	for i := 0; i < 30; i++ {
		if c := hit(img, ip, "/x"); c != http.StatusOK {
			t.Fatalf("permintaan gambar ke-%d dapat %d: kuota gambar tidak boleh ikut habis oleh traffic API", i+1, c)
		}
	}
}

func TestSameBucketSharesOneCounterAcrossRoutes(t *testing.T) {
	InitRateLimits(nil, 3, "M")
	ip := "203.0.113.12"
	// Satu bucket dipakai dua rute, seperti /api/v1 yang dipasang sekali di group.
	r := limitedEngine(BucketAPI, 0, "/a", "/b")

	if c := hit(r, ip, "/a"); c != 200 {
		t.Fatalf("/a#1 = %d", c)
	}
	if c := hit(r, ip, "/b"); c != 200 {
		t.Fatalf("/b#1 = %d", c)
	}
	if c := hit(r, ip, "/a"); c != 200 {
		t.Fatalf("/a#2 = %d", c)
	}
	// Kuota 3 sudah terpakai lintas rute. Bila tiap rute punya store sendiri
	// (bug lama), request ke-4 ini lolos.
	if c := hit(r, ip, "/b"); c != http.StatusTooManyRequests {
		t.Errorf("request ke-4 lintas rute harus 429, dapat %d - berarti tiap rute membuat limiter sendiri", c)
	}
}

func TestQuotaIsPerUserNotPerSharedIP(t *testing.T) {
	InitRateLimits(nil, 3, "M")
	ip := "203.0.113.13"

	authed := func(id uint) *gin.Engine { return limitedEngine(BucketAPI, id, "/x") }
	userA, userB := authed(701), authed(702)

	for i := 0; i < 3; i++ {
		if c := hit(userA, ip, "/x"); c != 200 {
			t.Fatalf("user 701 request %d = %d", i, c)
		}
	}
	if c := hit(userA, ip, "/x"); c != http.StatusTooManyRequests {
		t.Errorf("user 701 lewat kuota harus 429, dapat %d", c)
	}
	// User lain di IP yang sama (kos/kantor) tidak ikut terhukum.
	for i := 0; i < 3; i++ {
		if c := hit(userB, ip, "/x"); c != 200 {
			t.Errorf("user 702 request %d = %d: kuota tidak boleh ditanggung bersama per IP", i, c)
		}
	}
}

func TestAnonymousVisitorsShareTheIPKey(t *testing.T) {
	InitRateLimits(nil, 2, "M")
	ip := "203.0.113.14"
	r := limitedEngine(BucketAPI, 0, "/x")

	want := []int{200, 200, http.StatusTooManyRequests}
	for i, exp := range want {
		if c := hit(r, ip, "/x"); c != exp {
			t.Errorf("anonim request %d = %d, ingin %d", i+1, c, exp)
		}
	}
}

func TestSubjectKeyIgnoresRotatingUnverifiedAuthorization(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	if err := r.SetTrustedProxies(nil); err != nil {
		t.Fatal(err)
	}
	r.GET("/key", func(c *gin.Context) {
		c.String(http.StatusOK, keyForBucket(BucketAPI)(c))
	})

	for _, auth := range []string{
		"",
		"Bearer junk-token-0000000000000001",
		"Bearer junk-token-0000000000000002",
		"Bearer short",
		"Basic arbitrary-credentials",
	} {
		req := httptest.NewRequest(http.MethodGet, "/key", nil)
		req.RemoteAddr = "203.0.113.40:40000"
		req.Header.Set("Authorization", auth)
		req.Header.Set("X-Forwarded-For", "198.51.100.99")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if got, want := w.Body.String(), "api:203.0.113.40"; got != want {
			t.Errorf("Authorization %q: key = %q, want %q", auth, got, want)
		}
	}
}

func TestSubjectKeyKeepsVerifiedUserIdentity(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	if err := r.SetTrustedProxies(nil); err != nil {
		t.Fatal(err)
	}
	// Model the context set by successful Auth/OptionalAuth, not the raw header.
	r.Use(func(c *gin.Context) { c.Set("user_id", uint(701)); c.Next() })
	r.GET("/key", func(c *gin.Context) {
		c.String(http.StatusOK, keyForBucket(BucketAPI)(c))
	})
	for i, auth := range []string{"", "Bearer junk-token-0000000000000001", "Bearer junk-token-0000000000000002"} {
		req := httptest.NewRequest(http.MethodGet, "/key", nil)
		req.RemoteAddr = fmt.Sprintf("203.0.113.%d:40000", 40+i)
		req.Header.Set("Authorization", auth)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if got := w.Body.String(); got != "api:u701" {
			t.Errorf("Authorization %q: verified user key = %q, want api:u701", auth, got)
		}
	}

	// Also verify signed Bearer JWT resolves user key even before Auth middleware runs (e.g. group limiter on /api/v1).
	prevApp := config.App
	config.App = &config.Config{JWTSecret: "test-rate-limiter-jwt-secret-key", JWTAccessExpMinutes: 15}
	defer func() { config.App = prevApp }()
	rPreAuth := gin.New()
	_ = rPreAuth.SetTrustedProxies(nil)
	rPreAuth.GET("/key", func(c *gin.Context) {
		c.String(http.StatusOK, keyForBucket(BucketAPI)(c))
	})
	tok, err := helper.GenerateAccessToken(888, "reader")
	if err != nil {
		t.Fatalf("GenerateAccessToken: %v", err)
	}
	reqJWT := httptest.NewRequest(http.MethodGet, "/key", nil)
	reqJWT.RemoteAddr = "172.18.0.5:40000"
	reqJWT.Header.Set("Authorization", "Bearer "+tok)
	wJWT := httptest.NewRecorder()
	rPreAuth.ServeHTTP(wJWT, reqJWT)
	if got := wJWT.Body.String(); got != "api:u888" {
		t.Errorf("signed Bearer token before Auth middleware: key = %q, want api:u888", got)
	}
}

func TestRotatingJunkBearerCannotBypassAnonymousQuota(t *testing.T) {
	// Isolate the memory store and restore shared limiter state after the test.
	limiterMu.Lock()
	oldStore, oldHandlers := limiterStore, limiterHandlers
	oldCount, oldPeriod := limiterAPICount, limiterPeriod
	limiterStore = memory.NewStore()
	limiterHandlers = map[Bucket]gin.HandlerFunc{}
	limiterAPICount, limiterPeriod = 2, "M"
	limiterMu.Unlock()
	t.Cleanup(func() {
		limiterMu.Lock()
		defer limiterMu.Unlock()
		limiterStore, limiterHandlers = oldStore, oldHandlers
		limiterAPICount, limiterPeriod = oldCount, oldPeriod
	})

	r := limitedEngine(BucketAPI, 0, "/x")
	for i, want := range []int{http.StatusOK, http.StatusOK, http.StatusTooManyRequests} {
		req := httptest.NewRequest(http.MethodGet, "/x", nil)
		req.RemoteAddr = "203.0.113.41:40000"
		req.Header.Set("Authorization", fmt.Sprintf("Bearer junk-token-%016d", i))
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != want {
			t.Errorf("rotating junk request %d: status = %d, want %d", i+1, w.Code, want)
		}
	}
}

func TestTooManyRequestsResponseBody(t *testing.T) {
	InitRateLimits(nil, 1, "M")
	ip := "203.0.113.15"
	r := limitedEngine(BucketAPI, 0, "/x")

	hit(r, ip, "/x")
	code, body, header := hitWithBody(r, ip, "/x")
	if code != http.StatusTooManyRequests {
		t.Fatalf("status = %d", code)
	}
	if !strings.Contains(body, "Terlalu banyak permintaan") {
		t.Errorf("pesan harus berbahasa Indonesia untuk reader, dapat: %s", body)
	}
	if !strings.Contains(body, "retry_after_seconds") {
		t.Errorf("429 wajib menyebut lama tunggu supaya klien mundur teratur: %s", body)
	}
	ra := header.Get("Retry-After")
	if ra == "" {
		t.Fatal("header Retry-After wajib ada di 429")
	}
	if n, err := strconv.Atoi(ra); err != nil || n <= 0 {
		t.Errorf("Retry-After = %q, ingin angka detik", ra)
	}
}

func TestRateLimitHeadersAlwaysPresent(t *testing.T) {
	InitRateLimits(nil, 30, "M")
	ip := "203.0.113.16"
	r := limitedEngine(BucketAPI, 0, "/x")

	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/x", nil)
	req.RemoteAddr = ip + ":40000"
	r.ServeHTTP(w, req)

	// Header ini yang dipakai klien untuk tahu sisa kuota; tanpa mereka buta.
	if w.Header().Get("X-RateLimit-Limit") == "" {
		t.Errorf("X-RateLimit-Limit hilang; header = %v", w.Header())
	}
	if w.Header().Get("X-RateLimit-Remaining") == "" {
		t.Error("X-RateLimit-Remaining hilang")
	}
}

func TestConfiguredPeriodAndCountReachTheBucket(t *testing.T) {
	defer InitRateLimits(nil, 240, "M")

	InitRateLimits(nil, 42, "H")
	if got := countFor(BucketAPI); got != 42 {
		t.Errorf("RATE_LIMIT_REQUESTS tidak terpakai: countFor = %d", got)
	}
	if got := PeriodFor(BucketAPI); got != "H" {
		t.Errorf("RATE_LIMIT_PERIOD tidak terpakai: PeriodFor = %q", got)
	}
	if got := retryAfterSeconds(BucketAPI); got != 3600 {
		t.Errorf("Retry-After untuk jendela jam = %d, ingin 3600", got)
	}
	// Keranjang lain tidak ikut diubah env - angkanya tetap konstanta program.
	if got := countFor(BucketImage); got <= countFor(BucketAPI) {
		t.Errorf("BucketImage (%d) harus tetap jauh lebih besar dari API (%d)", got, countFor(BucketAPI))
	}
	if got := retryAfterSeconds(BucketAuth); got != 60 {
		t.Errorf("keranjang lain seharusnya tetap per menit, Retry-After = %d", got)
	}

	InitRateLimits(nil, 8, "s")
	if PeriodFor(BucketAPI) != "S" {
		t.Error("periode kecil harus dinormalisasi ke S")
	}
	if got := retryAfterSeconds(BucketAPI); got != 1 {
		t.Errorf("Retry-After jendela detik = %d, ingin 1", got)
	}

	InitRateLimits(nil, 0, "bogus")
	if got := countFor(BucketAPI); got == 0 {
		t.Error("nilai env rusak tidak boleh membuat kuota jadi 0 (semua request kena 429)")
	}
	if p := PeriodFor(BucketAPI); p != "M" && p != "S" && p != "H" {
		t.Errorf("periode tak dikenal tembus ke limiter: %q", p)
	}
}

func TestUnreachableRedisFallsBackToMemoryInsteadOfDying(t *testing.T) {
	// Redis yang tidak terjangkau saat boot tidak boleh membuat seluruh API 500.
	// Store redis memuat script Lua-nya ketika dibuat, jadi kegagalan terlihat
	// di InitRateLimits dan kita jatuh ke store in-memory.
	rdb := redis.NewClient(&redis.Options{
		Addr:        "127.0.0.1:6399",
		DialTimeout: 200 * time.Millisecond,
		MaxRetries:  -1,
	})
	defer func() { _ = rdb.Close() }()

	InitRateLimits(rdb, 3, "M")
	if limiterStore == nil {
		t.Fatal("store tidak boleh nil")
	}
	if got := fmt.Sprintf("%T", limiterStore); !strings.Contains(got, "memory") {
		t.Errorf("store = %s, ingin fallback ke memory ketika redis gagal", got)
	}

	// Rate limit tetap bekerja setelah fallback.
	ip := "203.0.113.17"
	r := limitedEngine(BucketAPI, 0, "/x")
	for i := 0; i < 3; i++ {
		if c := hit(r, ip, "/x"); c != http.StatusOK {
			t.Fatalf("request %d = %d, ingin 200", i+1, c)
		}
	}
	if c := hit(r, ip, "/x"); c != http.StatusTooManyRequests {
		t.Errorf("setelah fallback quota tetap berlaku, request ke-4 = %d, ingin 429", c)
	}
}

// failingStore mensimulasikan Redis yang mati di tengah sesi: setiap operasi
// mengembalikan error. Ini dipakai untuk membuktikan perilaku fail-open.
type failingStore struct{}

func (failingStore) Get(context.Context, string, limiter.Rate) (limiter.Context, error) {
	return limiter.Context{}, errors.New("redis connection reset")
}
func (failingStore) Peek(context.Context, string, limiter.Rate) (limiter.Context, error) {
	return limiter.Context{}, errors.New("redis connection reset")
}
func (failingStore) Reset(context.Context, string, limiter.Rate) (limiter.Context, error) {
	return limiter.Context{}, errors.New("redis connection reset")
}
func (failingStore) Increment(context.Context, string, int64, limiter.Rate) (limiter.Context, error) {
	return limiter.Context{}, errors.New("redis connection reset")
}

func TestStoreErrorFailsOpenNotClosed(t *testing.T) {
	defer func() {
		// InitRateLimits dengan rdb=nil sengaja tidak mengganti store, jadi
		// pulihkan store memory di sini supaya test berikutnya tidak mewarisi
		// store yang selalu error.
		limiterMu.Lock()
		limiterStore = memory.NewStore()
		limiterMu.Unlock()
		InitRateLimits(nil, 240, "M")
	}()

	InitRateLimits(nil, 5, "M")
	limiterMu.Lock()
	limiterStore = failingStore{}
	limiterHandlers = map[Bucket]gin.HandlerFunc{}
	limiterMu.Unlock()

	ip := "203.0.113.20"
	r := limitedEngine(BucketTrack, 0, "/x")
	for i := 0; i < 5; i++ {
		if c := hit(r, ip, "/x"); c != http.StatusOK {
			t.Fatalf("request %d = %d: store yang sedang bermasalah tidak boleh menghentikan reader yang sedang membaca (fail-open)", i+1, c)
		}
	}
}

func TestUnknownBucketFallsBackWithoutPanic(t *testing.T) {
	InitRateLimits(nil, 60, "M")
	ip := "203.0.113.18"
	r := limitedEngine(Bucket("tidak-ada"), 0, "/y")
	if c := hit(r, ip, "/y"); c != http.StatusOK {
		t.Errorf("bucket tidak dikenal harus tetap melayani (fallback kuota API), dapat %d", c)
	}
}

func TestInitClearsHandlerCacheSoNewConfigApplies(t *testing.T) {
	InitRateLimits(nil, 5, "M")
	_ = Limit(BucketTrack)
	if len(limiterHandlers) == 0 {
		t.Fatal("handler harus di-cache setelah dipakai pertama kali")
	}
	InitRateLimits(nil, 90, "M")
	if len(limiterHandlers) != 0 {
		t.Error("ganti konfigurasi harus membuang handler lama: handler lama memegang limiter dengan kuota lama")
	}
	if got := countFor(BucketAPI); got != 90 {
		t.Errorf("kuota API = %d, ingin 90", got)
	}
}

func TestHealthAndWebsocketAreNotThrottled(t *testing.T) {
	// /health dipanggil load balancer tiap beberapa detik dan /ws adalah koneksi
	// panjang; keduanya tidak boleh berada di belakang limiter per-IP.
	InitRateLimits(nil, 2, "M")
	ip := "203.0.113.19"
	gin.SetMode(gin.TestMode)
	r := gin.New()
	_ = r.SetTrustedProxies(nil)
	r.GET("/health", func(c *gin.Context) { c.String(http.StatusOK, "ok") })
	r.GET("/ws", func(c *gin.Context) { c.String(http.StatusOK, "ok") })
	r.GET("/api/v1/x", Limit(BucketAPI), func(c *gin.Context) { c.String(http.StatusOK, "ok") })

	for i := 0; i < 10; i++ {
		if c := hit(r, ip, "/health"); c != 200 {
			t.Fatalf("/health ke-%d = %d: health check tidak boleh kena rate limit", i+1, c)
		}
		if c := hit(r, ip, "/ws"); c != 200 {
			t.Fatalf("/ws = %d: upgrade websocket tidak boleh dipotong limiter", c)
		}
	}
	// ...sementara API tetap terbatas.
	for i := 0; i < 2; i++ {
		if c := hit(r, ip, "/api/v1/x"); c != 200 {
			t.Fatalf("api %d = %d", i, c)
		}
	}
	if c := hit(r, ip, "/api/v1/x"); c != http.StatusTooManyRequests {
		t.Errorf("API lewat kuota harus 429, dapat %d", c)
	}
}
