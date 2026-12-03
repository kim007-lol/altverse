import '../../../core/l10n/app_strings.dart';
import '../../../core/utils/safe_https_url.dart';
import '../../shared/screens/settings_screen.dart';
import '../../shared/screens/help_center_screen.dart';
import '../../shared/screens/reports_screen.dart';
import '../../shared/widgets/guest_auth_prompt.dart';
import '../../shared/widgets/language_selector_sheet.dart';
import '../../shared/widgets/report_dialog.dart';
import 'dart:convert';
import 'package:go_router/go_router.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:provider/provider.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/user_message.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../../shared/widgets/au_card.dart';
import '../../author/screens/author_pro_screen.dart';
import '../../shared/widgets/author_tier_badge.dart';
import '../../shared/widgets/tiktok_profile_banner_header.dart';
import 'following_screen.dart';
import 'series_detail_screen.dart';
import 'theme_color_screen.dart';
import 'reader_profile_screen.dart';
import 'wallet_screen.dart';
import '../../../core/widgets/loading_screen.dart';

class AuthorProfileScreen extends StatefulWidget {
  final int authorId;

  const AuthorProfileScreen({super.key, required this.authorId});

  @override
  State<AuthorProfileScreen> createState() => _AuthorProfileScreenState();
}

class _AuthorProfileScreenState extends State<AuthorProfileScreen> with SingleTickerProviderStateMixin {
  bool _isLoading = true;
  bool _hasError = false;
  Map<String, dynamic>? _author;
  List<dynamic> _series = [];
  List<dynamic> _topSupporters = [];
  bool _isFollowing = false;
  bool _isSelf = false;
  bool _isUploadingBanner = false;
  late TabController _tabController;

