import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Kontainer panel adaptif yang mengikuti [AppThemeTokens].
///
/// Pada preset Pop Panel (default):
///   - Menampilkan border tinta tegas (2px) dan hard shadow pekat offset (4, 4).
/// Pada preset Ink & Paper atau Midnight Ink:
///   - Otomatis beradaptasi menjadi border halus (1px) dan bayangan lembut / flat,
///     sehingga tampilan multi-tema tetap harmonis tanpa glitch.
class PopPanel extends StatelessWidget {
  final Widget child;
  final Color? color;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? shadowColor;
  final double? borderWidth;
  final double? borderRadius;
  final Offset? shadowOffset;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Clip clipBehavior;
  final bool enableShadow;

  const PopPanel({
    super.key,
    required this.child,
    this.color,
    this.backgroundColor,
    this.borderColor,
    this.shadowColor,
    this.borderWidth,
    this.borderRadius,
    this.shadowOffset,
    this.padding,
    this.margin,
    this.onTap,
    this.clipBehavior = Clip.none,
    this.enableShadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final radius = borderRadius ?? tokens.cardRadius;
    final bWidth = borderWidth ?? tokens.borderWidth;
    final bColor = borderColor ?? tokens.border;
    final bg = backgroundColor ?? color ?? tokens.surface;

    List<BoxShadow>? shadows;
    if (enableShadow) {
      if (tokens.hardShadow) {
        shadows = [
          BoxShadow(
            color: shadowColor ?? tokens.border,
            offset: shadowOffset ?? const Offset(4, 4),
            blurRadius: 0,
          ),
        ];
      } else {
        shadows = [
          BoxShadow(
            color: tokens.isDark
                ? Colors.black.withAlpha(50)
                : const Color(0x0C000000),
            offset: const Offset(0, 2),
            blurRadius: 8,
          ),
        ];
      }
    }

    final decoration = BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: bColor, width: bWidth),
      boxShadow: shadows,
    );

    Widget content = Container(
      margin: margin,
      padding: padding,
      decoration: decoration,
      clipBehavior: clipBehavior,
      child: child,
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: content,
      );
    }

    return content;
  }
}

/// Tombol interaktif dengan tactile press animation.
///
/// Saat ditekan pada Pop Panel:
///   - Tombol bergeser (translate) masuk ke dalam bayangan (2, 2)
///     seperti menekan tombol fisik nyata!
/// Pada tema lain (Ink & Paper / Midnight Ink):
///   - Menyesuaikan animasi opacity & scale yang mulus.
class PopButton extends StatefulWidget {
  final Widget? child;
  final String? text;
  final String? label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;
  final double? height;
  final double? width;
  final double? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double? fontSize;
  final bool isLoading;
  final bool isFullWidth;
  final bool isPrimary;

  const PopButton({
    super.key,
    this.child,
    this.text,
    this.label,
    this.icon,
    this.onPressed,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
    this.height = 48,
    this.width,
    this.borderRadius,
    this.padding,
    this.fontSize,
    this.isLoading = false,
    this.isFullWidth = true,
    this.isPrimary = true,
  });

  @override
  State<PopButton> createState() => _PopButtonState();
}

