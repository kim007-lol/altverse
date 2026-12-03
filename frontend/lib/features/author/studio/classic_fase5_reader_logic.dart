class ClassicMasterlistPart {
  final int episodeId;
  final double episodeNumber;
  final String title;
  final int coinPrice;
  final int slideCount;
  final String teaserImage;
  final String firstPanelUid;
  final bool? unlocked;

  const ClassicMasterlistPart({
    required this.episodeId,
    required this.episodeNumber,
    required this.title,
    required this.coinPrice,
    required this.slideCount,
    required this.teaserImage,
    required this.firstPanelUid,
    this.unlocked,
  });
}

class ClassicMasterlistCast {
  final int id;
  final String name;
  final String handle;
  final String avatarPath;
  final String badge;
  final String bio;

  const ClassicMasterlistCast({
    required this.id,
    required this.name,
    required this.handle,
    required this.avatarPath,
    required this.badge,
    required this.bio,
  });
}

class ClassicMasterlistData {
  final int seriesId;
  final String title;
  final List<ClassicMasterlistPart> parts;
  final List<ClassicMasterlistCast> cast;

  const ClassicMasterlistData({
    required this.seriesId,
    required this.title,
    required this.parts,
    required this.cast,
  });
}

int clampCarouselIndex(int index, int total) {
  if (total <= 0) return 0;
  return index.clamp(0, total - 1);
}

/// A shared panel URL is itself a valid resume point on a fresh device.
bool shouldRestoreClassicPosition({
  required bool hasSavedState,
  required bool hasPanelTarget,
}) =>
    hasSavedState || hasPanelTarget;

int resolveClassicCarouselStartIndex(
  List<dynamic> pages, {
  String? panelUid,
  int? savedPageIndex,
}) {
  if (pages.isEmpty) return 0;
  final uid = (panelUid ?? '').trim();
  if (uid.isNotEmpty) {
    for (int i = 0; i < pages.length; i++) {
      final p = pages[i];
      if (p is Map && (p['panel_uid'] ?? '').toString() == uid) {
        return i;
      }
    }
  }
  if (savedPageIndex != null) {
    return clampCarouselIndex(savedPageIndex, pages.length);
  }
  return 0;
}

bool isQualifiedCarouselRead({
  required int dwellMs,
  required int slidesViewed,
  required bool reachedEnd,
}) {
  if (reachedEnd) return true;
  return dwellMs >= 5000 && slidesViewed >= 3;
}

String sanitizePanelCommentInput(String raw) {
  var cleaned = raw
      .replaceAll(
        RegExp(
          r'<\s*(script|style)[^>]*>[\s\S]*?<\s*/\s*(script|style)\s*>',
          caseSensitive: false,
        ),
        ' ',
      )
      .replaceAll(RegExp(r'<[^>]*>', dotAll: true), '');

  final buffer = StringBuffer();
  for (final code in cleaned.runes) {
    if (code == 10) {
      buffer.writeCharCode(10);
      continue;
    }
    if (code < 32 || code == 127) {
      if (code == 9) buffer.write(' ');
      continue;
    }
    buffer.writeCharCode(code);
  }

  cleaned = buffer
      .toString()
      .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  if (cleaned.length > 1000) {
    cleaned = cleaned.substring(0, 1000).trim();
  }
  return cleaned;
}

ClassicMasterlistData parseClassicMasterlist(Map<String, dynamic> json) {
  final rawParts = json['parts'] is List ? json['parts'] as List : const [];
  final rawCast = json['cast'] is List ? json['cast'] as List : const [];

  final parts = <ClassicMasterlistPart>[];
  for (final item in rawParts) {
    if (item is! Map) continue;
    parts.add(
      ClassicMasterlistPart(
        episodeId: _toInt(item['episode_id']),
        episodeNumber: _toDouble(item['episode_number'], fallback: 1),
        title: (item['title'] ?? '').toString(),
        coinPrice: _toInt(item['coin_price']),
        slideCount: _toInt(item['slide_count']),
        teaserImage: (item['teaser_image'] ?? '').toString(),
        firstPanelUid: (item['first_panel_uid'] ?? '').toString(),
        unlocked: item['unlocked'] is bool ? item['unlocked'] as bool : null,
      ),
    );
  }

  final cast = <ClassicMasterlistCast>[];
  for (final item in rawCast) {
    if (item is! Map) continue;
    cast.add(
      ClassicMasterlistCast(
        id: _toInt(item['id']),
        name: (item['name'] ?? '').toString(),
        handle: (item['handle'] ?? '').toString(),
        avatarPath: (item['avatar_path'] ?? '').toString(),
        badge: (item['badge'] ?? '').toString(),
        bio: (item['bio'] ?? '').toString(),
      ),
    );
  }

  return ClassicMasterlistData(
    seriesId: _toInt(json['series_id']),
    title: (json['title'] ?? '').toString(),
    parts: parts,
    cast: cast,
  );
}

int _toInt(dynamic v, {int fallback = 0}) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? fallback;
}

double _toDouble(dynamic v, {double fallback = 0}) {
  if (v is double) return v;
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? fallback;
}

