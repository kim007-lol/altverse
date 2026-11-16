import 'package:au_reader/features/author/screens/modern_studio_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('wizard has the agreed five steps', () {
    expect(kModernStudioSteps, [
      'Detail cerita',
      'Karakter',
      'Tulis cerita',
      'Coba sebagai pembaca',
      'Terbitkan',
    ]);
  });
}

