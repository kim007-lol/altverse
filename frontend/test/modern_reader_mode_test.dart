import 'package:flutter_test/flutter_test.dart';
import 'package:au_reader/features/reader/widgets/modern_reader_mode.dart';

void main() {
  test('Modern flow-v2 graph wins over legacy page fallback', () {
    expect(
      shouldOpenModernReader(
        auType: 'modern',
        phoneConfig: const {},
        auScript: {
          'flow': {
            'start': 'opening',
            'scenes': [
              {'id': 'opening', 'type': 'chat'},
            ],
          },
        },
        pageCount: 1,
      ),
      isTrue,
    );
  });

  test('page-only legacy Modern and Classic episodes remain readable as carousel', () {
    expect(
      shouldOpenModernReader(
        auType: 'modern',
        phoneConfig: const {
          'device': {'passcode_length': 4, 'wallpaper': 'night'},
        },
        auScript: const {},
        pageCount: 2,
      ),
      isFalse,
    );
    expect(
      shouldOpenModernReader(
        auType: 'classic',
        phoneConfig: const {'apps': {'chat': []}},
        auScript: const {},
        pageCount: 0,
      ),
      isFalse,
    );
  });
}
