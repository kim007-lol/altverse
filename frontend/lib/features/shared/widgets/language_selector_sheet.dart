import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';

/// Compact EN | ID pill button for Auth headers and top bars.
class LanguagePillButton extends StatelessWidget {
  const LanguagePillButton({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final currentCode = context.localeCode;
    final isId = currentCode == 'id';

    return Semantics(
      button: true,
      label: context.strings.systemLanguage,
      child: InkWell(
        onTap: () {
          try {
            final auth = Provider.of<AuthProvider>(context, listen: false);
            auth.setLanguage(isId ? 'en' : 'id');
          } catch (_) {
            LanguageSelectorSheet.show(context);
          }
        },
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(color: tokens.border, width: tokens.borderWidth),
            boxShadow: tokens.hardShadow
                ? [
                    BoxShadow(
                      color: tokens.border,
                      offset: const Offset(2, 2),
                      blurRadius: 0,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.language_rounded,
                size: 15,
                color: tokens.textPrimary,
              ),
              const SizedBox(width: 6),
              Text(
                'EN',
                style: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontSize: 11.5,
                  fontWeight: !isId ? FontWeight.w800 : FontWeight.w600,
                  color: !isId ? tokens.accent : tokens.textSecondary,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  '|',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
              Text(
                'ID',
                style: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontSize: 11.5,
                  fontWeight: isId ? FontWeight.w800 : FontWeight.w600,
                  color: isId ? tokens.accent : tokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal bottom sheet to choose between English ('en') and Bahasa Indonesia ('id').
class LanguageSelectorSheet extends StatelessWidget {
  const LanguageSelectorSheet({super.key});

  static Future<void> show(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.cardRadius + 8),
        ),
        side: BorderSide(color: tokens.border, width: tokens.borderWidth),
      ),
      builder: (_) => const LanguageSelectorSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    final currentCode = context.localeCode;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: tokens.accentSecondary,
                    borderRadius: BorderRadius.circular(tokens.controlRadius - 4),
                    border: Border.all(
                      color: tokens.border,
                      width: tokens.borderWidth,
                    ),
                  ),
                  child: Icon(
                    Icons.translate_rounded,
                    size: 18,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.chooseLanguageTitle,
                        style: TextStyle(
                          fontFamily: tokens.displayFamily,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        s.chooseLanguageSubtitle,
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
            const SizedBox(height: 18),
            _LanguageOptionTile(
              code: 'en',
              badge: 'EN',
              title: s.englishLanguageName,
              subtitle: s.tr('Default primary display language', 'Bahasa tampilan utama default'),
              selected: currentCode != 'id',
              onTap: () => _selectLanguage(context, 'en'),
            ),
            const SizedBox(height: 10),
            _LanguageOptionTile(
              code: 'id',
              badge: 'ID',
              title: s.indonesianLanguageName,
              subtitle: s.tr('Switch interface to Indonesian', 'Gunakan antarmuka Bahasa Indonesia'),
              selected: currentCode == 'id',
              onTap: () => _selectLanguage(context, 'id'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _selectLanguage(BuildContext context, String code) async {
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      await auth.setLanguage(code);
    } catch (_) {}
    if (context.mounted) {
      Navigator.of(context).pop();
    }
  }
}

class _LanguageOptionTile extends StatelessWidget {
  final String code;
  final String badge;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _LanguageOptionTile({
    required this.code,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    return PopPanel(
      onTap: onTap,
      color: selected ? tokens.accent.withValues(alpha: 0.14) : tokens.surfaceAlt,
      borderRadius: tokens.cardRadius,
      shadowOffset: const Offset(2, 2),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? tokens.accent : tokens.surface,
              borderRadius: BorderRadius.circular(tokens.controlRadius - 2),
              border: Border.all(
                color: tokens.border,
                width: tokens.borderWidth,
              ),
            ),
            child: Text(
              badge,
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: selected
                    ? AppTheme.onColor(tokens.accent)
                    : tokens.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFontFamily,
                    fontSize: 12,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            selected
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            color: selected ? tokens.accent : tokens.textSecondary,
            size: 22,
          ),
        ],
      ),
    );
  }
}
