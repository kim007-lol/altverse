import 'package:flutter_dotenv/flutter_dotenv.dart';

class ApiConstants {
  // Fallback disamakan dengan default backend Go (port 8080).
  // Nilai sebenarnya selalu diambil dari .env; emulator Android memakai
  // 10.0.2.2 lewat API_BASE_URL.
  static String get baseUrl {
    const defineUrl = String.fromEnvironment('API_BASE_URL');
    if (defineUrl.trim().isNotEmpty) {
      return defineUrl.trim();
    }
    final envUrl = dotenv.isInitialized ? dotenv.env['API_BASE_URL'] : null;
    if (envUrl != null && envUrl.trim().isNotEmpty) {
      return envUrl.trim();
    }
    return 'https://api.altverse.web.id/api/v1';
  }

  static String get imageBaseUrl {
    const defineUrl = String.fromEnvironment('API_IMAGE_URL');
    if (defineUrl.trim().isNotEmpty) {
      return defineUrl.trim();
    }
    final envUrl = dotenv.isInitialized ? dotenv.env['API_IMAGE_URL'] : null;
    if (envUrl != null && envUrl.trim().isNotEmpty) {
      return envUrl.trim();
    }
    return 'https://api.altverse.web.id';
  }

  /// Public URL Cloudflare R2 (default ke Public Development URL bucket `aureader`,
  /// otomatis beralih bila `R2_PUBLIC_URL` diganti ke custom domain produksi).
  static const String defaultR2PublicUrl =
      'https://img.altverse.web.id';

