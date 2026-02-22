import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/reader/screens/reading_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Perilaku keluar dari reader AU Classic.
///
/// Keputusan produk: menekan Back TIDAK memunculkan dialog konfirmasi. Posisi
/// baca disimpan otomatis, jadi pembaca bisa keluar kapan saja tanpa kehilangan
/// tempat. "Ulangi dari Awal" tersedia terpisah bagi yang memang ingin
/// mengulang dari detik pertama.
///
/// File ini dulu mengunci perilaku lama (dialog "Keluar dari bacaan?"). Test
/// diperbarui mengikuti keputusan tersebut.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> responseData;
  int requestsDone = 0;

  setUp(() async {
    requestsDone = 0;
    SharedPreferences.setMockInitialValues({});
    responseData = {
      'locked': false,
      'is_own_episode': false,
      'episode': {'id': 2, 'title': 'Episode Uji'},
      'au_type': 'classic',
      'pages': <dynamic>[],
      'au_script': {
        'blocks': [
          {'type': 'narasi', 'text': 'Narasi pembuka'},
        ],
      },
    };
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://reader.test/api/v1');
    await ApiService().clearToken();
    // Socket response.close() only signals that the server has sent bytes.
    // It does not guarantee that both reader GETs have completed on the
    // client. Use an in-memory transport so route exit cannot leave a
    // wall-clock socket response and its API timeout pending in FakeAsync.
    ApiService.setClientForTesting(
      MockClient((request) async {
        final Object payload;
        if (request.method == 'GET' &&
            request.url.path.endsWith('/reader/series/1/episodes/2')) {
          payload = responseData;
          requestsDone++;
        } else if (request.method == 'GET' &&
            request.url.path.endsWith('/reader/series/1/episodes')) {
          payload = <Object>[];
          requestsDone++;
        } else {
          payload = <String, dynamic>{};
        }
        return http.Response(
          jsonEncode({'success': true, 'data': payload}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });

  tearDown(() async {
    ApiService.setClientForTesting(null);
    await ApiService().clearToken();
    dotenv.clean();
  });

  Future<void> waitFor(WidgetTester tester, bool Function() ready) async {
    for (var i = 0; i < 100 && !ready(); i++) {
      await tester.pump(const Duration(milliseconds: 30));
    }
    expect(ready(), isTrue);
  }

  Future<void> pumpReaderShell(
    WidgetTester tester, {
    String? initialPanelUid,
  }) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ReadingScreen(
                        seriesId: 1,
                        episodeId: 2,
                        initialPanelUid: initialPanelUid,
                      ),
                    ),
                  ),
                  child: const Text('Buka Reader'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka Reader'));
  }

  Future<void> openReader(WidgetTester tester) async {
    await pumpReaderShell(tester);
    await waitFor(
      tester,
      () =>
          requestsDone >= 2 &&
          find.text('Narasi pembuka').evaluate().isNotEmpty,
    );
  }

  testWidgets('on-screen back leaves immediately without a modal', (
    tester,
  ) async {
    await openReader(tester);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pumpAndSettle();

    expect(find.text('Keluar dari bacaan?'), findsNothing);
    expect(find.text('Narasi pembuka'), findsNothing);
    expect(find.text('Buka Reader'), findsOneWidget);
  });

  testWidgets(
    'panel deep link opens its target on a fresh device without saved progress',
    (tester) async {
      responseData = {
        'locked': false,
        'is_own_episode': false,
        'episode': {'id': 2, 'title': 'Episode Uji'},
        'au_type': 'classic',
        'pages': <dynamic>[
          {'id': 1, 'page_number': 1, 'panel_uid': 'pan-1', 'image_path': ''},
          {'id': 2, 'page_number': 2, 'panel_uid': 'pan-2', 'image_path': ''},
          {'id': 3, 'page_number': 3, 'panel_uid': 'pan-3', 'image_path': ''},
        ],
        'au_script': <String, dynamic>{},
      };

      ApiService.setClientForTesting(
        MockClient((request) async {
          requestsDone++;
          final payload = request.method == 'GET'
              ? responseData
              : <String, dynamic>{'success': true, 'data': <String, dynamic>{}};
          return http.Response(
            jsonEncode({'success': true, 'data': payload}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      // SharedPreferences is empty in setUp, and the server fixture has no
      // `au_state`, so the panel UID must be the sole starting-position source.
      await pumpReaderShell(tester, initialPanelUid: 'pan-2');
      await waitFor(
        tester,
        () => find.text('Page 2 of 3').evaluate().isNotEmpty,
      );

      expect(find.text('Page 2 of 3'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
      await tester.pumpAndSettle();
    },
  );

  testWidgets('back saves classic position before leaving', (tester) async {
    await openReader(tester);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    final keys = prefs
        .getKeys()
        .where((k) => k.startsWith('au_classic_state_'))
        .toList();
    expect(
      keys,
      isNotEmpty,
      reason:
          'posisi baca harus disimpan supaya pembaca tidak kehilangan tempat',
    );
  });

  testWidgets('device back route leaves without a modal', (tester) async {
    await openReader(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Keluar dari bacaan?'), findsNothing);
    expect(find.text('Buka Reader'), findsOneWidget);
  });

  testWidgets('reopening keeps the saved position', (tester) async {
    await openReader(tester);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    final key = prefs.getKeys().firstWhere(
      (k) => k.startsWith('au_classic_state_'),
    );
    final saved =
        jsonDecode(prefs.getString(key) ?? '{}') as Map<String, dynamic>;
    saved['scroll_offset'] = 420.0;
    await prefs.setString(key, jsonEncode(saved));

    await tester.tap(find.text('Buka Reader'));
    await waitFor(
      tester,
      () => find.text('Narasi pembuka').evaluate().isNotEmpty,
    );

    // Tidak ada modal, dan state tersimpan tetap utuh setelah dibuka lagi.
    expect(find.text('Keluar dari bacaan?'), findsNothing);
    final after = await SharedPreferences.getInstance();
    final reloaded =
        jsonDecode(after.getString(key) ?? '{}') as Map<String, dynamic>;
    expect(reloaded['scroll_offset'], 420.0);
  });

  testWidgets('own-episode paywall back leaves without a modal', (
    tester,
  ) async {
    responseData = {
      'locked': true,
      'is_own_episode': true,
      'episode': {'id': 2, 'title': 'Episode Premium', 'coin_price': 10},
      'au_type': 'classic',
      'pages': <dynamic>[],
      'au_script': <String, dynamic>{},
    };
    await pumpReaderShell(tester);
    await waitFor(
      tester,
      () =>
          requestsDone >= 2 &&
          find.text('Your Premium Episode').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Keluar dari bacaan?'), findsNothing);
    expect(find.text('Buka Reader'), findsOneWidget);
  });

  testWidgets('end-page back to series leaves without a modal', (tester) async {
    await pumpReaderShell(tester);
    await waitFor(
      tester,
      () =>
          requestsDone >= 2 &&
          find.text('Episode Complete').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('Back to Series'));
    await tester.pumpAndSettle();

    expect(find.text('Keluar dari bacaan?'), findsNothing);
    expect(find.text('Buka Reader'), findsOneWidget);
  });
}
