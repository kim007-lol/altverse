import 'package:flutter/material.dart';

import 'classic_canvas_chrome.dart';
import 'classic_emoji_text.dart';
import 'classic_fase6_logic.dart';
import 'classic_panel_tokens.dart';
import 'classic_studio_logic.dart';

class ClassicPostSlideCanvas extends StatelessWidget {
  const ClassicPostSlideCanvas({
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
    final skinKey = ClassicStudioLogic.normalizePostSkin(skin);
    final dark = skinKey == 'tiktok_post' ? true : theme == 'dark';
    final palette = ClassicPanelTokens.postPalette(skinKey, dark: dark);
    final spec = ClassicPanelTokens.ratioSpec(aspectRatio);
    final statusBar = (docJson['statusBar'] as Map?)?.cast<String, dynamic>() ??
        ClassicStudioLogic.statusBarPresets['malam_2115']!;
    final overridesRaw = (docJson['participantNameOverrides'] as Map?) ?? const {};
    final overrides = {
      for (final e in overridesRaw.entries) e.key.toString(): e.value.toString(),
    };
    final contactId = (docJson['contactId'] ?? 'c_lead').toString();
    final author = ClassicStudioLogic.resolveParticipant(
      cast,
      contactId,
      overrides: overrides,
    );

    final rawPhotos = (docJson['photos'] as List?) ?? const [];
    final photos = rawPhotos
        .map((e) => e.toString().trim())
        .where((s) => s.startsWith('http://') || s.startsWith('https://'))
        .take(6)
        .toList();
    final postText = (docJson['postText'] ?? docJson['text'] ?? '').toString();
    final rawTime = (docJson['time'] ?? '21:15').toString().trim();
    final rawDate = (docJson['date'] ?? '').toString().trim();
    final timeStr = rawDate.isNotEmpty
        ? (rawTime.isNotEmpty ? '$rawTime · $rawDate' : rawDate)
        : (rawTime.isNotEmpty ? rawTime : '21:15 · Hari ini');
    final location = (docJson['location'] ?? '').toString();
    final musicTitle =
        (docJson['musicTitle'] ?? docJson['songTitle'] ?? '').toString();
    final rawMetrics = (docJson['metrics'] as Map?)?.cast<String, dynamic>() ?? {};
    final replies = ((docJson['replies'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .take(20)
        .toList();
    final likes = ClassicStudioLogic.formatCompactMetric(rawMetrics['likes'] ?? 2480);
    final reposts =
        ClassicStudioLogic.formatCompactMetric(rawMetrics['reposts'] ?? 642);
    final comments = ClassicStudioLogic.formatCompactMetric(
      rawMetrics['comments'] ?? (replies.isEmpty ? 19 : replies.length),
    );
    final views =
        ClassicStudioLogic.formatCompactMetric(rawMetrics['views'] ?? '48.2K');
    final bookmarks =
        ClassicStudioLogic.formatCompactMetric(rawMetrics['bookmarks'] ?? 315);

    final quoteRaw = (docJson['quotePost'] as Map?)?.cast<String, dynamic>();
    final hasQuote = quoteRaw != null && quoteRaw['enabled'] == true;
    final quoteAuthor = hasQuote
        ? ClassicStudioLogic.resolveParticipant(
            cast,
            quoteRaw['authorId']?.toString(),
            overrides: overrides,
          )
        : null;
    final repliesOnly = docJson['repliesOnly'] == true;
    final fontScale = clampClassicFontScale(docJson['fontScale'] as num?);
    final resolvedEmojiStyle = normalizeClassicEmojiStyle(
      docJson['emojiStyle'] ?? emojiStyle,
    );
    final wm =
        (docJson['watermarkText'] ?? watermarkText ?? ClassicPanelTokens.defaultWatermark)
            .toString();

    final Widget postBody = switch (skinKey) {
      'x_home' => _buildXHome(
          palette,
          author,
          overrides,
          resolvedEmojiStyle,
        ),
      'tiktok_post' => _buildTikTok(
          palette,
          author,
          postText,
          musicTitle,
          photos,
          likes,
          comments,
          bookmarks,
          reposts,
          replies,
          overrides,
          resolvedEmojiStyle,
        ),
      'instagram' => _buildInstagram(
          palette,
          dark,
          author,
          location,
          postText,
          photos,
          likes,
          replies,
          overrides,
          resolvedEmojiStyle,
        ),
      'facebook' => _buildFacebook(
          palette,
          dark,
          author,
          timeStr,
          postText,
          photos,
          likes,
          comments,
          reposts,
          quoteRaw,
          quoteAuthor,
          replies,
          overrides,
          resolvedEmojiStyle,
        ),
      _ => _buildTwitterOrThreads(
          palette,
          isThreads: skinKey == 'threads_post',
          author: author,
          timeStr: timeStr,
          postText: postText,
          photos: photos,
          likes: likes,
          reposts: reposts,
          comments: comments,
          views: views,
          repliesOnly: repliesOnly,
          quoteRaw: quoteRaw,
          quoteAuthor: quoteAuthor,
          replies: replies,
          overrides: overrides,
          resolvedEmojiStyle: resolvedEmojiStyle,
        ),
    };

    return Container(
      width: spec.logicalWidth.toDouble(),
      height: spec.logicalHeight.toDouble(),
      color: palette.bg,
      padding: const EdgeInsets.symmetric(
        horizontal: ClassicPanelTokens.safeInset,
        vertical: 14,
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(
          fontFamily: ClassicPanelTokens.fontFamily,
          color: palette.text,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClassicCanvasStatusBar(
              statusBar: statusBar,
              textColor: palette.text,
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ClipRect(
                child: fontScale == 1.0
                    ? postBody
                    : MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          textScaler: TextScaler.linear(fontScale),
                        ),
                        child: postBody,
                      ),
              ),
            ),
            ClassicSlideWatermarkBar(
              watermarkText: wm,
              textColor: palette.text,
              slideNumber: slideNumber,
              hideWatermark: docJson['showWatermark'] == false,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildXHome(
    ClassicPostPalette palette,
    ClassicCastMember viewer,
    Map<String, String> overrides,
    String resolvedEmojiStyle,
  ) {
    final tab = (docJson['tab'] ?? 'for_you').toString() == 'following'
        ? 'following'
        : 'for_you';
    final rawFeed = (docJson['feedPosts'] as List?) ?? const [];
    final feedPosts = rawFeed
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .take(ClassicStudioLogic.maxXHomeFeedPosts)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top X Home bar
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ClassicCanvasAvatar(participant: viewer, size: 28),
            Text(
              'X',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: palette.text,
              ),
            ),
            Icon(Icons.settings_outlined, size: 19, color: palette.text),
          ],
        ),
        const SizedBox(height: 8),
        // For you / Following tab bar
        Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: palette.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: _xHomeTab(
                  'For you',
                  active: tab == 'for_you',
                  palette: palette,
                ),
              ),
              Expanded(
                child: _xHomeTab(
                  'Following',
                  active: tab == 'following',
                  palette: palette,
                ),
              ),
            ],
          ),
        ),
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
                    for (var i = 0; i < feedPosts.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: palette.border),
                      _buildXHomePostRow(
                        palette,
                        feedPosts[i],
                        overrides: overrides,
                        resolvedEmojiStyle: resolvedEmojiStyle,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _xHomeTab(
    String label, {
    required bool active,
    required ClassicPostPalette palette,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? palette.text : palette.subText,
            ),
          ),
        ),
        Container(
          width: 64,
          height: 3,
          decoration: BoxDecoration(
            color: active ? palette.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
          ),
        ),
      ],
    );
  }

  Widget _buildXHomePostRow(
    ClassicPostPalette palette,
    Map<String, dynamic> post, {
    required Map<String, String> overrides,
    required String resolvedEmojiStyle,
  }) {
    final authorId = (post['authorId'] ?? '').toString().trim();
    final resolvedCast = authorId.isNotEmpty
        ? ClassicStudioLogic.resolveParticipant(
            cast,
            authorId,
            overrides: overrides,
          )
        : null;
    final authorName = (post['authorName'] ?? '').toString().trim().isNotEmpty
        ? post['authorName'].toString().trim()
        : (resolvedCast?.displayName ?? 'Pengguna');
    final rawHandle = (post['authorHandle'] ?? '').toString().trim().isNotEmpty
        ? post['authorHandle'].toString().trim()
        : (resolvedCast?.handle ?? 'user');
    final cleanHandle = rawHandle.replaceFirst(RegExp(r'^@'), '');
    final avatarUrl = (post['avatarUrl'] ?? '').toString().trim().isNotEmpty
        ? post['avatarUrl'].toString().trim()
        : (resolvedCast?.avatarUrl ?? '');
    final verifiedTier = (post['verifiedTier'] ?? '').toString().trim().isNotEmpty
        ? post['verifiedTier'].toString().trim()
        : (resolvedCast?.verifiedTier ?? 'none');
    final time = (post['time'] ?? '12m').toString();
    final text = (post['text'] ?? '').toString();
    final imageUrl = ClassicFase6Logic.resolveDisplayMediaUrl(post['imageUrl']);
    final member = ClassicCastMember(
      charKey: authorId.isEmpty ? cleanHandle : authorId,
      displayName: authorName,
      handle: cleanHandle,
      avatarUrl: avatarUrl,
      avatarColor: resolvedCast?.avatarColor ?? '#38BDF8',
      verifiedTier: verifiedTier,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClassicCanvasAvatar(participant: member, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (verifiedTier != 'none') ...[
                      const SizedBox(width: 3),
                      ClassicVerifiedBadge(tier: verifiedTier, size: 12),
                    ],
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '@$cleanHandle · $time',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: palette.subText),
                      ),
                    ),
                  ],
                ),
                if (text.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  ClassicRichSocialText(
                    text: text,
                    baseColor: palette.text,
                    accentColor: palette.accent,
                    fontSize: 13.5,
                    lineHeight: 1.32,
                    emojiStyle: resolvedEmojiStyle,
                  ),
                ],
                if (imageUrl.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      imageUrl,
                      height: 118,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _metricItem(
                      Icons.chat_bubble_outline_rounded,
                      ClassicStudioLogic.formatCompactMetric(
                        post['replies'] ?? 12,
                      ),
                      palette.subText,
                    ),
                    _metricItem(
                      Icons.repeat_rounded,
                      ClassicStudioLogic.formatCompactMetric(
                        post['reposts'] ?? 34,
                      ),
                      palette.subText,
                    ),
                    _metricItem(
                      Icons.favorite_border_rounded,
                      ClassicStudioLogic.formatCompactMetric(
                        post['likes'] ?? 240,
                      ),
                      palette.subText,
                    ),
                    _metricItem(
                      Icons.bar_chart_rounded,
                      ClassicStudioLogic.formatCompactMetric(
                        post['views'] ?? '3.1K',
                      ),
                      palette.subText,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTwitterOrThreads(
    ClassicPostPalette palette, {
    required bool isThreads,
    required ClassicCastMember author,
    required String timeStr,
    required String postText,
    required List<String> photos,
    required String likes,
    required String reposts,
    required String comments,
    required String views,
    required bool repliesOnly,
    required Map<String, dynamic>? quoteRaw,
    required ClassicCastMember? quoteAuthor,
    required List<Map<String, dynamic>> replies,
    required Map<String, String> overrides,
    required String resolvedEmojiStyle,
  }) {
    final shownReplies = replies.take(4).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!repliesOnly)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    ClassicCanvasAvatar(participant: author, size: 40),
                    if (shownReplies.isNotEmpty)
                      Expanded(
                        child: Container(
                          width: 2,
                          margin: const EdgeInsets.only(top: 6),
                          color: palette.border,
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        author.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    ClassicVerifiedBadge(tier: author.verifiedTier),
                                  ],
                                ),
                                Text(
                                  '@${author.handle.isEmpty ? author.charKey : author.handle} · $timeStr',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: palette.subText),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            isThreads ? '@' : 'X',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: palette.subText,
                            ),
                          ),
                        ],
                      ),
                      if (postText.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ClassicRichSocialText(
                          text: postText,
                          baseColor: palette.text,
                          accentColor: palette.accent,
                          fontSize: 15.5,
                          emojiStyle: resolvedEmojiStyle,
                        ),
                      ],
                      if (photos.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.network(
                            ClassicFase6Logic.resolveDisplayMediaUrl(photos.first),
                            height: 170,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ],
                      if (quoteAuthor != null && quoteRaw != null) ...[
                        const SizedBox(height: 8),
                        _quoteCard(palette, quoteAuthor, quoteRaw, resolvedEmojiStyle),
                      ],
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.only(top: 8, bottom: 8),
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: palette.border)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _metricItem(Icons.chat_bubble_outline_rounded, comments, palette.subText),
                            _metricItem(Icons.repeat_rounded, reposts, palette.subText),
                            _metricItem(Icons.favorite_border_rounded, likes, palette.subText),
                            if (!isThreads)
                              _metricItem(Icons.bar_chart_rounded, views, palette.subText)
                            else
                              Icon(Icons.send_outlined, size: 15, color: palette.subText),
                            Icon(Icons.bookmark_border_rounded, size: 15, color: palette.subText),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        for (var i = 0; i < shownReplies.length; i++)
          _buildThreadReplyRow(
            palette,
            shownReplies[i],
            overrides: overrides,
            isLast: i == shownReplies.length - 1,
            resolvedEmojiStyle: resolvedEmojiStyle,
          ),
      ],
    );
  }

  Widget _buildThreadReplyRow(
    ClassicPostPalette palette,
    Map<String, dynamic> rep, {
    required Map<String, String> overrides,
    required bool isLast,
    required String resolvedEmojiStyle,
  }) {
    final repAuthor = ClassicStudioLogic.resolveParticipant(
      cast,
      rep['authorId']?.toString(),
      overrides: overrides,
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              ClassicCanvasAvatar(participant: repAuthor, size: 32),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: palette.border,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          repAuthor.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 4),
                      ClassicVerifiedBadge(tier: repAuthor.verifiedTier, size: 12),
                      const SizedBox(width: 6),
                      Text(
                        '@${repAuthor.handle.isEmpty ? repAuthor.charKey : repAuthor.handle} · ${rep['time'] ?? '2m'}',
                        style: TextStyle(fontSize: 11.5, color: palette.subText),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  ClassicRichSocialText(
                    text: (rep['text'] ?? '').toString(),
                    baseColor: palette.text,
                    accentColor: palette.accent,
                    fontSize: 13.5,
                    emojiStyle: resolvedEmojiStyle,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInstagram(
    ClassicPostPalette palette,
    bool dark,
    ClassicCastMember author,
    String location,
    String postText,
    List<String> photos,
    String likes,
    List<Map<String, dynamic>> replies,
    Map<String, String> overrides,
    String resolvedEmojiStyle,
  ) {
    final idx = (docJson['carouselIndex'] as num?)?.toInt() ?? 0;
    final safeIdx = photos.isEmpty ? 0 : idx.clamp(0, photos.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ClassicCanvasAvatar(
              participant: author,
              size: 32,
              ringGradient: true,
              ringBgColor: dark ? Colors.black : Colors.white,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        author.handle.isEmpty ? author.displayName : author.handle,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 4),
                      ClassicVerifiedBadge(tier: author.verifiedTier, size: 13),
                    ],
                  ),
                  if (location.isNotEmpty)
                    Text(
                      location,
                      style: TextStyle(fontSize: 11, color: palette.subText),
                    ),
                ],
              ),
            ),
            const Icon(Icons.more_horiz_rounded, size: 18),
          ],
        ),
        const SizedBox(height: 8),
        Stack(
          children: [
            Container(
              height: 250,
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
                gradient: const LinearGradient(
                  colors: [Color(0x28F43F5E), Color(0x286366F1)],
                ),
              ),
              child: photos.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        ClassicFase6Logic.resolveDisplayMediaUrl(photos[safeIdx]),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Center(
                          child: Icon(Icons.photo_outlined, size: 42),
                        ),
                      ),
                    )
                  : Center(
                      child: Text(
                        'Media Feed Instagram',
                        style: TextStyle(color: palette.subText, fontSize: 12),
                      ),
                    ),
            ),
            if (photos.length > 1)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '${safeIdx + 1}/${photos.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: const [
                Icon(Icons.favorite_rounded, color: Color(0xFFE1306C), size: 22),
                SizedBox(width: 14),
                Icon(Icons.chat_bubble_outline_rounded, size: 20),
                SizedBox(width: 14),
                Icon(Icons.send_outlined, size: 20),
              ],
            ),
            const Icon(Icons.bookmark_border_rounded, size: 22),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Disukai oleh $likes orang',
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
        if (postText.isNotEmpty) ...[
          const SizedBox(height: 4),
          ClassicRichSocialText(
            text: postText,
            baseColor: palette.text,
            accentColor: palette.accent,
            fontSize: 13.5,
            prefixBold: author.handle.isEmpty ? author.displayName : author.handle,
            emojiStyle: resolvedEmojiStyle,
          ),
        ],
        if (replies.isNotEmpty) ...[
          const SizedBox(height: 6),
          for (final rep in replies.take(2))
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: ClassicRichSocialText(
                text: (rep['text'] ?? '').toString(),
                baseColor: palette.text,
                accentColor: palette.accent,
                fontSize: 12,
                prefixBold: ClassicStudioLogic.resolveParticipant(
                  cast,
                  rep['authorId']?.toString(),
                  overrides: overrides,
                ).displayName,
                emojiStyle: resolvedEmojiStyle,
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildFacebook(
    ClassicPostPalette palette,
    bool dark,
    ClassicCastMember author,
    String timeStr,
    String postText,
    List<String> photos,
    String likes,
    String comments,
    String reposts,
    Map<String, dynamic>? quoteRaw,
    ClassicCastMember? quoteAuthor,
    List<Map<String, dynamic>> replies,
    Map<String, String> overrides,
    String resolvedEmojiStyle,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClassicCanvasAvatar(participant: author, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          author.displayName,
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 4),
                        ClassicVerifiedBadge(tier: author.verifiedTier),
                      ],
                    ),
                    Row(
                      children: [
                        Text(timeStr, style: TextStyle(fontSize: 11.5, color: palette.subText)),
                        const SizedBox(width: 4),
                        Icon(Icons.public_rounded, size: 12, color: palette.subText),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.more_horiz_rounded, size: 18),
            ],
          ),
          if (postText.isNotEmpty) ...[
            const SizedBox(height: 10),
            ClassicRichSocialText(
              text: postText,
              baseColor: palette.text,
              accentColor: palette.accent,
              fontSize: 15,
              emojiStyle: resolvedEmojiStyle,
            ),
          ],
          if (quoteAuthor != null && quoteRaw != null) ...[
            const SizedBox(height: 10),
            _quoteCard(palette, quoteAuthor, quoteRaw, resolvedEmojiStyle),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              border: Border.symmetric(horizontal: BorderSide(color: palette.border)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(likes, style: TextStyle(fontSize: 11.5, color: palette.subText)),
                Text(
                  '$comments Komentar · $reposts Dibagikan',
                  style: TextStyle(fontSize: 11.5, color: palette.subText),
                ),
              ],
            ),
          ),
          for (final rep in replies.take(2))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClassicCanvasAvatar(
                    participant: ClassicStudioLogic.resolveParticipant(
                      cast,
                      rep['authorId']?.toString(),
                      overrides: overrides,
                    ),
                    size: 26,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: dark ? const Color(0xFF3A3B3C) : const Color(0xFFF0F2F5),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: ClassicRichSocialText(
                        text: (rep['text'] ?? '').toString(),
                        baseColor: palette.text,
                        accentColor: palette.accent,
                        fontSize: 12.5,
                        prefixBold: ClassicStudioLogic.resolveParticipant(
                          cast,
                          rep['authorId']?.toString(),
                          overrides: overrides,
                        ).displayName,
                        emojiStyle: resolvedEmojiStyle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTikTok(
    ClassicPostPalette palette,
    ClassicCastMember author,
    String postText,
    String musicTitle,
    List<String> photos,
    String likes,
    String comments,
    String bookmarks,
    String reposts,
    List<Map<String, dynamic>> replies,
    Map<String, String> overrides,
    String resolvedEmojiStyle,
  ) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF1F1624), Color(0xFF09090B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: photos.isNotEmpty
                ? Opacity(
                    opacity: 0.78,
                    child: Image.network(
                      ClassicFase6Logic.resolveDisplayMediaUrl(photos.first),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  )
                : null,
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Text('Mengikuti', style: TextStyle(color: Colors.white60, fontSize: 12)),
                    SizedBox(width: 14),
                    Text('Untuk Anda', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
                  ],
                ),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                '@${author.handle.isEmpty ? author.charKey : author.handle}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 4),
                              ClassicVerifiedBadge(tier: author.verifiedTier),
                            ],
                          ),
                          if (postText.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            ClassicRichSocialText(
                              text: postText,
                              baseColor: Colors.white,
                              accentColor: const Color(0xFF25F4EE),
                              fontSize: 13.5,
                              emojiStyle: resolvedEmojiStyle,
                            ),
                          ],
                          if (musicTitle.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Icon(Icons.music_note_rounded, size: 14, color: Color(0xFF25F4EE)),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    musicTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      children: [
                        ClassicCanvasAvatar(participant: author, size: 38),
                        const SizedBox(height: 12),
                        const Icon(Icons.favorite_rounded, color: Color(0xFFFE2C55), size: 26),
                        Text(likes, style: const TextStyle(color: Colors.white, fontSize: 11)),
                        const SizedBox(height: 10),
                        const Icon(Icons.chat_bubble_rounded, color: Colors.white, size: 24),
                        Text(comments, style: const TextStyle(color: Colors.white, fontSize: 11)),
                        const SizedBox(height: 10),
                        const Icon(Icons.bookmark_rounded, color: Colors.white, size: 24),
                        Text(bookmarks, style: const TextStyle(color: Colors.white, fontSize: 11)),
                        const SizedBox(height: 10),
                        const Icon(Icons.share_rounded, color: Colors.white, size: 24),
                        Text(reposts, style: const TextStyle(color: Colors.white, fontSize: 11)),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _quoteCard(
    ClassicPostPalette palette,
    ClassicCastMember quoteAuthor,
    Map<String, dynamic> quoteRaw,
    String resolvedEmojiStyle,
  ) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClassicCanvasAvatar(participant: quoteAuthor, size: 18),
              const SizedBox(width: 6),
              Text(
                quoteAuthor.displayName,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 4),
              ClassicVerifiedBadge(tier: quoteAuthor.verifiedTier, size: 12),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '@${quoteAuthor.handle.isEmpty ? quoteAuthor.charKey : quoteAuthor.handle}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: palette.subText),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClassicRichSocialText(
            text: (quoteRaw['body'] ?? '').toString(),
            baseColor: palette.text,
            accentColor: palette.accent,
            fontSize: 13,
            emojiStyle: resolvedEmojiStyle,
          ),
        ],
      ),
    );
  }

  Widget _metricItem(IconData icon, String value, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Text(value, style: TextStyle(fontSize: 12, color: color)),
      ],
    );
  }
}

