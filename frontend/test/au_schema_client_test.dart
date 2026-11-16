import 'package:au_reader/core/constants/api_endpoints.dart';
import 'package:flutter_test/flutter_test.dart';

// Kontrak endpoint skema AU Modern. Studio app dan web memakai jalur yang sama
// supaya katalog adegan serta batas kuota tidak pernah berbeda.
void main() {
  test('author AU schema endpoint path matches the server contract', () {
    expect(ApiEndpoints.authorAuSchema, 'author/au/schema');
  });
}
