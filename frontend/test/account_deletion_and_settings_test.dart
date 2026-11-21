import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/shared/screens/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AuthApi implements AuthApi {
  @override
  void connectRealtime() {}

  @override
  Future<ApiResponse> get(String endpoint, {Map<String, dynamic>? queryParams}) async =>
      ApiResponse(success: true, message: 'OK', data: {'data': {'enabled': false}});

  @override
  Future<ApiResponse> put(String endpoint, {Map<String, dynamic>? body}) async =>
      ApiResponse(success: true, message: 'OK');

  @override
  Future<ApiResponse> post(String endpoint, {Map<String, dynamic>? body}) async {
    return ApiResponse(success: true, message: 'OK', data: {'data': {
      'access_token': 'fixture-access',
      'refresh_token': 'fixture-refresh',
      'user': {'id': 9, 'role': 'reader', 'name': 'QC'},
    }});
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://delete.fixture.test/api/v1');
  });
  tearDown(() async {
    ApiService.setClientForTesting(null);
    ApiService.onForceLogout = null;
    await ApiService().clearToken();
    dotenv.clean();
  });

  for (final passwordRequired in [true, false]) {
    testWidgets('account deletion confirms ${passwordRequired ? 'password' : 'HAPUS'}, then clears session', (tester) async {
      final auth = AuthProvider(http: _AuthApi());
      await auth.login(email: 'qc@example.test', password: 'fixture');
      var deletions = 0;
      ApiService.setClientForTesting(MockClient((request) async {
        if (request.url.path.endsWith('/notifications/preferences')) {
          return http.Response('{"data":{}}', 200);
        }
        if (request.method == 'GET') {
          return http.Response(jsonEncode({'data': {
            'password_required': passwordRequired,
            'google_reauth_required': false,
          }}), 200);
        }
        expect(request.method, 'DELETE');
        expect(request.url.path, '/api/v1/auth/account');
        expect(jsonDecode(request.body), passwordRequired ? {'password': 'rahasia'} : {'confirmation': 'HAPUS'});
        deletions++;
        return http.Response('{"data":{}}', 200);
      }));
      final router = GoRouter(initialLocation: '/settings', routes: [
        GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
        GoRoute(path: '/login', builder: (_, _) => const Scaffold(body: Text('Halaman login QC'))),
      ]);
      addTearDown(() { router.dispose(); auth.dispose(); });
      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: auth,
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pumpAndSettle();
      final tile = find.text('Hapus Akun & Data');
      await tester.scrollUntilVisible(tile, 250, scrollable: find.byType(Scrollable).first);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      final submit = find.widgetWithText(FilledButton, 'Hapus akun');
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tester.enterText(find.byType(TextField), passwordRequired ? 'rahasia' : 'HAPUS');
      await tester.pump();
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(deletions, 1);
      expect(find.text('Halaman login QC'), findsOneWidget);
      expect(auth.isLoggedIn, isFalse);
      expect(await const FlutterSecureStorage().read(key: 'auth_token'), isNull);
      expect(await const FlutterSecureStorage().read(key: 'refresh_token'), isNull);
      expect(await const FlutterSecureStorage().read(key: 'auth_user'), isNull);
    });
  }
}
