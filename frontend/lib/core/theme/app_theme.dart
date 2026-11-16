import 'package:flutter/material.dart';

/// Tiga arah visual yang bisa dipilih reader dari Pengaturan.
enum AppThemePreset {
  inkPaper(
    label: 'Ink & Paper',
    tagline: 'Klasik & sastra',
    description: 'Kertas buku krem tua, aksen terakota, judul serif. Terasa seperti membaca novel cetak.',
    nativeBrightness: Brightness.light,
    icon: Icons.menu_book_rounded,
  ),
  midnightInk(
    label: 'Obsidian Espresso',
    tagline: 'Gelap hangat & sinematik',
    description: 'Hitam arang kopi pekat tanpa bias warna ungu, fokus penuh ke cerita dan artwork.',
    nativeBrightness: Brightness.dark,
    icon: Icons.dark_mode_rounded,
  ),
  popPanel(
    label: 'Beige Pop Editorial',
    tagline: 'Hangat, tegas & Gen-Z friendly',
    description: 'Palet Linen Cream (#FAF0E6), Warm Bisque (#FFF0DB), dan Latte (#D9B99B) dengan garis Neo-Brutalist proporsional.',
    nativeBrightness: Brightness.light,
    icon: Icons.auto_awesome_rounded,
  );

  final String label;
  final String tagline;
  final String description;
  final Brightness nativeBrightness;
  final IconData icon;

  const AppThemePreset({
    required this.label,
    required this.tagline,
    required this.description,
    required this.nativeBrightness,
    required this.icon,
  });

  static AppThemePreset fromStorage(String? value) {
    for (final preset in AppThemePreset.values) {
      if (preset.name == value) return preset;
    }
    return AppThemePreset.popPanel;
  }
}

/// Token desain yang ikut terbawa ThemeData dan bisa dibaca layar mana pun.
@immutable
class AppThemeTokens extends ThemeExtension<AppThemeTokens> {
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Color accent;
  final Color accentSecondary;
  final Color danger;
  final Color readerBackground;
  final Color chromeBackground;
  final Color chromeForeground;
  final String displayFamily;
  final FontWeight displayWeight;
  final double displayTracking;
  final double cardRadius;
  final double controlRadius;
  final double borderWidth;
  final bool hardShadow;
  final double progressThickness;

  const AppThemeTokens({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.accent,
    required this.accentSecondary,
    required this.danger,
    required this.readerBackground,
    required this.chromeBackground,
    required this.chromeForeground,
    required this.displayFamily,
    required this.displayWeight,
    required this.displayTracking,
    required this.cardRadius,
    required this.controlRadius,
    required this.borderWidth,
    required this.hardShadow,
    required this.progressThickness,
  });

  String get displayFontFamily => displayFamily;
  double get buttonRadius => controlRadius;
  double get inputRadius => controlRadius;
  Color get surfaceSecondary => surfaceAlt;
  String get fontFamily => AppTheme.bodyFontFamily;
  bool get isDark => background.computeLuminance() < 0.5;

  @override
  AppThemeTokens copyWith({
    Color? background,
    Color? surface,
    Color? surfaceAlt,
    Color? textPrimary,
    Color? textSecondary,
    Color? border,
    Color? accent,
    Color? accentSecondary,
    Color? danger,
    Color? readerBackground,
    Color? chromeBackground,
    Color? chromeForeground,
    String? displayFamily,
    FontWeight? displayWeight,
    double? displayTracking,
    double? cardRadius,
    double? controlRadius,
    double? borderWidth,
    bool? hardShadow,
    double? progressThickness,
  }) {
    return AppThemeTokens(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      border: border ?? this.border,
      accent: accent ?? this.accent,
      accentSecondary: accentSecondary ?? this.accentSecondary,
      danger: danger ?? this.danger,
      readerBackground: readerBackground ?? this.readerBackground,
      chromeBackground: chromeBackground ?? this.chromeBackground,
      chromeForeground: chromeForeground ?? this.chromeForeground,
      displayFamily: displayFamily ?? this.displayFamily,
      displayWeight: displayWeight ?? this.displayWeight,
      displayTracking: displayTracking ?? this.displayTracking,
      cardRadius: cardRadius ?? this.cardRadius,
      controlRadius: controlRadius ?? this.controlRadius,
      borderWidth: borderWidth ?? this.borderWidth,
      hardShadow: hardShadow ?? this.hardShadow,
      progressThickness: progressThickness ?? this.progressThickness,
    );
  }

