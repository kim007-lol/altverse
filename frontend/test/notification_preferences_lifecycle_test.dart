import 'dart:async';
import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/shared/screens/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AuthApi implements AuthApi {
  int userId = 1;

  @override
  Future<ApiResponse> get(
    String endpoint, {
    Map<String, dynamic>? queryParams,
  }) async => ApiResponse(
    success: true,
    statusCode: 200,
    message: 'ok',
    data: {'enabled': false},
  );

  @override
  Future<ApiResponse> post(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async => ApiResponse(
    success: true,
    statusCode: 200,
    message: 'ok',
    data: {
      'access_token': 'fixture-account-$userId',
      'user': {'id': userId, 'role': 'reader', 'name': 'Reader $userId'},
    },
  );

  @override
  Future<ApiResponse> put(String endpoint, {Map<String, dynamic>? body}) =>
      get(endpoint);

  @override
  void connectRealtime() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'pref_push_notifications': true,
      'pref_mission_alerts': true,
    });
    dotenv.testLoad(
      fileInput: 'API_BASE_URL=https://preferences-fixture.test/api/v1',
    );
  });

  tearDown(() {
    ApiService.setClientForTesting(null);
    dotenv.clean();
  });

  Future<void> mount(
    WidgetTester tester,
    AuthProvider auth,
    Widget page,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(home: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final entry in {
    'Push Notifications': 'pref_push_notifications',
    'Mission Alerts': 'pref_mission_alerts',
  }.entries) {
    testWidgets('${entry.key} confirms local save after leaving Settings', (
      tester,
    ) async {
      final pendingSave = Completer<http.Response>();
      var writes = 0;
      ApiService.setClientForTesting(
        MockClient((request) async {
          if (request.method == 'PUT') {
            writes++;
            return pendingSave.future;
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'mission_complete': true, 'new_comment': true},
            }),
            200,
          );
        }),
      );
      final auth = AuthProvider(http: _AuthApi());
      addTearDown(auth.dispose);
      await auth.login(email: 'fixture@example.test', password: 'fixture-only');
      await mount(tester, auth, const SettingsScreen());
      final tile = find.ancestor(
        of: find.text(entry.key),
        matching: find.byType(ListTile),
      );
      await tester.ensureVisible(tile);
      await tester.tap(
        find.descendant(of: tile, matching: find.byType(Switch)),
      );
      await tester.pump();
      expect(writes, 1);
      await mount(tester, auth, const Scaffold(body: Text('Previous page')));
      pendingSave.complete(http.Response('{"success":true,"data":null}', 200));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(entry.value), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'A stale Settings save cannot overwrite a replacement account preference',
    (tester) async {
      final pendingSave = Completer<http.Response>();
      ApiService.setClientForTesting(
        MockClient((request) async {
          if (request.method == 'PUT') return pendingSave.future;
          return http.Response(
            '{"success":true,"data":{"new_comment":true}}',
            200,
          );
        }),
      );
      final api = _AuthApi();
      final auth = AuthProvider(http: api);
      addTearDown(auth.dispose);
      await auth.login(email: 'one@example.test', password: 'fixture-only');
      await mount(tester, auth, const SettingsScreen());
      final tile = find.ancestor(
        of: find.text('Push Notifications'),
        matching: find.byType(ListTile),
      );
      await tester.ensureVisible(tile);
      await tester.tap(
        find.descendant(of: tile, matching: find.byType(Switch)),
      );
      await tester.pump();
      await mount(tester, auth, const SizedBox());
      api.userId = 2;
      await auth.login(email: 'two@example.test', password: 'fixture-only');
      pendingSave.complete(http.Response('{"success":true,"data":null}', 200));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('pref_push_notifications'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
