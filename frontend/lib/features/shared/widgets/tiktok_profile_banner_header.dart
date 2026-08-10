import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';

/// Compact TikTok-style inline stat item shown inside the lower banner hero.
class ProfileHeroStatItem {
  final String value;
  final String label;
  final VoidCallback? onTap;
  final bool accent;

  const ProfileHeroStatItem({
    required this.value,
    required this.label,
    this.onTap,
    this.accent = false,
  });
}

/// Safe bool parser for dynamic JSON values (bool / int / string).
bool parseBannerBool(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final lower = value.trim().toLowerCase();
    return lower == 'true' || lower == '1';
  }
  return false;
}

/// Safe int parser for dynamic JSON values.
int parseBannerInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

/// Sanitizes a public handle so blank strings, placeholders, or display names
/// containing whitespace are never rendered as `@Display Name`.
String cleanProfileHandle(dynamic raw) {
  final cleaned = (raw ?? '').toString().trim().replaceFirst(RegExp(r'^@+'), '');
  if (cleaned.isEmpty ||
      cleaned.contains(RegExp(r'\s')) ||
      cleaned.toLowerCase() == 'user') {
    return '';
  }
  return cleaned;
}

/// Immersive TikTok-style profile header where the full-bleed banner artwork
/// spans behind the top controls, left identity + stats, and right circular
/// avatar, dissolving seamlessly into [tokens.background] in both Dark and
/// Light themes.
class TikTokProfileBannerHeader extends StatelessWidget {
  final String bannerUrl;
  final String avatarUrl;
  final String displayName;
  final String handle;
  final Color? avatarRingColor;
  final Widget? titleTrailing;
  final List<Widget> pills;
  final List<ProfileHeroStatItem> stats;
  final Widget? avatarBottomOverlay;
  final bool isSelf;
  final bool canCustomizeBanner;
  final String lockBadgeLabel;
  final bool isUploadingBanner;
  final VoidCallback? onEditBannerTap;
  final VoidCallback? onLockedBannerTap;
  final VoidCallback? onRemoveBannerTap;

