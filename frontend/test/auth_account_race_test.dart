import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:au_reader/core/constants/api_endpoints.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/services/google_auth_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

ApiResponse _ok(Map<String, dynamic> payload) => ApiResponse(
  success: true,
  message: 'OK',
  statusCode: 200,
  data: {'data': payload},
);

class _SessionApi implements AuthApi {
  Future<ApiResponse> Function()? googleStatus;
  Future<ApiResponse> Function()? googleConfig;
  Future<ApiResponse> Function()? googleLink;
  Future<ApiResponse> Function()? switchRole;
  int googleLinkPosts = 0;

  @override
  Future<ApiResponse> get(
    String endpoint, {
    Map<String, dynamic>? queryParams,
  }) async {
    if (endpoint == ApiEndpoints.googleConfig) {
      return googleConfig?.call() ?? _ok({'enabled': true});
    }
    if (endpoint == ApiEndpoints.googleStatus) {
      return googleStatus?.call() ?? _ok({'linked': false});
    }
    throw StateError('Unexpected GET endpoint');
  }

  @override
  Future<ApiResponse> post(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async {
    if (endpoint == ApiEndpoints.login) {
      final id = body!['email'] == 'a@example.test' ? 7 : 8;
      return _ok({
        'user': {'id': id, 'name': 'User $id', 'role': 'reader'},
        'access_token': 'access-$id',
        'refresh_token': 'refresh-$id',
      });
    }
    if (endpoint == ApiEndpoints.googleLink) {
      googleLinkPosts++;
      return googleLink?.call() ??
          _ok({'linked': true, 'email': 'a-linked@example.test'});
    }
    if (endpoint == ApiEndpoints.switchRole) {
      return switchRole!.call();
    }
    if (endpoint == ApiEndpoints.logout) return _ok({});
    throw StateError('Unexpected POST endpoint');
  }

  @override
  Future<ApiResponse> put(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async => throw StateError('Unexpected PUT endpoint');

  @override
  void connectRealtime() {}
}

class _GoogleClient implements GoogleAuthClient {
  Future<String?> Function()? response;
  int requests = 0;

  @override
  bool get isConfigured => true;

  @override
  Future<String?> requestIdToken() async {
    requests++;
    return response?.call() ?? 'a-native-google-token';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _SessionApi api;
  late _GoogleClient google;
  late AuthProvider auth;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ApiService().clearToken();
    api = _SessionApi();
    google = _GoogleClient();
    auth = AuthProvider(http: api, googleAuthClient: google);
    await Future<void>.delayed(Duration.zero);
    expect(
      await auth.login(email: 'a@example.test', password: 'fixture'),
      isTrue,
    );
  });

  tearDown(() async {
    await Future<void>.delayed(Duration.zero);
    ApiService.onForceLogout = null;
    auth.dispose();
    await ApiService().clearToken();
  });

  Future<void> replaceAccount() async {
    expect(
      await auth.login(email: 'b@example.test', password: 'fixture'),
      isTrue,
    );
    expect(auth.user?['id'], 8);
  }

  Future<void> expectReplacementSession() async {
    expect(auth.isLoggedIn, isTrue);
    expect(auth.user?['id'], 8);
    expect(auth.role, 'reader');
    expect(auth.token, 'access-8');
    expect(ApiService().token, 'access-8');
    expect(await const FlutterSecureStorage().read(key: 'auth_token'), 'access-8');
    expect(await const FlutterSecureStorage().read(key: 'refresh_token'), 'refresh-8');
    expect(jsonDecode((await const FlutterSecureStorage().read(key: 'auth_user'))!)['id'], 8);
  }

  test(
    'late Google link status cannot expose the previous account email',
    () async {
      final response = Completer<ApiResponse>();
      api.googleStatus = () => response.future;
      final status = auth.fetchGoogleLinkStatus();
      await replaceAccount();
      response.complete(
        _ok({'linked': true, 'email': 'a-linked@example.test'}),
      );
      await status;
      expect(auth.googleLinked, isFalse);
      expect(auth.googleLinkedEmail, isNull);
      await expectReplacementSession();
    },
  );

  test(
    'Google link status is cleared immediately when the account changes',
    () async {
      api.googleStatus = () async =>
          _ok({'linked': true, 'email': 'a-linked@example.test'});
      await auth.fetchGoogleLinkStatus();
      expect(auth.googleLinkedEmail, 'a-linked@example.test');
      await replaceAccount();
      expect(auth.googleLinked, isFalse);
      expect(auth.googleLinkedEmail, isNull);
    },
  );

  test(
    'account replacement during Google config prevents native authentication',
    () async {
      final response = Completer<ApiResponse>();
      api.googleConfig = () => response.future;
      final linking = auth.linkGoogleAccount();
      await replaceAccount();
      response.complete(_ok({'enabled': true}));
      expect(await linking, isFalse);
      expect(google.requests, 0);
      expect(api.googleLinkPosts, 0);
      await expectReplacementSession();
    },
  );

  test(
    'account replacement during native Google authentication prevents linking to the new account',
    () async {
      await auth.refreshGoogleAuthConfig();
      final token = Completer<String?>();
      google.response = () => token.future;
      final linking = auth.linkGoogleAccount();
      await replaceAccount();
      token.complete('a-native-google-token');
      expect(await linking, isFalse);
      expect(api.googleLinkPosts, 0);
      expect(auth.googleLinked, isFalse);
      await expectReplacementSession();
    },
  );

  test(
    'late Google link response cannot modify the replacement account',
    () async {
      await auth.refreshGoogleAuthConfig();
      final response = Completer<ApiResponse>();
      final started = Completer<void>();
      api.googleLink = () {
        started.complete();
        return response.future;
      };
      final linking = auth.linkGoogleAccount();
      await started.future;
      await replaceAccount();
      response.complete(
        _ok({'linked': true, 'email': 'a-linked@example.test'}),
      );
      expect(await linking, isFalse);
      expect(auth.googleLinked, isFalse);
      expect(auth.googleLinkedEmail, isNull);
      await expectReplacementSession();
    },
  );

  test(
    'late role response cannot replace the new account or its bearer tokens',
    () async {
      final response = Completer<ApiResponse>();
      api.switchRole = () => response.future;
      final switching = auth.switchRole(role: 'author', penName: 'Author A');
      await replaceAccount();
      response.complete(
        _ok({
          'user': {'id': 7, 'name': 'Author A', 'role': 'author'},
          'access_token': 'a-author-access',
          'refresh_token': 'a-author-refresh',
        }),
      );
      expect(await switching, isFalse);
      await expectReplacementSession();
    },
  );

  test(
    'an old role completion cannot stop loading for the new account operation',
    () async {
      final oldResponse = Completer<ApiResponse>();
      api.switchRole = () => oldResponse.future;
      final oldSwitch = auth.switchRole(role: 'author');
      await replaceAccount();
      final currentResponse = Completer<ApiResponse>();
      api.switchRole = () => currentResponse.future;
      final currentSwitch = auth.switchRole(role: 'author');
      oldResponse.complete(
        _ok({
          'user': {'id': 7, 'role': 'author'},
          'access_token': 'a-author-access',
        }),
      );
      expect(await oldSwitch, isFalse);
      expect(auth.isLoading, isTrue);
      currentResponse.complete(
        _ok({
          'user': {'id': 8, 'role': 'author'},
          'access_token': 'b-author-access',
          'refresh_token': 'b-author-refresh',
        }),
      );
      expect(await currentSwitch, isTrue);
      expect(auth.user?['id'], 8);
      expect(auth.role, 'author');
      expect(auth.token, 'b-author-access');
      expect(await const FlutterSecureStorage().read(key: 'refresh_token'), 'b-author-refresh');
      expect(auth.isLoading, isFalse);
    },
  );

  test(
    'forced logout cancels a pending Google link without retaining loading or sending a POST',
    () async {
      await auth.refreshGoogleAuthConfig();
      final token = Completer<String?>();
      google.response = () => token.future;
      final linking = auth.linkGoogleAccount();
      ApiService.onForceLogout?.call();
      await Future<void>.delayed(Duration.zero);
      token.complete('a-native-google-token');
      expect(await linking, isFalse);
      expect(api.googleLinkPosts, 0);
      expect(auth.isLoggedIn, isFalse);
      expect(auth.isLoading, isFalse);
      expect(auth.googleLinkedEmail, isNull);
      expect(ApiService().token, isNull);
    },
  );

  for (final operation in ['google-link', 'switch-role']) {
    test(
      'late $operation error cannot overwrite the replacement account error',
      () async {
        await auth.refreshGoogleAuthConfig();
        final response = Completer<ApiResponse>();
        final started = Completer<void>();
        Future<ApiResponse> pending() {
          started.complete();
          return response.future;
        }

        api.googleLink = pending;
        api.switchRole = pending;
        final oldOperation = operation == 'google-link'
            ? auth.linkGoogleAccount()
            : auth.switchRole(role: 'author');
        await started.future;
        await replaceAccount();
        response.completeError(const SocketException('old account transport'));
        expect(await oldOperation, isFalse);
        expect(auth.errorMessage, isNull);
        await expectReplacementSession();
      },
    );
  }
}