class _PopButtonState extends State<PopButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final isEnabled = widget.onPressed != null && !widget.isLoading;

    final defaultBg = widget.isPrimary ? tokens.accent : tokens.surface;
    final defaultFg = widget.isPrimary ? AppTheme.onColor(defaultBg) : tokens.textPrimary;
    final bg = widget.backgroundColor ?? defaultBg;
    final fg = widget.foregroundColor ?? (widget.isPrimary ? AppTheme.onColor(bg) : defaultFg);
    final bool useHardShadow = tokens.hardShadow && isEnabled;
    final bColor = widget.borderColor ?? (useHardShadow ? tokens.border : (widget.isPrimary ? bg : tokens.border));
    final radius = widget.borderRadius ?? tokens.controlRadius;

    final double offsetVal = _isPressed ? 1.5 : 3.5;

    final shadows = useHardShadow
        ? [
            BoxShadow(
              color: tokens.border,
              offset: Offset(offsetVal, offsetVal),
              blurRadius: 0,
            ),
          ]
        : (!tokens.hardShadow && isEnabled
            ? [
                BoxShadow(
                  color: widget.isPrimary
                      ? bg.withAlpha(60)
                      : (tokens.isDark ? Colors.black.withAlpha(40) : const Color(0x0A000000)),
                  offset: const Offset(0, 2),
                  blurRadius: 6,
                ),
              ]
            : null);

    final displayText = widget.text ?? widget.label;

    Widget inner;
    if (widget.isLoading) {
      inner = SizedBox(
        height: 20,
        width: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          valueColor: AlwaysStoppedAnimation<Color>(fg),
        ),
      );
    } else if (widget.child != null) {
      inner = widget.child!;
    } else {
      inner = Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.icon != null) ...[
            Icon(widget.icon, size: 20, color: fg),
            const SizedBox(width: 8),
          ],
          if (displayText != null)
            Flexible(
              child: Text(
                displayText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTheme.fontDisplay(
                  context,
                  fontSize: widget.fontSize ?? 15,
                  fontWeight: FontWeight.w800,
                  color: fg,
                  letterSpacing: -0.2,
                ),
              ),
            ),
        ],
      );
    }

    final double transformOffset = (_isPressed && useHardShadow) ? 2.0 : 0.0;

    Widget button = AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
      transform: useHardShadow
          ? Matrix4.translationValues(transformOffset, transformOffset, 0)
          : (_isPressed ? Matrix4.diagonal3Values(0.98, 0.98, 1.0) : Matrix4.identity()),
      transformAlignment: Alignment.center,
      height: widget.height,
      width: widget.isFullWidth ? (widget.width ?? double.infinity) : widget.width,
      padding: widget.padding ?? const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isEnabled ? bg : tokens.surfaceAlt,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: isEnabled ? bColor : tokens.border.withAlpha(80),
          width: tokens.borderWidth,
        ),
        boxShadow: shadows,
      ),
      alignment: Alignment.center,
      child: inner,
    );

    return GestureDetector(
      onTapDown: isEnabled ? (_) => setState(() => _isPressed = true) : null,
      onTapUp: isEnabled
          ? (_) {
              setState(() => _isPressed = false);
              widget.onPressed?.call();
            }
          : null,
      onTapCancel: isEnabled ? () => setState(() => _isPressed = false) : null,
      behavior: HitTestBehavior.opaque,
      child: button,
    );
  }
}

/// Tag / Badge kecil bergaya pop neo-brutalist.
class PopTag extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? backgroundColor;
  final Color? textColor;
  final Color? borderColor;
  final double fontSize;
  final EdgeInsetsGeometry padding;
  final bool isAccent;

  const PopTag({
    super.key,
    required this.label,
    this.icon,
    this.backgroundColor,
    this.textColor,
    this.borderColor,
    this.fontSize = 11,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    this.isAccent = false,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final bg = backgroundColor ?? (isAccent ? tokens.accent : tokens.surfaceAlt);
    final fg = textColor ?? (isAccent ? Colors.white : tokens.textPrimary);
    final bColor = borderColor ?? tokens.border;

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: bColor, width: tokens.borderWidth),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: fontSize + 2, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label.toUpperCase(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.fontDisplay(
                context,
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                color: fg,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Header section dengan ikon berbingkai aksen dan judul display bold.
class PopSectionTitle extends StatelessWidget {
  final String title;
  final IconData? icon;
  final String? subtitle;
  final Widget? trailing;
  final Color? iconColor;

  const PopSectionTitle({
    super.key,
    required this.title,
    this.icon,
    this.subtitle,
    this.trailing,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 20,
              color: iconColor ?? tokens.accent,
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: AppTheme.fontDisplay(
                    context,
                    fontSize: 18,
                    fontWeight: tokens.displayWeight,
                    letterSpacing: tokens.displayTracking,
                    color: tokens.textPrimary,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontFamily: tokens.fontFamily,
                      fontSize: 12,
                      color: tokens.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}


/// Judul layar utama (Home, Discover, Library, dst). Satu ukuran, satu font,
/// satu posisi, supaya heading tidak melompat saat pindah tab.
class PopPageHeader extends StatelessWidget {
  static const double titleSize = 24;
  static const EdgeInsets padding = EdgeInsets.fromLTRB(20, 16, 20, 10);

  final String title;
  final String? subtitle;
  final Widget? badge;
  final Widget? leading;
  final Widget? trailing;

  const PopPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.badge,
    this.leading,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: tokens.displayFamily,
                          fontSize: titleSize,
                          fontWeight: FontWeight.w800,
                          letterSpacing: tokens.displayTracking,
                          height: 1.15,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                    if (badge != null) ...[const SizedBox(width: 8), badge!],
                  ],
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}
