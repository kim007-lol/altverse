import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/auth_provider.dart';
import '../../core/services/api_service.dart';
import '../../core/constants/api_endpoints.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pop_panel.dart';
import '../../features/reader/screens/home_screen.dart';
import '../../features/reader/screens/search_screen.dart';
import '../../features/reader/screens/library_screen.dart';
import '../../features/gamification/screens/leaderboard_screen.dart';
import '../../features/author/screens/dashboard_screen.dart';
import '../../features/author/screens/series_management_screen.dart';
import '../../features/author/screens/create_series_screen.dart';
import '../../features/author/screens/analytics_screen.dart';
import '../../features/author/screens/au_builder_placeholder_screen.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/shared/widgets/guest_auth_prompt.dart';
import '../../features/reader/screens/reader_profile_screen.dart';
import '../../features/reader/screens/author_profile_screen.dart';

class MasterScreen extends StatefulWidget {
  final String role;

  const MasterScreen({super.key, required this.role});

  @override
  State<MasterScreen> createState() => _MasterScreenState();
}

class _MasterScreenState extends State<MasterScreen> {
  int _currentIndex =
      0; // Default landing = Home (reader) or Dashboard (author)
  String? _currentRole;
  int? _currentUserId;
  String? _currentLocale;
  final Set<int> _visitedReaderTabs = {0};
  final Set<int> _visitedAuthorTabs = {0};
  final Map<int, Widget> _cachedReaderWidgets = {};
  final Map<int, Widget> _cachedAuthorWidgets = {};
  GlobalKey<AuthorDashboardScreenState> _dashboardKey = GlobalKey();
  GlobalKey<SeriesManagementScreenState> _seriesKey = GlobalKey();
  int _draftCount = 0;

  @override
  void initState() {
    super.initState();
    _currentRole = widget.role;
    if (widget.role == 'author') {
      final cached = ApiService.getCached(ApiEndpoints.authorSeriesCounts);
      if (cached != null && cached.success && cached.payload is Map) {
        _draftCount = (cached.payload['draft'] as num?)?.toInt() ?? 0;
      }
      _fetchCounts();
    }
  }

  Future<void> _fetchCounts() async {
    final requestedUserId = (context.read<AuthProvider>().user?['id'] as num?)?.toInt();
    try {
      final response = await ApiService.get(ApiEndpoints.authorSeriesCounts);
      if (response.success) {
        final data = response.payload;
        if (mounted && data is Map &&
            (context.read<AuthProvider>().user?['id'] as num?)?.toInt() == requestedUserId) {
          setState(() {
            _draftCount = (data['draft'] as num?)?.toInt() ?? 0;
          });
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final role = authProvider.isLoggedIn ? authProvider.role : widget.role;
    final userId = (authProvider.user?['id'] as num?)?.toInt();
    final locale = authProvider.languageCode;

    // Cached tabs belong to one account and role. Clear them before rendering
    // a replacement session, including a reader-to-reader account change.
    if (_currentRole != role || _currentUserId != userId) {
      _currentRole = role;
      _currentUserId = userId;
      _currentLocale = locale;
      _currentIndex = 0;
      _draftCount = 0;
      _visitedReaderTabs..clear()..add(0);
      _visitedAuthorTabs..clear()..add(0);
      _cachedReaderWidgets.clear();
      _cachedAuthorWidgets.clear();
      // GlobalKeys must also belong to the new identity; retaining them would
      // reparent the previous author's State into the replacement subtree.
      _dashboardKey = GlobalKey<AuthorDashboardScreenState>();
      _seriesKey = GlobalKey<SeriesManagementScreenState>();
      if (role == 'author') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _currentRole == 'author' && _currentUserId == userId) _fetchCounts();
        });
      }
    } else if (_currentLocale != locale) {
      _currentLocale = locale;
      _cachedReaderWidgets.clear();
      _cachedAuthorWidgets.clear();
      _dashboardKey = GlobalKey<AuthorDashboardScreenState>();
      _seriesKey = GlobalKey<SeriesManagementScreenState>();
    }

