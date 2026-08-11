import 'dart:math' as math;

import 'package:au_reader/features/author/studio/classic_dating_logic.dart';
import 'package:au_reader/features/author/studio/classic_emoji_text.dart';
import 'package:au_reader/features/author/studio/classic_fase6_editor_panel.dart';
import 'package:au_reader/features/author/studio/classic_fase6_logic.dart';
import 'package:au_reader/features/author/studio/classic_search_logic.dart';
import 'package:au_reader/features/author/studio/classic_slide_canvas.dart';
import 'package:au_reader/features/author/studio/classic_slide_picker_sheet.dart';
import 'package:au_reader/features/author/studio/classic_studio_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sampleCast = [
    ClassicCastMember(
      charKey: 'c_sena',
      displayName: 'Sena',
      handle: 'senakirana',
      verifiedTier: 'blue',
    ),
    ClassicCastMember(
      charKey: 'c_kai',
      displayName: 'Kai',
      handle: 'kaipratama',
      verifiedTier: 'gold',
    ),
  ];

  group('Fase 2: All 8 new skins render cleanly in light and dark themes', () {
    final testCases = <Map<String, dynamic>>[
      {
        'label': 'wa_status',
        'panel': ClassicFase6Logic.createStarterPanel(
          mode: 'story',
          skin: 'wa_status',
          cast: sampleCast,
        ),
      },
      {
        'label': 'bumble_swipe',
        'panel': ClassicDatingLogic.createStarterPanel(
          skin: 'bumble_swipe',
          cast: sampleCast,
        ),
      },
      {
        'label': 'bumble_match',
        'panel': ClassicDatingLogic.createStarterPanel(
          skin: 'bumble_match',
          cast: sampleCast,
        ),
      },
      {
        'label': 'bumble_chat',
        'panel': {
          'mode': 'chat',
          'skin': 'bumble_chat',
          'aspect_ratio': '4:5',
          'doc_json': {
            'contactId': 'c_sena',
            'messages': [
              {
                'id': 'm1',
                'senderId': 'c_sena',
                'sender': 'Sena',
                'text': 'Hai! Kopi susu atau matcha?',
                'time': '21:15',
                'isMe': false,
              },
              {
                'id': 'm2',
                'senderId': 'me',
                'sender': 'Kamu',
                'text': 'Kopi susu dingin tanpa gula dong.',
                'time': '21:16',
                'isMe': true,
              },
            ],
          },
        },
      },
      {
        'label': 'x_dm',
        'panel': {
          'mode': 'chat',
          'skin': 'x_dm',
          'aspect_ratio': '4:5',
          'doc_json': {
            'contactId': 'c_kai',
            'messages': [
              {
                'id': 'm1',
                'senderId': 'c_kai',
                'sender': 'Kai',
                'text': 'Jangan balas tweet tadi di publik.',
                'time': '23:01',
                'isMe': false,
              },
              {
                'id': 'm2',
                'senderId': 'me',
                'sender': 'Kamu',
                'text': 'Siap, kita lanjut di DM aja.',
                'time': '23:02',
                'isMe': true,
              },
            ],
          },
        },
      },
      {
        'label': 'x_dm_inbox',
        'panel': ClassicFase6Logic.createStarterPanel(
          mode: 'inbox',
          skin: 'x_dm_inbox',
          cast: sampleCast,
        ),
      },
      {
        'label': 'x_home',
        'panel': ClassicStudioLogic.createStarterPostPanel(
          sampleCast,
          skin: 'x_home',
        ),
      },
      {
        'label': 'google_search',
        'panel': ClassicSearchLogic.createStarterPanel(),
      },
    ];

    for (final tc in testCases) {
      final label = tc['label'] as String;
      final panel = tc['panel'] as Map<String, dynamic>;
      for (final theme in const ['light', 'dark']) {
        testWidgets('renders $label in $theme theme with zero overflow', (
          tester,
        ) async {
          final doc = ClassicStudioLogic.cloneMap(
            (panel['doc_json'] as Map).cast<String, dynamic>(),
          );
          if (label == 'google_search') {
            doc['showSuggestions'] = true;
          }
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: ClassicSlideCanvas(
                      mode: panel['mode'].toString(),
                      skin: panel['skin'].toString(),
                      theme: theme,
                      aspectRatio: (panel['aspect_ratio'] ?? '4:5').toString(),
                      cast: sampleCast,
                      docJson: doc,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(
            tester.takeException(),
            isNull,
            reason: 'Skin $label ($theme) threw an exception',
          );
        });
      }
    }

    testWidgets('bumble_swipe tilts -4deg on left and +4deg on right', (
      tester,
    ) async {
      for (final entry in const [
        ('left', -4 * math.pi / 180, 'PASS'),
        ('right', 4 * math.pi / 180, 'LIKE'),
      ]) {
        final panel = ClassicDatingLogic.createStarterPanel(
          skin: 'bumble_swipe',
          cast: sampleCast,
        );
        final doc = (panel['doc_json'] as Map).cast<String, dynamic>();
        doc['swipeState'] = entry.$1;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: FittedBox(
                child: ClassicSlideCanvas(
                  mode: 'dating',
                  skin: 'bumble_swipe',
                  cast: sampleCast,
                  docJson: doc,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text(entry.$3), findsOneWidget);
        final transform = tester.widget<Transform>(
          find.byKey(const Key('bumble_swipe_card_transform')),
        );
        final sinVal = transform.transform.entry(1, 0);
        expect(sinVal, closeTo(math.sin(entry.$2), 0.001));
      }
    });

    test('google_search starter and extractor strictly use displayUrl, never url', () {
      final starter = ClassicSearchLogic.createStarterPanel();
      final doc = (starter['doc_json'] as Map).cast<String, dynamic>();
      final results = (doc['searchResults'] as List).cast<Map<String, dynamic>>();
      expect(results, isNotEmpty);
      for (final r in results) {
        expect(r.containsKey('url'), isFalse);
        expect(r['displayUrl'].toString(), isNotEmpty);
      }

      final extracted = ClassicSearchLogic.extractGoogleSearchDoc({
        'suggestions': List.generate(12, (i) => 'saran $i'),
        'searchResults': List.generate(
          12,
          (i) => {
            'id': 'r$i',
            'siteName': 'Site $i',
            'displayUrl': 'site$i.example > news',
            'title': 'Title $i',
            'snippet': 'Snippet $i',
          },
        ),
      });
      expect((extracted['suggestions'] as List).length, 8);
      expect((extracted['searchResults'] as List).length, 8);
      for (final r in (extracted['searchResults'] as List).cast<Map>()) {
        expect(r.containsKey('url'), isFalse);
      }
    });
  });

  group('Task 2.2: Unified Story toggle preserves fields', () {
    testWidgets('switching ig_story to wa_status preserves caption, name, time, and bgPreset', (
      tester,
    ) async {
      Map<String, dynamic>? lastPatch;
      String? nextSkin;
      final panel = ClassicFase6Logic.createStarterPanel(
        mode: 'story',
        skin: 'ig_story',
        cast: sampleCast,
      );
      (panel['doc_json'] as Map)['caption'] = 'Lampu kota malam ini.';
      (panel['doc_json'] as Map)['bgPreset'] = 'laut';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ClassicFase6EditorPanel(
                panel: panel,
                cast: sampleCast,
                onPatchDoc: (p) => lastPatch = p,
                onChangeSkin: (s) => nextSkin = s,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('classic_story_platform_toggle')),
        findsOneWidget,
      );
      await tester.tap(find.text('Status WhatsApp'));
      await tester.pumpAndSettle();

      expect(nextSkin, 'wa_status');
      expect(lastPatch, isNotNull);
      expect(lastPatch!['caption'], 'Lampu kota malam ini.');
      expect(lastPatch!['text'], 'Lampu kota malam ini.');
      expect(lastPatch!['bgPreset'], 'laut');
      expect(lastPatch!['displayName'], 'Sena');
    });
  });

  group('Task 2.3: storyReply quote card inside chat bubbles', () {
    testWidgets('renders storyReply card inside WhatsApp and IG DM bubbles', (
      tester,
    ) async {
      for (final tc in const [
        ('whatsapp', 'wa_status', 'Status · Sena'),
        ('ig_dm', 'ig_story', 'Membalas story Sena'),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: FittedBox(
                child: ClassicSlideCanvas(
                  mode: 'chat',
                  skin: tc.$1,
                  cast: sampleCast,
                  docJson: {
                    'contactId': 'c_sena',
                    'messages': [
                      {
                        'id': 'm1',
                        'senderId': 'me',
                        'sender': 'Kamu',
                        'text': 'Masih hujan ya di sana?',
                        'time': '23:14',
                        'isMe': true,
                        'storyReply': {
                          'platform': tc.$2,
                          'authorName': 'Sena',
                          'caption': 'Hujan belum berhenti dari sore.',
                          'bgPreset': 'senja',
                        },
                      },
                    ],
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('classic_story_reply_card')), findsOneWidget);
        expect(find.text(tc.$3), findsOneWidget);
        expect(find.text('Hujan belum berhenti dari sore.'), findsWidgets);
      }
    });
  });

  group('Task 2.6: tokenizeClassicEmojiSegments native vs ios', () {
    test('returns plain segment for native and local PNG asset paths for ios with rare fallback', () {
      const text = 'Halo \u{1F602} semangat \u{1F60D} rare \u{1F9A0}';

      final nativeSegs = tokenizeClassicEmojiSegments(text, 'native');
      expect(nativeSegs.length, 1);
      expect(nativeSegs.first.isEmoji, isFalse);
      expect(nativeSegs.first.text, text);

      final iosSegs = tokenizeClassicEmojiSegments(text, 'ios');
      final emojiSegs = iosSegs.where((s) => s.isEmoji).toList();
      expect(emojiSegs.length, 2);
      expect(emojiSegs[0].assetPath, 'assets/emoji/1f602.png');
      expect(emojiSegs[1].assetPath, 'assets/emoji/1f60d.png');
      expect(
        emojiSegs.every(
          (s) =>
              s.assetPath != null &&
              s.assetPath!.startsWith('assets/emoji/') &&
              s.assetPath!.endsWith('.png'),
        ),
        isTrue,
      );
      // Rare unbundled glyph falls back into plain text segment cleanly
      final combinedText = iosSegs.map((s) => s.text).join();
      expect(combinedText, text);
    });
  });

  group('Slide Picker Catalog Fase 2 coverage & search', () {
    test('includes all 8 new skins and searches bumble, google, status, and x dm', () {
      final allKeys = {
        for (final item in ClassicSlidePickerCatalog.items)
          '${item.mode}:${item.skin}',
      };
      for (final expected in const [
        'story:wa_status',
        'dating:bumble_swipe',
        'dating:bumble_match',
        'chat:bumble_chat',
        'chat:x_dm',
        'inbox:x_dm_inbox',
        'post:x_home',
        'search:google_search',
      ]) {
        expect(
          allKeys.contains(expected),
          isTrue,
          reason: 'Missing picker item $expected',
        );
      }

      final bumble = ClassicSlidePickerCatalog.filterGrouped(query: 'bumble');
      expect(
        bumble['bumble']?.map((i) => i.skin).toSet(),
        containsAll(['bumble_swipe', 'bumble_match', 'bumble_chat']),
      );

      final google = ClassicSlidePickerCatalog.filterGrouped(query: 'google');
      expect(
        google['narration_other']?.any((i) => i.skin == 'google_search'),
        isTrue,
      );

      final status = ClassicSlidePickerCatalog.filterGrouped(query: 'status');
      expect(
        status['whatsapp']?.any((i) => i.skin == 'wa_status'),
        isTrue,
      );

      final xdm = ClassicSlidePickerCatalog.filterGrouped(query: 'x dm');
      expect(
        xdm['x']?.map((i) => i.skin).toSet(),
        containsAll(['x_dm', 'x_dm_inbox']),
      );
    });
  });
}
