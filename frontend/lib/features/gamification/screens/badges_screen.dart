import 'package:flutter/material.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/badge_visuals.dart';
import '../../../core/widgets/loading_screen.dart';

class BadgesScreen extends StatefulWidget {
  const BadgesScreen({super.key});

  @override
  State<BadgesScreen> createState() => _BadgesScreenState();
}

class _BadgesScreenState extends State<BadgesScreen> {
  bool _isLoading = true;
  bool _hasError = false;
  List<dynamic> _earnedBadges = [];
  bool _isPinning = false;

  @override
  void initState() {
    super.initState();
    _fetchBadges();
  }

  Future<void> _fetchBadges() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
    });

    try {
      final res = await ApiService.get(ApiEndpoints.badges, forceRefresh: true);
      if (res.success && res.payload is Map && res.payload['earned'] is List && mounted) {
        final body = res.payload;
        setState(() {
          _earnedBadges = (body is Map ? body['earned'] : null) ?? [];
          _isLoading = false;
        });
      } else {
        if (mounted) setState(() => _hasError = true);
      }
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _togglePin(int userBadgeId, bool currentlyPinned) async {
    if (_isPinning) return;
    setState(() => _isPinning = true);
    final s = AppStrings.current;

    try {
      final res = await ApiService.post(
        ApiEndpoints.pinBadge(userBadgeId),
        body: {'pinned': !currentlyPinned},
      );

      if (!mounted) return;

      if (res.success) {
        final body = res.data;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(body['message'] ?? s.tr('Pin status updated', 'Berhasil mengubah pin')),
            backgroundColor: Colors.green,
          ),
        );
        _fetchBadges();
      } else {
        final body = res.data;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(body['message'] ?? s.tr('Failed to update pin', 'Gagal mengubah pin')),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.networkOfflineMessage),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPinning = false);
    }
  }

  void _showHowBadgesWork() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final s = context.strings;
        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.workspace_premium,
                    color: Theme.of(context).primaryColor,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    s.tr('How Badges Work', 'Cara Kerja Badges'),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                s.tr(
                  'There are two types of badges that appear next to your name:',
                  'Terdapat dua jenis Badges yang akan tampil di sebelah namamu:',
                ),
                style: TextStyle(
                  fontSize: 16,
                  height: 1.5,
                  color: isDark ? Colors.grey[300] : Colors.grey[700],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                s.tr(
                  '1. Lifetime Supporter Badge (Auto-Pinned)\nThis exclusive badge is pinned automatically based on your lifetime support total.',
                  '1. Lifetime Supporter Badge (Auto-Pinned)\nBadge eksklusif ini otomatis di-pin berdasarkan total dukungan seumur hidupmu.',
                ),
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                s.tr(
                  '2. Custom Badge\nYou can pick 1 extra badge from your earned collection to display.',
                  '2. Custom Badge\nKamu bisa memilih 1 badge ekstra dari seluruh koleksi yang telah kamu dapatkan untuk ditampilkan.',
                ),
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(s.tr('Got it', 'Mengerti')),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;

    if (_isLoading) {
      return const LoadingScreen();
    }

    if (_hasError) {
      return Scaffold(
        appBar: AppBar(title: Text(s.badgesTitle)),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.grey),
              const SizedBox(height: 16),
              Text(s.tr('Failed to load badges', 'Gagal memuat badges')),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _fetchBadges,
                child: Text(s.retry),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(s.badgeCollectionTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline),
            onPressed: _showHowBadgesWork,
            tooltip: s.tr('How Badges Work', 'Cara Kerja Badges'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchBadges,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.tr('Earned Badges', 'Badge Dimiliki'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                s.tr(
                  'Choose up to 1 custom badge to display alongside your Lifetime Badge.',
                  'Pilih maks 1 custom badge untuk ditampilkan bersama Lifetime Badge kamu.',
                ),
                style: const TextStyle(fontSize: 13, color: Colors.grey),
              ),
              const SizedBox(height: 16),
              if (_earnedBadges.isEmpty)
                Container(
                  padding: const EdgeInsets.all(32),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.grey.withAlpha(20),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.military_tech,
                        size: 48,
                        color: Colors.grey[400],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s.tr('No badges yet', 'Belum ada badge'),
                        style: TextStyle(color: Colors.grey[500]),
                      ),
                    ],
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.8,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: _earnedBadges.length,
                  itemBuilder: (context, i) {
                    final ub = _earnedBadges[i];
                    final badge = ub['badge'] ?? ub;
                    final visual = badgeVisualFor(badge);
                    final isPinned = ub['is_pinned'] == true;
                    final tier = (ub['tier'] ?? badge['tier'])?.toString();
                    final tColor = badgeTierColor(tier);

                    return Card(
                      elevation: isPinned ? 4 : 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: isPinned
                              ? Theme.of(context).primaryColor
                              : Colors.grey.withAlpha(50),
                          width: isPinned ? 2 : 1,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (isPinned)
                              Align(
                                alignment: Alignment.topRight,
                                child: Icon(
                                  Icons.push_pin,
                                  size: 16,
                                  color: Theme.of(context).primaryColor,
                                ),
                              ),
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: visual.color.withAlpha(28),
                                border: Border.all(color: visual.color.withAlpha(120)),
                              ),
                              child: Icon(visual.icon, size: 28, color: visual.color),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              badge['name'] ?? '',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              badge['description'] ?? '',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.grey[600],
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const Spacer(),
                            if (tier != null && tier.isNotEmpty) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: tColor.withAlpha(28),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: tColor.withAlpha(110),
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  tier.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    color: tColor,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                            SizedBox(
                              width: double.infinity,
                              height: 32,
                              child: OutlinedButton(
                                onPressed: _isPinning
                                    ? null
                                    : () => _togglePin(
                                          (ub['id'] ?? badge['id']) as int,
                                          isPinned,
                                        ),
                                style: OutlinedButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  side: BorderSide(
                                    color: isPinned
                                        ? Colors.red
                                        : Theme.of(context).primaryColor,
                                  ),
                                ),
                                child: Text(
                                  isPinned ? s.tr('Unpin', 'Lepas') : s.tr('Pin', 'Pin'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isPinned
                                        ? Colors.red
                                        : Theme.of(context).primaryColor,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