    final isReader = role == 'reader';
    final theme = Theme.of(context);

    if (isReader) {
      return _buildReaderScaffold(role, theme);
    }
    return _buildAuthorScaffold(role, theme);
  }

  // ─── Reader Layout (Tactile Pop Panel Dock) ───
  Widget _buildReaderScaffold(String role, ThemeData theme) {
    final s = context.strings;
    final navItems = _readerNavItemsFor(s);
    final safeIndex = _currentIndex.clamp(0, navItems.length - 1);
    _visitedReaderTabs.add(safeIndex);
    final tabs = _readerTabs(role, safeIndex);
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      backgroundColor: tokens.background,
      body: IndexedStack(
        key: ValueKey('$_currentRole:$_currentUserId:$_currentLocale'),
        index: safeIndex,
        children: tabs,
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: PopPanel(
            borderRadius: tokens.cardRadius + 6,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            shadowOffset: const Offset(0, 4),
            color: tokens.surface,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: List.generate(navItems.length, (i) {
                final dest = navItems[i];
                final isSelected = safeIndex == i;
                return _buildComicNavItem(
                  index: i,
                  icon: dest.icon,
                  activeIcon: dest.activeIcon,
                  label: dest.label,
                  isSelected: isSelected,
                  tokens: tokens,
                );
              }),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildComicNavItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required bool isSelected,
    required AppThemeTokens tokens,
  }) {
    return GestureDetector(
      onTap: () => setState(() => _currentIndex = index),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            horizontal: isSelected ? 12 : 10,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: isSelected ? tokens.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: tokens.accent.withAlpha(60),
                      offset: const Offset(0, 2),
                      blurRadius: 6,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isSelected ? activeIcon : icon,
                size: 20,
                color: isSelected
                    ? AppTheme.onColor(tokens.accent)
                    : tokens.textSecondary,
              ),
              if (isSelected) ...[
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.onColor(tokens.accent),
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ─── Author Layout (5-tab: Dashboard, Series, FAB, Analytics, Profile) ───
  Widget _buildAuthorScaffold(String role, ThemeData theme) {
    final s = context.strings;
    final safeIndex = _currentIndex.clamp(0, 3);
    _visitedAuthorTabs.add(safeIndex);
    final tabs = _authorTabs(role, safeIndex);
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      backgroundColor: tokens.background,
      body: IndexedStack(
        key: ValueKey('$_currentRole:$_currentUserId:$_currentLocale'),
        index: safeIndex,
        children: tabs,
      ),
      floatingActionButton: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          boxShadow: tokens.hardShadow
              ? [
                  BoxShadow(
                    color: tokens.border,
                    offset: const Offset(3, 3),
                    blurRadius: 0,
                  ),
                ]
              : null,
        ),
        child: FloatingActionButton(
          onPressed: () => _showUploadBottomSheet(context, theme),
          backgroundColor: tokens.accent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
            side: BorderSide(color: tokens.border, width: tokens.borderWidth),
          ),
          child: Icon(Icons.add_rounded, color: AppTheme.onColor(tokens.accent), size: 28),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        color: tokens.surface,
        elevation: 0,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: tokens.border,
                width: tokens.borderWidth,
              ),
            ),
          ),
          height: 60,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _AuthorNavItem(
                icon: Icons.dashboard_outlined,
                activeIcon: Icons.dashboard_rounded,
                label: s.navDashboard,
                isActive: safeIndex == 0,
                tokens: tokens,
                onTap: () => setState(() => _currentIndex = 0),
              ),
              _AuthorNavItem(
                icon: Icons.menu_book_outlined,
                activeIcon: Icons.menu_book_rounded,
                label: s.navMySeries,
                isActive: safeIndex == 1,
                badge: _draftCount > 0 ? _draftCount : null,
                tokens: tokens,
                onTap: () {
                  final alreadyVisited = _visitedAuthorTabs.contains(1);
                  setState(() => _currentIndex = 1);
                  if (alreadyVisited) {
                    _seriesKey.currentState?.fetchSeries(silent: true);
                  }
                },
              ),
              const SizedBox(width: 48), // FAB placeholder
              _AuthorNavItem(
                icon: Icons.analytics_outlined,
                activeIcon: Icons.analytics_rounded,
                label: s.navAnalytics,
                isActive: safeIndex == 2,
                tokens: tokens,
                onTap: () => setState(() => _currentIndex = 2),
              ),
              _AuthorNavItem(
                icon: Icons.person_outline_rounded,
                activeIcon: Icons.person_rounded,
                label: s.navProfile,
                isActive: safeIndex == 3,
                tokens: tokens,
                onTap: () => setState(() => _currentIndex = 3),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Upload FAB Bottom Sheet ───
  void _showUploadBottomSheet(BuildContext ctx, ThemeData theme) {
    final tokens = AppTheme.tokensOf(ctx);
    final s = ctx.strings;
    showModalBottomSheet(
      context: ctx,
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(tokens.cardRadius + 8)),
        side: BorderSide(color: tokens.border, width: tokens.borderWidth),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Container(
                width: 48,
                height: 5,
                decoration: BoxDecoration(
                  color: tokens.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: tokens.accentSecondary,
                      borderRadius: BorderRadius.circular(tokens.controlRadius - 4),
                      border: Border.all(color: tokens.border, width: tokens.borderWidth),
                    ),
                    child: Icon(Icons.palette_rounded, size: 18, color: tokens.textPrimary),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    s.createNewContent,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: tokens.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // ─── Create New Series ───
              _BottomSheetOption(
                icon: Icons.add_circle_outline_rounded,
                title: s.createNewSeries,
                subtitle: s.createNewSeriesSubtitle,
                color: tokens.accent,
                onTap: () {
                  Navigator.pop(ctx);
                  _openCreateSeries();
                },
              ),
              const SizedBox(height: 10),

              // ─── Add Episode to Existing ───
              _BottomSheetOption(
                icon: Icons.post_add_rounded,
                title: s.writeNewEpisode,
                subtitle: s.writeNewEpisodeSubtitle,
                color: tokens.accentSecondary,
                onTap: () {
                  Navigator.pop(ctx);
                  // Navigate to Series tab (index 1) so author can choose
                  setState(() => _currentIndex = 1);
                },
              ),
              const SizedBox(height: 10),

              // ─── AU Studio (Context-First Hub) ───
              _BottomSheetOption(
                icon: Icons.auto_awesome_rounded,
                title: 'AU Studio',
                subtitle: s.tr(
                  'AU Classic Canvas & AU Modern Phone Sim',
                  'Kanvas AU Classic & Simulasi HP AU Modern',
                ),
                color: tokens.surfaceAlt,
                trailing: PopTag(
                  label: 'STUDIO',
                  backgroundColor: tokens.accentSecondary,
                  textColor: tokens.textPrimary,
                  fontSize: 9.5,
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AuBuilderPlaceholderScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  void _openCreateSeries() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreateSeriesScreen(
          onBack: () {
            Navigator.pop(context);
          },
        ),
      ),
    );
    // Refresh dashboard and counts when returning
    _dashboardKey.currentState?.fetchDashboardData();
    _seriesKey.currentState?.fetchSeries();
    _fetchCounts();
  }

  List<Widget> _readerTabs(String role, int safeIndex) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final userId = (authProvider.user?['id'] as num?)?.toInt();

    if (!_cachedReaderWidgets.containsKey(safeIndex)) {
      _cachedReaderWidgets[safeIndex] = _createReaderWidget(safeIndex, userId);
    }

    return List.generate(
      5,
      (i) => _cachedReaderWidgets[i] ?? const SizedBox.shrink(),
    );
  }

  Widget _createReaderWidget(int index, int? userId) {
    switch (index) {
      case 0:
        return const ReaderHomeScreen();
      case 1:
        return const SearchScreen();
      case 2:
        return const LeaderboardScreen();
      case 3:
        return userId != null
            ? const LibraryScreen()
            : const GuestGateView(
                icon: Icons.collections_bookmark_rounded,
                titleEn: 'Your Library Awaits',
                titleId: 'Perpustakaanmu Menunggu',
                subtitleEn:
                    'Sign in to save bookmarks, track your reading history, and manage your collections.',
                subtitleId:
                    'Masuk untuk menyimpan bookmark, melacak riwayat baca, dan mengelola koleksimu.',
              );
      case 4:
        return userId != null
            ? ReaderProfileScreen(userId: userId)
            : const GuestGateView(
                icon: Icons.person_outline_rounded,
                titleEn: 'Browsing as Guest',
                titleId: 'Menjelajah sebagai Tamu',
                subtitleEn:
                    'You can browse and read stories freely. Sign in to like, follow creators, comment, earn XP, or publish your own stories.',
                subtitleId:
                    'Kamu bisa menjelajah dan membaca cerita secara bebas. Masuk untuk menyukai, mengikuti kreator, berkomentar, mengumpulkan XP, atau menerbitkan ceritamu sendiri.',
                showGuestSettings: true,
              );
      default:
        return const SizedBox.shrink();
    }
  }

  List<Widget> _authorTabs(String role, int safeIndex) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final userId = (authProvider.user?['id'] as num?)?.toInt();

    if (!_cachedAuthorWidgets.containsKey(safeIndex)) {
      _cachedAuthorWidgets[safeIndex] = _createAuthorWidget(safeIndex, userId);
    }

    return List.generate(
      4,
      (i) => _cachedAuthorWidgets[i] ?? const SizedBox.shrink(),
    );
  }

  Widget _createAuthorWidget(int index, int? userId) {
    switch (index) {
      case 0:
        return AuthorDashboardScreen(key: _dashboardKey);
      case 1:
        return SeriesManagementScreen(key: _seriesKey);
      case 2:
        return const AnalyticsScreen();
      case 3:
        return userId != null
            ? AuthorProfileScreen(authorId: userId)
            : const LoginScreen();
      default:
        return const SizedBox.shrink();
    }
  }

  static List<_ReaderNavItemData> _readerNavItemsFor(AppStrings s) => [
    _ReaderNavItemData(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: s.navHome,
    ),
    _ReaderNavItemData(
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore_rounded,
      label: s.navExplore,
    ),
    _ReaderNavItemData(
      icon: Icons.emoji_events_outlined,
      activeIcon: Icons.emoji_events_rounded,
      label: s.navLeaderboard,
    ),
    _ReaderNavItemData(
      icon: Icons.collections_bookmark_outlined,
      activeIcon: Icons.collections_bookmark_rounded,
      label: s.navLibrary,
    ),
    _ReaderNavItemData(
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      label: s.navProfile,
    ),
  ];
}

