// leaderboard_screen.dart
import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import 'reader_guide_screen.dart';
import '../../reader/screens/reader_profile_screen.dart';
import '../../reader/screens/author_profile_screen.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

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
  bool _isLoading = true;
  final Set<int> _loadedSubTabs = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_onSubTabChanged);
    _seedFromCache();
    _fetchTab(0);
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
      _isLoading = false;
    }
    final xp = ApiService.getCached(ApiEndpoints.leaderboardTopXp);
    if (xp != null && xp.success) {
      final p = xp.payload;
      _topXp = p is List ? List.from(p) : (p is Map && p['data'] is List ? List.from(p['data'] as List) : []);
      _isLoading = false;
    }
    final sup = ApiService.getCached(ApiEndpoints.leaderboardTopSupporters);
    if (sup != null && sup.success) {
      final p = sup.payload;
      _topSupporters = p is List ? List.from(p) : (p is Map && p['data'] is List ? List.from(p['data'] as List) : []);
    }
    final auth = ApiService.getCached(ApiEndpoints.leaderboardTopAuthors);
    if (auth != null && auth.success) {
      final p = auth.payload;
      _topAuthors = p is List ? List.from(p) : (p is Map && p['data'] is List ? List.from(p['data'] as List) : []);
    }
  }

  Future<void> _fetchAll() => _fetchTab(_tabController.index);

  Future<void> _fetchTab(int tabIndex) async {
    _loadedSubTabs.add(tabIndex);
    if (_overview.isEmpty && _topXp.isEmpty && mounted) {
      setState(() => _isLoading = true);
    }
    try {
      if (tabIndex == 0) {
        final results = await Future.wait([
          ApiService.get(ApiEndpoints.leaderboardOverview),
          ApiService.get(ApiEndpoints.leaderboardTopXp),
        ]);
        if (!mounted) return;
        setState(() {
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
          _isLoading = false;
        });
      } else if (tabIndex == 1) {
        final res = await ApiService.get(ApiEndpoints.leaderboardTopSupporters);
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
            _isLoading = false;
          });
        }
      } else if (tabIndex == 2) {
        final res = await ApiService.get(ApiEndpoints.leaderboardTopAuthors);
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
            _isLoading = false;
          });
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          children: [
            // ─── Header ───
            _buildHeader(tokens),
            // ─── My Rank Card ───
            if (!_isLoading) _buildMyRankCard(tokens),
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
                  tabs: const [
                    Tab(text: 'Top XP'),
                    Tab(text: 'Top Supporter'),
                    Tab(text: 'Top Author'),
                  ],
                ),
              ),
            ),
            // ─── Tab Views ───
            Expanded(
              child: _isLoading
                  ? Center(
                      child: CircularProgressIndicator(color: tokens.accent),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildRankList(_topXp, 'xp', tokens),
                        _buildRankList(_topSupporters, 'supporter', tokens),
                        _buildRankList(_topAuthors, 'author', tokens),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(AppThemeTokens tokens) {
    final daysLeft = _season != null
        ? DateTime.parse(_season!['end_date']).difference(DateTime.now()).inDays
        : 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: PopSectionTitle(
              title: 'Leaderboard',
              subtitle: _season != null
                  ? '${_season!['name']} • $daysLeft hari lagi'
                  : 'Peringkat pembaca & author teratas',
            ),
          ),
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

  Widget _buildMyRankCard(AppThemeTokens tokens) {
    final mySeasonXp = _overview['my_season_xp'];
    final mySeasonSpending = _overview['my_season_spending'];
    final mySeasonEarning = _overview['my_season_earning'];
    final myXp = _overview['my_xp'];
    final myLevel = _overview['my_level'] ?? 0;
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
                  label: '$seasonSpent spent',
                  color: Colors.green[700]!,
                  tokens: tokens,
                ),
                if (seasonEarned > 0) ...[
                  const SizedBox(width: 8),
                  _buildStatChip(
                    icon: Icons.savings_outlined,
                    label: '$seasonEarned earned',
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
              'Belum ada data',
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
          return _buildRankTile(item, index + 1, type, tokens);
        },
      ),
    );
  }

  Widget _buildRankTile(
    Map<String, dynamic> item,
    int rank,
    String type,
    AppThemeTokens tokens,
  ) {
    final userData = item['user'] ?? item['author'] ?? item;

    final String name;
    final String? avatar;
    if (type == 'author') {
      name = userData['pen_name'] ?? userData['name'] ?? 'Author';
      avatar = userData['author_avatar_url'] ?? userData['avatar_url'];
    } else {
      name = userData['name'] ?? 'User';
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
      statValue = '${_formatNumber(item['total_spent'] ?? 0)} Coins';
      statIcon = Icons.monetization_on_outlined;
      statColor = Colors.green[700]!;
    } else {
      statValue = '${_formatNumber(item['total_earned'] ?? 0)} Coins';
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
                  Text(
                    name,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
}
