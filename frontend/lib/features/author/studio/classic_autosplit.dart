import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'classic_panel_tokens.dart';
import 'classic_studio_logic.dart';

class ChatBubbleColorPreset {
  const ChatBubbleColorPreset({
    required this.id,
    required this.label,
    required this.hex,
    required this.swatchBg,
  });

  final String id;
  final String label;
  final String hex;
  final String swatchBg;
}

class ClassicQuickSlideCard {
  const ClassicQuickSlideCard({
    required this.id,
    required this.label,
    required this.mode,
    required this.skin,
    required this.iconBgHex,
    required this.iconColorHex,
    this.defaultHeaderStyle,
    this.defaultWallpaperPreset,
    this.supportsMultiImage = false,
  });

  final String id;
  final String label;
  final String mode;
  final String skin;
  final String iconBgHex;
  final String iconColorHex;
  final String? defaultHeaderStyle;
  final String? defaultWallpaperPreset;
  final bool supportsMultiImage;
}

class AutoSplitNarrationResult {
  const AutoSplitNarrationResult({
    required this.pages,
    required this.cursorPageIndex,
    required this.cursorOffsetInPage,
  });

  final List<String> pages;
  final int cursorPageIndex;
  final int cursorOffsetInPage;
}

class PdfJpegPage {
  const PdfJpegPage({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;
}

class ClassicAutoSplit {
  ClassicAutoSplit._();

  static const List<ChatBubbleColorPreset> bubbleColorPresets = [
    ChatBubbleColorPreset(id: 'hijau', label: 'Hijau', hex: '#D9FDD3', swatchBg: '#BBF7D0'),
    ChatBubbleColorPreset(id: 'abu', label: 'Abu', hex: '#E5E7EB', swatchBg: '#D1D5DB'),
    ChatBubbleColorPreset(id: 'putih', label: 'Putih', hex: '#FFFFFF', swatchBg: '#F9FAFB'),
    ChatBubbleColorPreset(id: 'biru', label: 'Biru', hex: '#007AFF', swatchBg: '#BFDBFE'),
    ChatBubbleColorPreset(id: 'langit', label: 'Langit', hex: '#38BDF8', swatchBg: '#BAE6FD'),
    ChatBubbleColorPreset(id: 'navy', label: 'Navy', hex: '#1E3A8A', swatchBg: '#C7D2FE'),
    ChatBubbleColorPreset(id: 'ungu', label: 'Ungu', hex: '#7C3AED', swatchBg: '#DDD6FE'),
    ChatBubbleColorPreset(id: 'lavender', label: 'Lavender', hex: '#C4B5FD', swatchBg: '#EDE9FE'),
    ChatBubbleColorPreset(id: 'pink', label: 'Pink', hex: '#F472B6', swatchBg: '#FBCFE8'),
    ChatBubbleColorPreset(id: 'magenta', label: 'Magenta', hex: '#DB2777', swatchBg: '#F9A8D4'),
    ChatBubbleColorPreset(id: 'merah', label: 'Merah', hex: '#EF4444', swatchBg: '#FECACA'),
    ChatBubbleColorPreset(id: 'oranye', label: 'Oranye', hex: '#F97316', swatchBg: '#FED7AA'),
    ChatBubbleColorPreset(id: 'senja', label: 'Senja', hex: '#FB923C', swatchBg: '#FFEDD5'),
    ChatBubbleColorPreset(id: 'kuning', label: 'Kuning', hex: '#FDE047', swatchBg: '#FEF08A'),
    ChatBubbleColorPreset(id: 'mint', label: 'Mint', hex: '#A7F3D0', swatchBg: '#D1FAE5'),
    ChatBubbleColorPreset(id: 'tosca', label: 'Tosca', hex: '#2DD4BF', swatchBg: '#CCFBF1'),
    ChatBubbleColorPreset(id: 'coklat', label: 'Coklat', hex: '#D6B78D', swatchBg: '#E7D5BE'),
    ChatBubbleColorPreset(id: 'hitam', label: 'Hitam', hex: '#18181B', swatchBg: '#27272A'),
  ];

  static const List<Map<String, String>> wallpaperOptions = [
    {'id': 'default_wa', 'label': 'Default WA'},
    {'id': 'solid', 'label': 'Polos'},
    {'id': 'gradient', 'label': 'Gradasi'},
    {'id': 'sunset', 'label': 'Senja'},
    {'id': 'custom', 'label': 'Foto sendiri'},
  ];

  static const List<ClassicQuickSlideCard> quickSlideCards = [
    ClassicQuickSlideCard(
      id: 'narasi',
      label: 'Narasi',
      mode: 'narration',
      skin: 'paper',
      iconBgHex: '#FFEDD5',
      iconColorHex: '#C2410C',
    ),
    ClassicQuickSlideCard(
      id: 'whatsapp',
      label: 'WhatsApp',
      mode: 'chat',
      skin: 'whatsapp',
      iconBgHex: '#DCFCE7',
      iconColorHex: '#15803D',
      defaultHeaderStyle: 'glass',
      defaultWallpaperPreset: 'default_wa',
    ),
    ClassicQuickSlideCard(
      id: 'imessage',
      label: 'iMessage',
      mode: 'chat',
      skin: 'imessage_glass',
      iconBgHex: '#DBEAFE',
      iconColorHex: '#1D4ED8',
      defaultHeaderStyle: 'glass',
    ),
    ClassicQuickSlideCard(
      id: 'ig_dm',
      label: 'DM Instagram',
      mode: 'chat',
      skin: 'ig_dm',
      iconBgHex: '#E0E7FF',
      iconColorHex: '#4338CA',
      defaultHeaderStyle: 'classic',
    ),
    ClassicQuickSlideCard(
      id: 'post_ig',
      label: 'Post IG',
      mode: 'post',
      skin: 'instagram',
      iconBgHex: '#FFEDD5',
      iconColorHex: '#B45309',
    ),
    ClassicQuickSlideCard(
      id: 'ig_story',
      label: 'IG Story',
      mode: 'story',
      skin: 'ig_story',
      iconBgHex: '#FCE7F3',
      iconColorHex: '#BE185D',
    ),
    ClassicQuickSlideCard(
      id: 'profil_ig',
      label: 'Profil IG',
      mode: 'profile',
      skin: 'ig_profile',
      iconBgHex: '#F3E8FF',
      iconColorHex: '#7E22CE',
    ),
    ClassicQuickSlideCard(
      id: 'notif_ig',
      label: 'Notif IG',
      mode: 'inbox',
      skin: 'ig_inbox',
      iconBgHex: '#E0F2FE',
      iconColorHex: '#0369A1',
    ),
    ClassicQuickSlideCard(
      id: 'post_x',
      label: 'Post X',
      mode: 'post',
      skin: 'twitter',
      iconBgHex: '#FEF3C7',
      iconColorHex: '#B45309',
    ),
    ClassicQuickSlideCard(
      id: 'layar_notif',
      label: 'Layar Notif',
      mode: 'lockscreen',
      skin: 'ios_lockscreen',
      iconBgHex: '#FFE4E6',
      iconColorHex: '#BE123C',
    ),
    ClassicQuickSlideCard(
      id: 'telepon',
      label: 'Telepon',
      mode: 'call',
      skin: 'ios_audio',
      iconBgHex: '#EDE9FE',
      iconColorHex: '#6D28D9',
    ),
    ClassicQuickSlideCard(
      id: 'gambar_sendiri',
      label: 'Gambar sendiri',
      mode: 'image',
      skin: 'upload_image',
      iconBgHex: '#E0F2FE',
      iconColorHex: '#1D4ED8',
      supportsMultiImage: true,
    ),
  ];

  static Map<String, String> resolveContactAliasesForViewer(
    List<ClassicCastMember> cast,
    String? viewerCharKey,
  ) {
    final viewer = (viewerCharKey ?? '').trim();
    if (viewer.isEmpty) return const {};
    final out = <String, String>{};
    for (final member in cast) {
      final alias = (member.contactAliases[viewer] ?? '').trim();
      if (alias.isNotEmpty) {
        out[member.charKey] = alias;
      }
    }
    return out;
  }

  static String? sanitizeHexColor(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();
    for (final p in bubbleColorPresets) {
      if (p.id == lower) return p.hex;
    }
    if (RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(trimmed)) {
      return trimmed.toUpperCase();
    }
    if (RegExp(r'^#[0-9a-fA-F]{3}$').hasMatch(trimmed)) {
      final r = trimmed[1];
      final g = trimmed[2];
      final b = trimmed[3];
      return '#$r$r$g$g$b$b'.toUpperCase();
    }
    return null;
  }

  static bool isLightHex(String hex) {
    final safe = sanitizeHexColor(hex) ?? '#007AFF';
    final r = int.parse(safe.substring(1, 3), radix: 16) / 255.0;
    final g = int.parse(safe.substring(3, 5), radix: 16) / 255.0;
    final b = int.parse(safe.substring(5, 7), radix: 16) / 255.0;
    double toLin(double c) =>
        c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4).toDouble();
    final lum = 0.2126 * toLin(r) + 0.7152 * toLin(g) + 0.0722 * toLin(b);
    return lum > 0.42;
  }

  static double _estimateMessageHeight(Map<String, dynamic> msg, bool isGroup) {
    final kind = (msg['kind'] ?? 'text').toString();
    if (kind == 'separator') return 34;
    if (kind == 'call_pill') return 42;
    if (kind == 'typing') return 42;
    if (kind == 'voice') return 56;
    final text = (msg['text'] ?? '').toString().trim();
    final lines = text.isEmpty ? [''] : text.split(RegExp(r'\r?\n'));
    var wrapped = 0;
    for (final line in lines) {
      wrapped += max(1, (line.length / 29).ceil());
    }
    var h = 26.0 + wrapped * 21.0;
    if ((msg['replyToText'] ?? '').toString().isNotEmpty) h += 38;
    final photos = msg['photos'];
    if (photos is List && photos.isNotEmpty) {
      h += photos.length > 2 ? 220 : 138;
    }
    if ((msg['reaction'] ?? '').toString().isNotEmpty) h += 16;
    if (isGroup && msg['isMe'] != true) h += 16;
    return h + 8;
  }

  static double _availableChatBodyHeight(String aspectRatio) {
    final spec = ClassicPanelTokens.ratioSpec(aspectRatio);
    return max(280.0, spec.logicalHeight - 230.0);
  }

  static List<List<Map<String, dynamic>>> autoSplitChatMessages(
    List<Map<String, dynamic>> messages, {
    String aspectRatio = '4:5',
    bool isGroup = false,
    String carryOverMode = 'repeat_last',
    int maxMessagesPerSlide = 18,
  }) {
    if (messages.isEmpty) return const [[]];
    final budget = _availableChatBodyHeight(aspectRatio);
    final maxMsgs = maxMessagesPerSlide.clamp(4, 40);
    final chunks = <List<Map<String, dynamic>>>[];
    var cursor = 0;

    while (cursor < messages.length) {
      final slideMsgs = <Map<String, dynamic>>[];
      var usedHeight = 0.0;

      if (chunks.isNotEmpty) {
        final prevChunk = chunks.last;
        if (carryOverMode == 'repeat_last') {
          final candidates = prevChunk.where((m) {
            final k = (m['kind'] ?? 'text').toString();
            return k != 'separator' && k != 'call_pill';
          }).toList();
          final picked = <Map<String, dynamic>>[];
          for (var ci = candidates.length - 1;
              ci >= 0 && picked.length < 2;
              ci--) {
            final cloned = Map<String, dynamic>.from(candidates[ci])
              ..['id'] = ClassicStudioLogic.makeUid('ctx');
            final h = _estimateMessageHeight(cloned, isGroup);
            if (picked.isEmpty || usedHeight + h < budget * 0.45) {
              picked.insert(0, cloned);
              usedHeight += h;
            }
          }
          slideMsgs.addAll(picked);
        } else if (carryOverMode == 'divider') {
          final div = <String, dynamic>{
            'id': ClassicStudioLogic.makeUid('cont'),
            'kind': 'separator',
            'senderId': 'system',
            'sender': 'Sistem',
            'text': 'Lanjutan percakapan',
            'isMe': false,
          };
          slideMsgs.add(div);
          usedHeight += _estimateMessageHeight(div, isGroup);
        }
      }

      var addedFromCursor = 0;
      while (cursor < messages.length) {
        final nextMsg = messages[cursor];
        final msgH = _estimateMessageHeight(nextMsg, isGroup);
        final fitsHeight = usedHeight + msgH <= budget;
        final fitsCount = slideMsgs.length < maxMsgs;
        if (addedFromCursor > 0 && (!fitsHeight || !fitsCount)) {
          break;
        }
        slideMsgs.add(nextMsg);
        usedHeight += msgH;
        cursor++;
        addedFromCursor++;
      }

      chunks.add(slideMsgs);
    }

    return chunks;
  }

  static List<Map<String, dynamic>> autoSplitChatPanel(
    Map<String, dynamic> panel, {
    String carryOverMode = 'repeat_last',
  }) {
    final doc = (panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {};
    final msgs = ((doc['messages'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    final ratio = (panel['aspect_ratio'] ?? '4:5').toString();
    final chunks = autoSplitChatMessages(
      msgs,
      aspectRatio: ratio,
      isGroup: doc['isGroup'] == true,
      carryOverMode: carryOverMode,
    );
    if (chunks.length <= 1) return [panel];

    final out = <Map<String, dynamic>>[];
    final baseSort = (panel['sort_order'] as num?)?.toInt() ?? 1;
    final sb = (doc['statusBar'] as Map?)?.cast<String, dynamic>() ??
        ClassicStudioLogic.statusBarPresets['malam_2115']!;
    final baseTime = (sb['time'] ?? '21:15').toString();

    for (var idx = 0; idx < chunks.length; idx++) {
      final clonedDoc = ClassicStudioLogic.cloneMap(doc);
      clonedDoc['messages'] = chunks[idx];
      clonedDoc['statusBar'] = {
        ...sb,
        'time': idx == 0 ? baseTime : _advanceClock(baseTime, idx),
      };
      out.add({
        if (idx == 0) ...panel,
        if (idx > 0) 'client_uid': ClassicStudioLogic.makeUid('as_$idx'),
        if (idx > 0) 'panel_uid': null,
        'sort_order': baseSort + idx,
        'mode': panel['mode'] ?? 'chat',
        'skin': panel['skin'] ?? 'whatsapp',
        'theme': panel['theme'] ?? 'light',
        'aspect_ratio': ratio,
        'needs_rerender': true,
        'doc_json': clonedDoc,
      });
    }
    return out;
  }

  static String _advanceClock(String raw, int addMin) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(raw.trim());
    if (m == null) return raw.isEmpty ? '21:15' : raw;
    final h = int.tryParse(m.group(1)!) ?? 21;
    final min = int.tryParse(m.group(2)!) ?? 15;
    final total = (h * 60 + min + addMin + 1440) % 1440;
    final hh = (total ~/ 60).toString().padLeft(2, '0');
    final mm = (total % 60).toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  static int _narrationCharBudget(String aspectRatio) {
    final ratio = ClassicPanelTokens.ratioSpec(aspectRatio).ratio;
    if (ratio == '9:16') return 760;
    if (ratio == '3:4') return 560;
    if (ratio == '1:1') return 420;
    return 580;
  }

  static AutoSplitNarrationResult autoSplitNarrationText(
    String rawText, {
    String aspectRatio = '4:5',
    int? maxCharsPerSlide,
    int? cursorOffset,
  }) {
    final budget = max(180, maxCharsPerSlide ?? _narrationCharBudget(aspectRatio));
    final clampedCursor =
        (cursorOffset ?? rawText.length).clamp(0, rawText.length);
    if (rawText.length <= budget) {
      return AutoSplitNarrationResult(
        pages: [rawText],
        cursorPageIndex: 0,
        cursorOffsetInPage: clampedCursor,
      );
    }

    final pages = <String>[];
    final starts = <int>[];
    var start = 0;

    while (start < rawText.length) {
      if (rawText.length - start <= budget) {
        starts.add(start);
        pages.add(rawText.substring(start).trimRight());
        break;
      }

      final slice = rawText.substring(start, start + budget);
      final minBreak = (budget * 0.45).floor();
      var splitRel = -1;

      final paraBreak = slice.lastIndexOf('\n\n');
      if (paraBreak >= minBreak) splitRel = paraBreak + 2;

      if (splitRel < 0) {
        final nlBreak = slice.lastIndexOf('\n');
        if (nlBreak >= minBreak) splitRel = nlBreak + 1;
      }

      if (splitRel < 0) {
        final m = RegExp(r'^([\s\S]*[.!?]["\x27)\]]?\s+)').firstMatch(slice);
        if (m != null && m.group(1)!.length >= minBreak) {
          splitRel = m.group(1)!.length;
        }
      }

      if (splitRel < 0) {
        final ws = slice.lastIndexOf(' ');
        if (ws >= minBreak) splitRel = ws + 1;
      }

      if (splitRel <= 0) splitRel = budget;

      starts.add(start);
      pages.add(rawText.substring(start, start + splitRel).trimRight());
      start += splitRel;
      while (start < rawText.length && rawText[start] == ' ') {
        start++;
      }
    }

    var cursorPageIndex = pages.length - 1;
    var cursorOffsetInPage = pages[cursorPageIndex].length;
    for (var i = 0; i < starts.length; i++) {
      final pageStart = starts[i];
      final nextStart =
          i + 1 < starts.length ? starts[i + 1] : rawText.length + 1;
      if (clampedCursor >= pageStart && clampedCursor < nextStart) {
        cursorPageIndex = i;
        cursorOffsetInPage =
            (clampedCursor - pageStart).clamp(0, pages[i].length);
        break;
      }
    }

    return AutoSplitNarrationResult(
      pages: pages,
      cursorPageIndex: cursorPageIndex,
      cursorOffsetInPage: cursorOffsetInPage,
    );
  }

  static const Set<String> _meAliases = {'aku', 'kamu', 'me', 'gw', 'gue', 'saya'};

  static List<Map<String, dynamic>> parseQuickScriptToPanels(
    String rawScript, {
    required List<ClassicCastMember> cast,
    String aspectRatio = '4:5',
    String chatSkin = 'whatsapp',
    String narrationSkin = 'paper',
    String carryOverMode = 'repeat_last',
    String watermarkText = ClassicPanelTokens.defaultWatermark,
    bool showWatermark = true,
    String defaultTheme = 'light',
  }) {
    final safe = rawScript.length > 24000
        ? rawScript.substring(0, 24000)
        : rawScript;
    final lines = safe.split(RegExp(r'\r?\n'));
    final pov = cast.where((c) => c.isProtagonist).firstOrNull;
    final resolvedTheme = pov?.defaultTheme == 'dark'
        ? 'dark'
        : pov?.defaultTheme == 'light'
            ? 'light'
            : (defaultTheme == 'dark' ? 'dark' : 'light');
    final aliases = pov != null
        ? resolveContactAliasesForViewer(cast, pov.charKey)
        : const <String, String>{};
    final ratio = ClassicPanelTokens.ratioSpec(aspectRatio).ratio;

    final blocks = <Map<String, dynamic>>[];
    var modeHint = 'auto';
    var msgTime = '21:15';

    void pushNarration(String line) {
      if (blocks.isNotEmpty && blocks.last['kind'] == 'narration') {
        (blocks.last['lines'] as List<String>).add(line);
      } else {
        blocks.add({'kind': 'narration', 'lines': <String>[line]});
      }
    }

    void pushChat(Map<String, dynamic> msg) {
      if (blocks.isNotEmpty && blocks.last['kind'] == 'chat') {
        (blocks.last['messages'] as List<Map<String, dynamic>>).add(msg);
      } else {
        blocks.add({'kind': 'chat', 'messages': <Map<String, dynamic>>[msg]});
      }
    }

    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trim();
      if (trimmed.isEmpty) {
        if (blocks.isNotEmpty && blocks.last['kind'] == 'narration') {
          (blocks.last['lines'] as List<String>).add('');
        }
        continue;
      }
      if (RegExp(r'^-{3,}$').hasMatch(trimmed)) {
        modeHint = 'auto';
        blocks.add({'kind': 'break'});
        continue;
      }
      if (RegExp(r'^\[narasi\]$', caseSensitive: false).hasMatch(trimmed)) {
        modeHint = 'narration';
        continue;
      }
      if (RegExp(r'^\[chat(?::[^\]]+)?\]$', caseSensitive: false)
          .hasMatch(trimmed)) {
        modeHint = 'chat';
        continue;
      }

      final m = modeHint != 'narration'
          ? RegExp(r'^([A-Za-z0-9_.\s]{1,32}):\s*(.+)$').firstMatch(trimmed)
          : null;
      if (m != null) {
        final speakerRaw = m.group(1)!.trim();
        final body = m.group(2)!.trim();
        final speakerLower = speakerRaw.toLowerCase();
        ClassicCastMember? matched;
        for (final c in cast) {
          if (c.displayName.toLowerCase() == speakerLower ||
              c.fullName.toLowerCase() == speakerLower ||
              c.handle.toLowerCase() == speakerLower ||
              c.charKey.toLowerCase() == speakerLower) {
            matched = c;
            break;
          }
        }
        final isMe = _meAliases.contains(speakerLower) ||
            (matched != null && matched.isProtagonist);
        if (i > 0 && i % 4 == 0) {
          msgTime = _advanceClock(msgTime, 1);
        }
        pushChat({
          'id': ClassicStudioLogic.makeUid('qs_$i'),
          'kind': 'text',
          'senderId': isMe
              ? (pov?.charKey ?? 'me')
              : (matched?.charKey ??
                  'ext_${speakerLower.replaceAll(RegExp(r'[^a-z0-9_]'), '_')}'),
          'sender': isMe
              ? (pov?.displayName ?? speakerRaw)
              : (matched?.displayName ?? speakerRaw),
          'text': body,
          'time': msgTime,
          'isMe': isMe,
          if (isMe) 'status': 'read',
        });
      } else {
        pushNarration(trimmed);
      }
    }

    final out = <Map<String, dynamic>>[];
    var pageNum = 1;
    for (final block in blocks) {
      if (block['kind'] == 'narration') {
        final joined = (block['lines'] as List<String>).join('\n').trim();
        if (joined.isEmpty) continue;
        final split = autoSplitNarrationText(joined, aspectRatio: ratio);
        for (final pageText in split.pages) {
          if (pageText.trim().isEmpty) continue;
          out.add({
            'client_uid': ClassicStudioLogic.makeUid('qnar_${out.length + 1}'),
            'sort_order': out.length + 1,
            'mode': 'narration',
            'skin': narrationSkin,
            'theme': resolvedTheme,
            'aspect_ratio': ratio,
            'needs_rerender': true,
            'doc_json': {
              'paragraphs': pageText,
              'sceneHeader': pageNum > 1 ? 'HALAMAN $pageNum' : '',
              'pageNumber': '$pageNum',
              'fontStyle': 'serif',
              'textAlign': 'left',
              'statusBar': Map<String, dynamic>.from(
                ClassicStudioLogic.statusBarPresets['malam_2115']!,
              ),
              'watermarkText':
                  ClassicPanelTokens.clampWatermarkText(watermarkText),
              'showWatermark': showWatermark,
            },
          });
          pageNum++;
        }
      } else if (block['kind'] == 'chat') {
        final msgs = block['messages'] as List<Map<String, dynamic>>;
        if (msgs.isEmpty) continue;
        final nonMeKeys = <String>{
          for (final msg in msgs)
            if (msg['isMe'] != true &&
                (msg['senderId'] ?? '').toString().isNotEmpty)
              msg['senderId'].toString(),
        }.toList();
        final isGroup = nonMeKeys.length > 1;
        final primaryContact = nonMeKeys.isNotEmpty
            ? nonMeKeys.first
            : (cast.where((c) => !c.isProtagonist).firstOrNull?.charKey ??
                cast.firstOrNull?.charKey ??
                'c_lead');
        final chunks = autoSplitChatMessages(
          msgs,
          aspectRatio: ratio,
          isGroup: isGroup,
          carryOverMode: carryOverMode,
        );
        for (var idx = 0; idx < chunks.length; idx++) {
          out.add({
            'client_uid': ClassicStudioLogic.makeUid('qchat_${out.length + 1}'),
            'sort_order': out.length + 1,
            'mode': 'chat',
            'skin': chatSkin,
            'theme': resolvedTheme,
            'aspect_ratio': ratio,
            'needs_rerender': true,
            'doc_json': {
              'contactId': primaryContact,
              'isGroup': isGroup,
              if (isGroup) 'groupName': 'Grup Chat',
              'participantKeys': nonMeKeys,
              'participantNameOverrides': Map<String, String>.from(aliases),
              'headerStyle':
                  (chatSkin == 'whatsapp' || chatSkin == 'imessage_glass')
                      ? 'glass'
                      : 'classic',
              if (chatSkin == 'whatsapp') 'wallpaperPreset': 'default_wa',
              'statusBar': {
                ...ClassicStudioLogic.statusBarPresets['malam_2115']!,
                'time': _advanceClock('21:15', idx),
              },
              'watermarkText':
                  ClassicPanelTokens.clampWatermarkText(watermarkText),
              'showWatermark': showWatermark,
              'messages': chunks[idx],
            },
          });
        }
      }
    }

    return out;
  }

  static List<List<T>> chunkSlidesForX<T>(List<T> items, {int perPost = 4}) {
    final step = perPost.clamp(1, 4);
    final groups = <List<T>>[];
    for (var i = 0; i < items.length; i += step) {
      groups.add(items.sublist(i, min(i + step, items.length)));
    }
    return groups;
  }

  static Uint8List buildPdfBytesFromJpegs(List<PdfJpegPage> pages) {
    final builder = BytesBuilder(copy: false);
    final offsets = <int>[];

    void writeStr(String s) => builder.add(latin1.encode(s));

    writeStr('%PDF-1.4\n%\xFF\xFF\xFF\xFF\n');

    final totalObjs = 2 + pages.length * 3;
    final pageIds = [for (var i = 0; i < pages.length; i++) 5 + i * 3];

    offsets.add(builder.length);
    writeStr('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');

    offsets.add(builder.length);
    final kidsStr = pageIds.map((id) => '$id 0 R').join(' ');
    writeStr(
      '2 0 obj\n<< /Type /Pages /Kids [$kidsStr] /Count ${pages.length} >>\nendobj\n',
    );

    for (var i = 0; i < pages.length; i++) {
      final page = pages[i];
      final imgId = 3 + i * 3;
      final contentId = 4 + i * 3;
      final pageId = 5 + i * 3;
      final wPx = max(1, page.width);
      final hPx = max(1, page.height);
      const pageW = 540;
      final pageH = ((hPx / wPx) * pageW).round();

      offsets.add(builder.length);
      writeStr(
        '$imgId 0 obj\n<< /Type /XObject /Subtype /Image /Width $wPx /Height $hPx /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${page.bytes.length} >>\nstream\n',
      );
      builder.add(page.bytes);
      writeStr('\nendstream\nendobj\n');

      final streamCmd = 'q\n$pageW 0 0 $pageH 0 0 cm\n/Im0 Do\nQ\n';
      offsets.add(builder.length);
      writeStr(
        '$contentId 0 obj\n<< /Length ${streamCmd.length} >>\nstream\n${streamCmd}endstream\nendobj\n',
      );

      offsets.add(builder.length);
      writeStr(
        '$pageId 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $pageW $pageH] /Resources << /XObject << /Im0 $imgId 0 R >> >> /Contents $contentId 0 R >>\nendobj\n',
      );
    }

    final xrefPos = builder.length;
    writeStr('xref\n0 ${totalObjs + 1}\n');
    writeStr('0000000000 65535 f \n');
    for (final off in offsets) {
      writeStr('${off.toString().padLeft(10, '0')} 00000 n \n');
    }
    writeStr(
      'trailer\n<< /Size ${totalObjs + 1} /Root 1 0 R >>\nstartxref\n$xrefPos\n%%EOF\n',
    );

    return builder.takeBytes();
  }
}
