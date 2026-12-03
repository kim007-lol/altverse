import 'dart:convert';
import 'dart:math';

import 'classic_panel_tokens.dart';

export 'classic_export_helpers.dart';

const double classicFontScaleMin = 0.80;
const double classicFontScaleMax = 1.35;
const double classicFontScaleStep = 0.05;
const double classicFontScaleDefault = 1.0;

double clampClassicFontScale(num? value) {
  if (value == null) return classicFontScaleDefault;
  final d = value.toDouble();
  if (!d.isFinite) return classicFontScaleDefault;
  final clamped = d.clamp(classicFontScaleMin, classicFontScaleMax).toDouble();
  return (clamped * 100).round() / 100.0;
}

double stepClassicFontScale(num? current, int deltaSteps) {
  final base = clampClassicFontScale(current);
  return clampClassicFontScale(base + deltaSteps * classicFontScaleStep);
}

class ClassicPovSyncResult {
  const ClassicPovSyncResult({
    required this.panels,
    required this.changedPanelUids,
    required this.changedCount,
  });

  final List<Map<String, dynamic>> panels;
  final List<String> changedPanelUids;
  final int changedCount;
}

ClassicPovSyncResult syncAllChatPanelsToPov({
  required List<Map<String, dynamic>> panels,
  required List<ClassicCastMember> cast,
  required String povCharKey,
  String? primaryPartnerKey,
  String? previousPovCharKey,
}) => ClassicStudioLogic.syncAllChatPanelsToPov(
  panels: panels,
  cast: cast,
  povCharKey: povCharKey,
  primaryPartnerKey: primaryPartnerKey,
  previousPovCharKey: previousPovCharKey,
);

class ClassicCastMember {
  const ClassicCastMember({
    required this.charKey,
    required this.displayName,
    this.fullName = '',
    this.handle = '',
    this.avatarUrl = '',
    this.avatarColor = '#6366F1',
    this.verifiedTier = 'none',
    this.roleColor = '#38BDF8',
    this.roleTag = '',
    this.isProtagonist = false,
    this.gender = 'unspecified',
    this.defaultTheme = 'auto',
    this.contactAliases = const {},
  });

  final String charKey;
  final String displayName;
  final String fullName;
  final String handle;
  final String avatarUrl;
  final String avatarColor;
  final String verifiedTier;
  final String roleColor;
  final String roleTag;
  final bool isProtagonist;
  final String gender;
  final String defaultTheme;
  final Map<String, String> contactAliases;

  factory ClassicCastMember.fromJson(Map<String, dynamic> json) {
    final name = (json['display_name'] ?? json['name'] ?? 'Karakter')
        .toString();
    final key = (json['char_key'] ?? json['id'] ?? name).toString();
    final rawAliases = json['contact_aliases'] ?? json['contactAliases'];
    final aliases = <String, String>{};
    if (rawAliases is Map) {
      for (final entry in rawAliases.entries) {
        final ck = entry.key.toString().trim();
        final cv = (entry.value ?? '').toString().trim();
        if (ck.isNotEmpty && cv.isNotEmpty) aliases[ck] = cv;
      }
    }
    final rawGender = (json['gender'] ?? 'unspecified').toString().toLowerCase();
    final safeGender = rawGender == 'female' || rawGender == 'male'
        ? rawGender
        : 'unspecified';
    final rawTheme = (json['default_theme'] ?? json['defaultTheme'] ?? 'auto')
        .toString()
        .toLowerCase();
    final safeTheme = rawTheme == 'light' || rawTheme == 'dark'
        ? rawTheme
        : 'auto';

    return ClassicCastMember(
      charKey: key,
      displayName: name,
      fullName: (json['full_name'] ?? json['fullName'] ?? '').toString(),
      handle: (json['handle'] ?? name).toString().replaceFirst(
        RegExp(r'^@'),
        '',
      ),
      avatarUrl: (json['avatar_url'] ?? json['avatarUrl'] ?? '').toString(),
      avatarColor: (json['avatar_color'] ?? json['avatarColor'] ?? '#6366F1')
          .toString(),
      verifiedTier: (json['verified_tier'] ?? json['verifiedTier'] ?? 'none')
          .toString(),
      roleColor: (json['role_color'] ?? json['roleColor'] ?? '#38BDF8')
          .toString(),
      roleTag: (json['role_tag'] ?? json['roleTag'] ?? '').toString(),
      isProtagonist:
          json['is_protagonist'] == true || json['isProtagonist'] == true,
      gender: safeGender,
      defaultTheme: safeTheme,
      contactAliases: aliases,
    );
  }

  ClassicCastMember copyWith({
    String? displayName,
    String? fullName,
    String? handle,
    String? avatarUrl,
    String? avatarColor,
    String? verifiedTier,
    String? roleColor,
    String? roleTag,
    bool? isProtagonist,
    String? gender,
    String? defaultTheme,
    Map<String, String>? contactAliases,
  }) {
    return ClassicCastMember(
      charKey: charKey,
      displayName: displayName ?? this.displayName,
      fullName: fullName ?? this.fullName,
      handle: handle ?? this.handle,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      avatarColor: avatarColor ?? this.avatarColor,
      verifiedTier: verifiedTier ?? this.verifiedTier,
      roleColor: roleColor ?? this.roleColor,
      roleTag: roleTag ?? this.roleTag,
      isProtagonist: isProtagonist ?? this.isProtagonist,
      gender: gender ?? this.gender,
      defaultTheme: defaultTheme ?? this.defaultTheme,
      contactAliases: contactAliases ?? this.contactAliases,
    );
  }

  Map<String, dynamic> toStorageJson() => {
    'char_key': charKey,
    'display_name': displayName,
    'full_name': fullName,
    'handle': handle,
    'avatar_url': avatarUrl,
    'avatar_color': avatarColor,
    'verified_tier': verifiedTier,
    'role_color': roleColor,
    'role_tag': roleTag,
    'is_protagonist': isProtagonist,
    'gender': gender,
    'default_theme': defaultTheme,
    'contact_aliases': contactAliases,
  };
}

class ClassicChatMessage {
  const ClassicChatMessage({
    required this.id,
    this.kind = 'text',
    this.senderId = '',
    this.sender = '',
    required this.text,
    this.time = '',
    required this.isMe,
    this.bubbleColor = 'auto',
    this.status = 'read',
    this.edited = false,
    this.photos = const [],
    this.voiceDuration = '',
    this.replyToSender = '',
    this.replyToText = '',
    this.reaction = '',
    this.storyReply,
  });

  final String id;
  final String kind;
  final String senderId;
  final String sender;
  final String text;
  final String time;
  final bool isMe;
  final String bubbleColor;
  final String status;
  final bool edited;
  final List<String> photos;
  final String voiceDuration;
  final String replyToSender;
  final String replyToText;
  final String reaction;
  final Map<String, dynamic>? storyReply;

  factory ClassicChatMessage.fromMap(Map<String, dynamic> map) {
    final rawPhotos = map['photos'];
    final rawBubbleColor = (map['bubbleColor'] ?? 'auto').toString();
    final safeBubbleColor =
        rawBubbleColor == 'blue' ||
            rawBubbleColor == 'green' ||
            rawBubbleColor == 'gray'
        ? rawBubbleColor
        : 'auto';
    return ClassicChatMessage(
      id: (map['id'] ?? '').toString(),
      kind: (map['kind'] ?? 'text').toString(),
      senderId: (map['senderId'] ?? map['sender_id'] ?? '').toString(),
      sender: (map['sender'] ?? '').toString(),
      text: (map['text'] ?? '').toString(),
      time: (map['time'] ?? '').toString(),
      isMe: map['isMe'] == true || map['is_me'] == true,
      bubbleColor: safeBubbleColor,
      status: (map['status'] ?? 'read').toString(),
      edited: map['edited'] == true,
      photos: rawPhotos is List
          ? rawPhotos.map((e) => e.toString()).take(6).toList()
          : const [],
      voiceDuration: (map['voiceDuration'] ?? '').toString(),
      replyToSender: (map['replyToSender'] ?? '').toString(),
      replyToText: (map['replyToText'] ?? '').toString(),
      reaction: (map['reaction'] ?? '').toString(),
      storyReply: ClassicStudioLogic.sanitizeStoryReply(map['storyReply']),
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'kind': kind,
    if (senderId.isNotEmpty) 'senderId': senderId,
    if (sender.isNotEmpty) 'sender': sender,
    'text': text,
    if (time.isNotEmpty) 'time': time,
    'isMe': isMe,
    if (bubbleColor != 'auto') 'bubbleColor': bubbleColor,
    'status': status,
    if (edited) 'edited': true,
    if (photos.isNotEmpty) 'photos': photos,
    if (voiceDuration.isNotEmpty) 'voiceDuration': voiceDuration,
    if (replyToSender.isNotEmpty) 'replyToSender': replyToSender,
    if (replyToText.isNotEmpty) 'replyToText': replyToText,
    if (reaction.isNotEmpty) 'reaction': reaction,
    if (storyReply != null) 'storyReply': storyReply,
  };
}

class SocialTextToken {
  const SocialTextToken({required this.text, required this.highlight});

