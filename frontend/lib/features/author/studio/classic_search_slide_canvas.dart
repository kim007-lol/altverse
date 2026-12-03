import 'package:flutter/material.dart';

import 'classic_canvas_chrome.dart';
import 'classic_emoji_text.dart';
import 'classic_panel_tokens.dart';
import 'classic_search_logic.dart';
import 'classic_studio_logic.dart';

class ClassicSearchSlideCanvas extends StatelessWidget {
  const ClassicSearchSlideCanvas({
    super.key,
    required this.docJson,
    this.theme = 'light',
    this.aspectRatio = '4:5',
    this.watermarkText,
    this.slideNumber,
    this.emojiStyle = 'native',
  });

  final String theme;
  final String aspectRatio;
  final String? watermarkText;
  final int? slideNumber;
  final String emojiStyle;
  final Map<String, dynamic> docJson;

  @override
  Widget build(BuildContext context) {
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

    final bgColor = dark ? const Color(0xFF202124) : const Color(0xFFFFFFFF);
    final cardBg = dark ? const Color(0xFF303134) : const Color(0xFFF8F9FA);
    final textColor = dark ? const Color(0xFFE8EAED) : const Color(0xFF202124);
    final subColor = dark ? const Color(0xFF9AA0A6) : const Color(0xFF5F6368);
    final linkColor = dark ? const Color(0xFF8AB4F8) : const Color(0xFF1A0DAB);
    final borderColor = dark ? const Color(0xFF3C4043) : const Color(0xFFDADCE0);
    final wm = ClassicPanelTokens.clampWatermarkText(
      docJson['watermarkText']?.toString() ?? watermarkText,
    );

    final d = ClassicSearchLogic.extractGoogleSearchDoc(docJson);
    final query = d['query'].toString();
    final showSuggestions = d['showSuggestions'] == true;
    final suggestions = (d['suggestions'] as List).cast<String>();
    final results = (d['searchResults'] as List).cast<Map<String, dynamic>>();

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Google wordmark + profile dot
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(Icons.science_outlined, size: 20, color: subColor),
            _buildGoogleWordmark(),
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dark ? const Color(0xFF3C4043) : const Color(0xFF1A73E8),
              ),
              alignment: Alignment.center,
              child: const Text(
                'A',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Search pill bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Icon(Icons.search_rounded, size: 19, color: subColor),
              const SizedBox(width: 10),
              Expanded(
                child: ClassicEmojiText(
                  query,
                  emojiStyle: resolvedEmojiStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    color: textColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.close_rounded, size: 17, color: subColor),
              const SizedBox(width: 8),
              Icon(
                Icons.mic_none_rounded,
                size: 18,
                color: dark ? const Color(0xFF8AB4F8) : const Color(0xFF4285F4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Tabs row
        Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: borderColor)),
          ),
          child: Row(
            children: [
              _tabItem('All', active: true, dark: dark, subColor: subColor),
              const SizedBox(width: 18),
              _tabItem('Images', active: false, dark: dark, subColor: subColor),
              const SizedBox(width: 18),
              _tabItem('News', active: false, dark: dark, subColor: subColor),
              const SizedBox(width: 18),
              _tabItem('Videos', active: false, dark: dark, subColor: subColor),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: constraints.maxWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showSuggestions && suggestions.isNotEmpty) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: borderColor),
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < suggestions.take(5).length; i++) ...[
                              if (i > 0) Divider(height: 1, color: borderColor),
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Row(
                                  children: [
                                    Icon(
                                      i == 0
                                          ? Icons.history_rounded
                                          : Icons.search_rounded,
                                      size: 16,
                                      color: subColor,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: ClassicEmojiText(
                                        suggestions[i],
                                        emojiStyle: resolvedEmojiStyle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          color: textColor,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      Icons.north_west_rounded,
                                      size: 15,
                                      color: subColor,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    for (final item in results.take(4))
                      _buildResultCard(
                        item,
                        dark: dark,
                        cardBg: cardBg,
                        textColor: textColor,
                        subColor: subColor,
                        linkColor: linkColor,
                        borderColor: borderColor,
                        resolvedEmojiStyle: resolvedEmojiStyle,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );

    return SizedBox(
      width: spec.logicalWidth.toDouble(),
      height: spec.logicalHeight.toDouble(),
      child: Material(
        color: bgColor,
        child: DefaultTextStyle(
          style: TextStyle(
            fontFamily: ClassicPanelTokens.fontFamily,
            color: textColor,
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
                    textColor: textColor,
                  ),
                const SizedBox(height: 10),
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
                  textColor: subColor,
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

  Widget _buildGoogleWordmark() {
    const letters = [
      ('G', Color(0xFF4285F4)),
      ('o', Color(0xFFEA4335)),
      ('o', Color(0xFFFBBC05)),
      ('g', Color(0xFF4285F4)),
      ('l', Color(0xFF34A853)),
      ('e', Color(0xFFEA4335)),
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final entry in letters)
          Text(
            entry.$1,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: entry.$2,
              letterSpacing: -0.5,
            ),
          ),
      ],
    );
  }

  Widget _tabItem(
    String label, {
    required bool active,
    required bool dark,
    required Color subColor,
  }) {
    final activeColor = dark ? const Color(0xFF8AB4F8) : const Color(0xFF1A73E8);
    return Container(
      padding: const EdgeInsets.only(bottom: 7),
      decoration: active
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(color: activeColor, width: 2.5),
              ),
            )
          : null,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          color: active ? activeColor : subColor,
        ),
      ),
    );
  }

  Widget _buildResultCard(
    Map<String, dynamic> item, {
    required bool dark,
    required Color cardBg,
    required Color textColor,
    required Color subColor,
    required Color linkColor,
    required Color borderColor,
    required String resolvedEmojiStyle,
  }) {
    final siteName = item['siteName'].toString();
    final displayUrl = item['displayUrl'].toString();
    final title = item['title'].toString();
    final snippet = item['snippet'].toString();
    final time = item['time'].toString();
    final initial = siteName.trim().isEmpty
        ? 'W'
        : siteName.trim()[0].toUpperCase();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF28292C) : const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cardBg,
                  border: Border.all(color: borderColor),
                ),
                alignment: Alignment.center,
                child: Text(
                  initial,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      siteName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                    Text(
                      displayUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: subColor),
                    ),
                  ],
                ),
              ),
              Icon(Icons.more_vert_rounded, size: 15, color: subColor),
            ],
          ),
          const SizedBox(height: 6),
          ClassicEmojiText(
            title,
            emojiStyle: resolvedEmojiStyle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              color: linkColor,
              height: 1.25,
            ),
          ),
          if (snippet.isNotEmpty) ...[
            const SizedBox(height: 4),
            ClassicEmojiText(
              time.isNotEmpty ? '$time · $snippet' : snippet,
              emojiStyle: resolvedEmojiStyle,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                color: dark ? const Color(0xFFBDC1C6) : const Color(0xFF4D5156),
                height: 1.38,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
