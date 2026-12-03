import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../../core/services/api_service.dart';
import 'classic_panel_tokens.dart';
import 'classic_studio_logic.dart';

class ClassicStoryBgPreset {
  const ClassicStoryBgPreset({
    required this.id,
    required this.labelId,
    required this.labelEn,
    required this.colors,
  });

  final String id;
  final String labelId;
  final String labelEn;
  final List<int> colors;
}

const List<ClassicStoryBgPreset> classicStoryBgPresets = [
  ClassicStoryBgPreset(
    id: 'senja',
    labelId: 'Senja',
    labelEn: 'Dusk',
    colors: [0xFF7C2D12, 0xFFD97706, 0xFF1F1221],
  ),
  ClassicStoryBgPreset(
    id: 'fajar',
    labelId: 'Fajar',
    labelEn: 'Dawn',
    colors: [0xFF9A3412, 0xFFEA580C, 0xFFF59E0B],
  ),
  ClassicStoryBgPreset(
    id: 'malam',
    labelId: 'Malam',
    labelEn: 'Night',
    colors: [0xFF0F172A, 0xFF1E293B, 0xFF020617],
  ),
  ClassicStoryBgPreset(
    id: 'laut',
    labelId: 'Laut',
    labelEn: 'Ocean',
    colors: [0xFF0C4A6E, 0xFF0369A1, 0xFF0F172A],
  ),
  ClassicStoryBgPreset(
    id: 'mawar',
    labelId: 'Mawar',
    labelEn: 'Rose',
    colors: [0xFF881337, 0xFFBE123C, 0xFF1F1221],
  ),
  ClassicStoryBgPreset(
    id: 'abu',
    labelId: 'Abu',
    labelEn: 'Slate',
    colors: [0xFF334155, 0xFF1E293B, 0xFF0F172A],
  ),
];

ClassicStoryBgPreset resolveClassicStoryBgPreset(dynamic raw) {
  final norm = (raw ?? '').toString().trim().toLowerCase();
  for (final p in classicStoryBgPresets) {
    if (p.id == norm) return p;
  }
  return classicStoryBgPresets.first;
}

