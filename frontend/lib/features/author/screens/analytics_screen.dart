// analytics_screen.dart
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/utils/money_rules.dart';
import '../../../core/utils/user_message.dart';
import '../../shared/widgets/author_tier_badge.dart';
import 'author_pro_screen.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen>
    with AutomaticKeepAliveClientMixin<AnalyticsScreen> {
  @override
  bool get wantKeepAlive => true;

  bool _isLoading = true;
  String? _loadError;
  String _serverProMessage = '';
  String _selectedRange = '7d';
  final List<String> _ranges = ['7d', '30d', '90d'];

  // Data
  Map<String, dynamic> _overview = {};
  List<int> _trendViews = [];
  List<dynamic> _topSeries = [];
  List<dynamic> _topEpisodes = [];

  @override
  void initState() {
    super.initState();
    _seedFromCache();
    _fetchAll();
  }

  void _seedFromCache() {
    final overviewResp = ApiService.getCached(
      '${ApiEndpoints.authorAnalyticsOverview}?range=$_selectedRange',
    );
    final trendResp = ApiService.getCached(
      '${ApiEndpoints.authorAnalyticsTrend}?range=$_selectedRange',
    );
    final topSeriesResp = ApiService.getCached(ApiEndpoints.authorAnalyticsTopSeries);
    final topEpisodesResp = ApiService.getCached(ApiEndpoints.authorAnalyticsTopEpisodes);

    if (overviewResp != null && overviewResp.success && overviewResp.payload is Map) {
      _overview = Map<String, dynamic>.from(overviewResp.payload as Map);
      _isLoading = false;
    }
    if (trendResp != null && trendResp.success && trendResp.payload is Map) {
      final rawViews = (trendResp.payload as Map)['views'];
      _trendViews = List<int>.from(
        (rawViews is List ? rawViews : const []).map(_parseInt),
      );
    }
    if (topSeriesResp != null && topSeriesResp.success && topSeriesResp.payload is List) {
      _topSeries = List<dynamic>.from(topSeriesResp.payload as List);
    }
    if (topEpisodesResp != null && topEpisodesResp.success && topEpisodesResp.payload is List) {
      _topEpisodes = List<dynamic>.from(topEpisodesResp.payload as List);
    }
  }

  Future<void> _fetchAll() async {
    if (!mounted) return;
    final requestedRange = _selectedRange;
    if (_overview.isEmpty && mounted) {
      setState(() => _isLoading = true);
    }
    try {
      final results = await Future.wait([
        ApiService.get(
          '${ApiEndpoints.authorAnalyticsOverview}?range=$requestedRange',
        ),
        ApiService.get(
          '${ApiEndpoints.authorAnalyticsTrend}?range=$requestedRange',
        ),
        ApiService.get(ApiEndpoints.authorAnalyticsTopSeries),
        ApiService.get(ApiEndpoints.authorAnalyticsTopEpisodes),
      ]);

      if (!mounted || requestedRange != _selectedRange) return;
      final overviewResp = results[0];
      final trendResp = results[1];
      final topSeriesResp = results[2];
      final topEpisodesResp = results[3];
      final proDenied = [overviewResp, trendResp].where(
        (response) => response.statusCode == 403 &&
            response.message.toLowerCase().contains('author pro'),
      );

      setState(() {
        _serverProMessage = proDenied.isEmpty ? '' : userMessage(proDenied.first);
        _loadError = results.any((response) => !response.success && response.statusCode != 403)
            ? AppStrings.current.tr(
                'Some analytics could not be loaded. Check your connection and try again.',
                'Sebagian analitik belum berhasil dimuat. Periksa koneksi dan coba lagi.',
              )
            : null;
        if (overviewResp.success && overviewResp.payload is Map) {
          _overview = Map<String, dynamic>.from(overviewResp.payload as Map);
        }
        if (trendResp.success) {
          final trendData = trendResp.payload;
          final rawViews = trendData is Map ? trendData['views'] : null;
          _trendViews = List<int>.from(
            (rawViews is List ? rawViews : const []).map(_parseInt),
          );
        }
        if (topSeriesResp.success) {
          _topSeries = topSeriesResp.payload is List ? topSeriesResp.payload : [];
        }
        if (topEpisodesResp.success) {
          _topEpisodes = topEpisodesResp.payload is List
              ? topEpisodesResp.payload
              : [];
        }
        _isLoading = false;
      });
    } catch (e) {
      if (mounted && requestedRange == _selectedRange) {
        setState(() {
          _isLoading = false;
          _loadError = AppStrings.current.tr(
            'Failed to load analytics. Check your connection and try again.',
            'Analitik belum berhasil dimuat. Periksa koneksi dan coba lagi.',
          );
        });
      }
    }
  }

  void _onRangeChanged(String range) {
    final s = context.strings;
    if ((range == '30d' || range == '90d') &&
        !MoneyRules.current.isAuthorPro) {
      AuthorProPaywall.showGate(
        context,
        featureTitle: s.tr(
          'Deep 30 & 90-Day Analytics',
          'Analitik Mendalam 30 & 90 Hari',
        ),
        description: s.tr(
          'Free Author accounts can only view the last 7 days of analytics. Upgrade to Author Pro to unlock full 30- and 90-day performance trends.',
          'Akun Free Author hanya dapat mengakses analitik 7 hari terakhir. Upgrade ke Author Pro untuk membuka tren performa 30 dan 90 hari penuh.',
        ),
      );
      return;
    }
    setState(() => _selectedRange = range);
    _fetchAll();
  }

  Future<void> _exportAnalytics() async {
    final s = context.strings;
    if (!MoneyRules.current.isAuthorPro) {
      await AuthorProPaywall.showGate(
        context,
        featureTitle: s.tr(
          'Export Analytics Report (CSV)',
          'Ekspor Laporan Analitik (CSV)',
        ),
        description: s.tr(
          'Download complete series and episode analytics reports in CSV format, exclusively for Author Pro subscribers.',
          'Unduh laporan lengkap analitik seri dan episode dalam format CSV khusus untuk pelanggan Author Pro.',
        ),
      );
      return;
    }
    try {
      final res = await ApiService.get('${ApiEndpoints.analyticsExport}?range=$_selectedRange');
      if (res.success && mounted) {
        final data = res.payload;
        final rawDownloadUrl =
            data is Map ? (data['download_url'] ?? data['url'])?.toString() : null;
        if (rawDownloadUrl != null && rawDownloadUrl.isNotEmpty) {
          final resolvedUrl = rawDownloadUrl.startsWith('http')
              ? rawDownloadUrl
              : ApiService.getImageUrl(rawDownloadUrl);
          final uri = Uri.tryParse(resolvedUrl);
          if (uri != null) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          }
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                s.tr(
                  'Export successful! CSV file: $resolvedUrl',
                  'Export berhasil! File CSV: $resolvedUrl',
                ),
              ),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                s.tr(
                  'Export succeeded, but the download URL was not found',
                  'Export berhasil, namun URL tidak ditemukan',
                ),
              ),
            ),
          );
        }
      } else if (mounted) {
        if (res.statusCode == 403 && res.message.toLowerCase().contains('author pro')) {
          setState(() => _serverProMessage = userMessage(res));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                userMessage(
                  res,
                  fallback: s.tr(
                    'Failed to export analytics.',
                    'Gagal mengekspor analitik.',
                  ),
                ),
              ),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.tr(
                'An error occurred while exporting',
                'Terjadi kesalahan saat mengekspor',
              ),
            ),
          ),
        );
      }
    }
  }

  String _formatNumber(dynamic val) {
    num n = 0;
    if (val is num) {
      n = val;
    } else if (val is String) {
      n = num.tryParse(val) ?? 0;
    }
    
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }

  int _parseInt(dynamic val) {
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val is String) return int.tryParse(val) ?? 0;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _fetchAll,
          color: theme.primaryColor,
          child: _isLoading ? _buildSkeleton(theme) : _buildContent(theme),
        ),
      ),
    );
  }

  Widget _buildContent(ThemeData theme) {
    final s = context.strings;
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ─── Header + Range Filter ───
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.analyticsTitle,
                    style: TextStyle(
                      fontFamily: AppTheme.tokensOf(context).displayFamily,
                      fontSize: PopPageHeader.titleSize,
                      fontWeight: FontWeight.w800,
                      letterSpacing: AppTheme.tokensOf(context).displayTracking,
                      color: AppTheme.tokensOf(context).textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    s.tr('Track your performance', 'Pantau performamu'),
                    style: TextStyle(fontSize: 13, color: Colors.grey[500]),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.download_rounded, size: 20),
                    onPressed: _exportAnalytics,
                    tooltip: s.tr('Export Data', 'Ekspor Data'),
                    color: theme.primaryColor,
                    style: IconButton.styleFrom(
                      backgroundColor: theme.primaryColor.withAlpha(20),
                      padding: const EdgeInsets.all(8),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: _buildRangeFilter(theme, s)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          if (_loadError != null) ...[
            Text(_loadError!),
            TextButton(onPressed: _fetchAll, child: Text(s.retry)),
            const SizedBox(height: 16),
          ],

          if (_serverProMessage.isNotEmpty) ...[
            MaterialBanner(
              content: Text(_serverProMessage),
              leading: const Icon(Icons.workspace_premium_rounded),
              actions: [
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AuthorProScreen()),
                  ),
                  child: Text(
                    s.tr('View Author Pro plans', 'Lihat paket Author Pro'),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _serverProMessage = ''),
                  child: Text(s.close),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],

          // ─── Section 1: Key Metrics ───
          Row(
            children: [
              _MetricCard(
                label: s.tr('Views', 'Tayangan'),
                value: _formatNumber(_overview['total_views'] ?? 0),
                icon: Icons.visibility_outlined,
                color: Colors.blue,
                theme: theme,
              ),
              const SizedBox(width: 12),
              _MetricCard(
                label: s.followersTitle,
                value: _formatNumber(_overview['followers'] ?? 0),
                icon: Icons.people_outline,
                color: theme.primaryColor,
                theme: theme,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _MetricCard(
                label: s.tr('Likes', 'Suka'),
                value: _formatNumber(_overview['total_likes'] ?? 0),
                icon: Icons.favorite_outline,
                color: Colors.red,
                theme: theme,
              ),
              const SizedBox(width: 12),
              _MetricCard(
                label: s.tr('Engagement', 'Interaksi'),
                value: '${_overview['engagement_rate'] ?? 0}%',
                icon: Icons.trending_up_rounded,
                color: Colors.green,
                theme: theme,
              ),
            ],
          ),
          const SizedBox(height: 24),

          // ─── Section 2: Trend Chart ───
          _SectionCard(
            theme: theme,
            title: s.tr('Performance Trend', 'Tren Performa'),
            subtitle: s.tr('Views per day', 'Tayangan per hari'),
            child: SizedBox(
              height: 160,
              child: _trendViews.isEmpty
                  ? Center(
                      child: Text(
                        s.tr('No data yet', 'Belum ada data'),
                        style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                      ),
                    )
                  : CustomPaint(
                      size: Size.infinite,
                      painter: _TrendChartPainter(
                        values: _trendViews,
                        color: theme.primaryColor,
                        bgColor: theme.cardColor,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 20),

          // ─── Section 3: Top Series ───
          _sectionHeader(
            s.tr('Top Performing Series', 'Series Performa Terbaik'),
            Icons.emoji_events_outlined,
            Colors.amber,
          ),
          const SizedBox(height: 10),
          if (_topSeries.isEmpty)
            _emptySection(
              s.tr('No series data yet', 'Belum ada data series'),
              theme,
              s,
            )
          else
            ..._topSeries.asMap().entries.map((entry) {
              final idx = entry.key;
              final series = entry.value;
              return _TopSeriesCard(
                rank: idx + 1,
                title: series['title'] ?? '',
                views: _formatNumber(series['total_views'] ?? 0),
                episodes: _parseInt(series['episodes_count']),
                coverUrl: series['cover_url'],
                theme: theme,
              );
            }),
          const SizedBox(height: 20),

          // ─── Section 4: Top Episodes ───
          _sectionHeader(
            s.tr('Best Episodes', 'Episode Terbaik'),
            Icons.play_circle_outline,
            Colors.teal,
          ),
          const SizedBox(height: 10),
          if (_topEpisodes.isEmpty)
            _emptySection(
              s.tr('No episode data yet', 'Belum ada data episode'),
              theme,
              s,
            )
          else
            ..._topEpisodes.asMap().entries.map((entry) {
              final idx = entry.key;
              final ep = entry.value;
              return _TopEpisodeCard(
                rank: idx + 1,
                episodeTitle: ep['episode_title'] ?? '',
                seriesTitle: ep['series_title'] ?? '',
                episodeNumber: _parseInt(ep['episode_number']),
                viewCount: _formatNumber(ep['view_count'] ?? 0),
                theme: theme,
              );
            }),
          const SizedBox(height: 20),

          // ─── Author Tier ───
          _buildTierBadge(theme, s),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildRangeFilter(ThemeData theme, AppStrings s) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: _ranges.map((r) {
          final isActive = r == _selectedRange;
          return Expanded(child: GestureDetector(
            onTap: () => _onRangeChanged(r),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isActive ? theme.primaryColor : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                r.replaceAll('d', s.tr(' days', ' hari')),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  color: isActive ? theme.colorScheme.onPrimary : theme.textTheme.bodySmall?.color,
                ),
              ),
            ),
          ));
        }).toList(),
      ),
    );
  }

  Widget _buildTierBadge(ThemeData theme, AppStrings s) {
    final tier = _overview['author_tier'] ?? 'bronze';
    final tierName = tier.toString().isNotEmpty
        ? '${tier[0].toUpperCase()}${tier.substring(1)}'
        : 'Bronze';

    final tierProgress =
        _overview['tier_progress'] as Map<String, dynamic>? ?? {};
    final benefits = List<String>.from(tierProgress['benefits'] ?? []);

    // Determine next tier
    final nextTier = switch (tier) {
      'bronze' => 'silver',
      'silver' => 'gold',
      'gold' => 'diamond',
      'diamond' => 'popular',
      _ => '',
    };
    final nextTierName = switch (tier) {
      'bronze' => 'Silver',
      'silver' => 'Gold',
      'gold' => 'Diamond',
      'diamond' => 'Popular',
      _ => '',
    };

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            theme.primaryColor.withAlpha(30),
            theme.primaryColor.withAlpha(10),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Current Tier Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.cardColor.withAlpha(50),
                  shape: BoxShape.circle,
                ),
                child: AuthorTierBadge(tier: tier, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.tr('Author Tier', 'Tier Author'),
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tierName,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Benefits
          if (benefits.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: benefits.map((b) {
                final (label, icon, iconColor) = switch (b) {
                  'banner_customization' || 'can_customize_banner' => (
                    s.tr('Custom Banner', 'Banner Kustom'),
                    Icons.palette_rounded,
                    Colors.pink,
                  ),
                  'tipping' || 'can_tip' => (
                    s.tr('Reader Tipping', 'Tipping Pembaca'),
                    Icons.paid_rounded,
                    Colors.amber,
                  ),
                  'priority_search' => (
                    s.tr('Search Priority', 'Prioritas Pencarian'),
                    Icons.trending_up_rounded,
                    Colors.purple,
                  ),
                  'verified_badge' || 'is_verified' => (
                    s.tr('Verified Badge', 'Lencana Terverifikasi'),
                    Icons.verified_rounded,
                    Colors.blue,
                  ),
                  _ => (b, Icons.local_offer_outlined, theme.primaryColor),
                };
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: theme.primaryColor.withAlpha(20),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 12, color: iconColor),
                      const SizedBox(width: 4),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 10,
                          color: theme.primaryColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],

          // Next Tier Progress
          if (nextTier.isNotEmpty && tierProgress.containsKey(nextTier)) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor.withAlpha(200),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.tr('Next: $nextTierName', 'Berikutnya: $nextTierName'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ..._buildProgressBars(
                    tierProgress[nextTier] as Map<String, dynamic>? ?? {},
                    theme,
                    s,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildProgressBars(
    Map<String, dynamic> tierData,
    ThemeData theme,
    AppStrings s,
  ) {
    final required = tierData['required'] as Map<String, dynamic>? ?? {};
    final current = tierData['current'] as Map<String, dynamic>? ?? {};
    final widgets = <Widget>[];

    required.forEach((key, reqValue) {
      final curValue = current[key];
      final label = switch (key) {
        'followers' => s.followersTitle,
        'published_episodes' => s.tr('Published Episodes', 'Episode Terbit'),
        'total_views' => s.authorTotalViews,
        'has_archived_series' => s.tr('Completed Series', 'Series Selesai'),
        _ => key,
      };
      final icon = switch (key) {
        'followers' => Icons.group_rounded,
        'published_episodes' => Icons.menu_book_rounded,
        'total_views' => Icons.visibility_rounded,
        'has_archived_series' => Icons.library_books_rounded,
        _ => Icons.flag_rounded,
      };

      if (reqValue is bool) {
        // Boolean requirement (archived series)
        final met = curValue == true;
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Icon(
                  met ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 16,
                  color: met ? Colors.green : Colors.grey[400],
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                ),
              ],
            ),
          ),
        );
      } else {
        // Numeric requirement
        double parseDouble(dynamic val) {
          if (val is num) return val.toDouble();
          if (val is String) return double.tryParse(val) ?? 0.0;
          return 0.0;
        }

        final reqNum = parseDouble(reqValue);
        final curNum = parseDouble(curValue);
        final progress = (curNum / reqNum).clamp(0.0, 1.0);

        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 12, color: Colors.grey[600]),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey[600],
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_formatNumber(curNum)} / ${_formatNumber(reqNum)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: progress >= 1.0
                            ? Colors.green
                            : Colors.grey[800],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor: Colors.grey[200],
                    color: progress >= 1.0 ? Colors.green : theme.primaryColor,
                    minHeight: 6,
                  ),
                ),
              ],
            ),
          ),
        );
      }
    });

    return widgets;
  }

  Widget _sectionHeader(String title, IconData icon, Color color) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withAlpha(20),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
        ),
      ],
    );
  }

  Widget _emptySection(String text, ThemeData theme, AppStrings s) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(Icons.bar_chart_rounded, size: 40, color: Colors.grey[500]),
          const SizedBox(height: 8),
          Text(text, style: TextStyle(fontSize: 13, color: Colors.grey[500])),
          const SizedBox(height: 4),
          Text(
            s.tr(
              'Start publishing to see analytics',
              'Mulai terbitkan karya untuk melihat analitik',
            ),
            style: TextStyle(fontSize: 11, color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }

  // ─── Loading Skeleton ───
  Widget _buildSkeleton(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _shimmerBox(160, double.infinity, theme),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _shimmerBox(90, double.infinity, theme)),
              const SizedBox(width: 12),
              Expanded(child: _shimmerBox(90, double.infinity, theme)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _shimmerBox(90, double.infinity, theme)),
              const SizedBox(width: 12),
              Expanded(child: _shimmerBox(90, double.infinity, theme)),
            ],
          ),
          const SizedBox(height: 24),
          _shimmerBox(200, double.infinity, theme),
          const SizedBox(height: 16),
          _shimmerBox(60, double.infinity, theme),
          const SizedBox(height: 8),
          _shimmerBox(60, double.infinity, theme),
          const SizedBox(height: 8),
          _shimmerBox(60, double.infinity, theme),
        ],
      ),
    );
  }

  Widget _shimmerBox(double h, double w, ThemeData theme) {
    return Container(
      height: h,
      width: w,
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: BorderRadius.circular(16),
      ),
    );
  }
}

