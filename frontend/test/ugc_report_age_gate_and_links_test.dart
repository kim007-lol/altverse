import 'helpers/test_locale.dart';
import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/utils/safe_https_url.dart';
import 'package:au_reader/features/reader/screens/reading_screen.dart';
import 'package:au_reader/features/shared/widgets/report_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(setIndonesianTestPreferences);
  setUp(() {
    SharedPreferences.setMockInitialValues({'pref_language_code': 'id', });
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://fixture.test/api/v1');
  });

  tearDown(() {
    ApiService.setClientForTesting(null);
    ApiService.onForceLogout = null;
    dotenv.clean();
  });

  test('reader only launches valid HTTPS addresses', () {
    expect(safeHttpsUri('https://example.test/path')?.host, 'example.test');
    for (final value in [
      'http://example.test',
      'httpx://example.test',
      'https:',
      'https://name@example.test/',
      '//example.test',
      'javascript:alert(1)',
    ]) {
      expect(safeHttpsUri(value), isNull, reason: value);
    }
  });

  testWidgets('report sends target fields and handles an already pending report', (tester) async {
    ApiService.setClientForTesting(MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/reports');
      expect(jsonDecode(request.body), {
        'target_type': 'comment',
        'target_id': 12,
        'reason': 'spam',
      });
      return http.Response('{}', 409);
    }));
    await tester.pumpWidget(MaterialApp(
      locale: indonesianTestLocale,
      supportedLocales: testSupportedLocales,
      localizationsDelegates: testLocalizationsDelegates,
      home: Scaffold(body: Builder(builder: (context) {
        return TextButton(
          onPressed: () => ReportDialog.show(context, targetType: 'comment', targetId: 12),
          child: const Text('Uji laporan'),
        );
      })),
    ));
    await tester.tap(find.text('Uji laporan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spam atau penipuan'));
    await tester.pump();
    await tester.tap(find.text('Kirim Laporan'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Laporan kamu sedang ditinjau.'), findsOneWidget);
  });

  testWidgets('reader does not enter adult content when age confirmation is cancelled', (tester) async {
    ApiService.setClientForTesting(MockClient((request) async {
      if (request.url.path.endsWith('/episodes/7')) {
        return http.Response(
          '{"data":{"episode":{"id":7,"title":"Cerita Dewasa"},"age_rating":"18+","pages":[]}}',
          200,
        );
      }
      return http.Response('{"data":{}}', 200);
    }));
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: auth,
      child: const MaterialApp(
        locale: indonesianTestLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,
        home: ReadingScreen(seriesId: 1, episodeId: 7)),
    ));
    // The loading route underneath the confirmation animates until a decision.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Bacaan usia 18+'), findsOneWidget);
    expect(find.text('Cerita Dewasa'), findsNothing);
    await tester.tap(find.text('Kembali'));
    await tester.pumpAndSettle();
    expect(find.text('Konfirmasi usia diperlukan untuk membaca episode ini.'), findsOneWidget);
  });
}
