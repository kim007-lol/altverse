import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/reader/screens/reading_screen.dart';
import 'package:au_reader/features/reader/widgets/modern_external_webview.dart';
import 'package:au_reader/features/reader/widgets/music_player_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'helpers/fake_external_webview.dart';

class _ReaderAuth extends AuthProvider {
  bool active = true;

  @override
  bool get isLoggedIn => active;
  @override
  Map<String, dynamic>? get user => active ? {'id': 7, 'role': 'reader'} : null;

  void expire() {
    active = false;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeExternalWebViewPlatform platform;
  late Map<String, dynamic> payload;
  late List<http.Request> requests;
  var revoked = false;
  final previousPlatform = WebViewPlatform.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://reader.test/api/v1');
    await ApiService().clearToken();
    platform = FakeExternalWebViewPlatform();
    WebViewPlatform.instance = platform;
    requests = [];
    revoked = false;
    payload = {
      'locked': false,
      'au_type': 'modern',
      'modern_source_type': 'external_link',
      'episode': {'id': 2, 'series_id': 1, 'title': 'Cerita luar'},
      'external_url': 'https://story.pages.dev/episode/#chapter-2',
      'external_read_token': 'scoped-entry-token',
      'music_path': 'music/episode-bgm.mp3',
      'music_title': 'Musik dari kontrak reader',
    };
    ApiService.setClientForTesting(
      MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET' &&
            request.url.path.endsWith('/reader/series/1/episodes/2')) {
          if (revoked) {
            return http.Response(
              jsonEncode({
                'success': false,
                'message': 'Sumber bacaan telah ditarik.',
              }),
              503,
            );
          }
          return http.Response(
            jsonEncode({'success': true, 'data': payload}),
            200,
          );
        }
        if (request.method == 'GET' &&
            request.url.path.endsWith('/reader/series/1/episodes')) {
          return http.Response(jsonEncode({'success': true, 'data': []}), 200);
        }
        if (request.url.path.endsWith('/external-read')) {
          revoked = true;
          return http.Response(
            jsonEncode({
              'success': false,
              'message': 'Sumber bacaan tidak tersedia.',
            }),
            404,
          );
        }
        return http.Response(
          jsonEncode({'success': true, 'data': <String, dynamic>{}}),
          200,
        );
      }),
    );
  });

  tearDown(() async {
    ApiService.setClientForTesting(null);
    await ApiService().clearToken();
    if (previousPlatform != null) WebViewPlatform.instance = previousPlatform;
    dotenv.clean();
  });

  Future<void> pumpUntil(WidgetTester tester, bool Function() ready) async {
    for (var i = 0; i < 100 && !ready(); i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(ready(), isTrue);
  }

  Future<void> openReader(WidgetTester tester, {AuthProvider? auth}) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => auth ?? AuthProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const ReadingScreen(seriesId: 1, episodeId: 2),
                  ),
                ),
                child: const Text('Buka reader uji'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka reader uji'));
    await pumpUntil(
      tester,
      () => requests.any(
        (r) => r.url.path.endsWith('/reader/series/1/episodes/2'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('external paywall creates no WebView and loads no music', (
    tester,
  ) async {
    payload['locked'] = true;
    payload['episode'] = {
      'id': 2,
      'series_id': 1,
      'title': 'Episode premium',
      'coin_price': 10,
    };
    await openReader(tester);
    await pumpUntil(
      tester,
      () => find.text('Episode Terkunci').evaluate().isNotEmpty,
    );
    expect(platform.controllers, isEmpty);
    expect(find.byType(ModernExternalWebView), findsNothing);
    expect(find.byType(MusicPlayerWidget), findsNothing);
    expect(requests.any((r) => r.url.path.endsWith('/external-read')), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'authorized external reader consumes top-level BGM and blanks on back',
    (tester) async {
      await openReader(tester);
      await pumpUntil(tester, () => platform.controllers.isNotEmpty);
      final controller = platform.controllers.single;
      expect(
        controller.requests.single.uri.toString(),
        payload['external_url'],
      );
      final music = tester.widget<MusicPlayerWidget>(
        find.byType(MusicPlayerWidget),
      );
      expect(music.musicTitle, 'Musik dari kontrak reader');
      expect(requests.any((r) => r.url.path.endsWith('/track/view')), isFalse);
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(find.text('Buka reader uji'), findsOneWidget);
      expect(find.byType(MusicPlayerWidget), findsNothing);
      expect(controller.blankLoads, 1);
      expect(controller.scripts.single, contains('m.pause()'));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'qualified-read denial clears source and BGM even when refetch fails',
    (tester) async {
      await openReader(tester);
      await pumpUntil(tester, () => platform.controllers.isNotEmpty);
      final controller = platform.controllers.single;
      final reader = tester.widget<ModernExternalWebView>(
        find.byType(ModernExternalWebView),
      );
      final qualification = reader.onQualifiedRead!();
      await tester.pump();
      await pumpUntil(
        tester,
        () => find.text('Episode belum tersedia').evaluate().isNotEmpty,
      );
      expect(await qualification, isFalse);
      expect(find.byType(ModernExternalWebView), findsNothing);
      expect(find.byType(MusicPlayerWidget), findsNothing);
      expect(controller.blankLoads, 1);
      final entry = requests
          .where((r) => r.url.path.endsWith('/external-read'))
          .single;
      expect(jsonDecode(entry.body), {'token': 'scoped-entry-token'});
      expect(
        requests
            .where((r) => r.url.path.endsWith('/reader/series/1/episodes/2'))
            .length,
        greaterThanOrEqualTo(2),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('session loss immediately discards loaded external access', (
    tester,
  ) async {
    final auth = _ReaderAuth();
    await openReader(tester, auth: auth);
    await pumpUntil(tester, () => platform.controllers.isNotEmpty);
    final controller = platform.controllers.single;
    payload = {
      'locked': true,
      'au_type': 'modern',
      'modern_source_type': 'external_link',
      'episode': {
        'id': 2,
        'series_id': 1,
        'title': 'Episode premium',
        'coin_price': 10,
      },
    };
    auth.expire();
    await tester.pump();
    await pumpUntil(
      tester,
      () => find.text('Episode Terkunci').evaluate().isNotEmpty,
    );
    expect(find.byType(ModernExternalWebView), findsNothing);
    expect(find.byType(MusicPlayerWidget), findsNothing);
    expect(controller.blankLoads, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
