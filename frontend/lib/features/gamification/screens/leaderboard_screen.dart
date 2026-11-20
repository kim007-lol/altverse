// leaderboard_screen.dart
import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../../core/widgets/user_nameplate.dart';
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
  final List<bool> _isLoading = [true, true, true];
  final List<bool> _hasError = [false, false, false];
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

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          children: [
            // ─── Header ───
            _buildHeader(tokens),
            // ─── My Rank Card ───
            if (!_isLoading[0]) _buildMyRankCard(tokens),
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
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildTabContent(0, _topXp, 'xp', tokens),
                  _buildTabContent(1, _topSupporters, 'supporter', tokens),
                  _buildTabContent(2, _topAuthors, 'author', tokens),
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
  ) {
    if (_isLoading[tabIndex]) {
      return Center(child: CircularProgressIndicator(color: tokens.accent));
    }
    if (_hasError[tabIndex]) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Peringkat belum dapat dimuat.'),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: () => _fetchTab(tabIndex),
          child: const Text('Coba Lagi'),
        ),
      ]));
    }
    return _buildRankList(items, type, tokens);
  }

  Widget _buildHeader(AppThemeTokens tokens) {
    final daysLeft = _season != null
        ? DateTime.parse(_season!['end_date']).difference(DateTime.now()).inDays
        : 0;

    return PopPageHeader(
      title: 'Leaderboard',
      subtitle: _season != null
                  ? '${_season!['name']} • $daysLeft hari lagi'
                  : 'Peringkat pembaca & author teratas',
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
                  UserNameplateWidget(
                    name: name,
                    username: userData['username']?.toString(),
                    nameplateId: userData['nameplate_id']?.toString(),
                    specialBadge: userData['special_badge']?.toString(),
                    authorTier: authorTier?.toString(),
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
                        'Katalog Hadiah Turnamen Musim',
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
                  'Hadiah turnamen 90 hari resmi Altverse. Koin dibagikan secara otomatis pada akhir musim.',
                  style: TextStyle(fontSize: 11, color: tokens.textSecondary),
                ),
                const SizedBox(height: 16),
                _buildRewardCategoryCard(
                  title: 'Top Reader XP',
                  icon: Icons.monetization_on_outlined,
                  color: Colors.amber[700]!,
                  tokens: tokens,
                  items: [
                    'Peringkat #1: 100 Koin + Champion Badge + Apex Gold Nameplate',
                    'Peringkat #2: 60 Koin + Podium Perak Badge + Silver Sheen Nameplate',
                    'Peringkat #3: 40 Koin + Podium Perunggu Badge + Bronze Sheen Nameplate',
                    'Peringkat #4 - #10: 20 Koin + Top 10 Global Badge + Top 10 Slate Nameplate',
                  ],
                ),
                const SizedBox(height: 12),
                _buildRewardCategoryCard(
                  title: 'Top Author (Kreator AU)',
                  icon: Icons.verified_outlined,
                  color: Colors.pink[400]!,
                  tokens: tokens,
                  items: [
                    'Peringkat #1: 60 Hari Author Pro + Featured Banner Beranda + Author of Season Badge',
                    'Peringkat #2 - #3: 30 Hari Author Pro + Rekomendasi Unggulan + Elite Author Badge',
                    'Peringkat #4 - #10: 14 Hari Author Pro + Top Author Badge',
                  ],
                ),
                const SizedBox(height: 12),
                _buildRewardCategoryCard(
                  title: 'Top Supporter (Sultan Donatur)',
                  icon: Icons.diamond_outlined,
                  color: Colors.teal[400]!,
                  tokens: tokens,
                  items: [
                    'Peringkat #1: Emperor Supporter Badge + Imperial Violet Nameplate + Spotlight AU',
                    'Peringkat #2 - #3: Royal Supporter Badge + Royal Diamond Nameplate',
                    'Peringkat #4 - #10: Top Supporter Badge',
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
