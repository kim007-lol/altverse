import 'package:flutter/material.dart';

class UserNameplateWidget extends StatelessWidget {
  final String name;
  final String? username;
  final String? nameplateId;
  final String? specialBadge;
  final String? authorTier;
  final bool isAuthorPro;
  final String? role;
  final int? rank;
  final double fontSize;
  final bool showHandle;
  final VoidCallback? onTap;

  const UserNameplateWidget({
    super.key,
    required this.name,
    this.username,
    this.nameplateId,
    this.specialBadge,
    this.authorTier,
    this.isAuthorPro = false,
    this.role,
    this.rank,
    this.fontSize = 12.0,
    this.showHandle = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // 1. Resolve Effective Nameplate ID
    String plate = (nameplateId ?? 'default').toLowerCase();
    if (plate == 'default' && rank != null) {
      if (rank == 1) {
        plate = 'gold_champion';
      } else if (rank == 2) {
        plate = 'silver_podium';
      } else if (rank == 3) {
        plate = 'bronze_podium';
      } else if (rank! <= 10) {
        plate = 'top_ten';
      }
    }

    // 2. Resolve Plate Styling
    //
    // Catatan kontras: plate sebelumnya memakai gradient dengan alpha sangat
    // rendah (0x30 = 19%) sementara teksnya near-white (0xFFE0E7FF). Di atas
    // kartu terang, teks putih di latar nyaris transparan tidak terbaca.
    // Sekarang setiap plate punya isian yang cukup pekat sehingga teks putih
    // selalu kontras, apa pun warna latarnya.
    BoxDecoration decoration;
    Color textColor = Colors.white;

    switch (plate) {
      case 'gold_champion':
        decoration = BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFD97706), Color(0xFFF59E0B), Color(0xFFB45309)],
          ),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFFCD34D), width: 1.2),
        );
        textColor = const Color(0xFFFFFBF0);
        break;
      case 'silver_podium':
        decoration = BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF64748B), Color(0xFF94A3B8), Color(0xFF475569)],
          ),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
        );
        textColor = const Color(0xFFF8FAFC);
        break;
      case 'bronze_podium':
        decoration = BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF9A3412), Color(0xFFC2410C), Color(0xFF78350F)],
          ),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFFDBA74), width: 1.0),
        );
        textColor = const Color(0xFFFFF7ED);
        break;
      case 'royal_gem':
        decoration = BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF6D28D9), Color(0xFF8B5CF6), Color(0xFF4C1D95)],
          ),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFC4B5FD), width: 1.0),
        );
        textColor = const Color(0xFFF5F3FF);
        break;
      case 'pro_author':
        decoration = BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFBE123C), Color(0xFFF43F5E), Color(0xFF9F1239)],
          ),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFFDA4AF), width: 1.0),
        );
        textColor = const Color(0xFFFFF1F2);
        break;
      case 'top_ten':
        decoration = BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF4338CA), Color(0xFF6366F1), Color(0xFF312E81)],
          ),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFA5B4FC), width: 0.8),
        );
        textColor = const Color(0xFFEEF2FF);
        break;
      default:
        decoration = const BoxDecoration();
        textColor = Theme.of(context).textTheme.bodyMedium?.color ?? Colors.black87;
        break;
    }

    final hasCustomPlate = plate != 'default';

    Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              color: hasCustomPlate ? textColor : null,
            ),
          ),
        ),
        if (showHandle && username != null && username!.isNotEmpty) ...[
          const SizedBox(width: 4),
          Text(
            username!.startsWith('@') ? username! : '@$username',
            style: TextStyle(
              fontSize: fontSize * 0.85,
              color: hasCustomPlate ? textColor.withAlpha(180) : Colors.grey,
              fontFamily: 'monospace',
            ),
          ),
        ],
        _buildRareEmblem(context),
        _buildAuthorProEmblem(context),
      ],
    );

    if (hasCustomPlate) {
      content = Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: decoration,
        child: content,
      );
    }

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: content,
      );
    }

    return content;
  }

  Widget _buildRareEmblem(BuildContext context) {
    final s = (specialBadge ?? '').toLowerCase();
    final p = (nameplateId ?? '').toLowerCase();

    if (role == 'admin' || s == 'staff' || s == 'admin') {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          message: 'Staff Altverse',
          child: Icon(Icons.shield, size: fontSize + 1, color: const Color(0xFF0EA5E9)),
        ),
      );
    }

    if (s == 'emperor_supporter') {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          message: 'Rank #1 Emperor Supporter',
          child: Icon(Icons.diamond, size: fontSize + 2, color: const Color(0xFFC084FC)),
        ),
      );
    }

    if (s == 'royal_supporter') {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          message: 'Royal Supporter Podium',
          child: Icon(Icons.diamond, size: fontSize + 1, color: const Color(0xFFA78BFA)),
        ),
      );
    }

    if (s == 'top_supporter' || s.contains('supporter') || p == 'royal_gem') {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          message: 'Top 10 Supporter',
          child: Icon(Icons.diamond, size: fontSize + 1, color: const Color(0xFF10B981)),
        ),
      );
    }

    if (s == 'author_of_season') {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          message: 'Rank #1 Creator of the Season',
          child: Icon(Icons.workspace_premium, size: fontSize + 2, color: const Color(0xFFF59E0B)),
        ),
      );
    }

    if (s == 'elite_author') {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          message: 'Rank #2 Elite Creator',
          child: Icon(Icons.military_tech, size: fontSize + 2, color: const Color(0xFFCBD5E1)),
        ),
      );
    }

    if (s == 'podium_author') {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          message: 'Rank #3 Podium Creator',
          child: Icon(Icons.military_tech, size: fontSize + 2, color: const Color(0xFFD97706)),
        ),
      );
    }

    if (s == 'top_10_author') {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          message: 'Top 10 Author',
          child: Icon(Icons.military_tech, size: fontSize + 1, color: const Color(0xFF6366F1)),
        ),
      );
    }

    if (s.contains('champion') || p == 'gold_champion' || rank == 1) {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          message: 'Season Champion #1',
          child: Icon(Icons.workspace_premium, size: fontSize + 2, color: const Color(0xFFF59E0B)),
        ),
      );
    }

    if (s.contains('runner-up') || s.contains('runner_up') || p == 'silver_podium' || rank == 2) {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          message: 'Silver Podium #2',
          child: Icon(Icons.military_tech, size: fontSize + 2, color: const Color(0xFFCBD5E1)),
        ),
      );
    }

    if (s.contains('bronze') || p == 'bronze_podium' || rank == 3) {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          message: 'Bronze Podium #3',
          child: Icon(Icons.military_tech, size: fontSize + 2, color: const Color(0xFFD97706)),
        ),
      );
    }

    if (s.contains('top-10') || s.contains('top_10') || (rank != null && rank! <= 10)) {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          message: 'Top 10 Global',
          child: Icon(Icons.military_tech, size: fontSize + 1, color: const Color(0xFF6366F1)),
        ),
      );
    }

    if (authorTier != null && authorTier!.isNotEmpty && authorTier!.toLowerCase() != 'bronze') {
      final tier = authorTier!.toLowerCase();
      final color = tier == 'diamond'
          ? const Color(0xFF06B6D4)
          : tier == 'gold'
              ? const Color(0xFFF59E0B)
              : const Color(0xFF94A3B8);
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          message: 'Tier: $authorTier',
          child: Icon(Icons.stars, size: fontSize + 1, color: color),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildAuthorProEmblem(BuildContext context) {
    final s = (specialBadge ?? '').toLowerCase();
    final activePro = isAuthorPro || s == 'verified_pro';
    if (!activePro) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Tooltip(
        message: 'Verified Author Pro',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          decoration: BoxDecoration(
            color: const Color(0xFFF43F5E),
            borderRadius: BorderRadius.circular(4),
          ),
          child: const Text(
            'PRO',
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: 0.3,
            ),
          ),
        ),
      ),
    );
  }
}