  static String get r2PublicUrl {
    const defineUrl = String.fromEnvironment('R2_PUBLIC_URL');
    if (defineUrl.trim().isNotEmpty) {
      return defineUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    }
    final raw = dotenv.isInitialized ? dotenv.env['R2_PUBLIC_URL'] : null;
    final url = (raw != null && raw.trim().isNotEmpty)
        ? raw.trim()
        : defaultR2PublicUrl;
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  static const String defaultWebAppUrl = 'https://altverse.web.id';

  static String get webAppUrl {
    const defineUrl = String.fromEnvironment('WEB_APP_URL');
    final envUrl = dotenv.isInitialized ? dotenv.env['WEB_APP_URL'] : null;
    final candidate = defineUrl.trim().isNotEmpty
        ? defineUrl.trim()
        : (envUrl != null && envUrl.trim().isNotEmpty
            ? envUrl.trim()
            : defaultWebAppUrl);
    return candidate.endsWith('/')
        ? candidate.substring(0, candidate.length - 1)
        : candidate;
  }

  static String _cleanEpisodeSegment(dynamic episodeNumberOrId) {
    if (episodeNumberOrId is int) return episodeNumberOrId.toString();
    if (episodeNumberOrId is double) {
      if (episodeNumberOrId == episodeNumberOrId.roundToDouble()) {
        return episodeNumberOrId.toInt().toString();
      }
      return episodeNumberOrId.toString();
    }
    final raw = (episodeNumberOrId ?? '').toString().trim();
    if (raw.endsWith('.0') && raw.length > 2) {
      final whole = raw.substring(0, raw.length - 2);
      if (int.tryParse(whole) != null) return whole;
    }
    return raw;
  }

  static String seriesShareUrl(dynamic slugOrId, {int? fallbackId}) {
    final primary = (slugOrId ?? '').toString().trim();
    final ref = primary.isNotEmpty
        ? primary
        : (fallbackId != null && fallbackId > 0 ? '$fallbackId' : '');
    if (ref.isEmpty) return webAppUrl;
    return '$webAppUrl/series/${Uri.encodeComponent(ref)}';
  }

  static String episodeShareUrl(
    dynamic seriesSlugOrId,
    dynamic episodeNumberOrId, {
    int? fallbackSeriesId,
    int? fallbackEpisodeId,
    String? panelUid,
  }) {
    final sPrimary = (seriesSlugOrId ?? '').toString().trim();
    final sRef = sPrimary.isNotEmpty
        ? sPrimary
        : (fallbackSeriesId != null && fallbackSeriesId > 0
            ? '$fallbackSeriesId'
            : '');
    final ePrimary = _cleanEpisodeSegment(episodeNumberOrId);
    final eRef = ePrimary.isNotEmpty
        ? ePrimary
        : (fallbackEpisodeId != null && fallbackEpisodeId > 0
            ? '$fallbackEpisodeId'
            : '');
    if (sRef.isEmpty || eRef.isEmpty) {
      return seriesShareUrl(sRef, fallbackId: fallbackSeriesId);
    }
    final base =
        '$webAppUrl/series/${Uri.encodeComponent(sRef)}/${Uri.encodeComponent(eRef)}';
    final uid = (panelUid ?? '').trim();
    if (uid.isEmpty) return base;
    return '$base?panel=${Uri.encodeQueryComponent(uid)}';
  }

  static String authorProfileShareUrl(int authorId) =>
      '$webAppUrl/author-profile/$authorId';

  static String readerProfileShareUrl(int userId) => '$webAppUrl/u/$userId';
  

  // Auth endpoints
  static const String login = '/auth/login';
  static const String register = '/auth/register';
  static const String logout = '/auth/logout';
  static const String me = '/auth/me';
  static const String updateProfile = '/auth/profile';
  static const String switchRole = '/auth/switch-role';
  
  // Reader endpoints
  static const String fyp = '/reader/fyp';
  static const String search = '/reader/search';
  static const String searchSuggestions = '/reader/search/suggestions';
  static const String searchHistory = '/reader/search/history';
  static const String readingHistory = '/reader/history';
  static const String bookmarks = '/reader/bookmarks';
  static const String collections = '/reader/collections';
  static const String unlockedEpisodes = '/reader/episodes/unlocked';
  static const String myComments = '/reader/my-comments';
  static const String following = '/reader/following';
  static const String followers = '/reader/followers';
  static const String authorFollowers = '/author/followers';
  static String removeAuthorFollower(int followerId) => '/author/followers/$followerId';
  static String userFollowers(int userId) => '/users/$userId/followers';
  static String userFollowing(int userId) => '/users/$userId/following';
  
  // Series & Episodes
  static String seriesDetail(int seriesId) => '/reader/series/$seriesId';
  static String readEpisode(int seriesId, int episodeId) => '/reader/series/$seriesId/episodes/$episodeId';
  static String toggleSeriesLike(int seriesId) => '/reader/series/$seriesId/like';
  static String toggleEpisodeLike(int seriesId, int episodeId) => '/reader/series/$seriesId/episodes/$episodeId/like';
  static String updateProgress(int seriesId, int episodeId) => '/reader/series/$seriesId/episodes/$episodeId/progress';
  static String unlockEpisode(int episodeId) => '/reader/episodes/$episodeId/unlock';
  
  // Bookmarks & Collections
  static String toggleBookmark(int seriesId) => '/reader/bookmarks/$seriesId/toggle';
  static String checkBookmark(int seriesId) => '/reader/bookmarks/$seriesId/check';
  static String collectionDetail(int collectionId) => '/reader/collections/$collectionId';
  static String addToCollection(int collectionId) => '/reader/collections/$collectionId/series';
  static String removeFromCollection(int collectionId, int seriesId) => '/reader/collections/$collectionId/series/$seriesId';
  
  // Follow
  static String toggleFollow(int userId) => '/reader/follow/$userId/toggle';
  static String checkFollow(int userId) => '/reader/follow/$userId/check';
  static String publicProfile(int userId) => '/reader/profile/$userId';
  static String authorProfile(int userId) => '/reader/author/$userId/profile';
  
  // Comments
  static String episodeComments(int episodeId) => '/episodes/$episodeId/comments';
  static String toggleCommentLike(int commentId) => '/comments/$commentId/like';
  static String deleteComment(int commentId) => '/comments/$commentId';
  
  // Wallet
  static const String wallet = '/wallet';
  static const String dailyStatus = '/wallet/daily-status';
  static const String badges = '/wallet/badges';
  static const String tierProgress = '/wallet/tier-progress';
  
  // Missions
  static const String missions = 'missions';
  static String claimMission(int missionId) => 'missions/$missionId/claim';
  static const String claimAllMissions = 'missions/claim-all';
  
  // Gamification
  static const String gamificationDailyStatus = '/gamification/daily-status';
  
  // Leaderboard
  static const String leaderboardOverview = '/leaderboard/overview';
  static String authorSupporters(int authorId) => '/leaderboard/author/$authorId/supporters';

  // Notifications
  static const String notifications = '/notifications';
  static String markRead(String notificationId) => '/notifications/$notificationId/read';
  static const String notificationPreferences = '/notifications/preferences';

  // Reports
  static const String reports = '/reports';
  static String reportDetail(int reportId) => '/reports/$reportId';
  
  // Author endpoints
  static const String authorDashboard = '/author/dashboard';
  static const String authorSeriesCounts = '/author/series-counts';
  static const String authorSeries = '/author/series';
  static String authorSeriesDetail(int seriesId) => '/author/series/$seriesId';
  static String publishSeries(int seriesId) => '/author/series/$seriesId/publish';
  static String seriesEpisodes(int seriesId) => '/author/series/$seriesId/episodes';
  static String updateEpisode(int episodeId) => '/author/episodes/$episodeId';
  static String deleteEpisode(int episodeId) => '/author/episodes/$episodeId';
  static String publishEpisode(int episodeId) => '/author/episodes/$episodeId/publish';
  
  // Pages
  // generateSignedUrl dihapus: upload halaman/musik kini lewat
  // POST /author/uploads/media (multipart) supaya server bisa memaksa
  // kompresi + batas ukuran sebelum file masuk R2.
  static const String uploadMedia = '/author/uploads/media';
  static String episodePages(int episodeId) => '/author/episodes/$episodeId/pages';
  static String reorderPages(int episodeId) => '/author/episodes/$episodeId/reorder';
  static String replacePage(int pageId) => '/author/pages/$pageId';
  static String deletePage(int pageId) => '/author/pages/$pageId';
  
  // Analytics. Semua endpoint analytics didefinisikan di api_endpoints.dart
  // (authorAnalytics*) supaya hanya ada satu sumber dan tidak ada duplikat.

  // Top-Up (Reader)
  static const String topupPackages = '/reader/topup/packages';
  static const String topupHistory = '/reader/topup/history';
  static const String topupCreate = '/reader/topup/create';
  // Status dibaca via GET /topup/{order_id}; endpoint POST check-status tidak
  // pernah ada di backend.
  static String topupStatus(String orderId) => '/topup/$orderId';
  static String topupProof(String orderId) => '/topup/$orderId/proof';
  
  // Withdrawal (Author)
  static const String withdrawals = '/author/withdrawals';
}
