import 'dart:async';

import 'package:au_reader/core/constants/api_endpoints.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/services/google_auth_client.dart';
import 'package:au_reader/features/auth/screens/login_screen.dart';
import 'package:au_reader/features/auth/screens/register_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'helpers/test_locale.dart';

ApiResponse _session({bool newAccount = false}) => ApiResponse(
  success: true,
  message: 'OK',
  data: {
    'data': {
      'access_token': 'owned-test-access',
      'refresh_token': 'owned-test-refresh',
      'new_account': newAccount,
      'user': {'id': 71, 'name': 'Owned QA', 'role': 'reader'},
    },
  },
);

class _Google implements GoogleAuthClient {
  _Google({this.token = 'owned-google-token'});
  final String? token;
  int requests = 0;
  @override
  bool get isConfigured => true;
  @override
  Future<String?> requestIdToken() async {
    requests++;
    return token;
  }
}

class _Api implements AuthApi {
  final posts = <({String endpoint, Map<String, dynamic>? body})>[];
  Future<ApiResponse> Function()? google;
  @override
  Future<ApiResponse> get(
    String endpoint, {
    Map<String, dynamic>? queryParams,
  }) async => ApiResponse(
    success: true,
    message: 'OK',
    data: {
      'data': {
        'enabled': true,
        'client_id': 'owned.apps.googleusercontent.com',
      },
    },
  );
  @override
  Future<ApiResponse> post(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async {
    posts.add((endpoint: endpoint, body: body));
    return endpoint == ApiEndpoints.googleSignIn
        ? (google?.call() ?? Future.value(_session()))
        : _session();
  }

  @override
  Future<ApiResponse> put(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async => _session();
  @override
  void connectRealtime() {}
}

Future<void> _mount(
  WidgetTester tester,
  AuthProvider auth,
  String location, {
  bool dark = false,
}) async {
  tester.view.physicalSize = const Size(430, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final router = GoRouter(
    initialLocation: location,
    refreshListenable: auth,
    redirect: (_, state) =>
        auth.isLoggedIn &&
            ['/login', '/register'].contains(state.matchedLocation)
        ? auth.lastGoogleNewAccount
              ? '/role-choice'
              : '/home'
        : null,
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: Text('Owned home')),
      ),
      GoRoute(
        path: '/role-choice',
        builder: (_, _) => const Scaffold(body: Text('Owned role onboarding')),
      ),
    ],
  );
  addTearDown(() {
    router.dispose();
    auth.dispose();
  });
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: auth,
      child: MaterialApp.router(
        locale: indonesianTestLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,
        theme: dark ? ThemeData.dark() : ThemeData.light(),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump();
}

Finder _consent(int step) => find.descendant(
  of: find.byKey(ValueKey('registration-consent-step-$step')),
  matching: find.byType(Checkbox),
);

void main() {
  setUp(() async {
    setIndonesianTestPreferences();
    FlutterSecureStorage.setMockInitialValues({});
    await ApiService().clearToken();
  });
  tearDown(() async {
    ApiService.onForceLogout = null;
    await ApiService().clearToken();
    ApiService.setLanguageCode('en');
  });

  testWidgets('Google login navigates after persisting the verified session', (
    tester,
  ) async {
    final api = _Api(), google = _Google();
    final auth = AuthProvider(http: api, googleAuthClient: google);
    await _mount(tester, auth, '/login');
    await _tap(
      tester,
      find.widgetWithText(OutlinedButton, 'Lanjutkan dengan Google'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Owned home'), findsOneWidget);
    expect(api.posts.single.body, {
      'id_token': 'owned-google-token',
      'signup': false,
    });
    expect(
      await const FlutterSecureStorage().read(key: 'auth_token'),
      'owned-test-access',
    );
    expect(auth.isLoading, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'cancelled Google selection gives visible feedback and enables retry',
    (tester) async {
      final api = _Api(), google = _Google(token: null);
      final auth = AuthProvider(http: api, googleAuthClient: google);
      await _mount(tester, auth, '/login');
      await _tap(
        tester,
        find.widgetWithText(OutlinedButton, 'Lanjutkan dengan Google'),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Login Google belum diselesaikan'),
        findsOneWidget,
      );
      expect(auth.isLoading, isFalse);
      expect(api.posts, isEmpty);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Lanjutkan dengan Google'),
            )
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets(
    'Google registration requires visible consent and routes new accounts to onboarding',
    (tester) async {
      final api = _Api()..google = () async => _session(newAccount: true);
      final google = _Google();
      final auth = AuthProvider(http: api, googleAuthClient: google);
      await _mount(tester, auth, '/register', dark: true);
      final button = find.widgetWithText(
        OutlinedButton,
        'Lanjutkan dengan Google',
      );
      await _tap(tester, button);
      await tester.pumpAndSettle();
      expect(find.textContaining('Centang persetujuan usia'), findsWidgets);
      expect(google.requests, 0);
      expect(api.posts, isEmpty);
      await _tap(tester, _consent(0));
      expect(tester.widget<Checkbox>(_consent(0)).value, isTrue);
      await _tap(tester, button);
      await tester.pumpAndSettle();
      expect(find.text('Owned role onboarding'), findsOneWidget);
      expect(api.posts.single.body, {
        'id_token': 'owned-google-token',
        'signup': true,
        'tos_accepted': true,
        'age_confirmed': true,
      });
      expect(auth.lastGoogleNewAccount, isTrue);
    },
  );

  testWidgets(
    'password registration keeps mandatory consent visible and enforced on the final step',
    (tester) async {
      final api = _Api();
      final auth = AuthProvider(http: api, googleAuthClient: _Google());
      await _mount(tester, auth, '/register');
      final fields = find.byType(TextFormField);
      final values = [
        'Owned QA',
        'owned_qa',
        'owned@example.test',
        'password123',
        'password123',
      ];
      for (var index = 0; index < values.length; index++) {
        await tester.enterText(fields.at(index), values[index]);
      }
      await _tap(tester, _consent(0));
      await _tap(tester, find.widgetWithText(ElevatedButton, 'Lanjutkan'));
      await tester.pumpAndSettle();
      await _tap(tester, _consent(1));
      expect(tester.widget<Checkbox>(_consent(1)).value, isFalse);
      await _tap(tester, find.widgetWithText(ElevatedButton, 'Buat Akun'));
      await tester.pumpAndSettle();
      expect(api.posts, isEmpty);
      expect(find.textContaining('Centang persetujuan usia'), findsWidgets);
      await _tap(tester, _consent(1));
      await _tap(tester, find.widgetWithText(ElevatedButton, 'Buat Akun'));
      await tester.pumpAndSettle();
      expect(find.text('Owned home'), findsOneWidget);
      expect(api.posts.single.body?['tos_accepted'], isTrue);
      expect(api.posts.single.body?['age_confirmed'], isTrue);
    },
  );

  testWidgets(
    'Google verification timeout releases loading and ignores a late response',
    (tester) async {
      final pending = Completer<ApiResponse>();
      final api = _Api()..google = () => pending.future;
      final auth = AuthProvider(
        http: api,
        googleAuthClient: _Google(),
        authRequestTimeout: const Duration(milliseconds: 50),
      );
      await _mount(tester, auth, '/login');
      await _tap(
        tester,
        find.widgetWithText(OutlinedButton, 'Lanjutkan dengan Google'),
      );
      expect(find.text('Memverifikasi akun Google...'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 75));
      await tester.pumpAndSettle();
      expect(auth.isLoading, isFalse);
      expect(auth.isLoggedIn, isFalse);
      expect(find.textContaining('Login Google belum selesai'), findsOneWidget);
      pending.complete(_session());
      await tester.pump();
      expect(auth.isLoggedIn, isFalse);
      expect(api.posts, hasLength(1));
    },
  );
}
