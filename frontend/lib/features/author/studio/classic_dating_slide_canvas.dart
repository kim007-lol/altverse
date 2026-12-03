import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'classic_canvas_chrome.dart';
import 'classic_dating_logic.dart';
import 'classic_emoji_text.dart';
import 'classic_fase6_logic.dart';
import 'classic_panel_tokens.dart';
import 'classic_studio_logic.dart';

class ClassicDatingSlideCanvas extends StatelessWidget {
  const ClassicDatingSlideCanvas({
    super.key,
    required this.skin,
    required this.cast,
    required this.docJson,
    this.theme = 'light',
    this.aspectRatio = '4:5',
    this.watermarkText,
    this.slideNumber,
    this.emojiStyle = 'native',
  });

  final String skin;
  final String theme;
  final String aspectRatio;
  final String? watermarkText;
  final int? slideNumber;
  final String emojiStyle;
  final List<ClassicCastMember> cast;
  final Map<String, dynamic> docJson;

  @override
  Widget build(BuildContext context) {
    final safeSkin = ClassicDatingLogic.normalizeSkin(skin);
    final dark = theme == 'dark';
    final spec = ClassicPanelTokens.ratioSpec(aspectRatio);
    final fontScale = clampClassicFontScale(docJson['fontScale'] as num?);
    final resolvedEmojiStyle = normalizeClassicEmojiStyle(
      docJson['emojiStyle'] ?? emojiStyle,
    );
    final showStatusBar = docJson['showStatusBar'] != false;
    final statusBar =
        (docJson['statusBar'] as Map?)?.cast<String, dynamic>() ??
        const {'time': '21:15', 'network': '5G', 'battery': 84};

    final isMatch = safeSkin == 'bumble_match';
    final bgColor = isMatch
        ? (dark ? const Color(0xFF1A160B) : const Color(0xFFFFC629))
        : (dark ? const Color(0xFF121212) : const Color(0xFFFFFFFF));
    final chromeText = isMatch
        ? (dark ? const Color(0xFFFEF3C7) : const Color(0xFF1A1A1A))
        : (dark ? const Color(0xFFF8FAFC) : const Color(0xFF1A1A1A));
    final subText = isMatch
        ? (dark ? const Color(0xFFFDE68A) : const Color(0xFF422006))
        : (dark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280));
    final wm = ClassicPanelTokens.clampWatermarkText(
      docJson['watermarkText']?.toString() ?? watermarkText,
    );

    final Widget body = isMatch
        ? _buildMatchBody(dark, resolvedEmojiStyle)
        : _buildSwipeBody(dark, chromeText, resolvedEmojiStyle);

