import 'package:flutter/material.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../../shared/widgets/au_card.dart';
import 'series_detail_screen.dart';
import 'collections_screen.dart';
import '../widgets/reader_load_error.dart';

class LibraryScreen extends StatefulWidget {
  final int initialTab;

  const LibraryScreen({super.key, this.initialTab = 0});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin<LibraryScreen> {
  @override
  bool get wantKeepAlive => true;

  late TabController _tabController;

  // Bookmarks (Saved Series)
  List<dynamic> _bookmarks = [];
  bool _bookmarksLoading = true;

  // History (Continue Reading)
  List<dynamic> _history = [];
  bool _historyLoading = true;

  // Unlocked (Purchased Episodes)
  List<dynamic> _unlocked = [];
  bool _unlockedLoading = true;

  late final Set<int> _visitedSubTabs;
  final Set<int> _failedTabs = {};

  bool _hasListPayload(ApiResponse response) => response.payload is List ||
      (response.payload is Map && response.payload['data'] is List);

  @override
  void initState() {
    super.initState();
    final safeInitial = widget.initialTab.clamp(0, 3);
    _visitedSubTabs = {safeInitial};
    _tabController = TabController(length: 4, vsync: this, initialIndex: safeInitial);
    _tabController.addListener(_onSubTabChanged);
    _seedFromCache();
    _fetchHistory();
    if (safeInitial == 1) {
      _fetchBookmarks();
    } else if (safeInitial == 2) {
      _fetchUnlocked();
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onSubTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _onSubTabChanged() {
    if (_tabController.indexIsChanging) return;
    final idx = _tabController.index;
    if (_visitedSubTabs.add(idx)) {
      if (idx == 1) _fetchBookmarks();
      if (idx == 2) _fetchUnlocked();
      if (idx == 3 && mounted) setState(() {});
    }
  }

  void _seedFromCache() {
    final hist = ApiService.getCached(ApiEndpoints.readingHistory);
    if (hist != null && hist.success) {
      _history = _extractList(hist);
      _historyLoading = false;
    }
    final bm = ApiService.getCached(ApiEndpoints.bookmarks);
    if (bm != null && bm.success) {
      _bookmarks = _extractList(bm);
      _bookmarksLoading = false;
    }
    final unl = ApiService.getCached(ApiEndpoints.unlockedEpisodes);
    if (unl != null && unl.success) {
      _unlocked = _extractList(unl);
      _unlockedLoading = false;
    }
  }

  List<dynamic> _extractList(ApiResponse res) {
    final p = res.payload;
    if (p is List) return p;
    if (p is Map && p['data'] is List) return p['data'] as List<dynamic>;
    final d = res.data;
    if (d is Map && d['data'] is List) return d['data'] as List<dynamic>;
    return [];
  }

  Future<void> _fetchBookmarks() async {
    if (!mounted) return;
    if (_bookmarks.isEmpty) setState(() => _bookmarksLoading = true);
    try {
      final res = await ApiService.get(ApiEndpoints.bookmarks, forceRefresh: true);
      if (res.success && _hasListPayload(res) && mounted) {
        setState(() {
          _failedTabs.remove(1);
          _bookmarks = _extractList(res);
          _bookmarksLoading = false;
        });
      } else if (mounted) {
        setState(() { _bookmarksLoading = false; _failedTabs.add(1); });
      }
    } catch (_) {
      if (mounted) setState(() { _bookmarksLoading = false; _failedTabs.add(1); });
    }
  }

  Future<void> _fetchHistory() async {
    if (!mounted) return;
    if (_history.isEmpty) setState(() => _historyLoading = true);
    try {
      final res = await ApiService.get(ApiEndpoints.readingHistory, forceRefresh: true);
      if (res.success && _hasListPayload(res) && mounted) {
        setState(() {
          _failedTabs.remove(0);
          _history = _extractList(res);
          _historyLoading = false;
        });
      } else if (mounted) {
        setState(() { _historyLoading = false; _failedTabs.add(0); });
      }
    } catch (_) {
      if (mounted) setState(() { _historyLoading = false; _failedTabs.add(0); });
    }
  }

  Future<void> _fetchUnlocked() async {
    if (!mounted) return;
    if (_unlocked.isEmpty) setState(() => _unlockedLoading = true);
    try {
      final res = await ApiService.get(ApiEndpoints.unlockedEpisodes, forceRefresh: true);
      if (res.success && _hasListPayload(res) && mounted) {
        setState(() {
          _failedTabs.remove(2);
          _unlocked = _extractList(res);
          _unlockedLoading = false;
        });
      } else if (mounted) {
        setState(() { _unlockedLoading = false; _failedTabs.add(2); });
      }
    } catch (_) {
      if (mounted) setState(() { _unlockedLoading = false; _failedTabs.add(2); });
    }
  }

  String _formatTimeAgo(String? dateStr, AppStrings s) {
    if (dateStr == null) return '';
    try {
      final d = DateTime.parse(dateStr);
      final diff = DateTime.now().difference(d);
      if (diff.inMinutes < 60) {
        return s.tr('${diff.inMinutes}m ago', '${diff.inMinutes} menit lalu');
      }
      if (diff.inHours < 24) {
        return s.tr('${diff.inHours}h ago', '${diff.inHours} jam lalu');
      }
      if (diff.inDays < 7) {
        return s.tr('${diff.inDays}d ago', '${diff.inDays} hari lalu');
      }
      return s.formatDate(d);
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with PopSectionTitle
            PopPageHeader(
              title: s.libraryTitle,
              subtitle: s.tr('Your saved collections & reading history', 'Koleksi & riwayat bacaanmu'),
              leading: Navigator.canPop(context)
                  ? PopPanel(
                      borderRadius: 18,
                      padding: EdgeInsets.zero,
                      shadowOffset: const Offset(2, 2),
                      color: tokens.surface,
                      child: IconButton(
                        onPressed: () => Navigator.maybePop(context),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        tooltip: s.back,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                        color: tokens.textPrimary,
                      ),
                    )
                  : null,
            ),

            // PopPanel Styled Tabs
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: tokens.surfaceSecondary,
                  borderRadius: BorderRadius.circular(tokens.buttonRadius),
                  border: Border.all(
                    color: tokens.border,
                    width: tokens.borderWidth,
                  ),
                ),
                child: TabBar(
                  controller: _tabController,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: tokens.accent,
                    borderRadius: BorderRadius.circular(tokens.buttonRadius - 3),
                    boxShadow: [
                      BoxShadow(
                        color: tokens.accent.withAlpha(50),
                        offset: const Offset(0, 1),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  labelColor: Colors.white,
                  unselectedLabelColor: tokens.textSecondary,
                  dividerColor: Colors.transparent,
                  labelStyle: TextStyle(
                    fontFamily: tokens.fontFamily,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                  unselectedLabelStyle: TextStyle(
                    fontFamily: tokens.fontFamily,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                  tabs: [
                    Tab(text: s.tr('Continue', 'Lanjut')),
                    Tab(text: s.libraryTabBookmarks),
                    Tab(text: s.tr('Unlocked', 'Terbuka')),
                    Tab(text: s.libraryTabCollections),
                  ],
                ),
              ),
            ),

            // Tab Content
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildHistoryTab(theme, tokens),
                  _buildBookmarksTab(theme, tokens),
                  _buildUnlockedTab(theme, tokens),
                  _visitedSubTabs.contains(3)
                      ? const CollectionsScreen()
                      : const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── History (Continue Reading) Tab ───
  Widget _buildHistoryTab(ThemeData theme, AppThemeTokens tokens) {
    final s = context.strings;
    if (_historyLoading) {
      return Center(child: CircularProgressIndicator(color: tokens.accent));
    }
    if (_failedTabs.contains(0)) {
      return ReaderLoadError(
        message: s.tr('Reading history could not be loaded.', 'Riwayat bacaan belum dapat dimuat.'),
        onRetry: _fetchHistory,
      );
    }

    if (_history.isEmpty) {
      return _buildEmptyState(
        s.tr('No History Yet', 'Belum Ada Riwayat'),
        s.tr(
          'Start reading a story to track your reading progress here.',
          'Mulai baca series seru untuk melanjutkan progress membacamu di sini.',
        ),
        Icons.menu_book_rounded,
        tokens,
      );
    }

    final activeHistory = _history.where((item) {
      if (item is! Map) return false;
      final series = item['series'];
      if (series is Map && series['deleted_at'] != null) return false;
      return item['deleted_at'] == null;
    }).toList();

    return RefreshIndicator(
      color: tokens.accent,
      onRefresh: _fetchHistory,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: activeHistory.length,
        itemBuilder: (context, i) {
          final item = activeHistory[i];
          final series = item['series'];
          final episode = item['episode'];
          final author = series?['author'];
          final authorName = author?['pen_name'] ?? author?['name'] ?? s.tr('Unknown', 'Anonim');
          final coverUrl = ApiService.getImageUrl(series?['cover_url']);
          final timeAgo = _formatTimeAgo(item['last_read_at'] ?? item['read_at'], s);
          final epTitle =
              episode?['title'] ??
              'Episode ${episode?['episode_number'] ?? item['episode_number'] ?? ''}';

          return SeriesListCard(
            title: series?['title'] ?? s.tr('Untitled', 'Tanpa Judul'),
            author: authorName,
            coverUrl: coverUrl,
            subtitle: '$epTitle • $timeAgo',
            onTap: () {
              final seriesId = series?['id'];
              if (seriesId != null) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SeriesDetailScreen(seriesId: seriesId),
                  ),
                ).then((_) {
                  if (mounted) _fetchHistory();
                });
              }
            },
          );
        },
      ),
    );
  }

  // ─── Bookmarks (Saved Series) Tab ───
  Widget _buildBookmarksTab(ThemeData theme, AppThemeTokens tokens) {
    final s = context.strings;
    if (_bookmarksLoading) {
      return Center(child: CircularProgressIndicator(color: tokens.accent));
    }
    if (_failedTabs.contains(1)) {
      return ReaderLoadError(
        message: s.tr('Saved series could not be loaded.', 'Serial tersimpan belum dapat dimuat.'),
        onRetry: _fetchBookmarks,
      );
    }

    if (_bookmarks.isEmpty) {
      return _buildEmptyState(
        s.libraryEmptyBookmarks,
        s.tr(
          'Bookmark your favorite series so you can find them anytime!',
          'Bookmark series favoritmu agar mudah ditemukan kembali kapan pun!',
        ),
        Icons.bookmark_border_rounded,
        tokens,
      );
    }

    final activeBookmarks = _bookmarks
        .where((item) {
          if (item is! Map || item['deleted_at'] != null) return false;
          final inner = item['series'];
          if (inner is Map && inner['deleted_at'] != null) return false;
          return true;
        })
        .toList();

    return RefreshIndicator(
      color: tokens.accent,
      onRefresh: _fetchBookmarks,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: activeBookmarks.length,
        itemBuilder: (context, i) {
          final rawItem = activeBookmarks[i] as Map;
          final series = rawItem['series'] is Map
              ? Map<String, dynamic>.from(rawItem['series'] as Map)
              : Map<String, dynamic>.from(rawItem);
          final author = series['author'];
          final authorName =
              (author is Map ? (author['pen_name'] ?? author['name']) : null) ??
              s.tr('Unknown', 'Anonim');
          final coverUrl = ApiService.getImageUrl(series['cover_url']);
          final rawGenre = series['genres'] ?? series['genre'];
          final List<String> genres;
          if (rawGenre is List) {
            genres = rawGenre
                .map((g) => g is Map ? (g['name'] ?? '').toString() : g.toString())
                .where((g) => g.isNotEmpty)
                .toList();
          } else if (rawGenre is String && rawGenre.isNotEmpty) {
            genres = rawGenre.split(',').map((g) => g.trim()).toList();
          } else {
            genres = <String>[];
          }
          final epCount =
              (series['episodes_count'] as num?)?.toInt() ??
              (series['episode_count'] as num?)?.toInt() ??
              0;

          return SeriesListCard(
            title: series['title'] ?? s.tr('Untitled', 'Tanpa Judul'),
            author: authorName.toString(),
            coverUrl: coverUrl,
            genres: genres,
            subtitle: s.episodeCountLabel(epCount),
            onTap: () {
              final seriesId = series['id'] ?? rawItem['series_id'];
              if (seriesId != null) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SeriesDetailScreen(seriesId: seriesId),
                  ),
                ).then((_) {
                  if (mounted) _fetchBookmarks();
                });
              }
            },
          );
        },
      ),
    );
  }

  // ─── Unlocked (Purchased Episodes) Tab ───
  Widget _buildUnlockedTab(ThemeData theme, AppThemeTokens tokens) {
    final s = context.strings;
    if (_unlockedLoading) {
      return Center(child: CircularProgressIndicator(color: tokens.accent));
    }
    if (_failedTabs.contains(2)) {
      return ReaderLoadError(
        message: s.tr('Unlocked episodes could not be loaded.', 'Episode yang dibeli belum dapat dimuat.'),
        onRetry: _fetchUnlocked,
      );
    }

    if (_unlocked.isEmpty) {
      return _buildEmptyState(
        s.tr('No Unlocked Episodes Yet', 'Belum Ada Episode Di-Unlock'),
        s.tr(
          'Paid episodes you unlock with coins will appear right here.',
          'Episode berbayar yang kamu beli dengan koin akan langsung muncul di sini.',
        ),
        Icons.lock_open_rounded,
        tokens,
      );
    }

    return RefreshIndicator(
      color: tokens.accent,
      onRefresh: _fetchUnlocked,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _unlocked.length,
        itemBuilder: (context, i) {
          final unlock = _unlocked[i];
          final episode = unlock['episode'] is Map ? unlock['episode'] : unlock;
          final series = episode['series'];
          final author = series?['author'];
          final authorName = author?['pen_name'] ?? s.tr('Unknown', 'Anonim');
          final coverUrl = ApiService.getImageUrl(series?['cover_url']);

          final epTitle =
              episode['title'] ?? 'Episode ${episode['episode_number'] ?? ''}';
          final coinPrice = unlock['coins_spent'] ?? episode['price_coins'] ?? episode['coin_price'] ?? 0;

          return SeriesListCard(
            title: series?['title'] ?? s.tr('Untitled', 'Tanpa Judul'),
            author: authorName,
            coverUrl: coverUrl,
            subtitle: s.tr('$epTitle • $coinPrice Coins', '$epTitle • $coinPrice Koin'),
            onTap: () {
              final loadedSeriesId = series?['id'];
              final seriesId = loadedSeriesId is num && loadedSeriesId > 0
                  ? loadedSeriesId.toInt()
                  : episode['series_id'];
              if (seriesId != null) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SeriesDetailScreen(seriesId: seriesId),
                  ),
                ).then((_) {
                  if (mounted) _fetchUnlocked();
                });
              }
            },
          );
        },
      ),
    );
  }

  // ─── Empty State ───
  Widget _buildEmptyState(
    String title,
    String subtitle,
    IconData icon,
    AppThemeTokens tokens,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: PopPanel(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          borderRadius: tokens.cardRadius,
          shadowOffset: const Offset(3, 3),
          backgroundColor: tokens.surface,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: tokens.surfaceSecondary,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: tokens.border,
                    width: tokens.borderWidth,
                  ),
                ),
                child: Center(
                  child: Icon(
                    icon,
                    size: 34,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: tokens.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
