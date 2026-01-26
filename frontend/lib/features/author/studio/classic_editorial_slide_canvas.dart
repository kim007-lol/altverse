import 'package:flutter/material.dart';

import 'classic_canvas_chrome.dart';
import 'classic_fase6_logic.dart';
import 'classic_panel_tokens.dart';
import 'classic_studio_logic.dart';

class _NarrationSkinColors {
  const _NarrationSkinColors({
    required this.bg,
    required this.text,
    required this.accent,
    required this.line,
  });

  final Color bg;
  final Color text;
  final Color accent;
  final Color line;
}

const Map<String, _NarrationSkinColors> _narrationPalettes = {
  'light': _NarrationSkinColors(
    bg: Color(0xFFFFFDF7),
    text: Color(0xFF1C1917),
    accent: Color(0xFFEAB308),
    line: Color(0xFFE7E5E4),
  ),
  'dark': _NarrationSkinColors(
    bg: Color(0xFF18181B),
    text: Color(0xFFF4F4F5),
    accent: Color(0xFFFBBF24),
    line: Color(0xFF27272A),
  ),
  'sticky_yellow': _NarrationSkinColors(
    bg: Color(0xFFFEF08A),
    text: Color(0xFF422006),
    accent: Color(0xFFCA8A04),
    line: Color(0xFFFDE047),
  ),
  'paper': _NarrationSkinColors(
    bg: Color(0xFFFBF7F0),
    text: Color(0xFF292524),
    accent: Color(0xFF9A3412),
    line: Color(0xFFE7DEC8),
  ),
  'ruled_paper': _NarrationSkinColors(
    bg: Color(0xFFFFFFFF),
    text: Color(0xFF1E293B),
    accent: Color(0xFFEF4444),
    line: Color(0xFFBFDBFE),
  ),
  'kraft_paper': _NarrationSkinColors(
    bg: Color(0xFFD6B78D),
    text: Color(0xFF2E1E0F),
    accent: Color(0xFF78350F),
    line: Color(0xFFC09A6B),
  ),
  'crumpled_paper': _NarrationSkinColors(
    bg: Color(0xFFF8FAFC),
    text: Color(0xFF1E293B),
    accent: Color(0xFF475569),
    line: Color(0xFFCBD5E1),
  ),
  'creative_bg': _NarrationSkinColors(
    bg: Color(0xFF111827),
    text: Color(0xFFF8FAFC),
    accent: Color(0xFF38BDF8),
    line: Color(0xFF334155),
  ),
};

class ClassicEditorialSlideCanvas extends StatelessWidget {
  const ClassicEditorialSlideCanvas({
    super.key,
    required this.mode,
    required this.skin,
    required this.cast,
    required this.docJson,
    this.theme = 'light',
    this.aspectRatio = '4:5',
    this.watermarkText,
    this.slideNumber,
  });

  final String mode;
  final String skin;
  final List<ClassicCastMember> cast;
  final Map<String, dynamic> docJson;
  final String theme;
  final String aspectRatio;
  final String? watermarkText;
  final int? slideNumber;