  final String text;
  final bool highlight;
}

class BubbleBurstShape {
  const BubbleBurstShape({
    required this.isFirstInBurst,
    required this.isLastInBurst,
    required this.showTail,
    required this.showSenderName,
    required this.isBreakItem,
  });

  final bool isFirstInBurst;
  final bool isLastInBurst;
  final bool showTail;
  final bool showSenderName;
  final bool isBreakItem;
}

class ClassicSplitResult {
  const ClassicSplitResult({
    required this.currentUpdated,
    required this.nextSlide,
  });

  final Map<String, dynamic> currentUpdated;
  final Map<String, dynamic> nextSlide;
}

class ClassicUndoStack<T> {
  ClassicUndoStack(
    this.present, {
    this.maxSteps = 25,
    List<T>? past,
    List<T>? future,
  }) : past = past ?? const [],
       future = future ?? const [];

  final List<T> past;
  final T present;
  final List<T> future;
  final int maxSteps;

  ClassicUndoStack<T> push(T next) {
    final cap = max(20, maxSteps);
    final combined = [...past, present];
    final trimmed = combined.length > cap
        ? combined.sublist(combined.length - cap)
        : combined;
    return ClassicUndoStack<T>(
      next,
      maxSteps: cap,
      past: trimmed,
      future: const [],
    );
  }

  ClassicUndoStack<T> undo() {
    if (past.isEmpty) return this;
    final cap = max(20, maxSteps);
    final prev = past.last;
    final nextFuture = [present, ...future];
    return ClassicUndoStack<T>(
      prev,
      maxSteps: cap,
      past: past.sublist(0, past.length - 1),
      future: nextFuture.length > cap ? nextFuture.sublist(0, cap) : nextFuture,
    );
  }

  ClassicUndoStack<T> redo() {
    if (future.isEmpty) return this;
    final cap = max(20, maxSteps);
    final next = future.first;
    final combined = [...past, present];
    return ClassicUndoStack<T>(
      next,
      maxSteps: cap,
      past: combined.length > cap
          ? combined.sublist(combined.length - cap)
          : combined,
      future: future.sublist(1),
    );
  }
}

class ClassicStudioLogic {
  ClassicStudioLogic._();

  static final Random _rng = Random();

  static const Map<String, Map<String, dynamic>> statusBarPresets = {
    'pagi_0941': {
      'time': '09:41',
      'network': '5G',
      'battery': 100,
      'carrier': '',
    },
    'malam_2115': {
      'time': '21:15',
      'network': 'Wi-Fi',
      'battery': 78,
      'carrier': '',
    },
    'tengah_malam_2359': {
      'time': '23:59',
      'network': 'LTE',
      'battery': 34,
      'carrier': '',
    },
    'lowbat_07': {
      'time': '01:42',
      'network': '5G',
      'battery': 7,
      'carrier': 'Hemat Daya',
    },
  };

  static const Set<String> _meAliases = {
    'kamu',
    'aku',
    'me',
    'gw',
    'gue',
    'saya',
    'anda',
  };

  static String makeUid([String prefix = 'uid']) {
    final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final salt = _rng.nextInt(99999).toRadixString(36);
    return '${prefix}_${ts}_$salt';
  }

  static ClassicCastMember resolveParticipant(
    List<ClassicCastMember> cast,
    String? charKey, {
    Map<String, String>? overrides,
  }) {
    final key = (charKey ?? '').trim();
    ClassicCastMember? matched;
    for (final c in cast) {
      if (c.charKey == key ||
          (key.isNotEmpty &&
              c.displayName.toLowerCase() == key.toLowerCase())) {
        matched = c;
        break;
      }
    }

    final map = overrides ?? const <String, String>{};
    final override =
        (matched != null ? map[matched.charKey]?.trim() : null) ??
        (key.isNotEmpty ? map[key]?.trim() : null) ??
        '';

    if (matched == null) {
      return ClassicCastMember(
        charKey: key.isEmpty ? 'c_unknown' : key,
        displayName: override.isNotEmpty
            ? override
            : (key.isEmpty ? 'Karakter' : key),
      );
    }

    return matched.copyWith(
      displayName: override.isNotEmpty ? override : matched.displayName,
    );
  }

  static String _senderKey(ClassicChatMessage msg) {
    if (msg.kind == 'separator' || msg.kind == 'call_pill') return '__break__';
    if (msg.isMe) return '__me__';
    final id = msg.senderId.isNotEmpty ? msg.senderId : msg.sender;
    return 'other:${id.toLowerCase()}';
  }

  static List<BubbleBurstShape> computeGroupedBubbleShapes(
    List<ClassicChatMessage> messages,
  ) {
    return List<BubbleBurstShape>.generate(messages.length, (i) {
      final key = _senderKey(messages[i]);
      if (key == '__break__') {
        return const BubbleBurstShape(
          isFirstInBurst: false,
          isLastInBurst: false,
          showTail: false,
          showSenderName: false,
          isBreakItem: true,
        );
      }
      final prev = i > 0 ? _senderKey(messages[i - 1]) : '';
      final next = i < messages.length - 1 ? _senderKey(messages[i + 1]) : '';
      final isFirst = prev != key;
      final isLast = next != key;
      return BubbleBurstShape(
        isFirstInBurst: isFirst,
        isLastInBurst: isLast,
        showTail: isLast && messages[i].kind != 'typing',
        showSenderName: !messages[i].isMe && isFirst,
        isBreakItem: false,
      );
    });
  }

  static Map<String, dynamic> cloneMap(Map<String, dynamic> src) =>
      jsonDecode(jsonEncode(src)) as Map<String, dynamic>;

  static Map<String, dynamic> duplicatePanel(Map<String, dynamic> panel) {
    final copy = cloneMap(panel);
    for (final key in [
      'id',
      'panel_uid',
      'doc_hash',
      'rendered_hash',
      'rendered_doc_hash',
      'render_r2_key',
      'render_status',
      'render_width',
      'render_height',
      'rendered_image_url',
    ]) {
      copy.remove(key);
    }
    return copy
      ..['client_uid'] = makeUid('dup')
      ..['needs_rerender'] = true;
  }

  static int groupMemberCount(Map<String, dynamic> doc) {
    final keys = <String>{
      for (final key in (doc['participantKeys'] as List? ?? []))
        key.toString().trim(),
      if (doc['contactId'] != null) doc['contactId'].toString().trim(),
    }..remove('');
    for (final row in (doc['messages'] as List? ?? []).whereType<Map>()) {
      if (['separator', 'call_pill'].contains(row['kind'])) continue;
      final senderId = row['senderId']?.toString().trim() ?? '';
      final key = senderId.isNotEmpty
          ? senderId
          : row['isMe'] == true
          ? 'me'
          : row['sender']?.toString().trim() ?? '';
      if (key.isNotEmpty) keys.add(key);
    }
    return keys.length;
  }

