import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:au_reader/core/routing/app_router.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/auth/screens/login_screen.dart';
import 'package:au_reader/features/shared/providers/notification_provider.dart';
import 'package:au_reader/features/shared/widgets/guest_auth_prompt.dart';

class _NoopAuthApi implements AuthApi {
  @override
  void connectRealtime() {}

  @override
  Future<ApiResponse> get(String endpoint, {Map<String, dynamic>? queryParams}) async {
    return ApiResponse(success: true, message: '', data: {'enabled': false}, statusCode: 200);
  }

  @override
  Future<ApiResponse> post(String endpoint, {Map<String, dynamic>? body}) async {
    return ApiResponse(success: false, message: 'offline', statusCode: 503);
  }

  @override
  Future<ApiResponse> put(String endpoint, {Map<String, dynamic>? body}) async {
    return ApiResponse(success: false, message: 'offline', statusCode: 503);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppRouter.resetForTest();
  });

  tearDown(() {
    AppRouter.resetForTest();
  });

  test('AuthProvider enters and exits guest mode cleanly', () {
    final auth = AuthProvider(http: _NoopAuthApi());
    expect(auth.isLoggedIn, isFalse);
    expect(auth.isGuestMode, isFalse);

    auth.enterGuestMode();
    expect(auth.isGuestMode, isTrue);
    expect(auth.isLoggedIn, isFalse);

    auth.exitGuestMode();
    expect(auth.isGuestMode, isFalse);
  });

  testWidgets('LoginScreen Try without signing in enters guest mode and goes to /home', (tester) async {
    final auth = AuthProvider(http: _NoopAuthApi());
    String? navigatedTo;

    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(
          path: '/login',
          builder: (_, _) => const LoginScreen(),
        ),
        GoRoute(
          path: '/home',
          builder: (_, _) {
            navigatedTo = '/home';
            return const Scaffold(body: Text('GUEST_HOME_REACHED'));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Try without signing in'), findsOneWidget);
    await tester.tap(find.text('Try without signing in'));
    await tester.pumpAndSettle();

    expect(auth.isGuestMode, isTrue);
    expect(navigatedTo, '/home');
    expect(find.text('GUEST_HOME_REACHED'), findsOneWidget);
  });

  testWidgets('AppRouter allows /home in guest mode and blocks /author-home and /notifications', (tester) async {
    final auth = AuthProvider(http: _NoopAuthApi());
    final router = AppRouter.routerFor(auth);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump(const Duration(seconds: 3));

    // Without guest mode, /home redirects to /login.
    router.go('/home');
    await tester.pump();
    expect(router.routeInformationProvider.value.uri.path, '/login');

    // Enter guest mode: /home is allowed.
    auth.enterGuestMode();
    router.go('/home');
    await tester.pump();
    expect(router.routeInformationProvider.value.uri.path, '/home');

    // Author and notifications remain guarded even in guest mode.
    router.go('/author-home');
    await tester.pump();
    expect(router.routeInformationProvider.value.uri.path, '/login');

    router.go('/notifications');
    await tester.pump();
    expect(router.routeInformationProvider.value.uri.path, '/login');
  });

  testWidgets('requireAuthForAction prompts guest with bilingual sheet and returns false', (tester) async {
    final auth = AuthProvider(http: _NoopAuthApi())..enterGuestMode();
    bool? allowed;

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: Consumer<AuthProvider>(
          builder: (_, a, _) => MaterialApp(
            locale: a.locale,
            supportedLocales: const [Locale('en'), Locale('id')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    allowed = requireAuthForAction(
                      context,
                      actionEn: 'like this series',
                      actionId: 'menyukai seri ini',
                    );
                  },
                  child: const Text('Like'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Like'));
    await tester.pumpAndSettle();

    expect(allowed, isFalse);
    expect(find.text('Sign in required'), findsOneWidget);
    expect(find.textContaining('like this series'), findsOneWidget);
    expect(find.text('Continue browsing as guest'), findsOneWidget);

    // Dismiss sheet and switch language to ID to confirm live bilingual support.
    await tester.tap(find.text('Continue browsing as guest'));
    await tester.pumpAndSettle();

    await auth.setLanguage('id', syncServer: false);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Like'));
    await tester.pumpAndSettle();

    expect(find.text('Perlu masuk akun'), findsOneWidget);
    expect(find.textContaining('menyukai seri ini'), findsOneWidget);
  });

  testWidgets('GuestGateView renders EN default and switches to ID live', (tester) async {
    final auth = AuthProvider(http: _NoopAuthApi())..enterGuestMode();

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: const MaterialApp(
          home: GuestGateView(
            icon: Icons.person_outline_rounded,
            titleEn: 'Browsing as Guest',
            titleId: 'Menjelajah sebagai Tamu',
            subtitleEn: 'Read stories freely.',
            subtitleId: 'Baca cerita secara bebas.',
            showGuestSettings: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Browsing as Guest'), findsOneWidget);
    expect(find.text('Appearance & Theme'), findsOneWidget);

    await auth.setLanguage('id', syncServer: false);
    await tester.pumpAndSettle();

    expect(find.text('Menjelajah sebagai Tamu'), findsOneWidget);
    expect(find.text('Tampilan & Tema'), findsOneWidget);
  });
}
