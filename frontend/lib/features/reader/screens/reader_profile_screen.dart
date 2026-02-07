import '../../../core/l10n/app_strings.dart';
import '../../../core/utils/safe_https_url.dart';
import '../../shared/widgets/language_selector_sheet.dart';
import '../../shared/widgets/report_dialog.dart';
import '../../shared/widgets/tiktok_profile_banner_header.dart';
import 'dart:convert';
import 'package:go_router/go_router.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/badge_visuals.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../../core/utils/user_message.dart';
import '../../../core/widgets/loading_screen.dart';
import '../../gamification/screens/gamification_dashboard_screen.dart';
import '../../author/screens/author_pro_screen.dart';
import 'author_profile_screen.dart';
import 'badge_collection_screen.dart';
import 'design_theme_screen.dart';
import 'following_screen.dart';
import 'library_screen.dart';
import 'my_comments_screen.dart';
import 'theme_color_screen.dart';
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
  bool _isSelf = false;
  bool _isUploadingBanner = false;

  Future<void> _quickUploadReaderBanner() async {
    if (_isUploadingBanner) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    setState(() => _isUploadingBanner = true);
    try {
      final res = await ApiService.multipart(
        ApiEndpoints.profileBanner,
        method: 'POST',
        fields: const {'profile_role': 'reader'},
        files: {'banner': File(picked.path)},
      );
      if (!mounted) return;
      final s = context.strings;
      if (res.success) {
        await Provider.of<AuthProvider>(context, listen: false).refreshProfile();
        await _fetchProfile();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.tr('Reader banner updated!', 'Banner Reader berhasil diperbarui!'))),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(userMessage(res)), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMessage(e)), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingBanner = false);
    }
  }

  Future<void> _quickDeleteReaderBanner() async {
    if (_isUploadingBanner) return;
    setState(() => _isUploadingBanner = true);
    try {
      final res = await ApiService.delete(ApiEndpoints.profileBannerForRole('reader'));
      if (!mounted) return;
      final s = context.strings;
      if (res.success) {
        await Provider.of<AuthProvider>(context, listen: false).refreshProfile();
        await _fetchProfile();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.tr('Reader banner removed', 'Banner Reader berhasil dihapus'))),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(userMessage(res)), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMessage(e)), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingBanner = false);
    }
  }

  @override
  void initState() {
    super.initState();
    final cached = ApiService.getCached(ApiEndpoints.readerProfilePublic(widget.userId));
    if (cached != null && cached.success && cached.payload is Map) {
      final body = Map<String, dynamic>.from(cached.payload as Map);
      _data = body;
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

  String _readerRankTitle(int level, AppStrings s) {
    if (level >= 20) return s.tr('Archive Legend', 'Legenda Arsip');
    if (level >= 10) return s.tr('Story Collector', 'Kolektor Cerita');
    if (level >= 5) return s.tr('Active Reader', 'Pembaca Aktif');
    if (level >= 2) return s.tr('AU Explorer', 'Penjelajah AU');
    return s.tr('New Reader', 'Pembaca Baru');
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
    final tokens = AppTheme.tokensOf(context);
    String getUrl(String key) {
      final val = links[key];
      if (val is Map) {
        if (val['is_visible'] == false || val['is_visible'] == 'false') {
          return '';
        }
        return (val['url']?.toString() ?? '').trim();
      }
      if (val is String) return val.trim();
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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: socialItems.map((item) {
          return InkWell(
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            onTap: () {
              final url = item['url'].toString();
              if (url.isNotEmpty) {
                safeLaunchHttpsUrl(url);
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: tokens.surfaceAlt,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(color: tokens.border, width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(item['icon'] as IconData, size: 14, color: tokens.accent),
                  const SizedBox(width: 4),
                  Text(
                    item['label'] as String,
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: tokens.textPrimary),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ═══════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final s = context.strings;

    if (_isLoading) {
      return const LoadingScreen();
    }
    if (_hasError || _data == null) {
      return Scaffold(
        appBar: AppBar(title: Text(s.readerProfileTitle)),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 48, color: Colors.grey[400]),
              const SizedBox(height: 12),
              Text(s.tr('Failed to load profile', 'Gagal memuat profil')),
              const SizedBox(height: 8),
              ElevatedButton(onPressed: _fetchProfile, child: Text(s.retry)),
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
    final rawXp = raw['xp'];
    final xp = rawXp is Map<String, dynamic>
        ? rawXp
        : <String, dynamic>{
          'level': raw['level'] ?? user['level'] ?? 1,
          'current_xp': raw['xp_in_level'] ??
              user['xp_in_level'] ??
              raw['exp_points'] ??
              user['exp_points'] ??
              0,
          'next_level_xp': raw['xp_needed'] ??
              user['xp_needed'] ??
              raw['next_level_xp'] ??
              ((raw['level'] ?? user['level'] ?? 1) as num) * 100,
        };
    final lifetimeXp =
        raw['exp_points'] ?? raw['lifetime_xp'] ?? user['exp_points'] ?? 0;
    final badges = (raw['badges'] as List?) ?? const [];
    final followingAuthors = (raw['following_authors'] as List?) ?? const [];
    final hasAuthorProfile = raw['has_author_profile'] == true || user['has_author_profile'] == true;
    final bannerUrl = ApiService.getImageUrl(raw['banner_url'] ?? user['banner_url']);
    final stats =
        (raw['stats'] as Map<String, dynamic>?) ??
        <String, dynamic>{
          'following': raw['following_count'] ?? user['following_count'] ?? 0,
          'followers': raw['followers_count'] ?? user['followers_count'] ?? 0,
          'bookmarks': raw['bookmarks_count'] ?? 0,
          'unlocked': raw['unlocked_count'] ?? 0,
        };
    final supporterLevel = user['supporter_level'] as Map<String, dynamic>?;

    final name = (user['name'] ?? 'User').toString();
    final rawUsername = user['username'] ?? (user['email'] is String ? (user['email'] as String).split('@').first : null);
    final cleanHandle = cleanProfileHandle(rawUsername);
    final bio = (user['bio'] ?? '').toString();
    final avatarUrl = ApiService.getImageUrl(user['avatar_url']);

    final level = parseBannerInt(xp['level'], fallback: 1);
    final currentXp = parseBannerInt(xp['current_xp']);
    final nextLevelXp = parseBannerInt(xp['next_level_xp'], fallback: 100);
    final xpProgress = nextLevelXp > 0 ? (currentXp / nextLevelXp).clamp(0.0, 1.0) : 0.0;
    final readerMinLevel = parseBannerInt(
      raw['reader_banner_min_level'] ?? user['reader_banner_min_level'],
      fallback: 5,
    );
    final canCustomizeBanner =
        parseBannerBool(raw['can_customize_banner']) ||
        parseBannerBool(user['can_customize_banner']) ||
        level >= readerMinLevel;

    final followingCount = parseBannerInt(stats['following']);
    final bookmarksCount = parseBannerInt(stats['bookmarks']);
    final unlockedCount = parseBannerInt(stats['unlocked']);
    final lifetimeXpInt = parseBannerInt(lifetimeXp);

    final supporterName = supporterLevel?['name'];
    final supporterCol = _supporterColor(supporterName);

    final pinnedBadges = badges.where((b) => b['is_pinned'] == true).toList();
    final socialLinks = _parseSocialLinks(user['social_links'] ?? raw['social_links']);
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        actions: [
          if (!_isSelf && context.watch<AuthProvider>().isLoggedIn)
            IconButton(
              tooltip: s.tr('Report profile', 'Laporkan profil'),
              icon: const Icon(Icons.flag_outlined),
              onPressed: () {
                final id = int.tryParse('${user['id']}');
                if (id != null) ReportDialog.show(context, targetType: 'user', targetId: id);
              },
            ),
        ],
        title: Text(
          _isSelf ? s.tr('My Profile', 'Profil Saya') : name,
          style: TextStyle(
            fontFamily: tokens.displayFamily,
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: tokens.textPrimary,
          ),
        ),
        centerTitle: false,
        elevation: 0,
        backgroundColor: tokens.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: RefreshIndicator(
        color: tokens.accent,
        onRefresh: _fetchProfile,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ═══════════════════════════════════════════════════
              // 1. PROFILE HERO HEADER (TikTok-Style Backdrop)
              // ═══════════════════════════════════════════════════
              TikTokProfileBannerHeader(
                bannerUrl: bannerUrl,
                avatarUrl: avatarUrl,
                displayName: name,
                handle: cleanHandle,
                avatarRingColor: supporterName != null ? supporterCol : tokens.accent,
                titleTrailing: pinnedBadges.isNotEmpty
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: pinnedBadges.take(2).map((b) {
                          final visual = badgeVisualFor(b);
                          return Padding(
                            padding: const EdgeInsets.only(right: 3),
                            child: Icon(visual.icon, size: 18, color: visual.color),
                          );
                        }).toList(),
                      )
                    : null,
                avatarBottomOverlay: pinnedBadges.isNotEmpty
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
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
                            child: Icon(visual.icon, size: 13, color: visual.color),
                          );
                        }).toList(),
                      )
                    : null,
                pills: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: tokens.accent.withAlpha(22),
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(color: tokens.accent.withAlpha(110), width: 1),
                    ),
                    child: Text(
                      'Lv.$level • ${_readerRankTitle(level, s)}',
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: tokens.accent,
                      ),
                    ),
                  ),
                  if (supporterName != null)
                    PopTag(label: '${supporterName.toString().toUpperCase()} SUPPORTER', isAccent: true, fontSize: 10.5),
                  if (hasAuthorProfile)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: tokens.surfaceAlt,
                        borderRadius: BorderRadius.circular(tokens.controlRadius),
                        border: Border.all(color: tokens.border, width: 1),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.auto_stories_rounded, size: 11.5, color: tokens.textPrimary),
                          const SizedBox(width: 4),
                          Text(
                            s.tr('Also Creator', 'Juga Kreator'),
                            style: TextStyle(
                              fontFamily: tokens.displayFamily,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                stats: [
                  ProfileHeroStatItem(
                    value: _formatCount(followingCount),
                    label: s.followingTitle,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => FollowingScreen(
                          userId: _isSelf ? null : widget.userId,
                          subjectName: _isSelf ? null : name,
                        ),
                      ),
                    ),
                  ),
                  if (_isSelf || raw.containsKey('bookmarks_count') || bookmarksCount > 0)
                    ProfileHeroStatItem(
                      value: _formatCount(bookmarksCount),
                      label: s.libraryTabBookmarks,
                      onTap: _isSelf
                          ? () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const LibraryScreen(initialTab: 1)),
                              )
                          : null,
                    ),
                  if (_isSelf || raw.containsKey('unlocked_count') || unlockedCount > 0)
                    ProfileHeroStatItem(
                      value: _formatCount(unlockedCount),
                      label: s.tr('Unlocked', 'Terbuka'),
                      onTap: _isSelf
                          ? () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const LibraryScreen(initialTab: 2)),
                              )
                          : null,
                    ),
                  ProfileHeroStatItem(
                    value: _formatCount(lifetimeXpInt),
                    label: 'XP',
                    accent: true,
                    onTap: _isSelf
                        ? () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const GamificationDashboardScreen()),
                            ).then((_) => _fetchProfile())
                        : null,
                  ),
                ],
                isSelf: _isSelf,
                canCustomizeBanner: canCustomizeBanner,
                lockBadgeLabel: 'Lv.$readerMinLevel',
                isUploadingBanner: _isUploadingBanner,
                onEditBannerTap: _quickUploadReaderBanner,
                onRemoveBannerTap: _quickDeleteReaderBanner,
                onLockedBannerTap: () => showProfileBannerLockSheet(
                  context,
                  isAuthorRole: false,
                  readerLevel: level,
                  readerMinLevel: readerMinLevel,
                  hasExistingBanner: bannerUrl.isNotEmpty,
                  onRemoveExisting: _quickDeleteReaderBanner,
                  onOpenCta: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const GamificationDashboardScreen()),
                  ).then((_) => _fetchProfile()),
                ),
              ),

              // Bio (clean left-aligned, TikTok style)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Text(
                  bio.trim().isNotEmpty
                      ? bio.trim()
                      : (_isSelf
                            ? s.tr(
                                'Add a short bio about your favorite genres or AU stories.',
                                'Tambahkan bio singkat tentang genre atau AU favoritmu.',
                              )
                            : s.tr('Active reader on AltVerse.', 'Pembaca aktif di Altverse.')),
                  textAlign: TextAlign.left,
                  style: TextStyle(
                    fontSize: 13,
                    color: tokens.textSecondary,
                    height: 1.45,
                    fontStyle: bio.trim().isEmpty ? FontStyle.italic : FontStyle.normal,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // Social Links
              if (socialLinks.isNotEmpty) ...[
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildSocialLinks(socialLinks, theme),
                ),
              ],

              const SizedBox(height: 16),

              // Action Bar
              if (_isSelf)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: PopButton(
                          label: s.settingsEditProfile,
                          icon: Icons.edit_outlined,
                          isPrimary: false,
                          height: 44,
                          onPressed: () => _showEditProfileSheet(
                            context,
                            theme,
                            user,
                            existingBannerUrl: bannerUrl,
                            canCustomizeBanner: canCustomizeBanner,
                            readerLevel: level,
                            readerMinLevel: readerMinLevel,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: PopButton(
                          label: s.share,
                          icon: Icons.share_outlined,
                          isPrimary: false,
                          height: 44,
                          onPressed: () async {
                            final url = ApiConstants.readerProfileShareUrl(widget.userId);
                            // ignore: deprecated_member_use
                            await Share.share(
                              s.tr(
                                'Check out my reader profile on AltVerse!\n$url',
                                'Lihat profil pembacaku di AltVerse!\n$url',
                              ),
                              subject: s.tr('AltVerse Reader Profile', 'Profil Pembaca AltVerse'),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                )
              else if (hasAuthorProfile)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: PopButton(
                    label: s.tr('View Creator Profile', 'Lihat Profil Kreator'),
                    icon: Icons.auto_stories_rounded,
                    isPrimary: true,
                    height: 44,
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => AuthorProfileScreen(authorId: widget.userId)),
                      );
                    },
                  ),
                ),

              const SizedBox(height: 18),

              if (_isSelf)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: PopPanel(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AuthorProScreen(),
                        ),
                      );
                    },
                    padding: const EdgeInsets.all(14),
                    borderRadius: tokens.cardRadius,
                    shadowOffset: const Offset(3, 3),
                    backgroundColor: tokens.surface,
                    child: Row(
                      children: [
                        Icon(
                          Icons.workspace_premium_rounded,
                          color: tokens.accent,
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user['is_author_pro'] == true
                                    ? s.tr('Author Pro Active', 'Author Pro Aktif')
                                    : s.tr('Upgrade to Author Pro', 'Upgrade ke Author Pro'),
                                style: TextStyle(
                                  fontFamily: tokens.displayFamily,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                  color: tokens.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                s.tr(
                                  'Unlimited scenes, custom call audio, extended analytics, and creator perks',
                                  'Adegan tanpa batas, audio panggilan kustom, analitik lengkap, dan benefit kreator',
                                ),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: tokens.textSecondary,
                        ),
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
                                s.tr('XP Progress', 'Progres XP'),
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
                            '$currentXp / $nextLevelXp XP • Total $lifetimeXp XP',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tokens.textSecondary),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // ═══════════════════════════════════════════════════
              // FOLLOWED CREATORS
              // ═══════════════════════════════════════════════════
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.tr('Followed Creators', 'Kreator yang Diikuti'),
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: tokens.textPrimary,
                      ),
                    ),
                    if (followingCount > 0)
                      GestureDetector(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => FollowingScreen(
                              userId: _isSelf ? null : widget.userId,
                              subjectName: _isSelf ? null : name,
                            ),
                          ),
                        ),
                        child: Text(
                          s.seeAll,
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: tokens.accent),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (followingAuthors.isNotEmpty)
                SizedBox(
                  height: 112,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    itemCount: followingAuthors.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, i) {
                      final a = followingAuthors[i] as Map;
                      final aid = a['id'] is int ? a['id'] as int : int.tryParse('${a['id'] ?? 0}') ?? 0;
                      final pen = (a['pen_name'] ?? a['name'] ?? 'Author').toString();
                      final tier = (a['author_tier'] ?? 'bronze').toString();
                      final img = ApiService.getImageUrl(a['avatar_url']);
                      return SizedBox(
                        width: 110,
                        child: PopPanel(
                          onTap: aid > 0
                              ? () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => AuthorProfileScreen(authorId: aid)),
                                )
                              : null,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                          borderRadius: tokens.cardRadius,
                          shadowOffset: const Offset(2, 2),
                          backgroundColor: tokens.surface,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: tokens.accent, width: 1.5),
                                ),
                                child: CircleAvatar(
                                  radius: 22,
                                  backgroundColor: tokens.surfaceAlt,
                                  backgroundImage: img.isNotEmpty
                                      ? CachedNetworkImageProvider(img, maxWidth: 150)
                                      : null,
                                  child: img.isEmpty
                                      ? Icon(Icons.person_rounded, size: 20, color: tokens.textSecondary)
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                pen,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: tokens.displayFamily,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: tokens.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tier.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: tokens.textSecondary,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: PopPanel(
                    padding: const EdgeInsets.all(14),
                    borderRadius: tokens.cardRadius,
                    shadowOffset: const Offset(2, 2),
                    backgroundColor: tokens.surface,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: tokens.surfaceAlt,
                            borderRadius: BorderRadius.circular(tokens.controlRadius),
                          ),
                          child: Icon(Icons.auto_awesome_outlined, size: 20, color: tokens.accent),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _isSelf
                                ? s.tr(
                                    'Not following any creators yet. Follow your favorite authors to never miss episode updates.',
                                    'Belum mengikuti kreator. Ikuti author favoritmu agar tak ketinggalan update episode.',
                                  )
                                : s.tr(
                                    'This reader is not following any creators yet.',
                                    'Pembaca ini belum mengikuti kreator mana pun.',
                                  ),
                            style: TextStyle(fontSize: 12, color: tokens.textSecondary, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              const SizedBox(height: 20),

              // ═══════════════════════════════════════════════════
              // ACHIEVEMENTS
              // ═══════════════════════════════════════════════════
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.tr('Achievements & Badges', 'Pencapaian & Lencana'),
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: tokens.textPrimary,
                      ),
                    ),
                    if (_isSelf)
                      GestureDetector(
                        onTap: () =>
                            Navigator.push(context, MaterialPageRoute(builder: (_) => const BadgeCollectionScreen())),
                        child: Text(
                          s.tr('${badges.length} Unlocked', '${badges.length} Terbuka'),
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: tokens.accent),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (badges.isNotEmpty)
                SizedBox(
                  height: 86,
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
                          width: 74,
                          margin: const EdgeInsets.only(right: 12),
                          child: Column(
                            children: [
                              Container(
                                width: 50,
                                height: 50,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: bColor.withAlpha(25),
                                  border: Border.all(color: bColor.withAlpha(140), width: 1.5),
                                ),
                                child: Center(child: Icon(visual.icon, size: 22, color: bColor)),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                badge['name'] ?? '',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: tokens.textPrimary),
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
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: PopPanel(
                    padding: const EdgeInsets.all(14),
                    borderRadius: tokens.cardRadius,
                    shadowOffset: const Offset(2, 2),
                    backgroundColor: tokens.surface,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: tokens.surfaceAlt,
                            borderRadius: BorderRadius.circular(tokens.controlRadius),
                          ),
                          child: Icon(Icons.military_tech_outlined, size: 20, color: tokens.textSecondary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _isSelf
                                ? s.tr(
                                    'No badges unlocked yet. Complete reading missions and follow creators to unlock badges.',
                                    'Belum ada badge terbuka. Selesaikan misi membaca dan ikuti kreator untuk membuka lencana.',
                                  )
                                : s.tr(
                                    'This reader has not showcased any achievement badges yet.',
                                    'Pembaca ini belum memamerkan lencana pencapaian.',
                                  ),
                            style: TextStyle(fontSize: 12, color: tokens.textSecondary, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),

              // ═══════════════════════════════════════════════════
              // 4. ACCOUNT & SETTINGS ACTIONS (ListTiles)
              // ═══════════════════════════════════════════════════
              if (_isSelf) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      s.tr('My Activity', 'Aktivitas Saya'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                _buildListTile(
                  icon: Icons.monetization_on_rounded,
                  iconColor: Colors.amber[600]!,
                  title: s.tr('My Wallet & Coins', 'Dompet & Koin Saya'),
                  subtitle: s.tr('Coin balance: ${_selfCoins(user)}', 'Saldo koin: ${_selfCoins(user)}'),
                  onTap: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
                  },
                ),
                _buildListTile(
                  icon: Icons.military_tech_rounded,
                  iconColor: theme.primaryColor,
                  title: s.badgeCollectionTitle,
                  subtitle: s.tr('${badges.length} badges earned', '${badges.length} lencana diperoleh'),
                  onTap: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const BadgeCollectionScreen()));
                  },
                ),
                _buildListTile(
                  icon: Icons.track_changes_rounded,
                  iconColor: Colors.deepPurple[400]!,
                  title: s.gamificationDashboardTitle,
                  subtitle: s.tr('Monitor XP & daily limit', 'Pantau XP & batas harian'),
                  onTap: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const GamificationDashboardScreen()));
                  },
                ),
                _buildListTile(
                  icon: Icons.forum_rounded,
                  iconColor: Colors.blue[400]!,
                  title: s.myCommentsTitle,
                  subtitle: s.tr('View your comment history', 'Lihat riwayat komentar kamu'),
                  onTap: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const MyCommentsScreen()));
                  },
                ),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(s.settingsTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
                ),
                _buildListTile(
                  icon: Icons.language_rounded,
                  iconColor: tokens.accent,
                  title: s.systemLanguage,
                  subtitle: s.languageName,
                  onTap: () => LanguageSelectorSheet.show(context),
                ),
                _buildListTile(
                  icon: Icons.published_with_changes_rounded,
                  iconColor: Colors.green[600]!,
                  title: s.switchToAuthorMode,
                  subtitle: s.tr('Manage your series and dashboard', 'Kelola series dan dasbor kreator'),
                  onTap: () {
                    final authProv = Provider.of<AuthProvider>(context, listen: false);
                    showDialog(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: Text(s.switchToAuthorMode),
                        content: Text(
                          s.tr(
                            'Change role to Author? Reader gamification features (XP, missions, etc.) will be paused while in Author mode.',
                            'Beralih peran ke Kreator? Fitur gamifikasi pembaca (XP, misi, dll.) akan dijeda saat di profil kreator.',
                          ),
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(context), child: Text(s.cancel)),
                          FilledButton(
                            onPressed: () async {
                              Navigator.pop(context);
                              if (authProv.hasAuthorProfile) {
                                final ok = await authProv.switchRole(role: 'author');
                                if (ok && context.mounted) {
                                  context.go('/author-home');
                                } else if (!ok && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        authProv.errorMessage ??
                                            s.tr('Failed to switch role', 'Gagal switch role'),
                                      ),
                                    ),
                                  );
                                }
                              } else {
                                context.go('/author-onboarding');
                              }
                            },
                            child: Text(s.tr('Switch Role', 'Ganti Peran')),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                _buildListTile(
                  icon: Icons.style_rounded,
                  iconColor: tokens.accent,
                  title: s.tr('Design Theme & Style', 'Tema & Gaya Desain'),
                  subtitle: s.tr('Choose Pop Panel, Ink & Paper, or Midnight Ink', 'Pilih Pop Panel, Ink & Paper, atau Midnight Ink'),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DesignThemeScreen())),
                ),
                _buildListTile(
                  icon: Icons.palette_outlined,
                  iconColor: Colors.deepOrangeAccent,
                  title: s.settingsThemeColor,
                  subtitle: s.tr('Customize button & highlight colors', 'Kustomisasi warna tombol & sorotan'),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ThemeColorScreen())),
                ),
                _buildListTile(
                  icon: Icons.flag_rounded,
                  iconColor: Colors.orange[600]!,
                  title: s.settingsMyReports,
                  subtitle: s.tr('View your submitted reports', 'Lihat laporan yang kamu kirimkan'),
                  onTap: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen()));
                  },
                ),
                _buildListTile(
                  icon: Icons.settings_rounded,
                  iconColor: Colors.grey[700]!,
                  title: s.settingsTitle,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
                ),
                _buildListTile(
                  icon: Icons.help_rounded,
                  iconColor: Colors.grey[700]!,
                  title: s.settingsHelpCenter,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpCenterScreen())),
                ),
                _buildListTile(
                  icon: Icons.logout_rounded,
                  iconColor: Colors.red[600]!,
                  title: s.settingsSignOut,
                  onTap: () async {
                    final authProv = Provider.of<AuthProvider>(context, listen: false);
                    await authProv.logout();
                    if (context.mounted) context.go('/login');
                  },
                ),
                const SizedBox(height: 40),
              ],
              if (!_isSelf) const SizedBox(height: 36),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════
  // HELPER WIDGETS
  // ═══════════════════════════════════════════════════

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
                child: Center(child: Icon(visual.icon, size: 30, color: bColor)),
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
                      style: TextStyle(fontSize: 11, color: tokens.textSecondary, fontWeight: FontWeight.w500),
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
  void _showEditProfileSheet(
    BuildContext ctx,
    ThemeData theme,
    Map<String, dynamic>? user, {
    String existingBannerUrl = '',
    bool canCustomizeBanner = false,
    int readerLevel = 1,
    int readerMinLevel = 5,
  }) {
    final s = ctx.strings;
    final usernameCtrl = TextEditingController(text: user?['username'] ?? '');
    final nameCtrl = TextEditingController(text: user?['name'] ?? '');
    final bioCtrl = TextEditingController(text: user?['bio'] ?? '');

    final socialLinks = user?['social_links'];
    final links = _parseSocialLinks(socialLinks);

    final igCtrl = TextEditingController(text: _extractUrl(links, 'instagram'));
    final tiktokCtrl = TextEditingController(text: _extractUrl(links, 'tiktok'));
    final wattpadCtrl = TextEditingController(text: _extractUrl(links, 'wattpad'));
    final twitterCtrl = TextEditingController(text: _extractUrl(links, 'twitter'));
    final webCtrl = TextEditingController(text: _extractUrl(links, 'website'));
    final socialVisibility = ValueNotifier<Map<String, bool>>({
      'instagram': _extractVisible(links, 'instagram'),
      'tiktok': _extractVisible(links, 'tiktok'),
      'wattpad': _extractVisible(links, 'wattpad'),
      'twitter': _extractVisible(links, 'twitter'),
      'website': _extractVisible(links, 'website'),
    });

    final avatarUrl = user?['avatar_url'] ?? '';
    final selectedAvatar = ValueNotifier<File?>(null);
    final selectedBanner = ValueNotifier<File?>(null);
    final isBannerDeleted = ValueNotifier<bool>(false);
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
              Text(s.settingsEditProfile, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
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
                                  title: Text(s.tr('Camera', 'Kamera')),
                                  onTap: () => Navigator.pop(c, ImageSource.camera),
                                ),
                                ListTile(
                                  leading: const Icon(Icons.photo_library),
                                  title: Text(s.tr('Gallery', 'Galeri')),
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

              // ── Reader Profile Banner Section (Unlocks at Level 5) ──
              ValueListenableBuilder<bool>(
                valueListenable: isBannerDeleted,
                builder: (context, deleted, _) {
                  return ValueListenableBuilder<File?>(
                    valueListenable: selectedBanner,
                    builder: (context, file, _) {
                      return ProfileBannerEditorSection(
                        isAuthorRole: false,
                        canCustomizeBanner: canCustomizeBanner,
                        existingBannerUrl: existingBannerUrl,
                        selectedFile: file,
                        isDeleted: deleted,
                        readerLevel: readerLevel,
                        readerMinLevel: readerMinLevel,
                        onFilePicked: (pickedFile) {
                          selectedBanner.value = pickedFile;
                          isBannerDeleted.value = false;
                        },
                        onDeletePressed: () {
                          selectedBanner.value = null;
                          isBannerDeleted.value = true;
                        },
                        onOpenUnlockCta: () {
                          Navigator.pop(ctx);
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const GamificationDashboardScreen()),
                          ).then((_) => _fetchProfile());
                        },
                      );
                    },
                  );
                },
              ),
              const SizedBox(height: 20),

              _editField(s.usernameLabel, usernameCtrl, hint: s.tr('lowercase, numbers, underscore', 'huruf kecil, angka, underscore')),
              _editField(s.tr('Display Name (Reader)', 'Nama Tampilan (Reader)'), nameCtrl),
              _editField(s.tr('Reader Bio', 'Bio Reader'), bioCtrl, maxLines: 3),
              const SizedBox(height: 8),
              Text(
                s.tr('Social Media Links (Reader Profile)', 'Tautan Sosial Media (Profil Reader)'),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              const SizedBox(height: 4),
              Text(
                s.tr(
                  'Toggle switches on to display link icons on your Reader profile.',
                  'Aktifkan toggle untuk menampilkan ikon tautan di profil Reader-mu.',
                ),
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
              const SizedBox(height: 10),
              ValueListenableBuilder<Map<String, bool>>(
                valueListenable: socialVisibility,
                builder: (context, vis, _) {
                  void toggleKey(String key, bool val) {
                    socialVisibility.value = {...vis, key: val};
                  }

                  return Column(
                    children: [
                      _editSocialField(
                        label: 'Instagram URL',
                        hint: 'https://instagram.com/username',
                        icon: Icons.camera_alt_outlined,
                        ctrl: igCtrl,
                        isVisible: vis['instagram'] ?? true,
                        onVisibilityChanged: (v) => toggleKey('instagram', v),
                      ),
                      _editSocialField(
                        label: 'TikTok URL',
                        hint: 'https://tiktok.com/@username',
                        icon: Icons.music_note_outlined,
                        ctrl: tiktokCtrl,
                        isVisible: vis['tiktok'] ?? true,
                        onVisibilityChanged: (v) => toggleKey('tiktok', v),
                      ),
                      _editSocialField(
                        label: 'Wattpad URL',
                        hint: 'https://wattpad.com/user/username',
                        icon: Icons.auto_stories_outlined,
                        ctrl: wattpadCtrl,
                        isVisible: vis['wattpad'] ?? true,
                        onVisibilityChanged: (v) => toggleKey('wattpad', v),
                      ),
                      _editSocialField(
                        label: 'X / Twitter URL',
                        hint: 'https://x.com/username',
                        icon: Icons.alternate_email,
                        ctrl: twitterCtrl,
                        isVisible: vis['twitter'] ?? true,
                        onVisibilityChanged: (v) => toggleKey('twitter', v),
                      ),
                      _editSocialField(
                        label: 'Website URL',
                        hint: 'https://domainmu.com',
                        icon: Icons.language,
                        ctrl: webCtrl,
                        isVisible: vis['website'] ?? true,
                        onVisibilityChanged: (v) => toggleKey('website', v),
                      ),
                    ],
                  );
                },
              ),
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
                                final vis = socialVisibility.value;
                                final encodedSocial = jsonEncode({
                                  'instagram': {
                                    'url': igCtrl.text.trim(),
                                    'is_visible': (vis['instagram'] ?? true) && igCtrl.text.trim().isNotEmpty,
                                  },
                                  'tiktok': {
                                    'url': tiktokCtrl.text.trim(),
                                    'is_visible': (vis['tiktok'] ?? true) && tiktokCtrl.text.trim().isNotEmpty,
                                  },
                                  'wattpad': {
                                    'url': wattpadCtrl.text.trim(),
                                    'is_visible': (vis['wattpad'] ?? true) && wattpadCtrl.text.trim().isNotEmpty,
                                  },
                                  'twitter': {
                                    'url': twitterCtrl.text.trim(),
                                    'is_visible': (vis['twitter'] ?? true) && twitterCtrl.text.trim().isNotEmpty,
                                  },
                                  'website': {
                                    'url': webCtrl.text.trim(),
                                    'is_visible': (vis['website'] ?? true) && webCtrl.text.trim().isNotEmpty,
                                  },
                                });
                                final fields = <String, String>{
                                  'profile_role': 'reader',
                                  'username': usernameCtrl.text.trim().toLowerCase(),
                                  'name': nameCtrl.text.trim(),
                                  'bio': bioCtrl.text.trim(),
                                  'social_links': encodedSocial,
                                  'author_social_links': encodedSocial,
                                  '_method': 'PUT',
                                };

                                final files = <String, File>{};
                                if (selectedAvatar.value != null) {
                                  files['avatar'] = selectedAvatar.value!;
                                }

                                if (isBannerDeleted.value) {
                                  final bannerRes = await ApiService.delete(
                                    ApiEndpoints.profileBannerForRole('reader'),
                                  );
                                  if (!bannerRes.success) {
                                    if (ctx.mounted) {
                                      ScaffoldMessenger.of(ctx).showSnackBar(
                                        SnackBar(
                                          content: Text(userMessage(bannerRes)),
                                          backgroundColor: Colors.red,
                                        ),
                                      );
                                    }
                                    return;
                                  }
                                } else if (selectedBanner.value != null) {
                                  final bannerRes = await ApiService.multipart(
                                    ApiEndpoints.profileBanner,
                                    method: 'POST',
                                    fields: const {'profile_role': 'reader'},
                                    files: {'banner': selectedBanner.value!},
                                  );
                                  if (!bannerRes.success) {
                                    if (ctx.mounted) {
                                      ScaffoldMessenger.of(ctx).showSnackBar(
                                        SnackBar(
                                          content: Text(userMessage(bannerRes)),
                                          backgroundColor: Colors.red,
                                        ),
                                      );
                                    }
                                    return;
                                  }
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
                                      SnackBar(content: Text(userMessage(response)), backgroundColor: Colors.red),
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
                          : Text(s.save),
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

  bool _extractVisible(Map<String, dynamic> links, String key) {
    final val = links[key];
    if (val is Map) {
      final url = val['url']?.toString().trim() ?? '';
      if (url.isEmpty) return true;
      if (val.containsKey('is_visible')) {
        return val['is_visible'] != false && val['is_visible'] != 'false';
      }
      return true;
    }
    return true;
  }

  Widget _editSocialField({
    required String label,
    required String hint,
    required IconData icon,
    required TextEditingController ctrl,
    required bool isVisible,
    required ValueChanged<bool> onVisibilityChanged,
  }) {
    final s = context.strings;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: ctrl,
              style: const TextStyle(fontSize: 13.5),
              decoration: InputDecoration(
                prefixIcon: Icon(icon, size: 18),
                labelText: label,
                hintText: hint,
                labelStyle: TextStyle(fontSize: 12.5, color: Colors.grey[600]),
                hintStyle: TextStyle(fontSize: 11.5, color: Colors.grey[400]),
                filled: true,
                fillColor: Theme.of(context).cardColor,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: s.tr('Show on profile', 'Tampilkan di profil'),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch.adaptive(
                  value: isVisible,
                  onChanged: onVisibilityChanged,
                ),
                Text(
                  isVisible ? s.tr('Visible', 'Tampil') : s.tr('Hidden', 'Sembunyi'),
                  style: TextStyle(fontSize: 10, color: Colors.grey[600], fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
