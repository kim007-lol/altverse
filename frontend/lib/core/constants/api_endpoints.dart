/// API endpoint constants for AU Reader V2
/// All endpoints are relative to ApiService.baseUrl (/api/v1/)
class ApiEndpoints {
  static const deleteAccount = 'auth/account';
  static const wsTicket = 'ws/ticket';
  ApiEndpoints._();

  // ─── Auth ───
  // Base URL tidak didefinisikan di sini: ApiService memakai ApiConstants.baseUrl
  // yang dibaca dari .env, supaya host tidak pernah tertinggal dari konfigurasi.
  static const String register = 'auth/register';
  static const String login = 'auth/login';
  static const String logout = 'auth/logout';
  static const String me = 'auth/me';
  static const String updateProfile = 'auth/profile';
  static const String profileBanner = 'user/profile/banner';
  static String profileBannerForRole(String role) =>
      'user/profile/banner?profile_role=$role';
  static const String switchRole = 'auth/switch-role';

  /// Permintaan link reset password (publik, tanpa sesi). Backend menjawab 200
  /// dengan pesan yang sama baik email terdaftar maupun tidak
  /// (anti-enumeration); penggantian password terjadi di web app lewat link
  /// yang dikirim ke email, bukan di dalam app ini.
  static const String forgotPassword = 'auth/forgot-password';

  // Google sign-in. Config lebih dulu ditanya (GET) supaya tombol bisa
  // disembunyikan tanpa menebak-nebak; POST menukar Google ID token dengan
  // session token yang sama seperti login email/password.
  static const String googleConfig = 'auth/google/config';
  static const String googleSignIn = 'auth/google';
  static const String googleStatus = 'auth/google/status';
  static const String googleLink = 'auth/google/link';

  // ─── Public ───
  static const String genres = 'public/genres';

  // ─── Notifications ───
  static const String notifications = 'notifications';
  static const String notificationsUnreadCount = 'notifications/unread-count';
  static String notificationMarkRead(String id) => 'notifications/$id/read';
  static const String notificationMarkAllRead = 'notifications/read-all';

  // Device token push (Firebase FCM). Dipakai PushTokenService; belum ada
  // pemanggilnya selama Firebase belum dikonfigurasi.
  static const String notificationDeviceToken = 'notifications/device-token';

  // ─── Wallet & Gamification ───
  static const String wallet = 'wallet';
  static const String dailyReward = 'wallet/daily-reward';
  static const String dailyStatus = 'wallet/daily-status';
  static const String missions = 'missions';
  static String claimMission(String code) => 'missions/$code/claim';
  static const String tip = 'wallet/tip';
  static const String badges = 'wallet/badges';
  static String pinBadge(int id) => 'users/badges/$id/pin';
  static const String tierProgress = 'wallet/tier-progress';

  // ─── Episode Unlock ───
  static const String unlockedEpisodes = 'reader/episodes/unlocked';
  static String episodeUnlock(int episodeId) =>
      'reader/episodes/$episodeId/unlock';

  // ─── Comments (per episode) ───
  static String episodeComments(int episodeId) =>
      'episodes/$episodeId/comments';
  static String commentLike(int commentId) => 'comments/$commentId/like';
  static String deleteComment(int commentId) => 'comments/$commentId';
  static const String myComments = 'reader/my-comments';

  // ─── Reader: FYP & Search ───
  static const String fyp = 'reader/fyp';
  static const String search = 'reader/search';

  // ─── Reader: Bookmarks ───
  static const String bookmarks = 'reader/bookmarks';
  static String bookmarkToggle(int seriesId) =>
      'reader/bookmarks/$seriesId/toggle';
  static String bookmarkCheck(int seriesId) =>
      'reader/bookmarks/$seriesId/check';

  // ─── Reader: Following & Author Followers ───
  static const String following = 'reader/following';
  static const String followers = 'reader/followers';
  static const String authorFollowers = 'author/followers';
  static String authorRemoveFollower(int followerId) =>
      'author/followers/$followerId';
  static String userFollowers(int userId) => 'users/$userId/followers';
  static String userFollowing(int userId) => 'users/$userId/following';
  static String followToggle(int userId) => 'reader/follow/$userId/toggle';
  static String followCheck(int userId) => 'reader/follow/$userId/check';
  static String authorProfile(int userId) => 'reader/author/$userId/profile';

