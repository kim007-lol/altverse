// dashboard_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/utils/money_rules.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/loading_screen.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../shared/providers/notification_provider.dart';
import 'author_notification_screen.dart';
import 'author_pro_screen.dart';
import 'episode_management_screen.dart';
import 'withdrawal_screen.dart';

class AuthorDashboardScreen extends StatefulWidget {
  const AuthorDashboardScreen({super.key});

  @override
  State<AuthorDashboardScreen> createState() => AuthorDashboardScreenState();
}

class AuthorDashboardScreenState extends State<AuthorDashboardScreen>
    with AutomaticKeepAliveClientMixin<AuthorDashboardScreen> {
  @override
  bool get wantKeepAlive => true;

  bool _isLoading = true;
  String? _errorMessage;

  Map<String, dynamic>? _stats;
  List<dynamic> _allSeries = [];
  bool _isAuthorPro = MoneyRules.current.isAuthorPro;
  int _proDaysLeft = MoneyRules.current.authorProDaysLeft;
  DateTime? _proExpiryDate = MoneyRules.current.authorProUntil;

  @override
  void initState() {
    super.initState();
    _seedFromCache();
    fetchDashboardData();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<NotificationProvider>().fetchUnreadCount();
      }
    });
  }

  void _seedFromCache() {
    final cachedDash = ApiService.getCached(ApiEndpoints.authorDashboard);
    final cachedSeries = ApiService.getCached(ApiEndpoints.authorSeries);
    if (cachedSeries != null && cachedSeries.success && cachedSeries.payload is List) {
      _allSeries = List<dynamic>.from(cachedSeries.payload as List);
    }
    if (cachedDash != null && cachedDash.success) {
      _applyDashboardPayload(cachedDash.payload, _allSeries);
      _isLoading = false;
    }
  }

  void _applyDashboardPayload(dynamic data, List<dynamic> allSeries) {
    final stats = (data is Map ? data['stats'] : null) ?? {};
    final proMeta = (data is Map ? data['author_pro'] : null);
    if (proMeta is Map) {
      _isAuthorPro = proMeta['is_active'] == true;
      _proDaysLeft = (proMeta['days_left'] as num?)?.toInt() ??
          MoneyRules.current.authorProDaysLeft;
      final rawUntil = proMeta['until']?.toString();
      if (rawUntil != null && rawUntil.isNotEmpty) {
        final dt = DateTime.tryParse(rawUntil);
        if (dt != null) {
          _proExpiryDate = dt.toLocal();
        }
      }
    }

    int totalEpisodes = 0;
    for (final s in allSeries) {
      if (s is Map) {
        totalEpisodes += (s['episodes_count'] as num?)?.toInt() ?? 0;
      }
    }

    _stats = {
      'total_views': (stats['total_views'] as num?)?.toInt() ?? 0,
      'followers': (stats['followers'] as num?)?.toInt() ??
          (stats['total_followers'] as num?)?.toInt() ??
          0,
      'total_series': (stats['total_series'] as num?)?.toInt() ?? allSeries.length,
      'total_episodes': (stats['total_episodes'] as num?)?.toInt() ?? totalEpisodes,
    };
  }

  // ─── Data Fetching ───
  Future<void> fetchDashboardData({bool forceRefresh = false}) async {
    context.read<AuthProvider>().refreshProfile();
    MoneyRules.refresh().then((_) {
      if (mounted) {
        setState(() {
          _isAuthorPro = MoneyRules.current.isAuthorPro;
          _proDaysLeft = MoneyRules.current.authorProDaysLeft;
          _proExpiryDate = MoneyRules.current.authorProUntil;
        });
      }
    });
    try {
      final results = await Future.wait([
        ApiService.get(ApiEndpoints.authorDashboard, forceRefresh: forceRefresh),
        ApiService.get(ApiEndpoints.authorSeries, forceRefresh: forceRefresh),
      ]);
      if (!mounted) return;

      final dashResponse = results[0];
      final seriesResponse = results[1];

      if (dashResponse.success) {
        List<dynamic> allSeries = _allSeries;
        if (seriesResponse.success && seriesResponse.payload is List) {
          allSeries = List<dynamic>.from(seriesResponse.payload as List);
        }

        setState(() {
          _allSeries = allSeries;
          _applyDashboardPayload(dashResponse.payload, allSeries);
          _errorMessage = null;
          _isLoading = false;
        });
      } else if (_stats == null) {
        setState(() {
          _errorMessage = AppStrings.current.tr(
            'Failed to load data from server (${dashResponse.statusCode})',
            'Gagal memuat data dari server (${dashResponse.statusCode})',
          );
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      if (!mounted) return;
      if (_stats == null) {
        setState(() {
          _errorMessage = AppStrings.current.networkOfflineMessage;
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    }
  }

  // ─── Helper ───
  String _formatNumber(num number) {
    if (number >= 1000000) return '${(number / 1000000).toStringAsFixed(1)}M';
    if (number >= 1000) return '${(number / 1000).toStringAsFixed(1)}K';
    return number.toInt().toString();
  }

  List<dynamic> get _drafts =>
      _allSeries.where((s) => s['status'] == 'draft').toList();

  List<dynamic> get _scheduled =>
      _allSeries.where((s) => s['status'] == 'scheduled').toList();

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final s = context.strings;
    final proExpiryLabel = _proExpiryDate != null
        ? s.formatDate(_proExpiryDate!)
        : MoneyRules.current.formattedProExpiry;

    if (_isLoading) {
      return LoadingScreen(
        color: theme.primaryColor,
        backgroundColor: theme.scaffoldBackgroundColor,
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.wifi_off_rounded, size: 64, color: Colors.red[300]),
                const SizedBox(height: 16),
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey[700], fontSize: 16),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () {
                    setState(() {
                      _isLoading = true;
                      _errorMessage = null;
                    });
                    fetchDashboardData();
                  },
                  icon: const Icon(Icons.refresh),
                  label: Text(s.retry),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.primaryColor,
                    foregroundColor: theme.colorScheme.onPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Stack(
          children: [
            RefreshIndicator(
              onRefresh: fetchDashboardData,
              color: tokens.accent,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ─── Greeting + Notification ───
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    s.tr('Hi, Author', 'Halo, Author'),
                                    style: TextStyle(
                                      fontFamily: tokens.displayFamily,
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.5,
                                      color: tokens.textPrimary,
                                    ),
                                  ),
                                  Tooltip(
                                    message: _isAuthorPro
                                        ? s.tr(
                                            'Author Pro Active ($_proDaysLeft days left, until $proExpiryLabel). Tap for details.',
                                            'Author Pro Aktif (Sisa $_proDaysLeft Hari, s/d $proExpiryLabel). Ketuk untuk detail.',
                                          )
                                        : s.tr(
                                            'Free accounts have a 20% withdrawal fee. Tap to upgrade to Author Pro (0% fee).',
                                            'Akun Free dikenakan potongan 20% saat tarik dana. Ketuk untuk upgrade ke Author Pro (0% potongan).',
                                          ),
                                    child: GestureDetector(
                                      onTap: _openAuthorProScreen,
                                      child: PopTag(
                                        label: _isAuthorPro
                                            ? s.tr(
                                                'AUTHOR PRO • $_proDaysLeft DAYS',
                                                'AUTHOR PRO • $_proDaysLeft HARI',
                                              )
                                            : s.tr(
                                                'FREE AUTHOR • UPGRADE PRO',
                                                'FREE AUTHOR • UPGRADE PRO',
                                              ),
                                        icon: _isAuthorPro
                                            ? Icons.workspace_premium_rounded
                                            : Icons.arrow_upward_rounded,
                                        backgroundColor: _isAuthorPro
                                            ? tokens.accent
                                            : tokens.accentSecondary,
                                        textColor: _isAuthorPro
                                            ? Colors.white
                                            : tokens.textPrimary,
                                        fontSize: 9.5,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                s.tr(
                                  'Continue building your story today.',
                                  'Lanjutkan membangun ceritamu hari ini.',
                                ),
                                style: TextStyle(
                                  fontFamily: AppTheme.bodyFontFamily,
                                  fontSize: 13,
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                    PopPanel(
                      borderRadius: 20,
                      padding: EdgeInsets.zero,
                      shadowOffset: const Offset(2, 2),
                      color: tokens.surface,
                      child: IconButton(
                        tooltip: s.authorNotificationsTitle,
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AuthorNotificationScreen(),
                            ),
                          ).then((_) {
                            if (context.mounted) {
                              context.read<NotificationProvider>().fetchUnreadCount();
                            }
                          });
                        },
                        icon: Consumer<NotificationProvider>(
                          builder: (context, notifProvider, child) {
                            if (notifProvider.unreadCount > 0) {
                              return Badge(
                                label: Text(notifProvider.unreadCount > 99 ? '99+' : notifProvider.unreadCount.toString()),
                                child: Icon(Icons.notifications_none_rounded, color: tokens.textPrimary),
                              );
                            }
                            return Icon(Icons.notifications_none_rounded, color: tokens.textPrimary);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // ─── Quick Stats Cards ───
                Row(
                  children: [
                    _StatCard(
                      title: s.authorTotalViews,
                      value: _formatNumber(_stats!['total_views']),
                      icon: Icons.visibility_rounded,
                      color: tokens.accent,
                      tokens: tokens,
                    ),
                    const SizedBox(width: 12),
                    _StatCard(
                      title: s.followersTitle,
                      value: _formatNumber(_stats!['followers']),
                      icon: Icons.people_rounded,
                      color: tokens.accentSecondary,
                      tokens: tokens,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _StatCard(
                      title: s.tr('Total Series', 'Total Series'),
                      value: _stats!['total_series'].toString(),
                      icon: Icons.auto_stories_rounded,
                      color: tokens.accentSecondary,
                      tokens: tokens,
                    ),
                    const SizedBox(width: 12),
                    _StatCard(
                      title: s.seriesEpisodesTitle,
                      value: _stats!['total_episodes'].toString(),
                      icon: Icons.layers_rounded,
                      color: tokens.accent,
                      tokens: tokens,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ─── Earnings Card ───
                Builder(
                  builder: (context) {
                    final user = context.watch<AuthProvider>().user;
                    final coins = user?['coins'] ?? 0;
                    return PopPanel(
                      onTap: () {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const WithdrawalScreen()));
                      },
                      color: tokens.surface,
                      borderRadius: tokens.cardRadius,
                      shadowOffset: const Offset(4, 4),
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: tokens.accentSecondary,
                              borderRadius: BorderRadius.circular(tokens.controlRadius),
                              border: Border.all(color: tokens.border, width: tokens.borderWidth),
                            ),
                            child: Icon(Icons.monetization_on_rounded, color: tokens.textPrimary, size: 28),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.authorTotalEarnings,
                                  style: TextStyle(
                                    fontFamily: AppTheme.bodyFontFamily,
                                    color: tokens.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$coins ${s.tr('Coins', 'Koin')}',
                                  style: TextStyle(
                                    fontFamily: tokens.displayFamily,
                                    color: tokens.textPrimary,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  '≈ Rp ${_formatNumber(MoneyRules.toRupiah(coins))}',
                                  style: TextStyle(
                                    fontFamily: AppTheme.bodyFontFamily,
                                    color: tokens.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopButton(
                            text: s.tr('Withdraw', 'Tarik'),
                            icon: Icons.account_balance_wallet_rounded,
                            isFullWidth: false,
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            fontSize: 12,
                            backgroundColor: tokens.accent,
                            onPressed: () {
                              Navigator.push(context, MaterialPageRoute(builder: (_) => const WithdrawalScreen()));
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 24),

                // ─── Draft Reminder Section ───
                if (_drafts.isNotEmpty) ...[
                  PopSectionTitle(
                    title: '${s.seriesFilterDraft} (${_drafts.length})',
                    icon: Icons.edit_note_rounded,
                  ),
                  const SizedBox(height: 6),
                  ..._drafts.take(3).map(
                        (series) => _QuickSeriesCard(
                          title: series['title'] ?? s.tr('Untitled', 'Tanpa Judul'),
                          subtitle:
                              '${s.episodeCountLabel((series['episodes_count'] as num?)?.toInt() ?? 0)} · ${s.tr('Draft', 'Draf')}',
                          coverUrl: series['cover_url'],
                          tokens: tokens,
                          onTap: () => _openSeriesDetail(series),
                        ),
                      ),
                  const SizedBox(height: 16),
                ],

                // ─── Scheduled Section ───
                if (_scheduled.isNotEmpty) ...[
                  PopSectionTitle(
                    title: s.tr(
                      'Scheduled (${_scheduled.length})',
                      'Terjadwal (${_scheduled.length})',
                    ),
                    icon: Icons.schedule_rounded,
                  ),
                  const SizedBox(height: 6),
                  ..._scheduled.take(2).map(
                        (series) => _QuickSeriesCard(
                          title: series['title'] ?? s.tr('Untitled', 'Tanpa Judul'),
                          subtitle:
                              '${s.episodeCountLabel((series['episodes_count'] as num?)?.toInt() ?? 0)} · ${s.tr('Scheduled', 'Terjadwal')}',
                          coverUrl: series['cover_url'],
                          tokens: tokens,
                          onTap: () => _openSeriesDetail(series),
                        ),
                      ),
                  const SizedBox(height: 16),
                ],

                // ─── Performance Snapshot ───
                PopSectionTitle(
                  title: s.tr('Performance Snapshot', 'Ringkasan Performa'),
                  icon: Icons.trending_up_rounded,
                ),
                const SizedBox(height: 6),
                PopPanel(
                  color: tokens.surfaceAlt,
                  borderRadius: tokens.cardRadius,
                  shadowOffset: const Offset(3, 3),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.auto_stories_rounded, size: 16, color: tokens.accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.tr(
                                'Total ${_allSeries.length} series · ${_stats!['total_episodes']} episodes',
                                'Total ${_allSeries.length} series · ${_stats!['total_episodes']} episode',
                              ),
                              style: TextStyle(
                                fontFamily: AppTheme.bodyFontFamily,
                                fontSize: 13,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(Icons.visibility_rounded, size: 16, color: tokens.accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.tr(
                                '${_formatNumber(_stats!['total_views'])} total views',
                                '${_formatNumber(_stats!['total_views'])} total tayangan',
                              ),
                              style: TextStyle(
                                fontFamily: AppTheme.bodyFontFamily,
                                fontSize: 13,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_allSeries.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(height: tokens.borderWidth, color: tokens.border),
                        const SizedBox(height: 12),
                        Text(
                          s.tr('TOP SERIES', 'SERIES TERATAS'),
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: tokens.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ..._topSeries().map(
                          (series) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    series['title'] ?? '',
                                    style: TextStyle(
                                      fontFamily: tokens.displayFamily,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: tokens.textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                PopTag(
                                  label: s.tr(
                                    '${_formatNumber(series['total_views'] ?? 0)} VIEWS',
                                    '${_formatNumber(series['total_views'] ?? 0)} TAYANGAN',
                                  ),
                                  icon: Icons.visibility_rounded,
                                  backgroundColor: tokens.surface,
                                  textColor: tokens.textSecondary,
                                  fontSize: 9,
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 12,
              child: _buildFloatingAuthorProCard(tokens, s, proExpiryLabel),
            ),
          ],
        ),
      ),
    );
  }

  void _openAuthorProScreen() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AuthorProScreen()),
    );
    fetchDashboardData();
  }

  Widget _buildFloatingAuthorProCard(
    AppThemeTokens tokens,
    AppStrings s,
    String proExpiryLabel,
  ) {
    final tooltipText = _isAuthorPro
        ? s.tr(
            'Author Pro active until $proExpiryLabel ($_proDaysLeft days left). 0% withdrawal fee & all Pro features unlocked.',
            'Status Author Pro aktif s/d $proExpiryLabel (Sisa $_proDaysLeft Hari). Potongan penarikan 0% & seluruh fitur Pro terbuka.',
          )
        : s.tr(
            'Upgrade to Author Pro starting from Rp 29,000/mo for 0% withdrawal fee, unlimited AU Modern Studio, and full analytics.',
            'Upgrade ke Author Pro mulai Rp 29.000/bln untuk menikmati potongan penarikan 0%, Studio AU Modern tanpa batas, dan analitik penuh.',
          );

    return Tooltip(
      message: tooltipText,
      child: PopPanel(
        onTap: _openAuthorProScreen,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(4, 4),
        color: tokens.surface,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: _isAuthorPro
                    ? Colors.green.withValues(alpha: 0.18)
                    : Colors.amber.withValues(alpha: 0.24),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tokens.border, width: 1.5),
              ),
              child: Icon(
                Icons.workspace_premium_rounded,
                color: _isAuthorPro ? Colors.green.shade800 : tokens.accent,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _isAuthorPro
                        ? s.tr(
                            'Author Pro Active • $_proDaysLeft Days Left',
                            'Author Pro Aktif • Sisa $_proDaysLeft Hari',
                          )
                        : s.authorProUpgradeAction,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: tokens.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _isAuthorPro
                        ? s.tr(
                            '${s.authorProActiveUntil} $proExpiryLabel • 0% withdrawal fee',
                            '${s.authorProActiveUntil} $proExpiryLabel • Potongan tarik dana 0%',
                          )
                        : s.tr(
                            '0% withdrawal fee & unlimited AU Studio',
                            'Potongan tarik dana 0% & Studio AU tanpa batas',
                          ),
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 11,
                      color: tokens.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            PopButton(
              text: _isAuthorPro
                  ? s.tr('Pro Status', 'Durasi Pro')
                  : s.tr('Upgrade Pro', 'Upgrade Pro'),
              isFullWidth: false,
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              fontSize: 11,
              backgroundColor: tokens.accent,
              onPressed: _openAuthorProScreen,
            ),
          ],
        ),
      ),
    );
  }

  List<dynamic> _topSeries() {
    final sorted = List<dynamic>.from(_allSeries);
    sorted.sort(
      (a, b) => ((b['total_views'] ?? 0) as num).compareTo(
        (a['total_views'] ?? 0) as num,
      ),
    );
    return sorted.take(3).toList();
  }

  void _openSeriesDetail(dynamic series) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EpisodeManagementScreen(
          seriesId: series['id'],
          seriesTitle: series['title'],
        ),
      ),
    );
    fetchDashboardData();
  }

}

// ─── Stat Card (PopPanel Styled) ───
class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final AppThemeTokens tokens;

  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.tokens,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: PopPanel(
        color: tokens.surface,
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(3, 3),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withAlpha(160),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(color: tokens.border, width: tokens.borderWidth),
              ),
              child: Icon(icon, color: AppTheme.onColor(color), size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                      color: tokens.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 11,
                      color: tokens.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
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

// ─── Quick Series Card (for Draft/Scheduled reminders) ───
class _QuickSeriesCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? coverUrl;
  final AppThemeTokens tokens;
  final VoidCallback onTap;

  const _QuickSeriesCard({
    required this.title,
    required this.subtitle,
    this.coverUrl,
    required this.tokens,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedCoverUrl = ApiService.getImageUrl(coverUrl);
    return PopPanel(
      onTap: onTap,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      borderRadius: tokens.cardRadius,
      shadowOffset: const Offset(2, 2),
      child: Row(
        children: [
          Container(
            height: 48,
            width: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.controlRadius - 4),
              border: Border.all(color: tokens.border, width: tokens.borderWidth),
              color: tokens.surfaceAlt,
            ),
            clipBehavior: Clip.antiAlias,
            child: resolvedCoverUrl.isNotEmpty
                ? Image.network(
                    resolvedCoverUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (c, e, s) => _miniPlaceholder(),
                  )
                : _miniPlaceholder(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: tokens.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFontFamily,
                    fontSize: 11,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: tokens.textSecondary,
          ),
        ],
      ),
    );
  }

  Widget _miniPlaceholder() {
    return Center(
      child: Icon(
        Icons.auto_stories_rounded,
        size: 16,
        color: tokens.textSecondary,
      ),
    );
  }
}