class ClassicFase6ModeMeta {
  const ClassicFase6ModeMeta({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.defaultSkin,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String defaultSkin;
}

class ClassicFase6SkinMeta {
  const ClassicFase6SkinMeta({
    required this.id,
    required this.mode,
    required this.label,
    required this.defaultAspectRatio,
  });

  final String id;
  final String mode;
  final String label;
  final String defaultAspectRatio;
}

class ClassicPromoSlideBytes {
  const ClassicPromoSlideBytes({
    required this.index,
    required this.mimeType,
    required this.bytes,
  });

  final int index;
  final String mimeType;
  final Uint8List bytes;
}

class ClassicFase6Logic {
  static const int maxGridPhotos = 9;
  static const int maxHighlights = 8;
  static const int maxViewers = 12;
  static const int maxNotes = 10;
  static const int maxLiveComments = 14;
  static const int maxInboxRows = 12;
  static const int maxEmails = 8;
  static const int maxSeriesTemplates = 12;
  static const int maxTemplatesBytes = 32 * 1024;

  static const List<ClassicFase6ModeMeta> modeMetas = [
    ClassicFase6ModeMeta(
      id: 'profile',
      label: 'Profil Sosmed',
      shortLabel: 'Profil',
      defaultSkin: 'x_profile',
    ),
    ClassicFase6ModeMeta(
      id: 'story',
      label: 'Story & BeReal',
      shortLabel: 'Story',
      defaultSkin: 'ig_story',
    ),
    ClassicFase6ModeMeta(
      id: 'story_notes',
      label: 'IG Notes',
      shortLabel: 'Notes',
      defaultSkin: 'ig_note',
    ),
    ClassicFase6ModeMeta(
      id: 'live',
      label: 'Live Stream',
      shortLabel: 'Live',
      defaultSkin: 'tiktok_live',
    ),
    ClassicFase6ModeMeta(
      id: 'inbox',
      label: 'Kotak Masuk DM',
      shortLabel: 'Inbox',
      defaultSkin: 'imessage_inbox',
    ),
    ClassicFase6ModeMeta(
      id: 'corpo',
      label: 'Email & Kantor',
      shortLabel: 'Kantor',
      defaultSkin: 'gmail_thread',
    ),
  ];

  static const List<ClassicFase6SkinMeta> skins = [
    ClassicFase6SkinMeta(id: 'x_profile', mode: 'profile', label: 'Profil X / Twitter', defaultAspectRatio: '4:5'),
    ClassicFase6SkinMeta(id: 'ig_profile', mode: 'profile', label: 'Profil Instagram (Grid & Highlight)', defaultAspectRatio: '4:5'),
    ClassicFase6SkinMeta(id: 'tiktok_profile', mode: 'profile', label: 'Profil TikTok', defaultAspectRatio: '4:5'),
    ClassicFase6SkinMeta(id: 'ig_story', mode: 'story', label: 'Instagram Story + Music Card', defaultAspectRatio: '9:16'),
    ClassicFase6SkinMeta(id: 'wa_status', mode: 'story', label: 'Status WhatsApp', defaultAspectRatio: '9:16'),
    ClassicFase6SkinMeta(id: 'bereal_dual', mode: 'story', label: 'BeReal Dual Camera', defaultAspectRatio: '9:16'),
    ClassicFase6SkinMeta(id: 'story_views', mode: 'story', label: 'Daftar Penonton Story (Views)', defaultAspectRatio: '9:16'),
    ClassicFase6SkinMeta(id: 'ig_note', mode: 'story_notes', label: 'Instagram Notes Strip', defaultAspectRatio: '4:5'),
    ClassicFase6SkinMeta(id: 'ig_note_reply', mode: 'story_notes', label: 'Balas Instagram Note (Sheet)', defaultAspectRatio: '4:5'),
    ClassicFase6SkinMeta(id: 'tiktok_live', mode: 'live', label: 'TikTok Live (Solo / Co-Host)', defaultAspectRatio: '9:16'),
    ClassicFase6SkinMeta(id: 'ig_live', mode: 'live', label: 'Instagram Live', defaultAspectRatio: '9:16'),
    ClassicFase6SkinMeta(id: 'imessage_inbox', mode: 'inbox', label: 'Kotak Masuk iMessage', defaultAspectRatio: '4:5'),
    ClassicFase6SkinMeta(id: 'ig_inbox', mode: 'inbox', label: 'Kotak Masuk Instagram DM', defaultAspectRatio: '4:5'),
    ClassicFase6SkinMeta(id: 'x_dm_inbox', mode: 'inbox', label: 'Kotak Masuk DM X', defaultAspectRatio: '4:5'),
    ClassicFase6SkinMeta(id: 'gmail_thread', mode: 'corpo', label: 'Email Thread (Gmail)', defaultAspectRatio: '4:5'),
    ClassicFase6SkinMeta(id: 'teams_work_chat', mode: 'corpo', label: 'Work Chat (Microsoft Teams)', defaultAspectRatio: '4:5'),
  ];

  static final Map<String, ClassicFase6SkinMeta> _skinById = {
    for (final s in skins) s.id: s,
  };
  static final Map<String, String> _defaultSkinByMode = {
    for (final m in modeMetas) m.id: m.defaultSkin,
  };

  static bool isFase6Mode(String? mode) =>
      mode != null && _defaultSkinByMode.containsKey(mode.trim().toLowerCase());

  static String? defaultModeForSkin(String? rawSkin) {
    final norm = (rawSkin ?? '').trim().toLowerCase();
    if (norm.isEmpty || ClassicPanelTokens.isBannedSkin(norm)) return null;
    return _skinById[norm]?.mode;
  }

  static String normalizeSkin(String? rawSkin, {required String mode}) {
    final norm = (rawSkin ?? '').trim().toLowerCase();
    if (norm.isNotEmpty && !ClassicPanelTokens.isBannedSkin(norm)) {
      final hit = _skinById[norm];
      if (hit != null && hit.mode == mode) return hit.id;
    }
    return _defaultSkinByMode[mode] ?? 'x_profile';
  }

  static List<Map<String, String>> skinOptionsForMode(String mode) => skins
      .where((s) => s.mode == mode)
      .map((s) => {'id': s.id, 'label': s.label})
      .toList();

  static String sanitizeText(dynamic raw, {int maxLen = 2000}) {
    if (raw == null) return '';
    final cleaned = raw
        .toString()
        .replaceAll(RegExp(r'<script[\s\S]*?>[\s\S]*?</script>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<style[\s\S]*?>[\s\S]*?</style>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('\u2014', '-')
        .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'), '')
        .trim();
    return cleaned.length > maxLen ? cleaned.substring(0, maxLen) : cleaned;
  }

  static final RegExp _safeRelativeMediaKeyRegex = RegExp(
    r'^(?:episodes|avatars|banners|covers|classic|music|assets)/[A-Za-z0-9._/-]+$',
  );

  static String sanitizeMediaUrl(dynamic raw) {
    if (raw is! String) return '';
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > 2048) return '';
    if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(trimmed)) return '';
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('javascript:') ||
        lower.startsWith('vbscript:') ||
        lower.startsWith('file:') ||
        lower.startsWith('data:image/svg') ||
        lower.startsWith('data:text/') ||
        lower.startsWith('//')) {
      return '';
    }
    if (lower.startsWith('https://') ||
        lower.startsWith('http://') ||
        RegExp(r'^data:image\/(png|jpeg|jpg|webp|gif);base64,[a-z0-9+/=]+$', caseSensitive: false)
            .hasMatch(trimmed)) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      if (lower.startsWith('/proofs/') ||
          lower.startsWith('/private/') ||
          trimmed.contains('..') ||
          trimmed.contains('\\')) {
        return '';
      }
      return trimmed;
    }
    final normalizedKey = lower.startsWith('r2://')
        ? trimmed.substring(5).replaceFirst(RegExp(r'^/+'), '')
        : trimmed;
    if (normalizedKey.contains('..') ||
        normalizedKey.contains('\\') ||
        normalizedKey.contains('?') ||
        normalizedKey.contains('#') ||
        normalizedKey.contains(':')) {
      return '';
    }
    if (_safeRelativeMediaKeyRegex.hasMatch(normalizedKey)) {
      return trimmed;
    }
    return '';
  }

  static String resolveDisplayMediaUrl(dynamic raw) {
    final safe = sanitizeMediaUrl(raw);
    if (safe.isEmpty) return '';
    final lower = safe.toLowerCase();
    if (lower.startsWith('https://') ||
        lower.startsWith('http://') ||
        lower.startsWith('data:')) {
      return safe;
    }
    return ApiService.getImageUrl(safe);
  }