  @override
  Widget build(BuildContext context) {
    final spec = ClassicPanelTokens.ratioSpec(aspectRatio);
    final rawWatermark =
        (docJson['watermarkText'] ?? watermarkText ?? '').toString();
    final normMode = mode.trim().toLowerCase();

    return Container(
      width: spec.logicalWidth.toDouble(),
      height: spec.logicalHeight.toDouble(),
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(20),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: ClassicPanelTokens.fontFamily),
        child: normMode == 'lockscreen'
            ? _buildLockscreen(rawWatermark)
            : normMode == 'call'
                ? _buildCall(rawWatermark)
                : _buildNarration(rawWatermark),
      ),
    );
  }

  Widget _buildNarration(String rawWatermark) {
    final narSkin = ClassicStudioLogic.normalizeNarrationSkin(skin);
    final pal = _narrationPalettes[narSkin] ?? _narrationPalettes['paper']!;
    final nar = ClassicStudioLogic.extractNarrationDoc(docJson);
    final statusBar = (docJson['statusBar'] as Map?)?.cast<String, dynamic>() ??
        ClassicStudioLogic.statusBarPresets['malam_2115']!;

    final fontScale = clampClassicFontScale(docJson['fontScale'] as num?);
    final fontStyle = (nar['fontStyle'] ?? 'sans').toString();
    final fontSizePx =
        ((nar['fontSizePx'] as num?)?.toDouble() ?? 17.0) * fontScale;
    final alignKey = (nar['textAlign'] ?? 'center').toString();
    final textAlign = alignKey == 'left'
        ? TextAlign.left
        : alignKey == 'right'
            ? TextAlign.right
            : TextAlign.center;
    final crossAlign = alignKey == 'left'
        ? CrossAxisAlignment.start
        : alignKey == 'right'
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.center;

    final highlightKey = (nar['highlightColor'] ?? 'none').toString();
    final highlightColor = highlightKey == 'yellow'
        ? const Color(0x8CFDE047)
        : highlightKey == 'pink'
            ? const Color(0x8CF9A8D4)
            : highlightKey == 'green'
                ? const Color(0x8C6EE7B7)
                : highlightKey == 'blue'
                    ? const Color(0x8C7DD3FC)
                    : null;

    final sceneHeader = (nar['sceneHeader'] ?? '').toString();
    final title = (nar['title'] ?? '').toString();
    final bodyText = (nar['text'] ?? '').toString();
    final bgImageUrl = (nar['backgroundImage'] ?? '').toString();
    final photos = (nar['photos'] as List?)?.cast<String>() ?? const <String>[];

    return Container(
      color: pal.bg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (narSkin == 'creative_bg' && bgImageUrl.isNotEmpty)
            Opacity(
              opacity: 0.55,
              child: Image.network(
                ClassicFase6Logic.resolveDisplayMediaUrl(bgImageUrl),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          if (narSkin == 'ruled_paper')
            CustomPaint(painter: _RuledPaperPainter(lineColor: pal.line)),
          if (narSkin == 'crumpled_paper')
            CustomPaint(painter: _CrumpledPaperPainter()),
          if (narSkin == 'sticky_yellow')
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [
                      Colors.black.withValues(alpha: 0.14),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ClassicPanelTokens.safeInset,
                  16,
                  ClassicPanelTokens.safeInset,
                  0,
                ),
                child: ClassicCanvasStatusBar(
                  statusBar: statusBar,
                  textColor: pal.text,
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: ClassicPanelTokens.safeInset +
                        (narSkin == 'ruled_paper' ? 16 : 0),
                    vertical: 16,
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: narSkin == 'creative_bg'
                        ? const EdgeInsets.all(20)
                        : EdgeInsets.zero,
                    decoration: narSkin == 'creative_bg'
                        ? BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(24),
                          )
                        : null,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: crossAlign,
                      children: [
                        if (sceneHeader.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              sceneHeader.toUpperCase(),
                              textAlign: textAlign,
                              style: TextStyle(
                                fontSize: 11 * fontScale,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 2.2,
                                color: pal.accent,
                              ),
                            ),
                          ),
                        if (title.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              title,
                              textAlign: textAlign,
                              style: TextStyle(
                                fontSize: 22 * fontScale,
                                fontWeight: FontWeight.w700,
                                height: 1.25,
                                color: pal.text,
                              ),
                            ),
                          ),
                        Flexible(
                          child: SingleChildScrollView(
                            physics: const NeverScrollableScrollPhysics(),
                            child: Container(
                              padding: highlightColor != null
                                  ? const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    )
                                  : EdgeInsets.zero,
                              decoration: highlightColor != null
                                  ? BoxDecoration(
                                      color: highlightColor,
                                      borderRadius: BorderRadius.circular(6),
                                    )
                                  : null,
                              child: Text(
                                bodyText,
                                textAlign: textAlign,
                                style: TextStyle(
                                  fontFamily: fontStyle == 'serif'
                                      ? 'Georgia'
                                      : fontStyle == 'mono'
                                          ? 'monospace'
                                          : ClassicPanelTokens.fontFamily,
                                  fontSize: fontSizePx,
                                  height: 1.55,
                                  fontWeight: nar['bold'] == true
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  fontStyle: nar['italic'] == true
                                      ? FontStyle.italic
                                      : FontStyle.normal,
                                  color: pal.text,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (photos.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              ClassicFase6Logic.resolveDisplayMediaUrl(photos.first),
                              height: 120,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const SizedBox.shrink(),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ClassicPanelTokens.safeInset,
                  0,
                  ClassicPanelTokens.safeInset,
                  10,
                ),
                child: ClassicSlideWatermarkBar(
                  watermarkText: rawWatermark,
                  textColor: pal.text,
                  slideNumber: slideNumber,
                  hideWatermark: docJson['showWatermark'] == false,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLockscreen(String rawWatermark) {
    final fontScale = clampClassicFontScale(docJson['fontScale'] as num?);
    final lock = ClassicStudioLogic.extractLockscreenDoc(docJson);
    final statusBar = (docJson['statusBar'] as Map?)?.cast<String, dynamic>() ??
        ClassicStudioLogic.statusBarPresets['malam_2115']!;
    final overrides =
        (docJson['participantNameOverrides'] as Map?)?.cast<String, String>() ??
            const <String, String>{};
    final preset = (lock['wallpaperPreset'] ?? 'midnight').toString();
    final wallpaperUrl = (lock['wallpaperUrl'] ?? '').toString();
    final music = (lock['musicPlayer'] as Map).cast<String, dynamic>();
    final notifs = (lock['notifications'] as List).cast<Map<String, dynamic>>();

    final gradientColors = preset == 'sunset'
        ? const [Color(0xFF4C1D95), Color(0xFFBE185D), Color(0xFFFB923C)]
        : preset == 'lavender'
            ? const [Color(0xFF1E1B4B), Color(0xFF4338CA), Color(0xFFA855F7)]
            : preset == 'noir'
                ? const [Color(0xFF18181B), Color(0xFF09090B)]
                : const [Color(0xFF0F172A), Color(0xFF312E81), Color(0xFF020617)];

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (wallpaperUrl.isNotEmpty)
            Opacity(
              opacity: 0.85,
              child: Image.network(
                ClassicFase6Logic.resolveDisplayMediaUrl(wallpaperUrl),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x4D000000),
                  Colors.transparent,
                  Color(0x99000000),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              ClassicPanelTokens.safeInset,
              14,
              ClassicPanelTokens.safeInset,
              10,
            ),
            child: Column(
              children: [
                ClassicCanvasStatusBar(
                  statusBar: statusBar,
                  textColor: Colors.white,
                ),
                if (lock['showDynamicIsland'] == true)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    width: 96,
                    height: 20,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.15),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (lock['showLockIcon'] == true) ...[
                      const Icon(Icons.lock_outline_rounded,
                          size: 13, color: Colors.white70),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      (lock['lockDate'] ?? 'Sabtu, 9 November').toString(),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
                Text(
                  (lock['lockTime'] ?? '09:41').toString(),
                  style: const TextStyle(
                    fontSize: 58,
                    fontWeight: FontWeight.w700,
                    height: 1.05,
                    letterSpacing: -1,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                if (music['enabled'] == true)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFF0EA5E9).withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.music_note_rounded,
                              color: Colors.white, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (music['title'] ?? '').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                (music['artist'] ?? '').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.white70,
                                ),
                              ),
                              const SizedBox(height: 5),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: LinearProgressIndicator(
                                  minHeight: 4,
                                  value: (music['progress'] as num?)?.toDouble() ??
                                      0.65,
                                  backgroundColor: Colors.white24,
                                  valueColor: const AlwaysStoppedAnimation(
                                    Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.pause_rounded,
                            color: Colors.white, size: 18),
                      ],
                    ),
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: SingleChildScrollView(
                    physics: const NeverScrollableScrollPhysics(),
                    child: Column(
                      children: [
                        for (final n in notifs)
                          _buildNotifCard(n, overrides, fontScale: fontScale),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: Color(0x26FFFFFF),
                        child: Icon(Icons.flashlight_on_rounded,
                            color: Colors.white, size: 17),
                      ),
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: Color(0x26FFFFFF),
                        child: Icon(Icons.camera_alt_rounded,
                            color: Colors.white, size: 17),
                      ),
                    ],
                  ),
                ),
                ClassicSlideWatermarkBar(
                  watermarkText: rawWatermark,
                  textColor: Colors.white,
                  slideNumber: slideNumber,
                  hideWatermark: docJson['showWatermark'] == false,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotifCard(
    Map<String, dynamic> n,
    Map<String, String> overrides, {
    double fontScale = 1.0,
  }) {
    final sender = ClassicStudioLogic.resolveParticipant(
      cast,
      (n['senderId'] ?? 'c_lead').toString(),
      overrides: overrides,
    );
    final app = (n['app'] ?? 'imessage').toString();
    final badgeLabel = app == 'whatsapp'
        ? 'WHATSAPP'
        : app == 'instagram'
            ? 'INSTAGRAM'
            : app == 'x'
                ? 'X'
                : app == 'tiktok'
                    ? 'TIKTOK'
                    : 'MESSAGES';
    final badgeColor = app == 'whatsapp'
        ? const Color(0xFF10B981)
        : app == 'instagram'
            ? const Color(0xFFE1306C)
            : app == 'x'
                ? const Color(0xFF0F172A)
                : app == 'tiktok'
                    ? const Color(0xFFFE2C55)
                    : const Color(0xFF22C55E);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClassicCanvasAvatar(participant: sender, size: 32),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        sender.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12 * fontScale,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        badgeLabel,
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      (n['time'] ?? '').toString(),
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  (n['text'] ?? '').toString(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5 * fontScale,
                    height: 1.32,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCall(String rawWatermark) {
    final fontScale = clampClassicFontScale(docJson['fontScale'] as num?);
    final callSkin = ClassicStudioLogic.normalizeCallSkin(skin);
    final call = ClassicStudioLogic.extractCallDoc(docJson);
    final statusBar = (docJson['statusBar'] as Map?)?.cast<String, dynamic>() ??
        ClassicStudioLogic.statusBarPresets['malam_2115']!;
    final overrides =
        (docJson['participantNameOverrides'] as Map?)?.cast<String, String>() ??
            const <String, String>{};
    final primary = ClassicStudioLogic.resolveParticipant(
      cast,
      (call['contactId'] ?? 'c_lead').toString(),
      overrides: overrides,
    );
    final keys = (call['participantKeys'] as List).cast<String>();
    final participants = keys.isNotEmpty
        ? keys
            .map((k) => ClassicStudioLogic.resolveParticipant(
                  cast,
                  k,
                  overrides: overrides,
                ))
            .toList()
        : (cast.isNotEmpty ? cast.take(6).toList() : [primary]);

    final isDiscordVc = callSkin == 'discord_call';
    final isGroup = callSkin == 'group_facetime' || isDiscordVc;

    return Container(
      decoration: BoxDecoration(
        color: isDiscordVc ? const Color(0xFF1E1F22) : null,
        gradient: isDiscordVc
            ? null
            : const RadialGradient(
                center: Alignment.topCenter,
                radius: 1.2,
                colors: [Color(0xFF1E293B), Color(0xFF090D16), Color(0xFF020408)],
              ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          ClassicPanelTokens.safeInset,
          16,
          ClassicPanelTokens.safeInset,
          10,
        ),
        child: Column(
          children: [
            ClassicCanvasStatusBar(
              statusBar: statusBar,
              textColor: Colors.white,
            ),
            const SizedBox(height: 10),
            Expanded(
              child: isGroup
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              isDiscordVc
                                  ? 'Discord · ${call['channelName']}'
                                  : 'Group FaceTime',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Colors.white70,
                              ),
                            ),
                            Text(
                              (call['callDuration'] ?? '04:12').toString(),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF34D399),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Flexible(
                          child: GridView.count(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisCount: participants.length <= 2 ? 1 : 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: participants.length <= 2 ? 2.1 : 1.35,
                            children: [
                              for (var i = 0; i < participants.length && i < 6; i++)
                                Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(
                                      alpha: i == 0 ? 0.1 : 0.05,
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: i == 0
                                          ? const Color(0xFF34D399)
                                          : Colors.white12,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      ClassicCanvasAvatar(
                                        participant: participants[i],
                                        size: 48,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        participants[i].displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (callSkin == 'ios_video')
                          Container(
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.videocam_rounded,
                                    size: 14, color: Color(0xFF34D399)),
                                SizedBox(width: 6),
                                Text(
                                  'FaceTime Video · PIP Aktif',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ClassicCanvasAvatar(participant: primary, size: 96),
                        const SizedBox(height: 14),
                        Text(
                          primary.displayName,
                          style: TextStyle(
                            fontSize: 25 * fontScale,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${call['callStatus']} · ${call['callDuration']}',
                          style: TextStyle(
                            fontSize: 14 * fontScale,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF34D399),
                          ),
                        ),
                        if ((call['caption'] ?? '').toString().isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(top: 14),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              '"${call['caption']}"',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13.5 * fontScale,
                                fontStyle: FontStyle.italic,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _callBtn(
                    call['micMuted'] == true
                        ? Icons.mic_off_rounded
                        : Icons.mic_rounded,
                    Colors.white.withValues(alpha: 0.15),
                  ),
                  const SizedBox(width: 16),
                  _callBtn(
                    Icons.videocam_rounded,
                    Colors.white.withValues(alpha: 0.15),
                  ),
                  const SizedBox(width: 16),
                  _callBtn(
                    Icons.volume_up_rounded,
                    Colors.white.withValues(alpha: 0.15),
                  ),
                  const SizedBox(width: 16),
                  _callBtn(
                    Icons.call_end_rounded,
                    const Color(0xFFE11D48),
                  ),
                ],
              ),
            ),
            ClassicSlideWatermarkBar(
              watermarkText: rawWatermark,
              textColor: Colors.white,
              slideNumber: slideNumber,
              hideWatermark: docJson['showWatermark'] == false,
            ),
          ],
        ),
      ),
    );
  }

  Widget _callBtn(IconData icon, Color bg) {
    return CircleAvatar(
      radius: 22,
      backgroundColor: bg,
      child: Icon(icon, color: Colors.white, size: 20),
    );
  }
}

class _RuledPaperPainter extends CustomPainter {
  const _RuledPaperPainter({required this.lineColor});

  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rulePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1;
    for (double y = 76; y < size.height - 40; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), rulePaint);
    }
    final marginPaint = Paint()
      ..color = const Color(0x59EF4444)
      ..strokeWidth = 1.2;
    canvas.drawLine(const Offset(42, 0), Offset(42, size.height), marginPaint);
  }

  @override
  bool shouldRepaint(covariant _RuledPaperPainter old) =>
      old.lineColor != lineColor;
}

class _CrumpledPaperPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p1 = Paint()
      ..color = const Color(0x0A0F172A)
      ..strokeWidth = 1.2;
    for (double i = -size.height; i < size.width; i += 96) {
      canvas.drawLine(Offset(i, 0), Offset(i + size.height * 0.45, size.height), p1);
      canvas.drawLine(Offset(i + 48, size.height), Offset(i + 120, 0), p1);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

