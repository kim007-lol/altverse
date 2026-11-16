import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'classic_panel_tokens.dart';

class ClassicLocalDraft {
  ClassicLocalDraft({
    required this.title,
    this.aspectRatio = '4:5',
    this.watermarkText = ClassicPanelTokens.defaultWatermark,
    this.characters = const [],
    this.panels = const [],
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now().toUtc();

  final String title;
  final String aspectRatio;
  final String watermarkText;
  final List<Map<String, dynamic>> characters;
  final List<Map<String, dynamic>> panels;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'version': ClassicPanelTokens.formatVersion,
        'title': title.trim().isEmpty ? 'AU Classic Tanpa Judul' : title.trim(),
        'aspect_ratio': ClassicPanelTokens.aspectRatios.containsKey(aspectRatio)
            ? aspectRatio
            : '4:5',
        'watermark_text': ClassicPanelTokens.clampWatermarkText(watermarkText),
        'characters': characters.take(40).toList(),
        'panels': panels
            .where((p) => !ClassicPanelTokens.isBannedSkin(p['skin']?.toString()))
            .take(100)
            .toList(),
        'updated_at': updatedAt.toIso8601String(),
      };

  static ClassicLocalDraft? fromJson(Map<String, dynamic>? json) {
    if (json == null || json['title'] is! String) return null;
    final rawChars = json['characters'];
    final rawPanels = json['panels'];
    return ClassicLocalDraft(
      title: json['title'] as String,
      aspectRatio: ClassicPanelTokens.aspectRatios.containsKey(json['aspect_ratio'])
          ? json['aspect_ratio'] as String
          : '4:5',
      watermarkText: ClassicPanelTokens.clampWatermarkText(
        json['watermark_text']?.toString(),
      ),
      characters: rawChars is List
          ? rawChars.whereType<Map<String, dynamic>>().toList()
          : const [],
      panels: rawPanels is List
          ? rawPanels
              .whereType<Map<String, dynamic>>()
              .where((p) => !ClassicPanelTokens.isBannedSkin(p['skin']?.toString()))
              .toList()
          : const [],
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toCloudSyncPayload() {
    final safeRatio = ClassicPanelTokens.aspectRatios.containsKey(aspectRatio)
        ? aspectRatio
        : '4:5';
    return {
      'series': {
        'title': title.trim().isEmpty ? 'AU Classic Tanpa Judul' : title.trim(),
        'au_type': 'classic',
        'aspect_ratio': safeRatio,
        'watermark_text': ClassicPanelTokens.clampWatermarkText(watermarkText),
      },
      'characters': characters,
      'panels': [
        for (var i = 0; i < panels.length; i++)
          if (!ClassicPanelTokens.isBannedSkin(panels[i]['skin']?.toString()))
            {
              'client_uid': panels[i]['local_id'] ?? 'loc_${i + 1}',
              'sort_order': i + 1,
              'mode': panels[i]['mode'] ?? 'chat',
              'skin': panels[i]['skin'] ?? 'imessage_glass',
              'theme': panels[i]['theme'] ?? 'light',
              'aspect_ratio': panels[i]['aspect_ratio'] ?? safeRatio,
              'doc_json': panels[i]['doc_json'] ?? <String, dynamic>{},
            }
      ],
    };
  }
}

class ClassicLocalDraftStore {
  static const String storageKey = 'altverse_classic_playground_draft_v2';

  Future<void> save(ClassicLocalDraft draft) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, jsonEncode(draft.toJson()));
  }

  Future<ClassicLocalDraft?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return ClassicLocalDraft.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(storageKey);
  }
}

