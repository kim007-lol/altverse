// leaderboard_screen.dart
import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../../core/widgets/user_nameplate.dart';
import 'reader_guide_screen.dart';
import '../../reader/screens/reader_profile_screen.dart';
import '../../reader/screens/author_profile_screen.dart';

class LeaderboardScreen extends StatefulWidget {
  final int initialTab;

  const LeaderboardScreen({super.key, this.initialTab = 0});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin<LeaderboardScreen> {
  @override
  bool get wantKeepAlive => true;

  late TabController _tabController;

  // Data
  Map<String, dynamic> _overview = {};
  List<dynamic> _topXp = [];
  List<dynamic> _topSupporters = [];
  List<dynamic> _topAuthors = [];
  Map<String, dynamic>? _season;
  final List<bool> _isLoading = [true, true, true];
  final List<bool> _hasError = [false, false, false];
  final Set<int> _loadedSubTabs = {};

  @override
  void initState() {
    super.initState();
    final safeInitial = widget.initialTab.clamp(0, 2);
    _tabController = TabController(length: 3, vsync: this, initialIndex: safeInitial);
    _tabController.addListener(_onSubTabChanged);
    _seedFromCache();
    _fetchTab(0);
    if (safeInitial != 0) {
      _fetchTab(safeInitial);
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
    if (!_loadedSubTabs.contains(idx)) {
      _fetchTab(idx);
    }
  }

  void _seedFromCache() {
    final ov = ApiService.getCached(ApiEndpoints.leaderboardOverview);
    if (ov != null && ov.success && ov.payload is Map) {
      _overview = Map<String, dynamic>.from(ov.payload as Map);
      if (_overview['season'] is Map) {
        _season = Map<String, dynamic>.from(_overview['season'] as Map);
      }
      _isLoading[0] = false;
    }
    final xp = ApiService.getCached(ApiEndpoints.leaderboardTopXp);
    if (xp != null && xp.success) {
      final p = xp.payload;
      _topXp = p is List ? List.from(p) : (p is Map && p['data'] is List ? List.from(p['data'] as List) : []);
      _isLoading[0] = false;
    }
    final sup = ApiService.getCached(ApiEndpoints.leaderboardTopSupporters);
    if (sup != null && sup.success) {
      final p = sup.payload;
      _topSupporters = p is List ? List.from(p) : (p is Map && p['data'] is List ? List.from(p['data'] as List) : []);
      _isLoading[1] = false;
    }
    final auth = ApiService.getCached(ApiEndpoints.leaderboardTopAuthors);
    if (auth != null && auth.success) {
      final p = auth.payload;
      _topAuthors = p is List ? List.from(p) : (p is Map && p['data'] is List ? List.from(p['data'] as List) : []);
      _isLoading[2] = false;
    }
  }

  Future<void> _fetchAll() => _fetchTab(_tabController.index);

  Future<void> _fetchTab(int tabIndex) async {
    _loadedSubTabs.add(tabIndex);
    if (mounted) {
      setState(() {
        if (_hasError[tabIndex]) _isLoading[tabIndex] = true;
        _hasError[tabIndex] = false;
      });
    }
    try {
      if (tabIndex == 0) {
        final results = await Future.wait([
          ApiService.get(ApiEndpoints.leaderboardOverview, forceRefresh: true),
          ApiService.get(ApiEndpoints.leaderboardTopXp, forceRefresh: true),
        ]);
        if (!mounted) return;
        setState(() {
          final overview = results[0].payload;
          _hasError[tabIndex] = !results[0].success || !results[1].success ||
              overview is! Map || overview['my_level'] is! num ||
              !(results[1].payload is List ||
                (results[1].payload is Map && results[1].payload['data'] is List));
          if (results[0].success && results[0].payload is Map) {
            _overview = Map<String, dynamic>.from(results[0].payload as Map);
            if (_overview['season'] is Map) {
              _season = Map<String, dynamic>.from(_overview['season'] as Map);
            }
          }
          if (results[1].success) {
            final xpPayload = results[1].payload;
            _topXp = xpPayload is List
                ? xpPayload
                : (xpPayload is Map && xpPayload['data'] is List
                    ? xpPayload['data']
                    : []);
          }
        });
      } else if (tabIndex == 1) {
        final res = await ApiService.get(ApiEndpoints.leaderboardTopSupporters, forceRefresh: true);
        if (!mounted) return;
        if (res.success) {
          final supporterBody = res.payload;
          setState(() {
            _topSupporters = supporterBody is List
                ? supporterBody
                : ((supporterBody is Map ? supporterBody['data'] : null) ?? []);
            if (supporterBody is Map && supporterBody['season'] is Map) {
              _season ??= Map<String, dynamic>.from(supporterBody['season'] as Map);
            }
          });
        } else {
          setState(() => _hasError[tabIndex] = true);
        }
      } else if (tabIndex == 2) {
        final res = await ApiService.get(ApiEndpoints.leaderboardTopAuthors, forceRefresh: true);
        if (!mounted) return;
        if (res.success) {
          final authorBody = res.payload;
          setState(() {
            _topAuthors = authorBody is List
                ? authorBody
                : ((authorBody is Map ? authorBody['data'] : null) ?? []);
            if (authorBody is Map && authorBody['season'] is Map) {
              _season ??= Map<String, dynamic>.from(authorBody['season'] as Map);
            }
          });
        } else {
          setState(() => _hasError[tabIndex] = true);
        }
      }
    } catch (_) {
      if (mounted) setState(() => _hasError[tabIndex] = true);
    } finally {
      if (mounted) setState(() => _isLoading[tabIndex] = false);
      if (_hasError[tabIndex]) _loadedSubTabs.remove(tabIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          children: [
            // ─── Header ───
            _buildHeader(tokens, s),
            // ─── My Rank Card ───
            if (!_isLoading[0]) _buildMyRankCard(tokens, s),
            // ─── Comic Pill Tabs ───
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
                    border: Border.all(color: tokens.border, width: 1.5),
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
                    Tab(text: s.tr('Top XP', 'Top XP')),
                    Tab(text: s.tr('Top Supporters', 'Top Supporter')),
                    Tab(text: s.leaderboardTopAuthors),
                  ],
                ),
              ),
            ),
            // ─── Tab Views ───
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildTabContent(
                    0,
                    _topXp.where((item) {
                      final u = item is Map ? (item['user'] ?? item) : const {};
                      final role = (u is Map ? u['role'] : '')?.toString().toLowerCase() ?? '';
                      return role != 'author' && role != 'admin';
                    }).toList(),
                    'xp',
                    tokens,
                    s,
                  ),
                  _buildTabContent(1, _topSupporters, 'supporter', tokens, s),
                  _buildTabContent(2, _topAuthors.take(10).toList(), 'author', tokens, s),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabContent(
    int tabIndex,
    List<dynamic> items,
    String type,
    AppThemeTokens tokens,
    AppStrings s,
  ) {
    if (_isLoading[tabIndex]) {
      return Center(child: CircularProgressIndicator(color: tokens.accent));
    }
    if (_hasError[tabIndex]) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(s.tr('Unable to load rankings.', 'Peringkat belum dapat dimuat.')),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: () => _fetchTab(tabIndex),
          child: Text(s.retry),
        ),
      ]));
    }
    return _buildRankList(items, type, tokens, s);
  }

  Widget _buildHeader(AppThemeTokens tokens, AppStrings s) {
    final rawDays = _overview['days_remaining'];
    final int daysLeft = rawDays is num
        ? rawDays.toInt().clamp(0, 9999)
        : (_season != null && _season!['end_date'] != null
            ? (DateTime.tryParse(_season!['end_date'].toString())
                        ?.difference(DateTime.now())
                        .inDays ??
                    0)
                .clamp(0, 9999)
            : 0);

    return PopPageHeader(
      title: s.leaderboardTitle,
      subtitle: _season != null
          ? s.tr('${_season!['name']} • $daysLeft days left', '${_season!['name']} • $daysLeft hari lagi')
          : s.tr('Top readers & creators ranking', 'Peringkat pembaca & author teratas'),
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
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PopPanel(
            onTap: () => _showSeasonRewardsModal(context, tokens),
            padding: const EdgeInsets.all(8),
            borderRadius: tokens.buttonRadius,
            shadowOffset: const Offset(2, 2),
            backgroundColor: tokens.surface,
            child: Icon(
              Icons.workspace_premium_outlined,
              color: Colors.amber[700],
              size: 20,
            ),
          ),
          const SizedBox(width: 8),
          PopPanel(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ReaderGuideScreen()),
            ),
            padding: const EdgeInsets.all(8),
            borderRadius: tokens.buttonRadius,
            shadowOffset: const Offset(2, 2),
            backgroundColor: tokens.surface,
            child: Icon(
              Icons.school_outlined,
              color: tokens.accent,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMyRankCard(AppThemeTokens tokens, AppStrings s) {
    final mySeasonXp = _overview['my_season_xp'];
    final mySeasonSpending = _overview['my_season_spending'];
    final mySeasonEarning = _overview['my_season_earning'];
    final myXp = _overview['my_xp'];
    final myLevel = _overview['my_level'] ?? 1;
    final myRank = _asInt(_overview['my_rank']);
    final nextLevelXp = _overview['next_level_xp'] ?? 100;
    final totalXp = myXp?['total_xp'] ?? 0;
    final seasonXp = mySeasonXp?['xp'] ?? 0;
    final seasonSpent = mySeasonSpending?['total_spent'] ?? 0;
    final seasonEarned = mySeasonEarning?['total_earned'] ?? 0;

    final supporterLevel = _overview['my_supporter_level'];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: PopPanel(
        padding: const EdgeInsets.all(14),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(3, 3),
        borderWidth: tokens.borderWidth,
        backgroundColor: tokens.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (supporterLevel != null) ...[
                  PopTag(
                    label: (supporterLevel['name'] ?? '').toString().toUpperCase(),
                    isAccent: true,
                    fontSize: 10,
                  ),
                  const SizedBox(width: 8),
                ],
                if (myRank != null && myRank > 0) ...[
                  PopTag(
                    label: '#$myRank',
                    isAccent: true,
                    fontSize: 10.5,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  ),
                  const SizedBox(width: 8),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: tokens.surfaceSecondary,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: tokens.border,
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    'Level $myLevel',
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  'XP $totalXp / $nextLevelXp',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Tactile XP Progress Bar
            Container(
              height: 10,
              decoration: BoxDecoration(
                color: tokens.surfaceSecondary,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: tokens.border,
                  width: 1.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: nextLevelXp > 0
                      ? (totalXp / nextLevelXp).clamp(0.0, 1.0)
                      : 0,
                  backgroundColor: Colors.transparent,
                  valueColor: AlwaysStoppedAnimation(tokens.accent),
                ),
              ),
            ),
            const SizedBox(height: 10),
            // Season Stats Row
            Row(
              children: [
                _buildStatChip(
                  icon: Icons.bolt_rounded,
                  label: '$seasonXp XP',
                  color: Colors.amber[800]!,
                  tokens: tokens,
                ),
                const SizedBox(width: 8),
                _buildStatChip(
                  icon: Icons.monetization_on_outlined,
                  label: s.tr('$seasonSpent spent', '$seasonSpent dipakai'),
                  color: Colors.green[700]!,
                  tokens: tokens,
                ),
                if (seasonEarned > 0) ...[
                  const SizedBox(width: 8),
                  _buildStatChip(
                    icon: Icons.savings_outlined,
                    label: s.tr('$seasonEarned earned', '$seasonEarned didapat'),
                    color: Colors.blue[700]!,
                    tokens: tokens,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatChip({
    required IconData icon,
    required String label,
    required Color color,
    required AppThemeTokens tokens,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: tokens.surfaceSecondary,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: tokens.border,
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: tokens.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRankList(
    List<dynamic> items,
    String type,
    AppThemeTokens tokens,
    AppStrings s,
  ) {
    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.leaderboard_outlined,
              size: 48,
              color: tokens.textSecondary.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 8),
            Text(
              s.tr('No data yet', 'Belum ada data'),
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                color: tokens.textSecondary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: tokens.accent,
      onRefresh: _fetchAll,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          return _buildRankTile(item, index + 1, type, tokens, s);
        },
      ),
    );
  }

  Widget _buildRankTile(
    Map<String, dynamic> item,
    int rank,
    String type,
    AppThemeTokens tokens,
    AppStrings s,
  ) {
    final userData = item['user'] ?? item['author'] ?? item;

    final String name;
    final String? avatar;
    if (type == 'author') {
      name = userData['pen_name'] ?? userData['name'] ?? s.tr('Creator', 'Author');
      avatar = userData['author_avatar_url'] ?? userData['avatar_url'];
    } else {
      name = userData['name'] ?? s.tr('User', 'Pengguna');
      avatar = userData['avatar_url'];
    }

    String statValue;
    IconData statIcon;
    Color statColor;

    if (type == 'xp') {
      statValue = '${_formatNumber(item['xp'] ?? 0)} XP';
      statIcon = Icons.bolt_rounded;
      statColor = Colors.amber[800]!;
    } else if (type == 'supporter') {
      statValue = s.tr(
        '${_formatNumber(item['total_spent'] ?? 0)} Coins',
        '${_formatNumber(item['total_spent'] ?? 0)} Koin',
      );
      statIcon = Icons.monetization_on_outlined;
      statColor = Colors.green[700]!;
    } else {
      statValue = s.tr(
        '${_formatNumber(item['total_earned'] ?? 0)} Coins',
        '${_formatNumber(item['total_earned'] ?? 0)} Koin',
      );
      statIcon = Icons.savings_outlined;
      statColor = Colors.blue[700]!;
    }

    final supporterLevel = userData['supporter_level'] ?? item['supporter_level'];
    String? badgeName;
    if (supporterLevel != null) {
      badgeName = supporterLevel['name'];
    }
    final authorTier = userData['author_tier'] ?? item['author_tier'];

    final int? targetId = _asInt(item['user_id']) ??
        _asInt(userData['id']) ??
        _asInt(userData['author_id']);

    final isPodium = rank <= 3;
    final podiumColors = [
      const Color(0xFFFFD54F), // Gold
      const Color(0xFFCFD8DC), // Silver
      const Color(0xFFFFCC80), // Bronze
    ];
    final podiumAccent = isPodium ? podiumColors[rank - 1] : tokens.surface;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PopPanel(
        onTap: targetId == null ? null : () => _openProfile(targetId, type),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        borderRadius: tokens.cardRadius,
        shadowOffset: isPodium ? const Offset(2.5, 2.5) : const Offset(1.5, 1.5),
        borderWidth: tokens.borderWidth,
        backgroundColor: isPodium ? podiumAccent.withValues(alpha: 0.35) : tokens.surface,
        child: Row(
          children: [
            // Rank Badge
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: isPodium ? podiumAccent : tokens.surfaceSecondary,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: tokens.border,
                  width: 1.5,
                ),
              ),
              child: Center(
                child: Text(
                  '#$rank',
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            // Avatar with ink border
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: tokens.border,
                  width: 1.5,
                ),
              ),
              child: CircleAvatar(
                radius: 18,
                backgroundColor: tokens.surfaceSecondary,
                backgroundImage: avatar != null
                    ? NetworkImage(ApiService.getImageUrl(avatar))
                    : null,
                child: avatar == null
                    ? Icon(Icons.person, color: tokens.textSecondary, size: 18)
                    : null,
              ),
            ),
            const SizedBox(width: 10),
            // Name + Badge/Tier
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UserNameplateWidget(
                    name: name,
                    username: userData['username']?.toString(),
                    nameplateId: type == 'supporter'
                        ? (rank <= 3
                            ? 'royal_gem'
                            : rank <= 10
                                ? 'top_ten'
                                : 'default')
                        : (rank == 1
                            ? 'gold_champion'
                            : rank == 2
                                ? 'silver_podium'
                                : rank == 3
                                    ? 'bronze_podium'
                                    : rank <= 10
                                        ? 'top_ten'
                                        : 'default'),
                    specialBadge: type == 'xp'
                        ? (rank == 1
                            ? 'season_champion'
                            : rank == 2
                                ? 'season_runner_up'
                                : rank == 3
                                    ? 'season_bronze'
                                    : rank <= 10
                                        ? 'top_10'
                                        : null)
                        : type == 'supporter'
                            ? (rank == 1
                                ? 'emperor_supporter'
                                : rank <= 3
                                    ? 'royal_supporter'
                                    : rank <= 10
                                        ? 'top_supporter'
                                        : null)
                            : (rank == 1
                                ? 'author_of_season'
                                : rank == 2
                                    ? 'elite_author'
                                    : rank == 3
                                        ? 'podium_author'
                                        : rank <= 10
                                            ? 'top_10_author'
                                            : null),
                    authorTier: type == 'author' ? authorTier?.toString() : null,
                    isAuthorPro: userData['is_author_pro'] == true,
                    role: type == 'author' ? 'author' : userData['role']?.toString(),
                    rank: rank,
                    fontSize: 12.0,
                    showHandle: true,
                  ),
                  if (type == 'author' && authorTier != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      authorTier.toString().toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: tokens.accent,
                      ),
                    ),
                  ] else if (badgeName != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      badgeName,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // Stat pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: tokens.surfaceSecondary,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: tokens.border,
                  width: 1.2,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(statIcon, size: 14, color: statColor),
                  const SizedBox(width: 4),
                  Text(
                    statValue,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  int? _asInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    return int.tryParse(value.toString());
  }

  void _openProfile(int id, String type) {
    final Widget screen = type == 'author'
        ? AuthorProfileScreen(authorId: id)
        : ReaderProfileScreen(userId: id);
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  String _formatNumber(dynamic value) {
    final num = int.tryParse(value.toString()) ?? 0;
    if (num >= 1000000) {
      return '${(num / 1000000).toStringAsFixed(1)}M';
    } else if (num >= 1000) {
      return '${(num / 1000).toStringAsFixed(1)}K';
    }
    return num.toString();
  }

  void _showSeasonRewardsModal(BuildContext context, AppThemeTokens tokens) {
    showModalBottomSheet(
      context: context,
      backgroundColor: tokens.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final s = ctx.strings;
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          expand: false,
          builder: (_, scrollCtrl) {
            return ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(20),
              children: [
                Row(
                  children: [
                    Icon(Icons.workspace_premium, color: Colors.amber[700], size: 24),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.tr('Season Tournament Rewards Catalog', 'Katalog Hadiah Turnamen Musim'),
                        style: TextStyle(
                          fontFamily: tokens.displayFamily,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  s.tr(
                    'Official 90-day AltVerse season tournament rewards. Coins are distributed automatically at season end.',
                    'Hadiah turnamen 90 hari resmi Altverse. Koin dibagikan secara otomatis pada akhir musim.',
                  ),
                  style: TextStyle(fontSize: 11, color: tokens.textSecondary),
                ),
                const SizedBox(height: 16),
                _buildRewardCategoryCard(
                  title: s.tr('Top Reader XP', 'Top Reader XP'),
                  icon: Icons.monetization_on_outlined,
                  color: Colors.amber[700]!,
                  tokens: tokens,
                  items: [
                    s.tr(
                      'Rank #1: 100 Coins + Champion Badge + Apex Gold Nameplate',
                      'Peringkat #1: 100 Koin + Champion Badge + Apex Gold Nameplate',
                    ),
                    s.tr(
                      'Rank #2: 60 Coins + Silver Podium Badge + Silver Sheen Nameplate',
                      'Peringkat #2: 60 Koin + Podium Perak Badge + Silver Sheen Nameplate',
                    ),
                    s.tr(
                      'Rank #3: 40 Coins + Bronze Podium Badge + Bronze Sheen Nameplate',
                      'Peringkat #3: 40 Koin + Podium Perunggu Badge + Bronze Sheen Nameplate',
                    ),
                    s.tr(
                      'Rank #4 - #10: 20 Coins + Top 10 Global Badge + Top 10 Slate Nameplate',
                      'Peringkat #4 - #10: 20 Koin + Top 10 Global Badge + Top 10 Slate Nameplate',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildRewardCategoryCard(
                  title: s.tr('Top 10 Creators (AU Authors)', 'Top 10 Author (Kreator AU)'),
                  icon: Icons.verified_outlined,
                  color: Colors.pink[400]!,
                  tokens: tokens,
                  items: [
                    s.tr(
                      'Rank #1: 30 Days Author Pro + Home Featured Banner + Author of Season Badge',
                      'Peringkat #1: 30 Hari Author Pro + Featured Banner Beranda + Author of Season Badge',
                    ),
                    s.tr(
                      'Rank #2: 14 Days Author Pro + Featured Recommendation + Elite Author Badge',
                      'Peringkat #2: 14 Hari Author Pro + Rekomendasi Unggulan + Elite Author Badge',
                    ),
                    s.tr(
                      'Rank #3: 7 Days Author Pro + Podium Author Badge',
                      'Peringkat #3: 7 Hari Author Pro + Podium Author Badge',
                    ),
                    s.tr(
                      'Rank #4 - #10: Top 10 Author Badge',
                      'Peringkat #4 - #10: Badge Top 10 Author',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildRewardCategoryCard(
                  title: s.tr('Top Supporters (Top Donors)', 'Top Supporter (Sultan Donatur)'),
                  icon: Icons.diamond_outlined,
                  color: Colors.teal[400]!,
                  tokens: tokens,
                  items: [
                    s.tr(
                      'Rank #1: Emperor Supporter Badge + Imperial Violet Nameplate + AU Spotlight',
                      'Peringkat #1: Emperor Supporter Badge + Imperial Violet Nameplate + Spotlight AU',
                    ),
                    s.tr(
                      'Rank #2 - #3: Royal Supporter Badge + Royal Diamond Nameplate',
                      'Peringkat #2 - #3: Royal Supporter Badge + Royal Diamond Nameplate',
                    ),
                    s.tr(
                      'Rank #4 - #10: Top Supporter Badge',
                      'Peringkat #4 - #10: Top Supporter Badge',
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildRewardCategoryCard({
    required String title,
    required IconData icon,
    required Color color,
    required AppThemeTokens tokens,
    required List<String> items,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.surfaceSecondary,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...items.map(
            (it) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ', style: TextStyle(color: tokens.textSecondary, fontSize: 11)),
                  Expanded(
                    child: Text(
                      it,
                      style: TextStyle(fontSize: 11, color: tokens.textPrimary, height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
