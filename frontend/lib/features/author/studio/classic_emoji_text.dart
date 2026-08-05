import 'package:flutter/material.dart';

import 'classic_emoji_map.dart';

String normalizeClassicEmojiStyle(dynamic raw) {
  final norm = (raw ?? '').toString().trim().toLowerCase();
  return norm == 'ios' ? 'ios' : 'native';
}

class ClassicEmojiSegment {
  const ClassicEmojiSegment.text(this.text)
      : isEmoji = false,
        assetPath = null;

  const ClassicEmojiSegment.emoji(this.text, this.assetPath) : isEmoji = true;

  final bool isEmoji;
  final String text;
  final String? assetPath;
}

bool _isEmojiCandidateStart(int cp) {
  return cp >= 0x1F000 ||
      (cp >= 0x2600 && cp <= 0x27BF) ||
      (cp >= 0x2B00 && cp <= 0x2BFF);
}

String? _lookupEmojiAsset(List<int> clusterRunes) {
  if (clusterRunes.isEmpty) return null;
  final exactKey = clusterRunes.map((r) => r.toRadixString(16)).join('-');
  final exact = classicEmojiAssetMap[exactKey];
  if (exact != null) return exact;

  final noVs16 = clusterRunes
      .where((r) => r != 0xFE0F)
      .map((r) => r.toRadixString(16))
      .join('-');
  if (noVs16.isNotEmpty && noVs16 != exactKey) {
    final fallback = classicEmojiAssetMap[noVs16];
    if (fallback != null) return fallback;
  }
  return null;
}

/// Tokenizes [text] into plain text and bundled local iOS-style PNG emoji spans.
/// When [emojiStyle] is not `'ios'`, returns a single plain-text segment (or empty list).
List<ClassicEmojiSegment> tokenizeClassicEmojiSegments(
  String text,
  String emojiStyle,
) {
  if (text.isEmpty) return const <ClassicEmojiSegment>[];
  if (normalizeClassicEmojiStyle(emojiStyle) != 'ios') {
    return <ClassicEmojiSegment>[ClassicEmojiSegment.text(text)];
  }

  final runes = text.runes.toList(growable: false);
  final out = <ClassicEmojiSegment>[];
  final textBuf = StringBuffer();

  void flushText() {
    if (textBuf.isNotEmpty) {
      out.add(ClassicEmojiSegment.text(textBuf.toString()));
      textBuf.clear();
    }
  }

  var i = 0;
  while (i < runes.length) {
    final cp = runes[i];
    if (_isEmojiCandidateStart(cp)) {
      // Collect candidate emoji cluster: base + optional VS16 + up to 3 ZWJ extensions.
      final cluster = <int>[cp];
      var j = i + 1;
      if (j < runes.length && runes[j] == 0xFE0F) {
        cluster.add(runes[j]);
        j++;
      }
      var zwjSteps = 0;
      while (zwjSteps < 3 && j + 1 < runes.length && runes[j] == 0x200D) {
        cluster.add(runes[j]);
        cluster.add(runes[j + 1]);
        j += 2;
        if (j < runes.length && runes[j] == 0xFE0F) {
          cluster.add(runes[j]);
          j++;
        }
        zwjSteps++;
      }

      // Match longest valid bundled sequence first (greedy fallback down to base rune).
      String? matchedAsset;
      var matchedLen = 0;
      for (var len = cluster.length; len >= 1; len--) {
        if (cluster[len - 1] == 0x200D) continue;
        final candidate = cluster.sublist(0, len);
        final asset = _lookupEmojiAsset(candidate);
        if (asset != null) {
          matchedAsset = asset;
          matchedLen = len;
          break;
        }
      }

      if (matchedAsset != null && matchedLen > 0) {
        flushText();
        final rawCluster = String.fromCharCodes(cluster.sublist(0, matchedLen));
        out.add(ClassicEmojiSegment.emoji(rawCluster, matchedAsset));
        i += matchedLen;
        continue;
      }
    }

    textBuf.writeCharCode(cp);
    i++;
  }

  flushText();
  return out;
}

List<InlineSpan> buildClassicEmojiSpans(
  String text, {
  required String emojiStyle,
  TextStyle? style,
  double? fallbackFontSize,
}) {
  final segments = tokenizeClassicEmojiSegments(text, emojiStyle);
  final fontSize = style?.fontSize ?? fallbackFontSize ?? 15.0;
  final iconSize = fontSize * 1.18;
  return [
    for (final seg in segments)
      if (seg.isEmoji && seg.assetPath != null)
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 0.5),
            child: Image.asset(
              seg.assetPath!,
              width: iconSize,
              height: iconSize,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) => Text(seg.text, style: style),
            ),
          ),
        )
      else
        TextSpan(text: seg.text, style: style),
  ];
}

class ClassicEmojiText extends StatelessWidget {
  const ClassicEmojiText(
    this.text, {
    super.key,
    this.emojiStyle = 'native',
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final String emojiStyle;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    if (normalizeClassicEmojiStyle(emojiStyle) != 'ios') {
      return Text(
        text,
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final segments = tokenizeClassicEmojiSegments(text, emojiStyle);
    final hasEmoji = segments.any((s) => s.isEmoji);
    if (!hasEmoji) {
      return Text(
        text,
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final effectiveFontSize =
        style?.fontSize ?? DefaultTextStyle.of(context).style.fontSize ?? 15.0;
    final iconSize = effectiveFontSize * 1.18;

    return Text.rich(
      TextSpan(
        style: style,
        children: [
          for (final seg in segments)
            if (seg.isEmoji && seg.assetPath != null)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 0.5),
                  child: Image.asset(
                    seg.assetPath!,
                    width: iconSize,
                    height: iconSize,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => Text(seg.text, style: style),
                  ),
                ),
              )
            else
              TextSpan(text: seg.text),
        ],
      ),
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
