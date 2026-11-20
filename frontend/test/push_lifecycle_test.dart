import 'dart:async';
import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/services/push_token_service.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AuthPush implements AuthPushLifecycle {
  _AuthPush(this.events);
  final List<String> events;
  @override
  void onSessionStarted(int userId) => events.add('push-session-$userId');
  @override
  void onSessionCleared() => events.add('push-cleared');
  @override
  Future<void> beforeLogout() async =>
      events.add('unregister-with-auth-${ApiService().isAuthenticated}');
}

class _AuthTransport implements AuthApi {
  _AuthTransport(this.events);
  final List<String> events;
  int userId = 7;
  bool logoutThrows = false;
  @override
  Future<ApiResponse> get(
    String endpoint, {
    Map<String, dynamic>? queryParams,
  }) async => ApiResponse(
    success: true,
    statusCode: 200,
    message: 'ok',
    data: {'id': 7, 'role': 'reader'},
  );
  @override
  Future<ApiResponse> post(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async {
    if (endpoint == 'auth/logout') {
      events.add('logout-with-auth-${ApiService().isAuthenticated}');
      if (logoutThrows) throw StateError('fixture unavailable');
      return ApiResponse(success: true, statusCode: 200, message: 'ok');
    }
    return ApiResponse(
      success: true,
      statusCode: 200,
      message: 'ok',
      data: {
        'access_token': 'fixture-access-$userId',
        'refresh_token': 'fixture-refresh',
        'user': {'id': userId, 'role': 'reader'},
      },
    );
  }

  @override
  Future<ApiResponse> put(String endpoint, {Map<String, dynamic>? body}) =>
      post(endpoint, body: body);
  @override
  void connectRealtime() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://api.invalid/api/v1');
  });

  tearDown(() => ApiService.setClientForTesting(null));

  test('logout unregisters the actual device token with DELETE', () async {
    final calls = <http.Request>[];
    ApiService.setClientForTesting(
      MockClient((request) async {
        calls.add(request);
        final correct =
            request.method == 'DELETE' &&
            jsonDecode(request.body)['token'] == 'fixture-device-token';
        return http.Response(
          jsonEncode({'success': correct}),
          correct ? 200 : 422,
        );
      }),
    );
    final tokens = PushTokenService(
      tokenProvider: () async => 'fixture-device-token',
    );

    expect(await tokens.unregisterDeviceToken(), isTrue);
    expect(calls.single.method, 'DELETE');
    expect(calls.single.url.path, endsWith('/notifications/device-token'));
    expect(jsonDecode(calls.single.body), {'token': 'fixture-device-token'});
  });

  test(
    'a session ending while FCM is resolving cannot register an old account',
    () async {
      final token = Completer<String?>();
      final calls = <Map<String, dynamic>?>[];
      final tokens = PushTokenService(
        tokenProvider: () => token.future,
        post: (endpoint, {body}) async {
          calls.add(body);
          return ApiResponse(success: true, statusCode: 200, message: 'ok');
        },
      );
      final session = PushSessionCoordinator(tokens: tokens);
      session.onSessionStarted(7);
      final pending = session.retryRegistration();
      session.onSessionCleared();
      token.complete('fixture-old-device-token');
      await pending;
      expect(calls, isEmpty);
    },
  );

  test(
    'token refresh registers only an authenticated session and respects permission',
    () async {
      var permitted = false;
      var registrations = 0;
      final tokens = PushTokenService(
        tokenProvider: () async => 'fixture-refreshed-token',
        post: (endpoint, {body}) async {
          registrations++;
          return ApiResponse(success: true, statusCode: 200, message: 'ok');
        },
      );
      final session = PushSessionCoordinator(
        tokens: tokens,
        requestPermission: () async => permitted,
      );
      await session.retryRegistration();
      expect(registrations, 0);
      session.onSessionStarted(7);
      await session.retryRegistration();
      expect(registrations, 0);
      permitted = true;
      await session.retryRegistration();
      expect(registrations, 1);
      session.onSessionCleared();
      await session.retryRegistration();
      expect(registrations, 1);
    },
  );

  test(
    'logout removes the registered token and revokes local delivery once',
    () async {
      var currentToken = 'fixture-registered-token';
      final deleted = <String>[];
      var revoked = 0;
      final tokens = PushTokenService(
        tokenProvider: () async => currentToken,
        post: (endpoint, {body}) async =>
            ApiResponse(success: true, statusCode: 200, message: 'ok'),
        delete: (endpoint, {body}) async {
          deleted.add(body!['token']);
          return ApiResponse(success: true, statusCode: 200, message: 'ok');
        },
      );
      final session = PushSessionCoordinator(
        tokens: tokens,
        revokeLocalToken: () async {
          revoked++;
        },
      );
      session.onSessionStarted(7);
      await session.retryRegistration();
      currentToken = 'fixture-other-token';
      await session.beforeLogout();
      session.onSessionCleared();
      expect(deleted, ['fixture-registered-token']);
      expect(revoked, 1);
    },
  );

  test(
    'login and restored sessions bind push; logout unregisters before invalidating auth',
    () async {
      final events = <String>[];
      final provider = AuthProvider(
        http: _AuthTransport(events),
        pushLifecycle: _AuthPush(events),
      );
      expect(
        await provider.login(
          email: 'fixture@example.test',
          password: 'fixture-password',
        ),
        isTrue,
      );
      expect(events, ['push-session-7']);
      final restored = AuthProvider(
        http: _AuthTransport(events),
        pushLifecycle: _AuthPush(events),
      );
      expect(await restored.checkToken(), isTrue);
      expect(events.where((e) => e == 'push-session-7').length, 2);
      await provider.logout();
      expect(events.sublist(2), [
        'unregister-with-auth-true',
        'logout-with-auth-true',
        'push-cleared',
      ]);
      expect(ApiService().isAuthenticated, isFalse);
    },
  );

  test(
    'account replacement unregisters the old device before replacing its bearer session',
    () async {
      final events = <String>[];
      final transport = _AuthTransport(events);
      final provider = AuthProvider(
        http: transport,
        pushLifecycle: _AuthPush(events),
      );
      expect(
        await provider.login(email: 'one@example.test', password: 'fixture'),
        isTrue,
      );
      transport.userId = 8;
      expect(
        await provider.login(email: 'two@example.test', password: 'fixture'),
        isTrue,
      );
      expect(events, [
        'push-session-7',
        'unregister-with-auth-true',
        'push-session-8',
      ]);
    },
  );

  test(
    'logout drains an in-flight registration before deleting the device binding',
    () async {
      final started = Completer<void>();
      final releasePost = Completer<void>();
      final events = <String>[];
      var bound = false;
      final tokens = PushTokenService(
        tokenProvider: () async => 'fixture-device',
        post: (endpoint, {body}) async {
          events.add('post-started');
          started.complete();
          await releasePost.future;
          bound = true;
          events.add('post-finished');
          return ApiResponse(success: true, statusCode: 200, message: 'ok');
        },
        delete: (endpoint, {body}) async {
          bound = false;
          events.add('delete');
          return ApiResponse(success: true, statusCode: 200, message: 'ok');
        },
      );
      final session = PushSessionCoordinator(tokens: tokens);
      session.onSessionStarted(7);
      await started.future;
      final logout = session.beforeLogout();
      await Future<void>.delayed(Duration.zero);
      try {
        expect(events, ['post-started']);
      } finally {
        releasePost.complete();
        await logout;
      }
      expect(events, ['post-started', 'post-finished', 'delete']);
      expect(bound, isFalse);
    },
  );

  test(
    'logout does not wait for permission or a token provider that has not started HTTP',
    () async {
      final token = Completer<String?>();
      var writes = 0;
      final session = PushSessionCoordinator(
        tokens: PushTokenService(
          tokenProvider: () => token.future,
          post: (endpoint, {body}) async {
            writes++;
            return ApiResponse(success: true, statusCode: 200, message: 'ok');
          },
        ),
      );
      session.onSessionStarted(7);
      await Future<void>.delayed(Duration.zero);
      await session.beforeLogout().timeout(const Duration(milliseconds: 100));
      token.complete('fixture-old-device');
      await Future<void>.delayed(Duration.zero);
      expect(writes, 0);
    },
  );

  test(
    'account replacement drains the old POST before DELETE and bearer replacement',
    () async {
      final started = Completer<void>();
      final releasePost = Completer<void>();
      final events = <String>[];
      var posts = 0;
      final tokens = PushTokenService(
        tokenProvider: () async => 'fixture-device',
        post: (endpoint, {body}) async {
          posts++;
          if (posts == 1) {
            started.complete();
            await releasePost.future;
          }
          return ApiResponse(success: true, statusCode: 200, message: 'ok');
        },
        delete: (endpoint, {body}) async {
          events.add('delete-${ApiService().token}');
          return ApiResponse(success: true, statusCode: 200, message: 'ok');
        },
      );
      final transport = _AuthTransport(events);
      final provider = AuthProvider(
        http: transport,
        pushLifecycle: PushSessionCoordinator(tokens: tokens),
      );
      expect(
        await provider.login(email: 'one@example.test', password: 'fixture'),
        isTrue,
      );
      await started.future;
      transport.userId = 8;
      final replacement = provider.login(
        email: 'two@example.test',
        password: 'fixture',
      );
      await Future<void>.delayed(Duration.zero);
      expect(ApiService().token, 'fixture-access-7');
      expect(events, isEmpty);
      releasePost.complete();
      expect(await replacement, isTrue);
      expect(events, ['delete-fixture-access-7']);
      expect(ApiService().token, 'fixture-access-8');
    },
  );

  test(
    'push cleanup and backend logout exceptions still clear the local session',
    () async {
      final transport = _AuthTransport([])..logoutThrows = true;
      final session = PushSessionCoordinator(
        tokens: PushTokenService(
          tokenProvider: () async => 'fixture-device',
          post: (endpoint, {body}) async =>
              ApiResponse(success: true, statusCode: 200, message: 'ok'),
          delete: (endpoint, {body}) async =>
              throw StateError('fixture delete failure'),
        ),
        revokeLocalToken: () async =>
            throw StateError('fixture platform failure'),
      );
      final provider = AuthProvider(http: transport, pushLifecycle: session);
      expect(
        await provider.login(email: 'one@example.test', password: 'fixture'),
        isTrue,
      );
      await session.retryRegistration();
      await provider.logout();
      expect(provider.isLoggedIn, isFalse);
      expect(ApiService().isAuthenticated, isFalse);
    },
  );
}