  @override
  AppThemeTokens lerp(ThemeExtension<AppThemeTokens>? other, double t) {
    if (other is! AppThemeTokens) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppThemeTokens(
      background: mix(background, other.background),
      surface: mix(surface, other.surface),
      surfaceAlt: mix(surfaceAlt, other.surfaceAlt),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      border: mix(border, other.border),
      accent: mix(accent, other.accent),
      accentSecondary: mix(accentSecondary, other.accentSecondary),
      danger: mix(danger, other.danger),
      readerBackground: mix(readerBackground, other.readerBackground),
      chromeBackground: mix(chromeBackground, other.chromeBackground),
      chromeForeground: mix(chromeForeground, other.chromeForeground),
      displayFamily: t < 0.5 ? displayFamily : other.displayFamily,
      displayWeight: t < 0.5 ? displayWeight : other.displayWeight,
      displayTracking: _lerpDouble(displayTracking, other.displayTracking, t),
      cardRadius: _lerpDouble(cardRadius, other.cardRadius, t),
      controlRadius: _lerpDouble(controlRadius, other.controlRadius, t),
      borderWidth: _lerpDouble(borderWidth, other.borderWidth, t),
      hardShadow: t < 0.5 ? hardShadow : other.hardShadow,
      progressThickness: _lerpDouble(progressThickness, other.progressThickness, t),
    );
  }

  static double _lerpDouble(double a, double b, double t) => a + (b - a) * t;
}

class AppTheme {
  /// Satu keluarga sans untuk seluruh UI, supaya hierarki tetap konsisten
  /// di ketiga preset. Display face berbeda per tema.
  static const String bodyFontFamily = 'PlusJakartaSans';

  // ─── Memoisasi tema ───
  //
  // `main.dart` menyusun ThemeData light + dark pada SETIAP rebuild root
  // (MyApp dibungkus Consumer<AuthProvider>), dan layar reader/home memanggil
  // tokensFor tiap build. Hasilnya deterministik terhadap
  // (preset, brightness, accent), jadi objeknya dihitung sekali lalu dipakai
  // ulang. ThemeData yang identik membuat InheritedTheme tidak merambat ke
  // seluruh tree, dan token tidak dialokasikan ulang per frame.
  //
  // Tidak ada perubahan preset mana yang dipakai: kuncinya persis input yang
  // sama, jadi keluarannya selalu setara dengan kalkulasi ulang.
  static final Map<String, ThemeData> _themeMemo = <String, ThemeData>{};
  static final Map<String, AppThemeTokens> _tokensMemo = <String, AppThemeTokens>{};

  /// Plafon memo. 3 preset x 2 brightness sudah cuma 6; ruang ekstra dipakai
  /// untuk accent kustom dari pemilih warna. Kalau terlampaui cache direset
  /// (tema tetap dihitung normal, hanya kehilangan cache).
  static const int _memoCapacity = 24;

  static String _memoKey(AppThemePreset preset, Brightness brightness, Color? accent) =>
      '${preset.name}.${brightness.name}.${accent == null ? 'sig' : accent.toARGB32()}';

  static void _rememberMemo(Map<String, Object> memo) {
    if (memo.length > _memoCapacity) memo.clear();
  }

  // ─── Palette lama (tetap dipertahankan untuk kompatibilitas) ───
  static const Color primaryColor = Color(0xFF1A1A1A);
  static const Color secondaryColor = Color(0xFF6B6B6B);
  static const Color accentColor = Color(0xFF2196F3);
  static const Color backgroundColor = Color(0xFFFAFAFA);
  static const Color surfaceColor = Color(0xFFFFFFFF);
  static const Color errorColor = Color(0xFFE53935);
  static const Color successColor = Color(0xFF43A047);
  static const Color textPrimary = Color(0xFF1A1A1A);
  static const Color textSecondary = Color(0xFF6B6B6B);
  static const Color dividerColor = Color(0xFFE0E0E0);

  static const Color darkBackground = Color(0xFF121212);
  static const Color darkSurface = Color(0xFF1E1E1E);
  static const Color darkTextPrimary = Color(0xFFFFFFFF);
  static const Color darkTextSecondary = Color(0xFFB0B0B0);