  static ClassicSplitResult splitMessagesToNewSlide(
    Map<String, dynamic> panel,
    int splitAtIndex, {
    bool carryLastContext = true,
  }) {
    final doc = cloneMap(
      (panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? {},
    );
    final rawMsgs = (doc['messages'] as List?) ?? const [];
    final msgs = rawMsgs
        .whereType<Map>()
        .map((m) => m.cast<String, dynamic>())
        .toList();

    final upper = max(1, msgs.length - 1);
    final idx = splitAtIndex.clamp(1, upper);
    final head = msgs.sublist(0, min(idx, msgs.length));
    final tail = idx < msgs.length
        ? msgs.sublist(idx)
        : <Map<String, dynamic>>[];

    final carried = <Map<String, dynamic>>[];
    if (carryLastContext && head.isNotEmpty) {
      final ctx = cloneMap(head.last);
      ctx['id'] = makeUid('ctx');
      carried.add(ctx);
    }

    final currentDoc = cloneMap(doc)..['messages'] = head;
    final nextDoc = cloneMap(doc)..['messages'] = [...carried, ...tail];
    final status = (nextDoc['statusBar'] as Map?)?.cast<String, dynamic>();
    if (status != null) {
      final parts = '${status['time'] ?? '21:15'}'.split(':');
      if (parts.length == 2) {
        final minute =
            ((int.tryParse(parts[0]) ?? 0) * 60 +
                (int.tryParse(parts[1]) ?? 0) +
                1) %
            1440;
        nextDoc['statusBar'] = {
          ...status,
          'time':
              '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}',
        };
      }
    }

    final rawSkin = (panel['skin'] ?? 'imessage_glass').toString();
    final safeSkin = ClassicPanelTokens.isBannedSkin(rawSkin)
        ? 'imessage_glass'
        : rawSkin;

    final currentUpdated = {
      ...cloneMap(panel),
      'needs_rerender': true,
      'doc_json': currentDoc,
    };

    final nextSlide = {
      'client_uid': makeUid('split'),
      'sort_order': ((panel['sort_order'] as int?) ?? 1) + 1,
      'mode': (panel['mode'] ?? 'chat').toString(),
      'skin': safeSkin,
      'theme': panel['theme'] == 'dark' ? 'dark' : 'light',
      'aspect_ratio': (panel['aspect_ratio'] ?? '4:5').toString(),
      'needs_rerender': true,
      'doc_json': nextDoc,
    };

    return ClassicSplitResult(
      currentUpdated: currentUpdated,
      nextSlide: nextSlide,
    );
  }

  static List<Map<String, dynamic>> parseOutlineDialogueLines(
    String rawOutline,
    List<ClassicCastMember> cast, {
    int messagesPerSlide = 6,
    String defaultSkin = 'imessage_glass',
    String theme = 'light',
    String aspectRatio = '4:5',
    String defaultTime = '21:15',
    String? watermarkText,
  }) {
    final safe = rawOutline.length > 5000
        ? rawOutline.substring(0, 5000)
        : rawOutline;
    final lines = safe
        .split(RegExp(r'\r?\n'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (lines.isEmpty) return const [];

    final chunk = messagesPerSlide.clamp(1, 40);
    final skin = ClassicPanelTokens.isBannedSkin(defaultSkin)
        ? 'imessage_glass'
        : defaultSkin;
    final ratio = ClassicPanelTokens.ratioSpec(aspectRatio).ratio;

    final parsed = <Map<String, dynamic>>[];
    final nonMeSet = <String>{};

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final match = RegExp(r'^\[?([^:\]]{1,40})\]?:\s*(.+)$').firstMatch(line);
      if (match == null) {
        parsed.add({
          'id': makeUid('ol_$i'),
          'kind': 'separator',
          'senderId': 'system',
          'sender': 'Narasi',
          'text': line.length > 2000 ? line.substring(0, 2000) : line,
          'isMe': false,
        });
        continue;
      }

      final speaker = match.group(1)!.trim().replaceFirst(RegExp(r'^@'), '');
      final rawText = match.group(2)!.trim();
      final body = rawText.length > 2000 ? rawText.substring(0, 2000) : rawText;
      if (_meAliases.contains(speaker.toLowerCase())) {
        parsed.add({
          'id': makeUid('ol_$i'),
          'kind': 'text',
          'senderId': 'me',
          'sender': speaker,
          'text': body,
          'time': defaultTime,
          'isMe': true,
          'status': 'read',
        });
        continue;
      }

      ClassicCastMember? found;
      for (final c in cast) {
        if (c.displayName.toLowerCase() == speaker.toLowerCase() ||
            c.handle.toLowerCase() == speaker.toLowerCase() ||
            c.charKey.toLowerCase() == speaker.toLowerCase()) {
          found = c;
          break;
        }
      }
      final senderId =
          found?.charKey ??
          'ext_${speaker.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '_')}';
      nonMeSet.add(senderId);

      parsed.add({
        'id': makeUid('ol_$i'),
        'kind': 'text',
        'senderId': senderId,
        'sender': found?.displayName ?? speaker,
        'text': body,
        'time': defaultTime,
        'isMe': false,
      });
    }

    final primaryContact = nonMeSet.isNotEmpty
        ? nonMeSet.first
        : (cast.isNotEmpty ? cast.first.charKey : 'c_lead');
    final isGroup = nonMeSet.length > 1;
    final slides = <Map<String, dynamic>>[];

    for (var i = 0; i < parsed.length; i += chunk) {
      final slice = parsed.sublist(i, min(i + chunk, parsed.length));
      slides.add({
        'client_uid': makeUid('slide_${slides.length + 1}'),
        'sort_order': slides.length + 1,
        'mode': 'chat',
        'skin': skin,
        'theme': theme == 'dark' ? 'dark' : 'light',
        'aspect_ratio': ratio,
        'needs_rerender': true,
        'doc_json': {
          'contactId': primaryContact,
          'isGroup': isGroup,
          if (isGroup) 'groupName': 'Grup Chat',
          'participantKeys': nonMeSet.toList(),
          'statusBar': statusBarPresets['malam_2115']!,
          'watermarkText': ClassicPanelTokens.clampWatermarkText(watermarkText),
          'messages': slice,
        },
      });
    }
    return slides;
  }

  static Map<String, dynamic> fromServerPanel(
    Map<String, dynamic> raw, {
    String fallbackRatio = '4:5',
  }) {
    final docRaw = raw['doc_json'];
    final Map<String, dynamic> docObj = docRaw is Map
        ? cloneMap(docRaw.cast<String, dynamic>())
        : (docRaw is String && docRaw.isNotEmpty
              ? (jsonDecode(docRaw) as Map).cast<String, dynamic>()
              : <String, dynamic>{});
    final uid = (raw['panel_uid'] ?? raw['client_uid'] ?? makeUid('p'))
        .toString();
    final ratio = ClassicPanelTokens.ratioSpec(
      (docObj['aspectRatio'] ?? raw['aspect_ratio'] ?? fallbackRatio)
          .toString(),
    ).ratio;
    final theme = (docObj['theme'] == 'dark' || raw['theme'] == 'dark')
        ? 'dark'
        : 'light';
    final r2Key = (raw['render_r2_key'] ?? '').toString();
    final status = (raw['render_status'] ?? 'pending').toString();

    return {
      'id': raw['id'],
      'panel_uid': uid,
      'client_uid': raw['client_uid'] ?? uid,
      'sort_order': (raw['position'] as num?)?.toInt() ?? 1,
      'source_kind': (raw['source_kind'] ?? 'studio').toString(),
      'mode': (raw['mode'] ?? 'chat').toString(),
      'skin': (raw['skin'] ?? 'imessage_glass').toString(),
      'theme': theme,
      'aspect_ratio': ratio,
      'doc_hash': (raw['doc_hash'] ?? '').toString(),
      'rendered_doc_hash': (raw['rendered_doc_hash'] ?? '').toString(),
      'render_r2_key': r2Key,
      'render_status': status,
      'needs_rerender': status != 'rendered' || r2Key.isEmpty,
      'doc_json': {...docObj, 'theme': theme, 'aspectRatio': ratio},
    };
  }

  static List<Map<String, dynamic>> findDirtyPanels(
    List<Map<String, dynamic>> panels,
  ) {
    return panels.where((p) {
      if (p['needs_rerender'] == true) return true;
      final status = (p['render_status'] ?? '').toString();
      if (status.isNotEmpty && status != 'rendered') return true;
      final imgUrl = (p['render_r2_key'] ?? p['rendered_image_url'] ?? '')
          .toString();
      final rHash = (p['rendered_doc_hash'] ?? p['rendered_hash'] ?? '')
          .toString();
      final dHash = (p['doc_hash'] ?? '').toString();
      if (imgUrl.isEmpty || rHash.isEmpty) return true;
      if (dHash.isNotEmpty && dHash != rHash) return true;
      return false;
    }).toList();
  }

  static Map<String, dynamic>? sanitizeStoryReply(dynamic raw) {
    if (raw is! Map) return null;
    final m = raw.cast<String, dynamic>();
    final rawPlatform = (m['platform'] ?? 'ig_story')
        .toString()
        .trim()
        .toLowerCase();
    final platform = rawPlatform == 'wa_status' ? 'wa_status' : 'ig_story';
    final authorName = (m['authorName'] ?? '').toString().trim();
    final caption = (m['caption'] ?? '').toString().trim();
    final imageUrl = _sanitizeImagePathOrUrl(
      (m['imageUrl'] ?? m['storyReplyImageUrl'] ?? '').toString(),
    );
    final rawBg = (m['bgPreset'] ?? 'senja').toString().trim().toLowerCase();
    const validPresets = {'senja', 'fajar', 'malam', 'laut', 'mawar', 'abu'};
    final bgPreset = validPresets.contains(rawBg) ? rawBg : 'senja';
    if (authorName.isEmpty && caption.isEmpty && imageUrl.isEmpty) {
      return null;
    }
    return <String, dynamic>{
      'platform': platform,
      'authorName': authorName.length > 48
          ? authorName.substring(0, 48)
          : authorName,
      'caption': caption.length > 200 ? caption.substring(0, 200) : caption,
      if (imageUrl.isNotEmpty) 'imageUrl': imageUrl,
      'bgPreset': bgPreset,
    };
  }

  static const int maxXHomeFeedPosts = 6;

  static const List<Map<String, String>> postSkins = [
    {'id': 'twitter', 'label': 'X / Twitter'},
    {'id': 'x_home', 'label': 'Beranda X (Multi-Post)'},
    {'id': 'threads_post', 'label': 'Threads'},
    {'id': 'instagram', 'label': 'Instagram Feed'},
    {'id': 'facebook', 'label': 'Facebook Wall'},
    {'id': 'tiktok_post', 'label': 'TikTok Video'},
  ];

  static String normalizePostSkin(String? raw) {
    if (raw == null) return 'twitter';
    if (ClassicPanelTokens.isBannedSkin(raw)) return 'twitter';
    switch (raw.trim().toLowerCase()) {
      case 'twitter':
      case 'twitter_x':
      case 'x':
        return 'twitter';
      case 'x_home':
        return 'x_home';
      case 'threads_post':
      case 'threads':
        return 'threads_post';
      case 'instagram':
      case 'ig_post':
        return 'instagram';
      case 'facebook':
        return 'facebook';
      case 'tiktok_post':
        return 'tiktok_post';
      default:
        return 'twitter';
    }
  }

  static String formatCompactMetric(dynamic raw) {
    if (raw == null) return '0';
    if (raw is num && raw.isFinite) {
      final val = raw.clamp(0, double.infinity).toDouble();
      if (val >= 1000000) {
        return '${(val / 1000000).toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}M';
      }
      if (val >= 1000) {
        return '${(val / 1000).toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}K';
      }
      return val.round().toString();
    }
    final s = raw.toString().trim();
    if (s.isEmpty) return '0';
    final asNum = num.tryParse(s);
    if (asNum != null) return formatCompactMetric(asNum);
    if (RegExp(r'^\d+(?:[.,]\d+)?\s*[kmbKMB]$').hasMatch(s)) {
      return s.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    }
    return '0';
  }

  static List<SocialTextToken> parseSocialTextTokens(String text) {
    if (text.isEmpty) return const [];
    final regex = RegExp(r'(#[A-Za-z0-9_\u00C0-\u024F]+|@[A-Za-z0-9_.]+)');
    final out = <SocialTextToken>[];
    var cursor = 0;
    for (final m in regex.allMatches(text)) {
      if (m.start > cursor) {
        out.add(
          SocialTextToken(
            text: text.substring(cursor, m.start),
            highlight: false,
          ),
        );
      }
      out.add(SocialTextToken(text: m.group(0) ?? '', highlight: true));
      cursor = m.end;
    }
    if (cursor < text.length) {
      out.add(SocialTextToken(text: text.substring(cursor), highlight: false));
    }
    return out;
  }

  static Map<String, dynamic> createStarterPostPanel(
    List<ClassicCastMember> cast, {
    String skin = 'twitter',
    String aspectRatio = '4:5',
    String watermarkText = ClassicPanelTokens.defaultWatermark,
  }) {
    final safeSkin = normalizePostSkin(skin);
    final contactId = cast.isNotEmpty ? cast.first.charKey : 'c_lead';
    final second = cast.length > 1 ? cast[1] : (cast.isNotEmpty ? cast.first : null);
    final first = cast.isNotEmpty ? cast.first : null;
    final p1Name = first?.displayName ?? 'Kai Pratama';
    final p1Handle = first != null && first.handle.isNotEmpty
        ? first.handle.replaceFirst(RegExp(r'^@'), '')
        : 'kaipratama';
    final p2Name = second?.displayName ?? 'Sena Kirana';
    final p2Handle = second != null && second.handle.isNotEmpty
        ? second.handle.replaceFirst(RegExp(r'^@'), '')
        : 'senakirana';

    return {
      'client_uid': makeUid('post'),
      'sort_order': 1,
      'mode': 'post',
      'skin': safeSkin,
      'theme': safeSkin == 'tiktok_post' ? 'dark' : 'light',
      'aspect_ratio': ClassicPanelTokens.ratioSpec(aspectRatio).ratio,
      'needs_rerender': true,
      'doc_json': {
        'contactId': contactId,
        'statusBar': statusBarPresets['malam_2115']!,
        'watermarkText': ClassicPanelTokens.clampWatermarkText(watermarkText),
        'postText': 'Ada yang lihat dia jalan sendirian tadi malam? #AULokal',
        'time': '21:15',
        'date': 'Hari ini',
        'location': safeSkin == 'instagram' ? 'Senopati, Jakarta' : '',
        'musicTitle': safeSkin == 'tiktok_post'
            ? 'Original Sound - Cast OST'
            : '',
        if (safeSkin == 'x_home') ...{
          'tab': 'for_you',
          'feedPosts': [
            {
              'id': makeUid('xfp'),
              'authorId': first?.charKey ?? 'c_lead',
              'authorName': p1Name,
              'authorHandle': p1Handle,
              'avatarUrl': first?.avatarUrl ?? '',
              'verifiedTier': first?.verifiedTier ?? 'blue',
              'time': '12m',
              'text': 'Jam 11 malam masih di kantor dan lift lantai 14 mati lagi. #JakartaMalam',
              'imageUrl': '',
              'replies': '18',
              'reposts': '42',
              'likes': '310',
              'views': '4.2K',
            },
            {
              'id': makeUid('xfp'),
              'authorId': second?.charKey ?? 'c_second',
              'authorName': p2Name,
              'authorHandle': p2Handle,
              'avatarUrl': second?.avatarUrl ?? '',
              'verifiedTier': second?.verifiedTier ?? 'none',
              'time': '38m',
              'text': 'Kadang orang yang paling tenang justru lagi nutupin sesuatu.',
              'imageUrl': '',
              'replies': '9',
              'reposts': '64',
              'likes': '528',
              'views': '6.8K',
            },
            {
              'id': makeUid('xfp'),
              'authorId': '',
              'authorName': 'Info Jakarta Selatan',
              'authorHandle': 'jakselupdate',
              'avatarUrl': '',
              'verifiedTier': 'gold',
              'time': '1h',
              'text': 'Hujan deras terpantau di kawasan Sudirman hingga Senopati malam ini.',
              'imageUrl': '',
              'replies': '24',
              'reposts': '112',
              'likes': '1.4K',
              'views': '28K',
            },
          ],
        },
        'metrics': {
          'likes': 12400,
          'reposts': 3200,
          'comments': 42,
          'views': 185000,
          'bookmarks': 890,
        },
        'replies': <Map<String, dynamic>>[],
      },
    };
  }

  static Map<String, dynamic> upsertPostReply(
    Map<String, dynamic> docJson,
    Map<String, dynamic> reply,
  ) {
    final existingRaw = (docJson['replies'] as List?) ?? const [];
    final existing = existingRaw
        .whereType<Map>()
        .map((r) => Map<String, dynamic>.from(r.cast<String, dynamic>()))
        .toList();
    final rep = {
      ...reply,
      'id': (reply['id'] ?? makeUid('rep')).toString(),
      'text': (reply['text'] ?? '').toString(),
      'likes': formatCompactMetric(reply['likes'] ?? '14'),
    };
    final idx = existing.indexWhere((r) => r['id'] == rep['id']);
    if (idx >= 0) {
      existing[idx] = rep;
    } else if (existing.length < 20) {
      existing.add(rep);
    }
    return {...cloneMap(docJson), 'replies': existing};
  }

  static const int maxNotificationsPerPanel = 8;
  static const int maxCallParticipants = 6;

  static const List<Map<String, String>> narrationSkins = [
    {'id': 'light', 'label': 'Apple Notes Putih'},
    {'id': 'dark', 'label': 'Dark Cinematic'},
    {'id': 'sticky_yellow', 'label': 'Sticky Note Kuning'},
    {'id': 'paper', 'label': 'Kertas Novel Hangat'},
    {'id': 'ruled_paper', 'label': 'Kertas Buku Bergaris'},
    {'id': 'kraft_paper', 'label': 'Kertas Cokelat Kraft'},
    {'id': 'crumpled_paper', 'label': 'Kertas Putih Kusut'},
    {'id': 'creative_bg', 'label': 'Kanvas Foto Estetik'},
  ];

  static const List<Map<String, String>> callSkins = [
    {'id': 'ios_audio', 'label': 'iOS Audio Call'},
    {'id': 'ios_video', 'label': 'FaceTime Video'},
    {'id': 'group_facetime', 'label': 'Group FaceTime (<=6)'},
    {'id': 'discord_call', 'label': 'Discord Voice Channel'},
  ];

  static String normalizeNarrationSkin(String? raw) {
    if (raw == null) return 'paper';
    if (ClassicPanelTokens.isBannedSkin(raw)) return 'paper';
    switch (raw.trim().toLowerCase()) {
      case 'light':
      case 'notes_light':
        return 'light';
      case 'dark':
      case 'notes_dark':
        return 'dark';
      case 'sticky_yellow':
        return 'sticky_yellow';
      case 'paper':
      case 'novel_paper':
        return 'paper';
      case 'ruled_paper':
        return 'ruled_paper';
      case 'kraft_paper':
        return 'kraft_paper';
      case 'crumpled_paper':
        return 'crumpled_paper';
      case 'creative_bg':
      case 'photo_canvas':
        return 'creative_bg';
      default:
        return 'paper';
    }
  }

  static String normalizeCallSkin(String? raw) {
    if (raw == null) return 'ios_audio';
    if (ClassicPanelTokens.isBannedSkin(raw)) return 'ios_audio';
    switch (raw.trim().toLowerCase()) {
      case 'ios_audio':
        return 'ios_audio';
      case 'ios_video':
        return 'ios_video';
      case 'group_facetime':
      case 'group_call':
        return 'group_facetime';
      case 'discord_call':
        return 'discord_call';
      default:
        return 'ios_audio';
    }
  }

  static String sanitizeSafeMediaUrl(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return '';
    final lower = s.toLowerCase();
    if (lower.startsWith('javascript:') ||
        lower.startsWith('vbscript:') ||
        lower.startsWith('data:image/svg') ||
        lower.contains('\n') ||
        lower.contains('\r')) {
      return '';
    }
    if (s.startsWith('/') ||
        lower.startsWith('https://') ||
        lower.startsWith('http://')) {
      return s;
    }
    return '';
  }

  static Map<String, dynamic> extractNarrationDoc(
    Map<String, dynamic>? docJson,
  ) {
    final d = docJson ?? const <String, dynamic>{};
    final rawStyle = (d['fontStyle'] ?? 'sans').toString();
    final fontStyle = rawStyle == 'serif' || rawStyle == 'mono'
        ? rawStyle
        : 'sans';
    final rawSize = (d['fontSize'] ?? 'md').toString();
    final fontSizeTier = rawSize == 'sm' || rawSize == 'lg' || rawSize == 'xl'
        ? rawSize
        : 'md';
    final fontSizePx = fontSizeTier == 'sm'
        ? 14.0
        : fontSizeTier == 'lg'
        ? 20.0
        : fontSizeTier == 'xl'
        ? 24.0
        : 17.0;
    final rawAlign = (d['textAlign'] ?? 'center').toString();
    final textAlign = rawAlign == 'left' || rawAlign == 'right'
        ? rawAlign
        : 'center';
    final rawParas = d['paragraphs'] is List
        ? (d['paragraphs'] as List)
              .map((e) => (e ?? '').toString())
              .join('\n\n')
        : (d['paragraphs'] ?? d['text'] ?? d['body'] ?? '').toString();
    final photosRaw = d['photos'] is List ? (d['photos'] as List) : const [];
    final photos = photosRaw
        .map((e) => sanitizeSafeMediaUrl(e?.toString()))
        .where((s) => s.isNotEmpty)
        .take(6)
        .toList();
    return {
      'sceneHeader': (d['sceneHeader'] ?? '').toString(),
      'title': (d['title'] ?? '').toString(),
      'text': rawParas.length > 2000 ? rawParas.substring(0, 2000) : rawParas,
      'fontStyle': fontStyle,
      'fontSize': fontSizeTier,
      'fontSizePx': fontSizePx,
      'textAlign': textAlign,
      'bold': d['bold'] == true,
      'italic': d['italic'] == true,
      'highlightColor': (d['highlightColor'] ?? 'none').toString(),
      'backgroundImage': sanitizeSafeMediaUrl(d['backgroundImage']?.toString()),
      'photos': photos,
    };
  }

  static Map<String, dynamic> extractLockscreenDoc(
    Map<String, dynamic>? docJson,
  ) {
    final d = docJson ?? const <String, dynamic>{};
    final rawNotifs = d['notifications'] is List
        ? (d['notifications'] as List)
        : const [];
    final notifications = <Map<String, dynamic>>[];
    for (final item in rawNotifs) {
      if (item is! Map) continue;
      if (notifications.length >= maxNotificationsPerPanel) break;
      final appRaw = (item['app'] ?? 'imessage').toString().toLowerCase();
      final app =
          (appRaw == 'whatsapp' ||
              appRaw == 'instagram' ||
              appRaw == 'x' ||
              appRaw == 'tiktok')
          ? appRaw
          : 'imessage';
      final rawText = (item['text'] ?? '').toString();
      notifications.add({
        'id': (item['id'] ?? 'n_${notifications.length + 1}').toString(),
        'app': app,
        'senderId':
            (item['senderId'] ?? item['sender'] ?? d['contactId'] ?? 'c_lead')
                .toString(),
        'text': rawText.length > 2000 ? rawText.substring(0, 2000) : rawText,
        'time': (item['time'] ?? 'sekarang').toString(),
      });
    }
    final mp = (d['musicPlayer'] is Map)
        ? (d['musicPlayer'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final progress = ((mp['progress'] as num?)?.toDouble() ?? 0.65).clamp(
      0.1,
      1.0,
    );
    return {
      'wallpaperPreset': (d['wallpaperPreset'] ?? 'midnight').toString(),
      'wallpaperUrl': sanitizeSafeMediaUrl(d['wallpaperUrl']?.toString()),
      'lockTime': (d['lockTime'] ?? '09:41').toString(),
      'lockDate': (d['lockDate'] ?? 'Sabtu, 9 November').toString(),
      'showDynamicIsland': d['showDynamicIsland'] != false,
      'showLockIcon': d['showLockIcon'] != false,
      'musicPlayer': {
        'enabled': mp['enabled'] == true,
        'title': (mp['title'] ?? 'Midnight Rain').toString(),
        'artist': (mp['artist'] ?? 'Altverse OST').toString(),
        'progress': progress,
      },
      'notifications': notifications,
    };
  }

  static Map<String, dynamic> extractCallDoc(Map<String, dynamic>? docJson) {
    final d = docJson ?? const <String, dynamic>{};
    final rawKeys = d['participantKeys'] is List
        ? (d['participantKeys'] as List)
        : const [];
    final participantKeys = rawKeys
        .map((e) => (e ?? '').toString().trim())
        .where((s) => s.isNotEmpty)
        .take(maxCallParticipants)
        .toList();
    final rawCaption = (d['caption'] ?? d['text'] ?? '').toString();
    return {
      'contactId':
          (d['contactId'] ??
                  (participantKeys.isNotEmpty
                      ? participantKeys.first
                      : 'c_lead'))
              .toString(),
      'participantKeys': participantKeys,
      'callStatus': (d['callStatus'] ?? 'Terhubung').toString(),
      'callDuration': (d['callDuration'] ?? '04:12').toString(),
      'channelName': (d['channelName'] ?? '#voice-lounge').toString(),
      'caption': rawCaption.length > 2000
          ? rawCaption.substring(0, 2000)
          : rawCaption,
      'micMuted': d['micMuted'] == true,
      'speakerOn': d['speakerOn'] != false,
    };
  }

  static Map<String, dynamic> createStarterNarrationPanel({
    String skin = 'paper',
    String aspectRatio = '4:5',
    String watermarkText = ClassicPanelTokens.defaultWatermark,
  }) {
    final safeSkin = normalizeNarrationSkin(skin);
    return {
      'client_uid': makeUid('nar'),
      'sort_order': 1,
      'mode': 'narration',
      'skin': safeSkin,
      'theme': (safeSkin == 'dark' || safeSkin == 'creative_bg')
          ? 'dark'
          : 'light',
      'aspect_ratio': ClassicPanelTokens.ratioSpec(aspectRatio).ratio,
      'needs_rerender': true,
      'doc_json': {
        'statusBar': statusBarPresets['malam_2115']!,
        'watermarkText': ClassicPanelTokens.clampWatermarkText(watermarkText),
        'sceneHeader': 'BAGIAN 01 · MALAM HUJAN',
        'paragraphs':
            'Di stasiun yang mulai sepi, hanya bunyi rintik hujan yang menemani langkah mereka.',
        'fontStyle': 'serif',
        'fontSize': 'lg',
        'textAlign': 'center',
        'highlightColor': 'none',
      },
    };
  }

  static Map<String, dynamic> createStarterLockscreenPanel(
    List<ClassicCastMember> cast, {
    String aspectRatio = '4:5',
    String watermarkText = ClassicPanelTokens.defaultWatermark,
  }) {
    final firstKey = cast.isNotEmpty ? cast.first.charKey : 'c_lead';
    return {
      'client_uid': makeUid('lock'),
      'sort_order': 1,
      'mode': 'lockscreen',
      'skin': 'ios_lockscreen',
      'theme': 'dark',
      'aspect_ratio': ClassicPanelTokens.ratioSpec(aspectRatio).ratio,
      'needs_rerender': true,
      'doc_json': {
        'contactId': firstKey,
        'statusBar': statusBarPresets['malam_2115']!,
        'watermarkText': ClassicPanelTokens.clampWatermarkText(watermarkText),
        'wallpaperPreset': 'midnight',
        'lockTime': '23:59',
        'lockDate': 'Sabtu, 9 November',
        'showDynamicIsland': true,
        'musicPlayer': {
          'enabled': true,
          'title': 'Hujan di Stasiun',
          'artist': 'Altverse OST',
          'progress': 0.62,
        },
        'notifications': [
          {
            'id': makeUid('notif'),
            'app': 'imessage',
            'senderId': firstKey,
            'text': 'Aku sudah di depan gerbang selatan ya.',
            'time': 'Baru saja',
          },
        ],
      },
    };
  }

  static Map<String, dynamic> createStarterCallPanel(
    List<ClassicCastMember> cast, {
    String skin = 'ios_audio',
    String aspectRatio = '4:5',
    String watermarkText = ClassicPanelTokens.defaultWatermark,
  }) {
    final safeSkin = normalizeCallSkin(skin);
    final keys = cast.take(maxCallParticipants).map((c) => c.charKey).toList();
    return {
      'client_uid': makeUid('call'),
      'sort_order': 1,
      'mode': 'call',
      'skin': safeSkin,
      'theme': 'dark',
      'aspect_ratio': ClassicPanelTokens.ratioSpec(aspectRatio).ratio,
      'needs_rerender': true,
      'doc_json': {
        'contactId': keys.isNotEmpty ? keys.first : 'c_lead',
        'participantKeys': keys.isNotEmpty ? keys : ['c_lead'],
        'statusBar': statusBarPresets['malam_2115']!,
        'watermarkText': ClassicPanelTokens.clampWatermarkText(watermarkText),
        'callStatus': 'Terhubung',
        'callDuration': '04:12',
        'channelName': '#voice-lounge',
        'caption': '',
        'speakerOn': true,
      },
    };
  }

  static Map<String, dynamic> upsertLockscreenNotification(
    Map<String, dynamic> docJson,
    Map<String, dynamic> notif,
  ) {
    final existingRaw = (docJson['notifications'] as List?) ?? const [];
    final existing = existingRaw
        .whereType<Map>()
        .map((n) => Map<String, dynamic>.from(n.cast<String, dynamic>()))
        .toList();
    final rawText = (notif['text'] ?? '').toString();
    final item = {
      ...notif,
      'id': (notif['id'] ?? makeUid('notif')).toString(),
      'text': rawText.length > 2000 ? rawText.substring(0, 2000) : rawText,
    };
    final idx = existing.indexWhere((n) => n['id'] == item['id']);
    if (idx >= 0) {
      existing[idx] = item;
    } else if (existing.length < maxNotificationsPerPanel) {
      existing.add(item);
    }
    return {...cloneMap(docJson), 'notifications': existing};
  }

  static Map<String, dynamic> reorderLockscreenNotification(
    Map<String, dynamic> docJson,
    int fromIdx,
    int toIdx,
  ) {
    final rawList = (docJson['notifications'] as List?) ?? const [];
    final list = rawList
        .whereType<Map>()
        .map((n) => Map<String, dynamic>.from(n.cast<String, dynamic>()))
        .toList();
    if (fromIdx < 0 ||
        toIdx < 0 ||
        fromIdx >= list.length ||
        toIdx >= list.length ||
        fromIdx == toIdx) {
      return cloneMap(docJson);
    }
    final item = list.removeAt(fromIdx);
    list.insert(toIdx, item);
    return {...cloneMap(docJson), 'notifications': list};
  }

  static const int maxCollagePhotos = 4;

  static const List<Map<String, String>> imageSkins = [
    {'id': 'upload_image', 'label': 'Foto Upload + Crop/Filter'},
    {'id': 'photo_collage', 'label': 'Kolase 2-4 Foto'},
    {'id': 'cover_title', 'label': 'Cover & Kartu Judul Part'},
  ];

  static const List<Map<String, String>> photoEffects = [
    {'id': 'none', 'label': 'Normal'},
    {'id': 'flashback_sepia', 'label': 'Flashback Sepia'},
    {'id': 'film_grain', 'label': 'Film Grain'},
    {'id': 'cold_blue', 'label': 'Cold Blue'},
  ];

  static String normalizeImageSkin(String? raw) {
    if (raw == null) return 'upload_image';
    final key = raw.trim().toLowerCase();
    if (key.isEmpty || ClassicPanelTokens.isBannedSkin(key)) {
      return 'upload_image';
    }
    if (key == 'photo_collage' || key == 'collage') return 'photo_collage';
    if (key == 'cover_title' || key == 'cover') return 'cover_title';
    return 'upload_image';
  }

  static String normalizePhotoEffect(String? raw) {
    final key = (raw ?? 'none').trim().toLowerCase();
    if (key == 'flashback_sepia' || key == 'film_grain' || key == 'cold_blue') {
      return key;
    }
    return 'none';
  }

  static Map<String, double> clampCropTransform(Map<String, dynamic>? raw) {
    double toFinite(dynamic val, double fallback) {
      if (val is num && val.isFinite) return val.toDouble();
      final parsed = double.tryParse(val?.toString() ?? '');
      return (parsed != null && parsed.isFinite) ? parsed : fallback;
    }

    final map = raw ?? const <String, dynamic>{};
    final x = toFinite(map['x'], 0.0).clamp(-0.5, 0.5).toDouble();
    final y = toFinite(map['y'], 0.0).clamp(-0.5, 0.5).toDouble();
    final zoom = toFinite(map['zoom'], 1.0).clamp(1.0, 3.0).toDouble();
    return {
      'x': double.parse(x.toStringAsFixed(3)),
      'y': double.parse(y.toStringAsFixed(3)),
      'zoom': double.parse(zoom.toStringAsFixed(2)),
    };
  }

  static String _sanitizeImagePathOrUrl(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return '';
    final safe = sanitizeSafeMediaUrl(s);
    if (safe.isNotEmpty) return safe;
    final lower = s.toLowerCase();
    if (lower.contains('..') ||
        lower.contains('\\') ||
        lower.contains(':') ||
        lower.endsWith('.svg') ||
        lower.contains('\n') ||
        lower.contains('\r')) {
      return '';
    }
    return s;
  }

  static Map<String, dynamic> extractImageSlideDoc(
    Map<String, dynamic>? docJson,
  ) {
    final d = docJson ?? const <String, dynamic>{};
    final layoutRaw = (d['collageLayout'] ?? '2_h').toString().toLowerCase();
    final collageLayout =
        (layoutRaw == '2_v' || layoutRaw == '3_grid' || layoutRaw == '4_grid')
        ? layoutRaw
        : '2_h';

    final rawPhotos = d['photos'] is List ? (d['photos'] as List) : const [];
    final photos = <String>[];
    for (final p in rawPhotos) {
      final clean = _sanitizeImagePathOrUrl(p?.toString());
      if (clean.isNotEmpty) {
        photos.add(clean);
        if (photos.length >= maxCollagePhotos) break;
      }
    }

    final rawImage = (d['imageUrl'] ?? d['r2Key'] ?? d['backgroundImage'] ?? '')
        .toString();
    final partLabel = (d['partLabel'] ?? '').toString();
    final title = (d['title'] ?? '').toString();
    final subtitle = (d['subtitle'] ?? '').toString();
    final caption = (d['caption'] ?? '').toString();

    return {
      'imageUrl': _sanitizeImagePathOrUrl(rawImage),
      'photos': photos,
      'collageLayout': collageLayout,
      'effect': normalizePhotoEffect(d['effect']?.toString()),
      'crop': clampCropTransform(
        d['crop'] is Map ? (d['crop'] as Map).cast<String, dynamic>() : null,
      ),
      'partLabel': partLabel.length > 60
          ? partLabel.substring(0, 60)
          : partLabel,
      'title': title.length > 140 ? title.substring(0, 140) : title,
      'subtitle': subtitle.length > 300 ? subtitle.substring(0, 300) : subtitle,
      'caption': caption.length > 500 ? caption.substring(0, 500) : caption,
      'accentColor': (d['accentColor'] ?? '#38BDF8').toString(),
    };
  }

  static Map<String, dynamic> createStarterImagePanel(
    String imageUrl, {
    String aspectRatio = '4:5',
    String watermarkText = ClassicPanelTokens.defaultWatermark,
  }) {
    final spec = ClassicPanelTokens.ratioSpec(aspectRatio);
    return {
      'client_uid': makeUid('img'),
      'sort_order': 1,
      'source_kind': 'upload',
      'mode': 'image',
      'skin': 'upload_image',
      'theme': 'dark',
      'aspect_ratio': spec.ratio,
      'needs_rerender': true,
      'doc_json': {
        'statusBar': Map<String, dynamic>.from(statusBarPresets['malam_2115']!),
        'watermarkText': ClassicPanelTokens.clampWatermarkText(watermarkText),
        'imageUrl': _sanitizeImagePathOrUrl(imageUrl),
        'caption': '',
        'effect': 'none',
        'crop': {'x': 0.0, 'y': 0.0, 'zoom': 1.0},
      },
    };
  }

  static Map<String, dynamic> createStarterCollagePanel({
    String collageLayout = '3_grid',
    String aspectRatio = '4:5',
    String watermarkText = ClassicPanelTokens.defaultWatermark,
  }) {
    final spec = ClassicPanelTokens.ratioSpec(aspectRatio);
    return {
      'client_uid': makeUid('col'),
      'sort_order': 1,
      'source_kind': 'studio',
      'mode': 'image',
      'skin': 'photo_collage',
      'theme': 'dark',
      'aspect_ratio': spec.ratio,
      'needs_rerender': true,
      'doc_json': {
        'statusBar': Map<String, dynamic>.from(statusBarPresets['malam_2115']!),
        'watermarkText': ClassicPanelTokens.clampWatermarkText(watermarkText),
        'collageLayout': collageLayout,
        'photos': <String>[],
        'caption': 'Momen di malam hujan',
        'effect': 'none',
      },
    };
  }

  static Map<String, dynamic> createStarterCoverPanel({
    String partLabel = 'PART 01',
    String title = 'Malam Tanpa Pulang',
    String aspectRatio = '4:5',
    String watermarkText = ClassicPanelTokens.defaultWatermark,
  }) {
    final spec = ClassicPanelTokens.ratioSpec(aspectRatio);
    return {
      'client_uid': makeUid('cov'),
      'sort_order': 1,
      'source_kind': 'studio',
      'mode': 'image',
      'skin': 'cover_title',
      'theme': 'dark',
      'aspect_ratio': spec.ratio,
      'needs_rerender': true,
      'doc_json': {
        'statusBar': Map<String, dynamic>.from(statusBarPresets['malam_2115']!),
        'watermarkText': ClassicPanelTokens.clampWatermarkText(watermarkText),
        'partLabel': partLabel,
        'title': title,
        'subtitle': 'Geser kanan untuk mulai membaca',
        'effect': 'none',
        'crop': {'x': 0.0, 'y': 0.0, 'zoom': 1.0},
        'accentColor': '#38BDF8',
      },
    };
  }

  static Map<String, dynamic> switchPanelModeOrSkin(
    Map<String, dynamic> panel, {
    required String mode,
    required String skin,
  }) {
    final doc = cloneMap(
      (panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? {},
    );
    final normMode = mode.trim().toLowerCase();
    final String safeSkin;
    if (normMode == 'post') {
      safeSkin = normalizePostSkin(skin);
    } else if (normMode == 'narration') {
      safeSkin = normalizeNarrationSkin(skin);
    } else if (normMode == 'lockscreen') {
      safeSkin = 'ios_lockscreen';
    } else if (normMode == 'call') {
      safeSkin = normalizeCallSkin(skin);
    } else if (normMode == 'image') {
      safeSkin = normalizeImageSkin(skin);
    } else {
      safeSkin = ClassicPanelTokens.isBannedSkin(skin)
          ? 'imessage_glass'
          : skin;
    }

    if (normMode == 'post' &&
        (doc['postText'] == null || doc['postText'].toString().isEmpty)) {
      final msgs = (doc['messages'] as List?) ?? const [];
      if (msgs.isNotEmpty && msgs.first is Map) {
        doc['postText'] = ((msgs.first as Map)['text'] ?? '').toString();
      } else if ((doc['paragraphs'] ?? '').toString().isNotEmpty) {
        doc['postText'] = doc['paragraphs'].toString();
      }
    } else if (normMode == 'narration' &&
        (doc['paragraphs'] == null || doc['paragraphs'].toString().isEmpty)) {
      if ((doc['postText'] ?? '').toString().isNotEmpty) {
        doc['paragraphs'] = doc['postText'].toString();
      }
    } else if (normMode == 'chat' &&
        (doc['messages'] == null || (doc['messages'] as List).isEmpty)) {
      doc['messages'] = [
        {
          'id': makeUid('m'),
          'kind': 'text',
          'senderId': (doc['contactId'] ?? 'c_lead').toString(),
          'sender': 'Karakter',
          'text': (doc['postText'] ?? doc['paragraphs'] ?? 'Pesan baru...')
              .toString(),
          'time': '21:15',
          'isMe': false,
        },
      ];
    }

    return {
      ...cloneMap(panel),
      'mode': normMode,
      'skin': safeSkin,
      'needs_rerender': true,
      'doc_json': doc,
    };
  }

  static Map<String, dynamic> moveChatMessage(
    Map<String, dynamic> docJson,
    int fromIdx,
    int toIdx,
  ) {
    final rawMsgs = (docJson['messages'] as List?) ?? const [];
    final list = rawMsgs
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m.cast<String, dynamic>()))
        .toList();
    if (fromIdx < 0 ||
        toIdx < 0 ||
        fromIdx >= list.length ||
        toIdx >= list.length ||
        fromIdx == toIdx) {
      return cloneMap(docJson);
    }
    final moved = list.removeAt(fromIdx);
    list.insert(toIdx, moved);
    return {...cloneMap(docJson), 'messages': list};
  }

  static double clampFontScale(num? value) => clampClassicFontScale(value);

  static ClassicPovSyncResult syncAllChatPanelsToPov({
    required List<Map<String, dynamic>> panels,
    required List<ClassicCastMember> cast,
    required String povCharKey,
    String? primaryPartnerKey,
    String? previousPovCharKey,
  }) {
    final targetPov = povCharKey.trim();
    ClassicCastMember? povChar;
    for (final c in cast) {
      if (c.charKey == targetPov) {
        povChar = c;
        break;
      }
    }
    if (povChar == null) {
      return ClassicPovSyncResult(
        panels: panels.map(cloneMap).toList(),
        changedPanelUids: const [],
        changedCount: 0,
      );
    }

    final cleanPartner = (primaryPartnerKey ?? '').trim();
    final effectivePartnerOverride =
        cleanPartner.isNotEmpty && cleanPartner != targetPov
        ? cleanPartner
        : '';
    final prevPov = (previousPovCharKey ?? '').trim();

    // Prefer explicit viewer->target aliases stored on povChar; fall back to
    // target->viewer aliases stored across cast members when povChar has none.
    final resolvedAliases = <String, String>{};
    for (final entry in povChar.contactAliases.entries) {
      final ck = entry.key.trim();
      final cv = entry.value.trim();
      if (ck.isNotEmpty && cv.isNotEmpty && ck != targetPov) {
        resolvedAliases[ck] = cv;
      }
    }
    if (resolvedAliases.isEmpty) {
      for (final member in cast) {
        if (member.charKey == targetPov) continue;
        final alias = (member.contactAliases[targetPov] ?? '').trim();
        if (alias.isNotEmpty) {
          resolvedAliases[member.charKey] = alias;
        }
      }
    }

    final castByKey = {for (final c in cast) c.charKey: c};
    final updatedPanels = <Map<String, dynamic>>[];
    final changedUids = <String>[];

    for (var i = 0; i < panels.length; i++) {
      final original = panels[i];
      final panel = cloneMap(original);
      final mode = (panel['mode'] ?? 'chat').toString().trim().toLowerCase();
      if (mode != 'chat') {
        updatedPanels.add(panel);
        continue;
      }

      final doc = cloneMap(
        (panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {},
      );
      var changed = false;

      // 1. Update isMe for every message with senderId.
      final rawMsgs = (doc['messages'] as List?) ?? const [];
      final nextMsgs = <Map<String, dynamic>>[];
      String? firstOtherSenderId;
      for (final raw in rawMsgs) {
        if (raw is! Map) continue;
        final msg = cloneMap(raw.cast<String, dynamic>());
        final kind = (msg['kind'] ?? 'text').toString();
        final senderId = (msg['senderId'] ?? msg['sender_id'] ?? '')
            .toString()
            .trim();
        if (kind != 'separator' &&
            kind != 'call_pill' &&
            senderId.isNotEmpty) {
          final nextIsMe = senderId == targetPov;
          final curIsMe = msg['isMe'] == true || msg['is_me'] == true;
          if (curIsMe != nextIsMe || !msg.containsKey('isMe')) {
            msg['isMe'] = nextIsMe;
            if (msg.containsKey('is_me')) msg['is_me'] = nextIsMe;
            changed = true;
          }
          if (!nextIsMe &&
              firstOtherSenderId == null &&
              senderId != 'me' &&
              senderId != 'system') {
            firstOtherSenderId = senderId;
          }
        }
        nextMsgs.add(msg);
      }
      if (rawMsgs.isNotEmpty) {
        doc['messages'] = nextMsgs;
      }

      // 2. Apply POV contact aliases to participantNameOverrides.
      if (resolvedAliases.isNotEmpty) {
        final rawOverrides =
            (doc['participantNameOverrides'] as Map?) ?? const {};
        final existingOverrides = <String, String>{
          for (final e in rawOverrides.entries)
            e.key.toString(): e.value.toString(),
        };
        final mergedOverrides = <String, String>{
          ...existingOverrides,
          ...resolvedAliases,
        };
        if (jsonEncode(mergedOverrides) != jsonEncode(existingOverrides)) {
          doc['participantNameOverrides'] = mergedOverrides;
          changed = true;
        }
      }

      // 3. Update 1:1 chat partner contact info; preserve group chats untouched.
      final isGroup = doc['isGroup'] == true;
      if (!isGroup) {
        final currentContactId = (doc['contactId'] ?? '').toString().trim();
        String targetContact = currentContactId;
        if (effectivePartnerOverride.isNotEmpty) {
          targetContact = effectivePartnerOverride;
        } else if (currentContactId.isEmpty || currentContactId == targetPov) {
          if (prevPov.isNotEmpty && prevPov != targetPov) {
            targetContact = prevPov;
          } else if (firstOtherSenderId != null &&
              firstOtherSenderId != targetPov) {
            targetContact = firstOtherSenderId;
          } else {
            for (final c in cast) {
              if (c.charKey != targetPov) {
                targetContact = c.charKey;
                break;
              }
            }
          }
        }
        if (targetContact.isNotEmpty && targetContact != currentContactId) {
          doc['contactId'] = targetContact;
          final partner = castByKey[targetContact];
          if (partner != null && doc.containsKey('contactName')) {
            doc['contactName'] =
                resolvedAliases[targetContact] ?? partner.displayName;
          }
          changed = true;
        }
      }

      // 4. Update theme when POV character specifies light or dark.
      if (povChar.defaultTheme == 'light' || povChar.defaultTheme == 'dark') {
        final curPanelTheme = (panel['theme'] ?? 'light').toString();
        final curDocTheme = (doc['theme'] ?? curPanelTheme).toString();
        if (curPanelTheme != povChar.defaultTheme ||
            curDocTheme != povChar.defaultTheme) {
          panel['theme'] = povChar.defaultTheme;
          doc['theme'] = povChar.defaultTheme;
          changed = true;
        }
      }

      if (changed) {
        panel['doc_json'] = doc;
        panel['needs_rerender'] = true;
        final uid = (panel['panel_uid'] ?? panel['client_uid'] ?? 'idx_$i')
            .toString();
        changedUids.add(uid);
      }
      updatedPanels.add(panel);
    }

    return ClassicPovSyncResult(
      panels: updatedPanels,
      changedPanelUids: changedUids,
      changedCount: changedUids.length,
    );
  }
}