  static Map<String, dynamic> extractProfileDoc(Map<String, dynamic>? docJson) {
    final d = docJson ?? const <String, dynamic>{};
    final tierRaw = (d['verifiedTier'] ?? 'none').toString().toLowerCase();
    final verifiedTier =
        (tierRaw == 'blue' || tierRaw == 'gold' || tierRaw == 'grey') ? tierRaw : 'none';

    final rawHighlights = (d['highlights'] as List?) ?? const [];
    final highlights = rawHighlights
        .whereType<Map>()
        .take(maxHighlights)
        .map((h) => {
              'id': sanitizeText(h['id'] ?? ClassicStudioLogic.makeUid('hl'), maxLen: 40),
              'title': sanitizeText(h['title'] ?? 'Moment', maxLen: 28),
              'coverUrl': sanitizeMediaUrl(h['coverUrl']),
            })
        .toList();

    final rawGrid = (d['gridPhotos'] as List?) ?? const [];
    final gridPhotos = rawGrid
        .whereType<Map>()
        .take(maxGridPhotos)
        .map((g) => {
              'id': sanitizeText(g['id'] ?? ClassicStudioLogic.makeUid('gp'), maxLen: 40),
              'url': sanitizeMediaUrl(g['url']),
              'caption': sanitizeText(g['caption'], maxLen: 120),
              'isPinned': g['isPinned'] == true,
              'viewsText': sanitizeText(g['viewsText'] ?? '12.4K', maxLen: 24),
            })
        .toList();

    final displayName = sanitizeText(d['displayName'] ?? 'Kai Pratama', maxLen: 60);
    final handle = sanitizeText(d['handle'] ?? '@kaipratama', maxLen: 48);
    return {
      'characterKey': sanitizeText(d['characterKey'], maxLen: 64),
      'displayName': displayName.isEmpty ? 'Kai Pratama' : displayName,
      'handle': handle.isEmpty ? '@kaipratama' : handle,
      'avatarUrl': sanitizeMediaUrl(d['avatarUrl']),
      'bannerUrl': sanitizeMediaUrl(d['bannerUrl']),
      'verifiedTier': verifiedTier,
      'bio': sanitizeText(d['bio'] ?? 'Jakarta · Kopi & deadline jam 11.\nSemua tokoh di sini fiktif.', maxLen: 240),
      'locationText': sanitizeText(d['locationText'] ?? 'Jakarta Selatan', maxLen: 48),
      'linkText': sanitizeText(d['linkText'] ?? 'altverse.web.id', maxLen: 64),
      'joinedText': sanitizeText(d['joinedText'] ?? 'Bergabung Mei 2021', maxLen: 48),
      'followingCount': sanitizeText(d['followingCount'] ?? '142', maxLen: 20),
      'followersCount': sanitizeText(d['followersCount'] ?? '18.4K', maxLen: 20),
      'postsOrLikesCount': sanitizeText(d['postsOrLikesCount'] ?? '249K', maxLen: 20),
      'isFollowing': d['isFollowing'] == true,
      'highlights': highlights,
      'gridPhotos': gridPhotos,
      'pinnedText': sanitizeText(d['pinnedText'] ?? '', maxLen: 300),
    };
  }

  static Map<String, dynamic> extractStoryDoc(Map<String, dynamic>? docJson) {
    final d = docJson ?? const <String, dynamic>{};
    final rawViewers = (d['viewers'] as List?) ?? const [];
    final viewers = rawViewers
        .whereType<Map>()
        .take(maxViewers)
        .map((v) => {
              'id': sanitizeText(v['id'] ?? ClassicStudioLogic.makeUid('vw'), maxLen: 40),
              'name': sanitizeText(v['name'] ?? 'Penonton', maxLen: 48),
              'handle': sanitizeText(v['handle'] ?? '@user', maxLen: 40),
              'avatarUrl': sanitizeMediaUrl(v['avatarUrl']),
              'likedStory': v['likedStory'] == true,
              'repliedText': sanitizeText(v['repliedText'], maxLen: 120),
            })
        .toList();

    final name = sanitizeText(d['displayName'] ?? d['authorName'] ?? 'kaipratama', maxLen: 48);
    final rawCaption = d['caption'] ?? d['text'] ?? 'Hujan belum berhenti dari tadi sore.';
    final rawTime = d['timeAgo'] ?? d['timeText'] ?? '14m';
    final bgPreset = resolveClassicStoryBgPreset(d['bgPreset']).id;
    return {
      'characterKey': sanitizeText(d['characterKey'], maxLen: 64),
      'displayName': name.isEmpty ? 'kaipratama' : name,
      'authorName': name.isEmpty ? 'kaipratama' : name,
      'avatarUrl': sanitizeMediaUrl(d['avatarUrl']),
      'timeAgo': sanitizeText(rawTime, maxLen: 24),
      'timeText': sanitizeText(rawTime, maxLen: 24),
      'mediaUrl': sanitizeMediaUrl(d['mediaUrl']),
      'frontCameraUrl': sanitizeMediaUrl(d['frontCameraUrl']),
      'caption': sanitizeText(rawCaption, maxLen: 260),
      'text': sanitizeText(rawCaption, maxLen: 260),
      'bgPreset': bgPreset,
      'stickerText': sanitizeText(d['stickerText'], maxLen: 120),
      'musicTitle': sanitizeText(d['musicTitle'] ?? 'Lantas', maxLen: 64),
      'musicArtist': sanitizeText(d['musicArtist'] ?? 'Juicy Luicy', maxLen: 64),
      'locationTag': sanitizeText(d['locationTag'] ?? 'SCBD, Jakarta', maxLen: 48),
      'closeFriends': d['closeFriends'] == true,
      'viewCount': sanitizeText(d['viewCount'] ?? '84', maxLen: 16),
      'viewers': viewers,
    };
  }

  static Map<String, dynamic> extractStoryNotesDoc(Map<String, dynamic>? docJson) {
    final d = docJson ?? const <String, dynamic>{};
    final rawNotes = (d['notes'] as List?) ?? const [];
    final notes = rawNotes
        .whereType<Map>()
        .take(maxNotes)
        .map((n) => {
              'id': sanitizeText(n['id'] ?? ClassicStudioLogic.makeUid('nt'), maxLen: 40),
              'name': sanitizeText(n['name'] ?? 'Kontak', maxLen: 36),
              'avatarUrl': sanitizeMediaUrl(n['avatarUrl']),
              'note': sanitizeText(n['note'] ?? '...', maxLen: 90),
              'musicTitle': sanitizeText(n['musicTitle'], maxLen: 48),
              'isMe': n['isMe'] == true,
            })
        .toList();

    return {
      'headerHandle': sanitizeText(d['headerHandle'] ?? 'senakirana', maxLen: 48),
      'notes': notes,
      'targetName': sanitizeText(d['targetName'] ?? 'kaipratama', maxLen: 48),
      'targetAvatarUrl': sanitizeMediaUrl(d['targetAvatarUrl']),
      'targetNote': sanitizeText(d['targetNote'] ?? 'Ada yang masih melek?', maxLen: 120),
      'replyText': sanitizeText(d['replyText'] ?? 'Baru selesai rapat.', maxLen: 240),
      'replyTime': sanitizeText(d['replyTime'] ?? '23:42', maxLen: 20),
    };
  }