  // ─── Preset accent untuk pemilih warna ───
  static const List<Map<String, dynamic>> presetColors = [
    {'name': 'Latte Beige', 'color': Color(0xFFD9B99B)},
    {'name': 'Caramel Roast', 'color': Color(0xFF9E673B)},
    {'name': 'Terracotta', 'color': Color(0xFFC2410C)},
    {'name': 'Amber', 'color': Color(0xFFF59E0B)},
    {'name': 'Green', 'color': Color(0xFF22C55E)},
    {'name': 'Teal', 'color': Color(0xFF14B8A6)},
    {'name': 'Blue', 'color': Color(0xFF3B82F6)},
    {'name': 'Pink', 'color': Color(0xFFEC4899)},
    {'name': 'Red', 'color': Color(0xFFEF4444)},
    {'name': 'Purple', 'color': Color(0xFF8B5CF6)},
  ];

  static const Color _defaultPrimary = Color(0xFF9E673B);

  // ─── Color helpers ───

  static Color getColorFromHex(String? hex) {
    if (hex == null || hex.isEmpty) return _defaultPrimary;
    try {
      final clean = hex.replaceFirst('#', '');
      if (clean.length != 6) return _defaultPrimary;
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      return _defaultPrimary;
    }
  }

  static String colorToHex(Color color) {
    return '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
  }

  static Color onColor(Color color) {
    return color.computeLuminance() > 0.55 ? const Color(0xFF1D1611) : Colors.white;
  }

  // ─── Accent bawaan tiap preset ───

  static Color signatureAccent(AppThemePreset preset, Brightness brightness) {
    switch (preset) {
      case AppThemePreset.inkPaper:
        return brightness == Brightness.light ? const Color(0xFFB45309) : const Color(0xFFD99B66);
      case AppThemePreset.midnightInk:
        return brightness == Brightness.light ? const Color(0xFF8C5830) : const Color(0xFFC68B59);
      case AppThemePreset.popPanel:
        return brightness == Brightness.light ? const Color(0xFF9E673B) : const Color(0xFFB87E4F);
    }
  }

  // ─── Token sets ───

  static const _inkPaperLight = AppThemeTokens(
    background: Color(0xFFFAF0E6),
    surface: Color(0xFFFFF8EE),
    surfaceAlt: Color(0xFFEED9C4),
    textPrimary: Color(0xFF1B1712),
    textSecondary: Color(0xFF685B4E),
    border: Color(0xFFD8C6AC),
    accent: Color(0xFFB45309),
    accentSecondary: Color(0xFFD9B99B),
    danger: Color(0xFFB91C1C),
    readerBackground: Color(0xFFFAF0E6),
    chromeBackground: Color(0xFFFFF0DB),
    chromeForeground: Color(0xFF1B1712),
    displayFamily: 'Fraunces',
    displayWeight: FontWeight.w700,
    displayTracking: -0.3,
    cardRadius: 10,
    controlRadius: 8,
    borderWidth: 1,
    hardShadow: false,
    progressThickness: 2,
  );

  static const _inkPaperDark = AppThemeTokens(
    background: Color(0xFF14110D),
    surface: Color(0xFF1E1913),
    surfaceAlt: Color(0xFF2A231B),
    textPrimary: Color(0xFFFAF0E6),
    textSecondary: Color(0xFFB8AC9A),
    border: Color(0xFF3B3328),
    accent: Color(0xFFD99B66),
    accentSecondary: Color(0xFFD9B99B),
    danger: Color(0xFFF87171),
    readerBackground: Color(0xFF0F0C08),
    chromeBackground: Color(0xFF14110D),
    chromeForeground: Color(0xFFFAF0E6),
    displayFamily: 'Fraunces',
    displayWeight: FontWeight.w700,
    displayTracking: -0.3,
    cardRadius: 10,
    controlRadius: 8,
    borderWidth: 1,
    hardShadow: false,
    progressThickness: 2,
  );

