import 'package:flutter_test/flutter_test.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/features/author/modern/modern_errors.dart';

void main() {
  test('Author Pro restrictions are recognizable for upgrade guidance', () {
    for (final message in [
      'Akun gratis dibatasi maksimal 3 episode untuk serial AU Modern.',
      'Aplikasi chat kedua memerlukan akun Author Pro.',
      'Audio panggilan telepon kustom memerlukan akun Author Pro.',
      'Penjadwalan rilis episode otomatis khusus untuk akun Author Pro.',
      'Ekspor laporan CSV analitik khusus untuk akun Author Pro.',
    ]) {
      expect(isAuthorProRestrictionMessage(message), isTrue, reason: message);
    }
    expect(isAuthorProRestrictionMessage('Seri ini bukan milik Anda.'), isFalse);
  });

  test('server restriction text is preserved for the author', () {
    final response = ApiResponse(
      success: false,
      statusCode: 403,
      message: 'Akun gratis dibatasi maksimal 15 adegan per episode AU Modern. Lihat paket Author Pro untuk upgrade.',
    );
    expect(modernAuthorError(response), contains('15 adegan'));
    expect(modernAuthorError(response), contains('upgrade'));
  });
}
