import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/features/author/models/au_modern_schema.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PhoneDoc', () {
    test('parses v2 document', () {
      final doc = PhoneDoc.fromJson({
        'format_version': 2,
        'device': {
          'name': 'HP Minji',
          'passcode': '1212',
          'start_minute': 1395,
          'wallpapers': ['assets/w.svg'],
          'home_screen': {
            'apps': ['notes'],
            'dock': ['phone'],
            'widgets': ['calendar'],
          },
        },
        'meta': {'title': 'Easy Template'},
      });

      expect(doc.formatVersion, 2);
      expect(doc.device.name, 'HP Minji');
      expect(doc.device.passcode, '1212');
      expect(doc.device.startMinute, 1395);
      expect(doc.device.wallpapers, ['assets/w.svg']);
      expect(doc.device.homeScreen.apps, ['notes']);
      expect(doc.meta.title, 'Easy Template');
    });

    test('reads legacy v1 flat document', () {
      final doc = PhoneDoc.fromJson({
        'passcode': '1212',
        'story_clock': '23:15',
        'wallpaper_url': 'assets/w.svg',
        'passcode_clue': 'lihat bio',
      });

      expect(doc.device.passcode, '1212');
      expect(doc.device.startMinute, 1395);
      expect(doc.device.wallpapers, ['assets/w.svg']);
      expect(doc.device.passcodeClue, 'lihat bio');
    });

    test('serializes to v2 with format_version', () {
      final doc = PhoneDoc.empty();
      doc.device.name = 'HP Minji';
      doc.device.passcode = '1212';

      final json = doc.toJson();
      expect(json['format_version'], 2);
      expect((json['device'] as Map)['name'], 'HP Minji');
    });

    test('round trips through json', () {
      final original = PhoneDoc.empty();
      original.device.name = 'HP Minji';
      original.device.startMinute = 1395;
      original.device.homeScreen.apps = ['notes', 'photos'];

      final restored = PhoneDoc.fromJson(original.toJson());
      expect(restored.device.name, 'HP Minji');
      expect(restored.device.startMinute, 1395);
      expect(restored.device.homeScreen.apps, ['notes', 'photos']);
    });
  });

  group('ScriptDoc', () {
    test('parses v2 flow', () {
      final doc = ScriptDoc.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'home',
          'scenes': [
            {
              'id': 'home',
              'type': 'choice',
              'messages': [
                {'text': 'min', 'sender': 'them'}
              ],
              'choices': [
                {
                  'text': 'aku jemput',
                  'to': 'remember',
                  'responses': [
                    {'text': 'iya', 'sender': 'them'}
                  ]
                }
              ],
            }
          ],
          'endings': {
            'onair': {'title': '9 Juli'}
          },
        },
      });

      expect(doc.formatVersion, 2);
      expect(doc.flow.start, 'home');
      expect(doc.flow.scenes.length, 1);
      expect(doc.flow.scenes.first.type, 'choice');
      expect(doc.flow.scenes.first.choices.first.to, 'remember');
      expect(doc.flow.endings['onair']!.title, '9 Juli');
    });

    test('parses legacy checkpoints', () {
      final doc = ScriptDoc.fromJson({
        'checkpoints': [
          {
            'id': 1,
            'title': 'CP1',
            'scenes': [
              {'id': 's1', 'type': 'chat'}
            ]
          }
        ]
      });
      expect(doc.checkpoints.length, 1);
      expect(doc.checkpoints.first.scenes.first.type, 'chat');
    });

    test('serializes to v2', () {
      final doc = ScriptDoc.empty();
      doc.flow.start = 'a';
      doc.flow.scenes.add(AuScene(id: 'a', type: 'chat'));

      final json = doc.toJson();
      expect(json['format_version'], 2);
      expect((json['flow'] as Map)['start'], 'a');
    });
  });

  group('ApiService.getImageUrl security', () {
    test('blocks dangerous schemes, path traversal, and private keys', () {
      expect(ApiService.getImageUrl('javascript:alert(1)'), '');
      expect(ApiService.getImageUrl('data:text/html,<script>alert(1)</script>'), '');
      expect(ApiService.getImageUrl('r2://proofs/secret.webp'), '');
      expect(ApiService.getImageUrl('r2://private/doc.json'), '');
      expect(ApiService.getImageUrl('/images/../../etc/passwd'), '');
      expect(ApiService.getImageUrl('proofs/qris-123.png'), '');
      expect(ApiService.getImageUrl('r2://covers/valid.webp'), isNotEmpty);
    });
  });
}