  Future<void> _quickUploadAuthorBanner() async {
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
        fields: const {'profile_role': 'author'},
        files: {'banner': File(picked.path)},
      );
      if (!mounted) return;
      final s = context.strings;
      if (res.success) {
        await Provider.of<AuthProvider>(context, listen: false).refreshProfile();
        await _fetchProfile();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.tr('Author banner updated!', 'Banner Author berhasil diperbarui!'))),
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

  Future<void> _quickDeleteAuthorBanner() async {
    if (_isUploadingBanner) return;
    setState(() => _isUploadingBanner = true);
    try {
      final res = await ApiService.delete(ApiEndpoints.profileBannerForRole('author'));
      if (!mounted) return;
      final s = context.strings;
      if (res.success) {
        await Provider.of<AuthProvider>(context, listen: false).refreshProfile();
        await _fetchProfile();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.tr('Author banner removed', 'Banner Author berhasil dihapus'))),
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
    _tabController = TabController(length: 3, vsync: this);
    final cached = ApiService.getCached(ApiEndpoints.authorProfile(widget.authorId));
    if (cached != null && cached.success && cached.payload is Map) {
      final data = cached.payload as Map;
      _author = data['author'] is Map ? Map<String, dynamic>.from(data['author'] as Map) : null;
      _series = data['series'] is List ? List<dynamic>.from(data['series'] as List) : [];
      _topSupporters = data['top_supporters'] is List ? List<dynamic>.from(data['top_supporters'] as List) : [];
      _isFollowing = data['is_following'] == true;
      _isSelf = data['is_self'] == true;
      if (_author != null) {
        _isLoading = false;
      }
    }
    _fetchProfile();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchProfile() async {
    if (!mounted) return;
    setState(() {
      if (_author == null) _isLoading = true;
      _hasError = false;
    });
    try {
      final res = await ApiService.get(ApiEndpoints.authorProfile(widget.authorId));
      if (res.success && mounted && res.payload is Map) {
        final data = res.payload as Map;
        setState(() {
          _author = data['author'] is Map ? Map<String, dynamic>.from(data['author'] as Map) : _author;
          _series = data['series'] is List ? List<dynamic>.from(data['series'] as List) : [];
          _topSupporters = data['top_supporters'] is List ? List<dynamic>.from(data['top_supporters'] as List) : [];
          _isFollowing = data['is_following'] == true;
          _isSelf = data['is_self'] == true;
          _isLoading = false;
          _hasError = _author == null;
        });
      } else if (mounted) {
        setState(() {
          _isLoading = false;
          if (_author == null) _hasError = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (_author == null) _hasError = true;
        });
      }
    }
  }

  Future<void> _toggleFollow() async {
    if (_author == null) return;
    if (!requireAuthForAction(
      context,
      actionEn: 'follow creators',
      actionId: 'mengikuti kreator',
    )) {
      return;
    }
    final auth = context.read<AuthProvider>();
    if (auth.role != 'reader') {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.strings.tr(
                'Only Reader mode can follow creators.',
                'Hanya mode Reader yang dapat mengikuti kreator.',
              ),
            ),
          ),
        );
      }
      return;
    }
    final was = _isFollowing;
    setState(() => _isFollowing = !was);
    try {
      final res = await ApiService.post(ApiEndpoints.followToggle(widget.authorId), body: {});
      if (res.success && mounted) {
        final data = res.payload;
        setState(() => _isFollowing = data['following'] ?? !was);
        _fetchProfile();
      } else if (mounted) {
        setState(() => _isFollowing = was);
        if (res.message.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(userMessage(res))));
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isFollowing = was);
      }
    }
  }

  void _showTipSheet(BuildContext context) {
    if (!requireAuthForAction(
      context,
      actionEn: 'support creators with coins',
      actionId: 'mendukung kreator dengan koin',
    )) {
      return;
    }
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final myCoins = authProvider.user?['coins'] ?? 0;
    final penName = _author?['pen_name'] ?? 'Author';
    final s = context.strings;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _TipSheet(
        authorId: widget.authorId,
        penName: penName,
        myCoins: myCoins is int ? myCoins : int.tryParse('$myCoins') ?? 0,
        onSuccess: (remaining) {
          // Refresh auth profile so coin balance everywhere updates.
          authProvider.refreshProfile();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  s.tr(
                    'Tip sent! Remaining coins: $remaining',
                    'Tip terkirim! Sisa koin: $remaining',
                  ),
                ),
                backgroundColor: Colors.green[600],
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        },
      ),
    );
  }

  void _showNotifPrefsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const _NotifPrefsSheet(),
    );
  }

  String _formatCount(dynamic count) {
    final n = count is int ? count : int.tryParse(count.toString()) ?? 0;
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }

  Color _tierColor(String? tier) {
    if (tier == 'popular' || tier == 'top') {
      return Colors.blue[500]!;
    }
    switch (tier) {
      case 'bronze':
        return const Color(0xFFCD7F32);
      case 'silver':
        return const Color(0xFFC0C0C0);
      case 'gold':
        return const Color(0xFFFFD700);
      case 'diamond':
        return const Color(0xFFB9F2FF);
      default:
        return Colors.grey[400]!;
    }
  }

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    if (_isLoading) {
      return const LoadingScreen();
    }

    if (_hasError || _author == null) {
      return Scaffold(
        backgroundColor: tokens.background,
        appBar: AppBar(
          backgroundColor: tokens.background,
          surfaceTintColor: Colors.transparent,
          title: Text(s.authorProfileTitle),
        ),
        body: Center(
          child: PopPanel(
            padding: const EdgeInsets.all(24),
            borderRadius: tokens.cardRadius,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 48, color: tokens.textSecondary),
                const SizedBox(height: 12),
                Text(
                  s.tr('Failed to load creator profile', 'Gagal memuat profil author'),
                  style: TextStyle(color: tokens.textPrimary, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                PopButton(
                  label: s.retry,
                  isFullWidth: false,
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  onPressed: _fetchProfile,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final penName = (_author!['pen_name'] ?? _author!['name'] ?? 'Author').toString();
    final bio = (_author!['author_bio'] ?? _author!['bio'] ?? '').toString().trim();
    final rawAvatar = _author!['author_avatar_url'] ?? _author!['avatar_url'];
    final avatarUrl = rawAvatar != null ? ApiService.getImageUrl(rawAvatar) : '';
    final rawBanner = _author!['author_banner_url'] ?? _author!['banner_url'];
    final bannerUrl = rawBanner != null ? ApiService.getImageUrl(rawBanner) : '';
    final tier = _author!['author_tier']?.toString();
    final tierCol = _tierColor(tier);

    final socialLinks = _parseSocialLinks(_author!['author_social_links'] ?? _author!['social_links']);
    final followersCount = parseBannerInt(_author!['followers_count']);
    final seriesCount = parseBannerInt(_author!['series_count']);
    final totalViews = parseBannerInt(_author!['total_views']);
    final isVerified = parseBannerBool(_author!['is_verified']);
    final isAuthorPro = parseBannerBool(_author!['is_author_pro']);
    final canTip = parseBannerBool(_author!['can_tip']);
    final canCustomizeBanner =
        parseBannerBool(_author!['can_customize_banner']) ||
        isAuthorPro ||
        (tier != null && tier.isNotEmpty && tier.toLowerCase() != 'bronze');

    final authProvider = context.watch<AuthProvider>();
    final canEditProfile = _isSelf && (authProvider.user?['role'] == 'author' || authProvider.hasAuthorProfile);
    final canFollowAsReader = !_isSelf && (!authProvider.isLoggedIn || authProvider.role == 'reader');

    void openFollowersList() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              FollowingScreen(userId: _isSelf ? null : widget.authorId, showFollowers: true, subjectName: penName),
        ),
      ).then((_) => _fetchProfile());
    }

    return Scaffold(
      backgroundColor: tokens.background,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          // ═══════════════ HEADER ═══════════════
          SliverAppBar(
            pinned: true,
            backgroundColor: tokens.background,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            iconTheme: IconThemeData(color: tokens.textPrimary),
            title: innerBoxIsScrolled
                ? Text(
                    penName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: tokens.textPrimary,
                    ),
                  )
                : null,
            centerTitle: true,
            actions: [
              if (!_isSelf && authProvider.isLoggedIn)
                IconButton(
                  tooltip: s.tr('Report profile', 'Laporkan profil'),
                  icon: const Icon(Icons.flag_outlined),
                  onPressed: () => ReportDialog.show(context, targetType: 'user', targetId: widget.authorId),
                ),
            ],
          ),

          // ═══════════════ PROFILE INFO (TikTok-Style Backdrop Header) ═══════════════
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TikTokProfileBannerHeader(
                  bannerUrl: bannerUrl,
                  avatarUrl: avatarUrl,
                  displayName: penName,
                  handle: (_author!['username'] ?? '').toString(),
                  avatarRingColor: tier != null && tier.isNotEmpty ? tierCol : tokens.accent,
                  titleTrailing: tier != null && tier.isNotEmpty
                      ? AuthorTierBadge(tier: tier, size: 20)
                      : (isVerified
                            ? Icon(Icons.verified_rounded, size: 20, color: tokens.accent)
                            : null),
                  pills: [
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
                          Icon(Icons.auto_stories_rounded, size: 11.5, color: tokens.accent),
                          const SizedBox(width: 4),
                          Text(
                            s.tr('Creator', 'Kreator'),
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tokens.textPrimary),
                          ),
                        ],
                      ),
                    ),
                    if (tier != null && tier.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                        decoration: BoxDecoration(
                          color: tierCol.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(tokens.controlRadius),
                          border: Border.all(color: tierCol.withValues(alpha: 0.55), width: 1),
                        ),
                        child: Text(
                          '${tier[0].toUpperCase()}${tier.substring(1)} Tier',
                          style: TextStyle(fontSize: 11, color: tierCol, fontWeight: FontWeight.w800),
                        ),
                      ),
                    if (isAuthorPro)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                        decoration: BoxDecoration(
                          color: tokens.accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(tokens.controlRadius),
                          border: Border.all(color: tokens.accent, width: 1),
                        ),
                        child: Text(
                          'PRO',
                          style: TextStyle(fontSize: 10.5, color: tokens.accent, fontWeight: FontWeight.w900),
                        ),
                      ),
                  ],
                  stats: [
                    ProfileHeroStatItem(
                      value: _formatCount(followersCount),
                      label: s.followersTitle,
                      onTap: openFollowersList,
                    ),
                    ProfileHeroStatItem(
                      value: _formatCount(seriesCount),
                      label: s.tr('Series', 'Series'),
                      onTap: () => _tabController.animateTo(0),
                    ),
                    ProfileHeroStatItem(
                      value: _formatCount(totalViews),
                      label: s.tr('Views', 'Tayangan'),
                      accent: true,
                      onTap: () => _tabController.animateTo(2),
                    ),
                  ],
                  isSelf: canEditProfile,
                  canCustomizeBanner: canCustomizeBanner,
                  lockBadgeLabel: 'Silver / Pro',
                  isUploadingBanner: _isUploadingBanner,
                  onEditBannerTap: _quickUploadAuthorBanner,
                  onRemoveBannerTap: _quickDeleteAuthorBanner,
                  onLockedBannerTap: () => showProfileBannerLockSheet(
                    context,
                    isAuthorRole: true,
                    hasExistingBanner: bannerUrl.isNotEmpty,
                    onRemoveExisting: _quickDeleteAuthorBanner,
                    onOpenCta: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AuthorProScreen()),
                    ).then((_) => _fetchProfile()),
                  ),
                ),

                // Bio (clean left-aligned, TikTok style)
                if (bio.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                    child: Text(
                      bio,
                      textAlign: TextAlign.left,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: tokens.textSecondary,
                        height: 1.45,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),

                // Social links
                if (socialLinks.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _buildSocialLinks(socialLinks, theme, tokens),
                  ),
                ],

                const SizedBox(height: 16),

                // Action Bar: Self (Edit + Share + Manage Followers) vs Other (Reader Follow + Tip / Author-Mode Notice)
                if (canEditProfile) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: PopButton(
                                label: s.settingsEditProfile,
                                icon: Icons.edit_rounded,
                                isPrimary: false,
                                height: 44,
                                onPressed: () => _showEditProfileSheet(context, theme, _author),
                              ),
                            ),
                            const SizedBox(width: 10),
                            PopButton(
                              label: s.share,
                              icon: Icons.share_rounded,
                              isPrimary: false,
                              isFullWidth: false,
                              height: 44,
                              padding: const EdgeInsets.symmetric(horizontal: 18),
                              onPressed: () async {
                                final url = ApiConstants.authorProfileShareUrl(widget.authorId);
                                // ignore: deprecated_member_use
                                await Share.share(
                                  s.tr(
                                    'Check out this creator profile on AltVerse!\n$url',
                                    'Lihat profil kreator di AltVerse!\n$url',
                                  ),
                                  subject: s.tr('AltVerse Creator Profile', 'Profil Author AltVerse'),
                                );
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        PopPanel(
                          onTap: openFollowersList,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          borderRadius: tokens.controlRadius,
                          shadowOffset: const Offset(2, 2),
                          backgroundColor: tokens.surface,
                          child: Row(
                            children: [
                              Icon(Icons.people_alt_rounded, size: 19, color: tokens.accent),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  s.tr(
                                    'View & Manage Followers (${_formatCount(followersCount)})',
                                    'Lihat & Kelola Followers (${_formatCount(followersCount)})',
                                  ),
                                  style: TextStyle(
                                    fontFamily: tokens.displayFamily,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                              ),
                              Icon(Icons.chevron_right_rounded, size: 20, color: tokens.textSecondary),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Row(
                        children: [
                          if (canFollowAsReader)
                            Expanded(
                              child: PopButton(
                                label: _isFollowing ? s.followingStatus : s.followAction,
                                icon: _isFollowing ? Icons.check_rounded : Icons.person_add_alt_1_rounded,
                                isPrimary: !_isFollowing,
                                height: 46,
                                onPressed: _toggleFollow,
                              ),
                            )
                          else
                            Expanded(
                              child: PopPanel(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                                borderRadius: tokens.controlRadius,
                                shadowOffset: Offset.zero,
                                backgroundColor: tokens.surfaceAlt,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.info_outline_rounded, size: 15, color: tokens.textSecondary),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        s.tr('Author mode cannot follow', 'Mode Author tidak bisa Follow'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: tokens.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (canTip) ...[
                            const SizedBox(width: 10),
                            PopButton(
                              label: 'Tip',
                              icon: Icons.monetization_on_rounded,
                              isPrimary: false,
                              isFullWidth: false,
                              height: 46,
                              foregroundColor: Colors.amber[800],
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              onPressed: () => _showTipSheet(context),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],

                // ═══════════════════════════════════════
                // SELF-VIEW: Settings section
                // ═══════════════════════════════════════
                if (canEditProfile) ...[
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(s.settingsTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  _buildSettingsTile(
                    icon: Icons.settings_outlined,
                    iconColor: tokens.accent,
                    title: s.tr('Settings, Privacy & Delete Account', 'Pengaturan, Privasi & Hapus Akun'),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
                  ),
                  _buildSettingsTile(
                    icon: Icons.language_rounded,
                    iconColor: tokens.accent,
                    title: s.systemLanguage,
                    subtitle: s.languageName,
                    onTap: () => LanguageSelectorSheet.show(context),
                  ),
                  _buildSettingsTile(
                    icon: Icons.help_outline_rounded,
                    iconColor: tokens.accent,
                    title: s.settingsHelpCenter,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpCenterScreen())),
                  ),
                  _buildSettingsTile(
                    icon: Icons.flag_outlined,
                    iconColor: tokens.accent,
                    title: s.settingsMyReports,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen())),
                  ),
                  _buildSettingsTile(
                    icon: Icons.published_with_changes_rounded,
                    iconColor: Colors.blue[600]!,
                    title: s.switchToReaderMode,
                    subtitle: s.tr('Browse series and earn XP', 'Jelajahi series dan kumpulkan XP'),
                    onTap: () {
                      final authProv = Provider.of<AuthProvider>(context, listen: false);
                      showDialog(
                        context: context,
                        builder: (_) => AlertDialog(
                          title: Text(s.switchToReaderMode),
                          content: Text(
                            s.tr(
                              'Change role to Reader? You can switch back anytime.',
                              'Beralih peran ke Pembaca? Kamu bisa kembali kapan saja.',
                            ),
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(context), child: Text(s.cancel)),
                            FilledButton(
                              onPressed: () async {
                                Navigator.pop(context);
                                final ok = await authProv.switchRole(role: 'reader');
                                if (ok && context.mounted) {
                                  context.go('/home');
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
                              },
                              child: Text(s.tr('Switch Role', 'Ganti Peran')),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  _buildSettingsTile(
                    icon: Icons.palette_outlined,
                    iconColor: Colors.purple[400]!,
                    title: s.settingsThemeColor,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ThemeColorScreen())),
                  ),
                  _buildSettingsTile(
                    icon: Icons.notifications_outlined,
                    iconColor: Colors.blue[700]!,
                    title: s.notificationsTitle,
                    subtitle: s.tr('Manage notification preferences', 'Kelola preferensi notifikasi'),
                    onTap: () => _showNotifPrefsSheet(context),
                  ),
                  _buildSettingsTile(
                    icon: Icons.logout_rounded,
                    iconColor: Colors.red[600]!,
                    title: s.settingsSignOut,
                    onTap: () async {
                      final authProv = Provider.of<AuthProvider>(context, listen: false);
                      await authProv.logout();
                      if (context.mounted) context.go('/login');
                    },
                  ),
                  const SizedBox(height: 16),
                ],

                const SizedBox(height: 8),
              ],
            ), // Column
          ), // SliverToBoxAdapter
          // ═══════════════ TAB BAR ═══════════════
          SliverPersistentHeader(
            pinned: true,
            delegate: _SliverTabBarDelegate(
              TabBar(
                controller: _tabController,
                labelColor: tokens.accent,
                unselectedLabelColor: tokens.textSecondary,
                indicatorColor: tokens.accent,
                indicatorSize: TabBarIndicatorSize.label,
                labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                tabs: [
                  Tab(text: s.tr('Series', 'Series')),
                  Tab(text: s.tr('Top Supporters', 'Pendukung Teratas')),
                  Tab(text: s.tr('About', 'Tentang')),
                ],
              ),
              tokens.background,
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabController,
          children: [_buildSeriesTab(theme), _buildSupportersTab(theme, tokens), _buildAboutTab(theme, tokens)],
        ),
      ),
    );
  }

  // ─── Social Links Row ───
  Widget _buildSocialLinks(Map<String, dynamic> links, ThemeData theme, AppThemeTokens tokens) {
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

    return Wrap(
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
                  style: TextStyle(fontSize: 11.5, color: tokens.textPrimary, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  // ─── Series Tab ───
  Widget _buildSeriesTab(ThemeData theme) {
    final s = context.strings;
    if (_series.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_stories_outlined, size: 48, color: Colors.grey[300]),
              const SizedBox(height: 8),
              Text(s.tr('No series yet', 'Belum ada series'), style: TextStyle(color: Colors.grey[500])),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: _series.length,
      itemBuilder: (context, i) {
        final item = _series[i];
        final coverUrl = ApiService.getImageUrl(item['cover_url']);
        final rawGenre = item['genre'];
        final List<String> genres;
        if (rawGenre is List) {
          genres = rawGenre.map((g) => g.toString()).toList();
        } else if (rawGenre is String && rawGenre.isNotEmpty) {
          genres = rawGenre.split(',').map((g) => g.trim()).toList();
        } else {
          genres = <String>[];
        }
        final epCount = (item['episodes_count'] as num?)?.toInt() ?? 0;

        return SeriesListCard(
          title: item['title'] ?? s.tr('Untitled', 'Tanpa Judul'),
          author: _author!['pen_name'] ?? '',
          coverUrl: coverUrl,
          genres: genres,
          subtitle: s.episodeCountLabel(epCount),
          onTap: () {
            Navigator.push(context, MaterialPageRoute(builder: (_) => SeriesDetailScreen(seriesId: item['id'])));
          },
        );
      },
    );
  }

  // ─── Top Supporters Tab ───
  Widget _buildSupportersTab(ThemeData theme, AppThemeTokens tokens) {
    final s = context.strings;
    if (_topSupporters.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: PopPanel(
            padding: const EdgeInsets.all(24),
            borderRadius: tokens.cardRadius,
            backgroundColor: tokens.surface,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.volunteer_activism_outlined, size: 42, color: tokens.textSecondary),
                const SizedBox(height: 10),
                Text(
                  s.tr('No supporters yet', 'Belum ada supporter'),
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  s.tr(
                    'Coin tips from readers will be displayed on this board.',
                    'Dukungan tip koin dari pembaca akan tampil di papan ini.',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                ),
              ],
            ),
          ),
        ),
      );
    }

    const medalColors = [Color(0xFFFFD700), Color(0xFFC0C0C0), Color(0xFFCD7F32)];

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: _topSupporters.length,
      itemBuilder: (context, i) {
        final sup = _topSupporters[i];
        final user = sup['user'] ?? {};
        final total = sup['total_spend'] ?? 0;
        final sAvatar = ApiService.getImageUrl(user['avatar_url']);
        final supporterId = user['id'] is int ? user['id'] as int : int.tryParse('${user['id']}');
        final isTop3 = i < 3;

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: PopPanel(
            onTap: supporterId == null
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ReaderProfileScreen(userId: supporterId)),
                  ),
            padding: const EdgeInsets.all(14),
            borderRadius: tokens.cardRadius,
            shadowOffset: const Offset(2, 2),
            backgroundColor: isTop3
                ? Color.alphaBlend(medalColors[i].withValues(alpha: 0.14), tokens.surface)
                : tokens.surface,
            borderColor: isTop3 ? medalColors[i] : tokens.border,
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  child: isTop3
                      ? Icon(Icons.emoji_events_rounded, size: 22, color: medalColors[i])
                      : Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: tokens.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                ),
                const SizedBox(width: 12),
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: isTop3 ? medalColors[i] : tokens.border, width: 1.5),
                  ),
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: tokens.surfaceAlt,
                    backgroundImage: sAvatar.isNotEmpty ? CachedNetworkImageProvider(sAvatar, maxWidth: 150) : null,
                    child: sAvatar.isEmpty ? Icon(Icons.person_rounded, size: 20, color: tokens.textSecondary) : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user['pen_name'] ?? user['name'] ?? s.roleReaderTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: tokens.displayFamily,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: tokens.textPrimary,
                        ),
                      ),
                      Text(
                        s.tr('${_formatCount(total)} support coins', '${_formatCount(total)} koin dukungan'),
                        style: TextStyle(fontSize: 12, color: tokens.textSecondary, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.monetization_on_rounded, color: Colors.amber[600], size: 20),
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatJoinedDate(dynamic raw, AppStrings s) {
    if (raw == null) return '';
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return '';
    return s.formatDate(dt);
  }

  // ─── About Tab ───
  Widget _buildAboutTab(ThemeData theme, AppThemeTokens tokens) {
    final s = context.strings;
    final rawBio = (_author!['author_bio'] ?? _author!['bio'] ?? '').toString().trim();
    final tier = (_author!['author_tier'] ?? 'bronze').toString().toLowerCase();
    final tierCol = _tierColor(tier);
    final followers = (_author!['followers_count'] as num?)?.toInt() ?? 0;
    final totalViews = (_author!['total_views'] as num?)?.toInt() ?? 0;
    final joinedStr = _formatJoinedDate(_author!['joined_at'], s);
    final aboutSocialLinks = _parseSocialLinks(_author!['author_social_links'] ?? _author!['social_links']);

    // Next tier milestone aligned with creator tier criteria (Silver: 100 followers + 100 views)
    final String nextTierName;
    final int targetFollowers;
    if (tier == 'bronze' || tier == 'new') {
      nextTierName = 'Silver Tier';
      targetFollowers = 100;
    } else if (tier == 'silver') {
      nextTierName = 'Gold Tier';
      targetFollowers = 500;
    } else if (tier == 'gold') {
      nextTierName = 'Diamond Tier';
      targetFollowers = 2000;
    } else if (tier == 'diamond') {
      nextTierName = 'Popular Tier';
      targetFollowers = 7000;
    } else {
      nextTierName = s.tr('Top Tier', 'Tier Tertinggi');
      targetFollowers = followers > 0 ? followers : 100;
    }
    final progress = targetFollowers > 0 ? (followers / targetFollowers).clamp(0.0, 1.0) : 1.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PopPanel(
            padding: const EdgeInsets.all(16),
            borderRadius: tokens.cardRadius,
            shadowOffset: const Offset(2, 2),
            backgroundColor: tokens.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.tr('About Creator', 'Tentang Kreator'),
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  rawBio.isNotEmpty
                      ? rawBio
                      : s.tr('This creator has not added a bio yet.', 'Kreator ini belum menambahkan bio.'),
                  style: TextStyle(
                    fontSize: 13.5,
                    color: rawBio.isNotEmpty ? tokens.textPrimary : tokens.textSecondary,
                    height: 1.55,
                  ),
                ),
                if (joinedStr.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.calendar_today_rounded, size: 14, color: tokens.textSecondary),
                      const SizedBox(width: 6),
                      Text(
                        s.tr('Joined $joinedStr', 'Bergabung sejak $joinedStr'),
                        style: TextStyle(fontSize: 12, color: tokens.textSecondary, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ],
                if (aboutSocialLinks.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _buildSocialLinks(aboutSocialLinks, Theme.of(context), tokens),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          PopPanel(
            padding: const EdgeInsets.all(16),
            borderRadius: tokens.cardRadius,
            shadowOffset: const Offset(2, 2),
            backgroundColor: tokens.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: tierCol.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tierCol.withValues(alpha: 0.5)),
                      ),
                      child: Icon(Icons.workspace_premium_rounded, color: tierCol, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.tr('Creator Tier Status', 'Status Tier Kreator'),
                            style: TextStyle(fontSize: 12, color: tokens.textSecondary, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${tier[0].toUpperCase()}${tier.substring(1)} Tier',
                            style: TextStyle(
                              fontFamily: tokens.displayFamily,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      nextTierName,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: tokens.accent),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    backgroundColor: tokens.surfaceAlt,
                    valueColor: AlwaysStoppedAnimation<Color>(tokens.accent),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  s.tr(
                    '${_formatCount(followers)} / ${_formatCount(targetFollowers)} Followers • ${_formatCount(totalViews)} total views',
                    '${_formatCount(followers)} / ${_formatCount(targetFollowers)} Pengikut • ${_formatCount(totalViews)} total tayangan',
                  ),
                  style: TextStyle(fontSize: 12, color: tokens.textSecondary, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Settings tile (for self-view) ───
  Widget _buildSettingsTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: iconColor.withAlpha(20), borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: iconColor, size: 24),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
      subtitle: subtitle != null ? Text(subtitle, style: TextStyle(color: Colors.grey[500], fontSize: 12)) : null,
      trailing: const Icon(Icons.chevron_right_rounded, color: Colors.grey),
      onTap: onTap,
    );
  }

  // ══════════════════════════════════════════════════════════
  // EDIT PROFILE BOTTOM SHEET
  // ══════════════════════════════════════════════════════════
  void _showEditProfileSheet(BuildContext ctx, ThemeData theme, Map<String, dynamic>? user) {
    final s = ctx.strings;
    final usernameCtrl = TextEditingController(text: user?['username'] ?? '');
    final penNameCtrl = TextEditingController(text: user?['pen_name'] ?? '');
    final bioCtrl = TextEditingController(text: user?['author_bio'] ?? '');

    final socialLinks = user?['author_social_links'] ?? user?['social_links'];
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

    final avatarUrl = user?['author_avatar_url'] ?? '';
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

              // ── Banner Upload Section (Silver Tier OR Author Pro) ──
              ValueListenableBuilder<bool>(
                valueListenable: isBannerDeleted,
                builder: (context, deleted, _) {
                  return ValueListenableBuilder<File?>(
                    valueListenable: selectedBanner,
                    builder: (context, file, _) {
                      final rawBanner = user?['author_banner_url'] ?? user?['banner_url'];
                      final existingBannerUrl = rawBanner != null ? ApiService.getImageUrl(rawBanner) : '';
                      final isPro = parseBannerBool(user?['is_author_pro']);
                      final tierStr = (user?['author_tier'] ?? '').toString().toLowerCase();
                      final canCustomize =
                          parseBannerBool(user?['can_customize_banner']) ||
                          isPro ||
                          (tierStr.isNotEmpty && tierStr != 'bronze');
                      return ProfileBannerEditorSection(
                        isAuthorRole: true,
                        canCustomizeBanner: canCustomize,
                        existingBannerUrl: existingBannerUrl,
                        selectedFile: file,
                        isDeleted: deleted,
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
                            MaterialPageRoute(builder: (_) => const AuthorProScreen()),
                          ).then((_) => _fetchProfile());
                        },
                      );
                    },
                  );
                },
              ),
              const SizedBox(height: 24),

              _editField(s.usernameLabel, usernameCtrl, hint: s.tr('lowercase, numbers, underscore', 'huruf kecil, angka, underscore')),
              _editField(s.tr('Pen Name', 'Pen Name (Nama Pena Kreator)'), penNameCtrl),
              _editField(s.tr('Creator Bio', 'Bio Kreator'), bioCtrl, maxLines: 3),
              const SizedBox(height: 8),
              Text(
                s.tr('Social Media Links (Creator Profile)', 'Tautan Sosial Media (Profil Author)'),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              const SizedBox(height: 4),
              Text(
                s.tr(
                  'Toggle switches on to display link icons on your Creator profile.',
                  'Aktifkan toggle untuk menampilkan ikon tautan di profil Author-mu.',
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
                                  'profile_role': 'author',
                                  'username': usernameCtrl.text.trim().toLowerCase(),
                                  'pen_name': penNameCtrl.text.trim(),
                                  'author_bio': bioCtrl.text.trim(),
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
                                    ApiEndpoints.profileBannerForRole('author'),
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
                                    fields: const {'profile_role': 'author'},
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
                                  ).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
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
                Switch.adaptive(value: isVisible, onChanged: onVisibilityChanged),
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

// ─── Notification Preferences bottom sheet ───
class _NotifPrefsSheet extends StatefulWidget {
  const _NotifPrefsSheet();

  @override
  State<_NotifPrefsSheet> createState() => _NotifPrefsSheetState();
}

class _NotifPrefsSheetState extends State<_NotifPrefsSheet> {
  bool _isLoading = true;
  bool _isSaving = false;
  Map<String, bool> _prefs = {};

  Map<String, String> _labels(AppStrings s) => {
    'new_episode': s.tr('New episodes from followed creators', 'Episode baru dari author yang diikuti'),
    'new_follower': s.tr('New follower', 'Follower baru'),
    'series_like': s.tr('Series likes', 'Suka pada series'),
    'new_comment': s.tr('New comment', 'Komentar baru'),
    'comment_reply': s.tr('Comment reply', 'Balasan komentar'),
    'tip_received': s.tr('Tip received', 'Tip diterima'),
  };

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final res = await ApiService.get(ApiEndpoints.notificationPreferences);
      if (res.success && mounted) {
        final data = res.payload;
        final map = <String, bool>{};
        if (data is Map) {
          data.forEach((k, v) => map[k.toString()] = v == true);
        }
        setState(() {
          _prefs = map;
          _isLoading = false;
        });
      } else if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      await ApiService.put(ApiEndpoints.notificationPreferences, body: _prefs);
      if (mounted) Navigator.pop(context);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = context.strings;
    final labels = _labels(s);
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 20, 24, MediaQuery.of(context).viewInsets.bottom + 24),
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
          Row(
            children: [
              Icon(Icons.notifications_outlined, color: theme.primaryColor),
              const SizedBox(width: 10),
              Text(s.settingsNotifications, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 16),
          if (_isLoading)
            const Center(child: CircularProgressIndicator())
          else
            ...labels.entries.map(
              (e) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(e.value, style: const TextStyle(fontSize: 14)),
                value: _prefs[e.key] ?? true,
                activeThumbColor: theme.primaryColor,
                onChanged: (v) => setState(() => _prefs[e.key] = v),
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _isSaving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: theme.primaryColor,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(s.save, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Tip bottom sheet ───
class _TipSheet extends StatefulWidget {
  final int authorId;
  final String penName;
  final int myCoins;
  final void Function(int remaining) onSuccess;

  const _TipSheet({required this.authorId, required this.penName, required this.myCoins, required this.onSuccess});

  @override
  State<_TipSheet> createState() => _TipSheetState();
}

class _TipSheetState extends State<_TipSheet> {
  static const _amounts = [10, 50, 100, 500, 1000];
  int _selected = 50;
  final _msgCtrl = TextEditingController();
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    if (widget.myCoins < 50 && widget.myCoins >= 10) {
      _selected = 10;
    } else if (widget.myCoins < 10) {
      _selected = 10;
    }
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final s = context.strings;
    if (_selected > widget.myCoins) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.tr('Insufficient coins', 'Koin tidak cukup')),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    setState(() => _isSending = true);
    try {
      final body = <String, dynamic>{'author_id': widget.authorId, 'amount': _selected};
      if (_msgCtrl.text.trim().isNotEmpty) body['message'] = _msgCtrl.text.trim();

      final res = await ApiService.post(ApiEndpoints.tip, body: body);
      if (!mounted) return;

      if (res.success) {
        final remaining = res.payload?['coins_remaining'] ?? 0;
        Navigator.pop(context);
        widget.onSuccess(remaining is int ? remaining : int.tryParse('$remaining') ?? 0);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(userMessage(res)), backgroundColor: Colors.red));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(e)), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = context.strings;
    final canAfford = _selected <= widget.myCoins;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 20, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 20),

          // Title
          Row(
            children: [
              Icon(Icons.monetization_on_rounded, color: Colors.orange[600], size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  s.tr('Send Tip to ${widget.penName}', 'Kirim Tip ke ${widget.penName}'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            s.tr('Your coin balance: ${widget.myCoins} coins', 'Saldo koin kamu: ${widget.myCoins} koin'),
            style: TextStyle(fontSize: 13, color: Colors.grey[500]),
          ),
          if (!canAfford) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      s.tr(
                        'Your coin balance is not enough for this amount.',
                        'Saldo koinmu belum mencukupi untuk nominal ini.',
                      ),
                      style: const TextStyle(fontSize: 12, color: Colors.red, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const WalletScreen()),
                      );
                    },
                    child: Text(s.walletTopUpTab),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),

          // Amount selector
          Text(
            s.tr('Choose coin amount', 'Pilih jumlah koin'),
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: theme.textTheme.bodyLarge?.color),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _amounts.map((amt) {
              final selected = _selected == amt;
              final affordable = amt <= widget.myCoins;
              return GestureDetector(
                onTap: affordable ? () => setState(() => _selected = amt) : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.orange[600]
                        : affordable
                        ? theme.cardColor
                        : Colors.grey.withAlpha(40),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected
                          ? Colors.orange[600]!
                          : affordable
                          ? Colors.grey.withAlpha(60)
                          : Colors.transparent,
                      width: selected ? 2 : 1,
                    ),
                    boxShadow: selected
                        ? [BoxShadow(color: Colors.orange.withAlpha(60), blurRadius: 8, offset: const Offset(0, 3))]
                        : [],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.monetization_on_rounded,
                        size: 16,
                        color: selected
                            ? Colors.white
                            : affordable
                            ? Colors.orange[600]
                            : Colors.grey[400],
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$amt',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: selected
                              ? Colors.white
                              : affordable
                              ? theme.textTheme.bodyLarge?.color
                              : Colors.grey[400],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // Optional message
          TextField(
            controller: _msgCtrl,
            maxLines: 2,
            maxLength: 150,
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              labelText: s.tr('Message (optional)', 'Pesan (opsional)'),
              hintText: s.tr('Write a message for ${widget.penName}...', 'Tulis pesan untuk ${widget.penName}...'),
              filled: true,
              fillColor: theme.cardColor,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              counterStyle: TextStyle(fontSize: 11, color: Colors.grey[400]),
            ),
          ),
          const SizedBox(height: 16),

          // Send button
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isSending || !canAfford ? null : _send,
              icon: _isSending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: Text(
                _isSending
                    ? s.tr('Sending...', 'Mengirim...')
                    : canAfford
                    ? s.tr('Send $_selected Coins', 'Kirim $_selected Koin')
                    : s.tr('Insufficient Coins', 'Koin Tidak Cukup'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: canAfford ? Colors.orange[600] : Colors.grey[400],
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Tab bar delegate for sticky tabs ───
class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  final Color backgroundColor;

  _SliverTabBarDelegate(this.tabBar, this.backgroundColor);

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(color: backgroundColor, child: tabBar);
  }

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  bool shouldRebuild(covariant _SliverTabBarDelegate oldDelegate) {
    return tabBar != oldDelegate.tabBar || backgroundColor != oldDelegate.backgroundColor;
  }
}
