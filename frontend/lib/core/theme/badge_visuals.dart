import 'package:flutter/material.dart';

/// Satu pasangan ikon Material + warna untuk badge, sumber XP, dan tier.
///
/// Aturan produk: UI tidak memakai emoji. Backend hanya menyimpan `icon_url`
/// (umumnya kosong) dan sebagian DTO lama masih mengirim emoji, jadi seluruh
/// visual ditentukan lokal lewat katalog ini agar setiap badge tampil berbeda.
class BadgeVisual {
  final IconData icon;
  final Color color;

  const BadgeVisual(this.icon, this.color);
}

/// Badge bawaan seed backend (cmd/seed) dan badge turnamen musim. Slug adalah kunci stabil.
const Map<String, BadgeVisual> _badgeBySlug = {
  'first-fan': BadgeVisual(Icons.group_add_rounded, Color(0xFFEC4899)),
  'popular-author': BadgeVisual(Icons.auto_awesome_rounded, Color(0xFF8B5CF6)),
  'rising-star': BadgeVisual(Icons.star_rounded, Color(0xFFF59E0B)),
  'first-read': BadgeVisual(Icons.menu_book_rounded, Color(0xFF3B82F6)),
  'avid-reader': BadgeVisual(Icons.local_library_rounded, Color(0xFF14B8A6)),
  'bookworm': BadgeVisual(Icons.auto_stories_rounded, Color(0xFF22C55E)),
  'patron': BadgeVisual(Icons.volunteer_activism_rounded, Color(0xFFF97316)),
  'big-spender': BadgeVisual(Icons.diamond_rounded, Color(0xFF06B6D4)),
  'social-butterfly': BadgeVisual(Icons.diversity_3_rounded, Color(0xFF6366F1)),
  // Seasonal tournament badges
  'season-champion': BadgeVisual(Icons.emoji_events_rounded, Color(0xFFF59E0B)),
  'season-runner-up': BadgeVisual(Icons.military_tech_rounded, Color(0xFF94A3B8)),
  'season-bronze': BadgeVisual(Icons.military_tech_rounded, Color(0xFFD97706)),
  'top-10-global': BadgeVisual(Icons.workspace_premium_rounded, Color(0xFF6366F1)),
  'author-of-the-season': BadgeVisual(Icons.auto_awesome_rounded, Color(0xFFA855F7)),
  'elite-author': BadgeVisual(Icons.stars_rounded, Color(0xFFF59E0B)),
  'rising-author': BadgeVisual(Icons.trending_up_rounded, Color(0xFF94A3B8)),
  'top-author': BadgeVisual(Icons.workspace_premium_rounded, Color(0xFF8B5CF6)),
  'emperor-supporter': BadgeVisual(Icons.diamond_rounded, Color(0xFFA855F7)),
  'royal-supporter': BadgeVisual(Icons.diamond_rounded, Color(0xFF06B6D4)),
  'top-supporter': BadgeVisual(Icons.volunteer_activism_rounded, Color(0xFF10B981)),
};

/// Warna kanonik untuk tier badge (`bronze`, `silver`, `gold`, `legendary`).
Color badgeTierColor(String? tier) {
  switch ((tier ?? '').toLowerCase().trim()) {
    case 'legendary':
      return const Color(0xFFA855F7);
    case 'gold':
      return const Color(0xFFF59E0B);
    case 'silver':
      return const Color(0xFF94A3B8);
    default:
      return const Color(0xFFD97706);
  }
}

/// Varian untuk badge yang tidak dikenal, dipilih deterministik dari slug/nama
/// supaya dua badge berbeda tidak pernah tampil identik.
const List<BadgeVisual> _fallbackVariants = [
  BadgeVisual(Icons.workspace_premium_rounded, Color(0xFFEF4444)),
  BadgeVisual(Icons.military_tech_rounded, Color(0xFF0EA5E9)),
  BadgeVisual(Icons.emoji_events_rounded, Color(0xFFA855F7)),
  BadgeVisual(Icons.verified_rounded, Color(0xFF10B981)),
  BadgeVisual(Icons.stars_rounded, Color(0xFFF59E0B)),
];

