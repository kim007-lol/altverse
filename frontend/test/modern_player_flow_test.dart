import 'package:au_reader/features/reader/widgets/modern_player_flow.dart';
import 'package:flutter_test/flutter_test.dart';

/// Test runtime alur AU Modern.
///
/// Perilaku di sini harus sama dengan `createFlowRuntime` di
/// `web_app/lib/au-schema.ts`, yang punya test paralel dengan nama sama.
/// Kalau salah satu berubah, ubah keduanya.
void main() {
  group('FlowRuntime', () {
    test('mulai di adegan yang dideklarasikan', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {'id': 'a', 'type': 'chat'},
            {'id': 'b', 'type': 'photo'},
          ],
        },
      });
      expect(rt.currentId, 'a');
      expect(rt.usesLegacyCheckpoints, isFalse);
      expect(rt.sceneCount, 2);
    });

    test('mengikuti pilihan ke target', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {
              'id': 'a',
              'type': 'choice',
              'choices': [
                {'text': 'x', 'to': 'b'}
              ],
            },
            {'id': 'b', 'type': 'photo'},
          ],
        },
      });
      rt.choose(0);
      expect(rt.currentId, 'b');
    });

    test('mengakumulasi poin', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {
              'id': 'a',
              'type': 'choice',
              'choices': [
                {'text': 'x', 'to': 'b', 'point': 3}
              ],
            },
            {'id': 'b', 'type': 'photo'},
          ],
        },
      });
      rt.choose(0);
      expect(rt.points, 3);
    });

    test('beberapa pilihan menumpuk poin', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {
              'id': 'a',
              'type': 'choice',
              'choices': [
                {'text': 'x', 'to': 'b', 'point': 2}
              ],
            },
            {
              'id': 'b',
              'type': 'choice',
              'choices': [
                {'text': 'y', 'to': 'c', 'point': 5}
              ],
            },
            {'id': 'c', 'type': 'ending'},
          ],
        },
      });
      rt.choose(0);
      rt.choose(0);
      expect(rt.points, 7);
      expect(rt.currentId, 'c');
      expect(rt.isFinished, isTrue);
    });

    test('advance mengikuti next', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {'id': 'a', 'type': 'chat', 'next': 'b'},
            {'id': 'b', 'type': 'photo'},
          ],
        },
      });
      rt.advance();
      expect(rt.currentId, 'b');
    });

    test('menyelesaikan ending saat ambang tercapai', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {
              'id': 'a',
              'type': 'choice',
              'choices': [
                {'text': 'x', 'to': 'a', 'point': 10}
              ],
            },
          ],
          'endings': {
            'good': {'title': 'Bagus'}
          },
          'ending_threshold': 10,
        },
      });
      expect(rt.resolvedEnding, isNull);
      rt.choose(0);
      expect(rt.resolvedEnding?['title'], 'Bagus');
    });

    test('ending tidak terbuka sebelum ambang tercapai', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {
              'id': 'a',
              'type': 'choice',
              'choices': [
                {'text': 'x', 'to': 'a', 'point': 3}
              ],
            },
          ],
          'endings': {
            'good': {'title': 'Bagus'}
          },
          'ending_threshold': 10,
        },
      });
      rt.choose(0);
      expect(rt.resolvedEnding, isNull);
    });

    test('adegan ending menandai selesai', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {'id': 'a', 'type': 'chat', 'next': 'end'},
            {'id': 'end', 'type': 'ending', 'text': 'Tamat'},
          ],
        },
      });
      rt.advance();
      expect(rt.isFinished, isTrue);
      expect(rt.currentId, 'end');
    });

    test('next menggantung menutup cerita, bukan melempar galat', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {'id': 'a', 'type': 'chat', 'next': 'ghost'},
          ],
        },
      });
      rt.advance();
      expect(rt.isFinished, isTrue);
    });

    test('pilihan indeks salah diabaikan', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {
              'id': 'a',
              'type': 'choice',
              'choices': [
                {'text': 'x', 'to': 'a'}
              ],
            },
          ],
        },
      });
      rt.choose(99);
      rt.choose(-1);
      expect(rt.points, 0);
      expect(rt.currentId, 'a');
    });

    test('jatuh ke checkpoint lama bila tidak ada flow', () {
      final rt = FlowRuntime.fromJson({
        'checkpoints': [
          {
            'id': 1,
            'title': 'CP1',
            'scenes': [
              {'id': 's1', 'type': 'chat'}
            ]
          },
        ]
      });
      expect(rt.usesLegacyCheckpoints, isTrue);
      expect(rt.checkpoints.length, 1);
      expect(rt.checkpoints.first['title'], 'CP1');
    });

    test('checkpoints dan flow kosong tetap aman', () {
      final rt = FlowRuntime.fromJson({});
      expect(rt.usesLegacyCheckpoints, isTrue);
      expect(rt.checkpoints, isEmpty);
      expect(rt.isFinished, isFalse);
    });

    test('dokumen rusak tidak melempar galat', () {
      for (final raw in <dynamic>[null, '', 'bukan json', 42, [], {}, '[1,2,3]']) {
        final rt = FlowRuntime.fromJson(raw);
        expect(rt.usesLegacyCheckpoints, isTrue,
            reason: 'input $raw seharusnya jatuh ke mode checkpoint');
      }
    });

    test('menerima naskah berupa string JSON', () {
      final rt = FlowRuntime.fromJson(
        '{"format_version":2,"flow":{"start":"a","scenes":[{"id":"a","type":"chat"}]}}',
      );
      expect(rt.usesLegacyCheckpoints, isFalse);
      expect(rt.currentId, 'a');
    });

    test('adegan tanpa id dilewati', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {'type': 'chat'},
            {'id': 'a', 'type': 'photo'},
          ],
        },
      });
      expect(rt.sceneCount, 1);
      expect(rt.currentId, 'a');
    });

    test('balasan pilihan bisa dibaca', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {
              'id': 'a',
              'type': 'choice',
              'choices': [
                {
                  'text': 'jemput',
                  'to': 'b',
                  'responses': [
                    {'text': 'iya', 'sender': 'them'}
                  ],
                }
              ],
            },
            {'id': 'b', 'type': 'photo'},
          ],
        },
      });
      expect(rt.currentChoices.length, 1);
      final responses = rt.responsesFor(0);
      expect(responses.length, 1);
      expect(responses.first['text'], 'iya');
      expect(rt.responsesFor(9), isEmpty);
    });

    test('pilihan dibaca dari dokumen checkpoint kosong', () {
      final rt = FlowRuntime.fromJson({
        'checkpoints': [
          {'id': 1, 'scenes': []}
        ]
      });
      expect(rt.currentChoices, isEmpty);
      expect(rt.responsesFor(0), isEmpty);
    });
  });
}