import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:async';
import 'dart:convert';

import 'package:au_reader/core/constants/api_endpoints.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

ApiResponse ok(Map<String, dynamic> payload) => ApiResponse(
  success: true,
  message: 'OK',
  statusCode: 200,
  data: {'data': payload},
);

const user = {'id': 7, 'name': 'Reader', 'role': 'reader'};

class SessionApi implements AuthApi {
  Future<ApiResponse> Function()? onMe;
  final logoutResponse = Completer<ApiResponse>();
  int logoutCalls = 0;

  @override
  Future<ApiResponse> get(
    String endpoint, {
    Map<String, dynamic>? queryParams,
  }) => onMe?.call() ?? Future.value(ok(user));

  @override
  Future<ApiResponse> post(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async {
    if (endpoint == ApiEndpoints.logout) {
      logoutCalls++;
      return logoutResponse.future;
    }
    return ok({
      'user': user,
      'access_token': 'test-access',
      'refresh_token': 'test-refresh',
    });
  }

  @override
  Future<ApiResponse> put(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async => ok({});

  @override
  void connectRealtime() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late SessionApi api;
  late AuthProvider auth;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    await ApiService().clearToken();
    api = SessionApi();
    auth = AuthProvider(http: api);
    // Finish the constructor's asynchronous preference read.
    await Future<void>.delayed(Duration.zero);
  });

  tearDown(() async {
    if (!api.logoutResponse.isCompleted) api.logoutResponse.complete(ok({}));
    await Future<void>.delayed(Duration.zero);
    ApiService.onForceLogout = null;
    auth.dispose();
    await ApiService().clearToken();
  });

  Future<void> savedSession() async {
    await prefs.setString('auth_token', 'test-access');
    await prefs.setString('refresh_token', 'test-refresh');
    await prefs.setString('auth_user', jsonEncode(user));
  }

  test(
    'forced expiry clears local session without recursive logout requests',
    () async {
      await auth.login(email: 'reader@example.test', password: 'test');
      ApiService.onForceLogout?.call();
      ApiService.onForceLogout?.call();
      await Future<void>.delayed(Duration.zero);
      expect(api.logoutCalls, 0);
      expect(auth.isLoggedIn, isFalse);
      expect(auth.token, isNull);
      expect(ApiService().token, isNull);
      expect(await const FlutterSecureStorage().read(key: 'refresh_token'), isNull);
      expect(await const FlutterSecureStorage().read(key: 'auth_user'), isNull);
    },
  );

  for (final status in <int?>[null, 429, 503]) {
    test(
      'temporary /auth/me failure ($status) retains saved session',
      () async {
        await savedSession();
        api.onMe = () async => ApiResponse(
          success: false,
          message: 'Temporary failure',
          statusCode: status,
        );
        expect(await auth.checkToken(), isTrue);
        expect(auth.isLoggedIn, isTrue);
        expect(await const FlutterSecureStorage().read(key: 'auth_token'), 'test-access');
        expect(await const FlutterSecureStorage().read(key: 'refresh_token'), 'test-refresh');
      },
    );
  }

  test(
    'session restore persists the refreshed token rather than the expired one',
    () async {
      await savedSession();
      api.onMe = () async {
        await ApiService().setToken('rotated-access');
        return ok(user);
      };
      expect(await auth.checkToken(), isTrue);
      expect(auth.token, 'rotated-access');
      expect(await const FlutterSecureStorage().read(key: 'auth_token'), 'rotated-access');
    },
  );

  test('profile refresh preserves rotated access token', () async {
    await auth.login(email: 'reader@example.test', password: 'test');
    api.onMe = () async {
      await ApiService().setToken('rotated-access');
      return ok(user);
    };
    expect(await auth.refreshProfile(), isTrue);
    expect(auth.token, 'rotated-access');
    expect(await const FlutterSecureStorage().read(key: 'auth_token'), 'rotated-access');
  });

  test('late profile response cannot restore a cleared user', () async {
    await auth.login(email: 'reader@example.test', password: 'test');
    final me = Completer<ApiResponse>();
    api.onMe = () => me.future;
    final refresh = auth.refreshProfile();
    ApiService.onForceLogout?.call();
    await Future<void>.delayed(Duration.zero);
    me.complete(ok(user));
    expect(await refresh, isFalse);
    expect(auth.user, isNull);
    expect(await const FlutterSecureStorage().read(key: 'auth_user'), isNull);
  });

  test('old logout cannot clear a replacement login', () async {
    await auth.login(email: 'reader@example.test', password: 'test');
    final logout = auth.logout();
    await auth.login(email: 'other@example.test', password: 'test');
    api.logoutResponse.complete(ok({}));
    await logout;
    expect(auth.isLoggedIn, isTrue);
    expect(ApiService().token, 'test-access');
    expect(await const FlutterSecureStorage().read(key: 'auth_token'), 'test-access');
  });

  test('unauthorized restore clears memory and both saved tokens', () async {
    await savedSession();
    api.onMe = () async =>
        ApiResponse(success: false, message: 'Expired', statusCode: 401);
    expect(await auth.checkToken(), isFalse);
    expect(auth.token, isNull);
    expect(auth.user, isNull);
    expect(ApiService().token, isNull);
    expect(await const FlutterSecureStorage().read(key: 'refresh_token'), isNull);
  });

  test('late restore response cannot resurrect a forced-out session', () async {
    await auth.login(email: 'reader@example.test', password: 'test');
    final me = Completer<ApiResponse>();
    final started = Completer<void>();
    api.onMe = () {
      started.complete();
      return me.future;
    };
    final restore = auth.checkToken();
    await started.future;
    ApiService.onForceLogout?.call();
    await Future<void>.delayed(Duration.zero);
    me.complete(ok(user));
    expect(await restore, isFalse);
    expect(auth.isLoggedIn, isFalse);
    expect(await const FlutterSecureStorage().read(key: 'auth_token'), isNull);
  });
}
