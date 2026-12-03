import 'package:flutter/material.dart';

import 'classic_canvas_chrome.dart';
import 'classic_emoji_text.dart';
import 'classic_fase6_logic.dart';
import 'classic_panel_tokens.dart';
import 'classic_studio_logic.dart';

class ClassicFase6SlideCanvas extends StatelessWidget {
  const ClassicFase6SlideCanvas({
    super.key,
    required this.panel,
    required this.cast,
    this.watermarkText,
    this.slideNumber,
    this.emojiStyle = 'native',
  });

  final Map<String, dynamic> panel;
  final List<ClassicCastMember> cast;
  final String? watermarkText;
  final int? slideNumber;
  final String emojiStyle;

  Widget _avatar(String? url, String name, {double size = 40, bool ring = false}) {
    final safe = ClassicFase6Logic.resolveDisplayMediaUrl(url);
    final initial = name.trim().isEmpty ? 'A' : name.trim()[0].toUpperCase();
    final circle = ClipOval(
      child: safe.isNotEmpty
          ? Image.network(
              safe,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (c, e, s) => _fallbackAvatar(size, initial),
            )
          : _fallbackAvatar(size, initial),
    );
    if (!ring) return SizedBox(width: size, height: size, child: circle);
    return Container(
      width: size + 5,
      height: size + 5,
      padding: const EdgeInsets.all(2.5),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [Color(0xFFF59E0B), Color(0xFFEC4899), Color(0xFF9333EA)],
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(1.5),
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
        child: circle,
      ),
    );
  }

  Widget _fallbackAvatar(double size, String initial) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [Color(0xFF475569), Color(0xFF1E293B)]),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.38,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final skin = (panel['skin'] ?? '').toString().trim().toLowerCase();
    final mode = ClassicFase6Logic.defaultModeForSkin(skin) ??
        (panel['mode'] ?? 'profile').toString().trim().toLowerCase();
    final safeSkin = ClassicFase6Logic.normalizeSkin(skin, mode: mode);
    final dark = panel['theme'] == 'dark' ||
        safeSkin == 'tiktok_live' ||
        safeSkin == 'ig_live' ||
        safeSkin == 'bereal_dual' ||
        safeSkin == 'story_views';
    final ratio = ClassicPanelTokens.ratioSpec(
      (panel['aspect_ratio'] ?? (mode == 'story' || mode == 'live' ? '9:16' : '4:5')).toString(),
    );
    final doc = (panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {};
    final fontScale = clampClassicFontScale(doc['fontScale'] as num?);
    final resolvedEmojiStyle = normalizeClassicEmojiStyle(
      doc['emojiStyle'] ?? emojiStyle,
    );
    final showStatusBar = doc['showStatusBar'] != false;
    final statusBar = (doc['statusBar'] as Map?)?.cast<String, dynamic>() ??
        const {'time': '21:15', 'network': '5G', 'battery': 84};

    final bgColor = dark ? Colors.black : Colors.white;
    final textColor = dark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final subColor = dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final borderColor = dark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);

    Widget body;
    if (mode == 'profile') {
      body = _buildProfile(safeSkin, dark, textColor, subColor, borderColor, doc, resolvedEmojiStyle);
    } else if (mode == 'story') {
      body = _buildStory(safeSkin, doc, resolvedEmojiStyle);
    } else if (mode == 'story_notes') {
      body = _buildStoryNotes(safeSkin, dark, textColor, subColor, borderColor, doc, resolvedEmojiStyle);
    } else if (mode == 'live') {
      body = _buildLive(safeSkin, doc, resolvedEmojiStyle);
    } else if (mode == 'inbox') {
      body = _buildInbox(safeSkin, dark, textColor, subColor, borderColor, doc, resolvedEmojiStyle);
    } else {
      body = _buildCorpo(safeSkin, dark, textColor, subColor, borderColor, doc, resolvedEmojiStyle);
    }

    return SizedBox(
      width: ClassicPanelTokens.logicalWidth,
      height: ratio.logicalHeight.toDouble(),
      child: Material(
        color: bgColor,
        child: DefaultTextStyle(
          style: TextStyle(
            fontFamily: ClassicPanelTokens.fontFamily,
            color: textColor,
          ),
          child: Column(
            children: [
              if (showStatusBar) ClassicCanvasStatusBar(statusBar: statusBar, textColor: textColor),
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
                watermarkText: doc['watermarkText']?.toString() ??
                    watermarkText ??
                    ClassicPanelTokens.defaultWatermark,
                textColor: subColor,
                slideNumber: slideNumber,
                hideWatermark: doc['showWatermark'] == false,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfile(
    String skin,
    bool dark,
    Color textColor,
    Color subColor,
    Color borderColor,
    Map<String, dynamic> doc,
    String emojiStyle,
  ) {
    final d = ClassicFase6Logic.extractProfileDoc(doc);
    final displayName = d['displayName'].toString();
    final handle = d['handle'].toString();
    final tier = d['verifiedTier'].toString();
    final grid = (d['gridPhotos'] as List).cast<Map<String, dynamic>>();

    if (skin == 'x_profile') {
      final banner = ClassicFase6Logic.resolveDisplayMediaUrl(d['bannerUrl']);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 120,
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF0369A1), Color(0xFF3730A3), Color(0xFF0F172A)],
              ),
            ),
            child: banner.isNotEmpty
                ? Image.network(banner, fit: BoxFit.cover, errorBuilder: (c, e, s) => const SizedBox())
                : null,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _avatar(d['avatarUrl']?.toString(), displayName, size: 64),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                      decoration: BoxDecoration(
                        color: dark ? Colors.white : const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        d['isFollowing'] == true ? 'Following' : 'Follow',
                        style: TextStyle(
                          color: dark ? Colors.black : Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Flexible(
                      child: Text(displayName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 4),
                    ClassicVerifiedBadge(tier: tier, size: 15),
                  ],
                ),
                Text(handle, style: TextStyle(fontSize: 13, color: subColor)),
                const SizedBox(height: 8),
                ClassicEmojiText(
                  d['bio'].toString(),
                  emojiStyle: emojiStyle,
                  style: const TextStyle(fontSize: 13.5, height: 1.35),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text('${d['followingCount']} ', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    Text('Following   ', style: TextStyle(fontSize: 13, color: subColor)),
                    Text('${d['followersCount']} ', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    Text('Followers', style: TextStyle(fontSize: 13, color: subColor)),
                  ],
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: borderColor))),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Text('Posts', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                Text('Replies', style: TextStyle(color: Colors.grey, fontSize: 13)),
                Text('Media', style: TextStyle(color: Colors.grey, fontSize: 13)),
                Text('Likes', style: TextStyle(color: Colors.grey, fontSize: 13)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _avatar(d['avatarUrl']?.toString(), displayName, size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$displayName · Pinned', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: textColor)),
                      const SizedBox(height: 4),
                      Text(
                        (d['pinnedText']?.toString().isNotEmpty == true ? d['pinnedText'] : d['bio']).toString(),
                        style: const TextStyle(fontSize: 13.5, height: 1.35),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (skin == 'tiktok_profile') {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(Icons.person_add_alt_1_outlined, color: textColor),
                Row(
                  children: [
                    Text(displayName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(width: 4),
                    ClassicVerifiedBadge(tier: tier, size: 14),
                  ],
                ),
                Icon(Icons.more_horiz, color: textColor),
              ],
            ),
          ),
          _avatar(d['avatarUrl']?.toString(), displayName, size: 78),
          const SizedBox(height: 6),
          Text(handle, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _statBox('${d['followingCount']}', 'Following', subColor),
              const SizedBox(width: 24),
              _statBox('${d['followersCount']}', 'Followers', subColor),
              const SizedBox(width: 24),
              _statBox('${d['postsOrLikesCount']}', 'Likes', subColor),
            ],
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(d['bio'].toString(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5)),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(2),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 2,
                crossAxisSpacing: 2,
                childAspectRatio: 0.78,
              ),
              itemCount: grid.isEmpty ? 3 : grid.length.clamp(0, 6),
              itemBuilder: (_, idx) {
                final item = grid.isEmpty ? {'caption': 'Video ${idx + 1}', 'viewsText': '12.4K'} : grid[idx];
                return Container(
                  color: const Color(0xFF1E293B),
                  alignment: Alignment.bottomLeft,
                  padding: const EdgeInsets.all(6),
                  child: Text(
                    item['viewsText']?.toString() ?? '12K',
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                );
              },
            ),
          ),
        ],
      );
    }

    // ig_profile
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(handle.replaceFirst(RegExp(r'^@'), ''), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Icon(Icons.add_box_outlined, color: textColor),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              _avatar(d['avatarUrl']?.toString(), displayName, size: 68, ring: true),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _statBox('${d['postsOrLikesCount']}', 'posts', textColor),
                    _statBox('${d['followersCount']}', 'followers', textColor),
                    _statBox('${d['followingCount']}', 'following', textColor),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(displayName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 2),
              Text(d['bio'].toString(), style: const TextStyle(fontSize: 12.5, height: 1.3)),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(2),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 2,
              crossAxisSpacing: 2,
            ),
            itemCount: grid.isEmpty ? 3 : grid.length.clamp(0, 6),
            itemBuilder: (_, idx) {
              final item = grid.isEmpty ? {'caption': 'Post ${idx + 1}'} : grid[idx];
              final url = ClassicFase6Logic.resolveDisplayMediaUrl(item['url']);
              return Container(
                color: const Color(0xFF334155),
                child: url.isNotEmpty
                    ? Image.network(url, fit: BoxFit.cover, errorBuilder: (c, e, s) => const SizedBox())
                    : Center(
                        child: Text(
                          item['caption']?.toString() ?? 'Post',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _statBox(String value, String label, Color labelColor) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
        Text(label, style: TextStyle(fontSize: 11.5, color: labelColor)),
      ],
    );
  }

  Widget _buildStory(String skin, Map<String, dynamic> doc, String emojiStyle) {
    final d = ClassicFase6Logic.extractStoryDoc(doc);
    final media = ClassicFase6Logic.resolveDisplayMediaUrl(d['mediaUrl']);
    final front = ClassicFase6Logic.resolveDisplayMediaUrl(d['frontCameraUrl']);
    final bgPreset = resolveClassicStoryBgPreset(d['bgPreset']);
    final gradientColors = bgPreset.colors.map(Color.new).toList();

    if (skin == 'story_views') {
      final viewers = (d['viewers'] as List).cast<Map<String, dynamic>>();
      return Container(
        color: const Color(0xFF09090B),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFF27272A)))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.remove_red_eye_outlined, color: Colors.white, size: 18),
                      const SizedBox(width: 8),
                      Text('${d['viewCount']} Penonton', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                    ],
                  ),
                  Text('${d['timeAgo']}', style: const TextStyle(color: Color(0xFFA1A1AA), fontSize: 12)),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(14),
                itemCount: viewers.length,
                itemBuilder: (_, idx) {
                  final v = viewers[idx];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        _avatar(v['avatarUrl']?.toString(), v['name'].toString(), size: 40, ring: v['likedStory'] == true),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(v['name'].toString(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13.5)),
                              Text(v['handle'].toString(), style: const TextStyle(color: Color(0xFFA1A1AA), fontSize: 12)),
                            ],
                          ),
                        ),
                        if (v['likedStory'] == true)
                          const Icon(Icons.favorite_rounded, color: Color(0xFFF43F5E), size: 18),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );
    }

    if (skin == 'bereal_dual') {
      return Container(
        color: Colors.black,
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Text('BeReal. · ${d['displayName']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(height: 10),
            Expanded(
              child: Stack(
                children: [
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFF18181B),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: media.isNotEmpty
                        ? Image.network(media, fit: BoxFit.cover, errorBuilder: (c, e, s) => const SizedBox())
                        : const Center(child: Icon(Icons.photo_camera_outlined, color: Colors.white38, size: 48)),
                  ),
                  Positioned(
                    left: 14,
                    top: 14,
                    child: Container(
                      width: 100,
                      height: 134,
                      decoration: BoxDecoration(
                        color: const Color(0xFF27272A),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.black, width: 2.5),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: front.isNotEmpty
                          ? Image.network(front, fit: BoxFit.cover, errorBuilder: (c, e, s) => const SizedBox())
                          : const Center(child: Icon(Icons.face_outlined, color: Colors.white54, size: 28)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(d['caption'].toString(), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13.5)),
          ],
        ),
      );
    }

    if (skin == 'wa_status') {
      final hasMedia = media.isNotEmpty;
      final timeLabel = d['timeAgo'].toString().trim().isEmpty
          ? 'Today, 23:12'
          : d['timeAgo'].toString();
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
            if (hasMedia)
              Image.network(
                media,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) => const SizedBox(),
              ),
            if (hasMedia)
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.45),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.58),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 3,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Container(
                              height: 3,
                              decoration: BoxDecoration(
                                color: Colors.white38,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Container(
                              height: 3,
                              decoration: BoxDecoration(
                                color: Colors.white38,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(
                            Icons.arrow_back_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.all(1.5),
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                            ),
                            child: _avatar(
                              d['avatarUrl']?.toString(),
                              d['displayName'].toString(),
                              size: 36,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  d['displayName'].toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14.5,
                                  ),
                                ),
                                Text(
                                  timeLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.more_vert_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (d['caption'].toString().trim().isNotEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: hasMedia ? 8 : 22,
                      ),
                      child: Container(
                        padding: hasMedia
                            ? const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              )
                            : const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                        decoration: hasMedia
                            ? BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.56),
                                borderRadius: BorderRadius.circular(12),
                              )
                            : null,
                        child: ClassicEmojiText(
                          d['caption'].toString(),
                          emojiStyle: emojiStyle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: hasMedia ? 15.5 : 22,
                            fontWeight:
                                hasMedia ? FontWeight.w500 : FontWeight.w700,
                            height: 1.38,
                          ),
                        ),
                      ),
                    ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.keyboard_arrow_up_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Reply',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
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

    // ig_story
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: doc.containsKey('bgPreset')
              ? gradientColors
              : const [Color(0xFF1E293B), Color(0xFF0F172A), Colors.black],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (media.isNotEmpty) Image.network(media, fit: BoxFit.cover, errorBuilder: (c, e, s) => const SizedBox()),
          Container(color: media.isNotEmpty ? Colors.black38 : Colors.black12),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: Container(height: 2.5, color: Colors.white)),
                        const SizedBox(width: 4),
                        Expanded(child: Container(height: 2.5, color: Colors.white38)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _avatar(d['avatarUrl']?.toString(), d['displayName'].toString(), size: 34),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${d['displayName']} · ${d['timeAgo']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                              Text('${d['musicTitle']} · ${d['musicArtist']}', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                            ],
                          ),
                        ),
                        if (d['closeFriends'] == true)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: const Color(0xFF10B981), borderRadius: BorderRadius.circular(6)),
                            child: const Text('Close Friends', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
                          ),
                      ],
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
                  child: ClassicEmojiText(
                    d['caption'].toString(),
                    emojiStyle: emojiStyle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white60),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text('Send message...', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Icon(Icons.favorite_border_rounded, color: Colors.white),
                    const SizedBox(width: 10),
                    const Icon(Icons.send_rounded, color: Colors.white),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStoryNotes(
    String skin,
    bool dark,
    Color textColor,
    Color subColor,
    Color borderColor,
    Map<String, dynamic> doc,
    String emojiStyle,
  ) {
    final d = ClassicFase6Logic.extractStoryNotesDoc(doc);
    final notes = (d['notes'] as List).cast<Map<String, dynamic>>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(d['headerHandle'].toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Icon(Icons.edit_note_rounded, color: textColor),
            ],
          ),
        ),
        SizedBox(
          height: 122,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: notes.length.clamp(0, 4),
            itemBuilder: (_, idx) {
              final n = notes[idx];
              return Container(
                width: 108,
                margin: const EdgeInsets.only(right: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: dark ? const Color(0xFF27272A) : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: borderColor),
                      ),
                      child: Text(
                        n['note'].toString(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                      ),
                    ),
                    const SizedBox(height: 6),
                    _avatar(n['avatarUrl']?.toString(), n['name'].toString(), size: 52),
                    const SizedBox(height: 4),
                    Text(n['isMe'] == true ? 'Your note' : n['name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: subColor)),
                  ],
                ),
              );
            },
          ),
        ),
        Expanded(
          child: skin == 'ig_note_reply'
              ? Container(
                  color: Colors.black54,
                  alignment: Alignment.bottomCenter,
                  padding: const EdgeInsets.all(16),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: dark ? const Color(0xFF18181B) : Colors.white,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${d['targetName']} · ${d['replyTime']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: dark ? const Color(0xFF27272A) : const Color(0xFFF4F4F5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text('"${d['targetNote']}"', style: const TextStyle(fontSize: 13.5)),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            children: [
                              Expanded(child: Text(d['replyText'].toString(), style: const TextStyle(fontSize: 13))),
                              const Text('Send', style: TextStyle(color: Color(0xFF0095F6), fontWeight: FontWeight.w700, fontSize: 12.5)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Text('Messages', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    const SizedBox(height: 10),
                    for (final n in notes.where((e) => e['isMe'] != true).take(3))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          children: [
                            _avatar(n['avatarUrl']?.toString(), n['name'].toString(), size: 42),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(n['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                  Text('Aktif baru saja · ${n['note']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: subColor)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildLive(String skin, Map<String, dynamic> doc, String emojiStyle) {
    final d = ClassicFase6Logic.extractLiveDoc(doc);
    final comments = (d['liveComments'] as List).cast<Map<String, dynamic>>();
    final mainMedia = ClassicFase6Logic.resolveDisplayMediaUrl(d['mainMediaUrl']);

    return Container(
      color: const Color(0xFF09090B),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (mainMedia.isNotEmpty) Image.network(mainMedia, fit: BoxFit.cover, errorBuilder: (c, e, s) => const SizedBox()),
          Container(color: Colors.black38),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(999)),
                      child: Row(
                        children: [
                          _avatar(d['hostAvatarUrl']?.toString(), d['hostName'].toString(), size: 30),
                          const SizedBox(width: 8),
                          Text(d['hostName'].toString(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: skin == 'ig_live' ? const Color(0xFFDB2777) : const Color(0xFFFE2C55),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text('LIVE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 10.5)),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                          child: Text('${d['viewerCount']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11)),
                        ),
                      ],
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                      child: Text(d['titleText'].toString(), style: const TextStyle(color: Color(0xFFFCD34D), fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                    for (final c in comments.take(5))
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(12)),
                        child: ClassicEmojiText(
                          '${c['author']}: ${c['text']}',
                          emojiStyle: emojiStyle,
                          style: const TextStyle(color: Colors.white, fontSize: 12),
                        ),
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

  Widget _buildInbox(
    String skin,
    bool dark,
    Color textColor,
    Color subColor,
    Color borderColor,
    Map<String, dynamic> doc,
    String emojiStyle,
  ) {
    final d = ClassicFase6Logic.extractInboxDoc(doc);
    final rows = (d['inboxRows'] as List).cast<Map<String, dynamic>>();

    if (skin == 'x_dm_inbox') {
      final xSub = dark ? const Color(0xFF71767B) : const Color(0xFF536471);
      final xBorder = dark ? const Color(0xFF2F3336) : const Color(0xFFEFF3F4);
      final searchBg = dark ? const Color(0xFF202327) : const Color(0xFFEFF3F4);
      return Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    _avatar(null, d['ownerHandle'].toString(), size: 30),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Messages',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                      ),
                    ),
                    Icon(Icons.settings_outlined, color: textColor, size: 20),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: searchBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, color: xSub, size: 17),
                    const SizedBox(width: 8),
                    Text(
                      d['searchQuery'].toString().isNotEmpty
                          ? d['searchQuery'].toString()
                          : 'Search Direct Messages',
                      style: TextStyle(color: xSub, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: xBorder),
              Expanded(
                child: ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, idx) => Divider(height: 1, color: xBorder),
                  itemBuilder: (_, idx) {
                    final r = rows[idx];
                    final unread = ((r['unreadCount'] as num?) ?? 0) > 0;
                    final rawHandle = r['handle'].toString().trim();
                    final handleLabel = rawHandle.isEmpty
                        ? '@${r['name'].toString().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')}'
                        : (rawHandle.startsWith('@') ? rawHandle : '@$rawHandle');
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _avatar(r['avatarUrl']?.toString(), r['name'].toString(), size: 42),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        r['name'].toString(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        '$handleLabel · ${r['timeText']}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 12.5, color: xSub),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                ClassicEmojiText(
                                  r['preview'].toString(),
                                  emojiStyle: emojiStyle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: unread ? textColor : xSub,
                                    fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (unread) ...[
                            const SizedBox(width: 8),
                            Container(
                              margin: const EdgeInsets.only(top: 6),
                              width: 9,
                              height: 9,
                              decoration: const BoxDecoration(
                                color: Color(0xFF1D9BF0),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          Positioned(
            right: 16,
            bottom: 14,
            child: Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(
                color: Color(0xFF1D9BF0),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.mail_outline_rounded,
                color: Colors.white,
                size: 21,
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                skin == 'ig_inbox' ? d['ownerHandle'].toString() : 'Messages',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              Icon(Icons.edit_square, color: skin == 'imessage_inbox' ? const Color(0xFF007AFF) : textColor, size: 20),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(Icons.search, color: subColor, size: 16),
              const SizedBox(width: 8),
              Text('Search', style: TextStyle(color: subColor, fontSize: 13)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.separated(
            itemCount: rows.length,
            separatorBuilder: (_, idx) => Divider(height: 1, color: borderColor),
            itemBuilder: (_, idx) {
              final r = rows[idx];
              final unread = ((r['unreadCount'] as num?) ?? 0) > 0;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 12,
                      child: unread
                          ? Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(color: Color(0xFF007AFF), shape: BoxShape.circle),
                            )
                          : null,
                    ),
                    _avatar(r['avatarUrl']?.toString(), r['name'].toString(), size: 44),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(r['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                              Text(r['timeText'].toString(), style: TextStyle(fontSize: 12, color: subColor)),
                            ],
                          ),
                          const SizedBox(height: 2),
                          ClassicEmojiText(
                            r['preview'].toString(),
                            emojiStyle: emojiStyle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: unread ? textColor : subColor),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCorpo(
    String skin,
    bool dark,
    Color textColor,
    Color subColor,
    Color borderColor,
    Map<String, dynamic> doc,
    String emojiStyle,
  ) {
    final d = ClassicFase6Logic.extractCorpoDoc(doc);
    final emails = (d['emails'] as List).cast<Map<String, dynamic>>();

    if (skin == 'teams_work_chat') {
      return Column(
        children: [
          Container(
            width: double.infinity,
            color: const Color(0xFF464EB8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(d['channelTitle'].toString(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                Text(d['teamName'].toString(), style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: emails.length,
              itemBuilder: (_, idx) {
                final em = emails[idx];
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: dark ? const Color(0xFF18181B) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(em['senderName'].toString(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          Text(em['timeText'].toString(), style: TextStyle(fontSize: 11, color: subColor)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(em['body'].toString(), style: const TextStyle(fontSize: 13, height: 1.4)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      );
    }

    // gmail_thread
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(d['subject'].toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: dark ? const Color(0xFF27272A) : const Color(0xFFF4F4F5),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(d['labelTag'].toString(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: emails.length,
            separatorBuilder: (_, idx) => Divider(color: borderColor),
            itemBuilder: (_, idx) {
              final em = emails[idx];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _avatar(null, em['senderName'].toString(), size: 34),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(em['senderName'].toString(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                              Text('${em['recipientLine']} · ${em['timeText']}', style: TextStyle(fontSize: 11.5, color: subColor)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClassicEmojiText(
                      em['body'].toString(),
                      emojiStyle: emojiStyle,
                      style: const TextStyle(fontSize: 13, height: 1.45),
                    ),
                    if (em['attachmentName'].toString().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          border: Border.all(color: borderColor),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.attach_file_rounded, size: 14, color: Color(0xFFF43F5E)),
                            const SizedBox(width: 6),
                            Text(em['attachmentName'].toString(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
