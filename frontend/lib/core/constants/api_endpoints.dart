/// API endpoint constants for AU Reader V2
/// All endpoints are relative to ApiService.baseUrl (/api/v1/)
class ApiEndpoints {
  ApiEndpoints._();

  // ─── Auth ───
  // Base URL tidak didefinisikan di sini: ApiService memakai ApiConstants.baseUrl
  // yang dibaca dari .env, supaya host tidak pernah tertinggal dari konfigurasi.
  static const String register = 'auth/register';
  static const String login = 'auth/login';
  static const String logout = 'auth/logout';
  static const String me = 'auth/me';
  static const String updateProfile = 'auth/profile';
  static const String switchRole = 'auth/switch-role';

  // Google sign-in. Config lebih dulu ditanya (GET) supaya tombol bisa
  // disembunyikan tanpa menebak-nebak; POST menukar Google ID token dengan
  // session token yang sama seperti login email/password.
  static const String googleConfig = 'auth/google/config';
  static const String googleSignIn = 'auth/google';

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

  // ─── Daily Login XP ───
  static const String dailyLoginClaim = 'daily-login';
  static const String dailyLoginStatus = 'daily-login/status';

  // ─── Reader: FYP & Search ───
  static const String fyp = 'reader/fyp';
  static const String search = 'reader/search';

  // ─── Reader: Bookmarks ───
  static const String bookmarks = 'reader/bookmarks';
  static String bookmarkToggle(int seriesId) =>
      'reader/bookmarks/$seriesId/toggle';
  static String bookmarkCheck(int seriesId) =>
      'reader/bookmarks/$seriesId/check';

  // ─── Reader: Following ───
  static const String following = 'reader/following';
  static const String followers = 'reader/followers';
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

  // ─── Leaderboard ───
  static const String leaderboardOverview = 'leaderboard/overview';
  static const String leaderboardTopXp = 'leaderboard/top-xp';
  static const String leaderboardTopSupporters = 'leaderboard/top-supporters';
  static const String leaderboardTopAuthors = 'leaderboard/top-authors';
  static String leaderboardAuthorSupporters(int authorId) =>
      'leaderboard/author/$authorId/supporters';

  // ─── Reader Profile ───
  static const String readerProfile = 'reader/profile';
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
