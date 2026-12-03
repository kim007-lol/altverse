import 'package:flutter/material.dart';
import '../../../core/l10n/app_strings.dart';

class AuthorTierBadge extends StatelessWidget {
  final String tier;
  final double size;

  const AuthorTierBadge({
    super.key,
    required this.tier,
    this.size = 20.0,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final t = tier.toLowerCase();

    if (t == 'pro' || t == 'author_pro') {
      return Tooltip(
        message: 'Author Pro',
        child: Icon(Icons.verified, size: size, color: const Color(0xFFF43F5E)),
      );
    }

    if (t == 'diamond') {
      return Tooltip(
        message: s.tr('Diamond Tier', 'Tier Diamond'),
        child: Icon(Icons.diamond, size: size, color: const Color(0xFF06B6D4)),
      );
    }

    if (t == 'gold') {
      return Tooltip(
        message: s.tr('Gold Tier', 'Tier Gold'),
        child: Icon(Icons.workspace_premium, size: size, color: const Color(0xFFF59E0B)),
      );
    }

    if (t == 'silver') {
      return Tooltip(
        message: s.tr('Silver Tier', 'Tier Silver'),
        child: Icon(Icons.military_tech, size: size, color: const Color(0xFF94A3B8)),
      );
    }

    if (t == 'popular' || t == 'top') {
      return Tooltip(
        message: s.tr('Popular Tier', 'Tier Popular'),
        child: Icon(Icons.stars, size: size, color: const Color(0xFF6366F1)),
      );
    }

    // Bronze
    return Tooltip(
      message: s.tr('Bronze Tier', 'Tier Bronze'),
      child: Icon(Icons.local_fire_department, size: size, color: const Color(0xFFB45309)),
    );
  }
}
