import 'dart:convert';
import 'package:go_router/go_router.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/badge_visuals.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../../core/utils/user_message.dart';
import '../../../core/widgets/loading_screen.dart';
import '../../gamification/screens/gamification_dashboard_screen.dart';
import 'my_comments_screen.dart';
import 'theme_color_screen.dart';
import 'design_theme_screen.dart';
import 'badge_collection_screen.dart';
import 'wallet_screen.dart';
import '../../shared/screens/reports_screen.dart';
import '../../shared/screens/settings_screen.dart';
import '../../shared/screens/help_center_screen.dart';

class ReaderProfileScreen extends StatefulWidget {
  final int userId;
  const ReaderProfileScreen({super.key, required this.userId});

  @override
  State<ReaderProfileScreen> createState() => _ReaderProfileScreenState();
}

class _ReaderProfileScreenState extends State<ReaderProfileScreen>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin<ReaderProfileScreen> {
  @override
  bool get wantKeepAlive => true;

  bool _isLoading = true;
  bool _hasError = false;
  Map<String, dynamic>? _data;
  bool _isFollowing = false;
  bool _followLoading = false;
  bool _isSelf = false;

  @override
  void initState() {
    super.initState();
    final cached = ApiService.getCached(ApiEndpoints.readerProfilePublic(widget.userId));
    if (cached != null && cached.success && cached.payload is Map) {
      final body = Map<String, dynamic>.from(cached.payload as Map);
      _data = body;
      _isFollowing = body['is_following'] == true;
      _isSelf = body['is_self'] == true;
      _isLoading = false;
    }
    _fetchProfile();
  }

