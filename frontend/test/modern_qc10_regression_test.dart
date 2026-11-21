import 'package:flutter_test/flutter_test.dart';
import 'package:au_reader/features/author/modern/modern_document.dart';

void main() {
  test(
    'QC10 call transcript and terminal metadata stay readable without duplicate graph ids',
    () {
      final document = ModernDocument({
        'phone': {'format_version': 2},
        'script': {
          'format_version': 2,
          'flow': {
            'scenes': [
              {
                'id': 'call',
                'type': 'call',
                'transcript': [
                  {'sender': 'Arka', 'text': 'Halo'},
                  'Aku di sini',
                ],
                'next': 'end',
              },
              {'id': 'end', 'type': 'blackout', 'text': 'Tamat'},
            ],
            'endings': {
              'end': {'title': 'Akhir', 'presentation': 'note'},
            },
          },
        },
      });
      expect(document.scenes.first['transcript'], 'Halo\nAku di sini');
      expect(document.scenes.last['title'], 'Akhir');
      expect(document.flow['endings'], isEmpty);
      expect(document.validate(forPublish: true), isEmpty);
    },
  );

  test(
    'QC10 media requires public HTTPS while preserving direct media fragments',
    () {
      for (final raw in [
        'http://example.com/video',
        'https://altverse.web.id/page',
        'https://localhost/video',
        'https://127.0.0.1/video',
        'https://[::1]/video',
      ]) {
        expect(modernMediaIssue(raw), isNotNull, reason: raw);
      }
      for (final raw in [
        'https://example.com/video#bab-3',
        'https://img.altverse.web.id/assets/photo.png',
        'https://api.altverse.web.id/api/v1/images/assets/photo.png',
        'assets/photo.png',
      ]) {
        expect(modernMediaIssue(raw), isNull, reason: raw);
      }
    },
  );
}
