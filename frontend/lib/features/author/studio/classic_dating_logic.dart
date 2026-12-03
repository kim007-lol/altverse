import 'classic_fase6_logic.dart';
import 'classic_panel_tokens.dart';
import 'classic_studio_logic.dart';

class ClassicDatingLogic {
  ClassicDatingLogic._();

  static const Set<String> skins = {'bumble_swipe', 'bumble_match'};

  static bool isDatingMode(String? mode) =>
      (mode ?? '').trim().toLowerCase() == 'dating';

  static bool isDatingSkin(String? skin) =>
      skins.contains((skin ?? '').trim().toLowerCase());

  static String normalizeSkin(String? raw) {
    final norm = (raw ?? '').trim().toLowerCase();
    if (norm == 'bumble_match') return 'bumble_match';
    return 'bumble_swipe';
  }

  static String normalizeSwipeState(dynamic raw) {
    final norm = (raw ?? '').toString().trim().toLowerCase();
    if (norm == 'left' || norm == 'right') return norm;
    return 'none';
  }

  static Map<String, dynamic> extractBumbleSwipeDoc(
    Map<String, dynamic>? docJson,
  ) {
    final d = docJson ?? const <String, dynamic>{};
    final rawAge = d['age'];
    final parsedAge = rawAge is num
        ? rawAge.toInt()
        : int.tryParse(rawAge?.toString().trim() ?? '') ?? 24;
    final age = parsedAge.clamp(18, 99);

    final rawPhotoCount = d['photoCount'];
    final parsedCount = rawPhotoCount is num
        ? rawPhotoCount.toInt()
        : int.tryParse(rawPhotoCount?.toString().trim() ?? '') ?? 4;
    final photoCount = parsedCount.clamp(1, 6);

    final rawActiveIdx = d['activePhotoIndex'];
    final parsedIdx = rawActiveIdx is num
        ? rawActiveIdx.toInt()
        : int.tryParse(rawActiveIdx?.toString().trim() ?? '') ?? 1;
    final activePhotoIndex = parsedIdx.clamp(1, photoCount);

    final name = ClassicFase6Logic.sanitizeText(d['name'] ?? 'Sena', maxLen: 48);
    return {
      'characterKey': ClassicFase6Logic.sanitizeText(d['characterKey'], maxLen: 64),
      'name': name.isEmpty ? 'Sena' : name,
      'age': age,
      'verified': d['verified'] != false,
      'cardPhotoUrl': ClassicFase6Logic.sanitizeMediaUrl(d['cardPhotoUrl']),
      'photoCount': photoCount,
      'activePhotoIndex': activePhotoIndex,
      'job': ClassicFase6Logic.sanitizeText(
        d['job'] ?? 'Product Designer di Jakarta',
        maxLen: 72,
      ),
      'school': ClassicFase6Logic.sanitizeText(
        d['school'] ?? 'Universitas Indonesia',
        maxLen: 72,
      ),
      'distance': ClassicFase6Logic.sanitizeText(
        d['distance'] ?? '3 km jauhnya',
        maxLen: 40,
      ),
      'bio': ClassicFase6Logic.sanitizeText(
        d['bio'] ??
            'Kopi susu dingin, jalan malam tanpa tujuan, dan cerita yang tidak pernah selesai.',
        maxLen: 260,
      ),
      'swipeState': normalizeSwipeState(d['swipeState']),
    };
  }

