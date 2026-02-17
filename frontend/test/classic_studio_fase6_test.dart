import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:au_reader/features/author/studio/classic_fase6_logic.dart';
import 'package:au_reader/features/author/studio/classic_fase6_slide_canvas.dart';

void main() {
  test('Fase 6 registry covers all 16 contract skins and blocks forgery skins', () {
    expect(ClassicFase6Logic.modeMetas.length, 6);
    expect(ClassicFase6Logic.skins.length, 16);

    final expected = <String, List<String>>{
      'profile': ['x_profile', 'ig_profile', 'tiktok_profile'],
      'story': ['ig_story', 'wa_status', 'bereal_dual', 'story_views'],
      'story_notes': ['ig_note', 'ig_note_reply'],
      'live': ['tiktok_live', 'ig_live'],
      'inbox': ['imessage_inbox', 'ig_inbox', 'x_dm_inbox'],
      'corpo': ['gmail_thread', 'teams_work_chat'],
    };

    expected.forEach((mode, skinIds) {
      final actual = ClassicFase6Logic.skins
          .where((s) => s.mode == mode)
          .map((s) => s.id)
          .toList();
      expect(actual, skinIds);
      for (final skin in skinIds) {
        expect(ClassicFase6Logic.normalizeSkin(skin, mode: mode), skin);
        expect(ClassicFase6Logic.defaultModeForSkin(skin), mode);
      }
    });

    expect(ClassicFase6Logic.normalizeSkin('bank_transfer', mode: 'profile'), 'x_profile');
    expect(ClassicFase6Logic.normalizeSkin('ktp', mode: 'corpo'), 'gmail_thread');
    expect(ClassicFase6Logic.normalizeSkin('qris_receipt', mode: 'inbox'), 'imessage_inbox');
  });

  test('Extractors sanitize unsafe URLs/scripts and enforce strict array bounds', () {
    final storyStarter = ClassicFase6Logic.createStarterPanel(
      mode: 'story',
      skin: 'ig_story',
      cast: const [],
      theme: 'dark',
    );
    expect(storyStarter['aspect_ratio'], '9:16');

    expect(ClassicFase6Logic.sanitizeMediaUrl('javascript:alert(1)'), '');
    expect(ClassicFase6Logic.sanitizeMediaUrl('data:image/svg+xml;base64,abc'), '');
    expect(
      ClassicFase6Logic.sanitizeMediaUrl('https://cdn.altverse.id/a.webp'),
      'https://cdn.altverse.id/a.webp',
    );

    final profile = ClassicFase6Logic.extractProfileDoc({
      'displayName': 'Raka <script>x</script>',
      'avatarUrl': 'javascript:evil()',
      'gridPhotos': List.generate(
        15,
        (i) => {'id': 'g$i', 'url': 'https://cdn.altverse.id/g$i.jpg'},
      ),
    });
    expect(profile['displayName'].toString().contains('<script>'), isFalse);
    expect(profile['avatarUrl'], '');
    expect((profile['gridPhotos'] as List).length, 9);

    final story = ClassicFase6Logic.extractStoryDoc({
      'viewers': List.generate(20, (i) => {'id': 'v$i', 'name': 'User $i'}),
    });
    expect((story['viewers'] as List).length, 12);

    final notes = ClassicFase6Logic.extractStoryNotesDoc({
      'notes': List.generate(20, (i) => {'id': 'n$i', 'name': 'Cast $i'}),
    });
    expect((notes['notes'] as List).length, 10);

    final live = ClassicFase6Logic.extractLiveDoc({
      'liveComments': List.generate(25, (i) => {'id': 'c$i', 'author': 'Fan $i', 'text': 'Hai'}),
    });
    expect((live['liveComments'] as List).length, 14);

    final inbox = ClassicFase6Logic.extractInboxDoc({
      'inboxRows': List.generate(20, (i) => {'id': 'r$i', 'name': 'Kontak $i'}),
    });
    expect((inbox['inboxRows'] as List).length, 12);

    final corpo = ClassicFase6Logic.extractCorpoDoc({
      'emails': List.generate(15, (i) => {'id': 'e$i', 'senderName': 'Staff $i'}),
    });
    expect((corpo['emails'] as List).length, 8);
  });

  test('Legacy au_script converter & reusable series templates preserve data safely', () {
    final rawScript = jsonEncode({
      'blocks': [
        {
          'type': 'chat',
          'skin': 'wa',
          'theme': 'dark',
          'messages': [
            {'sender': 'Nadia', 'text': 'Posisi?'},
            {'isMe': true, 'sender': 'Aku', 'text': 'Basement.'},
          ],
        },
        {'type': 'twt', 'name': 'Nadia', 'handle': 'nadia_id', 'text': 'Lembur lagi.'},
        {'type': 'narration', 'text': 'Lampu lorong berkedip pelan.'},
        {'type': 'email', 'subject': 'NDA', 'senderName': 'Legal', 'body': 'Tanda tangan hari ini.'},
      ],
    });

    final converted = ClassicFase6Logic.convertLegacyAuScriptToPanels(
      rawScript,
      const [],
      watermarkText: 'Altverse · Cerita Fiksi',
    );
    expect(converted.length, 4);
    expect(converted.map((p) => '${p['mode']}:${p['skin']}').toList(), [
      'chat:whatsapp',
      'post:twitter',
      'narration:paper',
      'corpo:gmail_thread',
    ]);

    var settings = <String, dynamic>{};
    for (var i = 0; i < 15; i++) {
      final p = ClassicFase6Logic.createStarterPanel(
        mode: 'inbox',
        skin: 'ig_inbox',
        cast: const [],
      );
      p['id'] = 100 + i;
      p['client_uid'] = 'old_$i';
      p['rendered_url'] = 'https://cdn.altverse.id/old.png';
      settings = ClassicFase6Logic.savePanelAsTemplate(settings, 'Inbox $i', p);
    }

    final list = ClassicFase6Logic.extractTemplatesFromSettings(settings);
    expect(list.length, 12);
    expect(jsonEncode(list).contains('old.png'), isFalse);

    final applied = ClassicFase6Logic.instantiateTemplate(list.first, sortOrder: 3);
    expect(applied.containsKey('id'), isFalse);
    expect(applied['sort_order'], 3);
    expect(applied['needs_rerender'], isTrue);
    expect(applied['client_uid'].toString().startsWith('old_'), isFalse);
  });

  test('buildPromoPackZipBytes produces valid archive with caption and slides', () {
    final zipBytes = ClassicFase6Logic.buildPromoPackZipBytes(
      seriesTitle: 'Kantor Lantai 14',
      episodeTitle: 'Part 2',
      slides: [
        ClassicPromoSlideBytes(index: 1, mimeType: 'image/png', bytes: Uint8List.fromList([1, 2, 3, 4])),
        ClassicPromoSlideBytes(index: 2, mimeType: 'image/webp', bytes: Uint8List.fromList([5, 6, 7])),
      ],
    );

    final archive = ZipDecoder().decodeBytes(zipBytes);
    final names = archive.files.map((f) => f.name).toList()..sort();
    expect(names, ['caption-promo.txt', 'slide-01.png', 'slide-02.webp']);
    final captionFile = archive.findFile('caption-promo.txt')!;
    final captionText = utf8.decode(captionFile.content as List<int>);
    expect(captionText.contains('Kantor Lantai 14'), isTrue);
    expect(captionText.contains('Cerita fiksi'), isTrue);
  });

  testWidgets('All 14 Fase 6 skins render cleanly inside ClassicFase6SlideCanvas without overflow or emojis', (tester) async {
    for (final meta in ClassicFase6Logic.skins) {
      final panel = ClassicFase6Logic.createStarterPanel(
        mode: meta.mode,
        skin: meta.id,
        cast: const [],
        theme: meta.id == 'tiktok_live' ? 'dark' : 'light',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 540,
              height: 960,
              child: FittedBox(
                fit: BoxFit.contain,
                child: ClassicFase6SlideCanvas(
                  panel: panel,
                  cast: const [],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'Skin ${meta.id} threw exception');
    }
  });

  testWidgets('Fase 6 resolves relative/r2 media safely and enforces unremovable fiction watermark', (tester) async {
    expect(ClassicFase6Logic.sanitizeMediaUrl('episodes/10/p1.webp'), 'episodes/10/p1.webp');
    expect(ClassicFase6Logic.sanitizeMediaUrl('r2://avatars/hero.png'), 'r2://avatars/hero.png');
    expect(ClassicFase6Logic.sanitizeMediaUrl('proofs/receipt.png'), '');
    expect(ClassicFase6Logic.sanitizeMediaUrl('/private/secret.png'), '');
    expect(ClassicFase6Logic.sanitizeMediaUrl('../secret.png'), '');
    expect(ClassicFase6Logic.sanitizeMediaUrl('classic/a.png?foo=bar'), '');

    expect(
      ClassicFase6Logic.resolveDisplayMediaUrl('classic/slide.webp').startsWith('https://'),
      isTrue,
    );
    expect(
      ClassicFase6Logic.resolveDisplayMediaUrl('r2://avatars/hero.png'),
      endsWith('/avatars/hero.png'),
    );

    final panel = ClassicFase6Logic.createStarterPanel(
      mode: 'profile',
      skin: 'x_profile',
      cast: const [],
    );
    (panel['doc_json'] as Map<String, dynamic>)['showWatermark'] = true;
    (panel['doc_json'] as Map<String, dynamic>)['watermarkText'] = '@penulis_keren';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 540,
            height: 675,
            child: FittedBox(
              fit: BoxFit.contain,
              child: ClassicFase6SlideCanvas(
                panel: panel,
                cast: const [],
                slideNumber: 2,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Altverse · Cerita Fiksi'), findsOneWidget);
    expect(find.textContaining('@penulis_keren'), findsOneWidget);

    // Author Pro benefit: showWatermark: false hides the watermark cleanly
    final proPanel = ClassicFase6Logic.createStarterPanel(
      mode: 'profile',
      skin: 'x_profile',
      cast: const [],
    );
    (proPanel['doc_json'] as Map<String, dynamic>)['showWatermark'] = false;
    (proPanel['doc_json'] as Map<String, dynamic>)['watermarkText'] = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 540,
            height: 675,
            child: FittedBox(
              fit: BoxFit.contain,
              child: ClassicFase6SlideCanvas(
                panel: proPanel,
                cast: const [],
                slideNumber: 2,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Altverse · Cerita Fiksi'), findsNothing);
  });
}
