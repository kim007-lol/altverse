import 'dart:convert';
import 'dart:io';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/reader/screens/reading_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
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
  late HttpServer server;
  late Map<String, dynamic> responseData;
  int requestsDone = 0;

  setUp(() async {
    HttpOverrides.global = null;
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
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    dotenv.testLoad(
      fileInput: 'API_BASE_URL=http://127.0.0.1:${server.port}/api/v1',
    );
    await ApiService().clearToken();
    server.listen((req) async {
      await utf8.decoder.bind(req).join();
      req.response.persistentConnection = false;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode({'success': true, 'data': responseData}));
      await req.response.close();
      requestsDone++;
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await ApiService().clearToken();
    dotenv.clean();
  });

  Future<void> waitFor(WidgetTester tester, bool Function() ready) async {
    for (var i = 0; i < 100 && !ready(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 30));
    }
    expect(ready(), isTrue);
  }

  Future<void> pumpReaderShell(WidgetTester tester) async {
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
                      builder: (_) =>
                          const ReadingScreen(seriesId: 1, episodeId: 2),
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

  testWidgets('back saves classic position before leaving', (tester) async {
    await openReader(tester);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    final keys = prefs
        .getKeys()
        .where((k) => k.startsWith('au_classic_state_'))
        .toList();
    expect(keys, isNotEmpty,
        reason: 'posisi baca harus disimpan supaya pembaca tidak kehilangan tempat');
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
    final key = prefs
        .getKeys()
        .firstWhere((k) => k.startsWith('au_classic_state_'));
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
          find.text('Episode Premium Kamu').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('Kembali'));
    await tester.pumpAndSettle();

    expect(find.text('Keluar dari bacaan?'), findsNothing);
    expect(find.text('Buka Reader'), findsOneWidget);
  });

  testWidgets('end-page back to series leaves without a modal', (
    tester,
  ) async {
    await pumpReaderShell(tester);
    await waitFor(
      tester,
      () =>
          requestsDone >= 2 &&
          find.text('Episode Selesai').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('Kembali ke Seri'));
    await tester.pumpAndSettle();

    expect(find.text('Keluar dari bacaan?'), findsNothing);
    expect(find.text('Buka Reader'), findsOneWidget);
  });
}