  static Map<String, dynamic> extractBumbleMatchDoc(
    Map<String, dynamic>? docJson,
  ) {
    final d = docJson ?? const <String, dynamic>{};
    final matchName = ClassicFase6Logic.sanitizeText(
      d['matchName'] ?? 'Sena',
      maxLen: 48,
    );
    final secondName = ClassicFase6Logic.sanitizeText(
      d['secondName'] ?? 'Kai',
      maxLen: 48,
    );
    final headline = ClassicFase6Logic.sanitizeText(
      d['headline'] ?? 'What a match!',
      maxLen: 64,
    );
    final subtitle = ClassicFase6Logic.sanitizeText(
      d['subtitle'] ?? 'Kamu dan $matchName saling menyukai. Mulai obrolan dalam 24 jam.',
      maxLen: 160,
    );
    final ctaText = ClassicFase6Logic.sanitizeText(
      d['ctaText'] ?? 'Kirim pesan pembuka...',
      maxLen: 64,
    );
    return {
      'characterKey': ClassicFase6Logic.sanitizeText(d['characterKey'], maxLen: 64),
      'matchName': matchName.isEmpty ? 'Sena' : matchName,
      'matchAvatarUrl': ClassicFase6Logic.sanitizeMediaUrl(d['matchAvatarUrl']),
      'secondCharacterKey': ClassicFase6Logic.sanitizeText(
        d['secondCharacterKey'],
        maxLen: 64,
      ),
      'secondName': secondName.isEmpty ? 'Kai' : secondName,
      'secondAvatarUrl': ClassicFase6Logic.sanitizeMediaUrl(
        d['secondAvatarUrl'],
      ),
      'headline': headline.isEmpty ? 'What a match!' : headline,
      'subtitle': subtitle,
      'ctaText': ctaText.isEmpty ? 'Kirim pesan pembuka...' : ctaText,
    };
  }

  static Map<String, dynamic> createStarterPanel({
    String skin = 'bumble_swipe',
    List<ClassicCastMember> cast = const [],
    String theme = 'light',
    String aspectRatio = '4:5',
    String watermarkText = ClassicPanelTokens.defaultWatermark,
    int sortOrder = 1,
  }) {
    final safeSkin = normalizeSkin(skin);
    final first = cast.isNotEmpty ? cast.first : null;
    final second = cast.length > 1 ? cast[1] : first;

    final p1Name = first?.displayName ?? 'Sena';
    final p1Avatar = ClassicFase6Logic.sanitizeMediaUrl(first?.avatarUrl);
    final p2Name = second?.displayName ?? 'Kai';
    final p2Avatar = ClassicFase6Logic.sanitizeMediaUrl(second?.avatarUrl);

    final doc = <String, dynamic>{
      'watermarkText': ClassicPanelTokens.clampWatermarkText(watermarkText),
      'showWatermark': true,
      'showStatusBar': true,
      'statusBar': {'time': '21:15', 'network': '5G', 'battery': 84},
    };

    if (safeSkin == 'bumble_match') {
      doc.addAll({
        'characterKey': first?.charKey ?? '',
        'matchName': p1Name,
        'matchAvatarUrl': p1Avatar,
        'secondCharacterKey': second?.charKey ?? '',
        'secondName': p2Name,
        'secondAvatarUrl': p2Avatar,
        'headline': 'What a match!',
        'subtitle': '$p1Name dan $p2Name saling menyukai. Mulai obrolan dalam 24 jam.',
        'ctaText': 'Kirim pesan pembuka...',
      });
    } else {
      doc.addAll({
        'characterKey': first?.charKey ?? '',
        'name': p1Name,
        'age': 24,
        'verified': true,
        'cardPhotoUrl': p1Avatar,
        'photoCount': 4,
        'activePhotoIndex': 1,
        'job': 'Product Designer di Jakarta',
        'school': 'Universitas Indonesia',
        'distance': '3 km jauhnya',
        'bio': 'Kopi susu dingin, jalan malam tanpa tujuan, dan obrolan jam 11 malam.',
        'swipeState': 'none',
      });
    }

    return {
      'client_uid': ClassicStudioLogic.makeUid('dating'),
      'sort_order': sortOrder,
      'mode': 'dating',
      'skin': safeSkin,
      'theme': theme == 'dark' ? 'dark' : 'light',
      'aspect_ratio': ClassicPanelTokens.ratioSpec(aspectRatio).ratio,
      'needs_rerender': true,
      'doc_json': doc,
    };
  }
}