  Future<void> _fetchProfile() async {
    try {
      final res = await ApiService.get(ApiEndpoints.readerProfilePublic(widget.userId));
      if (res.success && mounted) {
        final body = res.payload;
        setState(() {
          _data = body is Map ? Map<String, dynamic>.from(body) : _data;
          _isFollowing = body is Map ? (body['is_following'] ?? false) : _isFollowing;
          _isSelf = body is Map ? (body['is_self'] ?? false) : _isSelf;
          _hasError = _data == null;
          _isLoading = false;
        });
      } else {
        if (mounted) {
          setState(() {
            if (_data == null) _hasError = true;
            _isLoading = false;
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (_data == null) _hasError = true;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _toggleFollow() async {
    if (_followLoading) return;
    setState(() => _followLoading = true);
    final was = _isFollowing;
    setState(() => _isFollowing = !was);

    try {
      final res = await ApiService.post(ApiEndpoints.followToggle(widget.userId), body: {});
      if (res.success) {
        final data = res.payload;
        if (mounted) setState(() => _isFollowing = data['following'] ?? !was);
      } else {
        if (mounted) setState(() => _isFollowing = was);
      }
    } catch (_) {
      if (mounted) setState(() => _isFollowing = was);
    } finally {
      if (mounted) setState(() => _followLoading = false);
    }
  }

  // ═══════════════════════════════════════════════════
  // HELPERS
  // ═══════════════════════════════════════════════════
  String _formatCount(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }

  // The public profile payload has no coins field; for the signed-in user the
  // wallet balance lives in AuthProvider.
  int _selfCoins(Map<String, dynamic> user) {
    final authCoins = (context.read<AuthProvider>().user?['coins'] as num?)?.toInt();
    final payloadCoins = (user['coins'] as num?)?.toInt();
    return authCoins ?? payloadCoins ?? 0;
  }

  Color _supporterColor(String? name) {
    switch (name?.toLowerCase()) {
      case 'bronze':
        return const Color(0xFFCD7F32);
      case 'silver':
        return const Color(0xFFC0C0C0);
      case 'gold':
        return const Color(0xFFFFD700);
      case 'platinum':
        return const Color(0xFFE5E4E2);
      case 'diamond':
        return const Color(0xFFB9F2FF);
      default:
        return Colors.grey;
    }
  }

  // ─── Social Links Helpers ───
  Map<String, dynamic> _parseSocialLinks(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.isNotEmpty) {
      try {
        return Map<String, dynamic>.from(jsonDecode(raw));
      } catch (_) {
        return {};
      }
    }
    return {};
  }

  Widget _buildSocialLinks(Map<String, dynamic> links, ThemeData theme) {
    String getUrl(String key) {
      final val = links[key];
      if (val is Map) {
        if (val['is_visible'] == false || val['is_visible'] == 'false') {
          return '';
        }
        return val['url']?.toString() ?? '';
      }
      if (val is String) return val;
      return '';
    }

    final socialItems = <Map<String, dynamic>>[];

    final igUrl = getUrl('instagram');
    if (igUrl.isNotEmpty) {
      socialItems.add({'icon': Icons.camera_alt_outlined, 'url': igUrl, 'label': 'IG'});
    }

    final tiktokUrl = getUrl('tiktok');
    if (tiktokUrl.isNotEmpty) {
      socialItems.add({'icon': Icons.music_note_outlined, 'url': tiktokUrl, 'label': 'TikTok'});
    }

    final wattpadUrl = getUrl('wattpad');
    if (wattpadUrl.isNotEmpty) {
      socialItems.add({'icon': Icons.auto_stories_outlined, 'url': wattpadUrl, 'label': 'Wattpad'});
    }

    final twitterUrl = getUrl('twitter');
    if (twitterUrl.isNotEmpty) {
      socialItems.add({'icon': Icons.alternate_email, 'url': twitterUrl, 'label': 'X'});
    }

    final webUrl = getUrl('website');
    if (webUrl.isNotEmpty) {
      socialItems.add({'icon': Icons.language, 'url': webUrl, 'label': 'Web'});
    }

    if (socialItems.isEmpty) return const SizedBox.shrink();

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: socialItems.map((item) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              final url = item['url'].toString();
              if (url.isNotEmpty) {
                final uri = Uri.parse(url.startsWith('http') ? url : 'https://$url');
                launchUrl(uri, mode: LaunchMode.externalApplication).catchError((e) {
                  debugPrint('Gagal membuka URL: $e');
                  return false;
                });
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: theme.primaryColor.withAlpha(15),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(item['icon'] as IconData, size: 14, color: theme.primaryColor),
                  const SizedBox(width: 4),
                  Text(
                    item['label'] as String,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.primaryColor),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // ═══════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);

    if (_isLoading) {
      return const LoadingScreen();
    }
    if (_hasError || _data == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Reader Profile')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 48, color: Colors.grey[400]),
              const SizedBox(height: 12),
              const Text('Gagal memuat profil'),
              const SizedBox(height: 8),
              ElevatedButton(onPressed: _fetchProfile, child: const Text('Coba Lagi')),
            ],
          ),
        ),
      );
    }

    // The public/self reader profile endpoints return a flat user object,
    // while older payloads nested it under user/xp/stats. Accept both so the
    // tab never crashes on a null cast.
    final raw = _data!;
    final user = (raw['user'] as Map<String, dynamic>?) ?? raw;
    final xp = (raw['xp'] as Map<String, dynamic>?) ??
        <String, dynamic>{
          'level': raw['level'] ?? user['level'] ?? 1,
          'current_xp': raw['exp_points'] ?? user['exp_points'] ?? 0,
          'next_level_xp': ((raw['level'] ?? user['level'] ?? 1) as num) * 100,
        };
    final badges = (raw['badges'] as List?) ?? const [];
    final stats = (raw['stats'] as Map<String, dynamic>?) ??
        <String, dynamic>{
          'following': raw['following_count'] ?? user['following_count'] ?? 0,
          'followers': raw['followers_count'] ?? user['followers_count'] ?? 0,
          'bookmarks': raw['bookmarks_count'] ?? 0,
          'unlocked': raw['unlocked_count'] ?? 0,
        };
    final supporterLevel = user['supporter_level'] as Map<String, dynamic>?;

    final name = user['name'] ?? 'User';
    final username = user['username'] ??
        (user['email'] is String ? (user['email'] as String).split('@').first : null);
    final handle = '@${username ?? 'user'}';
    final bio = user['bio'] ?? '';
    final avatarUrl = ApiService.getImageUrl(user['avatar_url']);

    final level = xp['level'] ?? 0;
    final currentXp = xp['current_xp'] ?? 0;
    final nextLevelXp = xp['next_level_xp'] ?? 100;
    final xpProgress = nextLevelXp > 0 ? (currentXp / nextLevelXp).clamp(0.0, 1.0) : 0.0;

    final followingCount = stats['following'] ?? 0;
    final unlockedCount = stats['unlocked'] ?? 0;

    final supporterName = supporterLevel?['name'];
    final supporterCol = _supporterColor(supporterName);

    final pinnedBadges = badges.where((b) => b['is_pinned'] == true).toList();
    final socialLinks = _parseSocialLinks(user['social_links']);
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        title: Text(
          name,
          style: TextStyle(
            fontFamily: tokens.displayFamily,
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: tokens.textPrimary,
          ),
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: tokens.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // ═══════════════════════════════════════════════════
            // 1. PROFILE HEADER
            // ═══════════════════════════════════════════════════
            const SizedBox(height: 16),
            Center(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 108,
                    height: 108,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: supporterName != null ? supporterCol : tokens.border,
                        width: tokens.borderWidth + 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: tokens.isDark ? Colors.black45 : const Color(0x10000000),
                          offset: const Offset(0, 3),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: CircleAvatar(
                      radius: 52,
                      backgroundColor: tokens.surfaceSecondary,
                      backgroundImage: avatarUrl.isNotEmpty ? CachedNetworkImageProvider(avatarUrl, maxWidth: 300) : null,
                      child: avatarUrl.isEmpty ? Icon(Icons.person, size: 52, color: tokens.textSecondary) : null,
                    ),
                  ),
                  if (pinnedBadges.isNotEmpty)
                    Positioned(
                      bottom: -6,
                      child: Row(
                        children: pinnedBadges.take(2).map((b) {
                          final visual = badgeVisualFor(b);
                          return Container(
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: tokens.surface,
                              shape: BoxShape.circle,
                              border: Border.all(color: tokens.border, width: 1.5),
                            ),
                            child: Icon(visual.icon, size: 16, color: visual.color),
                          );
                        }).toList(),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    name,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ...pinnedBadges.take(2).map((b) {
                  final visual = badgeVisualFor(b);
                  return Padding(
                    padding: const EdgeInsets.only(right: 6.0),
                    child: Icon(visual.icon, size: 22, color: visual.color),
                  );
                }),
              ],
            ),
            if (handle != '@user')
              Padding(
                padding: const EdgeInsets.only(top: 4.0),
                child: Text(
                  handle,
                  style: TextStyle(
                    fontSize: 14,
                    color: tokens.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),

            // Supporter Tier Badge
            if (supporterName != null)
              Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: PopTag(
                  label: '${supporterName.toString().toUpperCase()} SUPPORTER',
                  isAccent: true,
                  fontSize: 11,
                ),
              ),

            // Bio
            if (bio.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 12, 32, 0),
                child: Text(
                  bio,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: tokens.textSecondary, height: 1.4),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

            // Social Links
            if (socialLinks.isNotEmpty) ...[const SizedBox(height: 12), _buildSocialLinks(socialLinks, theme)],

            const SizedBox(height: 20),

            // Edit Profile / Share / Follow
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  if (_isSelf) ...[
                    Expanded(
                      child: PopButton(
                        label: 'Edit Profile',
                        icon: Icons.edit_outlined,
                        isPrimary: false,
                        onPressed: () => _showEditProfileSheet(context, theme, user),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: PopButton(
                        label: 'Share',
                        icon: Icons.share_outlined,
                        isPrimary: false,
                        onPressed: () async {
                          final url = 'https://aureader.com/u/${widget.userId}';
                          // ignore: deprecated_member_use
                          await Share.share('Check out my profile on AU Reader!\n$url', subject: 'AU Reader Profile');
                        },
                      ),
                    ),
                  ] else ...[
                    Expanded(
                      child: PopButton(
                        label: _isFollowing ? 'Following' : 'Follow',
                        icon: _isFollowing ? Icons.check : Icons.person_add,
                        isPrimary: !_isFollowing,
                        onPressed: _toggleFollow,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ═══════════════════════════════════════════════════
            // 2. READER STATS
            // ═══════════════════════════════════════════════════
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: PopPanel(
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                borderRadius: tokens.cardRadius,
                shadowOffset: const Offset(3, 3),
                backgroundColor: tokens.surface,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildStatColumn('Following', _formatCount(followingCount), tokens),
                    _buildStatDivider(tokens),
                    _buildStatColumn('Bookmarks', _formatCount(stats['bookmarks'] ?? 0), tokens),
                    _buildStatDivider(tokens),
                    _buildStatColumn('Unlocked', _formatCount(unlockedCount), tokens),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // ═══════════════════════════════════════════════════
            // 3. XP PROGRESS & GAMIFICATION
            // ═══════════════════════════════════════════════════
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: PopPanel(
                padding: const EdgeInsets.all(18),
                borderRadius: tokens.cardRadius,
                shadowOffset: const Offset(3, 3),
                backgroundColor: tokens.surface,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.stars_rounded, color: tokens.accent, size: 22),
                            const SizedBox(width: 8),
                            Text(
                              'XP Progress',
                              style: TextStyle(
                                fontFamily: tokens.displayFamily,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: tokens.surfaceSecondary,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: tokens.border, width: 1.5),
                          ),
                          child: Text(
                            'Level $level',
                            style: TextStyle(
                              fontFamily: tokens.displayFamily,
                              fontWeight: FontWeight.w800,
                              color: tokens.accent,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      height: 12,
                      decoration: BoxDecoration(
                        color: tokens.surfaceSecondary,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: tokens.border, width: 1.5),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: xpProgress.toDouble(),
                          backgroundColor: Colors.transparent,
                          valueColor: AlwaysStoppedAnimation(tokens.accent),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          '$currentXp / $nextLevelXp XP',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // ═══════════════════════════════════════════════════
            // ACHIEVEMENTS (Badges)
            // ═══════════════════════════════════════════════════
            if (badges.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Achievements', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 80,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  itemCount: badges.length,
                  itemBuilder: (context, i) {
                    final badge = badges[i];
                    final visual = badgeVisualFor(badge);
                    final bColor = visual.color;
                    return GestureDetector(
                      onTap: () => _showBadgeDetail(context, badge),
                      child: Container(
                        width: 70,
                        margin: const EdgeInsets.only(right: 12),
                        child: Column(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: bColor.withAlpha(25),
                                border: Border.all(color: bColor.withAlpha(120)),
                              ),
                              child: Center(
                                child: Icon(visual.icon, size: 22, color: bColor),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              badge['name'] ?? '',
                              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: bColor),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
            ],

            // ═══════════════════════════════════════════════════
            // 4. ACCOUNT & SETTINGS ACTIONS (ListTiles)
            // ═══════════════════════════════════════════════════
            // We only show these if the logged in user is viewing their own profile
            if (_isSelf) ...[
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('My Activity', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
              ),
              _buildListTile(
                icon: Icons.monetization_on_rounded,
                iconColor: Colors.amber[600]!,
                title: 'My Wallet & Coins',
                subtitle: 'Coin balance: ${_selfCoins(user)}',
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
                },
              ),
              _buildListTile(
                icon: Icons.military_tech_rounded,
                iconColor: theme.primaryColor,
                title: 'Badge Collection',
                subtitle: '${badges.length} badges earned',
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const BadgeCollectionScreen()));
                },
              ),
              _buildListTile(
                icon: Icons.track_changes_rounded,
                iconColor: Colors.deepPurple[400]!,
                title: 'Gamification Dashboard',
                subtitle: 'Monitor XP & daily limit',
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const GamificationDashboardScreen()));
                },
              ),
              _buildListTile(
                icon: Icons.forum_rounded,
                iconColor: Colors.blue[400]!,
                title: 'My Comments',
                subtitle: 'View your comment history',
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const MyCommentsScreen()));
                },
              ),

              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Settings', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
              ),
              _buildListTile(
                icon: Icons.published_with_changes_rounded,
                iconColor: Colors.green[600]!,
                title: 'Switch to Author',
                subtitle: 'Manage your series and dashboard',
                onTap: () {
                  final authProv = Provider.of<AuthProvider>(context, listen: false);
                  showDialog(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: const Text('Switch to Author'),
                      content: const Text(
                        'Change role to Author? Game features (XP, missions, etc) will be deactivated for author profile.',
                      ),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                        FilledButton(
                          onPressed: () async {
                            Navigator.pop(context);
                            if (authProv.hasAuthorProfile) {
                              final ok = await authProv.switchRole(role: 'author');
                              if (!ok && context.mounted) {
                                ScaffoldMessenger.of(
                                  context,
                                ).showSnackBar(SnackBar(content: Text(authProv.errorMessage ?? 'Gagal switch role')));
                              }
                            } else {
                              context.go('/author-onboarding');
                            }
                          },
                          child: const Text('Switch Role'),
                        ),
                      ],
                    ),
                  );
                },
              ),
              _buildListTile(
                icon: Icons.style_rounded,
                iconColor: tokens.accent,
                title: 'Tema & Gaya Desain',
                subtitle: 'Pilih Pop Panel, Ink & Paper, atau Midnight Ink',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DesignThemeScreen())),
              ),
              _buildListTile(
                icon: Icons.palette_outlined,
                iconColor: Colors.deepOrangeAccent,
                title: 'Tema Warna Aksen',
                subtitle: 'Kustomisasi warna tombol & sorotan',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ThemeColorScreen())),
              ),
              _buildListTile(
                icon: Icons.flag_rounded,
                iconColor: Colors.orange[600]!,
                title: 'My Reports',
                subtitle: 'View your submitted reports',
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen()));
                },
              ),
              _buildListTile(
                icon: Icons.settings_rounded,
                iconColor: Colors.grey[700]!,
                title: 'Settings',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
              ),
              _buildListTile(
                icon: Icons.help_rounded,
                iconColor: Colors.grey[700]!,
                title: 'Help Center',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpCenterScreen())),
              ),
              _buildListTile(
                icon: Icons.logout_rounded,
                iconColor: Colors.red[600]!,
                title: 'Logout',
                onTap: () async {
                  final authProv = Provider.of<AuthProvider>(context, listen: false);
                  await authProv.logout();
                  if (context.mounted) context.go('/login');
                },
              ),
              const SizedBox(height: 40),
            ],
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════
  // HELPER WIDGETS
  // ═══════════════════════════════════════════════════

  Widget _buildStatColumn(String label, String value, AppThemeTokens tokens) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontFamily: tokens.displayFamily,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: tokens.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: tokens.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildStatDivider(AppThemeTokens tokens) {
    return Container(width: 1.5, height: 36, color: tokens.border);
  }

  void _showBadgeDetail(BuildContext context, Map<String, dynamic> badge) {
    final visual = badgeVisualFor(badge);
    final bColor = visual.color;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: bColor.withAlpha(25),
                  border: Border.all(color: bColor, width: 2),
                ),
                child: Center(
                  child: Icon(visual.icon, size: 30, color: bColor),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                badge['name'] ?? '',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: bColor),
              ),
              const SizedBox(height: 6),
              Text(
                badge['description'] ?? '',
                style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                textAlign: TextAlign.center,
              ),
              if (badge['earned_at'] != null) ...[
                const SizedBox(height: 8),
                Text('Earned: ${badge['earned_at']}', style: TextStyle(fontSize: 11, color: Colors.grey[400])),
              ],
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildListTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    final tokens = AppTheme.tokensOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      child: PopPanel(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        borderRadius: tokens.buttonRadius,
        shadowOffset: const Offset(2, 2),
        borderWidth: tokens.borderWidth,
        backgroundColor: tokens.surface,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: tokens.border, width: 1.5),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: tokens.textPrimary,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: tokens.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: tokens.textSecondary, size: 20),
          ],
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════
  // EDIT PROFILE BOTTOM SHEET
  // ══════════════════════════════════════════════════════════
  void _showEditProfileSheet(BuildContext ctx, ThemeData theme, Map<String, dynamic>? user) {
    final usernameCtrl = TextEditingController(text: user?['username'] ?? '');
    final nameCtrl = TextEditingController(text: user?['name'] ?? '');
    final bioCtrl = TextEditingController(text: user?['bio'] ?? '');

    final socialLinks = user?['social_links'];
    Map<String, dynamic> links = {};
    if (socialLinks != null) {
      links = socialLinks is String ? jsonDecode(socialLinks) : Map<String, dynamic>.from(socialLinks);
    }

    final igCtrl = TextEditingController(text: _extractUrl(links, 'instagram'));
    final tiktokCtrl = TextEditingController(text: _extractUrl(links, 'tiktok'));
    final wattpadCtrl = TextEditingController(text: _extractUrl(links, 'wattpad'));
    final webCtrl = TextEditingController(text: _extractUrl(links, 'website'));

    final avatarUrl = user?['avatar_url'] ?? '';
    final selectedAvatar = ValueNotifier<File?>(null);
    final isSaving = ValueNotifier<bool>(false);

    showModalBottomSheet(
      context: ctx,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Padding(
        padding: EdgeInsets.fromLTRB(24, 20, 24, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 20),
              const Text('Edit Profile', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),

              // ── Avatar Picker ──
              Center(
                child: ValueListenableBuilder<File?>(
                  valueListenable: selectedAvatar,
                  builder: (context, file, _) {
                    return GestureDetector(
                      onTap: () async {
                        final source = await showModalBottomSheet<ImageSource>(
                          context: context,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                          ),
                          builder: (c) => SafeArea(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ListTile(
                                  leading: const Icon(Icons.camera_alt),
                                  title: const Text('Kamera'),
                                  onTap: () => Navigator.pop(c, ImageSource.camera),
                                ),
                                ListTile(
                                  leading: const Icon(Icons.photo_library),
                                  title: const Text('Galeri'),
                                  onTap: () => Navigator.pop(c, ImageSource.gallery),
                                ),
                              ],
                            ),
                          ),
                        );
                        if (source != null) {
                          final picked = await ImagePicker().pickImage(
                            source: source,
                            maxWidth: 512,
                            maxHeight: 512,
                            imageQuality: 85,
                          );
                          if (picked != null) {
                            selectedAvatar.value = File(picked.path);
                          }
                        }
                      },
                      child: Stack(
                        children: [
                          CircleAvatar(
                            radius: 52,
                            backgroundColor: Colors.grey[200],
                            backgroundImage: file != null
                                ? FileImage(file)
                                : (avatarUrl.isNotEmpty ? NetworkImage(ApiService.getImageUrl(avatarUrl)) : null)
                                      as ImageProvider?,
                            child: file == null && avatarUrl.isEmpty
                                ? Icon(Icons.person, size: 52, color: Colors.grey[400])
                                : null,
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: theme.primaryColor,
                                shape: BoxShape.circle,
                                border: Border.all(color: theme.scaffoldBackgroundColor, width: 2),
                              ),
                              child: const Icon(Icons.camera_alt, size: 18, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),

              _editField('Username', usernameCtrl, hint: 'huruf kecil, angka, underscore'),
              _editField('Nama Tampilan', nameCtrl),
              _editField('Bio', bioCtrl, maxLines: 3),
              const SizedBox(height: 8),
              const Text('Social Links', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              const SizedBox(height: 8),
              _editField('Instagram URL', igCtrl),
              _editField('TikTok URL', tiktokCtrl),
              _editField('Wattpad URL', wattpadCtrl),
              _editField('Website URL', webCtrl),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ValueListenableBuilder<bool>(
                  valueListenable: isSaving,
                  builder: (context, saving, _) {
                    return FilledButton(
                      onPressed: saving
                          ? null
                          : () async {
                              isSaving.value = true;
                              try {
                                final fields = <String, String>{
                                  'username': usernameCtrl.text.trim().toLowerCase(),
                                  'name': nameCtrl.text.trim(),
                                  'bio': bioCtrl.text.trim(),
                                  'author_social_links': jsonEncode({
                                    'instagram': {
                                      'url': igCtrl.text.trim(),
                                      'is_visible': igCtrl.text.trim().isNotEmpty,
                                    },
                                    'tiktok': {
                                      'url': tiktokCtrl.text.trim(),
                                      'is_visible': tiktokCtrl.text.trim().isNotEmpty,
                                    },
                                    'wattpad': {
                                      'url': wattpadCtrl.text.trim(),
                                      'is_visible': wattpadCtrl.text.trim().isNotEmpty,
                                    },
                                    'website': {
                                      'url': webCtrl.text.trim(),
                                      'is_visible': webCtrl.text.trim().isNotEmpty,
                                    },
                                  }),
                                  '_method': 'PUT',
                                };

                                final files = <String, File>{};
                                if (selectedAvatar.value != null) {
                                  files['avatar'] = selectedAvatar.value!;
                                }

                                final response = await ApiService.multipart(
                                  ApiEndpoints.updateProfile,
                                  method: 'POST',
                                  fields: fields,
                                  files: files,
                                );

                                if (response.success) {
                                  // Refresh auth state so other screens show updated data
                                  if (ctx.mounted) {
                                    await Provider.of<AuthProvider>(ctx, listen: false).refreshProfile();
                                    if (ctx.mounted) {
                                      Navigator.pop(ctx);
                                    }
                                  }
                                  _fetchProfile();
                                } else {
                                  debugPrint('Profile update failed: ${response.message}');
                                  if (ctx.mounted) {
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(
                                        content: Text(userMessage(response)),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  }
                                }
                              } catch (e) {
                                debugPrint('Profile update error: $e');
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(
                                    ctx,
                                  ).showSnackBar(SnackBar(content: Text(errorMessage(e)), backgroundColor: Colors.red));
                                }
                              } finally {
                                isSaving.value = false;
                              }
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: saving
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Simpan'),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _editField(String label, TextEditingController ctrl, {int maxLines = 1, String? hint}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctrl,
        maxLines: maxLines,
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          labelStyle: TextStyle(fontSize: 13, color: Colors.grey[600]),
          hintStyle: TextStyle(fontSize: 12, color: Colors.grey[400]),
          filled: true,
          fillColor: Theme.of(context).cardColor,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      ),
    );
  }

  String _extractUrl(Map<String, dynamic> links, String key) {
    final val = links[key];
    if (val is Map) return val['url']?.toString() ?? '';
    if (val is String) return val;
    return '';
  }
}
