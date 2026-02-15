import 'dart:async';
import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/services/google_auth_client.dart';
import 'package:au_reader/features/shared/screens/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'helpers/test_locale.dart';

class _AuthApi implements AuthApi {
  _AuthApi({this.googleEnabled = false});
  final bool googleEnabled;
  int googlePosts = 0;
  @override
  void connectRealtime() {}

  @override
  Future<ApiResponse> get(
    String endpoint, {
    Map<String, dynamic>? queryParams,
  }) async => ApiResponse(
    success: true,
    message: 'OK',
    data: {
      'data': {'enabled': googleEnabled},
    },
  );

  @override
  Future<ApiResponse> put(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async => ApiResponse(success: true, message: 'OK');

  @override
  Future<ApiResponse> post(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async {
    if (endpoint == 'auth/google') googlePosts++;
    return ApiResponse(
      success: true,
      message: 'OK',
      data: {
        'data': {
          'access_token': 'fixture-access',
          'refresh_token': 'fixture-refresh',
          'user': {'id': 9, 'role': 'reader', 'name': 'QC'},
        },
      },
    );
  }
}

class _DelayedGoogle implements GoogleAuthClient {
  final result = Completer<String?>();
  @override
  bool get isConfigured => true;
  @override
  Future<String?> requestIdToken() => result.future;
}

class _SlowClearingAuth extends AuthProvider {
  _SlowClearingAuth() : super(http: _AuthApi());

  @override
  Future<String?> deleteAccount({
    required Map<String, dynamic> confirmation,
  }) async {
    final error = await super.deleteAccount(confirmation: confirmation);
    // Reproduce device keychain/session cleanup completing during the auth
    // redirect transition, while the old dialog's context is still mounted.
    if (error == null) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return error;
  }
}

void main() {
  setUp(() {
    setIndonesianTestPreferences();
    dotenv.testLoad(
      fileInput: 'API_BASE_URL=https://delete.fixture.test/api/v1',
    );
  });
  tearDown(() async {
    ApiService.setClientForTesting(null);
    ApiService.onForceLogout = null;
    await ApiService().clearToken();
    ApiService.setLanguageCode('en');
    dotenv.clean();
  });

  for (final passwordRequired in [true, false]) {
    for (final imperative in [false, true]) {
      testWidgets(
        'account deletion confirms ${passwordRequired ? 'password' : 'HAPUS'} from ${imperative ? 'pushed' : 'routed'} settings, then shows login',
        (tester) async {
          final auth = _SlowClearingAuth();
          await auth.login(email: 'qc@example.test', password: 'fixture');
          var deletions = 0;
          ApiService.setClientForTesting(
            MockClient((request) async {
              if (request.url.path.endsWith('/notifications/preferences')) {
                return http.Response('{"data":{}}', 200);
              }
              if (request.method == 'GET') {
                return http.Response(
                  jsonEncode({
                    'data': {
                      'password_required': passwordRequired,
                      'google_reauth_required': false,
                    },
                  }),
                  200,
                );
              }
              expect(request.method, 'DELETE');
              expect(request.url.path, '/api/v1/auth/account');
              expect(
                jsonDecode(request.body),
                passwordRequired
                    ? {'password': 'rahasia'}
                    : {'confirmation': 'HAPUS'},
              );
              deletions++;
              return http.Response('{"data":{}}', 200);
            }),
          );
          final router = GoRouter(
            initialLocation: imperative ? '/home' : '/settings',
            refreshListenable: auth,
            redirect: (_, state) =>
                !auth.isLoggedIn && state.matchedLocation != '/login'
                ? '/login'
                : null,
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, _) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    ),
                    child: const Text('Open settings QC'),
                  ),
                ),
              ),
              GoRoute(
                path: '/settings',
                builder: (_, _) => const SettingsScreen(),
              ),
              GoRoute(
                path: '/login',
                builder: (_, _) =>
                    const Scaffold(body: Text('Halaman login QC')),
              ),
            ],
          );
          addTearDown(() {
            router.dispose();
            auth.dispose();
          });
          await tester.pumpWidget(
            ChangeNotifierProvider<AuthProvider>.value(
              value: auth,
              child: MaterialApp.router(
                locale: indonesianTestLocale,
                supportedLocales: testSupportedLocales,
                localizationsDelegates: testLocalizationsDelegates,
                routerConfig: router,
              ),
            ),
          );
          await tester.pumpAndSettle();
          if (imperative) {
            await tester.tap(find.text('Open settings QC'));
            await tester.pumpAndSettle();
          }
          final tile = find.text('Hapus Akun & Data');
          await tester.scrollUntilVisible(
            tile,
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.tap(tile);
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsOneWidget);
          final submit = find.widgetWithText(FilledButton, 'Hapus akun');
          expect(tester.widget<FilledButton>(submit).onPressed, isNull);
          await tester.enterText(
            find.byType(TextField),
            passwordRequired ? 'rahasia' : 'HAPUS',
          );
          await tester.pump();
          await tester.tap(submit);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 75));
          await tester.pumpAndSettle();
          expect(deletions, 1);
          expect(find.text('Halaman login QC'), findsOneWidget);
          expect(router.canPop(), isFalse);
          expect(tester.takeException(), isNull);
          expect(auth.isLoggedIn, isFalse);
          expect(
            await const FlutterSecureStorage().read(key: 'auth_token'),
            isNull,
          );
          expect(
            await const FlutterSecureStorage().read(key: 'refresh_token'),
            isNull,
          );
          expect(
            await const FlutterSecureStorage().read(key: 'auth_user'),
            isNull,
          );
        },
      );
    }
  }

  testWidgets(
    'failed deletion stays on the dialog and a successful retry shows login',
    (tester) async {
      final auth = _SlowClearingAuth();
      await auth.login(email: 'owned@example.test', password: 'fixture');
      var attempts = 0;
      ApiService.setClientForTesting(
        MockClient((request) async {
          if (request.url.path.endsWith('/notifications/preferences')) {
            return http.Response('{"data":{}}', 200);
          }
          if (request.method == 'GET') {
            return http.Response(
              '{"data":{"password_required":true,"google_reauth_required":false}}',
              200,
            );
          }
          attempts++;
          return attempts == 1
              ? http.Response(
                  '{"success":false,"message":"Konfirmasi belum sesuai."}',
                  400,
                )
              : http.Response('{"data":{}}', 200);
        }),
      );
      final router = GoRouter(
        initialLocation: '/settings',
        refreshListenable: auth,
        redirect: (_, state) =>
            !auth.isLoggedIn && state.matchedLocation != '/login'
            ? '/login'
            : null,
        routes: [
          GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
          GoRoute(
            path: '/login',
            builder: (_, _) => const Scaffold(body: Text('Halaman login QC')),
          ),
        ],
      );
      addTearDown(() {
        router.dispose();
        auth.dispose();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp.router(
            locale: indonesianTestLocale,
            supportedLocales: testSupportedLocales,
            localizationsDelegates: testLocalizationsDelegates,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Hapus Akun & Data'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Hapus Akun & Data'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'fixture');
      await tester.pump();
      final submit = find.widgetWithText(FilledButton, 'Hapus akun');
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(auth.isLoggedIn, isTrue);
      expect(attempts, 1);
      expect(find.text('Konfirmasi belum sesuai.'), findsOneWidget);
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      await tester.tap(submit);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.text('Halaman login QC'), findsOneWidget);
      expect(router.canPop(), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'duplicate deletion is blocked and late Google selection cannot restore the deleted session',
    () async {
      final api = _AuthApi(googleEnabled: true), google = _DelayedGoogle();
      final auth = AuthProvider(http: api, googleAuthClient: google);
      addTearDown(auth.dispose);
      await auth.login(email: 'owned@example.test', password: 'fixture');
      await auth.refreshGoogleAuthConfig();
      final signingIn = auth.googleSignIn(signup: false);
      final response = Completer<http.Response>();
      var calls = 0;
      ApiService.setClientForTesting(
        MockClient((request) async {
          calls++;
          return response.future;
        }),
      );
      final deleting = auth.deleteAccount(
        confirmation: {'password': 'fixture'},
      );
      expect(
        await auth.deleteAccount(confirmation: {'password': 'fixture'}),
        contains('sedang diproses'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(calls, 1);
      response.complete(http.Response('{"data":{}}', 200));
      expect(await deleting, isNull);
      google.result.complete('late-owned-google-token');
      expect(await signingIn, isFalse);
      expect(api.googlePosts, 0);
      expect(auth.isLoggedIn, isFalse);
      expect(auth.isLoading, isFalse);
      expect(ApiService().token, isNull);
    },
  );

  test(
    'late delete response after logout does not clear a new login',
    () async {
      final auth = AuthProvider(http: _AuthApi());
      addTearDown(auth.dispose);
      await auth.login(email: 'owned@example.test', password: 'fixture');
      final response = Completer<http.Response>();
      ApiService.setClientForTesting(MockClient((_) => response.future));
      final deleting = auth.deleteAccount(
        confirmation: {'password': 'fixture'},
      );
      await auth.logout();
      expect(auth.isLoggedIn, isFalse);
      expect(
        await auth.login(email: 'owned@example.test', password: 'fixture'),
        isTrue,
      );
      response.complete(http.Response('{"data":{}}', 200));
      expect(await deleting, contains('Sesi sudah berubah'));
      expect(auth.isLoggedIn, isTrue);
      expect(auth.token, 'fixture-access');
    },
  );
}