  static Map<String, dynamic> extractLiveDoc(Map<String, dynamic>? docJson) {
    final d = docJson ?? const <String, dynamic>{};
    final rawComments = (d['liveComments'] as List?) ?? const [];
    final liveComments = rawComments
        .whereType<Map>()
        .take(maxLiveComments)
        .map((c) => {
              'id': sanitizeText(c['id'] ?? ClassicStudioLogic.makeUid('lc'), maxLen: 40),
              'author': sanitizeText(c['author'] ?? 'penonton', maxLen: 40),
              'text': sanitizeText(c['text'] ?? '', maxLen: 160),
            })
        .toList();

    return {
      'hostName': sanitizeText(d['hostName'] ?? 'Kai Pratama', maxLen: 48),
      'hostHandle': sanitizeText(d['hostHandle'] ?? '@kaipratama', maxLen: 48),
      'hostAvatarUrl': sanitizeMediaUrl(d['hostAvatarUrl']),
      'coHostName': sanitizeText(d['coHostName'], maxLen: 48),
      'coHostAvatarUrl': sanitizeMediaUrl(d['coHostAvatarUrl']),
      'mainMediaUrl': sanitizeMediaUrl(d['mainMediaUrl']),
      'coHostMediaUrl': sanitizeMediaUrl(d['coHostMediaUrl']),
      'viewerCount': sanitizeText(d['viewerCount'] ?? '4.8K', maxLen: 16),
      'likeCount': sanitizeText(d['likeCount'] ?? '31.2K', maxLen: 16),
      'titleText': sanitizeText(d['titleText'] ?? 'Klarifikasi malam ini', maxLen: 120),
      'pinnedComment': sanitizeText(d['pinnedComment'], maxLen: 140),
      'liveComments': liveComments,
    };
  }

  static Map<String, dynamic> extractInboxDoc(Map<String, dynamic>? docJson) {
    final d = docJson ?? const <String, dynamic>{};
    final rawRows = (d['inboxRows'] as List?) ?? const [];
    final inboxRows = rawRows
        .whereType<Map>()
        .take(maxInboxRows)
        .map((r) {
          final rawUnread = r['unreadCount'];
          final unread = rawUnread is num ? rawUnread.toInt().clamp(0, 999) : 0;
          return {
            'id': sanitizeText(r['id'] ?? ClassicStudioLogic.makeUid('ib'), maxLen: 40),
            'name': sanitizeText(r['name'] ?? 'Kontak', maxLen: 48),
            'handle': sanitizeText(r['handle'], maxLen: 40),
            'avatarUrl': sanitizeMediaUrl(r['avatarUrl']),
            'preview': sanitizeText(r['preview'] ?? '', maxLen: 160),
            'timeText': sanitizeText(r['timeText'] ?? '21:15', maxLen: 24),
            'unreadCount': unread,
            'isMuted': r['isMuted'] == true,
            'isPinned': r['isPinned'] == true,
          };
        })
        .toList();

    return {
      'ownerHandle': sanitizeText(d['ownerHandle'] ?? 'senakirana', maxLen: 48),
      'unreadTotal': sanitizeText(d['unreadTotal'] ?? '3', maxLen: 12),
      'searchQuery': sanitizeText(d['searchQuery'], maxLen: 60),
      'inboxRows': inboxRows,
    };
  }

  static Map<String, dynamic> extractCorpoDoc(Map<String, dynamic>? docJson) {
    final d = docJson ?? const <String, dynamic>{};
    final rawEmails = (d['emails'] as List?) ?? const [];
    final emails = rawEmails
        .whereType<Map>()
        .take(maxEmails)
        .map((m) => {
              'id': sanitizeText(m['id'] ?? ClassicStudioLogic.makeUid('em'), maxLen: 40),
              'senderName': sanitizeText(m['senderName'] ?? 'Divisi HRD', maxLen: 60),
              'senderEmail': sanitizeText(m['senderEmail'] ?? 'hrd@niskala-fiktif.id', maxLen: 80),
              'recipientLine': sanitizeText(m['recipientLine'] ?? 'kepada saya', maxLen: 80),
              'timeText': sanitizeText(m['timeText'] ?? '09:14', maxLen: 32),
              'body': sanitizeText(m['body'] ?? '', maxLen: 1600),
              'attachmentName': sanitizeText(m['attachmentName'], maxLen: 80),
            })
        .toList();

    return {
      'subject': sanitizeText(d['subject'] ?? '[RAHASIA] Perubahan Susunan Tim Proyek', maxLen: 140),
      'labelTag': sanitizeText(d['labelTag'] ?? 'Kotak Masuk', maxLen: 32),
      'channelTitle': sanitizeText(d['channelTitle'] ?? '# divisi-kreatif', maxLen: 60),
      'teamName': sanitizeText(d['teamName'] ?? 'PT Niskala Digital Fiktif', maxLen: 60),
      'emails': emails,
    };
  }

