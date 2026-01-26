import 'dart:math';

import 'package:flutter/material.dart';

import 'classic_autosplit.dart';
import 'classic_canvas_chrome.dart';
import 'classic_emoji_text.dart';
import 'classic_fase6_logic.dart';
import 'classic_panel_tokens.dart';
import 'classic_studio_logic.dart';

class ClassicChatSlideCanvas extends StatelessWidget {
  const ClassicChatSlideCanvas({
    super.key,
    required this.skin,
    required this.cast,
    required this.docJson,
    this.theme = 'light',
    this.aspectRatio = '4:5',
    this.watermarkText,
    this.defaultWaWallpaperUrl,
    this.slideNumber,
    this.onMessageSelect,
    this.emojiStyle = 'native',
  });

  final ValueChanged<int>? onMessageSelect;
  final String skin;
  final String theme;
  final String aspectRatio;
  final String? watermarkText;
  final String? defaultWaWallpaperUrl;
  final int? slideNumber;
  final String emojiStyle;
  final List<ClassicCastMember> cast;
  final Map<String, dynamic> docJson;

  Color _parseColor(String hex, Color fallback) {
    final cleaned = hex.trim().replaceFirst('#', '');
    if (cleaned.length == 6) {
      final value = int.tryParse('FF$cleaned', radix: 16);
      if (value != null) return Color(value);
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final spec = ClassicPanelTokens.ratioSpec(aspectRatio);
    final dark = theme == 'dark';
    final palette = ClassicPanelTokens.chatPalette(skin, dark: dark);

    final isGlass = skin == 'imessage_glass' || skin == 'imessage';
    final isWhatsApp = skin == 'whatsapp';
    final isLine = skin == 'line';
    final isTelegram = skin == 'telegram';
    final isMessenger = skin == 'messenger';
    final isIg = skin == 'ig_dm';
    final isDiscord = skin == 'discord';
    final isKakao = skin == 'kakao';
    final isBumble = skin == 'bumble_chat';
    final isXDm = skin == 'x_dm';
    final isSmsMode = isGlass && docJson['messageArea'] == 'sms';
    final resolvedEmojiStyle = normalizeClassicEmojiStyle(
      docJson['emojiStyle'] ?? emojiStyle,
    );
    final rawChannel = (docJson['channelName'] ?? '').toString().trim();
    final discordHeader = rawChannel.isNotEmpty
        ? (rawChannel.startsWith('#') ? rawChannel : '#$rawChannel')
        : '';

    final statusBar =
        (docJson['statusBar'] as Map?)?.cast<String, dynamic>() ??
        ClassicStudioLogic.statusBarPresets['malam_2115']!;
    final overridesRaw =
        (docJson['participantNameOverrides'] as Map?) ?? const {};
    final overrides = {
      for (final e in overridesRaw.entries)
        e.key.toString(): e.value.toString(),
    };

    final contactId = docJson['contactId']?.toString();
    final primary = ClassicStudioLogic.resolveParticipant(
      cast,
      contactId,
      overrides: overrides,
    );
    final isGroup = docJson['isGroup'] == true;
    final headerName = isGroup
        ? (docJson['groupName']?.toString().trim().isNotEmpty == true
              ? docJson['groupName'].toString()
              : 'Grup Chat')
        : primary.displayName;

    final rawMsgs = (docJson['messages'] as List?) ?? const [];
    final messages = rawMsgs
        .whereType<Map>()
        .map((m) => ClassicChatMessage.fromMap(m.cast<String, dynamic>()))
        .toList();
    final shapes = ClassicStudioLogic.computeGroupedBubbleShapes(messages);
    final wm = ClassicPanelTokens.clampWatermarkText(
      docJson['watermarkText']?.toString() ?? watermarkText,
    );
    final hideWatermark = docJson['showWatermark'] == false;
    final rawHeaderStyle = (docJson['headerStyle'] ?? '').toString();
    final useGlassHeader = rawHeaderStyle == 'glass' ||
        (rawHeaderStyle.isEmpty && skin == 'imessage_glass');
    final fontScale = clampClassicFontScale(docJson['fontScale'] as num?);
    final wallpaperPreset = (docJson['wallpaperPreset'] ??
            ((docJson['wallpaperUrl'] ?? '').toString().isNotEmpty
                ? 'custom'
                : isWhatsApp
                ? 'default_wa'
                : ''))
        .toString();
    final wallpaperUrl = (docJson['wallpaperUrl'] ?? '').toString().trim();
    final resolvedDefaultWaWallpaperUrl =
        ClassicFase6Logic.resolveDisplayMediaUrl(defaultWaWallpaperUrl);
    final customMeHex = ClassicAutoSplit.sanitizeHexColor(
      docJson['meBubbleColor']?.toString(),
    );
    final customMeBg = customMeHex != null
        ? _parseColor(customMeHex, palette.meBubble)
        : null;
    final customMeFg = customMeHex != null
        ? (ClassicAutoSplit.isLightHex(customMeHex)
              ? const Color(0xFF111827)
              : Colors.white)
        : null;

    BoxDecoration buildCanvasDecoration() {
      if (wallpaperPreset == 'custom' && wallpaperUrl.isNotEmpty) {
        return BoxDecoration(
          color: palette.bg,
          image: DecorationImage(
            image: NetworkImage(
              ClassicFase6Logic.resolveDisplayMediaUrl(wallpaperUrl),
            ),
            fit: BoxFit.cover,
            onError: (_, _) {},
          ),
        );
      }
      if (wallpaperPreset == 'default_wa') {
        if (isWhatsApp && resolvedDefaultWaWallpaperUrl.isNotEmpty) {
          return BoxDecoration(
            color: dark ? const Color(0xFF0B141A) : const Color(0xFFEFEAE2),
            image: DecorationImage(
              image: NetworkImage(resolvedDefaultWaWallpaperUrl),
              fit: BoxFit.cover,
              onError: (_, _) {},
            ),
          );
        }
        return BoxDecoration(
          color: dark ? const Color(0xFF0B141A) : const Color(0xFFEFEAE2),
        );
      }
      if (wallpaperPreset == 'solid') {
        return BoxDecoration(
          color: dark ? const Color(0xFF0F172A) : Colors.white,
        );
      }
      if (wallpaperPreset == 'gradient') {
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF172554)]
                : const [Color(0xFFF8FAFC), Color(0xFFEFF6FF), Color(0xFFFDF2F8)],
          ),
        );
      }
      if (wallpaperPreset == 'sunset') {
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [Color(0xFF1F1221), Color(0xFF3A1C32), Color(0xFF431D1E)]
                : const [Color(0xFFFFF7ED), Color(0xFFFFEDD5), Color(0xFFFCE7F3)],
          ),
        );
      }
      return BoxDecoration(color: palette.bg);
    }

    return Container(
      width: spec.logicalWidth.toDouble(),
      height: spec.logicalHeight.toDouble(),
      decoration: buildCanvasDecoration(),
      child: DefaultTextStyle.merge(
        style: TextStyle(
          fontFamily: ClassicPanelTokens.fontFamily,
          color: palette.otherText,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: ClassicPanelTokens.safeInset,
            vertical: 14,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Status Bar
              ClassicCanvasStatusBar(
                statusBar: statusBar,
                textColor: palette.otherText,
              ),
              const SizedBox(height: 10),
              // Header
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: useGlassHeader
                      ? (dark
                            ? const Color(0xD0202C33)
                            : const Color(0xE8FFFFFF))
                      : palette.headerBg,
                  borderRadius: BorderRadius.circular(
                    useGlassHeader ? 24 : 16,
                  ),
                  border: useGlassHeader
                      ? Border.all(
                          color: dark
                              ? Colors.white.withValues(alpha: 0.12)
                              : Colors.black.withValues(alpha: 0.08),
                        )
                      : null,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.chevron_left_rounded,
                      color: isGlass
                          ? const Color(0xFF007AFF)
                          : (isLine || isTelegram
                                ? Colors.white
                                : palette.otherText),
                    ),
                    const SizedBox(width: 8),
                    ClassicCanvasAvatar(participant: primary, size: 34),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  headerName,
                                  style: TextStyle(
                                    fontSize: 16 * fontScale,
                                    fontWeight: FontWeight.w600,
                                    color: isLine || isTelegram
                                        ? Colors.white
                                        : palette.otherText,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isXDm && primary.verifiedTier != 'none') ...[
                                const SizedBox(width: 4),
                                ClassicVerifiedBadge(
                                  tier: primary.verifiedTier,
                                  size: 13,
                                ),
                              ],
                              if (isBumble) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFC629),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Text(
                                    'Bumble',
                                    style: TextStyle(
                                      color: Color(0xFF1A1A1A),
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          Text(
                            isGroup
                                ? '${ClassicStudioLogic.groupMemberCount(docJson)} anggota'
                                : isSmsMode
                                ? 'Text Message · SMS'
                                : isXDm
                                ? '@${primary.handle.isEmpty ? primary.charKey : primary.handle}'
                                : isBumble
                                ? 'Matched · 24h'
                                : (isTelegram
                                      ? 'last seen just now'
                                      : 'online'),
                            style: TextStyle(
                              fontSize: 12 * fontScale,
                              color: isLine || isTelegram
                                  ? Colors.white.withValues(alpha: 0.8)
                                  : isSmsMode
                                  ? const Color(0xFF10B981)
                                  : palette.subText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      isXDm
                          ? Icons.info_outline_rounded
                          : Icons.videocam_outlined,
                      size: 20,
                      color: isGlass
                          ? const Color(0xFF007AFF)
                          : (isLine || isTelegram
                                ? Colors.white
                                : palette.otherText),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (isDiscord && discordHeader.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      const Text(
                        '#',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        discordHeader.replaceFirst('#', ''),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: palette.otherText,
                        ),
                      ),
                    ],
                  ),
                ),
              if (isWhatsApp && messages.isNotEmpty)
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Pesan terenkripsi end-to-end',
                      style: TextStyle(fontSize: 10.5),
                    ),
                  ),
                ),
              // Messages
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topCenter,
                    child: SizedBox(
                      width: constraints.maxWidth,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < messages.length; i++)
                            GestureDetector(
                              key: ValueKey('classic_message_$i'),
                              behavior: HitTestBehavior.opaque,
                              onTap: onMessageSelect == null
                                  ? null
                                  : () => onMessageSelect!(i),
                              child: _buildMessageRow(
                                msg: messages[i],
                                shape: shapes[i],
                                cast: cast,
                                overrides: overrides,
                                palette: palette,
                                dark: dark,
                                isGroup: isGroup,
                                isLine: isLine,
                                isWhatsApp: isWhatsApp,
                                isTelegram: isTelegram,
                                isMessenger: isMessenger,
                                isGlass: isGlass,
                                isIg: isIg,
                                isDiscord: isDiscord,
                                isKakao: isKakao,
                                isBumble: isBumble,
                                isXDm: isXDm,
                                isSmsMode: isSmsMode,
                                primary: primary,
                                customMeBg: customMeBg,
                                customMeFg: customMeFg,
                                fontScale: fontScale,
                                resolvedEmojiStyle: resolvedEmojiStyle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Bottom Realistic App Input Bar
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: dark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.white.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: dark
                        ? Colors.white.withValues(alpha: 0.12)
                        : Colors.black.withValues(alpha: 0.08),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isSmsMode
                          ? 'Text Message'
                          : isWhatsApp
                          ? 'Ketik pesan...'
                          : isBumble
                          ? 'Tulis pesan pembuka...'
                          : isXDm
                          ? 'Start a new message'
                          : isDiscord
                          ? 'Kirim ke #${(docJson['groupName'] ?? 'general-chat').toString().replaceFirst('#', '')}'
                          : 'iMessage',
                      style: TextStyle(fontSize: 12, color: palette.subText),
                    ),
                    Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: customMeBg ??
                            (isSmsMode
                                ? const Color(0xFF34C759)
                                : isWhatsApp
                                ? const Color(0xFF00A884)
                                : isBumble
                                ? const Color(0xFFFFC629)
                                : isXDm
                                ? const Color(0xFF1D9BF0)
                                : isLine
                                ? const Color(0xFF06C755)
                                : isIg
                                ? const Color(0xFF7C3AED)
                                : const Color(0xFF007AFF)),
                      ),
                      child: Text(
                        '↑',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: isBumble && customMeBg == null
                              ? const Color(0xFF1A1A1A)
                              : Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ClassicSlideWatermarkBar(
                watermarkText: wm,
                textColor: palette.subText,
                slideNumber: slideNumber,
                hideWatermark: hideWatermark,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessageRow({
    required ClassicChatMessage msg,
    required BubbleBurstShape shape,
    required List<ClassicCastMember> cast,
    required Map<String, String> overrides,
    required ClassicChatPalette palette,
    required bool dark,
    required bool isGroup,
    required bool isLine,
    required bool isWhatsApp,
    required bool isTelegram,
    required bool isMessenger,
    required bool isGlass,
    required bool isIg,
    required bool isDiscord,
    required bool isKakao,
    required bool isBumble,
    required bool isXDm,
    required bool isSmsMode,
    required ClassicCastMember primary,
    Color? customMeBg,
    Color? customMeFg,
    double fontScale = 1.0,
    String resolvedEmojiStyle = 'native',
  }) {
    if (msg.kind == 'separator') {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: dark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.black.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(999),
          ),
          child: ClassicEmojiText(
            msg.text,
            emojiStyle: resolvedEmojiStyle,
            style: TextStyle(
              fontSize: 11 * fontScale,
              fontWeight: FontWeight.w600,
              color: palette.subText,
            ),
          ),
        ),
      );
    }

    if (msg.kind == 'call_pill') {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: palette.headerBg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            msg.text,
            style: TextStyle(
              fontSize: 11.5 * fontScale,
              color: palette.otherText,
            ),
          ),
        ),
      );
    }

    final senderChar = ClassicStudioLogic.resolveParticipant(
      cast,
      msg.senderId.isNotEmpty ? msg.senderId : msg.sender,
      overrides: overrides,
    );
    Color bubbleColor = msg.isMe
        ? (customMeBg ?? (isSmsMode ? const Color(0xFF34C759) : palette.meBubble))
        : palette.otherBubble;
    Color textColor = msg.isMe
        ? (customMeFg ?? palette.meText)
        : palette.otherText;
    if (msg.bubbleColor == 'blue') {
      bubbleColor = const Color(0xFF007AFF);
      textColor = Colors.white;
    } else if (msg.bubbleColor == 'green') {
      bubbleColor = const Color(0xFF34C759);
      textColor = Colors.white;
    } else if (msg.bubbleColor == 'gray') {
      bubbleColor = dark ? const Color(0xFF262629) : const Color(0xFFE9E9EB);
      textColor = dark ? const Color(0xFFF8FAFC) : const Color(0xFF111827);
    }

    final radius = BorderRadius.only(
      topLeft: Radius.circular(!msg.isMe && !shape.isFirstInBurst ? 6 : 18),
      bottomLeft: Radius.circular(!msg.isMe && !shape.isLastInBurst ? 6 : 18),
      topRight: Radius.circular(msg.isMe && !shape.isFirstInBurst ? 6 : 18),
      bottomRight: Radius.circular(msg.isMe && !shape.isLastInBurst ? 6 : 18),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: msg.reaction.isNotEmpty ? 12 : 4),
      child: Row(
        mainAxisAlignment: msg.isMe
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!msg.isMe &&
              (isGroup ||
                  isIg ||
                  isMessenger ||
                  isDiscord ||
                  isKakao ||
                  isBumble ||
                  isXDm))
            shape.isLastInBurst
                ? Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ClassicCanvasAvatar(
                      participant: senderChar,
                      size: 26,
                    ),
                  )
                : const SizedBox(width: 32),
          if (msg.isMe && isLine)
            Padding(
              padding: const EdgeInsets.only(right: 6, bottom: 2),
              child: Text(
                '${msg.status == 'read' ? 'Read\n' : ''}${msg.time}',
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 10, color: Colors.white),
              ),
            ),
          if (msg.isMe && isKakao && msg.status != 'read')
            const Padding(
              padding: EdgeInsets.only(right: 5, bottom: 3),
              child: Text(
                '1',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFFEE500),
                ),
              ),
            ),
          Flexible(
            child: Column(
              crossAxisAlignment: msg.isMe
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                if ((isGroup || isDiscord) && shape.showSenderName)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          senderChar.displayName,
                          style: TextStyle(
                            fontSize: 11.5 * fontScale,
                            fontWeight: FontWeight.w600,
                            color: _parseColor(
                              senderChar.roleColor,
                              const Color(0xFF0284C7),
                            ),
                          ),
                        ),
                        if (isDiscord && senderChar.roleTag.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: _parseColor(
                                senderChar.roleColor,
                                const Color(0xFF5865F2),
                              ).withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              senderChar.roleTag.toUpperCase(),
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: _parseColor(
                                  senderChar.roleColor,
                                  const Color(0xFF5865F2),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (shape.showTail &&
                        !isIg &&
                        !isMessenger &&
                        !isDiscord &&
                        !isBumble &&
                        !isXDm)
                      Positioned(
                        bottom: 0,
                        right: msg.isMe ? -6 : null,
                        left: msg.isMe ? null : -6,
                        child: CustomPaint(
                          size: const Size(12, 16),
                          painter: _BubbleTailPainter(
                            color: bubbleColor,
                            isMe: msg.isMe,
                          ),
                        ),
                      ),
                    Container(
                      constraints: const BoxConstraints(maxWidth: 380),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: bubbleColor,
                        borderRadius: radius,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (msg.storyReply != null &&
                              (isWhatsApp || isIg || isGlass || isBumble || isXDm))
                            _buildStoryReplyCard(
                              storyReply: msg.storyReply!,
                              textColor: textColor,
                              dark: dark,
                              isWhatsApp: isWhatsApp,
                              fontScale: fontScale,
                              resolvedEmojiStyle: resolvedEmojiStyle,
                            ),
                          if (msg.replyToText.isNotEmpty)
                            Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: ClassicEmojiText(
                                '${msg.replyToSender}: ${msg.replyToText}',
                                emojiStyle: resolvedEmojiStyle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12 * fontScale,
                                  color: textColor.withValues(alpha: 0.8),
                                ),
                              ),
                            ),
                          if (msg.photos.isNotEmpty) ...[
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                for (final p in msg.photos.take(6))
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Image.network(
                                      ClassicFase6Logic.resolveDisplayMediaUrl(
                                        p,
                                      ),
                                      width: msg.photos.length == 1 ? 210 : 96,
                                      height: msg.photos.length == 1 ? 150 : 88,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          const SizedBox.shrink(),
                                    ),
                                  ),
                              ],
                            ),
                            if (msg.text.isNotEmpty) const SizedBox(height: 6),
                          ],
                          if (msg.kind == 'voice')
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.play_arrow_rounded,
                                  color: textColor,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  msg.voiceDuration.isNotEmpty
                                      ? 'Voice · ${msg.voiceDuration}'
                                      : 'Voice · 0:14',
                                  style: TextStyle(
                                    fontSize: 14 * fontScale,
                                    color: textColor,
                                  ),
                                ),
                              ],
                            )
                          else if (msg.kind == 'typing')
                            Text(
                              '• • •',
                              style: TextStyle(
                                fontSize: 15 * fontScale,
                                color: textColor,
                              ),
                            )
                          else
                            ClassicEmojiText(
                              msg.text,
                              emojiStyle: resolvedEmojiStyle,
                              style: TextStyle(
                                fontSize: 15.5 * fontScale,
                                height: 1.35,
                                fontStyle: msg.kind == 'unsent'
                                    ? FontStyle.italic
                                    : FontStyle.normal,
                                color: textColor,
                              ),
                            ),
                          if (!isLine && !isGlass && msg.kind != 'typing')
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    msg.time,
                                    style: TextStyle(
                                      fontSize: 10.5 * fontScale,
                                      color: textColor.withValues(alpha: 0.7),
                                    ),
                                  ),
                                  if (msg.isMe &&
                                      (isWhatsApp || isTelegram)) ...[
                                    const SizedBox(width: 3),
                                    Icon(
                                      Icons.done_all_rounded,
                                      size: 13,
                                      color: msg.status == 'read' && isWhatsApp
                                          ? const Color(0xFF34B7F1)
                                          : textColor.withValues(alpha: 0.7),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (msg.reaction.isNotEmpty)
                      Positioned(
                        bottom: -10,
                        right: msg.isMe ? 8 : null,
                        left: msg.isMe ? null : 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: dark
                                ? const Color(0xFF27272A)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.black.withValues(alpha: 0.1),
                            ),
                          ),
                          child: ClassicEmojiText(
                            msg.reaction,
                            emojiStyle: resolvedEmojiStyle,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                  ],
                ),
                if (msg.isMe && shape.isLastInBurst && isGlass)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      msg.status == 'read' ? 'Dibaca ${msg.time}' : 'Terkirim',
                      style: TextStyle(fontSize: 10.5, color: palette.subText),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStoryReplyCard({
    required Map<String, dynamic> storyReply,
    required Color textColor,
    required bool dark,
    required bool isWhatsApp,
    required double fontScale,
    required String resolvedEmojiStyle,
  }) {
    final platform = (storyReply['platform'] ?? 'ig_story').toString();
    final isWaStatus = platform == 'wa_status';
    final authorName = (storyReply['authorName'] ?? '').toString().trim();
    final caption = (storyReply['caption'] ?? '').toString().trim();
    final imageUrl = ClassicFase6Logic.resolveDisplayMediaUrl(
      storyReply['imageUrl'],
    );
    final preset = resolveClassicStoryBgPreset(storyReply['bgPreset']);
    final gradientColors = preset.colors.map(Color.new).toList();

    final label = isWaStatus
        ? (authorName.isNotEmpty ? 'Status · $authorName' : 'Status')
        : (authorName.isNotEmpty
              ? 'Membalas story $authorName'
              : 'Membalas story');

    final accentColor = isWaStatus || isWhatsApp
        ? const Color(0xFF00A884)
        : const Color(0xFFEC4899);

    return Container(
      key: const Key('classic_story_reply_card'),
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: dark
            ? Colors.black.withValues(alpha: 0.24)
            : Colors.black.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border(
          left: BorderSide(color: accentColor, width: 3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Compact 9:16 thumbnail / gradient quote preview
          Container(
            width: 34,
            height: 60,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradientColors,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: imageUrl.isNotEmpty
                ? Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _miniStoryCaption(caption),
                  )
                : _miniStoryCaption(caption),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11 * fontScale,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
                if (caption.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  ClassicEmojiText(
                    caption,
                    emojiStyle: resolvedEmojiStyle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5 * fontScale,
                      color: textColor.withValues(alpha: 0.82),
                      height: 1.25,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniStoryCaption(String caption) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Text(
          caption.isEmpty ? 'Story' : caption,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 6.5,
            fontWeight: FontWeight.w600,
            height: 1.15,
          ),
        ),
      ),
    );
  }
}

class _BubbleTailPainter extends CustomPainter {
  _BubbleTailPainter({required this.color, required this.isMe});

  final Color color;
  final bool isMe;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final path = Path();
    if (isMe) {
      path
        ..moveTo(0, 0)
        ..cubicTo(
          0,
          size.height * 0.5,
          size.width * 0.25,
          size.height * 0.8,
          size.width,
          size.height * 0.96,
        )
        ..cubicTo(
          size.width * 0.45,
          size.height * 0.96,
          size.width * 0.12,
          size.height * 0.78,
          0,
          size.height * 0.62,
        )
        ..close();
    } else {
      path
        ..moveTo(size.width, 0)
        ..cubicTo(
          size.width,
          size.height * 0.5,
          size.width * 0.75,
          size.height * 0.8,
          0,
          size.height * 0.96,
        )
        ..cubicTo(
          size.width * 0.55,
          size.height * 0.96,
          size.width * 0.88,
          size.height * 0.78,
          size.width,
          size.height * 0.62,
        )
        ..close();
    }
    canvas.drawPath(path, paint);
    // Avoid unused dart:math warning when scaling paths in future phases
    min(0, 0);
  }

  @override
  bool shouldRepaint(covariant _BubbleTailPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isMe != isMe;
}
