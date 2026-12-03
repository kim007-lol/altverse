package routes

import (
	adminCtrl "aureader/backend/controllers/admin"
	authorCtrl "aureader/backend/controllers/author"
	gamCtrl "aureader/backend/controllers/gamification"
	readerCtrl "aureader/backend/controllers/reader"
	sharedCtrl "aureader/backend/controllers/shared"
	"aureader/backend/helper"
	"aureader/backend/middleware"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type Controllers struct {
	Auth           *sharedCtrl.AuthController
	Profile        *readerCtrl.ProfileController
	Discover       *readerCtrl.DiscoverController
	Reading        *readerCtrl.ReadingController
	Social         *readerCtrl.SocialController
	Wallet         *readerCtrl.WalletController
	AuthSeries     *authorCtrl.SeriesController
	AuthUniverse   *authorCtrl.UniverseController
	AuthEp         *authorCtrl.EpisodeController
	AuthDash       *authorCtrl.DashboardController
	AdminWd        *adminCtrl.WithdrawalController
	AdminDash      *adminCtrl.DashboardController
	AdminUser      *adminCtrl.UserController
	AdminContent   *adminCtrl.ContentController
	AdminReport    *adminCtrl.ReportController
	AdminSettings  *adminCtrl.SettingsController
	AdminCoin      *adminCtrl.CoinController
	AdminBroadcast *adminCtrl.BroadcastController
	AdminAudit     *adminCtrl.AuditController
	AdminSeason    *adminCtrl.SeasonController
	AdminFinance   *adminCtrl.FinanceController
	Gam            *gamCtrl.Controller
	DB             *gorm.DB
	Image          *sharedCtrl.ImageProxyController
	Notif          *readerCtrl.NotificationController
	DeviceToken    *readerCtrl.DeviceTokenController
	Google         *sharedCtrl.GoogleAuthController
	PasswordReset  *sharedCtrl.PasswordResetController
	Unlock         *readerCtrl.UnlockController
	Collection     *readerCtrl.CollectionController
	AuthUpload     *authorCtrl.UploadController
	AuSchema       *authorCtrl.AuSchemaController
	ClassicStudio  *authorCtrl.ClassicStudioController
	ClassicReader  *readerCtrl.ClassicReaderController
	AuProgress     *readerCtrl.AuProgressController
	AIStudio       *authorCtrl.AIStudioController
	AdminAI        *adminCtrl.AIStudioController
	AdminAIRouting *adminCtrl.AIRoutingController
}

// Register memasang rute. Rate limit sengaja per-keranjang (lihat
// middleware.Bucket), bukan satu limiter global di root engine: dengan limiter
// global, reader yang membuka episode 40 halaman kehabisan kuota API di tengah
// baca karena setiap halaman dihitung sebagai request.
func Register(r *gin.Engine, ctrl Controllers) {
	v1 := r.Group("/api/v1", middleware.Locale(), middleware.ConcurrencyThrottle(2048), middleware.Limit(middleware.BucketAPI))
	if ctrl.Discover != nil {
		v1.Use(ctrl.Discover.InvalidateContentCache())
	}

	// ── Public: Auth ─────────────────────────────────────────────────────────
	auth := v1.Group("/auth")
	{
		strict := middleware.Limit(middleware.BucketAuth)
		auth.POST("/register", strict, ctrl.Auth.Register)
		auth.POST("/login", strict, ctrl.Auth.Login)
		auth.POST("/refresh", strict, ctrl.Auth.Refresh)
		auth.POST("/logout", middleware.Auth(), ctrl.Auth.Logout)
		auth.GET("/account", middleware.Auth(), ctrl.Auth.AccountDeletionStatus)
		auth.DELETE("/account", middleware.Auth(), strict, ctrl.Auth.DeleteAccount)
		auth.POST("/logout-all", middleware.Auth(), ctrl.Auth.LogoutAll)
		// Flutter contract aliases
		auth.GET("/me", middleware.Auth(), ctrl.Profile.Me)
		auth.PUT("/profile", middleware.Auth(), ctrl.Profile.UpdateProfile)
		// Klien mengirim profil sebagai POST multipart (ada file avatar), bukan PUT.
		auth.POST("/profile", middleware.Auth(), ctrl.Profile.UpdateProfile)

		// ── Google sign-in (kerangka; menyala begitu kredensial diisi) ────────
		// /config SELALU 200, bahkan saat fitur mati: itulah sinyal yang dipakai
		// aplikasi untuk menampilkan atau menyembunyikan tombol, jadi endpoint ini
		// tidak boleh ikut 503. Tiga endpoint alur membalas 503 selama
		// GOOGLE_CLIENT_ID kosong - idiom yang sama dengan upload saat R2 kosong.
		// SignIn ditukar di keranjang auth (10/menit) karena ia menerbitkan sesi.
		auth.GET("/google/config", ctrl.Google.Config)
		auth.POST("/google", strict, ctrl.Google.SignIn)
		auth.GET("/google/status", middleware.Auth(), ctrl.Google.Status)
		auth.POST("/google/link", middleware.Auth(), strict, ctrl.Google.Link)
		auth.GET("/google/url", strict, ctrl.Google.AuthorizeURL)
		auth.GET("/google/callback", ctrl.Google.Callback)

		// ── Lupa password (reset lewat email) ─────────────────────────────────
		// forgot & reset ditukar di keranjang auth (10/menit) karena keduanya
		// memicu efek samping (kirim email / ganti sandi + cabut sesi). validate
		// hanya baca status token, cukup keranjang API umum. Fitur mati (SMTP
		// kosong) dibalas 503 oleh service, bukan di sini.
		if ctrl.PasswordReset != nil {
			auth.POST("/forgot-password", strict, ctrl.PasswordReset.ForgotPassword)
			auth.POST("/reset-password", strict, ctrl.PasswordReset.ResetPassword)
			auth.GET("/reset-password/validate", ctrl.PasswordReset.ValidateResetToken)
		}
	}

	// ── Public: Discovery ────────────────────────────────────────────────────
	series := v1.Group("/series")
	{
		series.GET("", ctrl.Discover.ListSeries)
		series.GET("/:id", ctrl.Discover.GetSeries) // accepts numeric id or slug
		series.GET("/:id/episodes", ctrl.Discover.ListEpisodes)
	}
	v1.GET("/genres", ctrl.Discover.ListGenres)
	v1.GET("/public/genres", ctrl.Discover.ListGenres) // Flutter contract alias

	// ── Webhook (no auth - Midtrans calls this) ───────────────────────────────
	// Webhook punya keranjang sendiri supaya lonjakan notifikasi pembayaran
	// tidak memakan kuota reader, dan sebaliknya: reader tidak boleh membuat
	// Midtrans terkena 429 lalu stop mengirim notif.
	v1.POST("/webhooks/midtrans", middleware.Limit(middleware.BucketWebhook), ctrl.Wallet.MidtransWebhook)

	// ── Optional Auth: Public-friendly Reader & Leaderboard endpoints ────────
	passLim := middleware.Limit(middleware.BucketPasscode)
	optAuthed := v1.Group("", middleware.OptionalAuth())
	{
		optAuthed.GET("/episodes/:id/read", ctrl.Reading.ReadEpisode)
		optAuthed.POST("/reader/series/:id/verify-passcode", passLim, ctrl.Reading.VerifyPasscode)
		optAuthed.GET("/reader/profile/:userId", ctrl.Discover.GetPublicReaderProfile)
		optAuthed.GET("/reader/author/:id/profile", ctrl.Discover.GetAuthorProfile)
		optAuthed.GET("/leaderboard/top-xp", ctrl.Gam.GetCurrentLeaderboard)
		optAuthed.GET("/leaderboard/overview", ctrl.Gam.GetLeaderboardOverview)
		optAuthed.GET("/leaderboard/top-supporters", ctrl.Gam.GetTopSupporters)
		optAuthed.GET("/leaderboard/top-authors", ctrl.Gam.GetTopAuthors)
		optAuthed.GET("/leaderboard/rewards", ctrl.Gam.GetSeasonRewards)

		// Public Reader Discovery (enriched with continue_reading/personalized data if authenticated)
		searchLim := middleware.Limit(middleware.BucketSearch)
		optAuthed.GET("/reader/fyp", ctrl.Discover.GetFYP)
		optAuthed.GET("/reader/search", searchLim, ctrl.Discover.Search)
		optAuthed.GET("/reader/search/suggestions", searchLim, ctrl.Discover.GetSearchSuggestions)
		optAuthed.GET("/reader/series/:id", ctrl.Discover.GetSeries)
		optAuthed.GET("/reader/series/:id/episodes", ctrl.Discover.ListEpisodes)
		optAuthed.GET("/reader/series/:id/episodes/:episodeId", ctrl.Reading.ReadEpisodeNested)
		optAuthed.POST("/reader/series/:id/episodes/:episodeId/external-read", middleware.Limit(middleware.BucketTrack), ctrl.Reading.ExternalReadHandler(ctrl.DB))

		// Komentar episode bersifat publik (tamu boleh membaca), tetapi login
		// opsional penting: tanpa itu viewerID selalu 0 dan status is_liked
		// setiap komentar selalu false, sehingga like komentar tidak pernah
		// terlihat meski tersimpan.
		optAuthed.GET("/episodes/:id/comments", ctrl.Social.GetComments)
		if ctrl.ClassicReader != nil {
			optAuthed.GET("/reader/series/:id/masterlist", ctrl.ClassicReader.GetSeriesMasterlist)
			optAuthed.GET("/reader/panels/:panelUid/comments", ctrl.ClassicReader.ListPanelComments)
		}

		// Public Gamification discovery (guest sees full active catalog, auth sees personalized progress/earned)
		optAuthed.GET("/missions", ctrl.Gam.GetMissions)
		optAuthed.GET("/wallet/badges", ctrl.Gam.GetWalletBadges)
		optAuthed.GET("/gamification/badges", ctrl.Gam.GetAllBadges)
	}

	// ── Authenticated: Reader ────────────────────────────────────────────────
	authed := v1.Group("", middleware.Auth())
	authed.POST("/ws/ticket", middleware.Limit(middleware.BucketAPI), ctrl.Auth.IssueWebSocketTicket)
	writeLim := middleware.Limit(middleware.BucketWrite)
	finLim := middleware.Limit(middleware.BucketFinancial)
	{
		// Profile
		authed.GET("/user/profile", ctrl.Profile.GetProfile)
		authed.PUT("/user/profile", writeLim, ctrl.Profile.UpdateProfile)
		authed.POST("/user/profile", writeLim, ctrl.Profile.UpdateProfile)
		authed.POST("/user/profile/banner", middleware.Limit(middleware.BucketUpload), ctrl.Profile.UploadBanner)
		authed.DELETE("/user/profile/banner", writeLim, ctrl.Profile.DeleteBanner)
		authed.GET("/user/wallet", ctrl.Profile.GetWallet)

		// Reading
		authed.POST("/episodes/:id/progress", ctrl.Reading.UpdateProgress)
		authed.GET("/user/history", ctrl.Reading.GetHistory)

		// Social: follows - aksi follow/unfollow hanya untuk Reader (Author hanya punya Followers)
		authed.POST("/users/:id/follow", middleware.ReaderOnly(), writeLim, ctrl.Social.Follow)
		authed.DELETE("/users/:id/follow", middleware.ReaderOnly(), ctrl.Social.Unfollow)
		authed.GET("/users/:id/followers", ctrl.Social.GetFollowers)
		authed.GET("/users/:id/following", ctrl.Social.GetFollowing)

		// Social: bookmarks
		authed.POST("/series/:id/bookmark", writeLim, ctrl.Social.Bookmark)
		authed.DELETE("/series/:id/bookmark", writeLim, ctrl.Social.Unbookmark)
		authed.GET("/user/bookmarks", ctrl.Social.GetBookmarks)

		// Social: likes
		authed.POST("/series/:id/like", writeLim, ctrl.Social.LikeSeries)
		authed.POST("/episodes/:id/like", writeLim, ctrl.Social.ToggleEpisodeLike)

		// Social: comments
		authed.POST("/episodes/:id/comments", writeLim, ctrl.Social.CreateComment)
		authed.DELETE("/comments/:id", writeLim, ctrl.Social.DeleteComment)

		// Wallet & top-up
		authed.GET("/user/transactions", ctrl.Wallet.GetTransactions)
		authed.POST("/topup", finLim, ctrl.Wallet.CreateTopUp)
		authed.GET("/topup/:order_id", ctrl.Wallet.TopUpStatus)
		authed.POST("/topup/:order_id/proof", middleware.Limit(middleware.BucketUpload), ctrl.Wallet.UploadTopUpProof)
		authed.POST("/withdrawal", finLim, ctrl.Wallet.RequestWithdrawal)
		authed.GET("/user/withdrawals", ctrl.Wallet.GetWithdrawals)

		// ── Flutter contract aliases (Fase A) ────────────────────────────────
		// Reuse existing handlers under the paths the Flutter app expects.
		// Old paths above are kept so nothing breaks.

		// Wallet (consolidated balance + transactions)
		authed.GET("/wallet", ctrl.Wallet.GetWalletSummary)
		authed.GET("/reader/topup/history", ctrl.Wallet.GetTopupHistory)
		authed.POST("/reader/topup/create", finLim, ctrl.Wallet.CreateTopUp)
		authed.POST("/reader/topup/proof", middleware.Limit(middleware.BucketUpload), ctrl.Wallet.UploadTopUpProof)
		authed.GET("/reader/topup/packages", ctrl.Wallet.GetTopupPackages)
		authed.POST("/wallet/tip", finLim, ctrl.Wallet.SendTip)
		authed.GET("/wallet/daily-status", ctrl.Wallet.GetDailyStatus)
		authed.POST("/wallet/daily-reward", finLim, ctrl.Wallet.ClaimDailyReward)

		// Auth extras
		authed.POST("/auth/switch-role", writeLim, ctrl.Auth.SwitchRole)

		// Reader profile (self)
		authed.GET("/reader/profile", ctrl.Profile.Me)

		// Reader search history (user-scoped)
		authed.GET("/reader/search/history", ctrl.Discover.GetSearchHistory)
		authed.DELETE("/reader/search/history", ctrl.Discover.ClearSearchHistory)

		// Reader my comments
		authed.GET("/reader/my-comments", ctrl.Social.GetMyComments)

		// Comment like toggle
		authed.POST("/comments/:id/like", writeLim, ctrl.Social.ToggleCommentLike)

		// Reader reading & content
		authed.GET("/reader/history", ctrl.Reading.GetHistory)
		authed.POST("/reader/series/:id/like", writeLim, ctrl.Social.LikeSeries)
		authed.POST("/reader/series/:id/episodes/:episodeId/like", writeLim, ctrl.Social.ToggleEpisodeLikeNested)
		authed.POST("/reader/series/:id/episodes/:episodeId/progress", ctrl.Reading.UpdateProgress)

		// Sinkronisasi posisi baca AU lintas perangkat. Auto-save klien tetap
		// jalur utama; endpoint ini jaring pengamannya.
		if ctrl.AuProgress != nil {
			authed.GET("/reader/series/:id/episodes/:episodeId/au-progress", ctrl.AuProgress.Get)
			authed.PUT("/reader/series/:id/episodes/:episodeId/au-progress", writeLim, ctrl.AuProgress.Save)
		}
		if ctrl.ClassicReader != nil {
			authed.POST("/reader/panels/:panelUid/bookmark", writeLim, ctrl.ClassicReader.BookmarkPanel)
			authed.DELETE("/reader/panels/:panelUid/bookmark", writeLim, ctrl.ClassicReader.UnbookmarkPanel)
			authed.GET("/reader/bookmarks/panels", ctrl.ClassicReader.ListBookmarkedPanels)
			authed.POST("/reader/panels/:panelUid/comments", writeLim, ctrl.ClassicReader.CreatePanelComment)
			authed.DELETE("/reader/panel-comments/:commentId", writeLim, ctrl.ClassicReader.DeletePanelComment)
		}

		// Episode unlock / paywall
		authed.GET("/reader/episodes/unlocked", ctrl.Unlock.ListUnlocked)
		authed.POST("/reader/episodes/:id/unlock", finLim, ctrl.Unlock.Unlock)

		// Reader social - follow (self-scoped + toggle/check). Hanya mode Reader
		// yang boleh mengikuti Author; Author memakai /author/followers.
		authed.GET("/reader/following", middleware.ReaderOnly(), ctrl.Social.GetMyFollowing)
		authed.GET("/reader/followers", middleware.AuthorOnly(), ctrl.Social.GetMyFollowers)
		authed.POST("/reader/follow/:userId/toggle", middleware.ReaderOnly(), writeLim, ctrl.Social.ToggleFollow)
		authed.GET("/reader/follow/:userId/check", middleware.ReaderOnly(), ctrl.Social.CheckFollow)
		authed.POST("/reader/authors/:userId/follow", middleware.ReaderOnly(), writeLim, ctrl.Social.ToggleFollow)
		authed.DELETE("/reader/authors/:userId/follow", middleware.ReaderOnly(), writeLim, ctrl.Social.Unfollow)

		// Reader social - bookmarks (toggle/check)
		authed.GET("/reader/bookmarks", ctrl.Social.GetBookmarks)
		authed.POST("/reader/bookmarks/:seriesId/toggle", writeLim, ctrl.Social.ToggleBookmark)
		authed.GET("/reader/bookmarks/:seriesId/check", ctrl.Social.CheckBookmark)

		// Gamification aliases
		authed.GET("/gamification/daily-status", ctrl.Gam.DailyStatus)
		authed.POST("/missions/:missionId/claim", finLim, ctrl.Gam.ClaimMissionByParam)
		authed.POST("/missions/claim-all", finLim, ctrl.Gam.ClaimAllMissions)

		// Badges (Flutter & Web contract: /wallet/badges + /users/badges + /users/badges/:id/pin)
		authed.GET("/users/badges", ctrl.Gam.GetWalletBadges)
		authed.POST("/users/badges/:id/pin", writeLim, ctrl.Gam.PinBadge)
		authed.GET("/collections", ctrl.Collection.List)

		// Tier progress & Author Pro subscription (accessible to any authenticated reader or author)
		authed.GET("/wallet/tier-progress", ctrl.Gam.GetTierProgress)
		authed.GET("/pro/status", ctrl.AuthDash.AuthorProStatus)
		authed.POST("/pro/subscribe", finLim, ctrl.AuthDash.SubscribeAuthorPro)
		authed.GET("/author/pro/status", ctrl.AuthDash.AuthorProStatus)
		authed.POST("/author/pro/subscribe", finLim, ctrl.AuthDash.SubscribeAuthorPro)

		// Reports (user's own submissions)
		authed.POST("/reports", writeLim, ctrl.Social.CreateReport)
		authed.GET("/reports", ctrl.Social.GetMyReports)
		authed.DELETE("/reports/:id", writeLim, ctrl.Social.DeleteReport)

		// ── Notifications ────────────────────────────────────────────────────
		authed.GET("/notifications", ctrl.Notif.List)
		authed.GET("/notifications/unread-count", ctrl.Notif.UnreadCount)
		authed.POST("/notifications/read-all", ctrl.Notif.MarkAllRead)
		authed.POST("/notifications/cleanup", ctrl.Notif.Cleanup)
		// Klien memakai DELETE untuk aksi yang sama.
		authed.DELETE("/notifications/cleanup", ctrl.Notif.Cleanup)
		authed.GET("/notifications/preferences", ctrl.Notif.GetPreferences)
		authed.PUT("/notifications/preferences", ctrl.Notif.UpdatePreferences)
		// Klien Flutter mengirim PATCH; daftarkan alias supaya toggle preferensi
		// tidak jatuh ke 404.
		authed.PATCH("/notifications/preferences", ctrl.Notif.UpdatePreferences)

		// ── Device tokens (push perangkat) ────────────────────────────────────
		// Kerangka FCM: backend sudah menyimpan & meng-gate token, tapi pengirim
		// push-nya masih noop sampai kredensial Firebase masuk. Route statis
		// dipasang sebelum ":id/read" yang memakai parameter.
		authed.POST("/notifications/device-token", ctrl.DeviceToken.Register)
		authed.DELETE("/notifications/device-token", ctrl.DeviceToken.Unregister)
		authed.GET("/notifications/device-token", ctrl.DeviceToken.List)

		authed.POST("/notifications/:id/read", ctrl.Notif.MarkRead)

		// ── Collections (koleksi seri milik reader) ──────────────────────────
		authed.GET("/reader/collections", ctrl.Collection.List)
		authed.POST("/reader/collections", ctrl.Collection.Create)
		authed.GET("/reader/collections/:id", ctrl.Collection.Detail)
		authed.PUT("/reader/collections/:id", ctrl.Collection.Update)
		authed.DELETE("/reader/collections/:id", ctrl.Collection.Delete)
		authed.POST("/reader/collections/:id/series", ctrl.Collection.AddSeries)
		authed.DELETE("/reader/collections/:id/series/:seriesId", ctrl.Collection.RemoveSeries)
	}

	// ── Tracking (best-effort, dipanggil klien di root, bukan /api/v1) ─────────
	// Keranjang sendiri karena klien mengirim ini sering (setiap view/halaman)
	// dan kehilangan satu event tidak boleh memblokir aksi user.
	track := r.Group("/track", middleware.OptionalAuth(), middleware.Limit(middleware.BucketTrack))
	{
		track.POST("/read", middleware.Auth(), ctrl.Reading.TrackRead)
		track.POST("/view", ctrl.Reading.TrackView)
	}
	v1Track := v1.Group("/track", middleware.OptionalAuth(), middleware.Limit(middleware.BucketTrack))
	{
		v1Track.POST("/read", middleware.Auth(), ctrl.Reading.TrackRead)
		v1Track.POST("/view", ctrl.Reading.TrackView)
	}

	// ── Author ────────────────────────────────────────────────────────────────
	authorGroup := v1.Group("/author", middleware.Auth(), middleware.AuthorOnly())
	{
		if ctrl.AIStudio != nil {
			ai := ctrl.AIStudio
			authorGroup.GET("/episodes/:id/ai/state", ai.State)
			authorGroup.POST("/episodes/:id/ai/chat", writeLim, ai.Start("chat"))
			authorGroup.PUT("/episodes/:id/ai/blueprint", writeLim, ai.Blueprint)
			authorGroup.POST("/episodes/:id/ai/prepare", writeLim, ai.Start("generate"))
			authorGroup.POST("/episodes/:id/ai/inline-assist", writeLim, ai.Start("inline"))
			authorGroup.POST("/episodes/:id/ai/apply", writeLim, ai.Apply)
			authorGroup.POST("/episodes/:id/ai/undo", writeLim, ai.Undo)
			authorGroup.POST("/episodes/:id/ai/digest", writeLim, ai.Start("digest"))
			authorGroup.POST("/episodes/:id/ai/recap", writeLim, ai.Recap)
			authorGroup.POST("/episodes/:id/ai/attachments", middleware.Limit(middleware.BucketUpload), middleware.ConcurrencyThrottle(4), ai.Attachment)
			authorGroup.GET("/episodes/:id/ai/jobs/by-request/:requestId", ai.JobByRequest)
			authorGroup.GET("/episodes/:id/ai/jobs/:jobId", ai.Job)
			authorGroup.DELETE("/episodes/:id/ai/jobs/:jobId", writeLim, ai.Cancel)
			authorGroup.GET("/series/:id/ai/memory", ai.Memory)
			authorGroup.PATCH("/series/:id/ai/memory", writeLim, ai.SaveMemory)
		}
		// Kontrak skema AU Modern. Kedua UI (Flutter dan web) membacanya dari
		// sini supaya katalog adegan, aplikasi, dan batas kuota tidak pernah
		// berbeda antar UI.
		if ctrl.AuSchema != nil {
			authorGroup.GET("/au/schema", ctrl.AuSchema.Get)
		}
		authorGroup.GET("/series", ctrl.AuthSeries.ListMySeries)
		authorGroup.POST("/series", ctrl.AuthSeries.CreateSeries)
		authorGroup.GET("/series/:id", ctrl.AuthSeries.GetSeries)
		authorGroup.PUT("/series/:id", ctrl.AuthSeries.UpdateSeries)
		authorGroup.POST("/series/:id/publish", ctrl.AuthSeries.PublishSeries)
		authorGroup.DELETE("/series/:id", ctrl.AuthSeries.DeleteSeries)

		// Universe & Unified Cast (shared story worlds and cross-studio character import)
		if ctrl.AuthUniverse != nil {
			authorGroup.GET("/universes", ctrl.AuthUniverse.ListUniverses)
			authorGroup.POST("/universes", writeLim, ctrl.AuthUniverse.CreateUniverse)
			authorGroup.GET("/universes/:id", ctrl.AuthUniverse.GetUniverse)
			authorGroup.PUT("/universes/:id", writeLim, ctrl.AuthUniverse.UpdateUniverse)
			authorGroup.DELETE("/universes/:id", writeLim, ctrl.AuthUniverse.DeleteUniverse)
			authorGroup.GET("/universes/:id/characters", ctrl.AuthUniverse.ListUniverseCharacters)
			authorGroup.POST("/universes/:id/characters", writeLim, ctrl.AuthUniverse.UpsertUniverseCharacter)
			authorGroup.DELETE("/universes/:id/characters/:charKey", writeLim, ctrl.AuthUniverse.DeleteUniverseCharacter)
			authorGroup.GET("/cast-sources", ctrl.AuthUniverse.ListCastSources)
			authorGroup.POST("/series/:id/classic-characters/import", writeLim, ctrl.AuthUniverse.ImportClassicCharacters)
			authorGroup.POST("/series/:id/modern-characters/import", writeLim, ctrl.AuthUniverse.ImportModernCharacters)
		}

		// Dashboard & analitik author
		authorGroup.GET("/dashboard", ctrl.AuthDash.Dashboard)
		authorGroup.GET("/series-counts", ctrl.AuthDash.SeriesCounts)
		authorGroup.GET("/analytics/overview", ctrl.AuthDash.AnalyticsOverview)
		authorGroup.GET("/analytics/trend", ctrl.AuthDash.AnalyticsTrend)
		authorGroup.GET("/analytics/top-series", ctrl.AuthDash.TopSeries)
		authorGroup.GET("/analytics/top-episodes", ctrl.AuthDash.TopEpisodes)
		authorGroup.GET("/analytics/export", ctrl.AuthDash.ExportAnalytics)

		// Banner profil author (gambar disimpan di R2) & manajemen pengikut author.
		authorGroup.GET("/followers", ctrl.Social.GetMyFollowers)
		authorGroup.DELETE("/followers/:followerId", writeLim, ctrl.Social.RemoveMyFollower)
		authorGroup.POST("/banner", middleware.Limit(middleware.BucketUpload), ctrl.Profile.UploadBanner)
		authorGroup.DELETE("/banner", writeLim, ctrl.Profile.DeleteBanner)

		// Withdrawals & wallet (backward-compatible alias under /author, reuse wallet handlers)
		authorGroup.GET("/wallet", ctrl.Wallet.GetWalletSummary)
		authorGroup.GET("/withdrawals", ctrl.Wallet.GetWithdrawals)
		authorGroup.POST("/withdrawals", finLim, ctrl.Wallet.RequestWithdrawal)

		authorGroup.GET("/series/:id/episodes", ctrl.AuthEp.ListEpisodes)
		authorGroup.POST("/series/:id/episodes", ctrl.AuthEp.CreateEpisode)
		authorGroup.GET("/episodes/:id", ctrl.AuthEp.GetEpisode)
		authorGroup.POST("/episodes/check-external-url", middleware.Limit(middleware.BucketUpload), ctrl.AuthEp.CheckExternalURL)
		authorGroup.PUT("/episodes/:id", ctrl.AuthEp.UpdateEpisode)
		authorGroup.PATCH("/episodes/:id", ctrl.AuthEp.UpdateEpisode)
		authorGroup.POST("/episodes/:id/modern-studio/duplicate", ctrl.AuthEp.DuplicateModernStudio)
		authorGroup.GET("/episodes/:id/modern-studio", ctrl.AuthEp.GetModernStudio)
		authorGroup.PUT("/episodes/:id/modern-studio", ctrl.AuthEp.SaveModernStudio)
		authorGroup.POST("/episodes/:id/publish", ctrl.AuthEp.PublishEpisode)
		authorGroup.DELETE("/episodes/:id", ctrl.AuthEp.DeleteEpisode)

		// ── Upload halaman & musik (server memproses + mengompresi ke R2) ──────
		// Presign langsung dari klien sudah dihapus: file yang tidak lewat server
		// tidak pernah dikompresi dan tidak bisa dibatasi ukurannya.
		if ctrl.AuthUpload != nil {
			// Satu keranjang khusus unggah: tiap request bikin server membaca
			// seluruh file, sniff, kompresi/transcode, lalu PUT ke R2.
			authorGroup.POST("/uploads/media", middleware.ConcurrencyThrottle(16), middleware.Limit(middleware.BucketUpload), ctrl.AuthUpload.UploadMedia)
			authorGroup.GET("/uploads/limits", ctrl.AuthUpload.Limits)
			authorGroup.GET("/episodes/:id/pages", ctrl.AuthUpload.ListPages)
			authorGroup.POST("/episodes/:id/pages", ctrl.AuthUpload.CreatePage)
			authorGroup.DELETE("/pages/:id", ctrl.AuthUpload.DeletePage)
			authorGroup.PATCH("/episodes/:id/reorder", ctrl.AuthUpload.ReorderPages)
		} else {
			disabled := func(c *gin.Context) {
				helper.ServiceUnavailable(c, "penyimpanan objek (R2) tidak dikonfigurasi")
			}
			authorGroup.POST("/uploads/media", disabled)
			authorGroup.GET("/uploads/limits", disabled)
			authorGroup.GET("/episodes/:id/pages", disabled)
			authorGroup.POST("/episodes/:id/pages", disabled)
			authorGroup.DELETE("/pages/:id", disabled)
			authorGroup.PATCH("/episodes/:id/reorder", disabled)
		}

		// ── AU Classic Studio (Live-Linked Cast, Panels, Render Sync, ZIP) ────
		if ctrl.ClassicStudio != nil {
			authorGroup.GET("/classic/schema", ctrl.ClassicStudio.GetSchema)
			authorGroup.GET("/series/:id/classic-templates", ctrl.ClassicStudio.GetClassicTemplates)
			authorGroup.PUT("/series/:id/classic-templates", writeLim, ctrl.ClassicStudio.SaveClassicTemplates)
			authorGroup.GET("/series/:id/classic-characters", ctrl.ClassicStudio.ListCharacters)
			authorGroup.POST("/series/:id/classic-characters", writeLim, ctrl.ClassicStudio.UpsertCharacter)
			authorGroup.PUT("/series/:id/classic-characters/:charKey", writeLim, ctrl.ClassicStudio.UpdateCharacter)
			authorGroup.DELETE("/series/:id/classic-characters/:charKey", writeLim, ctrl.ClassicStudio.DeleteCharacter)
			authorGroup.GET("/series/:id/classic-assets", ctrl.ClassicStudio.ListSeriesAssets)
			authorGroup.POST("/series/:id/classic-assets", middleware.ConcurrencyThrottle(16), middleware.Limit(middleware.BucketUpload), ctrl.ClassicStudio.UploadSeriesAsset)
			authorGroup.DELETE("/series/:id/classic-assets/:assetId", writeLim, ctrl.ClassicStudio.DeleteSeriesAsset)
			authorGroup.GET("/episodes/:id/classic-studio", ctrl.ClassicStudio.GetEpisodeStudio)
			authorGroup.PUT("/episodes/:id/classic-settings", writeLim, ctrl.ClassicStudio.UpdateEpisodeSettings)
			authorGroup.GET("/episodes/:id/panels", ctrl.ClassicStudio.ListPanels)
			authorGroup.POST("/episodes/:id/panels", writeLim, ctrl.ClassicStudio.CreatePanel)
			authorGroup.POST("/episodes/:id/panels/upload-slides", writeLim, ctrl.ClassicStudio.UploadEpisodeSlides)
			authorGroup.PUT("/panels/:panelId", writeLim, ctrl.ClassicStudio.UpdatePanel)
			authorGroup.POST("/panels/:panelId/duplicate", writeLim, ctrl.ClassicStudio.DuplicatePanel)
			authorGroup.DELETE("/panels/:panelId", writeLim, ctrl.ClassicStudio.DeletePanel)
			authorGroup.PATCH("/episodes/:id/panels/reorder", writeLim, ctrl.ClassicStudio.ReorderPanels)
			authorGroup.POST("/episodes/:id/panels/move-overflow", writeLim, ctrl.ClassicStudio.MoveOverflowPanels)
			authorGroup.POST("/panels/:panelId/render-upload", middleware.ConcurrencyThrottle(16), middleware.Limit(middleware.BucketUpload), ctrl.ClassicStudio.RenderUploadPanel)
			authorGroup.GET("/episodes/:id/export-zip", ctrl.ClassicStudio.ExportEpisodeZip)
			authorGroup.GET("/episodes/:id/classic-backup", ctrl.ClassicStudio.ExportEpisodeBackup)
			authorGroup.POST("/episodes/:id/classic-restore", writeLim, ctrl.ClassicStudio.RestoreEpisodeBackup)
		}
	}

	// ── Admin ─────────────────────────────────────────────────────────────────
	adminGroup := v1.Group("/admin", middleware.Auth(), middleware.AdminOnly(), middleware.Limit(middleware.BucketAdmin))
	RegisterAdminRoutes(adminGroup, ctrl, ctrl.DB)

	// ── Gamification ─────────────────────────────────────────────────────────
	gam := v1.Group("/gamification", middleware.Auth())
	{
		gam.GET("/xp", ctrl.Gam.GetMyXP)
		gam.POST("/missions/claim", ctrl.Gam.ClaimMission)
		gam.GET("/badges/me", ctrl.Gam.GetMyBadges)
		gam.GET("/leaderboard", ctrl.Gam.GetCurrentLeaderboard)
		gam.GET("/leaderboard/:season_id", ctrl.Gam.GetSeasonLeaderboard)
		gam.GET("/season/active", ctrl.Gam.GetActiveSeason)
	}

	// ── Image Proxy (public, keranjang sendiri) ──────────────────────────────
	// Sengaja di luar /api/v1: halaman komik adalah traffic terbanyak sebuah
	// sesi baca, dan tidak boleh menghabiskan kuota JSON API.
	if ctrl.Image != nil {
		images := middleware.Limit(middleware.BucketImage)
		// Stats path must NOT share the /images/* catch-all prefix (Gin panics otherwise).
		r.GET("/image-cache/stats", middleware.Auth(), middleware.AdminOnly(), middleware.Limit(middleware.BucketAdmin), ctrl.Image.CacheStats)
		r.GET("/images/*filepath", images, middleware.OptionalAuth(), ctrl.Image.Serve)
		r.HEAD("/images/*filepath", images, middleware.OptionalAuth(), ctrl.Image.Serve)
	}
}