  static Map<String, dynamic> createStarterPanel({
    required String mode,
    String? skin,
    List<ClassicCastMember> cast = const [],
    String theme = 'light',
    String watermarkText = ClassicPanelTokens.defaultWatermark,
    int sortOrder = 1,
  }) {
    final safeSkin = normalizeSkin(skin, mode: mode);
    final meta = _skinById[safeSkin];
    final ratio = meta?.defaultAspectRatio ?? '4:5';
    final first = cast.isNotEmpty ? cast.first : null;
    final second = cast.length > 1 ? cast[1] : first;

    final p1Name = first?.displayName ?? 'Kai Pratama';
    final p1Handle = first != null && first.handle.isNotEmpty
        ? '@${first.handle.replaceFirst(RegExp(r'^@'), '')}'
        : '@kaipratama';
    final p1Avatar = sanitizeMediaUrl(first?.avatarUrl);
    final p2Name = second?.displayName ?? 'Sena Kirana';
    final p2Handle = second != null && second.handle.isNotEmpty
        ? '@${second.handle.replaceFirst(RegExp(r'^@'), '')}'
        : '@senakirana';
    final p2Avatar = sanitizeMediaUrl(second?.avatarUrl);

    final doc = <String, dynamic>{
      'watermarkText': ClassicPanelTokens.clampWatermarkText(watermarkText),
      'showWatermark': true,
      'showStatusBar': true,
      'statusBar': {'time': '21:15', 'network': '5G', 'battery': 84},
    };

    if (mode == 'profile') {
      doc.addAll({
        'characterKey': first?.charKey ?? '',
        'displayName': p1Name,
        'handle': p1Handle,
        'avatarUrl': p1Avatar,
        'verifiedTier': first?.verifiedTier ?? 'none',
        'bio': 'Jakarta · Kopi hitam & deadline jam 11.\nSemua tokoh di sini fiktif.',
        'locationText': 'Jakarta Selatan',
        'linkText': 'altverse.web.id',
        'joinedText': 'Bergabung Mei 2021',
        'followingCount': '142',
        'followersCount': '18.4K',
        'postsOrLikesCount': '249K',
        'highlights': [
          {'id': ClassicStudioLogic.makeUid('hl'), 'title': 'Jakarta', 'coverUrl': ''},
          {'id': ClassicStudioLogic.makeUid('hl'), 'title': 'Kantor', 'coverUrl': ''},
          {'id': ClassicStudioLogic.makeUid('hl'), 'title': 'Malam', 'coverUrl': ''},
        ],
        'gridPhotos': [
          {'id': ClassicStudioLogic.makeUid('gp'), 'url': '', 'caption': 'Lantai 14 malam ini', 'isPinned': true, 'viewsText': '24.1K'},
          {'id': ClassicStudioLogic.makeUid('gp'), 'url': '', 'caption': 'Kopi kedua', 'viewsText': '11.8K'},
          {'id': ClassicStudioLogic.makeUid('gp'), 'url': '', 'caption': 'Pulang telat', 'viewsText': '9.4K'},
        ],
        'pinnedText': 'Jangan percaya semua yang kelihatan baik-baik saja di timeline.',
      });
    } else if (mode == 'story') {
      final isWaStatus = safeSkin == 'wa_status';
      final defaultCaption = safeSkin == 'bereal_dual'
          ? 'Terjebak lembur bareng orang yang salah.'
          : isWaStatus
              ? 'Kadang yang paling diam justru paling lama nunggu.'
              : 'Hujan belum berhenti dari tadi sore.';
      final defaultTime = isWaStatus ? 'Today, 23:12' : '14m';
      doc.addAll({
        'characterKey': first?.charKey ?? '',
        'displayName': p1Name,
        'authorName': p1Name,
        'avatarUrl': p1Avatar,
        'timeAgo': defaultTime,
        'timeText': defaultTime,
        'caption': defaultCaption,
        'text': defaultCaption,
        'bgPreset': isWaStatus ? 'senja' : 'malam',
        'musicTitle': 'Lantas',
        'musicArtist': 'Juicy Luicy',
        'locationTag': 'Sudirman, Jakarta',
        'closeFriends': safeSkin == 'ig_story',
        'viewCount': '84',
        'viewers': [
          {'id': ClassicStudioLogic.makeUid('vw'), 'name': p2Name, 'handle': p2Handle, 'avatarUrl': p2Avatar, 'likedStory': true},
          {'id': ClassicStudioLogic.makeUid('vw'), 'name': 'Raka Bagaskara', 'handle': '@rakabagas', 'avatarUrl': '', 'likedStory': false},
        ],
      });
    } else if (mode == 'story_notes') {
      doc.addAll({
        'headerHandle': p1Handle.replaceFirst(RegExp(r'^@'), ''),
        'targetName': p1Name,
        'targetAvatarUrl': p1Avatar,
        'targetNote': 'Ada yang masih melek di jam segini?',
        'replyText': 'Aku baru selesai rapat. Mau ketemu di bawah?',
        'replyTime': '23:42',
        'notes': [
          {'id': ClassicStudioLogic.makeUid('nt'), 'name': 'Catatan Anda', 'note': 'Jangan chat dulu.', 'isMe': true, 'avatarUrl': ''},
          {'id': ClassicStudioLogic.makeUid('nt'), 'name': p1Name, 'note': 'Butuh kopi.', 'musicTitle': 'Multo', 'avatarUrl': p1Avatar},
          {'id': ClassicStudioLogic.makeUid('nt'), 'name': p2Name, 'note': 'Pulang duluan ya.', 'avatarUrl': p2Avatar},
        ],
      });
    } else if (mode == 'live') {
      doc.addAll({
        'hostName': p1Name,
        'hostHandle': p1Handle,
        'hostAvatarUrl': p1Avatar,
        'coHostName': safeSkin == 'tiktok_live' ? p2Name : '',
        'coHostAvatarUrl': p2Avatar,
        'viewerCount': '4.8K',
        'likeCount': '31.2K',
        'titleText': 'Jawab rumor yang beredar hari ini',
        'pinnedComment': 'Mohon jaga komentar tetap kondusif ya guys.',
        'liveComments': [
          {'id': ClassicStudioLogic.makeUid('lc'), 'author': 'nabila.id', 'text': 'Beneran satu divisi sama dia?!'},
          {'id': ClassicStudioLogic.makeUid('lc'), 'author': 'dimas_k', 'text': 'Spill kronologi yang di parkiran dong'},
          {'id': ClassicStudioLogic.makeUid('lc'), 'author': 'tania.s', 'text': 'Ekspresinya tegang banget'},
        ],
      });
    } else if (mode == 'inbox') {
      doc.addAll({
        'ownerHandle': p2Handle.replaceFirst(RegExp(r'^@'), ''),
        'unreadTotal': '3',
        'searchQuery': '',
        'inboxRows': [
          {
            'id': ClassicStudioLogic.makeUid('ib'),
            'name': p1Name,
            'handle': p1Handle,
            'avatarUrl': p1Avatar,
            'preview': 'Jangan turun ke basement dulu sebelum aku chat.',
            'timeText': '23:41',
            'unreadCount': 2,
            'isPinned': true,
          },
          {
            'id': ClassicStudioLogic.makeUid('ib'),
            'name': p2Name,
            'handle': p2Handle,
            'avatarUrl': p2Avatar,
            'preview': 'File presentasi udah kupindah ke folder rahasia.',
            'timeText': '22:18',
            'unreadCount': 1,
          },
        ],
      });
    } else {
      doc.addAll({
        'subject': '[PENTING] Pergantian PIC Proyek Q4',
        'labelTag': 'Kotak Masuk',
        'channelTitle': '# tim-eksklusif',
        'teamName': 'PT Niskala Media Fiktif',
        'emails': [
          {
            'id': ClassicStudioLogic.makeUid('em'),
            'senderName': p1Name,
            'senderEmail': 'kai.pratama@niskala-fiktif.id',
            'recipientLine': 'kepada saya, Direksi',
            'timeText': '09:14',
            'body': 'Selamat pagi.\n\nMulai hari ini seluruh berkas tender dipindahkan ke akses terbatas.\n\nSalam,\n$p1Name',
            'attachmentName': 'Draft_Tender_Final_v3.pdf',
          },
        ],
      });
    }

    final forceDark = safeSkin == 'tiktok_live' || safeSkin == 'ig_live' || safeSkin == 'bereal_dual';
    return {
      'client_uid': ClassicStudioLogic.makeUid(mode),
      'sort_order': sortOrder,
      'mode': mode,
      'skin': safeSkin,
      'theme': forceDark ? 'dark' : (theme == 'dark' ? 'dark' : 'light'),
      'aspect_ratio': ratio,
      'needs_rerender': true,
      'doc_json': doc,
    };
  }