    return SizedBox(
      width: spec.logicalWidth.toDouble(),
      height: spec.logicalHeight.toDouble(),
      child: Material(
        color: bgColor,
        child: DefaultTextStyle(
          style: TextStyle(
            fontFamily: ClassicPanelTokens.fontFamily,
            color: chromeText,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ClassicPanelTokens.safeInset,
              vertical: 14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showStatusBar)
                  ClassicCanvasStatusBar(
                    statusBar: statusBar,
                    textColor: chromeText,
                  ),
                const SizedBox(height: 8),
                Expanded(
                  child: ClipRect(
                    child: fontScale == 1.0
                        ? body
                        : MediaQuery(
                            data: MediaQuery.of(context).copyWith(
                              textScaler: TextScaler.linear(fontScale),
                            ),
                            child: body,
                          ),
                  ),
                ),
                ClassicSlideWatermarkBar(
                  watermarkText: wm,
                  textColor: subText,
                  slideNumber: slideNumber,
                  hideWatermark: docJson['showWatermark'] == false,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSwipeBody(bool dark, Color chromeText, String resolvedEmojiStyle) {
    final d = ClassicDatingLogic.extractBumbleSwipeDoc(docJson);
    final photoUrl = ClassicFase6Logic.resolveDisplayMediaUrl(d['cardPhotoUrl']);
    final photoCount = (d['photoCount'] as int?) ?? 4;
    final activeIdx = (d['activePhotoIndex'] as int?) ?? 1;
    final swipeState = d['swipeState'].toString();
    final isLeft = swipeState == 'left';
    final isRight = swipeState == 'right';
    final angle = isLeft
        ? -4 * math.pi / 180
        : isRight
            ? 4 * math.pi / 180
            : 0.0;

    final chips = <MapEntry<IconData, String>>[
      if (d['job'].toString().isNotEmpty)
        MapEntry(Icons.work_outline_rounded, d['job'].toString()),
      if (d['school'].toString().isNotEmpty)
        MapEntry(Icons.school_outlined, d['school'].toString()),
      if (d['distance'].toString().isNotEmpty)
        MapEntry(Icons.location_on_outlined, d['distance'].toString()),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(Icons.menu_rounded, color: chromeText, size: 22),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFC629),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(
                    Icons.hive_rounded,
                    size: 13,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'bumble',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: dark ? const Color(0xFFFFC629) : const Color(0xFF1A1A1A),
                  ),
                ),
              ],
            ),
            Icon(Icons.tune_rounded, color: chromeText, size: 20),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Transform.rotate(
              key: const Key('bumble_swipe_card_transform'),
              angle: angle,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF2B2418),
                      Color(0xFF1E293B),
                      Color(0xFF0F172A),
                    ],
                  ),
                  border: Border.all(
                    color: isRight
                        ? const Color(0xFFFFC629)
                        : isLeft
                            ? const Color(0xFFF43F5E)
                            : Colors.white12,
                    width: (isLeft || isRight) ? 2.5 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (photoUrl.isNotEmpty)
                      Image.network(
                        photoUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _portraitFallback(d['name'].toString()),
                      )
                    else
                      _portraitFallback(d['name'].toString()),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.0, 0.28, 0.58, 1.0],
                          colors: [
                            Colors.black.withValues(alpha: 0.42),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.32),
                            Colors.black.withValues(alpha: 0.88),
                          ],
                        ),
                      ),
                    ),
                    // Top photo progress bars
                    Positioned(
                      top: 12,
                      left: 14,
                      right: 14,
                      child: Row(
                        children: [
                          for (var i = 1; i <= photoCount; i++) ...[
                            if (i > 1) const SizedBox(width: 5),
                            Expanded(
                              child: Container(
                                height: 3.5,
                                decoration: BoxDecoration(
                                  color: i == activeIdx
                                      ? Colors.white
                                      : Colors.white.withValues(alpha: 0.35),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (isLeft || isRight)
                      Positioned(
                        top: 34,
                        left: isRight ? 18 : null,
                        right: isLeft ? 18 : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isRight
                                ? const Color(0xFFFFC629)
                                : const Color(0xFFF43F5E),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            isRight ? 'LIKE' : 'PASS',
                            style: TextStyle(
                              color: isRight ? const Color(0xFF1A1A1A) : Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ),
                    // Bottom profile details
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 16,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '${d['name']}, ${d['age']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 23,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (d['verified'] == true) ...[
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.verified_rounded,
                                  color: Color(0xFF38BDF8),
                                  size: 20,
                                ),
                              ],
                            ],
                          ),
                          if (chips.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final chip in chips)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.45),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.2),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          chip.key,
                                          size: 13,
                                          color: Colors.white70,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            chip.value,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                          if (d['bio'].toString().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            ClassicEmojiText(
                              d['bio'].toString(),
                              emojiStyle: resolvedEmojiStyle,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              key: const Key('bumble_action_pass'),
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isLeft
                    ? const Color(0xFFF43F5E)
                    : (dark ? const Color(0xFF262626) : const Color(0xFFF3F4F6)),
                border: Border.all(
                  color: isLeft
                      ? const Color(0xFFF43F5E)
                      : (dark ? Colors.white12 : Colors.black12),
                ),
              ),
              child: Icon(
                Icons.close_rounded,
                size: 28,
                color: isLeft
                    ? Colors.white
                    : (dark ? Colors.white70 : const Color(0xFF374151)),
              ),
            ),
            const SizedBox(width: 24),
            Container(
              key: const Key('bumble_action_like'),
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isRight
                    ? const Color(0xFFFFC629)
                    : (dark ? const Color(0xFF262626) : const Color(0xFFF3F4F6)),
                border: Border.all(
                  color: isRight
                      ? const Color(0xFFF59E0B)
                      : (dark ? Colors.white12 : Colors.black12),
                ),
              ),
              child: Icon(
                Icons.favorite_rounded,
                size: 26,
                color: isRight
                    ? const Color(0xFF1A1A1A)
                    : (dark ? const Color(0xFFFFC629) : const Color(0xFFD97706)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _portraitFallback(String name) {
    final initial = name.trim().isEmpty ? 'B' : name.trim()[0].toUpperCase();
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF451A03), Color(0xFF78350F), Color(0xFF1E293B)],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: 88,
          fontWeight: FontWeight.w800,
          color: Colors.white.withValues(alpha: 0.25),
        ),
      ),
    );
  }

  Widget _buildMatchBody(bool dark, String resolvedEmojiStyle) {
    final d = ClassicDatingLogic.extractBumbleMatchDoc(docJson);
    final avatar1 = ClassicFase6Logic.resolveDisplayMediaUrl(d['matchAvatarUrl']);
    final avatar2 = ClassicFase6Logic.resolveDisplayMediaUrl(
      d['secondAvatarUrl'],
    );
    final primaryFg = dark ? const Color(0xFFFEF3C7) : const Color(0xFF1A1A1A);
    final secondaryFg = dark ? const Color(0xFFFDE68A) : const Color(0xFF422006);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xFF29200C), Color(0xFF1A160B)]
              : const [Color(0xFFFFD54F), Color(0xFFFFC629)],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.hive_rounded, color: primaryFg, size: 20),
              const SizedBox(width: 6),
              Text(
                'bumble',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: primaryFg,
                ),
              ),
            ],
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 120,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _matchAvatarCircle(avatar1, d['matchName'].toString(), dark),
                        const SizedBox(width: 14),
                        _matchAvatarCircle(
                          avatar2,
                          d['secondName'].toString(),
                          dark,
                        ),
                      ],
                    ),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dark ? const Color(0xFFFFC629) : Colors.white,
                        border: Border.all(
                          color: dark
                              ? const Color(0xFF1A160B)
                              : const Color(0xFFFFC629),
                          width: 3,
                        ),
                      ),
                      child: const Icon(
                        Icons.favorite_rounded,
                        size: 19,
                        color: Color(0xFF1A1A1A),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ClassicEmojiText(
                d['headline'].toString(),
                emojiStyle: resolvedEmojiStyle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: primaryFg,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${d['matchName']} & ${d['secondName']}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: primaryFg,
                ),
              ),
              const SizedBox(height: 8),
              ClassicEmojiText(
                d['subtitle'].toString(),
                emojiStyle: resolvedEmojiStyle,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: secondaryFg,
                ),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF141720) : Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: dark
                    ? const Color(0x66FFC629)
                    : Colors.black.withValues(alpha: 0.08),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: ClassicEmojiText(
                    d['ctaText'].toString(),
                    emojiStyle: resolvedEmojiStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: dark ? Colors.white70 : const Color(0xFF4B5563),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Container(
                  width: 30,
                  height: 30,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFFFFC629),
                  ),
                  child: const Icon(
                    Icons.send_rounded,
                    size: 16,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _matchAvatarCircle(String url, String name, bool dark) {
    final initial = name.trim().isEmpty ? 'A' : name.trim()[0].toUpperCase();
    return Container(
      width: 102,
      height: 102,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: dark ? const Color(0xFFFFC629) : Colors.white,
      ),
      child: ClipOval(
        child: url.isNotEmpty
            ? Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _avatarFallback(initial),
              )
            : _avatarFallback(initial),
      ),
    );
  }

  Widget _avatarFallback(String initial) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF334155), Color(0xFF0F172A)],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 34,
        ),
      ),
    );
  }
}
