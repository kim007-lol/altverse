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
	"aureader/backend/helper"
	"aureader/backend/internal/database"
	internalRedis "aureader/backend/internal/redis"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/pkg/mailer"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/pkg/r2gc"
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
	if err := db.AutoMigrate(&models.Collection{}, &models.CollectionSeries{}, &models.Withdrawal{}, &models.UserBadge{}, &models.DeviceToken{}, &models.SocialAccount{}, &models.PasswordReset{}, &models.Universe{}, &models.UniverseCharacter{}); err != nil {
		log.Printf("[DB] AutoMigrate collections/withdrawals/badges/device_tokens/social_accounts/password_resets/universes warning: %v", err)
	}
	// Skema additive (kolom/tabel/seed) yang dipakai query harus ada sebelum
	// listener menyala. Indeks performa dibuat secara concurrent di latar
	// belakang (lihat bagian bawah); rekonsiliasi counter hanya untuk offline.
	database.EnsureSchema(db)
	if err := database.EnsureAIStudioSchema(db); err != nil {
		log.Fatalf("[DB] AI Studio additive schema unavailable: %v", err)
	}
	if err := database.EnsureAIRoutingSchema(db); err != nil {
		log.Fatalf("[DB] AI routing additive schema unavailable: %v", err)
	}

	// Platform settings dipakai jalur uang (withdrawal/unlock/tip); muat sekali
	// di awal supaya permintaan pertama tidak memakai default yang salah.
	log.Printf("[SETTINGS] %s", platformsettings.Init(db))

	// ── Repositories ──────────────────────────────────────────────────────────
	userRepo := repositories.NewUserRepository(db)
	seriesRepo := repositories.NewSeriesRepository(db)
	universeRepo := repositories.NewUniverseRepository(db)
	episodeRepo := repositories.NewEpisodeRepository(db)
	socialRepo := repositories.NewSocialRepository(db)
	txRepo := repositories.NewTransactionRepository(db)
	trackRepo := repositories.NewTrackingRepository(db)
	gamRepo := repositories.NewGamificationRepository(db)
	notifRepo := repositories.NewNotificationRepository(db)
	deviceTokenRepo := repositories.NewDeviceTokenRepository(db)
	unlockRepo := repositories.NewEpisodeUnlockRepository(db)
	passwordResetRepo := repositories.NewPasswordResetRepository(db)
	roleProfileRepo := repositories.NewRoleProfileRepository(db)

	// ── Services ──────────────────────────────────────────────────────────────
	// Notification dibangun lebih dulu dari service lain: episode, XP, misi,
	// aktivitas, dan unlock semuanya memakainya sebagai produser. PushSender
	// otomatis menggunakan FCMPushSender ketika kredensial Firebase (altverse-b07f9)
	// tersedia, atau fallback ke NoopPushSender.
	pushSender := services.NewPushSenderFromConfig(deviceTokenRepo, cfg)
	notifSvc := services.NewNotificationService(notifRepo, rdb, pushSender)
	// Store tautan sosial WAJIB dirangkai di sini: tanpanya LoginWithGoogle
	// gagal tertutup (503) dan tombol Google di aplikasi tidak pernah bisa masuk.
	authSvc := services.NewAuthService(userRepo,
		services.WithSocialAccountStore(services.NewSocialAccountStore(db)),
		services.WithRoleProfiles(roleProfileRepo), services.WithSessionDB(db))
	// Google Sign-In hidup dalam keadaan MATI selama kredensial kosong:
	// Enabled() false, /auth/google/config tetap 200 {enabled:false}, tiga
	// endpoint alur membalas 503, dan tidak ada satu pun koneksi jaringan dibuat.
	googleSvc := services.NewGoogleAuthService(cfg, authSvc)
	// Lupa password: mailer SMTP hanya dibangun bila host + alamat pengirim
	// terisi. Bila kosong, mailer nil dan RequestReset menolak 503 (fail-closed,
	// idiom sama dengan R2/Google), sementara reset/validate tetap hidup karena
	// tidak butuh SMTP. Tidak ada koneksi jaringan dibuat saat fitur mati.
	var resetMailer services.PasswordResetMailer
	if cfg.SmtpEnabled() {
		// Fail-closed production: link reset tidak boleh menunjuk ke alamat
		// lokal/http polos dan relay wajib ber-autentikasi. Bila melanggar,
		// mailer tetap nil (endpoint 503) supaya tidak ada email berisi data
		// lokal yang terkirim ke pengguna publik.
		if reason := cfg.ProductionResetBlockReason(); reason != "" {
			log.Printf("[CONFIG] Fitur reset password dimatikan: %s", reason)
		} else {
			resetMailer = mailer.NewSMTPMailer(mailer.SMTPConfig{
				Host:     cfg.SMTPHost,
				Port:     cfg.SMTPPort,
				Username: cfg.SMTPUsername,
				Password: cfg.SMTPPassword,
				From:     cfg.SMTPFrom,
				FromName: cfg.SMTPFromName,
			})
			log.Printf("[INFO] SMTP reset password aktif (host %s, pengirim %s).", cfg.SMTPHost, cfg.SMTPFrom)
		}
	} else {
		log.Println("[INFO] Kredensial SMTP kosong - fitur lupa password membalas 503 sampai SMTP_HOST & SMTP_FROM diisi.")
	}
	passwordResetSvc := services.NewPasswordResetService(
		userRepo, passwordResetRepo, resetMailer,
		cfg.PasswordResetBaseURL(), cfg.PasswordResetTTL(),
	)
	userSvc := services.NewUserService(userRepo, services.WithUserRoleProfiles(roleProfileRepo))
	seriesSvc := services.NewSeriesService(seriesRepo)
	if wirer, ok := seriesSvc.(services.SeriesUniverseWirer); ok {
		wirer.SetUniverseRepository(universeRepo)
	}
	universeSvc := services.NewUniverseService(universeRepo)
	if wirer, ok := seriesSvc.(services.SeriesNotificationWirer); ok {
		wirer.SetNotificationFanout(notifSvc, socialRepo, userRepo, roleProfileRepo)
	}
	episodeSvc := services.NewEpisodeService(episodeRepo, seriesRepo, notifSvc, socialRepo)
	if wirer, ok := episodeSvc.(services.EpisodeActorWirer); ok {
		wirer.SetActorRepos(userRepo, roleProfileRepo)
	}
	classicRepo := repositories.NewClassicStudioRepository(db)
	if wirer, ok := episodeSvc.(services.ClassicReadinessWirer); ok {
		wirer.SetClassicPanelChecker(classicRepo)
	}
	socialSvc := services.NewSocialService(socialRepo, services.WithFollowUsers(userRepo, roleProfileRepo))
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
	if wirer, ok := activitySvc.(services.AuthorTierSyncWirer); ok {
		wirer.SetAuthorTierSync(func(userID uint64) {
			services.EvaluateAndSyncAuthorTier(db, userID, notifSvc)
		})
	}
	if wirer, ok := seriesSvc.(services.AuthorMilestoneWirer); ok {
		wirer.SetAuthorMilestoneHook(activitySvc.RefreshBadges)
	}
	if wirer, ok := episodeSvc.(services.AuthorMilestoneWirer); ok {
		wirer.SetAuthorMilestoneHook(activitySvc.RefreshBadges)
	}
	txSvc := services.NewTransactionService(txRepo, userRepo, activitySvc)
	leaderboardSvc := services.NewLeaderboardService(gamRepo)
	unlockSvc := services.NewUnlockService(unlockRepo, episodeRepo, seriesRepo, userRepo, notifSvc, activitySvc)
	if wirer, ok := unlockSvc.(services.UnlockIdentityWirer); ok {
		wirer.SetRoleProfiles(roleProfileRepo)
	}

	// ── Object storage (R2) - satu klien untuk upload, avatar/banner, dan proxy ──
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
		log.Println("[INFO] Kredensial R2 kosong - mengaktifkan DevStorage lokal untuk upload & pembacaan karya...")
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
	if imageCtrl != nil {
		imageCtrl.WithEpisodeMediaGuard(db, unlockSvc)
	}

	mediaRepo := repositories.NewMediaObjectRepository(db)

	var uploadCtrl *authorCtrl.UploadController
	if storage != nil {
		seriesSvc.SetStorage(storage)
		episodeSvc.SetStorage(storage)
		uploadCtrl = authorCtrl.NewUploadController(storage, db).WithMediaRegistry(mediaRepo)
	}
	classicStudioSvc := services.NewClassicStudioService(classicRepo, seriesRepo, episodeRepo, mediaRepo, storage)
	if wirer, ok := classicStudioSvc.(services.ClassicUserRepoWirer); ok {
		wirer.SetUserRepository(userRepo)
	}
	unifiedCastSvc := services.NewUnifiedCastService(universeRepo, seriesRepo, classicRepo, storage)
	classicStudioCtrl := authorCtrl.NewClassicStudioController(classicStudioSvc)
	classicReaderRepo := repositories.NewClassicReaderRepository(db)
	classicReaderSvc := services.NewClassicReaderService(classicReaderRepo, services.NewUnlockServiceChecker(unlockSvc))
	classicReaderCtrl := readerCtrl.NewClassicReaderController(classicReaderSvc)
	aiSecret := cfg.AIStudioEncryptionKey
	if aiSecret == "" {
		aiSecret = cfg.JWTSecret
	}
	aiRoutingSvc, err := services.NewAIRoutingService(db, aiSecret, !cfg.IsProduction() && cfg.AIStudioAllowLocalEndpoint)
	if err != nil {
		log.Fatal("[AI] Credential encryption is unavailable; refusing unsafe routing startup")
	}
	legacyAIProvider := aiauthor.NewOpenAIProvider(aiauthor.Config{APIKey: cfg.AIStudioAPIKey, Model: cfg.AIStudioModel, Endpoint: cfg.AIStudioEndpoint, Timeout: time.Duration(cfg.AIStudioTimeoutSeconds) * time.Second, AllowLocalEndpoint: !cfg.IsProduction() && cfg.AIStudioAllowLocalEndpoint})
	aiProvider := aiauthor.NewRouter(aiRoutingSvc, legacyAIProvider, aiauthor.RouterConfig{TotalTimeout: time.Duration(cfg.AIStudioTimeoutSeconds) * time.Second, MaxAttempts: 3, AllowLocalEndpoint: !cfg.IsProduction() && cfg.AIStudioAllowLocalEndpoint})
	var aiPrivate services.AIPrivateObjectStore
	if storage != nil {
		store, err := aiauthor.NewPrivateStore(storage, aiSecret)
		if err != nil {
			log.Printf("[AI] Private storage unavailable; AI mutations disabled")
		} else {
			aiPrivate = store
		}
	}
	aiStudioSvc := services.NewAIStudioService(db, aiProvider, aiPrivate, storage, episodeSvc)

	if wirer, ok := seriesSvc.(services.MasterlistInvalidatorWirer); ok {
		wirer.SetMasterlistInvalidator(classicReaderSvc.InvalidateSeriesMasterlist)
	}
	if wirer, ok := episodeSvc.(services.MasterlistInvalidatorWirer); ok {
		wirer.SetMasterlistInvalidator(classicReaderSvc.InvalidateSeriesMasterlist)
	}
	if wirer, ok := classicStudioSvc.(services.MasterlistInvalidatorWirer); ok {
		wirer.SetMasterlistInvalidator(classicReaderSvc.InvalidateSeriesMasterlist)
	}
	if wirer, ok := unifiedCastSvc.(services.MasterlistInvalidatorWirer); ok {
		wirer.SetMasterlistInvalidator(classicReaderSvc.InvalidateSeriesMasterlist)
	}
	if uploadCtrl != nil {
		uploadCtrl.WithMasterlistInvalidator(classicReaderSvc.InvalidateSeriesMasterlist)
	}

	authCtrl := sharedCtrl.NewAuthController(authSvc, userRepo, activitySvc)
	middleware.SetUserStatusChecker(middleware.UserStatusFromDB(db))
	if rdb != nil {
		authCtrl.SetRedis(rdb)
		middleware.SetTokenBlacklistRedis(rdb)
	}

	// ── Controllers ───────────────────────────────────────────────────────────
	ownerRes := services.NewOwnerResolver(episodeRepo, seriesRepo, socialRepo)
	if wirer, ok := ownerRes.(services.UserIdentityWirer); ok {
		wirer.SetUserIdentity(userRepo, roleProfileRepo)
	}
	ctrl := routes.Controllers{
		Auth:           authCtrl,
		Profile:        readerCtrl.NewProfileController(userSvc, storage, roleProfileRepo),
		Discover:       readerCtrl.NewDiscoverController(seriesSvc, episodeSvc, trackingSvc, userRepo, socialSvc, rdb, db),
		Reading:        readerCtrl.NewReadingController(episodeSvc, trackingSvc, unlockSvc, socialSvc, activitySvc),
		Social:         readerCtrl.NewSocialController(socialSvc, db, activitySvc, notifSvc, ownerRes),
		Wallet:         readerCtrl.NewWalletController(txSvc, userSvc, notifSvc, userRepo, db, notifRepo),
		AuthSeries:     authorCtrl.NewSeriesController(seriesSvc, storage),
		AuthUniverse:   authorCtrl.NewUniverseController(universeSvc, unifiedCastSvc),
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
		Gam:            gamCtrl.NewController(xpSvc, missionSvc, badgeSvc, leaderboardSvc, db).WithNotifier(notifSvc),
		Image:          imageCtrl,
		Notif:          readerCtrl.NewNotificationController(notifSvc),
		DeviceToken:    readerCtrl.NewDeviceTokenController(deviceTokenRepo),
		Google:         sharedCtrl.NewGoogleAuthController(cfg, googleSvc, activitySvc),
		PasswordReset:  sharedCtrl.NewPasswordResetController(passwordResetSvc),
		Unlock:         readerCtrl.NewUnlockController(unlockSvc),
		Collection:     readerCtrl.NewCollectionController(db),
		AuthUpload:     uploadCtrl,
		AuSchema:       &authorCtrl.AuSchemaController{},
		ClassicStudio:  classicStudioCtrl,
		ClassicReader:  classicReaderCtrl,
		AuProgress:     readerCtrl.NewAuProgressController(db, unlockSvc, episodeSvc),
		AIStudio:       authorCtrl.NewAIStudioController(aiStudioSvc), AdminAI: adminCtrl.NewAIStudioController(aiStudioSvc),
		AdminAIRouting: adminCtrl.NewAIRoutingController(aiRoutingSvc),
	}

	if storage != nil && ctrl.Wallet != nil {
		ctrl.Wallet.SetStorage(storage)
	}
	if storage != nil && ctrl.AdminCoin != nil {
		ctrl.AdminCoin.WithStorage(storage)
	}
	if ctrl.AdminSeason != nil {
		ctrl.AdminSeason.WithHooks(notifSvc, func() {
			if ctrl.Discover != nil {
				ctrl.Discover.InvalidateFYP(context.Background())
			}
		})
	}
	if ctrl.AdminUser != nil {
		if storage != nil {
			ctrl.AdminUser.WithStorage(storage)
		}
		ctrl.AdminUser.SetMasterlistInvalidator(classicReaderSvc.InvalidateSeriesMasterlist)
	}
	if ctrl.AdminContent != nil {
		if storage != nil {
			ctrl.AdminContent.WithStorage(storage)
		}
		ctrl.AdminContent.SetMasterlistInvalidator(classicReaderSvc.InvalidateSeriesMasterlist)
	}

	// ── Gin engine ────────────────────────────────────────────────────────────
	if cfg.IsProduction() {
		gin.SetMode(gin.ReleaseMode)
	}
	r := gin.New()
	// TRUSTED_PROXIES (daftar IP/CIDR dipisah koma) membatasi siapa yang boleh
	// mengirim X-Forwarded-For. Bila kosong (deploy di belakang Cloudflare Tunnel),
	// gunakan header CF-Connecting-IP agar spoofing X-Forwarded-For tidak bisa
	// melewati rate limit.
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
	} else {
		r.TrustedPlatform = gin.PlatformCloudflare
		_ = r.SetTrustedProxies([]string{"127.0.0.1", "::1", "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"})
	}
	r.Use(gin.Recovery())
	r.Use(gin.LoggerWithConfig(gin.LoggerConfig{SkipPaths: []string{"/ws"}}))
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
		AllowHeaders:     []string{"Origin", "Content-Type", "Authorization", "Accept-Language"},
		AllowCredentials: allowCredentials,
	}))
	// Rate limit TIDAK dipasang di engine root. Dulu r.Use(Throttle(60/M)) di
	// sini membuat /images, /health, /ws dan seluruh API berbagi satu kuota per
	// IP - reader yang membuka episode panjang kena 429 di tengah baca.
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
	// Postgres blip sesaat. /health/ready yang menjawab pertanyaan berbeda - di
	// situ database, Redis, dan antrean gamifikasi dilaporkan periksa.
	r.GET("/health", func(c *gin.Context) { c.JSON(http.StatusOK, gin.H{"status": "ok"}) })
	r.HEAD("/health", func(c *gin.Context) { c.Status(http.StatusOK) })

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
	r.GET("/health/ready", middleware.Auth(), middleware.AdminOnly(), ready.Handle)

	// ── WebSocket hub ─────────────────────────────────────────────────────────
	wsHub := ws.NewHub(rdb, allowedOrigins)
	middleware.SetSessionDisconnectHook(wsHub.DisconnectUserSessions)
	r.GET("/ws", wsHub.GinHandler())
	r.GET("/ws/stats", middleware.Auth(), middleware.AdminOnly(), wsHub.StatsHandler())

	// ── Background services (require context for graceful shutdown) ───────────
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()
	helper.SafeGo("ai-studio-worker", func() { aiStudioSvc.Run(ctx) })

	wsHub.StartRedisSubscriber(ctx)

	// JWKS Google diambil lebih awal supaya login Google pertama tidak menunggu
	// round-trip kunci. Tanpa kredensial ini no-op dan tidak menyentuh jaringan.
	googleSvc.WarmUpAsync()
	ctrl.Discover.WarmFYP()

	// Auto-rollover season: jalankan sekali secara sinkron saat startup agar
	// musim aktif selalu tersedia sebelum request pertama masuk, lalu lanjut
	// polling berkala tiap 1 jam untuk membagi hadiah otomatis saat end_date lewat.
	seasonHooks := services.SeasonRolloverHooks{
		Notifier: notifSvc,
		OnRotated: func() {
			if ctrl.Discover != nil {
				ctrl.Discover.InvalidateFYP(context.Background())
			}
		},
	}
	checkRollover := func() {
		res, rotated, err := services.EnsureActiveSeasonAndRolloverIfExpiredWithHooks(db, time.Now(), seasonHooks)
		if err != nil {
			log.Printf("[SEASON-ROLLOVER] error: %v", err)
			return
		}
		if rotated && res != nil {
			log.Printf("[SEASON-ROLLOVER] finished=%q next=%q ends=%s readers=%d authors=%d supporters=%d coins=%d",
				res.FinishedSeason, res.NextSeason, res.NextSeasonEnd,
				res.ReadersRewarded, res.AuthorsRewarded, res.SupportersRewarded, res.TotalCoinsAwarded)
		}
	}
	checkRollover()
	helper.SafeGo("season-rollover-worker", func() {
		ticker := time.NewTicker(1 * time.Hour)
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				checkRollover()
			}
		}
	})

	if storage != nil && strings.ToLower(strings.TrimSpace(os.Getenv("R2_GC_ENABLED"))) != "false" {
		gcInspector := r2gc.NewGormInspector(db, mediaRepo)
		helper.SafeGo("r2-gc-worker", func() {
			ticker := time.NewTicker(6 * time.Hour)
			defer ticker.Stop()
			for {
				select {
				case <-ctx.Done():
					return
				case <-ticker.C:
					stats, err := r2gc.RunGCPass(ctx, mediaRepo, storage, gcInspector, gcInspector, time.Now().UTC(), 200, false)
					if err != nil {
						log.Printf("[R2-GC] pass error: %v", err)
						continue
					}
					if stats.Scanned > 0 || stats.SweptKeys > 0 || stats.Reactivated > 0 {
						log.Printf("[R2-GC] scanned=%d deleted=%d reactivated=%d swept=%d failed=%d bytes_freed=%d",
							stats.Scanned, stats.Deleted, stats.Reactivated, stats.SweptKeys, stats.Failed, stats.BytesFreed)
					}
				}
			}
		})
	}

	// Catatan: flusher Redis tracking:reads/tracking:views dihapus karena tidak
	// ada produsen yang mengisi key tersebut - TrackingService menulis langsung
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

	// Indeks dibuat CONCURRENTLY di latar belakang supaya boot tidak menunggu.
	// Jangan rekonsiliasi counter di sini: snapshot agregat bisa menimpa
	// increment request aktif. Backfill counter memerlukan jendela offline.
	// SafeGo memulihkan panic pekerjaan indeks opsional.
	helper.SafeGo("db-indexes", func() { database.EnsureRuntimeIndexes(db) })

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