  static String _mapLegacyChatSkin(String? raw) {
    final s = (raw ?? '').trim().toLowerCase();
    if (s == 'wa' || s == 'whatsapp') return 'whatsapp';
    if (s == 'ig' || s == 'ig_dm' || s == 'instagram') return 'ig_dm';
    if (s == 'tele' || s == 'telegram') return 'telegram';
    if (s == 'line') return 'line';
    if (s == 'discord') return 'discord';
    if (s == 'kakao' || s == 'kakaotalk') return 'kakao';
    if (s == 'messenger' || s == 'fb') return 'messenger';
    return 'imessage_glass';
  }

  static List<Map<String, dynamic>> convertLegacyAuScriptToPanels(
    dynamic rawScript,
    List<ClassicCastMember> cast, {
    String watermarkText = ClassicPanelTokens.defaultWatermark,
  }) {
    var blocks = const <dynamic>[];
    if (rawScript is List) {
      blocks = rawScript;
    } else if (rawScript is Map && rawScript['blocks'] is List) {
      blocks = rawScript['blocks'] as List;
    } else if (rawScript is String && rawScript.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawScript);
        if (decoded is List) {
          blocks = decoded;
        } else if (decoded is Map && decoded['blocks'] is List) {
          blocks = decoded['blocks'] as List;
        }
      } catch (_) {
        return ClassicStudioLogic.parseOutlineDialogueLines(
          rawScript,
          cast,
          watermarkText: watermarkText,
        );
      }
    }

    final wm = ClassicPanelTokens.clampWatermarkText(watermarkText);
    final out = <Map<String, dynamic>>[];

    for (final rawBlock in blocks.take(100)) {
      if (rawBlock is! Map) continue;
      final b = rawBlock.cast<String, dynamic>();
      final rawType = (b['type'] ?? b['mode'] ?? '').toString().trim().toLowerCase();
      final theme = b['theme'] == 'dark' ? 'dark' : 'light';
      final order = out.length + 1;

      if (rawType == 'chat' || rawType == 'bubble' || b['messages'] is List) {
        final rawMsgs = b['messages'] is List
            ? (b['messages'] as List)
            : (b['text'] != null && b['text'].toString().trim().isNotEmpty
                ? [
                    {
                      'sender': b['sender'] ?? 'Tokoh',
                      'text': b['text'],
                      'time': b['time'] ?? '21:15',
                      'isMe': b['isMe'] == true ||
                          b['is_right'] == true ||
                          b['align'] == 'right' ||
                          b['side'] == 'right',
                    }
                  ]
                : const <dynamic>[]);
        final contactId = (b['characterId'] ??
                (cast.isNotEmpty ? cast.first.charKey : 'c_lead'))
            .toString();
        final msgs = rawMsgs.whereType<Map>().take(40).map((m) {
          final isMe = m['isMe'] == true ||
              m['is_right'] == true ||
              m['align'] == 'right' ||
              m['side'] == 'right';
          return {
            'id': ClassicStudioLogic.makeUid('lgm'),
            'kind': m['kind'] == 'separator' ? 'separator' : 'text',
            'senderId': isMe ? 'me' : contactId,
            'sender': sanitizeText(
              m['sender'] ?? (isMe ? 'Kamu' : 'Tokoh'),
              maxLen: 48,
            ),
            'text': sanitizeText(m['text'] ?? '', maxLen: 2000),
            'time': sanitizeText(m['time'] ?? '21:15', maxLen: 20),
            'isMe': isMe,
            'status': 'read',
          };
        }).toList();
        out.add({
          'client_uid': ClassicStudioLogic.makeUid('lg_chat'),
          'sort_order': order,
          'mode': 'chat',
          'skin': _mapLegacyChatSkin((b['skin'] ?? b['appStyle'])?.toString()),
          'theme': theme,
          'aspect_ratio': '4:5',
          'needs_rerender': true,
          'doc_json': {
            'contactId': contactId,
            'watermarkText': wm,
            'showWatermark': true,
            'showStatusBar': true,
            'statusBar': {'time': '21:15', 'network': '5G', 'battery': 82},
            'messages': msgs,
          },
        });
      } else if (rawType == 'twt' ||
          rawType == 'tweet' ||
          rawType == 'x' ||
          rawType == 'threads' ||
          rawType == 'ig' ||
          rawType == 'instagram' ||
          rawType == 'post') {
        final skin = rawType == 'threads'
            ? 'threads_post'
            : (rawType == 'ig' || rawType == 'instagram')
                ? 'instagram'
                : (b['skin']?.toString() ?? 'twitter');
        final p = ClassicStudioLogic.createStarterPostPanel(
          cast,
          skin: skin,
          aspectRatio: '4:5',
          watermarkText: wm,
        );
        p['sort_order'] = order;
        p['theme'] = theme;
        final doc = (p['doc_json'] as Map).cast<String, dynamic>();
        doc['authorName'] = sanitizeText(b['name'] ?? doc['authorName'], maxLen: 60);
        doc['authorHandle'] = sanitizeText(b['handle'] ?? doc['authorHandle'], maxLen: 48);
        doc['body'] = sanitizeText(b['text'] ?? b['caption'] ?? '', maxLen: 2000);
        out.add(p);
      } else if (rawType == 'narration' ||
          rawType == 'narrative' ||
          rawType == 'paper' ||
          rawType == 'prose' ||
          rawType == 'quote') {
        final p = ClassicStudioLogic.createStarterNarrationPanel(
          skin: rawType == 'quote' ? 'dark' : (b['skin']?.toString() ?? 'paper'),
          aspectRatio: '4:5',
          watermarkText: wm,
        );
        p['sort_order'] = order;
        p['theme'] = theme;
        final doc = (p['doc_json'] as Map).cast<String, dynamic>();
        doc['title'] = sanitizeText(b['title'] ?? '', maxLen: 120);
        doc['text'] = sanitizeText(b['text'] ?? b['body'] ?? '', maxLen: 2000);
        out.add(p);
      } else if (rawType == 'lockscreen' || rawType == 'notif') {
        final p = ClassicStudioLogic.createStarterLockscreenPanel(
          cast,
          aspectRatio: '4:5',
          watermarkText: wm,
        );
        p['sort_order'] = order;
        p['theme'] = theme;
        out.add(p);
      } else if (rawType == 'email' || rawType == 'gmail' || rawType == 'corpo') {
        final p = createStarterPanel(
          mode: 'corpo',
          skin: 'gmail_thread',
          cast: cast,
          theme: theme,
          watermarkText: wm,
          sortOrder: order,
        );
        final doc = (p['doc_json'] as Map).cast<String, dynamic>();
        doc['subject'] = sanitizeText(b['subject'] ?? doc['subject'], maxLen: 140);
        doc['emails'] = [
          {
            'id': ClassicStudioLogic.makeUid('lgem'),
            'senderName': sanitizeText(b['senderName'] ?? 'Pengirim', maxLen: 60),
            'senderEmail': sanitizeText(b['senderEmail'] ?? 'sender@fiktif.id', maxLen: 80),
            'recipientLine': 'kepada saya',
            'timeText': sanitizeText(b['timeText'] ?? '09:15', maxLen: 32),
            'body': sanitizeText(b['body'] ?? b['text'] ?? '', maxLen: 1600),
          },
        ];
        out.add(p);
      } else if (rawType == 'story' || rawType == 'ig_story') {
        final p = createStarterPanel(
          mode: 'story',
          skin: 'ig_story',
          cast: cast,
          theme: theme,
          watermarkText: wm,
          sortOrder: order,
        );
        (p['doc_json'] as Map)['caption'] = sanitizeText(b['caption'] ?? b['text'] ?? '', maxLen: 260);
        out.add(p);
      } else if (rawType == 'profile' || rawType == 'x_profile') {
        out.add(createStarterPanel(
          mode: 'profile',
          skin: 'x_profile',
          cast: cast,
          theme: theme,
          watermarkText: wm,
          sortOrder: order,
        ));
      } else if (rawType == 'image' || rawType == 'photo') {
        final url = sanitizeMediaUrl(b['url'] ?? b['image_url']);
        final p = ClassicStudioLogic.createStarterImagePanel(
          url,
          aspectRatio: '4:5',
          watermarkText: wm,
        );
        p['sort_order'] = order;
        p['theme'] = theme;
        out.add(p);
      }
    }

    return out;
  }

  static List<Map<String, dynamic>> extractTemplatesFromSettings(Map<String, dynamic>? settings) {
    final raw = settings?['panel_templates'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => m.cast<String, dynamic>())
        .where((t) =>
            t['mode'] is String &&
            t['skin'] is String &&
            !ClassicPanelTokens.isBannedSkin(t['skin']?.toString()))
        .take(maxSeriesTemplates)
        .map((t) => {
              'id': sanitizeText(t['id'] ?? ClassicStudioLogic.makeUid('tpl'), maxLen: 48),
              'name': sanitizeText(t['name'] ?? 'Template Panel', maxLen: 48),
              'mode': sanitizeText(t['mode'], maxLen: 32),
              'skin': sanitizeText(t['skin'], maxLen: 40),
              'theme': t['theme'] == 'dark' ? 'dark' : 'light',
              'aspect_ratio': ClassicPanelTokens.ratioSpec(t['aspect_ratio']?.toString()).ratio,
              'doc_json': ClassicStudioLogic.cloneMap(
                (t['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {},
              ),
              'saved_at': sanitizeText(t['saved_at'] ?? '', maxLen: 40),
            })
        .toList();
  }

  static Map<String, dynamic> savePanelAsTemplate(
    Map<String, dynamic>? settings,
    String templateName,
    Map<String, dynamic> panel,
  ) {
    final existing = extractTemplatesFromSettings(settings);
    final rawSkin = (panel['skin'] ?? 'imessage_glass').toString();
    final safeSkin = ClassicPanelTokens.isBannedSkin(rawSkin) ? 'imessage_glass' : rawSkin;
    final cleanDoc = ClassicStudioLogic.cloneMap(
      (panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {},
    )
      ..remove('panel_uid')
      ..remove('rendered_url');

    final entry = <String, dynamic>{
      'id': ClassicStudioLogic.makeUid('tpl'),
      'name': sanitizeText(templateName, maxLen: 48).isEmpty
          ? 'Template Panel'
          : sanitizeText(templateName, maxLen: 48),
      'mode': sanitizeText(panel['mode'] ?? 'chat', maxLen: 32),
      'skin': safeSkin,
      'theme': panel['theme'] == 'dark' ? 'dark' : 'light',
      'aspect_ratio': ClassicPanelTokens.ratioSpec(panel['aspect_ratio']?.toString()).ratio,
      'doc_json': cleanDoc,
      'saved_at': DateTime.now().toUtc().toIso8601String(),
    };

    var next = [entry, ...existing].take(maxSeriesTemplates).toList();
    while (next.length > 1 && utf8.encode(jsonEncode(next)).length > maxTemplatesBytes) {
      next = next.sublist(0, next.length - 1);
    }

    return {
      ...?settings,
      'panel_templates': next,
    };
  }

  static Map<String, dynamic> deleteTemplateFromSettings(
    Map<String, dynamic>? settings,
    String templateId,
  ) {
    final filtered = extractTemplatesFromSettings(settings)
        .where((t) => t['id'] != templateId)
        .toList();
    return {
      ...?settings,
      'panel_templates': filtered,
    };
  }

  static Map<String, dynamic> instantiateTemplate(
    Map<String, dynamic> template, {
    int sortOrder = 1,
  }) {
    final rawSkin = (template['skin'] ?? 'imessage_glass').toString();
    return {
      'client_uid': ClassicStudioLogic.makeUid('from_tpl'),
      'sort_order': sortOrder,
      'mode': (template['mode'] ?? 'chat').toString(),
      'skin': ClassicPanelTokens.isBannedSkin(rawSkin) ? 'imessage_glass' : rawSkin,
      'theme': template['theme'] == 'dark' ? 'dark' : 'light',
      'aspect_ratio': ClassicPanelTokens.ratioSpec(template['aspect_ratio']?.toString()).ratio,
      'needs_rerender': true,
      'doc_json': ClassicStudioLogic.cloneMap(
        (template['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
    };
  }

  static String buildPromoCaption({
    required String seriesTitle,
    required String episodeTitle,
    required int panelCount,
    String watermarkText = ClassicPanelTokens.defaultWatermark,
    List<String> hashtags = const ['AUIndonesia', 'Altverse', 'CeritaFiksi'],
  }) {
    final cleanSeries = sanitizeText(seriesTitle, maxLen: 120);
    final cleanEpisode = sanitizeText(episodeTitle, maxLen: 120);
    final wm = ClassicPanelTokens.clampWatermarkText(watermarkText);
    final tags = hashtags
        .take(8)
        .map((t) => '#${t.replaceAll(RegExp(r'^#+'), '').replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '')}')
        .where((t) => t.length > 1)
        .join(' ');

    return [
      '${cleanSeries.isEmpty ? 'AU Classic' : cleanSeries} - ${cleanEpisode.isEmpty ? 'Episode Baru' : cleanEpisode}',
      'Total $panelCount slide siap dibaca penuh di Altverse.',
      '',
      'Cerita fiksi · Dibuat di Altverse Studio ($wm)',
      if (tags.isNotEmpty) tags,
    ].join('\n');
  }

  static Uint8List buildPromoPackZipBytes({
    required String seriesTitle,
    required String episodeTitle,
    required List<ClassicPromoSlideBytes> slides,
    String watermarkText = ClassicPanelTokens.defaultWatermark,
    List<String> hashtags = const ['AUIndonesia', 'Altverse', 'CeritaFiksi'],
    bool useCleanFilenames = false,
    num? episodeNumber,
  }) {
    final archive = Archive();
    final sorted = [...slides]..sort((a, b) => a.index.compareTo(b.index));

    for (final s in sorted) {
      final ext = s.mimeType.contains('webp')
          ? 'webp'
          : (s.mimeType.contains('jpeg') || s.mimeType.contains('jpg'))
              ? 'jpg'
              : 'png';
      final name = useCleanFilenames
          ? buildClassicExportFilename(
              slideIndex: s.index,
              episodeNumber: episodeNumber,
              episodeTitle: episodeTitle,
              seriesTitle: seriesTitle,
              ext: ext,
            )
          : 'slide-${s.index.toString().padLeft(2, '0')}.$ext';
      archive.addFile(ArchiveFile(name, s.bytes.length, s.bytes));
    }

    final captionBytes = utf8.encode(buildPromoCaption(
      seriesTitle: seriesTitle,
      episodeTitle: episodeTitle,
      panelCount: sorted.length,
      watermarkText: watermarkText,
      hashtags: hashtags,
    ));
    archive.addFile(ArchiveFile('caption-promo.txt', captionBytes.length, captionBytes));

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }
}
