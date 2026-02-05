import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../gamification/screens/leaderboard_screen.dart';
import '../../shared/providers/notification_provider.dart';
import '../../shared/widgets/author_tier_badge.dart';
import '../../shared/widgets/guest_auth_prompt.dart';
import '../widgets/add_to_folder_sheet.dart';
import '../widgets/reader_load_error.dart';
import 'activity_screen.dart';
import 'author_profile_screen.dart';
import 'library_screen.dart';
import 'missions_screen.dart';
import 'search_screen.dart';
import 'series_detail_screen.dart';

class ReaderHomeScreen extends StatefulWidget {
  const ReaderHomeScreen({super.key});

  @override
  State<ReaderHomeScreen> createState() => _ReaderHomeScreenState();
}

class _ReaderHomeScreenState extends State<ReaderHomeScreen>
    with WidgetsBindingObserver, AutomaticKeepAliveClientMixin<ReaderHomeScreen> {
  @override
  bool get wantKeepAlive => true;

  Map<String, dynamic> _data = {};
  bool _isLoading = true;
  bool _hasError = false;

  // Carousel
  final PageController _carouselController = PageController();
  Timer? _carouselTimer;
  static const Duration _carouselInterval = Duration(seconds: 5);
  final ValueNotifier<int> _carouselIndex = ValueNotifier<int>(0);

  bool _appIsVisible = true;
  double _devicePixelRatio = 1.0;
  double _screenLogicalWidth = 0;
  ModalRoute<dynamic>? _homeRoute;

  int _thumbDecodeWidth(double logicalWidth) =>
      (logicalWidth * _devicePixelRatio).ceil().clamp(48, 1200);

  // Filters & interactive Home states (matching Web 5-block Comic layout)
  String _selectedFormat = 'all'; // 'all' | 'modern' | 'classic'
  String _shelfTab = 'latest'; // 'latest' | 'new' | 'for_you'
  bool _expandMobileTop10 = false;

  final Set<int> _followingAuthors = {};
  final Set<int> _togglingAuthors = {};

  List<dynamic> _filterByFormat(List<dynamic> list) {
    return list.where((item) {
      if (item is! Map) return false;
      if (item['deleted_at'] != null) return false;
      final inner = item['series'];
      if (inner is Map && inner['deleted_at'] != null) return false;
      if (_selectedFormat == 'all') return true;
      final t = (item['au_type'] ?? (inner is Map ? inner['au_type'] : null) ?? 'classic')
          .toString()
          .toLowerCase();
      return t == _selectedFormat;
    }).toList();
  }

  List<dynamic> _dedupeFallbackPool() {
    final combined = <dynamic>[
      ...((_data['featured'] as List?) ?? const []),
      ...((_data['trending'] as List?) ?? const []),
      ...((_data['recommended'] as List?) ?? const []),
      ...((_data['latest'] as List?) ?? const []),
      ...((_data['new_releases'] as List?) ?? const []),
    ];
    final seen = <dynamic>{};
    final out = <dynamic>[];
    for (final item in combined) {
      if (item is Map && item['id'] != null && seen.add(item['id'])) {
        out.add(item);
      }
    }
    return out;
  }

  void _syncInitialFollowing(Map<String, dynamic> payload) {
    final authors = payload['popular_authors'];
    if (authors is! List) return;
    _followingAuthors.clear();
    for (final a in authors) {
      if (a is Map && a['is_following'] == true) {
        final id = _asInt(a['id']);
        if (id != null) _followingAuthors.add(id);
      }
    }
  }

  int? _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '');
  }

  double _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0;
  }

  String _formatCompact(dynamic raw) {
    final n = _asInt(raw) ?? 0;
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }

  String _firstGenre(Map<dynamic, dynamic> s) {
    final genres = s['genres'];
    if (genres is List && genres.isNotEmpty) {
      final first = genres.first;
      if (first is String) return first;
      if (first is Map && first['name'] != null) return first['name'].toString();
    }
    final single = s['genre'];
    if (single is String && single.trim().isNotEmpty) return single.trim();
    return '';
  }

  String _authorLabel(Map<dynamic, dynamic> s, AppStrings str) {
    final a = s['author'];
    if (a is Map) {
      final pn = a['pen_name']?.toString().trim();
      if (pn != null && pn.isNotEmpty) return pn;
      final dn = a['display_name']?.toString().trim();
      if (dn != null && dn.isNotEmpty) return dn;
      final n = a['name']?.toString().trim();
      if (n != null && n.isNotEmpty) return n;
    }
    final direct = s['author_name']?.toString().trim();
    if (direct != null && direct.isNotEmpty) return direct;
    return str.tr('AltVerse Creator', 'Kreator AltVerse');
  }

  String? _coverUrlOf(Map<dynamic, dynamic> s) {
    final raw = s['cover_url'] ?? s['cover_image'] ?? s['thumbnail_url'];
    if (raw == null || raw.toString().trim().isEmpty) return null;
    return ApiService.getImageUrl(raw.toString());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final cached = ApiService.getCached(ApiEndpoints.fyp);
    if (cached != null && cached.success && cached.payload is Map) {
      _data = Map<String, dynamic>.from(cached.payload as Map);
      _syncInitialFollowing(_data);
      _isLoading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startCarouselTimer();
      });
    }
    _fetchHome();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.read<AuthProvider>().isLoggedIn) {
        context.read<NotificationProvider>().fetchUnreadCount();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    _screenLogicalWidth = MediaQuery.sizeOf(context).width;
    _homeRoute = ModalRoute.of(context);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _carouselTimer?.cancel();
    _carouselController.dispose();
    _carouselIndex.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed;
    if (visible == _appIsVisible) return;
    _appIsVisible = visible;
    if (visible) {
      _startCarouselTimer();
    } else {
      _carouselTimer?.cancel();
      _carouselTimer = null;
    }
  }

  bool _carouselIsOnScreen() {
    if (!_appIsVisible) return false;
    final visibility = context.findAncestorWidgetOfExactType<Visibility>();
    if (visibility != null && !visibility.visible) return false;
    final route = _homeRoute;
    if (route != null && !route.isCurrent) return false;
    return true;
  }

  List<dynamic> _currentFeaturedList() {
    final rawFeatured = (_data['featured'] as List?) ?? const [];
    final base = rawFeatured.isNotEmpty
        ? rawFeatured
        : ((_data['trending'] as List?) ?? _dedupeFallbackPool()).take(5).toList();
    return _filterByFormat(base).take(6).toList();
  }

  Future<void> _fetchHome() async {
    if (mounted) setState(() => _hasError = false);
    try {
      final res = await ApiService.get(ApiEndpoints.fyp, forceRefresh: true);
      if (!mounted) return;
      if (res.success && res.payload is Map) {
        final parsed = res.payload is Map<String, dynamic>
            ? res.payload as Map<String, dynamic>
            : Map<String, dynamic>.from(res.payload as Map);
        setState(() {
          _data = parsed;
          _syncInitialFollowing(parsed);
          _isLoading = false;
        });
        _startCarouselTimer();
      } else {
        setState(() {
          _isLoading = false;
          if (_data.isEmpty) _hasError = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (_data.isEmpty) _hasError = true;
        });
      }
    }
  }

  void _startCarouselTimer() {
    final featured = _currentFeaturedList();
    _carouselTimer?.cancel();
    if (featured.length <= 1) return;
    _carouselTimer = Timer.periodic(_carouselInterval, (_) {
      if (!mounted || !_carouselIsOnScreen() || !_carouselController.hasClients) return;
      final list = _currentFeaturedList();
      if (list.length <= 1) return;
      final next = (_carouselIndex.value + 1) % list.length;
      _carouselController.animateToPage(
        next,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeInOut,
      );
    });
  }

  void _onFormatSelected(String format) {
    if (_selectedFormat == format) return;
    setState(() {
      _selectedFormat = format;
      _expandMobileTop10 = false;
    });
    _carouselIndex.value = 0;
    if (_carouselController.hasClients) {
      _carouselController.jumpToPage(0);
    }
    _startCarouselTimer();
  }

  void _openSeries(int seriesId) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SeriesDetailScreen(seriesId: seriesId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    final fallbackPool = _dedupeFallbackPool();
    final featured = _currentFeaturedList();
    final continueReading = _filterByFormat((_data['continue_reading'] as List?) ?? const []);
    final rawTrending = (_data['trending'] as List?) ?? const [];
    final trending = _filterByFormat(rawTrending.isNotEmpty ? rawTrending : fallbackPool)
        .take(10)
        .toList();

    final rawLatest = (_data['latest'] as List?) ?? const [];
    final rawNew = (_data['new_releases'] as List?) ?? const [];
    final rawRecommended = (_data['recommended'] as List?) ?? const [];
    final latest = _filterByFormat(rawLatest.isNotEmpty ? rawLatest : fallbackPool);
    final newReleases = _filterByFormat(rawNew.isNotEmpty ? rawNew : fallbackPool);
    final recommended = _filterByFormat(rawRecommended.isNotEmpty ? rawRecommended : fallbackPool);

    final shelfItems = _shelfTab == 'latest'
        ? latest
        : _shelfTab == 'new'
            ? newReleases
            : recommended;

    return Scaffold(
      backgroundColor: tokens.background,
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: tokens.accent))
          : _hasError
              ? ReaderLoadError(message: s.homeLoadErrorMessage, onRetry: _fetchHome)
              : RefreshIndicator(
                  color: tokens.accent,
                  onRefresh: _fetchHome,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: SafeArea(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1200),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Header: Home [AU] + Missions + Notifications (No Home search bar)
                              PopPageHeader(
                                title: s.navHome,
                                subtitle: s.tr(
                                  'Find your next favorite AU story',
                                  'Temukan cerita AU favoritmu berikutnya',
                                ),
                                badge: PopTag(
                                  label: 'AU',
                                  backgroundColor: tokens.accent,
                                  textColor: AppTheme.onColor(tokens.accent),
                                  fontSize: 10,
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    PopPanel(
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(builder: (_) => const MissionsScreen()),
                                      ),
                                      padding: const EdgeInsets.all(8),
                                      borderRadius: tokens.buttonRadius,
                                      shadowOffset: const Offset(2, 2),
                                      backgroundColor: tokens.surfaceAlt,
                                      child: Icon(
                                        Icons.star_rounded,
                                        color: Colors.amber[600],
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    PopPanel(
                                      onTap: () {
                                        if (!requireAuthForAction(
                                          context,
                                          actionEn: 'view notifications and activity',
                                          actionId: 'melihat notifikasi dan aktivitas',
                                        )) {
                                          return;
                                        }
                                        final notifProvider = context.read<NotificationProvider>();
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(builder: (_) => const ActivityScreen()),
                                        ).then((_) {
                                          if (mounted) notifProvider.fetchUnreadCount();
                                        });
                                      },
                                      padding: const EdgeInsets.all(8),
                                      borderRadius: tokens.buttonRadius,
                                      shadowOffset: const Offset(2, 2),
                                      backgroundColor: tokens.surfaceAlt,
                                      child: Consumer<NotificationProvider>(
                                        builder: (context, notifProvider, _) {
                                          if (notifProvider.unreadCount > 0) {
                                            return Badge(
                                              label: Text(
                                                notifProvider.unreadCount > 99
                                                    ? '99+'
                                                    : notifProvider.unreadCount.toString(),
                                              ),
                                              child: Icon(
                                                Icons.notifications_none_rounded,
                                                color: tokens.textPrimary,
                                                size: 20,
                                              ),
                                            );
                                          }
                                          return Icon(
                                            Icons.notifications_none_rounded,
                                            color: tokens.textPrimary,
                                            size: 20,
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              // Format Filter Pills
                              _buildFormatFilter(tokens, s),
                              const SizedBox(height: 14),

                              // 1. Webtoon-Style Featured Hero Carousel Banner
                              if (featured.isNotEmpty) ...[
                                _buildFeaturedCarousel(featured, tokens, s),
                                const SizedBox(height: 22),
                              ],

                              // 2. Slim Continue Reading Strip (up to 3 recent reads)
                              if (continueReading.isNotEmpty) ...[
                                _buildContinueReadingBlock(continueReading, tokens, s),
                                const SizedBox(height: 22),
                              ],

                              // 3. Top 10 Trending - Comic/Webtoon Vertical Ranked Chart
                              _buildTopTenChartBlock(trending, tokens, s),
                              const SizedBox(height: 24),

                              // 4. Story Shelf - Unified Tabbed Multi-Row Comic Grid
                              _buildStoryShelfBlock(shelfItems, tokens, s),
                              const SizedBox(height: 24),

                              // 5. Popular Creators
                              _buildPopularAuthors(theme, tokens, s),
                              const SizedBox(height: 24),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
    );
  }

  // ─── Format Filter ───
  Widget _buildFormatFilter(AppThemeTokens tokens, AppStrings s) {
    final items = [
      {'key': 'all', 'label': s.allFormats, 'icon': Icons.apps_rounded},
      {'key': 'modern', 'label': s.auModernFormat, 'icon': Icons.smartphone_rounded},
      {'key': 'classic', 'label': s.auClassicFormat, 'icon': Icons.forum_outlined},
    ];
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final it = items[i];
          final active = _selectedFormat == it['key'];
          return GestureDetector(
            onTap: () => _onFormatSelected(it['key'] as String),
            child: PopTag(
              label: it['label'] as String,
              icon: it['icon'] as IconData,
              backgroundColor: active ? tokens.accent : tokens.surfaceAlt,
              textColor: active ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
              borderColor: active ? tokens.accent : tokens.border,
              fontSize: 10.5,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            ),
          );
        },
      ),
    );
  }

  // ─── 1. Webtoon-Style Featured Hero Carousel Banner ───
  Widget _buildFeaturedCarousel(
    List<dynamic> featured,
    AppThemeTokens tokens,
    AppStrings s,
  ) {
    final isWide = _screenLogicalWidth >= 640;
    final bannerHeight = isWide ? 316.0 : 300.0;
    final bannerDecodeWidth = _thumbDecodeWidth(_screenLogicalWidth - 40);

    return Column(
      children: [
        SizedBox(
          height: bannerHeight,
          child: PageView.builder(
            controller: _carouselController,
            itemCount: featured.length,
            onPageChanged: (i) {
              _carouselIndex.value = i;
              _startCarouselTimer();
            },
            itemBuilder: (_, i) {
              final item = featured[i] as Map;
              final seriesId = _asInt(item['id']);
              final coverUrl = _coverUrlOf(item);
              final genre = _firstGenre(item);
              final auType = (item['au_type'] ?? 'classic').toString().toLowerCase();
              final authorName = _authorLabel(item, s);
              final views = _formatCompact(item['total_views'] ?? item['views_count'] ?? 0);
              final likes = _formatCompact(item['total_likes'] ?? item['likes_count'] ?? 0);
              final epCount =
                  _asInt(item['episodes_count'] ?? item['last_episode_number']) ?? 0;
              final synopsis = (item['synopsis'] ?? item['description'] ?? '').toString().trim();

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: PopPanel(
                  onTap: seriesId == null ? null : () => _openSeries(seriesId),
                  color: const Color(0xFF14110F),
                  borderRadius: tokens.cardRadius + 4,
                  padding: EdgeInsets.zero,
                  shadowOffset: const Offset(4, 4),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Background artwork: crisp cover on mobile, atmospheric blur on wide
                      if (coverUrl != null)
                        isWide
                            ? ImageFiltered(
                                imageFilter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                                child: Opacity(
                                  opacity: 0.55,
                                  child: Image.network(
                                    coverUrl,
                                    fit: BoxFit.cover,
                                    cacheWidth: bannerDecodeWidth,
                                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                                  ),
                                ),
                              )
                            : Image.network(
                                coverUrl,
                                fit: BoxFit.cover,
                                alignment: Alignment.topCenter,
                                cacheWidth: bannerDecodeWidth,
                                errorBuilder: (_, _, _) => Container(color: const Color(0xFF1D1814)),
                              ),

                      // Smooth readability gradient scrim
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: isWide ? Alignment.centerLeft : Alignment.topCenter,
                              end: isWide ? Alignment.centerRight : Alignment.bottomCenter,
                              stops: isWide ? const [0.0, 0.55, 1.0] : const [0.0, 0.45, 1.0],
                              colors: isWide
                                  ? [
                                      const Color(0xEB120E0B),
                                      const Color(0xBF120E0B),
                                      const Color(0x8C120E0B),
                                    ]
                                  : [
                                      const Color(0x33120E0B),
                                      const Color(0x99120E0B),
                                      const Color(0xF5120E0B),
                                    ],
                            ),
                          ),
                        ),
                      ),

                      // Foreground content
                      Padding(
                        padding: EdgeInsets.all(isWide ? 22 : 16),
                        child: Row(
                          crossAxisAlignment:
                              isWide ? CrossAxisAlignment.center : CrossAxisAlignment.end,
                          children: [
                            if (isWide && coverUrl != null) ...[
                              Container(
                                width: 175,
                                height: 242,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: Colors.white30, width: 2),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black54,
                                      blurRadius: 18,
                                      offset: Offset(0, 8),
                                    ),
                                  ],
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Image.network(
                                  coverUrl,
                                  fit: BoxFit.cover,
                                  cacheWidth: _thumbDecodeWidth(180),
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.menu_book_rounded,
                                    color: Colors.white54,
                                    size: 40,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 22),
                            ],
                            Expanded(
                              child: Column(
                                mainAxisAlignment: isWide
                                    ? MainAxisAlignment.center
                                    : MainAxisAlignment.end,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      PopTag(
                                        label: s.tr('FEATURED', 'UNGGULAN'),
                                        icon: Icons.auto_awesome_rounded,
                                        backgroundColor: tokens.accent,
                                        textColor: AppTheme.onColor(tokens.accent),
                                        borderColor: Colors.transparent,
                                        fontSize: 9,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                      ),
                                      PopTag(
                                        label: auType == 'modern' ? 'AU MODERN' : 'AU CLASSIC',
                                        icon: auType == 'modern'
                                            ? Icons.smartphone_rounded
                                            : Icons.forum_outlined,
                                        backgroundColor: Colors.white.withAlpha(36),
                                        textColor: Colors.white,
                                        borderColor: Colors.white30,
                                        fontSize: 9,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                      ),
                                      if (genre.isNotEmpty)
                                        PopTag(
                                          label: genre,
                                          backgroundColor: Colors.black.withAlpha(130),
                                          textColor: Colors.white,
                                          borderColor: Colors.white24,
                                          fontSize: 9,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    item['title']?.toString() ?? s.tr('Untitled', 'Tanpa Judul'),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: tokens.displayFamily,
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: isWide ? 24 : 20,
                                      height: 1.15,
                                      letterSpacing: -0.4,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        '${s.tr('by', 'oleh')} $authorName',
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.visibility_outlined,
                                            color: Colors.white70,
                                            size: 13,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            views,
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.favorite_rounded,
                                            color: Color(0xFFFB7185),
                                            size: 13,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            likes,
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (epCount > 0)
                                        Text(
                                          s.tr('$epCount Eps', '$epCount Ep'),
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                    ],
                                  ),
                                  if (synopsis.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      synopsis,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      PopButton(
                                        text: s.tr('Read Now', 'Baca Sekarang'),
                                        icon: Icons.menu_book_rounded,
                                        height: 38,
                                        fontSize: 12,
                                        isFullWidth: false,
                                        padding: const EdgeInsets.symmetric(horizontal: 14),
                                        onPressed: seriesId == null
                                            ? null
                                            : () => _openSeries(seriesId),
                                      ),
                                      const SizedBox(width: 8),
                                      GestureDetector(
                                        onTap: seriesId == null
                                            ? null
                                            : () => AddToFolderSheet.show(
                                                  context,
                                                  seriesId: seriesId,
                                                  title: item['title']?.toString() ??
                                                      s.tr('Untitled', 'Tanpa Judul'),
                                                  coverUrl: item['cover_url']?.toString(),
                                                ),
                                        child: Container(
                                          height: 38,
                                          padding: const EdgeInsets.symmetric(horizontal: 12),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withAlpha(32),
                                            borderRadius:
                                                BorderRadius.circular(tokens.controlRadius),
                                            border: Border.all(color: Colors.white38, width: 1.2),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.create_new_folder_outlined,
                                                color: Colors.white,
                                                size: 16,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                s.tr('Folder', 'Folder'),
                                                style: TextStyle(
                                                  fontFamily: tokens.displayFamily,
                                                  color: Colors.white,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (featured.length > 1) ...[
          const SizedBox(height: 10),
          ValueListenableBuilder<int>(
            valueListenable: _carouselIndex,
            builder: (context, current, _) => Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                featured.length,
                (i) => GestureDetector(
                  onTap: () {
                    if (_carouselController.hasClients) {
                      _carouselController.animateToPage(
                        i,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                      );
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: i == current ? 24 : 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: i == current ? tokens.accent : tokens.border.withAlpha(80),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ─── 2. Slim Continue Reading Strip (up to 3 items) ───
  Widget _buildContinueReadingBlock(
    List<dynamic> items,
    AppThemeTokens tokens,
    AppStrings s,
  ) {
    final visible = items.take(3).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PopSectionTitle(
            title: s.homeContinueReading,
            icon: Icons.history_rounded,
            trailing: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LibraryScreen(initialTab: 0)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.tr('View Library', 'Buka Koleksi'),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: tokens.accent,
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 16, color: tokens.accent),
                ],
              ),
            ),
          ),
          LayoutBuilder(
            builder: (_, constraints) {
              if (constraints.maxWidth >= 720) {
                return Row(
                  children: [
                    for (int i = 0; i < visible.length; i++) ...[
                      Expanded(child: _buildContinueCard(visible[i] as Map, tokens, s)),
                      if (i < visible.length - 1) const SizedBox(width: 10),
                    ],
                  ],
                );
              }
              return Column(
                children: [
                  for (int i = 0; i < visible.length; i++) ...[
                    _buildContinueCard(visible[i] as Map, tokens, s),
                    if (i < visible.length - 1) const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildContinueCard(
    Map<dynamic, dynamic> item,
    AppThemeTokens tokens,
    AppStrings s,
  ) {
    final seriesMap = item['series'] is Map ? item['series'] as Map : item;
    final coverUrl = _coverUrlOf(item) ?? _coverUrlOf(seriesMap);
    final title = (item['title'] ?? seriesMap['title'] ?? s.tr('Untitled', 'Tanpa Judul')).toString();
    final epNum = item['episode_number'] ?? item['last_episode_number'];
    final epLabel = epNum != null
        ? 'Episode $epNum'
        : (item['last_episode']?.toString() ?? 'Episode 1');
    final progress = _asDouble(item['progress_percentage'] ?? item['progress']).clamp(0.0, 100.0);
    final sid = _asInt(item['series_id'] ?? seriesMap['id'] ?? item['id']);

    return PopPanel(
      onTap: sid == null ? null : () => _openSeries(sid),
      padding: const EdgeInsets.all(10),
      shadowOffset: const Offset(2.5, 2.5),
      borderRadius: tokens.cardRadius,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 66,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.controlRadius - 2),
              color: tokens.surfaceAlt,
              border: Border.all(color: tokens.border, width: 1.2),
            ),
            clipBehavior: Clip.antiAlias,
            child: coverUrl != null
                ? Image.network(
                    coverUrl,
                    fit: BoxFit.cover,
                    cacheWidth: _thumbDecodeWidth(56),
                    errorBuilder: (_, _, _) => Icon(
                      Icons.menu_book_rounded,
                      size: 20,
                      color: tokens.textSecondary,
                    ),
                  )
                : Icon(Icons.menu_book_rounded, size: 20, color: tokens.textSecondary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  epLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (progress > 0 ? progress : 6) / 100,
                          minHeight: 6,
                          backgroundColor: tokens.surfaceAlt,
                          valueColor: AlwaysStoppedAnimation(tokens.accent),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${progress.round()}%',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: tokens.accent,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.play_arrow_rounded, size: 15, color: AppTheme.onColor(tokens.accent)),
                const SizedBox(width: 2),
                Text(
                  s.tr('Continue', 'Lanjut'),
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.onColor(tokens.accent),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── 3. Top 10 Trending (Comic/Webtoon Multi-Row Vertical Ranked Chart) ───
  Widget _buildTopTenChartBlock(
    List<dynamic> trending,
    AppThemeTokens tokens,
    AppStrings s,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PopSectionTitle(
            title: s.tr('Top 10 Trending', 'Top 10 Populer'),
            icon: Icons.local_fire_department_rounded,
            iconColor: Colors.amber[600],
            trailing: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SearchScreen(initialSort: 'trending')),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.tr('View All', 'Lihat Semua'),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: tokens.accent,
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 16, color: tokens.accent),
                ],
              ),
            ),
          ),
          if (trending.isEmpty)
            PopPanel(
              padding: const EdgeInsets.all(20),
              shadowOffset: const Offset(2, 2),
              child: Center(
                child: Text(
                  s.tr(
                    'No trending stories match this format yet.',
                    'Belum ada cerita populer untuk format ini.',
                  ),
                  style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (_, constraints) {
                final isWide = constraints.maxWidth >= 680;
                if (isWide) {
                  final left = trending.take(5).toList();
                  final right = trending.skip(5).take(5).toList();
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            for (int i = 0; i < left.length; i++) ...[
                              _buildRankedRow(left[i] as Map, i + 1, tokens, s),
                              if (i < left.length - 1) const SizedBox(height: 10),
                            ],
                          ],
                        ),
                      ),
                      if (right.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            children: [
                              for (int i = 0; i < right.length; i++) ...[
                                _buildRankedRow(right[i] as Map, i + 6, tokens, s),
                                if (i < right.length - 1) const SizedBox(height: 10),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  );
                }

                final visible = _expandMobileTop10 ? trending : trending.take(5).toList();
                return Column(
                  children: [
                    for (int i = 0; i < visible.length; i++) ...[
                      _buildRankedRow(visible[i] as Map, i + 1, tokens, s),
                      if (i < visible.length - 1) const SizedBox(height: 9),
                    ],
                    if (trending.length > 5) ...[
                      const SizedBox(height: 10),
                      PopButton(
                        text: _expandMobileTop10
                            ? s.tr('Show Top 5 Only', 'Tampilkan Top 5 Saja')
                            : s.tr('Show Ranks #6 - #10', 'Lihat Peringkat #6 - #10'),
                        icon: _expandMobileTop10
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        isPrimary: false,
                        height: 42,
                        fontSize: 12.5,
                        onPressed: () =>
                            setState(() => _expandMobileTop10 = !_expandMobileTop10),
                      ),
                    ],
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildRankedRow(
    Map<dynamic, dynamic> sMap,
    int rank,
    AppThemeTokens tokens,
    AppStrings str,
  ) {
    final seriesId = _asInt(sMap['id']);
    final coverUrl = _coverUrlOf(sMap);
    final auType = (sMap['au_type'] ?? 'classic').toString().toLowerCase();
    final isModern = auType == 'modern';
    final genre = _firstGenre(sMap);
    final authorName = _authorLabel(sMap, str);
    final views = _formatCompact(sMap['total_views'] ?? sMap['views_count'] ?? 0);
    final likes = _formatCompact(sMap['total_likes'] ?? sMap['likes_count'] ?? 0);
    final lastEp = _asInt(sMap['last_episode_number'] ?? sMap['episodes_count']) ?? 0;

    Color rankBg = tokens.surfaceAlt;
    Color rankFg = tokens.textSecondary;
    if (rank == 1) {
      rankBg = const Color(0xFFFBBF24);
      rankFg = const Color(0xFF18181B);
    } else if (rank == 2) {
      rankBg = const Color(0xFFCBD5E1);
      rankFg = const Color(0xFF18181B);
    } else if (rank == 3) {
      rankBg = const Color(0xFFB45309);
      rankFg = Colors.white;
    }

    return PopPanel(
      onTap: seriesId == null ? null : () => _openSeries(seriesId),
      padding: const EdgeInsets.all(10),
      shadowOffset: const Offset(2.5, 2.5),
      borderRadius: tokens.cardRadius,
      child: Row(
        children: [
          // Rank Number Pill
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: rankBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tokens.border, width: 1.4),
            ),
            child: Center(
              child: Text(
                '$rank',
                style: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: rankFg,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // 3:4 Cover Thumbnail
          Container(
            width: 50,
            height: 68,
            decoration: BoxDecoration(
              color: tokens.surfaceAlt,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tokens.border, width: 1.2),
            ),
            clipBehavior: Clip.antiAlias,
            child: coverUrl != null
                ? Image.network(
                    coverUrl,
                    fit: BoxFit.cover,
                    cacheWidth: _thumbDecodeWidth(54),
                    errorBuilder: (_, _, _) => Icon(
                      Icons.menu_book_rounded,
                      size: 20,
                      color: tokens.textSecondary,
                    ),
                  )
                : Icon(Icons.menu_book_rounded, size: 20, color: tokens.textSecondary),
          ),
          const SizedBox(width: 12),
          // Metadata
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isModern ? tokens.accent : tokens.surfaceAlt,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: isModern ? tokens.accent : tokens.border,
                          width: 1,
                        ),
                      ),
                      child: Text(
                        isModern ? 'AU MODERN' : 'AU CLASSIC',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          color: isModern ? AppTheme.onColor(tokens.accent) : tokens.textSecondary,
                        ),
                      ),
                    ),
                    if (genre.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: tokens.surfaceAlt,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: tokens.border, width: 1),
                        ),
                        child: Text(
                          genre,
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    if (lastEp > 0)
                      Text(
                        'EP. $lastEp',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: tokens.accent,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  sMap['title']?.toString() ?? str.tr('Untitled', 'Tanpa Judul'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${str.tr('by', 'oleh')} $authorName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.visibility_outlined, size: 12, color: tokens.textSecondary),
                    const SizedBox(width: 3),
                    Text(
                      views,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.favorite_rounded, size: 12, color: Color(0xFFF43F5E)),
                    const SizedBox(width: 3),
                    Text(
                      likes,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── 4. Story Shelf (Unified Tabbed Multi-Row Comic Grid) ───
  Widget _buildStoryShelfBlock(
    List<dynamic> shelfItems,
    AppThemeTokens tokens,
    AppStrings s,
  ) {
    final tabs = [
      {'key': 'latest', 'label': s.tr('Latest Updates', 'Update Terbaru'), 'icon': Icons.bolt_rounded},
      {'key': 'new', 'label': s.homeNewReleases, 'icon': Icons.auto_awesome_rounded},
      {'key': 'for_you', 'label': s.homeRecommendedForYou, 'icon': Icons.rocket_launch_rounded},
    ];
    final viewAllSort = _shelfTab == 'for_you' ? 'popular' : 'new';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PopSectionTitle(
            title: s.tr('Story Shelf', 'Rak Cerita'),
            icon: Icons.menu_book_rounded,
            trailing: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SearchScreen(initialSort: viewAllSort)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.tr('View All', 'Lihat Semua'),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: tokens.accent,
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 16, color: tokens.accent),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: tabs.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final tab = tabs[idx];
                final active = _shelfTab == tab['key'];
                return GestureDetector(
                  onTap: () => setState(() => _shelfTab = tab['key'] as String),
                  child: PopTag(
                    label: tab['label'] as String,
                    icon: tab['icon'] as IconData,
                    backgroundColor: active ? tokens.accent : tokens.surfaceAlt,
                    textColor: active ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
                    borderColor: active ? tokens.accent : tokens.border,
                    fontSize: 10.5,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          if (shelfItems.isEmpty)
            PopPanel(
              padding: const EdgeInsets.all(20),
              shadowOffset: const Offset(2, 2),
              child: Center(
                child: Text(
                  s.tr(
                    'No stories in this shelf for the selected format yet.',
                    'Belum ada cerita di rak ini untuk format yang dipilih.',
                  ),
                  style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (_, constraints) {
                final w = constraints.maxWidth;
                final cols = w >= 1000
                    ? 5
                    : w >= 760
                        ? 4
                        : w >= 520
                            ? 3
                            : 2;
                final visible = shelfItems.take(10).toList();
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: visible.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 14,
                    childAspectRatio: 0.56,
                  ),
                  itemBuilder: (_, idx) =>
                      _buildComicGridCard(visible[idx] as Map, tokens, s),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildComicGridCard(
    Map<dynamic, dynamic> series,
    AppThemeTokens tokens,
    AppStrings s,
  ) {
    final seriesId = _asInt(series['id']);
    final coverUrl = _coverUrlOf(series);
    final title = series['title']?.toString() ?? s.tr('Untitled', 'Tanpa Judul');
    final authorName = _authorLabel(series, s);
    final genre = _firstGenre(series);
    final isModern = (series['au_type'] ?? 'classic').toString().toLowerCase() == 'modern';
    final epNum = _asInt(series['last_episode_number'] ?? series['episodes_count']) ?? 0;
    final views = _formatCompact(series['total_views'] ?? series['views_count'] ?? 0);
    final likes = _formatCompact(series['total_likes'] ?? series['likes_count'] ?? 0);

    return PopPanel(
      onTap: seriesId == null ? null : () => _openSeries(seriesId),
      padding: EdgeInsets.zero,
      borderRadius: tokens.cardRadius,
      shadowOffset: const Offset(3, 3),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 3:4 Cover Artwork
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  color: tokens.surfaceAlt,
                  child: coverUrl != null
                      ? Image.network(
                          coverUrl,
                          fit: BoxFit.cover,
                          cacheWidth: _thumbDecodeWidth(200),
                          errorBuilder: (_, _, _) => Center(
                            child: Icon(
                              Icons.menu_book_rounded,
                              color: tokens.textSecondary,
                              size: 30,
                            ),
                          ),
                        )
                      : Center(
                          child: Icon(
                            Icons.menu_book_rounded,
                            color: tokens.textSecondary,
                            size: 30,
                          ),
                        ),
                ),
                // Top-left Format & Episode Badges
                Positioned(
                  top: 6,
                  left: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PopTag(
                        label: isModern ? 'MODERN' : 'CLASSIC',
                        icon: isModern ? Icons.smartphone_rounded : Icons.forum_outlined,
                        fontSize: 8,
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        backgroundColor: isModern ? tokens.accent : tokens.surface.withAlpha(235),
                        textColor: isModern ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
                      ),
                      if (epNum > 0) ...[
                        const SizedBox(height: 3),
                        PopTag(
                          label: 'EP. $epNum',
                          fontSize: 7.5,
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          backgroundColor: Colors.black.withAlpha(175),
                          textColor: Colors.white,
                          borderColor: Colors.white24,
                        ),
                      ],
                    ],
                  ),
                ),
                // Top-right Save to Folder button
                if (seriesId != null)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: GestureDetector(
                      onTap: () => AddToFolderSheet.show(
                        context,
                        seriesId: seriesId,
                        title: title,
                        coverUrl: series['cover_url']?.toString(),
                      ),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.black.withAlpha(155),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white24, width: 1),
                        ),
                        child: const Icon(
                          Icons.create_new_folder_outlined,
                          color: Colors.white,
                          size: 15,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Footer Meta
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: tokens.textPrimary,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${s.tr('by', 'oleh')} $authorName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: tokens.textSecondary),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (genre.isNotEmpty)
                      Expanded(
                        child: Text(
                          genre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: tokens.accent,
                          ),
                        ),
                      )
                    else
                      const Spacer(),
                    Icon(Icons.visibility_outlined, size: 11, color: tokens.textSecondary),
                    const SizedBox(width: 2),
                    Text(
                      views,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 5),
                    const Icon(Icons.favorite_rounded, size: 11, color: Color(0xFFF43F5E)),
                    const SizedBox(width: 2),
                    Text(
                      likes,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── 5. Popular Creators Section ───
  Widget _buildPopularAuthors(ThemeData theme, AppThemeTokens tokens, AppStrings s) {
    final authors = (_data['popular_authors'] as List?) ?? const [];
    if (authors.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: PopSectionTitle(
            title: s.homePopularAuthors,
            icon: Icons.draw_rounded,
            trailing: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LeaderboardScreen(initialTab: 2)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.tr('Creator Rankings', 'Peringkat Kreator'),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: tokens.accent,
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 16, color: tokens.accent),
                ],
              ),
            ),
          ),
        ),
        SizedBox(
          height: 196,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemExtent: 152,
            itemCount: authors.length.clamp(0, 8),
            itemBuilder: (_, i) => _buildAuthorCard(authors[i], theme),
          ),
        ),
      ],
    );
  }

  Widget _buildAuthorCard(dynamic author, ThemeData theme) {
    final tokens = AppTheme.tokensOf(context);
    final id = _asInt(author['id']);
    final penName = (author['pen_name'] as String?)?.trim();
    final name = (author['name'] as String?)?.trim();
    final username = (author['username'] as String?)?.trim();
    final displayName = (penName != null && penName.isNotEmpty)
        ? penName
        : (name != null && name.isNotEmpty)
            ? name
            : (username != null && username.isNotEmpty)
                ? username
                : 'Author';

    final tier = author['author_tier'] as String?;
    final t = (tier ?? 'bronze').toLowerCase();
    final isPro = author['is_author_pro'] == true;
    final avatarUrl =
        author['avatar_url'] != null ? ApiService.getImageUrl(author['avatar_url']) : null;
    final isFollowing = id != null && _followingAuthors.contains(id);
    final isBusy = id != null && _togglingAuthors.contains(id);

    final authProv = context.watch<AuthProvider>();
    final canFollowAsReader = !authProv.isLoggedIn || authProv.role == 'reader';
    final isOwnCard = id != null && _asInt(authProv.user?['id']) == id;

    BoxDecoration avatarBorder;
    if (isPro) {
      avatarBorder = const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [Color(0xFFF43F5E), Color(0xFFFB923C), Color(0xFFF59E0B)],
        ),
      );
    } else if (t == 'diamond') {
      avatarBorder = const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [Color(0xFF22D3EE), Color(0xFF06B6D4), Color(0xFF3B82F6)],
        ),
      );
    } else if (t == 'gold') {
      avatarBorder = const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [Color(0xFFFDE68A), Color(0xFFF59E0B), Color(0xFFD97706)],
        ),
      );
    } else if (t == 'silver') {
      avatarBorder = const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [Color(0xFFF8FAFC), Color(0xFFCBD5E1), Color(0xFF94A3B8)],
        ),
      );
    } else {
      avatarBorder = BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFB45309), width: 1.8),
      );
    }

    return GestureDetector(
      onTap: () {
        if (id != null) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => AuthorProfileScreen(authorId: id)),
          );
        }
      },
      child: PopPanel(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        padding: const EdgeInsets.all(12),
        shadowOffset: const Offset(3, 3),
        borderRadius: tokens.cardRadius,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: avatarBorder,
              child: CircleAvatar(
                radius: 28,
                backgroundColor: tokens.surfaceAlt,
                backgroundImage: avatarUrl != null
                    ? ResizeImage(NetworkImage(avatarUrl), width: _thumbDecodeWidth(56))
                    : null,
                child: avatarUrl == null
                    ? Text(
                        displayName.isNotEmpty ? displayName[0].toUpperCase() : 'A',
                        style: AppTheme.fontDisplay(
                          context,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: tokens.textPrimary,
                        ),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                if (tier != null) ...[
                  const SizedBox(width: 4),
                  AuthorTierBadge(tier: tier, size: 16),
                ],
              ],
            ),
            if (canFollowAsReader && !isOwnCard) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 30,
                child: OutlinedButton(
                  onPressed: (id != null && !isBusy) ? () => _toggleAuthorFollow(id) : null,
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    backgroundColor: isFollowing ? tokens.surfaceAlt : tokens.accent,
                    foregroundColor:
                        isFollowing ? tokens.textPrimary : AppTheme.onColor(tokens.accent),
                    side: BorderSide(color: tokens.border, width: tokens.borderWidth),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                    ),
                  ),
                  child: isBusy
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: isFollowing
                                ? tokens.textPrimary
                                : AppTheme.onColor(tokens.accent),
                          ),
                        )
                      : Text(
                          isFollowing
                              ? context.strings.followingStatus
                              : context.strings.followAction,
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _toggleAuthorFollow(int authorId) async {
    if (!requireAuthForAction(
      context,
      actionEn: 'follow creators',
      actionId: 'mengikuti kreator',
    )) {
      return;
    }
    if (_togglingAuthors.contains(authorId)) return;
    final wasFollowing = _followingAuthors.contains(authorId);

    setState(() {
      _togglingAuthors.add(authorId);
      wasFollowing ? _followingAuthors.remove(authorId) : _followingAuthors.add(authorId);
    });

    try {
      final res = await ApiService.post(ApiEndpoints.followToggle(authorId), body: {});
      if (!mounted) return;
      final following = (res.success && res.payload is Map)
          ? (res.payload['following'] ?? !wasFollowing)
          : wasFollowing;
      setState(() =>
          following == true ? _followingAuthors.add(authorId) : _followingAuthors.remove(authorId));
    } catch (_) {
      if (mounted) {
        setState(() =>
            wasFollowing ? _followingAuthors.add(authorId) : _followingAuthors.remove(authorId));
      }
    } finally {
      if (mounted) setState(() => _togglingAuthors.remove(authorId));
    }
  }
}
