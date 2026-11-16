import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

/// Katalog ikon aplikasi ponsel iOS / Altverse Modern dengan tampilan
/// squircle alami, brand colors otentik, dan vektor bawaan frontend resmi
/// (FontAwesome & CupertinoIcons).
class AppIcon extends StatelessWidget {
  final String appKey;
  final double size;
  final String? badge;
  final bool hasShadow;

  const AppIcon({
    super.key,
    required this.appKey,
    this.size = 58,
    this.badge,
    this.hasShadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final key = appKey.toLowerCase().trim();
    final radius = size * 0.225;

    Widget iconContent = _buildAppContent(key, size);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            boxShadow: hasShadow
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.24),
                      blurRadius: size * 0.16,
                      offset: Offset(0, size * 0.06),
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: iconContent,
          ),
        ),
        if (badge != null && badge!.isNotEmpty && badge != '0')
          Positioned(
            top: -4,
            right: -4,
            child: Container(
              constraints: BoxConstraints(
                minWidth: size * 0.35,
                minHeight: size * 0.35,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xFFFF3B30),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white, width: 1.5),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  badge!,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: size * 0.18,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  static Widget _buildAppContent(String key, double size) {
    final s = size;
    switch (key) {
      case 'whatsapp':
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF29D366), Color(0xFF128C7E)],
            ),
          ),
          child: Center(
            child: FaIcon(
              FontAwesomeIcons.whatsapp,
              color: Colors.white,
              size: s * 0.62,
            ),
          ),
        );

      case 'line':
        return Container(
          color: const Color(0xFF06C755),
          child: Center(
            child: FaIcon(
              FontAwesomeIcons.line,
              color: Colors.white,
              size: s * 0.58,
            ),
          ),
        );

      case 'kakaotalk':
      case 'kakao':
        return Container(
          color: const Color(0xFFFEE500),
          child: Center(
            child: FaIcon(
              FontAwesomeIcons.solidComment,
              color: const Color(0xFF3C1E1E),
              size: s * 0.52,
            ),
          ),
        );

      case 'x':
      case 'twitter':
      case 'social':
        return Container(
          color: Colors.black,
          child: Center(
            child: FaIcon(
              FontAwesomeIcons.xTwitter,
              color: Colors.white,
              size: s * 0.54,
            ),
          ),
        );

      case 'instagram':
        return Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(-0.8, 1.0),
              radius: 1.5,
              colors: [
                Color(0xFFFFDC80),
                Color(0xFFF77737),
                Color(0xFFF56040),
                Color(0xFFFD1D1D),
                Color(0xFFE1306C),
                Color(0xFFC13584),
                Color(0xFF833AB4),
                Color(0xFF5851DB),
                Color(0xFF405DE6),
              ],
            ),
          ),
          child: Center(
            child: FaIcon(
              FontAwesomeIcons.instagram,
              color: Colors.white,
              size: s * 0.58,
            ),
          ),
        );

      case 'messages':
      case 'chat':
      case 'imessage':
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF34C759), Color(0xFF30D158)],
            ),
          ),
          child: Center(
            child: Icon(CupertinoIcons.chat_bubble_fill, color: Colors.white, size: s * 0.54),
          ),
        );

      case 'facetime':
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF34C759), Color(0xFF248A3D)],
            ),
          ),
          child: Center(
            child: Icon(CupertinoIcons.videocam_fill, color: Colors.white, size: s * 0.54),
          ),
        );

      case 'notes':
        return Container(
          color: const Color(0xFFFFF9E6),
          child: Center(
            child: Icon(CupertinoIcons.doc_text_fill, color: const Color(0xFFFF9500), size: s * 0.54),
          ),
        );

      case 'photos':
      case 'gallery':
        return Container(
          color: Colors.white,
          child: Center(
            child: Icon(CupertinoIcons.photo_on_rectangle, color: const Color(0xFFFF2D55), size: s * 0.56),
          ),
        );

      case 'phone':
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF34C759), Color(0xFF248A3D)],
            ),
          ),
          child: Center(
            child: Icon(CupertinoIcons.phone_fill, color: Colors.white, size: s * 0.52),
          ),
        );

      case 'camera':
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF636366), Color(0xFF2C2C2E)],
            ),
          ),
          child: Center(
            child: Icon(CupertinoIcons.camera_fill, color: Colors.white, size: s * 0.54),
          ),
        );

      case 'bank':
      case 'wallet':
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0F172A), Color(0xFF334155)],
            ),
          ),
          child: Center(
            child: Icon(CupertinoIcons.creditcard_fill, color: const Color(0xFF38BDF8), size: s * 0.52),
          ),
        );

      case 'youtube':
        return Container(
          color: const Color(0xFFFF0000),
          child: Center(
            child: FaIcon(FontAwesomeIcons.youtube, color: Colors.white, size: s * 0.56),
          ),
        );

      case 'tiktok':
        return Container(
          color: const Color(0xFF010101),
          child: Center(
            child: FaIcon(FontAwesomeIcons.tiktok, color: Colors.white, size: s * 0.52),
          ),
        );

      case 'spotify':
        return Container(
          color: const Color(0xFF1DB954),
          child: Center(
            child: FaIcon(FontAwesomeIcons.spotify, color: Colors.white, size: s * 0.60),
          ),
        );

      case 'discord':
        return Container(
          color: const Color(0xFF5865F2),
          child: Center(
            child: FaIcon(FontAwesomeIcons.discord, color: Colors.white, size: s * 0.54),
          ),
        );

      case 'telegram':
        return Container(
          color: const Color(0xFF2AABEE),
          child: Center(
            child: FaIcon(FontAwesomeIcons.telegram, color: Colors.white, size: s * 0.60),
          ),
        );

      case 'shopee':
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFEE4D2D), Color(0xFFFF5722)],
            ),
          ),
          child: Center(
            child: Icon(CupertinoIcons.bag_fill, color: Colors.white, size: s * 0.54),
          ),
        );

      case 'safari':
      case 'browser':
        return Container(
          color: Colors.white,
          child: Center(
            child: Icon(CupertinoIcons.compass, color: const Color(0xFF0A84FF), size: s * 0.62),
          ),
        );

      case 'music':
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFC3C44), Color(0xFFFA233B)],
            ),
          ),
          child: Center(
            child: Icon(CupertinoIcons.music_note_2, color: Colors.white, size: s * 0.56),
          ),
        );

      case 'settings':
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF8E8E93), Color(0xFF636366)],
            ),
          ),
          child: Center(
            child: Icon(CupertinoIcons.gear_alt_fill, color: Colors.white, size: s * 0.56),
          ),
        );

      case 'weather':
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF2FA8FF), Color(0xFF1073E6)],
            ),
          ),
          child: Center(
            child: Icon(CupertinoIcons.cloud_sun_fill, color: const Color(0xFFFFCC00), size: s * 0.56),
          ),
        );

      case 'calendar':
        return Container(
          color: Colors.white,
          child: Center(
            child: Icon(CupertinoIcons.calendar, color: const Color(0xFFFF3B30), size: s * 0.58),
          ),
        );

      case 'clock':
        return Container(
          color: Colors.black,
          child: Center(
            child: Icon(CupertinoIcons.clock_fill, color: Colors.white, size: s * 0.56),
          ),
        );

      case 'mail':
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF0A84FF), Color(0xFF007AFF)],
            ),
          ),
          child: Center(
            child: Icon(CupertinoIcons.mail_solid, color: Colors.white, size: s * 0.52),
          ),
        );

      default:
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
            ),
          ),
          child: Center(
            child: Icon(CupertinoIcons.square_grid_2x2_fill, color: Colors.white, size: s * 0.52),
          ),
        );
    }
  }
}