  // ─── Reader: Reading ───
  static const String readingHistory = 'reader/history';
  static String seriesDetail(int seriesId) => 'reader/series/$seriesId';
  static String seriesEpisodes(int seriesId) =>
      'reader/series/$seriesId/episodes';
  static String readEpisode(int seriesId, int episodeId) =>
      'reader/series/$seriesId/episodes/$episodeId';
  static String verifyPasscode(int seriesId) =>
      'reader/series/$seriesId/verify-passcode';
  static String updateProgress(int seriesId, int episodeId) =>
      'reader/series/$seriesId/episodes/$episodeId/progress';

  /// Sinkronisasi posisi baca AU lintas perangkat. Auto-save lokal tetap
  /// jalur utama; endpoint ini jaring pengamannya.
  static String auProgress(int seriesId, int episodeId) =>
      'reader/series/$seriesId/episodes/$episodeId/au-progress';
  static String modernProgressById(int seriesId, int episodeId) =>
      '${auProgress(seriesId, episodeId)}?by=id';
  static String readerSeriesMasterlist(dynamic seriesIdOrSlug) =>
      'reader/series/$seriesIdOrSlug/masterlist';
  static String readerPanelBookmark(String panelUid) =>
      'reader/panels/${Uri.encodeComponent(panelUid)}/bookmark';
  static String readerBookmarksPanels({int? seriesId, int limit = 20}) {
    final base = 'reader/bookmarks/panels?limit=$limit';
    return seriesId != null ? '$base&series_id=$seriesId' : base;
  }

  static String readerPanelComments(
    String panelUid, {
    int cursor = 0,
    int limit = 20,
  }) =>
      'reader/panels/${Uri.encodeComponent(panelUid)}/comments?cursor=$cursor&limit=$limit';
  static String readerPanelCommentDelete(int commentId) =>
      'reader/panel-comments/$commentId';
  static String likeToggle(int seriesId) => 'reader/series/$seriesId/like';
  static String episodeLikeToggle(int seriesId, int episodeId) =>
      'reader/series/$seriesId/episodes/$episodeId/like';

  // ─── Reader: Collections ───
  static const String collections = 'reader/collections';
  static String collectionDetail(int colId) => 'reader/collections/$colId';
  static String collectionAddSeries(int colId) =>
      'reader/collections/$colId/series';
  static String collectionRemoveSeries(int colId, int seriesId) =>
      'reader/collections/$colId/series/$seriesId';

  // ─── Author: Dashboard & Analytics ───
  static const String uploadBanner = 'author/banner';
  static const String deleteBanner = 'author/banner';
  static const String authorDashboard = 'author/dashboard';
  static const String authorProStatus = 'author/pro/status';

  /// Kontrak skema AU Modern. Diambil dari server supaya Studio app dan web
  /// memakai katalog adegan, aplikasi, dan batas kuota yang sama persis.
  static String authorModernStudio(int episodeId) =>
      'author/episodes/$episodeId/modern-studio';
  static const String authorAuSchema = 'author/au/schema';
  static const String auSchema = authorAuSchema;
  static const String authorProSubscribe = 'author/pro/subscribe';
  static const String authorAnalyticsOverview = 'author/analytics/overview';
  static const String authorAnalyticsTrend = 'author/analytics/trend';
  static const String authorAnalyticsTopSeries = 'author/analytics/top-series';
  static const String authorAnalyticsTopEpisodes =
      'author/analytics/top-episodes';
  static const String authorSeriesCounts = 'author/series-counts';

  // ─── Author: Series CRUD ───
  static const String authorSeries = 'author/series';
  static String authorSeriesUpdate(int seriesId) => 'author/series/$seriesId';
  static String authorSeriesPublish(int seriesId) =>
      'author/series/$seriesId/publish';

  // ─── Author: Episodes ───
  static String authorEpisodes(int seriesId) =>
      'author/series/$seriesId/episodes';
  static String authorEpisodeUpdate(int episodeId) =>
      'author/episodes/$episodeId';
  static String authorEpisodePublish(int episodeId) =>
      'author/episodes/$episodeId/publish';
  static String authorEpisodeDelete(int episodeId) =>
      'author/episodes/$episodeId';

  // ─── Author: Uploads + Pages ───
  // Aset episode dikirim ke backend sebagai multipart, bukan presigned PUT:
  // hanya lewat server file bisa disniff, dibatasi, dan dikompresi sebelum
  // masuk R2. Angka batasnya dibaca dari /uploads/limits, bukan di-hardcode.
  static const String authorUploadMedia = 'author/uploads/media';
  static const String authorUploadLimits = 'author/uploads/limits';
  static String authorPages(int episodeId) =>
      'author/episodes/$episodeId/pages';
  static String authorPageReplace(int pageId) => 'author/pages/$pageId';
  static String authorPageReorder(int episodeId) =>
      'author/episodes/$episodeId/reorder';
  static String authorPageDelete(int pageId) => 'author/pages/$pageId';

