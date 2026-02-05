import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import 'theme_color_screen.dart';

/// Pemilih arah visual reader: Ink & Paper, Midnight Ink, Pop Panel.
class DesignThemeScreen extends StatelessWidget {
  const DesignThemeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final tokens = AppTheme.tokensOf(context);
    final theme = Theme.of(context);
    final s = context.strings;
    final current = auth.designPreset;

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        title: Text(s.settingsDesignTheme),
        backgroundColor: tokens.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Text(
            s.tr(
              'Choose your reading room atmosphere. All themes support both light and dark modes.',
              'Pilih suasana ruang baca. Semua tema tetap mendukung mode terang & gelap.',
            ),
            style: TextStyle(fontSize: 13, height: 1.5, color: tokens.textSecondary),
          ),
          const SizedBox(height: 16),
          for (final preset in AppThemePreset.values) ...[
            _ThemePreviewCard(
              preset: preset,
              selected: preset == current,
              onTap: () async {
                await context.read<AuthProvider>().applyDesignPreset(preset);
                if (!context.mounted) return;
                final msg = AppStrings.current.tr(
                  '${preset.label} theme applied',
                  'Tema ${preset.label} diterapkan',
                );
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(content: Text(msg)),
                  );
              },
            ),
            const SizedBox(height: 14),
          ],
          const SizedBox(height: 4),
          Text(
            s.tr('MODE', 'MODE'),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          _ModeSelector(auth: auth),
          const SizedBox(height: 22),
          Text(
            s.tr('ACCENT', 'AKSEN'),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          _AccentTile(auth: auth),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, size: 16, color: tokens.textSecondary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.tr(
                    'Theme settings are saved on this device. Accent color can be customized separately without changing the theme.',
                    'Tema disimpan di perangkat ini. Warna aksen dapat diubah terpisah tanpa mengganti tema.',
                  ),
                  style: TextStyle(fontSize: 12, height: 1.45, color: tokens.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            s.tr(
              'Active theme: ${current.label} • ${auth.isDarkMode ? 'Dark' : 'Light'} • ${AppTheme.colorToHex(auth.primaryColor)}',
              'Tema aktif: ${current.label} • ${auth.isDarkMode ? 'Gelap' : 'Terang'} • ${AppTheme.colorToHex(auth.primaryColor)}',
            ),
            style: theme.textTheme.bodySmall?.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _ThemePreviewCard extends StatelessWidget {
  const _ThemePreviewCard({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  static String _fontPairing(AppThemePreset preset) => switch (preset) {
        AppThemePreset.inkPaper => 'Fraunces · Plus Jakarta Sans',
        AppThemePreset.midnightInk => 'Space Grotesk · Plus Jakarta Sans',
        AppThemePreset.popPanel => 'Bricolage · Plus Jakarta Sans',
      };

  static String _presetTagline(AppThemePreset preset, AppStrings s) => switch (preset) {
        AppThemePreset.inkPaper => s.tr('Classic & literary', preset.tagline),
        AppThemePreset.midnightInk => s.tr('Warm dark & cinematic', preset.tagline),
        AppThemePreset.popPanel => s.tr('Warm, bold & editorial', preset.tagline),
      };

  static String _presetDescription(AppThemePreset preset, AppStrings s) => switch (preset) {
        AppThemePreset.inkPaper => s.tr(
            'Warm cream book paper, terracotta accents, serif headings. Feels like reading a printed novel.',
            preset.description,
          ),
        AppThemePreset.midnightInk => s.tr(
            'Deep espresso charcoal without purple tint, keeping full focus on stories and artwork.',
            preset.description,
          ),
        AppThemePreset.popPanel => s.tr(
            'Linen Cream (#FAF0E6), Warm Bisque (#FFF0DB), and Latte (#D9B99B) palette with crisp Neo-Brutalist lines.',
            preset.description,
          ),
      };

  final AppThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final t = AppTheme.tokensFor(
      preset: preset,
      brightness: preset.nativeBrightness,
      accent: AppTheme.signatureAccent(preset, preset.nativeBrightness),
    );
    final borderRadius = BorderRadius.circular(t.cardRadius);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: borderRadius,
            border: Border.all(
              color: selected ? t.accent : t.border,
              width: selected ? t.borderWidth + 1.5 : t.borderWidth,
            ),
            boxShadow: t.hardShadow
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      offset: const Offset(4, 4),
                      blurRadius: 0,
                    ),
                  ]
                : null,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MiniReader(tokens: t, preset: preset),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          preset.icon,
                          size: 16,
                          color: t.accent,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            preset.label,
                            style: TextStyle(
                              fontFamily: t.displayFontFamily,
                              fontSize: 16,
                              fontWeight: t.displayWeight,
                              color: t.textPrimary,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        Icon(
                          selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                          size: 18,
                          color: selected ? t.accent : t.border,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _presetTagline(preset, s),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: t.accent,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _presetDescription(preset, s),
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.4,
                        color: t.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _fontPairing(preset),
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                        color: t.textSecondary.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _Swatch(color: t.accent),
                        const SizedBox(width: 6),
                        _Swatch(color: t.accentSecondary),
                        const SizedBox(width: 10),
                        Text(
                          'Aa',
                          style: TextStyle(
                            fontFamily: t.displayFontFamily,
                            fontSize: 16,
                            fontWeight: t.displayWeight,
                            color: t.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Aa',
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            color: t.textSecondary,
                          ),
                        ),
                        const Spacer(),
                        if (selected)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: t.accent,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              s.tr('Active', 'Aktif'),
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                                color: AppTheme.onColor(t.accent),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniReader extends StatelessWidget {
  const _MiniReader({required this.tokens, required this.preset});

  final AppThemeTokens tokens;
  final AppThemePreset preset;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    return Container(
      width: 92,
      height: 132,
      decoration: BoxDecoration(
        color: t.readerBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.border, width: t.borderWidth.clamp(1, 2).toDouble()),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
            child: Row(
              children: [
                Icon(Icons.arrow_back_ios_new_rounded, size: 7, color: t.chromeForeground),
                const SizedBox(width: 3),
                Expanded(
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: t.chromeForeground.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  width: 12,
                  height: 6,
                  decoration: BoxDecoration(
                    color: t.chromeForeground.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(7, 0, 7, 5),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(t.borderWidth > 1 ? 3 : 5),
                  border: Border.all(color: t.border, width: t.borderWidth.clamp(1, 2).toDouble()),
                ),
                child: Column(
                  children: [
                    _panel(t, flex: 3),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        _panel(t, flex: 2),
                        const SizedBox(width: 3),
                        _panel(t, flex: 3),
                      ],
                    ),
                    const SizedBox(height: 3),
                    _panel(t, flex: 2),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(7, 0, 7, 7),
            child: Row(
              children: [
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(color: t.accent, shape: BoxShape.circle),
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: Container(
                      height: t.progressThickness.clamp(2, 5).toDouble(),
                      color: t.surfaceAlt,
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: preset == AppThemePreset.popPanel ? 0.62 : 0.45,
                        child: Container(color: t.accent),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.mode_comment_outlined, size: 7, color: t.chromeForeground),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _panel(AppThemeTokens t, {required int flex}) {
    return Expanded(
      flex: flex,
      child: Container(
        decoration: BoxDecoration(
          color: t.surfaceAlt,
          borderRadius: BorderRadius.circular(2),
          border: Border.all(
            color: t.border.withValues(alpha: 0.65),
            width: t.borderWidth.clamp(1, 2).toDouble(),
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.black.withValues(alpha: 0.12)),
      ),
    );
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({required this.auth});

  final AuthProvider auth;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    return Row(
      children: [
        Expanded(
          child: _ModeOption(
            label: s.tr('Light', 'Terang'),
            icon: Icons.light_mode_rounded,
            selected: !auth.isDarkMode,
            tokens: tokens,
            onTap: () {
              auth.setThemeMode(ThemeMode.light);
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ModeOption(
            label: s.tr('Dark', 'Gelap'),
            icon: Icons.dark_mode_rounded,
            selected: auth.isDarkMode,
            tokens: tokens,
            onTap: () {
              auth.setThemeMode(ThemeMode.dark);
            },
          ),
        ),
      ],
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.tokens,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final AppThemeTokens tokens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: selected ? tokens.accent.withValues(alpha: 0.14) : tokens.surface,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: selected ? tokens.accent : tokens.border,
              width: selected ? tokens.borderWidth + 1 : tokens.borderWidth,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: selected ? tokens.accent : tokens.textSecondary),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? tokens.textPrimary : tokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccentTile extends StatelessWidget {
  const _AccentTile({required this.auth});

  final AuthProvider auth;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ThemeColorScreen()),
        ),
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(color: tokens.border, width: tokens.borderWidth),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: auth.primaryColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.black.withValues(alpha: 0.12)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.settingsThemeColor,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.tr(
                        '${AppTheme.colorToHex(auth.primaryColor)} • custom',
                        '${AppTheme.colorToHex(auth.primaryColor)} • kustom',
                      ),
                      style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: tokens.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