int _stableIndex(String value, int length) {
  var hash = 0;
  for (final unit in value.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return hash % length;
}

/// Visual untuk satu objek badge dari API (`slug`, `name`, dst.).
BadgeVisual badgeVisualFor(Map<String, dynamic> badge) {
  final slug = (badge['slug'] ?? badge['key'] ?? '').toString().toLowerCase();
  final known = _badgeBySlug[slug];
  if (known != null) return known;

  final name = (badge['name'] ?? '').toString().toLowerCase();
  final keyword = '$slug $name';

  // Badge kustom/lifetime yang tidak ada di seed tetap mendapat ikon semantik
  // yang berbeda sesuai maknanya.
  if (keyword.contains('follower') || keyword.contains('fan')) {
    return const BadgeVisual(Icons.group_add_rounded, Color(0xFFEC4899));
  }
  if (keyword.contains('comment') || keyword.contains('vocal')) {
    return const BadgeVisual(Icons.chat_bubble_rounded, Color(0xFF8B5CF6));
  }
  if (keyword.contains('streak') || keyword.contains('consistent')) {
    return const BadgeVisual(Icons.local_fire_department_rounded, Color(0xFFF97316));
  }
  if (keyword.contains('support') || keyword.contains('spend') || keyword.contains('tip')) {
    return const BadgeVisual(Icons.diamond_rounded, Color(0xFF06B6D4));
  }
  if (keyword.contains('book') || keyword.contains('read') || keyword.contains('chapter')) {
    return const BadgeVisual(Icons.menu_book_rounded, Color(0xFF3B82F6));
  }
  if (keyword.contains('bookmark') || keyword.contains('collect')) {
    return const BadgeVisual(Icons.bookmark_rounded, Color(0xFF22C55E));
  }
  if (keyword.contains('author') || keyword.contains('write')) {
    return const BadgeVisual(Icons.edit_note_rounded, Color(0xFF14B8A6));
  }
  if (keyword.contains('star') || keyword.contains('popular')) {
    return const BadgeVisual(Icons.star_rounded, Color(0xFFF59E0B));
  }

  final key = slug.isNotEmpty ? slug : name;
  return _fallbackVariants[_stableIndex(key, _fallbackVariants.length)];
}

/// Visual untuk sumber XP harian (`source` dari backend).
BadgeVisual xpSourceVisual(String? source) => switch (source) {
  'login' => const BadgeVisual(Icons.card_giftcard_rounded, Color(0xFFF59E0B)),
  'read_episode' => const BadgeVisual(Icons.menu_book_rounded, Color(0xFF3B82F6)),
  'comment' => const BadgeVisual(Icons.chat_bubble_rounded, Color(0xFF8B5CF6)),
  'follow' => const BadgeVisual(Icons.person_add_alt_1_rounded, Color(0xFF06B6D4)),
  'bookmark' => const BadgeVisual(Icons.bookmark_rounded, Color(0xFF22C55E)),
  'like_episode' => const BadgeVisual(Icons.favorite_rounded, Color(0xFFEC4899)),
  _ => const BadgeVisual(Icons.bolt_rounded, Color(0xFFF97316)),
};

/// Visual untuk tier supporter/author (`popular`, `diamond`, `gold`, dst.).
BadgeVisual tierVisual(String? tier) {
  final value = (tier ?? '').toLowerCase();
  if (value.contains('legend') || value.contains('pop')) {
    return const BadgeVisual(Icons.workspace_premium_rounded, Color(0xFFF59E0B));
  }
  if (value.contains('diamond') || value.contains('platinum')) {
    return const BadgeVisual(Icons.diamond_rounded, Color(0xFF06B6D4));
  }
  if (value.contains('gold') || value.contains('emas')) {
    return const BadgeVisual(Icons.emoji_events_rounded, Color(0xFFF59E0B));
  }
  if (value.contains('silver') || value.contains('perak')) {
    return const BadgeVisual(Icons.emoji_events_rounded, Color(0xFF64748B));
  }
  if (value.contains('bronze') || value.contains('perunggu')) {
    return const BadgeVisual(Icons.emoji_events_rounded, Color(0xFFB45309));
  }
  return const BadgeVisual(Icons.diamond_rounded, Color(0xFF14B8A6));
}