  // ─── Author: AU Classic iFake Studio v2 ───
  static const String authorClassicSchema = 'author/classic/schema';
  static String authorClassicCharacters(int seriesId) =>
      'author/series/$seriesId/classic-characters';
  static String authorClassicCharacterUpdate(int seriesId, String charKey) =>
      'author/series/$seriesId/classic-characters/$charKey';
  static String authorEpisodeClassicStudio(int episodeId) =>
      'author/episodes/$episodeId/classic-studio';
  static String authorEpisodeClassicSettings(int episodeId) =>
      'author/episodes/$episodeId/classic-settings';
  static String authorEpisodeClassicPanels(int episodeId) =>
      'author/episodes/$episodeId/panels';
  static String authorClassicPanel(String panelUid) =>
      'author/panels/$panelUid';
  static String authorClassicPanelDuplicate(String panelUid) =>
      'author/panels/$panelUid/duplicate';
  static String authorEpisodeClassicPanelsReorder(int episodeId) =>
      'author/episodes/$episodeId/panels/reorder';
  static String authorEpisodeClassicMoveOverflow(int episodeId) =>
      'author/episodes/$episodeId/panels/move-overflow';
  static String authorClassicPanelRenderUpload(String panelUid) =>
      'author/panels/$panelUid/render-upload';
  static String authorEpisodeExportZip(int episodeId) =>
      'author/episodes/$episodeId/export-zip';
  static String authorSeriesClassicAssets(int seriesId) =>
      'author/series/$seriesId/classic-assets';
  static String authorSeriesClassicAssetDelete(int seriesId, int assetId) =>
      'author/series/$seriesId/classic-assets/$assetId';
  static String authorEpisodeClassicUploadSlides(int episodeId) =>
      'author/episodes/$episodeId/panels/upload-slides';
  static String authorEpisodeClassicBackup(int episodeId) =>
      'author/episodes/$episodeId/classic-backup';
  static String authorEpisodeClassicRestore(int episodeId) =>
      'author/episodes/$episodeId/classic-restore';

  // ─── Author: Universe & Unified Cast (Fase 3) ───
  static const String authorUniverses = 'author/universes';
  static String authorUniverseDetail(int universeId) =>
      'author/universes/$universeId';
  static String authorUniverseCharacters(int universeId) =>
      'author/universes/$universeId/characters';
  static String authorUniverseCharacterDelete(int universeId, String charKey) =>
      'author/universes/$universeId/characters/${Uri.encodeComponent(charKey)}';
  static const String authorCastSources = 'author/cast-sources';
  static String authorClassicCharactersImport(int seriesId) =>
      'author/series/$seriesId/classic-characters/import';
  static String authorModernCharactersImport(int seriesId) =>
      'author/series/$seriesId/modern-characters/import';

  // ─── Leaderboard ───
  static const String leaderboardOverview = 'leaderboard/overview';
  static const String leaderboardTopXp = 'leaderboard/top-xp';
  static const String leaderboardTopSupporters = 'leaderboard/top-supporters';
  static const String leaderboardTopAuthors = 'leaderboard/top-authors';
  static String leaderboardAuthorSupporters(int authorId) =>
      'leaderboard/author/$authorId/supporters';

  // ─── Reader Profile ───
  static String readerProfilePublic(int userId) => 'reader/profile/$userId';

  // ─── Search Suggestions & History ───
  static const String searchSuggestions = 'reader/search/suggestions';
  static const String searchHistory = 'reader/search/history';
  static const String clearSearchHistory = 'reader/search/history';

  // ─── Notification Preferences & Cleanup ───
  static const String notificationPreferences = 'notifications/preferences';
  static const String notificationCleanup = 'notifications/cleanup';

  // ─── Reports ───
  static const String reports = 'reports';
  static const String reportReasons = 'reports/reasons';
  static String reportDetail(int id) => 'reports/$id';

  // ─── Analytics Export ───
  static const String analyticsExport = 'author/analytics/export';
  static const String analyticsEngagement = 'author/analytics/engagement';

  // ─── Gamification ───
  static const String gamificationDailyStatus = 'gamification/daily-status';
  static const String claimAllMissions = 'missions/claim-all';

  // ─── Top-Up (Reader) ───
  static const String topupPackages = 'reader/topup/packages';
  static const String topupHistory = 'reader/topup/history';
  static const String topupCreate = 'reader/topup/create';
  static String topupStatus(String orderId) => 'topup/$orderId';
  static String topupProof(String orderId) => 'topup/$orderId/proof';

  // ─── Withdrawal (Author) ───
  static const String withdrawals = 'author/withdrawals';
}
