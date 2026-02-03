import 'package:flutter/material.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/badge_visuals.dart';

class TierBenefitScreen extends StatefulWidget {
  const TierBenefitScreen({super.key});

  @override
  State<TierBenefitScreen> createState() => _TierBenefitScreenState();
}

class _TierBenefitScreenState extends State<TierBenefitScreen> {
  Map<String, dynamic> _data = {};
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    if (mounted) setState(() { _isLoading = true; _error = null; });
    final s = AppStrings.current;
    try {
      final res = await ApiService.get(ApiEndpoints.tierProgress, forceRefresh: true);
      final payload = res.payload;
      if (res.success && payload is Map<String, dynamic> && payload['current_tier'] is String && (payload['current_tier'] as String).isNotEmpty) {
        if (mounted) {
          setState(() {
            _data = payload;
          });
        }
      } else if (mounted) {
        setState(
          () => _error = s.tr(
            'Unable to load tier benefits. Please try again.',
            'Manfaat tier belum dapat dimuat. Coba lagi.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = s.tr(
            'Unable to load tier benefits. Please try again.',
            'Manfaat tier belum dapat dimuat. Coba lagi.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = context.strings;
    final currentTier = _data['current_tier'] ?? 'bronze';
    final currentBenefits = List<String>.from(_data['current_benefits'] ?? []);
    final allBenefits = (_data['all_benefits'] as Map<String, dynamic>?) ?? {};
    final progress = (_data['progress'] as Map<String, dynamic>?) ?? {};

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tierBenefitTitle),
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.icon(onPressed: _fetch, icon: const Icon(Icons.refresh), label: Text(s.retry)),
              ]),
            ))
          : RefreshIndicator(
              onRefresh: _fetch,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ─── Current Tier Card ───
                    _buildCurrentTierCard(currentTier, currentBenefits, theme, s),
                    const SizedBox(height: 24),

                    // ─── All Tiers ───
                    Text(
                      s.tr('All Tiers', 'Semua Tier'),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ..._buildTierCards(
                      currentTier,
                      allBenefits,
                      progress,
                      theme,
                      s,
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildCurrentTierCard(
    String tier,
    List<String> benefits,
    ThemeData theme,
    AppStrings s,
  ) {
    final visual = tierVisual(tier);
    final name = _capitalize(tier);
    final color = _tierColor(tier, theme);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withAlpha(40), color.withAlpha(15)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(visual.icon, size: 36, color: visual.color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.tr('Current Tier', 'Tier Saat Ini'),
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    Text(
                      s.tr('$name Tier', 'Tier $name'),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (benefits.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              s.tr('Active Benefits', 'Manfaat Aktif'),
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: benefits.map((b) {
                final label = _benefitLabel(b, s);
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: color.withAlpha(20),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_benefitIcon(b), size: 13, color: color),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ] else ...[
            const SizedBox(height: 10),
            Text(
              s.tr('Upgrade to unlock benefits!', 'Upgrade untuk membuka benefit!'),
              style: TextStyle(fontSize: 12, color: Colors.grey[500]),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildTierCards(
    String currentTier,
    Map<String, dynamic> allBenefits,
    Map<String, dynamic> progress,
    ThemeData theme,
    AppStrings s,
  ) {
    final tierOrder = ['bronze', 'silver', 'gold', 'diamond', 'popular'];
    final currentIdx = tierOrder.indexOf(currentTier);

    return tierOrder.map((tier) {
      final idx = tierOrder.indexOf(tier);
      final isActive = idx <= currentIdx;
      final isCurrent = tier == currentTier;
      final visual = tierVisual(tier);
      final name = _capitalize(tier);
      final color = _tierColor(tier, theme);
      final benefits = List<String>.from(allBenefits[tier] ?? []);
      final tierProgress = progress[tier] as Map<String, dynamic>?;

      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isCurrent ? color.withAlpha(10) : theme.cardColor,
          borderRadius: BorderRadius.circular(16),
          border: isCurrent
              ? Border.all(color: color.withAlpha(80), width: 2)
              : Border.all(color: Colors.grey.withAlpha(25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(visual.icon, size: 24, color: visual.color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                if (isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.withAlpha(20),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.check_circle, size: 12, color: Colors.green),
                        const SizedBox(width: 4),
                        Text(
                          s.tr('Unlocked', 'Terbuka'),
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.green,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (benefits.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...benefits.map(
                (b) => Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    children: [
                      Icon(Icons.check, size: 14, color: Colors.green[400]),
                      const SizedBox(width: 6),
                      Text(
                        _benefitLabel(b, s),
                        style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            // Progress bars for next tier
            if (tierProgress != null && !isActive) ...[
              const SizedBox(height: 10),
              ..._buildReqProgress(
                tierProgress['requirements'] as Map<String, dynamic>? ?? {},
                theme,
                s,
              ),
            ],
          ],
        ),
      );
    }).toList();
  }

  List<Widget> _buildReqProgress(
    Map<String, dynamic> requirements,
    ThemeData theme,
    AppStrings s,
  ) {
    return requirements.entries.map((entry) {
      final key = entry.key;
      final data = entry.value as Map<String, dynamic>;
      final required = data['required'];
      final current = data['current'];
      final met = data['met'] == true;

      final label = _reqLabel(key, s);

      if (required is bool) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              Icon(
                met ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 14,
                color: met ? Colors.green : Colors.grey[400],
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(fontSize: 12, color: Colors.grey[700]),
              ),
            ],
          ),
        );
      } else {
        final reqNum = (required as num).toDouble();
        final curNum = (current as num?)?.toDouble() ?? 0;
        final progress = (curNum / reqNum).clamp(0.0, 1.0);

        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(_reqIcon(key), size: 12, color: Colors.grey[500]),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                    ),
                  ),
                  Text(
                    '${_fmtNum(curNum)} / ${_fmtNum(reqNum)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: met ? Colors.green : Colors.grey[800],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  backgroundColor: Colors.grey[200],
                  color: met ? Colors.green : theme.primaryColor,
                  minHeight: 5,
                ),
              ),
            ],
          ),
        );
      }
    }).toList();
  }

  // ── Helpers ──
  Color _tierColor(String tier, ThemeData theme) => switch (tier) {
    'popular' => theme.primaryColor,
    'diamond' => Colors.lightBlue,
    'gold' => Colors.amber,
    'silver' => Colors.blueGrey,
    _ => Colors.brown,
  };

  String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  String _benefitLabel(String b, AppStrings s) => switch (b) {
    'banner_customization' ||
    'can_customize_banner' => s.tr('Custom Profile Banner', 'Banner Profil Kustom'),
    'tipping' || 'can_tip' => s.tr('Reader Coin Tips', 'Terima Tip Koin'),
    'priority_search' => s.tr('Priority Search Boost', 'Prioritas Pencarian'),
    'verified_badge' ||
    'is_verified' => s.tr('Verified Creator Badge', 'Lencana Terverifikasi'),
    _ => b.replaceAll('_', ' '),
  };

  IconData _benefitIcon(String b) => switch (b) {
    'banner_customization' || 'can_customize_banner' => Icons.palette_outlined,
    'tipping' || 'can_tip' => Icons.paid_outlined,
    'priority_search' => Icons.trending_up_rounded,
    'verified_badge' || 'is_verified' => Icons.verified_outlined,
    _ => Icons.check_circle_outline,
  };

  String _reqLabel(String key, AppStrings s) => switch (key) {
    'followers' => s.followersTitle,
    'episodes' ||
    'published_episodes' => s.tr('Published Episodes', 'Episode Terbit'),
    'total_views' => s.authorTotalViews,
    'completed_series' ||
    'has_archived_series' => s.tr('Completed Series', 'Series Tamat'),
    _ => key.replaceAll('_', ' '),
  };

  IconData _reqIcon(String key) => switch (key) {
    'followers' => Icons.group_outlined,
    'episodes' || 'published_episodes' => Icons.menu_book_outlined,
    'total_views' => Icons.visibility_outlined,
    'completed_series' || 'has_archived_series' => Icons.library_books_outlined,
    _ => Icons.rule_outlined,
  };

  String _fmtNum(double n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toInt().toString();
  }
}
