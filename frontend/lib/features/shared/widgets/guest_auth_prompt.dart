import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../reader/screens/design_theme_screen.dart';
import 'language_selector_sheet.dart';

/// Returns `true` when the user is signed in and may continue the action.
/// When the user is browsing as a guest, opens a bilingual sign-in prompt
/// sheet and returns `false`.
bool requireAuthForAction(
  BuildContext context, {
  String? actionEn,
  String? actionId,
}) {
  final auth = context.read<AuthProvider>();
  if (auth.isLoggedIn) return true;
  showGuestAuthSheet(context, actionEn: actionEn, actionId: actionId);
  return false;
}

/// Modal bottom sheet prompting a guest user to sign in or create an account
/// before using interactive features (like, follow, bookmark, comment, tip).
Future<void> showGuestAuthSheet(
  BuildContext context, {
  String? actionEn,
  String? actionId,
}) {
  final descEn = actionEn != null && actionEn.isNotEmpty
      ? 'Sign in to $actionEn and unlock all reader features.'
      : 'Sign in to like, follow creators, save bookmarks, comment, and sync your reading progress.';
  final descId = actionId != null && actionId.isNotEmpty
      ? 'Masuk untuk $actionId dan membuka semua fitur pembaca.'
      : 'Masuk untuk menyukai cerita, mengikuti kreator, menyimpan bookmark, berkomentar, dan menyinkronkan progres baca.';

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetCtx) {
      final tokens = AppTheme.tokensOf(sheetCtx);
      final s = sheetCtx.strings;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: PopPanel(
            color: tokens.surface,
            borderRadius: tokens.cardRadius + 4,
            shadowOffset: const Offset(0, 4),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: tokens.border.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: tokens.accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(tokens.controlRadius),
                        border: Border.all(
                          color: tokens.border,
                          width: tokens.borderWidth,
                        ),
                      ),
                      child: Icon(
                        Icons.lock_open_rounded,
                        color: tokens.accent,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.tr('Sign in required', 'Perlu masuk akun'),
                            style: TextStyle(
                              fontFamily: tokens.displayFamily,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.tr('Guest browsing mode', 'Mode baca tamu'),
                            style: TextStyle(
                              fontFamily: AppTheme.bodyFontFamily,
                              fontSize: 12,
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  s.tr(descEn, descId),
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFontFamily,
                    fontSize: 13.5,
                    height: 1.45,
                    color: tokens.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(sheetCtx).pop();
                    context.push('/login');
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tokens.accent,
                    foregroundColor: AppTheme.onColor(tokens.accent),
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                    ),
                  ),
                  child: Text(
                    s.signInButton,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () {
                    Navigator.of(sheetCtx).pop();
                    context.push('/register');
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: tokens.textPrimary,
                    side: BorderSide(color: tokens.border, width: 1.2),
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                    ),
                  ),
                  child: Text(
                    s.tr('Create Account', 'Buat Akun'),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.of(sheetCtx).pop(),
                  child: Text(
                    s.tr('Continue browsing as guest', 'Lanjut baca sebagai tamu'),
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 13,
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Tab-level view shown in Library or Profile when browsing in Guest Mode.
class GuestGateView extends StatelessWidget {
  final IconData icon;
  final String titleEn;
  final String titleId;
  final String subtitleEn;
  final String subtitleId;
  final bool showGuestSettings;

  const GuestGateView({
    super.key,
    required this.icon,
    required this.titleEn,
    required this.titleId,
    required this.subtitleEn,
    required this.subtitleId,
    this.showGuestSettings = false,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showGuestSettings)
                const Align(
                  alignment: Alignment.centerRight,
                  child: LanguagePillButton(),
                ),
              const SizedBox(height: 16),
              PopPanel(
                color: tokens.surface,
                borderRadius: tokens.cardRadius + 4,
                shadowOffset: const Offset(0, 4),
                padding: const EdgeInsets.all(22),
                child: Column(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: tokens.accent.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: tokens.border,
                          width: tokens.borderWidth,
                        ),
                      ),
                      child: Icon(icon, size: 30, color: tokens.accent),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      s.tr(titleEn, titleId),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.tr(subtitleEn, subtitleId),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFontFamily,
                        fontSize: 13.5,
                        height: 1.45,
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => context.push('/login'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: tokens.accent,
                          foregroundColor: AppTheme.onColor(tokens.accent),
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(tokens.controlRadius),
                          ),
                        ),
                        child: Text(
                          s.signInButton,
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => context.push('/register'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: tokens.textPrimary,
                          side: BorderSide(color: tokens.border, width: 1.2),
                          minimumSize: const Size.fromHeight(44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(tokens.controlRadius),
                          ),
                        ),
                        child: Text(
                          s.tr('Create Account', 'Buat Akun'),
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (showGuestSettings) ...[
                const SizedBox(height: 16),
                PopPanel(
                  color: tokens.surface,
                  borderRadius: tokens.cardRadius,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Column(
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.language_rounded, color: tokens.accent),
                        title: Text(
                          s.tr('Language', 'Bahasa'),
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: tokens.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          context.watch<AuthProvider>().languageCode == 'id'
                              ? 'Bahasa Indonesia'
                              : 'English',
                          style: TextStyle(
                            fontSize: 12,
                            color: tokens.textSecondary,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: tokens.textSecondary,
                        ),
                        onTap: () => LanguageSelectorSheet.show(context),
                      ),
                      Divider(height: 1, color: tokens.border.withValues(alpha: 0.2)),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.palette_outlined, color: tokens.accent),
                        title: Text(
                          s.tr('Appearance & Theme', 'Tampilan & Tema'),
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: tokens.textPrimary,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: tokens.textSecondary,
                        ),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const DesignThemeScreen(),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
