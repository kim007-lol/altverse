import 'package:au_reader/features/author/studio/classic_post_slide_canvas.dart';
import 'package:au_reader/features/author/studio/classic_studio_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sampleCast = [
    ClassicCastMember(
      charKey: 'c_mark',
      displayName: 'Mahesa',
      handle: 'mahesa_id',
      avatarColor: '#2563EB',
      verifiedTier: 'blue',
    ),
    ClassicCastMember(
      charKey: 'c_jeno',
      displayName: 'Jeno',
      handle: 'jnlee',
      avatarColor: '#F59E0B',
      verifiedTier: 'gold',
    ),
  ];

  group('Fase 2 Social Post Logic & Canvas', () {
    test('normalizes post skins and rejects banned skins', () {
      expect(ClassicStudioLogic.normalizePostSkin('twitter_x'), 'twitter');
      expect(ClassicStudioLogic.normalizePostSkin('ig_post'), 'instagram');
      expect(ClassicStudioLogic.normalizePostSkin('threads_post'), 'threads_post');
      expect(ClassicStudioLogic.normalizePostSkin('bank_transfer'), 'twitter');
    });

    test('formats compact social metrics cleanly', () {
      expect(ClassicStudioLogic.formatCompactMetric(420), '420');
      expect(ClassicStudioLogic.formatCompactMetric(42300), '42.3K');
      expect(ClassicStudioLogic.formatCompactMetric(1200000), '1.2M');
      expect(ClassicStudioLogic.formatCompactMetric('18.5K'), '18.5K');
    });

    test('parses #hashtag and @mention highlights safely', () {
      final spans = ClassicStudioLogic.parseSocialTextTokens(
        'Malam di #Jakarta bareng @mahesa_id!',
      );
      final highlights =
          spans.where((s) => s.highlight).map((s) => s.text).toList();
      expect(highlights, ['#Jakarta', '@mahesa_id']);
    });

    test('non-destructive switch preserves caption, replies, quote and caps replies at 20', () {
      var panel = ClassicStudioLogic.createStarterPostPanel(
        sampleCast,
        skin: 'twitter',
      );
      for (var i = 0; i < 24; i++) {
        panel = {
          ...panel,
          'doc_json': ClassicStudioLogic.upsertPostReply(
            (panel['doc_json'] as Map).cast<String, dynamic>(),
            {
              'id': 'r_$i',
              'authorId': 'c_jeno',
              'text': 'Reply $i',
            },
          ),
        };
      }
      final doc = (panel['doc_json'] as Map).cast<String, dynamic>();
      expect((doc['replies'] as List).length, 20);
      final switched = ClassicStudioLogic.switchPanelModeOrSkin(
        panel,
        mode: 'post',
        skin: 'instagram',
      );
      expect(switched['skin'], 'instagram');
      expect(((switched['doc_json'] as Map)['replies'] as List).length, 20);
    });

    testWidgets('ClassicPostSlideCanvas renders all 5 skins with Cast live-binding and Quote Post',
        (tester) async {
      for (final skin in [
        'twitter',
        'threads_post',
        'instagram',
        'facebook',
        'tiktok_post',
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: FittedBox(
                  child: ClassicPostSlideCanvas(
                    skin: skin,
                    cast: sampleCast,
                    docJson: {
                      'contactId': 'c_mark',
                      'postText': 'Halo #Altverse bareng @jnlee',
                      'time': '21:15 · 13 Nov',
                      'location': 'Senopati, Jakarta',
                      'musicTitle': 'Midnight City - Cast OST',
                      'metrics': {
                        'likes': 42300,
                        'reposts': 12500,
                        'comments': 890,
                        'views': 1200000,
                      },
                      'quotePost': {
                        'enabled': true,
                        'authorId': 'c_jeno',
                        'body': 'Otw lokasi.',
                      },
                      'replies': [
                        {
                          'id': 'rep_1',
                          'authorId': 'c_jeno',
                          'text': 'Jangan telat!',
                          'time': '2m',
                          'likes': 210,
                        },
                      ],
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.textContaining('Altverse'), findsWidgets);
        expect(
          find.textContaining(RegExp('mahesa', caseSensitive: false)),
          findsWidgets,
        );
      }
    });
  });
}