  static const _midnightInkLight = AppThemeTokens(
    background: Color(0xFFFAF0E6),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFEED9C4),
    textPrimary: Color(0xFF181411),
    textSecondary: Color(0xFF665A50),
    border: Color(0xFFD5C3AA),
    accent: Color(0xFF8C5830),
    accentSecondary: Color(0xFFD9B99B),
    danger: Color(0xFFDC2626),
    readerBackground: Color(0xFFFAF0E6),
    chromeBackground: Color(0xFFFFF0DB),
    chromeForeground: Color(0xFF181411),
    displayFamily: 'SpaceGrotesk',
    displayWeight: FontWeight.w700,
    displayTracking: -0.9,
    cardRadius: 12,
    controlRadius: 8,
    borderWidth: 1.5,
    hardShadow: false,
    progressThickness: 2,
  );

  static const _midnightInkDark = AppThemeTokens(
    background: Color(0xFF0E0C0A),
    surface: Color(0xFF171411),
    surfaceAlt: Color(0xFF221D19),
    textPrimary: Color(0xFFFAF0E6),
    textSecondary: Color(0xFFB5A695),
    border: Color(0xFF362D25),
    accent: Color(0xFFC68B59),
    accentSecondary: Color(0xFFD9B99B),
    danger: Color(0xFFF87171),
    readerBackground: Color(0xFF0B0908),
    chromeBackground: Color(0xFF171411),
    chromeForeground: Color(0xFFFAF0E6),
    displayFamily: 'SpaceGrotesk',
    displayWeight: FontWeight.w700,
    displayTracking: -0.9,
    cardRadius: 12,
    controlRadius: 8,
    borderWidth: 1.5,
    hardShadow: false,
    progressThickness: 2,
  );

  static const _popPanelLight = AppThemeTokens(
    background: Color(0xFFFAF0E6),
    surface: Color(0xFFFFF0DB),
    surfaceAlt: Color(0xFFEED9C4),
    textPrimary: Color(0xFF1D1611),
    textSecondary: Color(0xFF6B5A4C),
    border: Color(0xFFC9B699),
    accent: Color(0xFF9E673B),
    accentSecondary: Color(0xFFD9B99B),
    danger: Color(0xFFB91C1C),
    readerBackground: Color(0xFFFAF0E6),
    chromeBackground: Color(0xFFFFF0DB),
    chromeForeground: Color(0xFF1D1611),
    displayFamily: 'BricolageGrotesque',
    displayWeight: FontWeight.w800,
    displayTracking: -0.5,
    cardRadius: 12,
    controlRadius: 8,
    borderWidth: 1.5,
    hardShadow: true,
    progressThickness: 3,
  );

  static const _popPanelDark = AppThemeTokens(
    background: Color(0xFF13100D),
    surface: Color(0xFF1C1713),
    surfaceAlt: Color(0xFF27201B),
    textPrimary: Color(0xFFFAF0E6),
    textSecondary: Color(0xFFC2B29F),
    border: Color(0xFF3D3229),
    accent: Color(0xFFB87E4F),
    accentSecondary: Color(0xFFD9B99B),
    danger: Color(0xFFF87171),
    readerBackground: Color(0xFF100D0B),
    chromeBackground: Color(0xFF1C1713),
    chromeForeground: Color(0xFFFAF0E6),
    displayFamily: 'BricolageGrotesque',
    displayWeight: FontWeight.w800,
    displayTracking: -0.5,
    cardRadius: 12,
    controlRadius: 8,
    borderWidth: 1.5,
    hardShadow: true,
    progressThickness: 3,
  );

  static AppThemeTokens tokensFor({
    required AppThemePreset preset,
    required Brightness brightness,
    Color? accent,
  }) {
    final key = _memoKey(preset, brightness, accent);
    final cached = _tokensMemo[key];
    if (cached != null) return cached;
    final tokens = _computeTokens(
      preset: preset,
      brightness: brightness,
      accent: accent,
    );
    _rememberMemo(_tokensMemo);
    _tokensMemo[key] = tokens;
    return tokens;
  }

  /// Perhitungan asli token per (preset, brightness) + override accent.
  static AppThemeTokens _computeTokens({
    required AppThemePreset preset,
    required Brightness brightness,
    Color? accent,
  }) {
    final base = switch (preset) {
      AppThemePreset.inkPaper =>
        brightness == Brightness.light ? _inkPaperLight : _inkPaperDark,
      AppThemePreset.midnightInk =>
        brightness == Brightness.light ? _midnightInkLight : _midnightInkDark,
      AppThemePreset.popPanel =>
        brightness == Brightness.light ? _popPanelLight : _popPanelDark,
    };
    if (accent == null || accent == base.accent) return base;
    return base.copyWith(accent: accent);
  }

  static AppThemeTokens tokensOf(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppThemeTokens>() ??
        tokensFor(
          preset: AppThemePreset.popPanel,
          brightness: theme.brightness,
        );
  }

  /// Gaya teks judul/display memakai font bundel (assets/fonts) milik preset aktif.
  /// Tidak ada pengambilan font lewat jaringan, jadi aman saat offline.
  static TextStyle fontDisplay(
    BuildContext context, {
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    final tokens = tokensOf(context);
    return TextStyle(
      fontFamily: tokens.displayFamily,
      fontSize: fontSize,
      fontWeight: fontWeight ?? tokens.displayWeight,
      color: color ?? tokens.textPrimary,
      letterSpacing: letterSpacing ?? tokens.displayTracking,
      height: height,
    );
  }

  /// Gaya teks isi memakai font bundel [bodyFontFamily].
  static TextStyle fontBody(
    BuildContext context, {
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    final tokens = tokensOf(context);
    return TextStyle(
      fontFamily: bodyFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? tokens.textPrimary,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  // ─── ThemeData builder ───

  static ThemeData buildTheme({
    required AppThemePreset preset,
    required Brightness brightness,
    Color? accent,
  }) {
    final key = _memoKey(preset, brightness, accent);
    final cached = _themeMemo[key];
    if (cached != null) return cached;
    final theme = _createTheme(
      preset: preset,
      brightness: brightness,
      accent: accent,
    );
    _rememberMemo(_themeMemo);
    _themeMemo[key] = theme;
    return theme;
  }

  /// Konstruksi ThemeData yang sebenarnya (dipanggil sekali per kombinasi
  /// preset/brightness/accent thanks ke memo di [buildTheme]).
  static ThemeData _createTheme({
    required AppThemePreset preset,
    required Brightness brightness,
    Color? accent,
  }) {
    final tokens = tokensFor(preset: preset, brightness: brightness, accent: accent);
    final onAccent = onColor(tokens.accent);
    final isLight = brightness == Brightness.light;
    final appBarBackground = tokens.background;

    final scheme = ColorScheme(
      brightness: brightness,
      primary: tokens.accent,
      onPrimary: onAccent,
      primaryContainer: tokens.accent.withValues(alpha: 0.16),
      onPrimaryContainer: tokens.textPrimary,
      secondary: tokens.accentSecondary,
      onSecondary: onColor(tokens.accentSecondary),
      secondaryContainer: tokens.accentSecondary.withValues(alpha: 0.16),
      onSecondaryContainer: tokens.textPrimary,
      tertiary: tokens.accentSecondary,
      onTertiary: onColor(tokens.accentSecondary),
      error: tokens.danger,
      onError: Colors.white,
      surface: tokens.surface,
      onSurface: tokens.textPrimary,
      surfaceContainerHighest: tokens.surfaceAlt,
      onSurfaceVariant: tokens.textSecondary,
      outline: tokens.border,
      outlineVariant: tokens.border.withValues(alpha: 0.55),
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: isLight ? const Color(0xFF1B1712) : const Color(0xFFF5EEE1),
      onInverseSurface: isLight ? const Color(0xFFF5EEE1) : const Color(0xFF1B1712),
      inversePrimary: tokens.accent,
    );

    TextStyle applyDisplay(TextStyle base) =>
        base.copyWith(fontFamily: tokens.displayFamily);

    TextStyle applyBody(TextStyle base) =>
        base.copyWith(fontFamily: bodyFontFamily);

    TextStyle display(double size, {double trackingScale = 1}) => applyDisplay(
          TextStyle(
            fontSize: size,
            fontWeight: tokens.displayWeight,
            color: tokens.textPrimary,
            letterSpacing: tokens.displayTracking * (size / 28) * trackingScale,
            height: tokens.displayFamily == 'Fraunces' ? 1.16 : 1.1,
          ),
        );

    final textTheme = TextTheme(
      displayLarge: display(34),
      displayMedium: display(28),
      displaySmall: display(24, trackingScale: 0.85),
      headlineMedium: display(20, trackingScale: 0.7),
      headlineSmall: display(18, trackingScale: 0.6),
      titleLarge: applyDisplay(
        TextStyle(
          fontSize: 18,
          fontWeight: tokens.displayWeight,
          color: tokens.textPrimary,
          letterSpacing: tokens.displayTracking * 0.45,
        ),
      ),
      titleMedium: applyBody(
        TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: tokens.textPrimary,
        ),
      ),
      titleSmall: applyBody(
        TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
      ),
      bodyLarge: applyBody(
        TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w400,
          color: tokens.textPrimary,
          height: 1.5,
        ),
      ),
      bodyMedium: applyBody(
        TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: tokens.textPrimary,
          height: 1.5,
        ),
      ),
      bodySmall: applyBody(
        TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          color: tokens.textSecondary,
          height: 1.45,
        ),
      ),
      labelLarge: applyBody(
        TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: tokens.textPrimary,
          letterSpacing: 0.2,
        ),
      ),
      labelMedium: applyBody(
        TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: tokens.textSecondary,
        ),
      ),
      labelSmall: applyBody(
        TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: tokens.textSecondary,
          letterSpacing: 0.2,
        ),
      ),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: bodyFontFamily,
      brightness: brightness,
      primaryColor: tokens.accent,
      scaffoldBackgroundColor: tokens.background,
      canvasColor: tokens.background,
      colorScheme: scheme,
      textTheme: textTheme,
      extensions: [tokens],
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: appBarBackground,
        surfaceTintColor: Colors.transparent,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: tokens.displayFontFamily,
          color: tokens.textPrimary,
          fontSize: 20,
          fontWeight: tokens.displayWeight,
          letterSpacing: tokens.displayTracking * 0.7,
        ),
        iconTheme: IconThemeData(color: tokens.textPrimary),
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        surfaceTintColor: Colors.transparent,
        elevation: tokens.hardShadow ? 4 : 0,
        shadowColor: tokens.hardShadow ? Colors.black : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.cardRadius),
          side: BorderSide(color: tokens.border, width: tokens.borderWidth),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.cardRadius),
          side: BorderSide(color: tokens.border, width: tokens.borderWidth),
        ),
        titleTextStyle: textTheme.headlineSmall,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: tokens.border,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(tokens.cardRadius + 6),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(
          fontFamily: bodyFontFamily,
          color: scheme.onInverseSurface,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surface,
        hintStyle: TextStyle(
          fontFamily: bodyFontFamily,
          color: tokens.textSecondary.withValues(alpha: 0.8),
          fontSize: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(color: tokens.accent, width: tokens.borderWidth + 1),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(color: tokens.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(color: tokens.danger, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: tokens.accent,
          foregroundColor: onAccent,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.controlRadius),
          ),
          textStyle: const TextStyle(
            fontFamily: bodyFontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: tokens.accent,
          foregroundColor: onAccent,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.controlRadius),
          ),
          textStyle: const TextStyle(
            fontFamily: bodyFontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: tokens.accent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: const TextStyle(
            fontFamily: bodyFontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: tokens.textPrimary,
          side: BorderSide(color: tokens.border, width: tokens.borderWidth),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.controlRadius),
          ),
          textStyle: const TextStyle(
            fontFamily: bodyFontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: tokens.surfaceAlt,
        selectedColor: tokens.accent.withValues(alpha: 0.18),
        side: BorderSide(color: tokens.border, width: tokens.borderWidth),
        labelStyle: TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      iconTheme: IconThemeData(color: tokens.textPrimary),
      dividerTheme: DividerThemeData(
        color: tokens.border.withValues(alpha: 0.8),
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: tokens.accent.withValues(alpha: 0.16),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: bodyFontFamily,
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: states.contains(WidgetState.selected) ? tokens.accent : tokens.textSecondary,
            letterSpacing: 0.1,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected) ? tokens.accent : tokens.textSecondary,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: tokens.surface,
        indicatorColor: tokens.accent.withValues(alpha: 0.16),
        selectedIconTheme: IconThemeData(color: tokens.accent),
        unselectedIconTheme: IconThemeData(color: tokens.textSecondary),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: tokens.accent,
        unselectedLabelColor: tokens.textSecondary,
        indicatorColor: tokens.accent,
        dividerColor: tokens.border,
        labelStyle: const TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: const TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: tokens.accent,
        linearTrackColor: tokens.surfaceAlt,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? onAccent : tokens.textSecondary,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? tokens.accent : tokens.surfaceAlt,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? tokens.accent : tokens.border,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: tokens.textPrimary,
        textColor: tokens.textPrimary,
        subtitleTextStyle: TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 12,
          color: tokens.textSecondary,
          height: 1.35,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: tokens.accent,
        foregroundColor: onAccent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius + 4),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: TextStyle(
          fontFamily: bodyFontFamily,
          color: scheme.onInverseSurface,
          fontSize: 12,
        ),
      ),
    );
  }

  // ─── Static themes (backward compat) ───

  static ThemeData lightTheme = buildTheme(
    preset: AppThemePreset.midnightInk,
    brightness: Brightness.light,
  );
  static ThemeData darkTheme = buildTheme(
    preset: AppThemePreset.midnightInk,
    brightness: Brightness.dark,
  );

  static ThemeData buildLightTheme(Color primary) => buildTheme(
        preset: AppThemePreset.midnightInk,
        brightness: Brightness.light,
        accent: primary,
      );

  static ThemeData buildDarkTheme(Color primary) => buildTheme(
        preset: AppThemePreset.midnightInk,
        brightness: Brightness.dark,
        accent: primary,
      );
}
