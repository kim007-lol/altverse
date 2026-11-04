import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

/// Banner ilustrasi auth bersih & nyaman di mata sesuai referensi Figma.
class ComicAuthBanner extends StatelessWidget {
  final IconData icon;

  const ComicAuthBanner({
    super.key,
    String? titleTag,
    this.icon = Icons.auto_stories_rounded,
    String? speechText,
    IconData? speechIcon,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 18),
      child: Center(
        child: SizedBox(
          height: 150,
          child: Image.asset(
            'assets/images/auth_hero_illustration.png',
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => Container(
              height: 150,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF0E5),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Center(
                child: Icon(icon, size: 48, color: tokens.accent),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