class _ReaderNavItemData {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const _ReaderNavItemData({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}

// ─── Author Nav Item with Optional Badge ───
class _AuthorNavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool isActive;
  final int? badge;
  final AppThemeTokens tokens;
  final VoidCallback onTap;

  const _AuthorNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.isActive,
    this.badge,
    required this.tokens,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = isActive ? tokens.accent : tokens.textSecondary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(isActive ? activeIcon : icon, color: color, size: 24),
                if (badge != null && badge! > 0)
                  Positioned(
                    right: -8,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tokens.border, width: 1),
                      ),
                      child: Text(
                        badge! > 99 ? '99+' : badge!.toString(),
                        style: TextStyle(
                          color: AppTheme.onColor(tokens.accent),
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontSize: 10,
                color: color,
                fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Bottom Sheet Option Item ───
class _BottomSheetOption extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final Widget? trailing;
  final VoidCallback onTap;

  const _BottomSheetOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);

    return PopPanel(
      onTap: onTap,
      color: tokens.surfaceAlt,
      borderRadius: tokens.cardRadius,
      shadowOffset: const Offset(2, 2),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withAlpha(200),
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(color: tokens.border, width: tokens.borderWidth),
            ),
            child: Icon(icon, color: AppTheme.onColor(color), size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFontFamily,
                    fontSize: 12,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          trailing ??
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: tokens.textSecondary,
              ),
        ],
      ),
    );
  }
}
