import 'package:flutter/material.dart';

import 'classic_chat_slide_canvas.dart';
import 'classic_dating_logic.dart';
import 'classic_dating_slide_canvas.dart';
import 'classic_editorial_slide_canvas.dart';
import 'classic_emoji_text.dart';
import 'classic_fase6_logic.dart';
import 'classic_fase6_slide_canvas.dart';
import 'classic_image_slide_canvas.dart';
import 'classic_post_slide_canvas.dart';
import 'classic_search_logic.dart';
import 'classic_search_slide_canvas.dart';
import 'classic_studio_logic.dart';

class ClassicSlideCanvas extends StatelessWidget {
  const ClassicSlideCanvas({
    super.key,
    required this.mode,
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
  final String mode;
  final String skin;
  final String theme;
  final String aspectRatio;
  final String? watermarkText;
  final String? defaultWaWallpaperUrl;
  final int? slideNumber;
  final String emojiStyle;
  final List<ClassicCastMember> cast;
  final Map<String, dynamic> docJson;

  static const Set<String> _postSkins = {
    'twitter',
    'twitter_x',
    'x_home',
    'threads_post',
    'instagram',
    'ig_post',
    'facebook',
    'tiktok_post',
  };

  static const Set<String> _narrationSkins = {
    'light',
    'notes_light',
    'dark',
    'notes_dark',
    'sticky_yellow',
    'paper',
    'novel_paper',
    'ruled_paper',
    'kraft_paper',
    'crumpled_paper',
    'creative_bg',
    'photo_canvas',
  };

  static const Set<String> _callSkins = {
    'ios_audio',
    'ios_video',
    'group_facetime',
    'group_call',
    'discord_call',
  };

  @override
  Widget build(BuildContext context) {
    final normMode = mode.trim().toLowerCase();
    final normSkin = skin.trim().toLowerCase();
    final resolvedEmojiStyle = normalizeClassicEmojiStyle(
      docJson['emojiStyle'] ?? emojiStyle,
    );
    if (ClassicDatingLogic.isDatingMode(normMode) ||
        ClassicDatingLogic.isDatingSkin(normSkin)) {
      return ClassicDatingSlideCanvas(
        skin: normSkin,
        theme: theme,
        aspectRatio: aspectRatio,
        watermarkText: watermarkText,
        slideNumber: slideNumber,
        emojiStyle: resolvedEmojiStyle,
        cast: cast,
        docJson: docJson,
      );
    }
    if (ClassicSearchLogic.isSearchMode(normMode) ||
        ClassicSearchLogic.isSearchSkin(normSkin)) {
      return ClassicSearchSlideCanvas(
        theme: theme,
        aspectRatio: aspectRatio,
        watermarkText: watermarkText,
        slideNumber: slideNumber,
        emojiStyle: resolvedEmojiStyle,
        docJson: docJson,
      );
    }
    final fase6Mode = ClassicFase6Logic.defaultModeForSkin(normSkin);
    if (fase6Mode != null || ClassicFase6Logic.isFase6Mode(normMode)) {
      return ClassicFase6SlideCanvas(
        panel: {
          'mode': fase6Mode ?? normMode,
          'skin': skin,
          'theme': theme,
          'aspect_ratio': aspectRatio,
          'doc_json': docJson,
        },
        cast: cast,
        watermarkText: watermarkText,
        slideNumber: slideNumber,
        emojiStyle: resolvedEmojiStyle,
      );
    }
    if (normMode == 'post' || _postSkins.contains(normSkin)) {
      return ClassicPostSlideCanvas(
        skin: skin,
        theme: theme,
        aspectRatio: aspectRatio,
        watermarkText: watermarkText,
        slideNumber: slideNumber,
        emojiStyle: resolvedEmojiStyle,
        cast: cast,
        docJson: docJson,
      );
    }
    if (normMode == 'image' ||
        normSkin == 'upload_image' ||
        normSkin == 'photo_collage' ||
        normSkin == 'cover_title' ||
        normSkin == 'collage' ||
        normSkin == 'cover') {
      return ClassicImageSlideCanvas(
        skin: skin,
        theme: theme,
        aspectRatio: aspectRatio,
        watermarkText: watermarkText,
        slideNumber: slideNumber,
        docJson: docJson,
      );
    }
    if (normMode == 'narration' ||
        normMode == 'lockscreen' ||
        normMode == 'call' ||
        normSkin == 'ios_lockscreen' ||
        _narrationSkins.contains(normSkin) ||
        _callSkins.contains(normSkin)) {
      final resolvedMode =
          normMode == 'lockscreen' || normSkin == 'ios_lockscreen'
          ? 'lockscreen'
          : (normMode == 'call' || _callSkins.contains(normSkin))
          ? 'call'
          : 'narration';
      return ClassicEditorialSlideCanvas(
        mode: resolvedMode,
        skin: skin,
        theme: theme,
        aspectRatio: aspectRatio,
        watermarkText: watermarkText,
        slideNumber: slideNumber,
        cast: cast,
        docJson: docJson,
      );
    }
    return ClassicChatSlideCanvas(
      onMessageSelect: onMessageSelect,
      skin: skin,
      theme: theme,
      aspectRatio: aspectRatio,
      watermarkText: watermarkText,
      defaultWaWallpaperUrl: defaultWaWallpaperUrl,
      slideNumber: slideNumber,
      emojiStyle: resolvedEmojiStyle,
      cast: cast,
      docJson: docJson,
    );
  }
}