// ─── Reusable Widgets ───

class _MetricCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  final ThemeData theme;

  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withAlpha(20),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: Colors.grey[500]),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  final ThemeData theme;

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(fontSize: 11, color: Colors.grey[500]),
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _TopSeriesCard extends StatelessWidget {
  final int rank;
  final String title;
  final String views;
  final int episodes;
  final String? coverUrl;
  final ThemeData theme;

  const _TopSeriesCard({
    required this.rank,
    required this.title,
    required this.views,
    required this.episodes,
    this.coverUrl,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final resolvedUrl = ApiService.getImageUrl(coverUrl);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.withAlpha(25)),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: _rankColor(rank).withAlpha(20),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                '#$rank',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: _rankColor(rank),
                  fontSize: 11,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: resolvedUrl.isNotEmpty
                ? Image.network(
                    resolvedUrl,
                    width: 36,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (c, e, s) => _coverPlaceholder(),
                  )
                : _coverPlaceholder(),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  s.episodeCountLabel(episodes),
                  style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                views,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: theme.primaryColor,
                ),
              ),
              Text(
                s.tr('views', 'tayangan'),
                style: TextStyle(fontSize: 10, color: Colors.grey[500]),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Color _rankColor(int rank) {
    return switch (rank) {
      1 => Colors.amber,
      2 => Colors.blueGrey,
      3 => Colors.brown,
      _ => Colors.grey,
    };
  }

  Widget _coverPlaceholder() {
    return Container(
      width: 36,
      height: 48,
      decoration: BoxDecoration(
        color: theme.primaryColor.withAlpha(15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        Icons.auto_stories,
        size: 16,
        color: theme.primaryColor.withAlpha(80),
      ),
    );
  }
}

class _TopEpisodeCard extends StatelessWidget {
  final int rank;
  final String episodeTitle;
  final String seriesTitle;
  final int episodeNumber;
  final String viewCount;
  final ThemeData theme;

  const _TopEpisodeCard({
    required this.rank,
    required this.episodeTitle,
    required this.seriesTitle,
    required this.episodeNumber,
    required this.viewCount,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.withAlpha(25)),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: Colors.teal.withAlpha(20),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                '$rank',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.teal,
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ep $episodeNumber: $episodeTitle',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  seriesTitle,
                  style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                viewCount,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Colors.teal[700],
                ),
              ),
              Text(
                s.tr('views', 'tayangan'),
                style: TextStyle(fontSize: 10, color: Colors.grey[500]),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Custom Trend Line Chart ───
class _TrendChartPainter extends CustomPainter {
  final List<int> values;
  final Color color;
  final Color bgColor;

  _TrendChartPainter({required this.values, required this.color, required this.bgColor});

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;

    final maxVal = values.reduce(max).toDouble();
    final effectiveMax = maxVal == 0 ? 1.0 : maxVal;

    final points = <Offset>[];
    final w = size.width / (values.length - 1).clamp(1, 999);

    for (var i = 0; i < values.length; i++) {
      final x = w * i;
      final y =
          size.height - (values[i] / effectiveMax * (size.height - 20)) - 10;
      points.add(Offset(x, y));
    }

    // Grid lines
    final gridPaint = Paint()
      ..color = Colors.grey.withAlpha(30)
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Line
    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    if (points.isNotEmpty) {
      for (var i = 0; i < points.length; i++) {
        if (i == 0) {
          path.moveTo(points[i].dx, points[i].dy);
        } else {
          // Smooth curve
          final prev = points[i - 1];
          final curr = points[i];
          final cx = (prev.dx + curr.dx) / 2;
          path.cubicTo(cx, prev.dy, cx, curr.dy, curr.dx, curr.dy);
        }
      }
      canvas.drawPath(path, linePaint);

      // Fill gradient below line
      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withAlpha(60), color.withAlpha(5)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

      final fillPath = Path.from(path)
        ..lineTo(points.last.dx, size.height)
        ..lineTo(points.first.dx, size.height)
        ..close();
      canvas.drawPath(fillPath, fillPaint);
    }

    // Dots
    final dotPaint = Paint()..color = color;
    final whitePaint = Paint()..color = bgColor;
    for (final p in points) {
      canvas.drawCircle(p, 5, whitePaint);
      canvas.drawCircle(p, 3.5, dotPaint);
    }

    // Value labels on top
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    for (var i = 0; i < points.length; i++) {
      if (values.length <= 10 || i % (values.length ~/ 7) == 0) {
        textPainter.text = TextSpan(
          text: _shortNum(values[i]),
          style: TextStyle(fontSize: 9, color: Colors.grey[600]),
        );
        textPainter.layout();
        textPainter.paint(
          canvas,
          Offset(points[i].dx - textPainter.width / 2, points[i].dy - 16),
        );
      }
    }
  }

  String _shortNum(int n) {
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter old) => old.values != values;
}