/// Wallpaper otentik WhatsApp dengan doodle pattern halus
class WhatsAppBackground extends StatelessWidget {
  final Widget child;
  final bool isDark;

  const WhatsAppBackground({
    super.key,
    required this.child,
    this.isDark = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: isDark ? const Color(0xFF0B141A) : const Color(0xFFEFEAE2),
      child: CustomPaint(
        painter: _WhatsAppDoodlePainter(isDark: isDark),
        child: child,
      ),
    );
  }
}

class _WhatsAppDoodlePainter extends CustomPainter {
  final bool isDark;
  _WhatsAppDoodlePainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = (isDark ? Colors.white : const Color(0xFF4A4A4A)).withValues(alpha: isDark ? 0.04 : 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    const step = 64.0;
    for (double y = 16; y < size.height; y += step) {
      for (double x = 16; x < size.width; x += step) {
        final mod = ((x + y) / step).toInt() % 4;
        switch (mod) {
          case 0:
            // Chat bubble glyph
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromCenter(center: Offset(x, y), width: 14, height: 10),
                const Radius.circular(3),
              ),
              paint,
            );
            break;
          case 1:
            // Small circle
            canvas.drawCircle(Offset(x, y), 5, paint);
            break;
          case 2:
            // Cross / star
            canvas.drawLine(Offset(x - 5, y), Offset(x + 5, y), paint);
            canvas.drawLine(Offset(x, y - 5), Offset(x, y + 5), paint);
            break;
          case 3:
            // Heart-like / diamond
            final path = Path()
              ..moveTo(x, y - 5)
              ..lineTo(x + 5, y)
              ..lineTo(x, y + 5)
              ..lineTo(x - 5, y)
              ..close();
            canvas.drawPath(path, paint);
            break;
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WhatsAppDoodlePainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
