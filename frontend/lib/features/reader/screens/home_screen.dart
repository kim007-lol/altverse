import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import 'activity_screen.dart';
import 'series_detail_screen.dart';
import 'author_profile_screen.dart';
import 'package:provider/provider.dart';
import '../../shared/providers/notification_provider.dart';
import '../../shared/widgets/author_tier_badge.dart';
import 'missions_screen.dart';
import 'search_screen.dart';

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

  // Carousel
  final PageController _carouselController = PageController();
  Timer? _carouselTimer;
  static const Duration _carouselInterval = Duration(seconds: 5);

  /// Index carousel sebagai ValueNotifier: dulu tiap tick 5 detik memanggil
  /// setState sehingga SELURUH home (semua section + semua gambar) rebuild
  /// hanya untuk memindahkan titik indikator. Sekarang hanya dots-nya.
  final ValueNotifier<int> _carouselIndex = ValueNotifier<int>(0);

  /// App sedang di foreground (dari WidgetsBindingObserver).
  bool _appIsVisible = true;

  /// Piksel fisik per logical pixel + lebar layar logis, diambil sekali per
  /// perubahan media query. Dipakai untuk ukuran decode thumbnail.
  double _devicePixelRatio = 1.0;
  double _screenLogicalWidth = 0;

  /// Referensi rute Home, dipakai untuk mengecek `isCurrent` dari dalam timer
  /// (bukan lewat lookup konteks di luar build).
  ModalRoute<dynamic>? _homeRoute;

  /// Lebar decode bitmap thumbnail, disamakan dengan ukuran fisik kotaknya.
  /// Hanya sisi LEBAR yang dibatasi: kalau lebar dan tinggi sekaligus diisi,
  /// ResizeImage (ResizeImagePolicy.exact) meregangkan bitmap ke kotak target
  /// dan cover akan terlihat gepeng. Menahan satu sisi menjaga rasio aspek.
  int _thumbDecodeWidth(double logicalWidth) =>
      (logicalWidth * _devicePixelRatio).ceil().clamp(48, 1200);

  // Popular Authors follow state. The FYP payload doesn't carry per-viewer
  // follow status, so cards start as "Follow" and reconcile with the server
  // response after the first tap.
  final Set<int> _followingAuthors = {};
  final Set<int> _togglingAuthors = {};
  String _selectedFormat = 'all';

  List<dynamic> _filterByFormat(List<dynamic> list) {
    if (_selectedFormat == 'all') return list;
    return list.where((item) {
      if (item is! Map) return true;
      final t = (item['au_type'] ?? 'classic').toString().toLowerCase();
      return t == _selectedFormat;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final cached = ApiService.getCached(ApiEndpoints.fyp);
    if (cached != null && cached.success && cached.payload is Map) {
      _data = Map<String, dynamic>.from(cached.payload as Map);
      _isLoading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startCarouselTimer();
      });
    }
    _fetchHome();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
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

  /// Timer carousel dihentikan saat app tidak di foreground; dilanjutkan lagi
  /// ketika resume. Tanpa ini animasi terus berjalan di background.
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

  /// Home jarang sendirian: MasterScreen menaruh tab-tab reader di dalam
  /// IndexedStack, dan setiap child dibungkus Visibility(visible: i == index).
  /// Tab lain yang aktif berarti carousel tidak terlihat sama sekali, jadi
  /// tick-nya dilewati. Ditambah cek rute: kalau ada layar di atas home
  /// (detail seri, profil), animasi juga ditahan.
  bool _carouselIsOnScreen() {
    if (!_appIsVisible) return false;
    final visibility = context.findAncestorWidgetOfExactType<Visibility>();
    if (visibility != null && !visibility.visible) return false;
    final route = _homeRoute;
    if (route != null && !route.isCurrent) return false;
    return true;
  }

  Future<void> _fetchHome() async {
    debugPrint('[FYP_DEBUG] _fetchHome start');
    try {
      final res = await ApiService.get(ApiEndpoints.fyp);
      debugPrint('[FYP_DEBUG] _fetchHome got res.success=${res.success}, statusCode=${res.statusCode}');
      if (!mounted) return;
      if (res.success) {
        setState(() {
          _data = res.payload is Map<String, dynamic>
              ? res.payload
              : (res.payload is Map ? Map<String, dynamic>.from(res.payload as Map) : {});
          _isLoading = false;
        });
        _startCarouselTimer();
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e, stack) {
      debugPrint('[FYP_DEBUG] _fetchHome error: $e\n$stack');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _startCarouselTimer() {
    final featured = (_data['featured'] ?? []) as List;
    if (featured.length <= 1) return;
    _carouselTimer?.cancel();
    _carouselTimer = Timer.periodic(_carouselInterval, (_) {
      if (!mounted) return;
      if (!_carouselIsOnScreen()) return;
      if (!_carouselController.hasClients) return;
      final current = _carouselIndex.value;
      final next = (current + 1) % featured.length;
      _carouselController.animateToPage(
        next,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      backgroundColor: tokens.background,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _fetchHome,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),
                      // ─── Header: Greeting + Actions ───
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'Discover',
                                        style: TextStyle(
                                          fontFamily: tokens.displayFamily,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 28,
                                          letterSpacing: -0.8,
                                          color: tokens.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      PopTag(
                                        label: 'AU',
                                        backgroundColor: tokens.accent,
                                        textColor: AppTheme.onColor(tokens.accent),
                                        fontSize: 10,
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Find your next favorite comic',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.textTheme.bodySmall?.color,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  onPressed: () {
                                    Navigator.push(context, MaterialPageRoute(builder: (_) => const MissionsScreen()));
                                  },
                                  icon: Icon(Icons.star_outline, color: theme.primaryColor),
                                  tooltip: 'Missions',
                                ),
                                IconButton(
                                  onPressed: () {
                                    final notifProvider = context.read<NotificationProvider>();
                                    Navigator.push(context, MaterialPageRoute(builder: (_) => const ActivityScreen())).then((_) {
                                      if (mounted) {
                                        notifProvider.fetchUnreadCount();
                                      }
                                    });
                                  },
                                  icon: Consumer<NotificationProvider>(
                                    builder: (context, notifProvider, child) {
                                      if (notifProvider.unreadCount > 0) {
                                        return Badge(
                                          label: Text(notifProvider.unreadCount > 99 ? '99+' : notifProvider.unreadCount.toString()),
                                          child: Icon(Icons.notifications_none, color: theme.primaryColor),
                                        );
                                      }
                                      return Icon(Icons.notifications_none, color: theme.primaryColor);
                                    },
                                  ),
                                  tooltip: 'Notifications',
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      // ─── Search Bar (tap to navigate) ───
                      _buildSearchBar(theme),
                      const SizedBox(height: 12),
                      _buildFormatFilter(tokens),
                      const SizedBox(height: 14),
                      // ─── Featured Carousel ───
                      _buildFeaturedCarousel(theme),
                      const SizedBox(height: 20),
                      // ─── Continue Reading ───
                      _buildSection(
                        'Continue Reading',
                        Icons.menu_book,
                        _filterByFormat(_data['continue_reading'] ?? []),
                        theme,
                        isContinue: true,
                      ),
                      // ─── Trending ───
                      _buildSection('Trending Now', Icons.local_fire_department, _filterByFormat(_data['trending'] ?? []), theme),
                      // ─── Popular Authors ───
                      _buildPopularAuthors(theme),
                      // ─── For You ───
                      _buildSection('For You', Icons.rocket_launch, _filterByFormat(_data['recommended'] ?? []), theme),
                      // ─── New Releases ───
                      _buildSection('New Releases', Icons.auto_awesome, _filterByFormat(_data['new_releases'] ?? []), theme),
                      // ─── Latest ───
                      _buildSection('Latest Updates', Icons.new_releases, _filterByFormat(_data['latest'] ?? []), theme),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  // ─── Search Bar ───
  Widget _buildFormatFilter(AppThemeTokens tokens) {
    const items = [
      {'key': 'all', 'label': 'Semua Format', 'icon': Icons.apps_rounded},
      {'key': 'modern', 'label': 'AU Modern (Simulasi HP)', 'icon': Icons.smartphone_rounded},
      {'key': 'classic', 'label': 'AU Klasik (Thread)', 'icon': Icons.forum_outlined},
    ];
    return SizedBox(
      height: 32,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (ctx, i) {
          final it = items[i];
          final active = _selectedFormat == it['key'];
          return GestureDetector(
            onTap: () => setState(() => _selectedFormat = it['key'] as String),
            child: PopTag(
              label: it['label'] as String,
              icon: it['icon'] as IconData,
              backgroundColor: active ? tokens.accent : tokens.surfaceAlt,
              textColor: active ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
              fontSize: 10.5,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSearchBar(ThemeData theme) {
    final tokens = AppTheme.tokensOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: GestureDetector(
        onTap: () {
          // Navigate to search screen
          Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen()));
        },
        child: PopPanel(
          color: tokens.surface,
          borderRadius: tokens.controlRadius,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          shadowOffset: const Offset(3, 3),
          child: Row(
            children: [
              Icon(Icons.search_rounded, color: tokens.textSecondary, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Search series, authors, genres...',
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFontFamily,
                    color: tokens.textSecondary,
                    fontSize: 13.5,
                  ),
                ),
              ),
              PopTag(
                label: 'SEARCH',
                backgroundColor: tokens.surfaceAlt,
                textColor: tokens.accent,
                fontSize: 9,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Featured Carousel ───
  Widget _buildFeaturedCarousel(ThemeData theme) {
    final tokens = AppTheme.tokensOf(context);
    final featured = (_data['featured'] ?? []) as List;
    if (featured.isEmpty) return const SizedBox.shrink();

    // Kotak banner = lebar layar dikurangi margin 20 kiri-kanan.
    final bannerDecodeWidth = _thumbDecodeWidth(_screenLogicalWidth - 40);

    return Column(
      children: [
        SizedBox(
          height: 220,
          child: PageView.builder(
            controller: _carouselController,
            itemCount: featured.length,
            onPageChanged: (i) {
              _carouselIndex.value = i;
              _startCarouselTimer();
            },
            itemBuilder: (_, i) {
              final s = featured[i];
              final coverUrl = s['cover_url'] != null ? ApiService.getImageUrl(s['cover_url']) : null;
              final genre = s['genre'] as String?;

              return GestureDetector(
                onTap: () {
                  if (s['id'] != null) {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => SeriesDetailScreen(seriesId: s['id'])));
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: PopPanel(
                    color: tokens.surfaceAlt,
                    borderRadius: tokens.cardRadius + 2,
                    padding: EdgeInsets.zero,
                    shadowOffset: const Offset(4, 4),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Cover image
                        if (coverUrl != null)
                          Image.network(
                            coverUrl,
                            fit: BoxFit.cover,
                            cacheWidth: bannerDecodeWidth,
                            errorBuilder: (c, e, s) => Container(
                              color: tokens.surfaceAlt,
                              child: Center(
                                child: Icon(
                                  Icons.image_not_supported_outlined,
                                  size: 48,
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ),
                          )
                        else
                          Container(
                            color: tokens.surfaceAlt,
                            child: Center(
                              child: Icon(
                                Icons.image_not_supported_outlined,
                                size: 48,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),

                        // Gradient overlay for comic contrast
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withAlpha(200),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // Top Badges
                        Positioned(
                          top: 12,
                          left: 14,
                          right: 14,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              PopTag(
                                label: 'FEATURED',
                                icon: Icons.star_rounded,
                                backgroundColor: tokens.accentSecondary,
                                textColor: tokens.textPrimary,
                                fontSize: 9.5,
                              ),
                              if (genre != null && genre.isNotEmpty)
                                PopTag(
                                  label: genre.toUpperCase(),
                                  backgroundColor: tokens.surface.withAlpha(220),
                                  textColor: tokens.textPrimary,
                                  fontSize: 9.5,
                                ),
                            ],
                          ),
                        ),

                        // Text overlay
                        Positioned(
                          left: 16,
                          right: 16,
                          bottom: 16,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                s['title'] ?? '',
                                style: TextStyle(
                                  fontFamily: tokens.displayFamily,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 19,
                                  letterSpacing: -0.4,
                                  shadows: const [
                                    Shadow(
                                      color: Colors.black,
                                      offset: Offset(1.5, 1.5),
                                      blurRadius: 0,
                                    ),
                                  ],
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 6),
                              if (s['author'] != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withAlpha(160),
                                    borderRadius: BorderRadius.circular(tokens.controlRadius - 4),
                                  ),
                                  child: Text(
                                    'by ${s['author']['pen_name'] ?? 'Unknown'}',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        // Dots indicator
        ValueListenableBuilder<int>(
          valueListenable: _carouselIndex,
          builder: (context, current, _) => Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              featured.length,
              (i) => AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: i == current ? 22 : 7,
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: i == current ? tokens.accent : tokens.border.withAlpha(80),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: tokens.border,
                    width: tokens.borderWidth >= 1.5 ? 1.0 : 0.5,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ─── Horizontal Section ───
  Widget _buildSection(String title, IconData icon, List<dynamic> items, ThemeData theme, {bool isContinue = false}) {
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PopSectionTitle(title: title, icon: icon),
        SizedBox(
          // 236 = cover 154 + gap 8 + judul 2 baris + gap 2 + nama author + padding
          height: isContinue ? 104 : 236,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemExtent: isContinue ? 292 : 144,
            itemCount: items.length,
            itemBuilder: (_, i) {
              final item = items[i];
              if (isContinue) {
                return _buildContinueCard(item, theme);
              }
              return _buildSeriesCard(item, theme);
            },
          ),
        ),
      ],
    );
  }

  // ─── Popular Authors Section ───
  Widget _buildPopularAuthors(ThemeData theme) {
    final authors = (_data['popular_authors'] ?? []) as List;
    if (authors.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PopSectionTitle(title: 'Popular Authors', icon: Icons.draw_rounded),
        SizedBox(
          height: 196,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemExtent: 148,
            itemCount: authors.length,
            itemBuilder: (_, i) => _buildAuthorCard(authors[i], theme),
          ),
        ),
      ],
    );
  }

  // ─── Author Card (avatar + pen name + tier + follow) ───
  Widget _buildAuthorCard(dynamic author, ThemeData theme) {
    final tokens = AppTheme.tokensOf(context);
    final id = author['id'];
    final penName = (author['pen_name'] as String?)?.trim();
    final displayName = (penName != null && penName.isNotEmpty) ? penName : 'Unknown';
    final tier = author['author_tier'] as String?;
    final avatarUrl = author['avatar_url'] != null ? ApiService.getImageUrl(author['avatar_url']) : null;
    final isFollowing = id is int && _followingAuthors.contains(id);
    final isBusy = id is int && _togglingAuthors.contains(id);

    return GestureDetector(
      onTap: () {
        if (id is int) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => AuthorProfileScreen(authorId: id)));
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
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: tokens.border, width: tokens.borderWidth),
              ),
              child: CircleAvatar(
                radius: 28,
                backgroundColor: tokens.surfaceAlt,
                backgroundImage: avatarUrl != null
                    ? ResizeImage(
                        NetworkImage(avatarUrl),
                        width: _thumbDecodeWidth(56),
                      )
                    : null,
                child: avatarUrl == null
                    ? Text(
                        displayName[0].toUpperCase(),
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
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 30,
              child: OutlinedButton(
                onPressed: (id is int && !isBusy) ? () => _toggleAuthorFollow(id) : null,
                style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  backgroundColor: isFollowing ? tokens.surfaceAlt : tokens.accent,
                  foregroundColor: isFollowing ? tokens.textPrimary : AppTheme.onColor(tokens.accent),
                  side: BorderSide(
                    color: tokens.border,
                    width: tokens.borderWidth,
                  ),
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
                          color: isFollowing ? tokens.textPrimary : AppTheme.onColor(tokens.accent),
                        ),
                      )
                    : Text(
                        isFollowing ? 'Following' : 'Follow',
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
        ),
      ),
    );
  }

  // Toggle follow for a popular-author card, reconciling with the server's
  // returned state so the label is correct even on the first tap.
  Future<void> _toggleAuthorFollow(int authorId) async {
    if (_togglingAuthors.contains(authorId)) return;
    final wasFollowing = _followingAuthors.contains(authorId);

    setState(() {
      _togglingAuthors.add(authorId);
      wasFollowing ? _followingAuthors.remove(authorId) : _followingAuthors.add(authorId);
    });

    try {
      final res = await ApiService.post(ApiEndpoints.followToggle(authorId), body: {});
      if (!mounted) return;
      final following = (res.success && res.payload is Map) ? (res.payload['following'] ?? !wasFollowing) : wasFollowing;
      setState(() => following == true ? _followingAuthors.add(authorId) : _followingAuthors.remove(authorId));
    } catch (_) {
      // Revert optimistic change on failure.
      if (mounted) {
        setState(() => wasFollowing ? _followingAuthors.add(authorId) : _followingAuthors.remove(authorId));
      }
    } finally {
      if (mounted) setState(() => _togglingAuthors.remove(authorId));
    }
  }

  // ─── Series Card (vertical cover) ───
  Widget _buildSeriesCard(dynamic series, ThemeData theme) {
    final tokens = AppTheme.tokensOf(context);
    final coverUrl = series['cover_url'] != null ? ApiService.getImageUrl(series['cover_url']) : null;
    final title = series['title'] ?? '';
    final author = series['author'];
    final authorName = author?['pen_name'] ?? 'Unknown';
    final rating = series['rating'];

    return GestureDetector(
      onTap: () {
        if (series['id'] != null) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => SeriesDetailScreen(seriesId: series['id'])));
        }
      },
      child: Container(
        width: 136,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cover with PopPanel
            PopPanel(
              borderRadius: tokens.cardRadius,
              padding: EdgeInsets.zero,
              shadowOffset: const Offset(3, 3),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                height: 154,
                width: 136,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (coverUrl != null)
                      Image.network(
                        coverUrl,
                        fit: BoxFit.cover,
                        cacheWidth: _thumbDecodeWidth(136),
                        errorBuilder: (c, e, s) => Center(
                          child: Icon(
                            Icons.image_not_supported_outlined,
                            color: tokens.textSecondary,
                            size: 32,
                          ),
                        ),
                      )
                    else
                      Center(
                        child: Icon(
                          Icons.image_not_supported_outlined,
                          color: tokens.textSecondary,
                          size: 32,
                        ),
                      ),
                    if (rating != null)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: PopTag(
                          label: rating.toString(),
                          icon: Icons.star_rounded,
                          fontSize: 8.5,
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          backgroundColor: tokens.surface.withAlpha(220),
                          textColor: tokens.textPrimary,
                        ),
                      ),
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Builder(
                        builder: (_) {
                          final isModern = (series['au_type'] ?? 'classic').toString().toLowerCase() == 'modern';
                          return PopTag(
                            label: isModern ? 'MODERN' : 'KLASIK',
                            icon: isModern ? Icons.smartphone_rounded : Icons.forum_outlined,
                            fontSize: 8,
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                            backgroundColor: isModern ? tokens.accent : tokens.surface.withAlpha(230),
                            textColor: isModern ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: tokens.textPrimary,
                  height: 1.2,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              authorName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTheme.bodyFontFamily,
                fontSize: 11,
                color: tokens.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Continue Reading Card (horizontal) ───
  Widget _buildContinueCard(dynamic item, ThemeData theme) {
    final tokens = AppTheme.tokensOf(context);
    final coverUrl = item['cover_url'] != null ? ApiService.getImageUrl(item['cover_url']) : null;
    final title = item['title'] ?? '';
    final lastEp = item['last_episode'] ?? '';
    final epNum = item['episode_number'];

    return GestureDetector(
      onTap: () {
        final sid = item['series_id'] ?? item['id'];
        if (sid != null) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => SeriesDetailScreen(seriesId: sid)));
        }
      },
      child: PopPanel(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        padding: const EdgeInsets.all(10),
        shadowOffset: const Offset(3, 3),
        borderRadius: tokens.cardRadius,
        child: Row(
          children: [
            // Small cover
            Container(
              width: 54,
              height: 74,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(tokens.controlRadius - 4),
                color: tokens.surfaceAlt,
                border: Border.all(color: tokens.border, width: tokens.borderWidth),
              ),
              clipBehavior: Clip.antiAlias,
              child: coverUrl != null
                  ? Image.network(
                      coverUrl,
                      fit: BoxFit.cover,
                      cacheWidth: _thumbDecodeWidth(54),
                      errorBuilder: (c, e, s) => Center(
                        child: Icon(
                          Icons.image_not_supported_outlined,
                          size: 20,
                          color: tokens.textSecondary,
                        ),
                      ),
                    )
                  : Center(
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        size: 20,
                        color: tokens.textSecondary,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    epNum != null ? 'Episode $epNum' : lastEp,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 11.5,
                      color: tokens.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.play_circle_fill_rounded, size: 14, color: tokens.accent),
                      const SizedBox(width: 4),
                      Text(
                        'Continue Reading',
                        style: TextStyle(
                          fontFamily: tokens.displayFamily,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: tokens.accent,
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
    );
  }
}
