import 'package:flutter/material.dart';

import 'classic_emoji_text.dart';
import 'classic_fase6_logic.dart';
import 'classic_panel_tokens.dart';
import 'classic_studio_logic.dart';

Color parseClassicColor(String hex, Color fallback) {
  final cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length == 6) {
    final value = int.tryParse('FF$cleaned', radix: 16);
    if (value != null) return Color(value);
  }
  return fallback;
}

class ClassicCanvasStatusBar extends StatelessWidget {
  const ClassicCanvasStatusBar({
    super.key,
    required this.statusBar,
    required this.textColor,
  });

  final Map<String, dynamic> statusBar;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final timeStr = (statusBar['time'] ?? '21:15').toString();
    final netStr = (statusBar['network'] ?? '5G').toString();
    final carrier = (statusBar['carrier'] ?? '').toString();
    final battery = (statusBar['battery'] as num?)?.toInt() ?? 80;
    final showBatteryPercent = statusBar['showBatteryPercent'] != false;
    final airplaneMode = statusBar['airplaneMode'] == true;
    final bluetooth = statusBar['bluetooth'] == true;
    final signalBars = ((statusBar['signalBars'] as num?)?.toInt() ?? 4).clamp(0, 4);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              timeStr,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
            if (carrier.isNotEmpty) ...[
              const SizedBox(width: 5),
              Text(
                carrier,
                style: TextStyle(
                  fontSize: 10.5,
                  color: textColor.withValues(alpha: 0.72),
                ),
              ),
            ],
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (bluetooth) ...[
              Icon(Icons.bluetooth, size: 12, color: textColor.withValues(alpha: 0.85)),
              const SizedBox(width: 3),
            ],
            if (airplaneMode)
              Icon(Icons.airplanemode_active, size: 13, color: textColor)
            else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var b = 1; b <= 4; b++)
                    Container(
                      width: 2.2,
                      height: 3.0 + b * 1.8,
                      margin: const EdgeInsets.only(right: 1.5),
                      decoration: BoxDecoration(
                        color: b <= signalBars
                            ? textColor
                            : textColor.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 4),
              Text(
                netStr,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ],
            const SizedBox(width: 6),
            Container(
              width: 24,
              height: 12,
              padding: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(
                border: Border.all(color: textColor),
                borderRadius: BorderRadius.circular(4),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: (battery.clamp(8, 100)) / 100,
                child: Container(
                  decoration: BoxDecoration(
                    color: battery <= 15 ? const Color(0xFFEF4444) : textColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            if (showBatteryPercent) ...[
              const SizedBox(width: 3),
              Text(
                '$battery%',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class ClassicCanvasAvatar extends StatelessWidget {
  const ClassicCanvasAvatar({
    super.key,
    required this.participant,
    this.size = 36,
    this.ringGradient = false,
    this.ringBgColor = Colors.white,
  });

  final ClassicCastMember participant;
  final double size;
  final bool ringGradient;
  final Color ringBgColor;

  @override
  Widget build(BuildContext context) {
    final safeUrl = ClassicFase6Logic.resolveDisplayMediaUrl(participant.avatarUrl);
    Widget inner;
    if (safeUrl.startsWith('http://') || safeUrl.startsWith('https://')) {
      inner = ClipOval(
        child: Image.network(
          safeUrl,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _fallbackCircle(),
        ),
      );
    } else {
      inner = _fallbackCircle();
    }

    if (!ringGradient) return inner;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [Color(0xFFF59E0B), Color(0xFFEC4899), Color(0xFF8B5CF6)],
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(1.5),
        decoration: BoxDecoration(shape: BoxShape.circle, color: ringBgColor),
        child: inner,
      ),
    );
  }

  Widget _fallbackCircle() {
    final initial = participant.displayName.isNotEmpty
        ? participant.displayName.substring(0, 1).toUpperCase()
        : 'K';
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: parseClassicColor(participant.avatarColor, const Color(0xFF6366F1)),
      ),
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.42,
        ),
      ),
    );
  }
}

class ClassicVerifiedBadge extends StatelessWidget {
  const ClassicVerifiedBadge({
    super.key,
    required this.tier,
    this.size = 14,
  });

  final String tier;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (tier != 'blue' && tier != 'gold' && tier != 'grey') {
      return const SizedBox.shrink();
    }
    final fill = tier == 'gold'
        ? const Color(0xFFEAB308)
        : tier == 'grey'
            ? const Color(0xFF94A3B8)
            : const Color(0xFF1D9BF0);
    final checkColor = tier == 'gold' ? const Color(0xFF111827) : Colors.white;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: fill),
      child: Icon(Icons.check_rounded, size: size * 0.72, color: checkColor),
    );
  }
}

class ClassicRichSocialText extends StatelessWidget {
  const ClassicRichSocialText({
    super.key,
    required this.text,
    required this.baseColor,
    required this.accentColor,
    this.fontSize = 15,
    this.lineHeight = 1.38,
    this.prefixBold = '',
    this.emojiStyle = 'native',
  });

  final String text;
  final Color baseColor;
  final Color accentColor;
  final double fontSize;
  final double lineHeight;
  final String prefixBold;
  final String emojiStyle;

  @override
  Widget build(BuildContext context) {
    final tokens = ClassicStudioLogic.parseSocialTextTokens(text);
    final baseStyle = TextStyle(
      fontFamily: ClassicPanelTokens.fontFamily,
      fontSize: fontSize,
      height: lineHeight,
      color: baseColor,
    );
    final normEmoji = normalizeClassicEmojiStyle(emojiStyle);
    final spans = <InlineSpan>[
      if (prefixBold.isNotEmpty)
        TextSpan(
          text: '$prefixBold ',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
    ];
    for (final tok in tokens) {
      final tokenStyle = tok.highlight
          ? baseStyle.copyWith(color: accentColor, fontWeight: FontWeight.w500)
          : baseStyle;
      if (normEmoji == 'ios') {
        spans.addAll(
          buildClassicEmojiSpans(
            tok.text,
            emojiStyle: normEmoji,
            style: tokenStyle,
            fallbackFontSize: fontSize,
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: tok.text,
            style: tok.highlight
                ? TextStyle(color: accentColor, fontWeight: FontWeight.w500)
                : null,
          ),
        );
      }
    }
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: spans,
      ),
    );
  }
}

class ClassicSlideWatermarkBar extends StatelessWidget {
  const ClassicSlideWatermarkBar({
    super.key,
    required this.watermarkText,
    required this.textColor,
    this.slideNumber,
    this.hideWatermark = false,
  });

  final String watermarkText;
  final Color textColor;
  final int? slideNumber;
  final bool hideWatermark;

  @override
  Widget build(BuildContext context) {
    if (hideWatermark) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Center(
          child: Container(
            width: 112,
            height: 4,
            decoration: BoxDecoration(
              color: textColor.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ),
      );
    }
    final clamped = ClassicPanelTokens.clampWatermarkText(watermarkText);
    final displayWatermark = clamped == ClassicPanelTokens.defaultWatermark
        ? ClassicPanelTokens.defaultWatermark
        : '${ClassicPanelTokens.defaultWatermark} · $clamped';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  displayWatermark,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: textColor.withValues(alpha: 0.62),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (slideNumber != null)
                Text(
                  '$slideNumber',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: textColor.withValues(alpha: 0.62),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            width: 112,
            height: 4,
            decoration: BoxDecoration(
              color: textColor.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ],
      ),
    );
  }
}