  const TikTokProfileBannerHeader({
    super.key,
    required this.bannerUrl,
    required this.avatarUrl,
    required this.displayName,
    this.handle = '',
    this.avatarRingColor,
    this.titleTrailing,
    this.pills = const [],
    this.stats = const [],
    this.avatarBottomOverlay,
    this.isSelf = false,
    this.canCustomizeBanner = false,
    this.lockBadgeLabel = '',
    this.isUploadingBanner = false,
    this.onEditBannerTap,
    this.onLockedBannerTap,
    this.onRemoveBannerTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    final hasBanner = bannerUrl.trim().isNotEmpty;
    final cleanHandle = cleanProfileHandle(handle);
    final bg = tokens.background;

    Widget ambientFallback() {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              tokens.accent.withValues(alpha: tokens.isDark ? 0.34 : 0.24),
              tokens.surfaceAlt,
              bg,
            ],
            stops: const [0.0, 0.55, 1.0],
          ),
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: Stack(
        children: [
          // 1. Full-bleed artwork backdrop spanning entire hero zone
          Positioned.fill(
            child: hasBanner
                ? CachedNetworkImage(
                    imageUrl: bannerUrl,
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                    placeholder: (_, _) => ambientFallback(),
                    errorWidget: (_, _, _) => ambientFallback(),
                  )
                : ambientFallback(),
          ),

          // 2. Top subtle vignette for frosted action pills
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 76,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: hasBanner ? 0.44 : 0.12),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 3. Seamless 5-stop bottom gradient dissolve into page background
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: hasBanner
                        ? const [0.0, 0.26, 0.54, 0.78, 1.0]
                        : const [0.0, 0.5, 1.0],
                    colors: hasBanner
                        ? [
                            Colors.transparent,
                            bg.withValues(alpha: 0.12),
                            bg.withValues(alpha: 0.62),
                            bg.withValues(alpha: 0.92),
                            bg,
                          ]
                        : [
                            Colors.transparent,
                            bg.withValues(alpha: 0.45),
                            bg,
                          ],
                  ),
                ),
              ),
            ),
          ),

          // 4. Foreground controls + TikTok asymmetric identity row
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top-right banner action pills for self
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (isSelf && canCustomizeBanner && onEditBannerTap != null)
                      _FrostedBannerPill(
                        icon: isUploadingBanner
                            ? Icons.hourglass_top_rounded
                            : Icons.add_photo_alternate_outlined,
                        label: hasBanner
                            ? s.tr('Edit Banner', 'Ganti Banner')
                            : s.tr('Add Banner', 'Tambah Banner'),
                        onTap: isUploadingBanner ? null : onEditBannerTap,
                      ),
                    if (isSelf && !canCustomizeBanner && onLockedBannerTap != null)
                      _FrostedBannerPill(
                        icon: Icons.lock_outline_rounded,
                        iconColor: const Color(0xFFFBBF24),
                        label: lockBadgeLabel.isNotEmpty
                            ? 'Banner • $lockBadgeLabel'
                            : s.tr('Banner Locked', 'Banner Terkunci'),
                        onTap: onLockedBannerTap,
                      ),
                    if (isSelf && hasBanner && onRemoveBannerTap != null) ...[
                      const SizedBox(width: 8),
                      _FrostedIconPill(
                        icon: Icons.delete_outline_rounded,
                        tooltip: s.tr('Remove Banner', 'Hapus Banner'),
                        onTap: isUploadingBanner ? null : onRemoveBannerTap,
                      ),
                    ],
                  ],
                ),

                // Vertical artwork breathing room so uploaded cover photo shines
                const SizedBox(height: 68),

                // TikTok Asymmetric Row: Left Identity + Pills + Inline Stats, Right Circular Avatar
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  displayName,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: tokens.displayFamily,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.4,
                                    height: 1.15,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                              ),
                              if (titleTrailing != null) ...[
                                const SizedBox(width: 6),
                                titleTrailing!,
                              ],
                            ],
                          ),
                          if (cleanHandle.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              '@$cleanHandle',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                          if (pills.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: pills,
                            ),
                          ],
                          if (stats.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 18,
                              runSpacing: 8,
                              children: stats.map((st) {
                                final content = Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      st.value,
                                      style: TextStyle(
                                        fontFamily: tokens.displayFamily,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: st.accent
                                            ? tokens.accent
                                            : tokens.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      st.label,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                  ],
                                );
                                if (st.onTap == null) return content;
                                return InkWell(
                                  onTap: st.onTap,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 2),
                                    child: content,
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    // Right circular avatar anchor
                    Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 88,
                          height: 88,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: tokens.surface,
                            border: Border.all(
                              color: avatarRingColor ?? tokens.accent,
                              width: 2.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: tokens.isDark ? 0.45 : 0.16,
                                ),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: CircleAvatar(
                            radius: 40,
                            backgroundColor: tokens.surfaceAlt,
                            backgroundImage: avatarUrl.trim().isNotEmpty
                                ? CachedNetworkImageProvider(
                                    avatarUrl,
                                    maxWidth: 300,
                                  )
                                : null,
                            child: avatarUrl.trim().isEmpty
                                ? Icon(
                                    Icons.person_rounded,
                                    size: 40,
                                    color: tokens.textSecondary,
                                  )
                                : null,
                          ),
                        ),
                        if (avatarBottomOverlay != null)
                          Positioned(
                            bottom: -6,
                            child: avatarBottomOverlay!,
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FrostedBannerPill extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String label;
  final VoidCallback? onTap;

  const _FrostedBannerPill({
    required this.icon,
    this.iconColor,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.48),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.2),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: iconColor ?? Colors.white),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FrostedIconPill extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  const _FrostedIconPill({
    required this.icon,
    required this.tooltip,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.48),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
            child: Icon(icon, size: 15, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// Reusable banner editor panel for Edit Profile sheets (supports both Author
/// and Reader roles with clean preview, upload, remove, and locked progress UI).
class ProfileBannerEditorSection extends StatelessWidget {
  final bool isAuthorRole;
  final bool canCustomizeBanner;
  final String existingBannerUrl;
  final File? selectedFile;
  final bool isDeleted;
  final int readerLevel;
  final int readerMinLevel;
  final ValueChanged<File> onFilePicked;
  final VoidCallback onDeletePressed;
  final VoidCallback? onOpenUnlockCta;

  const ProfileBannerEditorSection({
    super.key,
    required this.isAuthorRole,
    required this.canCustomizeBanner,
    required this.existingBannerUrl,
    required this.selectedFile,
    required this.isDeleted,
    this.readerLevel = 1,
    this.readerMinLevel = 5,
    required this.onFilePicked,
    required this.onDeletePressed,
    this.onOpenUnlockCta,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final tokens = AppTheme.tokensOf(context);
    final hasExisting = existingBannerUrl.trim().isNotEmpty && !isDeleted;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                isAuthorRole
                    ? s.tr('Creator Profile Banner', 'Banner Profil Kreator')
                    : s.tr('Reader Profile Banner', 'Banner Profil Pembaca'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
            if (!canCustomizeBanner)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.amber.withValues(alpha: 0.45)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline_rounded, size: 12, color: Colors.amber),
                    const SizedBox(width: 4),
                    Text(
                      isAuthorRole ? 'Silver / Pro' : 'Lv.$readerMinLevel+',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.amber,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          isAuthorRole
              ? s.tr(
                  'Shown behind your Creator header (separate from Reader banner).',
                  'Tampil di belakang header Kreator (terpisah dari banner Reader).',
                )
              : s.tr(
                  'Shown behind your Reader header (separate from Creator banner).',
                  'Tampil di belakang header Reader (terpisah dari banner Kreator).',
                ),
          style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
        ),
        const SizedBox(height: 10),
        if (canCustomizeBanner) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              height: 124,
              width: double.infinity,
              decoration: BoxDecoration(
                color: tokens.surfaceAlt,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: tokens.border.withValues(alpha: 0.45)),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (selectedFile != null)
                    Image.file(selectedFile!, fit: BoxFit.cover)
                  else if (hasExisting)
                    CachedNetworkImage(
                      imageUrl: existingBannerUrl,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => Center(
                        child: Icon(Icons.broken_image_outlined, color: tokens.textSecondary),
                      ),
                    )
                  else
                    Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_photo_alternate_outlined, size: 34, color: tokens.textSecondary),
                          const SizedBox(height: 6),
                          Text(
                            s.tr('No banner uploaded yet', 'Belum ada banner'),
                            style: TextStyle(color: tokens.textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  if (selectedFile != null || hasExisting)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 46,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              tokens.surface.withValues(alpha: 0.85),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final pickedFile = await ImagePicker().pickImage(
                      source: ImageSource.gallery,
                      imageQuality: 85,
                    );
                    if (pickedFile != null) {
                      onFilePicked(File(pickedFile.path));
                    }
                  },
                  icon: const Icon(Icons.upload_outlined, size: 18),
                  label: Text(
                    (selectedFile != null || hasExisting)
                        ? s.tr('Change Banner', 'Ganti Banner')
                        : s.tr('Select Banner', 'Pilih Banner'),
                  ),
                ),
              ),
              if (selectedFile != null || hasExisting) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: onDeletePressed,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text(s.delete),
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            s.tr('Recommended: 1200x480px (JPG/PNG/WebP)', 'Rekomendasi: 1200x480px (JPG/PNG/WebP)'),
            style: TextStyle(fontSize: 11, color: tokens.textSecondary),
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tokens.surfaceAlt,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tokens.border.withValues(alpha: 0.55)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 20, color: tokens.accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isAuthorRole
                                ? s.tr(
                                    'Requires Silver Tier or Author Pro',
                                    'Butuh Tier Silver atau Author Pro',
                                  )
                                : s.tr(
                                    'Unlocks at Reader Level $readerMinLevel',
                                    'Terbuka di Reader Level $readerMinLevel',
                                  ),
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isAuthorRole
                                ? s.tr(
                                    'Reach Silver Tier (100 followers + 5 published episodes) or activate Author Pro to customize your creator banner.',
                                    'Capai Tier Silver (100 pengikut + 5 episode terbit) atau aktifkan Author Pro untuk memasang banner kreator.',
                                  )
                                : s.tr(
                                    'Your current level is Lv.$readerLevel. Earn XP by reading episodes and completing missions.',
                                    'Level kamu saat ini Lv.$readerLevel. Kumpulkan XP dengan membaca episode dan menyelesaikan misi.',
                                  ),
                            style: TextStyle(fontSize: 12, color: tokens.textSecondary, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (!isAuthorRole) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: (readerLevel / readerMinLevel).clamp(0.08, 1.0),
                      minHeight: 7,
                      backgroundColor: tokens.surface,
                      valueColor: AlwaysStoppedAnimation<Color>(tokens.accent),
                    ),
                  ),
                ],
                if (onOpenUnlockCta != null || hasExisting) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (onOpenUnlockCta != null)
                        FilledButton.tonalIcon(
                          onPressed: onOpenUnlockCta,
                          icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                          label: Text(
                            isAuthorRole
                                ? s.tr('View Author Pro', 'Lihat Author Pro')
                                : s.tr('Open Missions', 'Buka Misi'),
                          ),
                        ),
                      if (hasExisting)
                        OutlinedButton.icon(
                          onPressed: onDeletePressed,
                          icon: const Icon(Icons.delete_outline_rounded, size: 16),
                          label: Text(s.tr('Remove Existing', 'Hapus Banner Lama')),
                          style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Shows a compact bottom sheet explaining why banner customization is locked.
Future<void> showProfileBannerLockSheet(
  BuildContext context, {
  required bool isAuthorRole,
  int readerLevel = 1,
  int readerMinLevel = 5,
  bool hasExistingBanner = false,
  VoidCallback? onOpenCta,
  VoidCallback? onRemoveExisting,
}) {
  final s = AppStrings.of(context);
  final tokens = AppTheme.tokensOf(context);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: tokens.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.border.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: tokens.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.lock_outline_rounded, color: tokens.accent, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isAuthorRole
                        ? s.tr('Author Banner Locked', 'Banner Author Terkunci')
                        : s.tr('Reader Banner Locked', 'Banner Reader Terkunci'),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              isAuthorRole
                  ? s.tr(
                      'Customize your Author backdrop banner by reaching Silver Tier (100 followers + 5 published episodes) OR activating an Author Pro subscription.',
                      'Pasang banner profil Author dengan mencapai Tier Silver (100 pengikut + 5 episode terbit) ATAU mengaktifkan langganan Author Pro.',
                    )
                  : s.tr(
                      'Reader profile banner unlocks at Level $readerMinLevel (Active Reader). Your current level is Lv.$readerLevel. Earn XP by reading episodes and completing missions.',
                      'Banner profil Reader terbuka mulai Level $readerMinLevel (Pembaca Aktif). Level kamu saat ini Lv.$readerLevel. Kumpulkan XP dengan membaca episode dan menyelesaikan misi.',
                    ),
              style: TextStyle(
                fontSize: 13,
                color: tokens.textSecondary,
                height: 1.5,
              ),
            ),
            if (!isAuthorRole) ...[
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    s.tr('Level Progress', 'Progres Level'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                  Text(
                    'Lv.$readerLevel / Lv.$readerMinLevel',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: tokens.accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: (readerLevel / readerMinLevel).clamp(0.08, 1.0),
                  minHeight: 8,
                  backgroundColor: tokens.surfaceAlt,
                  valueColor: AlwaysStoppedAnimation<Color>(tokens.accent),
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                if (hasExistingBanner && onRemoveExisting != null) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        onRemoveExisting();
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: Text(s.delete),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                if (onOpenCta != null)
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        onOpenCta();
                      },
                      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: Text(
                        isAuthorRole
                            ? s.tr('Open Author Pro', 'Buka Author Pro')
                            : s.tr('Earn XP & Missions', 'Kumpulkan XP'),
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
