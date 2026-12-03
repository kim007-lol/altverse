import 'helpers/test_locale.dart';
import 'dart:convert';
import 'dart:io';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/features/author/screens/episode_management_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    HttpOverrides.global = null;
    setIndonesianTestPreferences();
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  late HttpServer server;
  var created = false;
  var detailRead = false;
  var paginated = false;
  var metadataFails = false;
  var createInvalid = false;
  var version = 1;
  Map<String, dynamic>? saved;
  final newEpisode = {
    'id': 31,
    'title': 'New draft',
    'episode_number': 2.5,
    'status': 'draft',
    'pages_count': 0,
  };
  final oldEpisode = {
    'id': 50,
    'title': 'Old published',
    'episode_number': 100,
    'status': 'published',
    'pages_count': 1,
  };
  setUp(() async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({'pref_language_code': 'id', });
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    dotenv.testLoad(
      fileInput: 'API_BASE_URL=http://127.0.0.1:${server.port}/api/v1',
    );
    await ApiService().clearToken();
    created = false;
    detailRead = false;
    saved = null;
    paginated = false;
    metadataFails = false;
    createInvalid = false;
    version = 1;
    server.listen((req) async {
      final body = await utf8.decoder.bind(req).join();
      final path = req.uri.path;
      dynamic data = {};
      if (path.endsWith('/author/series/7/episodes')) {
        if (req.method == 'POST') {
          created = true;
          data = createInvalid ? <String, dynamic>{} : newEpisode;
        } else {
          data = req.uri.queryParameters['page'] == '2'
              ? [oldEpisode]
              : created
              ? [newEpisode, oldEpisode]
              : [
                  {...newEpisode, if (version == 2) 'title': 'Refreshed draft'},
                ];
        }
      } else if (path.endsWith('/author/series/7')) {
        if (metadataFails) req.response.statusCode = 422;
        detailRead = true;
        data = {'id': 7, 'au_type': 'classic', 'status': 'draft'};
      } else if (path.endsWith('/author/series')) {
        data = <dynamic>[];
      } else if (req.method == 'PATCH') {
        saved = jsonDecode(body) as Map<String, dynamic>;
        data = newEpisode;
      }
      req.response.persistentConnection = false;
      req.response.headers.contentType = ContentType.json;
      req.response.write(
        jsonEncode({
          'success': true,
          'data': data,
          'meta': {
            'last_page': paginated && path.endsWith('/episodes') ? 2 : 1,
          },
        }),
      );
      await req.response.close();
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

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(
        locale: indonesianTestLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,
        home: EpisodeManagementScreen(seriesId: 7, seriesTitle: 'Test'),
      ),
    );
    await waitFor(tester, () => find.text('New draft').evaluate().isNotEmpty);
  }

  testWidgets(
    'invalid creation response is reported instead of silently failing',
    (tester) async {
      createInvalid = true;
      await open(tester);
      await tester.tap(find.byTooltip('Tambah Episode'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'New draft');
      await tester.tap(find.text('Tambah Episode').last);
      await waitFor(
        tester,
        () => find
            .text('Respons episode tidak valid. Muat ulang daftar episode.')
            .evaluate()
            .isNotEmpty,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpAndSettle();
    },
  );

  testWidgets('refresh bypasses old episode cache', (tester) async {
    await open(tester);
    version = 2;
    final refresh = tester
        .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
        .show();
    await waitFor(
      tester,
      () => find.text('Refreshed draft').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    await refresh;
  });

  testWidgets('failed metadata can be retried before opening editor', (
    tester,
  ) async {
    metadataFails = true;
    await tester.pumpWidget(
      const MaterialApp(
        locale: indonesianTestLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,
        home: EpisodeManagementScreen(seriesId: 7, seriesTitle: 'Test'),
      ),
    );
    await waitFor(tester, () => find.text('Coba Lagi').evaluate().isNotEmpty);
    metadataFails = false;
    await tester.tap(find.text('Coba Lagi'));
    await waitFor(tester, () => find.text('New draft').evaluate().isNotEmpty);
    await tester.pumpAndSettle();
  });

  testWidgets('episode management includes later API pages', (tester) async {
    paginated = true;
    await open(tester);
    await waitFor(
      tester,
      () => find.text('Old published').evaluate().isNotEmpty,
    );
  });
  testWidgets('metadata is loaded from the owned series detail', (
    tester,
  ) async {
    await open(tester);
    expect(detailRead, isTrue);
    expect(find.text('Ep.2.5'), findsOneWidget);
  });
  testWidgets('settings shows draft and saving title does not publish', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byTooltip('Aksi episode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan episode'));
    await tester.pumpAndSettle();
    expect(find.text('Status: Draf'), findsOneWidget);
    await tester.tap(find.text('Simpan Pengaturan'));
    await waitFor(tester, () => saved != null);
    expect(saved!['status'], isNot('published'));
    await waitFor(
      tester,
      () =>
          find.text('Pengaturan episode disimpan!').evaluate().isNotEmpty &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    await tester.pumpAndSettle();
  });
  testWidgets(
    'creation opens the returned draft instead of last listed episode',
    (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Tambah Episode'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'New draft');
      await tester.tap(find.text('Tambah Episode').last);
      await waitFor(
        tester,
        () => find.text('Pilih Mode Editor AU Classic').evaluate().isNotEmpty,
      );
      // The editor chooser identifies the exact episode selected for editing.
      expect(find.text('Episode: New draft'), findsOneWidget);
    },
  );
}
