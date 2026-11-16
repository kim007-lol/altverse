import 'dart:convert';
import 'dart:io';

import 'package:au_reader/features/author/studio/classic_local_draft.dart';
import 'package:au_reader/features/author/studio/classic_panel_tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final schemaFile = File('../contracts/classic-panel-schema.json');
  final tokensFile = File('../contracts/classic-panel-tokens.json');

  test('classic schema and design tokens contract parity with Dart constants', () {
    expect(schemaFile.existsSync(), isTrue);
    expect(tokensFile.existsSync(), isTrue);

    final schema = jsonDecode(schemaFile.readAsStringSync()) as Map<String, dynamic>;
    final tokens = jsonDecode(tokensFile.readAsStringSync()) as Map<String, dynamic>;

    expect(ClassicPanelTokens.formatVersion, schema['format_version']);
    expect(ClassicPanelTokens.defaultWatermark, schema['default_watermark']);
    expect(ClassicPanelTokens.logicalWidth, (tokens['logical_width'] as num).toDouble());
    expect(ClassicPanelTokens.pixelRatio, (tokens['pixel_ratio'] as num).toDouble());
    expect(ClassicPanelTokens.outputWidth, tokens['output_width']);
    expect(ClassicPanelTokens.safeInset, (tokens['safe_inset'] as num).toDouble());
    expect(ClassicPanelTokens.fontFamily, tokens['font_family']);

    final contractRatios = schema['aspect_ratios'] as Map<String, dynamic>;
    for (final entry in contractRatios.entries) {
      final spec = ClassicPanelTokens.aspectRatios[entry.key];
      final expected = entry.value as Map<String, dynamic>;
      expect(spec, isNotNull, reason: 'missing aspect ratio ${entry.key}');
      expect(spec!.width, expected['width']);
      expect(spec.height, expected['height']);
      expect(spec.logicalWidth, expected['logical_width']);
      expect(spec.logicalHeight, expected['logical_height']);
    }

    for (final banned in (schema['banned_skins'] as List).cast<String>()) {
      expect(ClassicPanelTokens.isBannedSkin(banned), isTrue);
    }
    expect(ClassicPanelTokens.isBannedSkin('imessage_glass'), isFalse);
  });

  test('Coba Tanpa Login local draft persists via SharedPreferences and prepares cloud sync', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ClassicLocalDraftStore();
    final draft = ClassicLocalDraft(
      title: 'AU Kampus Malam',
      aspectRatio: '4:5',
      characters: const [
        {'char_key': 'c_1', 'display_name': 'Haechan', 'avatar_color': '#F59E0B'},
      ],
      panels: const [
        {
          'mode': 'chat',
          'skin': 'whatsapp',
          'doc_json': {
            'contactId': 'c_1',
            'messages': [
              {'senderId': 'c_1', 'text': 'Jadi ketemuan di perpus?', 'time': '20:15', 'isMe': false}
            ],
          },
        }
      ],
    );

    await store.save(draft);
    final loaded = await store.load();
    expect(loaded, isNotNull);
    expect(loaded!.title, 'AU Kampus Malam');
    expect(loaded.characters.length, 1);
    expect(loaded.panels.length, 1);

    final sync = loaded.toCloudSyncPayload();
    expect((sync['series'] as Map)['au_type'], 'classic');
    expect((sync['characters'] as List).length, 1);
    expect((sync['panels'] as List).length, 1);

    await store.clear();
    expect(await store.load(), isNull);
  });
}

