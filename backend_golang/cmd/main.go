package main

import (
	"context"
	"log"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"aureader/backend/config"
	adminCtrl "aureader/backend/controllers/admin"
	authorCtrl "aureader/backend/controllers/author"
	gamCtrl "aureader/backend/controllers/gamification"
	readerCtrl "aureader/backend/controllers/reader"
	sharedCtrl "aureader/backend/controllers/shared"
	"aureader/backend/internal/database"
	internalRedis "aureader/backend/internal/redis"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
	"aureader/backend/routes"
	"aureader/backend/services"
	"aureader/backend/ws"

	"github.com/gin-contrib/cors"
	"github.com/gin-gonic/gin"
)

func main() {
	cfg := config.Load()

	db := database.Connect(cfg)
	rdb := internalRedis.Connect(cfg)
	defer rdb.Close()

	// Create/sync tables and indexes.
	if err := db.AutoMigrate(&models.AuditLog{}); err != nil {
		log.Printf("[DB] AutoMigrate AuditLog warning: %v", err)
	}
	if err := db.AutoMigrate(&models.User{}, &models.Series{}, &models.Episode{}); err != nil {
		log.Printf("[DB] AutoMigrate indexes warning: %v", err)
	}
	// Tabel/kolom yang ditambahkan setelah migrasi bernomor terakhir; AutoMigrate
	// menambah kolom yang belum ada tanpa menyentuh data lama.
	if err := db.AutoMigrate(&models.Collection{}, &models.CollectionSeries{}, &models.Withdrawal{}, &models.UserBadge{}, &models.DeviceToken{}, &models.SocialAccount{}); err != nil {
		log.Printf("[DB] AutoMigrate collections/withdrawals/badges/device_tokens/social_accounts warning: %v", err)
	}
	database.EnsureIndexes(db)

	// Platform settings dipakai jalur uang (withdrawal/unlock/tip); muat sekali
	// di awal supaya permintaan pertama tidak memakai default yang salah.
	log.Printf("[SETTINGS] %s", platformsettings.Init(db))

	// ── Repositories ──────────────────────────────────────────────────────────
	userRepo := repositories.NewUserRepository(db)
	seriesRepo := repositories.NewSeriesRepository(db)
	episodeRepo := repositories.NewEpisodeRepository(db)
	socialRepo := repositories.NewSocialRepository(db)
	txRepo := repositories.NewTransactionRepository(db)
	trackRepo := repositories.NewTrackingRepository(db)
	gamRepo := repositories.NewGamificationRepository(db)
	notifRepo := repositories.NewNotificationRepository(db)
	deviceTokenRepo := repositories.NewDeviceTokenRepository(db)
	unlockRepo := repositories.NewEpisodeUnlockRepository(db)

	// ── Services ──────────────────────────────────────────────────────────────
	// Notification dibangun lebih dulu dari service lain: episode, XP, misi,
	// aktivitas, dan unlock semuanya memakainya sebagai produser. PushSender
	// otomatis menggunakan FCMPushSender ketika kredensial Firebase (altverse-b07f9)
	// tersedia, atau fallback ke NoopPushSender.
	pushSender := services.NewPushSenderFromConfig(deviceTokenRepo, cfg)
	notifSvc := services.NewNotificationService(notifRepo, rdb, pushSender)
	authSvc := services.NewAuthService(userRepo)
	// Google Sign-In hidup dalam keadaan MATI selama kredensial kosong:
	// Enabled() false, /auth/google/config tetap 200 {enabled:false}, tiga
	// endpoint alur membalas 503, dan tidak ada satu pun koneksi jaringan dibuat.
	googleSvc := services.NewGoogleAuthService(cfg, authSvc)
	userSvc := services.NewUserService(userRepo)
	seriesSvc := services.NewSeriesService(seriesRepo)
	episodeSvc := services.NewEpisodeService(episodeRepo, seriesRepo, notifSvc, socialRepo)
	socialSvc := services.NewSocialService(socialRepo)
	trackingSvc := services.NewTrackingService(trackRepo, episodeRepo)
	xpSvc := services.NewXPService(gamRepo, notifSvc)
	// Definisi misi & badge hanya berubah lewat admin tapi dibaca di setiap aksi
	// user; satu cache dipakai bersama oleh kedua evaluator supaya tidak ada dua
	// salinan yang bisa berbeda.
	defsCache := services.NewDefinitionsCache(gamRepo)
	missionSvc := services.NewMissionService(gamRepo, userRepo, xpSvc, defsCache, notifSvc)
	badgeSvc := services.NewBadgeService(gamRepo, socialRepo, trackRepo, defsCache)
	// Satu facade gamifikasi dipakai semua aksi user (login, baca, komentar,
	// follow, bookmark, like, tip, unlock). Kerjanya asynchronous: controller
	// hanya menaruh pekerjaan di antrean. badge_earned dipancarkan dari sini
	// karena semua pemicu badge bertemu di satu tempat.
	activitySvc := services.NewActivityService(missionSvc, xpSvc, badgeSvc, gamRepo, notifSvc)
	txSvc := services.NewTransactionService(txRepo, userRepo, activitySvc)
	leaderboardSvc := services.NewLeaderboardService(gamRepo)
	unlockSvc := services.NewUnlockService(unlockRepo, episodeRepo, seriesRepo, userRepo, notifSvc, activitySvc)

	// ── Object storage (R2) — satu klien untuk upload, avatar/banner, dan proxy ──
	var storage *r2.Client
	r2Cfg := r2.Config{
		Endpoint:  cfg.R2Endpoint,
		AccessKey: cfg.R2AccessKeyID,
		SecretKey: cfg.R2SecretAccessKey,
		Region:    "auto",
		Bucket:    cfg.R2BucketName,
		PublicURL: cfg.R2PublicURL,
	}
	var devStorageClose func()
	if r2Cfg.Enabled() {
		var err error
		storage, err = r2.New(r2Cfg)
		if err != nil {
			log.Printf("[WARN] Object storage disabled: %v", err)
		}
	} else {
		log.Println("[INFO] Kredensial R2 kosong — mengaktifkan DevStorage lokal untuk upload & pembacaan karya...")
		var err error
		storage, devStorageClose, err = r2.StartDevStorage("uploads", "")
		if err != nil {
			log.Printf("[WARN] DevStorage gagal dinyalakan: %v", err)
		} else {
			log.Println("[INFO] DevStorage lokal aktif! Upload karya, cover, dan halaman episode siap digunakan.")
		}
	}

	// ── Image proxy ───────────────────────────────────────────────────────────
	// Dipasang dari klien R2 yang sama: dulu proxy membuat klien kedua sehingga
	// konfigurasi bucket bisa berbeda tanpa ketahuan.
	imageCtrl := sharedCtrl.NewImageProxyController(storage, cfg.ImageCacheMB)

	var uploadCtrl *authorCtrl.UploadController
	if storage != nil {
		seriesSvc.SetStorage(storage)
		episodeSvc.SetStorage(storage)
		uploadCtrl = authorCtrl.NewUploadController(storage, db)
	}

	// ── Controllers ───────────────────────────────────────────────────────────
	ctrl := routes.Controllers{
		Auth:           sharedCtrl.NewAuthController(authSvc, userRepo, activitySvc),
		Profile:        readerCtrl.NewProfileController(userSvc, storage),
		Discover:       readerCtrl.NewDiscoverController(seriesSvc, episodeSvc, trackingSvc, userRepo, socialSvc, rdb, db),
		Reading:        readerCtrl.NewReadingController(episodeSvc, trackingSvc, unlockSvc, socialSvc, activitySvc),
		Social:         readerCtrl.NewSocialController(socialSvc, db, activitySvc, notifSvc, services.NewOwnerResolver(episodeRepo, seriesRepo, socialRepo)),
		Wallet:         readerCtrl.NewWalletController(txSvc, userSvc, notifSvc, userRepo, db, notifRepo),
		AuthSeries:     authorCtrl.NewSeriesController(seriesSvc, storage),
		AuthEp:         authorCtrl.NewEpisodeController(episodeSvc),
		AuthDash:       authorCtrl.NewDashboardController(db, storage),
		AdminWd:        adminCtrl.NewWithdrawalController(txSvc, db, notifSvc),
		AdminDash:      adminCtrl.NewDashboardController(db),
		AdminUser:      adminCtrl.NewUserController(db, notifSvc),
		AdminContent:   adminCtrl.NewContentController(db, notifSvc),
		AdminReport:    adminCtrl.NewReportController(db, notifSvc),
		AdminSettings:  adminCtrl.NewSettingsController(db),
		AdminCoin:      adminCtrl.NewCoinController(db, userSvc, notifSvc),
		AdminBroadcast: adminCtrl.NewBroadcastController(db, notifSvc),
		AdminAudit:     adminCtrl.NewAuditController(db),
		AdminSeason:    adminCtrl.NewSeasonController(db),
		AdminFinance:   adminCtrl.NewFinanceController(db),
		DB:             db,
		Gam:            gamCtrl.NewController(xpSvc, missionSvc, badgeSvc, leaderboardSvc, db),
		Image:          imageCtrl,
		Notif:          readerCtrl.NewNotificationController(notifSvc),
		DeviceToken:    readerCtrl.NewDeviceTokenController(deviceTokenRepo),
		Google:         sharedCtrl.NewGoogleAuthController(cfg, googleSvc, activitySvc),
		Unlock:         readerCtrl.NewUnlockController(unlockSvc),
		Collection:     readerCtrl.NewCollectionController(db),
		AuthUpload:     uploadCtrl,
	}

	if storage != nil && ctrl.Wallet != nil {
		ctrl.Wallet.SetStorage(storage)
	}

	// ── Gin engine ────────────────────────────────────────────────────────────
	if cfg.IsProduction() {
		gin.SetMode(gin.ReleaseMode)
	}
	r := gin.New()
	// TRUSTED_PROXIES (daftar IP/CIDR dipisah koma) membatasi siapa yang boleh
	// mengirim X-Forwarded-For. Tanpa ini klien mana pun bisa memalsukan IP-nya
	// untuk lolos dari rate limit dan penalty box. Kosong = perilaku lama.
	if raw := strings.TrimSpace(os.Getenv("TRUSTED_PROXIES")); raw != "" {
		var proxies []string
		for _, p := range strings.Split(raw, ",") {
			if p = strings.TrimSpace(p); p != "" {
				proxies = append(proxies, p)
			}
		}
		if err := r.SetTrustedProxies(proxies); err != nil {
			log.Fatalf("[CONFIG] TRUSTED_PROXIES tidak valid: %v", err)
		}
	}
	r.Use(gin.Recovery())
	r.Use(gin.Logger())
	r.Use(middleware.SecurityHeaders())
	r.Use(middleware.SanitizeAndBotGuard())

	allowedOrigins := cfg.AllowedOriginsList()
	allowCredentials := true
	for _, origin := range allowedOrigins {
		if origin == "*" {
			// Browser menolak Access-Control-Allow-Credentials bersama wildcard.
			allowCredentials = false
			break
		}
	}
	r.Use(cors.New(cors.Config{
		AllowOrigins:     allowedOrigins,
		AllowMethods:     []string{"GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"},
		AllowHeaders:     []string{"Origin", "Content-Type", "Authorization"},
		AllowCredentials: allowCredentials,
	}))
	// Rate limit TIDAK dipasang di engine root. Dulu r.Use(Throttle(60/M)) di
	// sini membuat /images, /health, /ws dan seluruh API berbagi satu kuota per
	// IP — reader yang membuka episode panjang kena 429 di tengah baca.
	// Sekarang tiap kelompok rute punya keranjang sendiri (lihat
	// middleware.Bucket di routes/api.go), dan Redis dipakai sebagai store supaya
	// kuota tidak terbagi-bagi per proses.
	middleware.InitRateLimits(rdb, cfg.RateLimitRequests, cfg.RateLimitPeriod)

	// Maintenance mode dibaca per request dari cache platform settings, jadi
	// admin bisa menyalakan/mematikannya tanpa restart. Path admin, auth,
	// webhook, health, dan WebSocket tetap terbuka (lihat DefaultMaintenanceAllow).
	r.Use(middleware.Maintenance(middleware.MaintenanceConfig{
		Enabled: func() bool { return platformsettings.Current().MaintenanceMode },
	}))

	routes.Register(r, ctrl)

	// ── Kesehatan proses ──────────────────────────────────────────────────────
	// /health menjawab "proses hidup" dan sengaja tidak menyentuh dependensi:
	// monitor yang terpasang tidak boleh menganggap instance mati hanya karena
	// Postgres blip sesaat. /health/ready yang menjawab pertanyaan berbeda — di
	// situ database, Redis, dan antrean gamifikasi dilaporkan periksa.
	r.GET("/health", func(c *gin.Context) { c.JSON(http.StatusOK, gin.H{"status": "ok"}) })

	sqlDB, err := db.DB()
	if err != nil {
		log.Fatalf("[DB] handle pool tidak tersedia: %v", err)
	}
	// Antrean gamifikasi melaporkan pekerjaan yang jalan/dibuang. Assertion ini
	// opsional: tiruan di test tidak membawa metode itu dan /health/ready cukup
	// tidak menampilkan bagian queue.
	var queueSnapshot func() any
	if q, ok := activitySvc.(interface {
		QueueStats() services.ActivityQueueStats
	}); ok {
		queueSnapshot = func() any { return q.QueueStats() }
	}
	ready := sharedCtrl.NewReadiness([]sharedCtrl.DependencyProbe{
		{Name: "database", Check: func(probeCtx context.Context) error { return sqlDB.PingContext(probeCtx) }},
		{Name: "redis", Check: func(probeCtx context.Context) error { return rdb.Ping(probeCtx).Err() }},
	}, 0, queueSnapshot)
	r.GET("/health/ready", ready.Handle)

	// ── WebSocket hub ─────────────────────────────────────────────────────────
	wsHub := ws.NewHub(rdb, allowedOrigins)
	r.GET("/ws", wsHub.GinHandler())
	r.GET("/ws/stats", wsHub.StatsHandler())

	// ── Background services (require context for graceful shutdown) ───────────
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	wsHub.StartRedisSubscriber(ctx)

	// JWKS Google diambil lebih awal supaya login Google pertama tidak menunggu
	// round-trip kunci. Tanpa kredensial ini no-op dan tidak menyentuh jaringan.
	googleSvc.WarmUpAsync()
	ctrl.Discover.WarmFYP()

	// Catatan: flusher Redis tracking:reads/tracking:views dihapus karena tidak
	// ada produsen yang mengisi key tersebut — TrackingService menulis langsung
	// ke PostgreSQL. Menjalankan konsumer tanpa produsen hanya membuang siklus.

	// ── HTTP server ───────────────────────────────────────────────────────────
	srv := &http.Server{
		Addr:    ":" + cfg.AppPort,
		Handler: r,

		// Batas waktu fase header. Tanpa ini satu koneksi yang mengirim byte
		// pelan menahan satu goroutine selamanya (slowloris). Deadline header
		// dibersihkan net/http sebelum handler jalan, jadi aman untuk semua jalur
		// di bawah.
		ReadHeaderTimeout: 10 * time.Second,
		// keep-alive yang menganggur ditutup setelah 90s; hanya berlaku saat
		// server menunggu request BERIKUTNYA, tidak menyentuh koneksi yang sedang
		// dilayani.
		IdleTimeout: 90 * time.Second,
		// 1 MiB header: cukup untuk JWT + cookie, menolak header raksasa.
		MaxHeaderBytes: 1 << 20,

		// ReadTimeout dan WriteTimeout SENGAJA dibiarkan 0 (tanpa batas), dan
		// itu bukan kelalaian:
		//   * net/http memasang deadline ini di socket SEBELUM handler jalan dan
		//     tidak pernah membersihkannya untuk koneksi yang di-Hijack. /ws
		//     meng-Hijack socket-nya (github.com/coder/websocket mengatur timeout
		//     sendiri dengan timer, bukan dengan SetReadDeadline), jadi nilai apa
		//     pun di sini akan mematikan setiap koneksi realtime tepat setelah
		//     batas itu lewat.
		//   * Upload author (halaman episode sampai 8 MB, musik sampai 12 MB)
		//     membaca body lewat koneksi yang sama; di jaringan HP batas 30s akan
		//     memotong upload yang sebenarnya jalan.
		// Yang menahan kedua risiko itu bukan timeout koneksi, tapi batas ukuran
		// body di pkg/media + rate limit per IP (middleware.Bucket).
	}

	go func() {
		log.Printf("[HTTP] Starting server on port %s", cfg.AppPort)
		if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			log.Fatalf("[HTTP] Failed to listen and serve: %v", err)
		}
	}()

	<-ctx.Done()
	log.Println("[SHUTDOWN] Signal received, shutting down...")

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := srv.Shutdown(shutdownCtx); err != nil {
		log.Fatalf("[SHUTDOWN] Server forced to shutdown: %v", err)
	}
	// Antrean gamifikasi ditutup setelah HTTP berhenti: pekerjaan dari permintaan
	// terakhir dibiarkan selesai supaya XP/badge tidak hilang karena restart.
	if devStorageClose != nil {
		devStorageClose()
	}
	activitySvc.Close()
	log.Println("[SHUTDOWN] Server exited cleanly")
}
