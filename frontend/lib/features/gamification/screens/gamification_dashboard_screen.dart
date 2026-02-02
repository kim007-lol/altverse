import 'package:flutter/material.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/badge_visuals.dart';
import '../../../core/utils/user_message.dart';

class GamificationDashboardScreen extends StatefulWidget {
  const GamificationDashboardScreen({super.key});

  @override
  State<GamificationDashboardScreen> createState() => _GamificationDashboardScreenState();
}

class _GamificationDashboardScreenState extends State<GamificationDashboardScreen> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _fetchDailyStatus();
  }

  Future<void> _fetchDailyStatus() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final s = AppStrings.current;

    try {
      final response = await ApiService.get(ApiEndpoints.gamificationDailyStatus, forceRefresh: true);
      if (response.success && response.payload is Map<String, dynamic> &&
          response.payload['level'] is num && response.payload['total_xp'] is num &&
          response.payload['xp_in_level'] is num && response.payload['xp_needed'] is num && mounted) {
        setState(() {
          _data = response.payload is Map<String, dynamic> ? response.payload : null;
          _isLoading = false;
        });
      } else if (mounted) {
        setState(() {
          _error = response.success
              ? s.tr(
                  'Unable to load gamification status. Please try again.',
                  'Status gamifikasi belum dapat dimuat. Coba lagi ya.',
                )
              : userMessage(
                  response,
                  fallback: s.tr(
                    'Failed to load gamification status. Please try again.',
                    'Gagal memuat status gamifikasi. Coba lagi ya.',
                  ),
                );
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = s.tr('An error occurred: $e', 'Terjadi kesalahan: $e');
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = context.strings;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.gamificationDashboardTitle),
        centerTitle: false,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildErrorState(s)
              : RefreshIndicator(
                  onRefresh: _fetchDailyStatus,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildLevelCard(theme, s),
                        const SizedBox(height: 24),
                        _buildSectionTitle(
                          theme,
                          s.tr('Daily XP Caps', 'Batas XP Harian'),
                          Icons.track_changes_rounded,
                        ),
                        const SizedBox(height: 12),
                        _buildDailyCapsList(theme, s),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildErrorState(AppStrings s) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 48, color: Colors.red[300]),
          const SizedBox(height: 16),
          Text(_error ?? s.genericErrorMessage, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _fetchDailyStatus,
            child: Text(s.retry),
          ),
        ],
      ),
    );
  }

  Widget _buildLevelCard(ThemeData theme, AppStrings s) {
    final level = _data?['level'] ?? 0;
    final totalXp = _data?['total_xp'] ?? 0;
    final xpInLevel = _data?['xp_in_level'] ?? 0;
    final xpNeeded = _data?['xp_needed'] ?? 1;
    final progress = (xpInLevel / xpNeeded).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [theme.primaryColor, theme.primaryColor.withAlpha(200)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: theme.primaryColor.withAlpha(80),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.tr('Reader Level', 'Level Pembaca'),
                    style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    'Level $level',
                    style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(40),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.star_rounded, color: Colors.amber, size: 20),
                    const SizedBox(width: 6),
                    Text(
                      '$totalXp XP',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.tr('Progress to Level ${level + 1}', 'Progres ke Level ${level + 1}'),
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
              ),
              Text(
                '$xpInLevel / $xpNeeded XP',
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: Colors.black.withAlpha(50),
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              minHeight: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(ThemeData theme, String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: theme.primaryColor, size: 22),
        const SizedBox(width: 8),
        Text(
          title,
          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildDailyCapsList(ThemeData theme, AppStrings s) {
    final dailyProgress = (_data?['daily_progress'] as List?) ?? [];
    final totalEarned = _data?['total_earned_today'] ?? 0;
    final totalMax = _data?['total_max_today'] ?? 0;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.grey.withAlpha(20),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.withAlpha(40)),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(s.tr('Total XP Today', 'Total XP Hari Ini'), style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text(
                    '$totalEarned / $totalMax XP',
                    style: TextStyle(fontWeight: FontWeight.bold, color: theme.primaryColor),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: totalMax > 0 ? (totalEarned / totalMax).clamp(0.0, 1.0) : 0.0,
                  backgroundColor: Colors.grey.withAlpha(40),
                  valueColor: AlwaysStoppedAnimation<Color>(theme.primaryColor),
                  minHeight: 8,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ...dailyProgress.map((item) => _buildCapItem(item, theme, s)),
      ],
    );
  }

  Widget _buildCapItem(dynamic item, ThemeData theme, AppStrings s) {
    final label = item['label'] ?? '';
    final visual = xpSourceVisual(item['source']?.toString());
    final earned = item['xp_earned'] ?? 0;
    final max = item['max_xp'] ?? 1;
    final actions = item['action_count'] ?? 0;
    final maxActions = item['max_actions'] ?? 1;
    final isMaxed = item['is_maxed'] == true;

    final progress = (earned / max).clamp(0.0, 1.0);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMaxed ? Colors.green.withAlpha(100) : Colors.grey.withAlpha(40),
          width: isMaxed ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(5),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(visual.icon, size: 20, color: visual.color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
              if (isMaxed)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.green.withAlpha(20),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    s.tr('MAX', 'MAKS'),
                    style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 10),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.tr('$actions / $maxActions actions', '$actions / $maxActions aksi'),
                style: TextStyle(color: Colors.grey[600], fontSize: 12),
              ),
              Text(
                '$earned / $max XP',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: isMaxed ? Colors.green : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: Colors.grey.withAlpha(30),
              color: isMaxed ? Colors.green : theme.primaryColor,
              minHeight: 6,
            ),
          ),
        ],
      ),
    );
  }
}
