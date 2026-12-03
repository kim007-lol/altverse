import 'helpers/test_locale.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:au_reader/core/constants/api_endpoints.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/services/google_auth_client.dart';
import 'package:au_reader/core/services/push_token_service.dart';
import 'package:au_reader/features/auth/screens/login_screen.dart';
import 'package:au_reader/features/auth/screens/register_screen.dart';

/// â”€â”€â”€ Fakes â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
/// Tidak ada satu pun request sungguhan: [AuthProvider] diberi [AuthApi] palsu
/// lewat seam-nya, dan device token push lewat callback palsu.

class _Call {
  const _Call(this.method, this.endpoint, this.body);
  final String method;
  final String endpoint;
  final Map<String, dynamic>? body;

  @override
  String toString() => '$method $endpoint ${body ?? ''}';
}

class _FakeAuthApi implements AuthApi {
  _FakeAuthApi({
    this.googleConfig,
    this.googleSignIn,
    this.googleStatus,
    this.googleLink,
    this.login,
    this.register,
    this.throwSocketOn = const {},
  });

  /// Respons per endpoint (lihat [_route]).
  final ApiResponse? googleConfig;
  final ApiResponse? googleSignIn;
  final ApiResponse? googleStatus;
  final ApiResponse? googleLink;
  final ApiResponse? login;
  final ApiResponse? register;

  /// Endpoint yang melempar SocketException (server tidak terjangkau).
  final Set<String> throwSocketOn;

  final List<_Call> calls = [];
  int realtimeConnects = 0;

  ApiResponse? _route(String endpoint) {
    switch (endpoint) {
      case ApiEndpoints.googleConfig:
        return googleConfig;
      case ApiEndpoints.googleSignIn:
        return googleSignIn;
      case ApiEndpoints.googleStatus:
        return googleStatus;
      case ApiEndpoints.googleLink:
        return googleLink;
      case ApiEndpoints.login:
        return login;
      case ApiEndpoints.register:
        return register;
    }
    return null;
  }

  ApiResponse _must(String method, String endpoint) {
    final res = _route(endpoint);
    if (res == null) {
      throw StateError('FakeAuthApi tidak punya respons untuk $method $endpoint');
    }
    return res;
  }

  @override
  Future<ApiResponse> get(String endpoint, {Map<String, dynamic>? queryParams}) async {
    calls.add(_Call('GET', endpoint, null));
    if (throwSocketOn.contains(endpoint)) throw SocketException('no server');
    return _must('GET', endpoint);
  }

  @override
  Future<ApiResponse> post(String endpoint, {Map<String, dynamic>? body}) async {
    calls.add(_Call('POST', endpoint, body));
    if (throwSocketOn.contains(endpoint)) throw SocketException('no server');
    return _must('POST', endpoint);
  }

  @override
  Future<ApiResponse> put(String endpoint, {Map<String, dynamic>? body}) async {
    calls.add(_Call('PUT', endpoint, body));
    return _must('PUT', endpoint);
  }

  @override
  void connectRealtime() => realtimeConnects++;

  bool called(String method, String endpoint) =>
      calls.any((c) => c.method == method && c.endpoint == endpoint);

  Map<String, dynamic>? bodyFor(String method, String endpoint) =>
      calls.firstWhere((c) => c.method == method && c.endpoint == endpoint).body;
}

class _FakeGoogleClient implements GoogleAuthClient {
  _FakeGoogleClient({this.token = 'fake-google-id-token'});

  /// Token yang akan diberikan ke provider; null = user membatalkan.
  final String? token;
  int requestCount = 0;

  @override
  bool get isConfigured => true;

  @override
  Future<String?> requestIdToken() async {
    requestCount++;
    return token;
  }
}

/// Client yang future-nya bisa dikendalikan dari test - dipakai untuk
/// menangkap state "sedang memproses" (spinner) di layar.
class _ControllableGoogleClient implements GoogleAuthClient {
  final Completer<String?> _completer = Completer<String?>();
  int requestCount = 0;

  @override
  bool get isConfigured => true;

  @override
  Future<String?> requestIdToken() {
    requestCount++;
    return _completer.future;
  }

  void finish(String? token) => _completer.complete(token);
}

/// Gagal N kali untuk `GET auth/google/config`, lalu menjawab `enabled:true`.
/// Dipakai membuktikan kegagalan sesaat tidak di-cache sebagai jawaban server
/// (kalau di-cache, tombol Google mati untuk sisa sesi - bug nyata).
class _FlakyConfigApi implements AuthApi {
  _FlakyConfigApi({this.failuresBeforeSuccess = 1});

  int failuresBeforeSuccess;
  int configCalls = 0;
  int realtimeConnects = 0;

  @override
  Future<ApiResponse> get(String endpoint, {Map<String, dynamic>? queryParams}) async {
    if (endpoint != ApiEndpoints.googleConfig) {
      throw StateError('tidak dipakai test ini: GET $endpoint');
    }
    configCalls++;
    if (configCalls <= failuresBeforeSuccess) throw SocketException('no server');
    return _ok({'enabled': true, 'client_id': 'cid.apps.googleusercontent.com'});
  }

  @override
  Future<ApiResponse> post(String endpoint, {Map<String, dynamic>? body}) async {
    throw StateError('tidak dipakai test ini: POST $endpoint');
  }

  @override
  Future<ApiResponse> put(String endpoint, {Map<String, dynamic>? body}) async {
    throw StateError('tidak dipakai test ini: PUT $endpoint');
  }

  @override
  void connectRealtime() => realtimeConnects++;
}

/// Bentuk envelope backend Go: {success, message, data: {...}}.
ApiResponse _ok(Map<String, dynamic> data) => ApiResponse(
      success: true,
      message: 'Success',
      data: {'success': true, 'message': 'Success', 'data': data},
      statusCode: 200,
    );

ApiResponse _err(int status, String message) => ApiResponse(
      success: false,
      message: message,
      data: {'success': false, 'message': message},
      statusCode: status,
    );

/// Sesi yang sama untuk jalur Google maupun email/password, supaya hasilnya
/// bisa dibandingkan apple-to-apple.
Map<String, dynamic> _session({String prefix = 'sess'}) => {
      'access_token': '${prefix}_access',
      'refresh_token': '${prefix}_refresh',
      'user': {'id': 7, 'name': 'Reader One', 'email': 'reader@example.com', 'role': 'reader'},
    };

void main() {
  setUp(setIndonesianTestPreferences);
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{'pref_language_code': 'id', });
    prefs = await SharedPreferences.getInstance();
    // ApiService singleton menyimpan token in-memory + di prefs; reset supaya
    // tiap test mulai bersih (sama seperti app yang baru dibuka).
    await ApiService().clearToken();
    await prefs.clear();
    await prefs.setString('pref_language_code', 'id');
  });

  // dotenv berskala global; test override debug tidak boleh bocor ke test lain.
  tearDown(() => dotenv.clean());

  /// Snapshot bagian sesi dari storage - persis kunci yang dibaca ulang oleh
  /// `AuthProvider.checkToken()` saat app dibuka kembali.
  Future<Map<String, String?>> sessionSnapshot() async => {
        'auth_token': await const FlutterSecureStorage().read(key: 'auth_token'),
        'refresh_token': await const FlutterSecureStorage().read(key: 'refresh_token'),
        'auth_user': await const FlutterSecureStorage().read(key: 'auth_user'),
      };

  group('ApiEndpoints (gaya relative, tanpa leading slash)', () {
    test('Google + device token tersedia dan konsisten', () {
      expect(ApiEndpoints.googleConfig, 'auth/google/config');
      expect(ApiEndpoints.googleSignIn, 'auth/google');
      expect(ApiEndpoints.notificationDeviceToken, 'notifications/device-token');
      for (final path in [
        ApiEndpoints.googleConfig,
        ApiEndpoints.googleSignIn,
        ApiEndpoints.notificationDeviceToken,
      ]) {
        expect(path.startsWith('/'), isFalse, reason: '$path tidak boleh leading slash');
      }
    });
  });

  group('UnconfiguredGoogleAuthClient (seam hari ini)', () {
    test('tidak pernah menganggap dirinya terkonfigurasi dan tidak memberi token', () async {
      const client = UnconfiguredGoogleAuthClient();
      expect(client.isConfigured, isFalse);
      expect(await client.requestIdToken(), isNull);
    });

    test('override debug .env mati secara default (dotenv belum di-load)', () {
      // `dotenv.env` melempar kalau load() belum jalan - seam harus aman.
      expect(googleEnvValue(googleClientIdEnvKey), isNull);
      expect(googleAuthButtonDebugOverride, isFalse);
    });

    test('hint menunjuk ke file seam', () {
      expect(googleAuthSeamHint(), contains('google_auth_client.dart'));
      expect(googleAuthSeamHint(clientId: 'abc.apps.googleusercontent.com'),
          contains('GOOGLE_CLIENT_ID sudah ada'));
    });
  });

  group('AuthProvider.googleSignIn()', () {
    test('client tidak tersedia => pesan perangkat, TANPA sesi, TANPA POST', () async {
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': true, 'client_id': 'cid.apps.googleusercontent.com'}),
        googleSignIn: _ok(_session()),
      );
      final provider = AuthProvider(
        googleAuthClient: const UnconfiguredGoogleAuthClient(),
        http: api,
      );

      expect(await provider.googleSignIn(), isFalse);
      expect(provider.isLoggedIn, isFalse);
      expect(provider.token, isNull);
      expect(provider.errorMessage, contains('perangkat'),
          reason: 'platform tidak tersedia harus dibedakan dari user membatalkan');
      expect(api.called('POST', ApiEndpoints.googleSignIn), isFalse);
      expect(await sessionSnapshot(), {
        'auth_token': null,
        'refresh_token': null,
        'auth_user': null,
      });
      expect(api.realtimeConnects, 0);
      expect(provider.isLoading, isFalse);
    });

    test('backend enabled:false => false, TANPA sesi, tanpa menukar token', () async {
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': false, 'client_id': null}),
        googleSignIn: _ok(_session()),
      );
      final client = _FakeGoogleClient();
      final provider = AuthProvider(googleAuthClient: client, http: api);

      expect(await provider.googleSignIn(), isFalse);
      expect(provider.googleSignInEnabled, isFalse);
      expect(client.requestCount, 0, reason: 'token tidak boleh diminta kalau server menolak');
      expect(api.called('POST', ApiEndpoints.googleSignIn), isFalse);
      expect(provider.isLoggedIn, isFalse);
      expect(await sessionSnapshot(), {
        'auth_token': null,
        'refresh_token': null,
        'auth_user': null,
      });
      expect(provider.errorMessage, contains('belum diaktifkan'));
    });

    test('config 404 / server mati => tombol disembunyikan tanpa errorMessage', () async {
      final api = _FakeAuthApi(googleConfig: _err(404, 'Not Found'));
      final provider = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: api);

      expect(await provider.refreshGoogleAuthConfig(), isFalse);
      expect(provider.googleSignInEnabled, isFalse);
      expect(provider.errorMessage, isNull, reason: 'cek konfigurasi tidak boleh memunculkan error');
      expect(provider.isLoggedIn, isFalse);

      final offline = _FakeAuthApi(throwSocketOn: {ApiEndpoints.googleConfig});
      final provider2 = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: offline);
      expect(await provider2.refreshGoogleAuthConfig(), isFalse);
      expect(provider2.googleSignInEnabled, isFalse);
      expect(provider2.errorMessage, isNull);
    });

    test('cek konfigurasi gagal TIDAK di-cache: percobaan berikutnya bertanya ulang', () async {
      // Regresi: dulu kegagalan (offline/404 sekali) menulis
      // _googleAuthConfigChecked = true, sehingga tombol Google mati untuk
      // SELURUH sesi walau server sebenarnya aktif. Kegagalan bukan jawaban.
      final api = _FlakyConfigApi();
      final provider = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: api);

      expect(await provider.refreshGoogleAuthConfig(), isFalse);
      expect(provider.googleAuthConfigChecked, isFalse,
          reason: 'kegagalan jaringan bukan jawaban server');
      expect(provider.googleSignInEnabled, isFalse);

      expect(await provider.refreshGoogleAuthConfig(), isTrue);
      expect(api.configCalls, 2);
      expect(provider.googleAuthConfigChecked, isTrue);
      expect(provider.googleSignInEnabled, isTrue);
      expect(provider.googleClientId, 'cid.apps.googleusercontent.com');
    });

    test('jawaban sah terakhir dipertahankan saat refresh berikutnya gagal', () async {
      // Skenario: server sempat menjawab enabled:true, lalu layar login dibuka
      // lagi saat jaringan putus. Tombol tidak boleh tiba-tiba hilang; POST
      // tetap digerbang backend, jadi menampilkan tombol bukan risiko keamanan.
      final api = _FlakyConfigApi(failuresBeforeSuccess: 0);
      final provider = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: api);

      expect(await provider.refreshGoogleAuthConfig(), isTrue);
      api.failuresBeforeSuccess = 99; // semua percobaan berikutnya gagal
      expect(await provider.refreshGoogleAuthConfig(), isTrue,
          reason: 'jawaban sah terakhir tetap berlaku');
      expect(provider.googleSignInEnabled, isTrue);
      expect(provider.googleAuthConfigChecked, isTrue);
    });

    test('enabled + token palsu => POST id_token, sesi tersimpan seperti login password', () async {
      final session = _session(prefix: 'google');
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': true, 'client_id': 'cid.apps.googleusercontent.com'}),
        googleSignIn: _ok(session),
      );
      final client = _FakeGoogleClient(token: 'google-id-token-123');
      final provider = AuthProvider(googleAuthClient: client, http: api);

      expect(await provider.googleSignIn(), isTrue);
      expect(client.requestCount, 1);
      expect(provider.googleClientId, 'cid.apps.googleusercontent.com');
      expect(api.bodyFor('POST', ApiEndpoints.googleSignIn), {'id_token': 'google-id-token-123'});
      expect(provider.isLoggedIn, isTrue);
      expect(provider.token, 'google_access');
      expect(provider.userEmail, 'reader@example.com');
      expect(provider.errorMessage, isNull);
      expect(api.realtimeConnects, 1, reason: 'WebSocket disambungkan lewat jalur yang sama');
      expect(await sessionSnapshot(), {
        'auth_token': 'google_access',
        'refresh_token': 'google_refresh',
        'auth_user': jsonEncode(session['user']),
      });
      // token juga masuk ke ApiService (header Bearer request berikutnya).
      expect(ApiService().token, 'google_access');
      expect(await const FlutterSecureStorage().read(key: 'refresh_token'), 'google_refresh');

      // Bandingkan dengan jalur email/password memakai payload yang identik.
      await prefs.clear();
      await ApiService().clearToken();

      final passwordApi = _FakeAuthApi(
        login: _ok(session),
      );
      final passwordProvider = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: passwordApi);
      expect(await passwordProvider.login(email: 'reader@example.com', password: 'rahasia'), isTrue);

      expect(await sessionSnapshot(), {
        'auth_token': 'google_access',
        'refresh_token': 'google_refresh',
        'auth_user': jsonEncode(session['user']),
      }, reason: 'login Google harus menyimpan sesi persis seperti login password');
      expect(passwordApi.realtimeConnects, api.realtimeConnects);
      expect(passwordProvider.role, provider.role);
    });

    test('backend menolak token => false, errorMessage terisi, TANPA sesi', () async {
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': true, 'client_id': 'cid'}),
        googleSignIn: _err(401, 'Token Google tidak valid'),
      );
      final provider = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: api);

      expect(await provider.googleSignIn(), isFalse);
      expect(provider.errorMessage, 'Token Google tidak valid');
      expect(provider.isLoggedIn, isFalse);
      expect(provider.token, isNull);
      expect(api.realtimeConnects, 0);
      expect(await sessionSnapshot(), {
        'auth_token': null,
        'refresh_token': null,
        'auth_user': null,
      });
      expect(provider.isLoading, isFalse);
    });

    test(
      'selection not completed gives visible guidance without POST',
      () async {
        final api = _FakeAuthApi(
          googleConfig: _ok({'enabled': true}),
          googleSignIn: _ok(_session()),
        );
        final provider = AuthProvider(
          googleAuthClient: _FakeGoogleClient(token: null),
          http: api,
        );

        expect(await provider.googleSignIn(), isFalse);
        expect(api.called('POST', ApiEndpoints.googleSignIn), isFalse);
        expect(provider.isLoggedIn, isFalse);
        expect(provider.errorMessage, contains('belum diselesaikan'));
        expect(provider.isLoading, isFalse);
      },
    );

    test('server tidak terjangkau saat POST => false, tidak melempar exception', () async {
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': true}),
        throwSocketOn: {ApiEndpoints.googleSignIn},
      );
      final provider = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: api);

      expect(await provider.googleSignIn(), isFalse);
      expect(provider.errorMessage, isNotNull);
      expect(provider.isLoggedIn, isFalse);
      expect(await const FlutterSecureStorage().read(key: 'auth_token'), isNull);
    });

    test('login password tetap bekerja lewat seam yang sama (regression)', () async {
      final api = _FakeAuthApi(login: _ok(_session(prefix: 'pw')));
      final provider = AuthProvider(http: api);

      expect(await provider.login(email: 'a@b.co', password: 'x'), isTrue);
      expect(api.bodyFor('POST', ApiEndpoints.login), {
        'email': 'a@b.co',
        'password': 'x',
      });
      expect(await const FlutterSecureStorage().read(key: 'auth_token'), 'pw_access');
      expect(provider.role, 'reader');
      expect(api.realtimeConnects, 1);
    });

    test('register menyimpan sesi lewat jalur yang sama', () async {
      final api = _FakeAuthApi(register: _ok(_session(prefix: 'reg')));
      final provider = AuthProvider(http: api);

      expect(
        await provider.register(
          acceptedTerms: true,
          name: 'Budi',
          username: 'budi',
          email: 'budi@example.com',
          password: 'rahasia123',
          passwordConfirmation: 'rahasia123',
          role: 'reader',
        ),
        isTrue,
      );
      expect(await const FlutterSecureStorage().read(key: 'auth_token'), 'reg_access');
      expect(await const FlutterSecureStorage().read(key: 'refresh_token'), 'reg_refresh');
      expect(api.realtimeConnects, 1);
    });

    test('googleSignIn tracks new_account and clears it cleanly', () async {
      final newUserSession = {
        ..._session(prefix: 'gnew'),
        'new_account': true,
      };
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': true, 'client_id': 'cid'}),
        googleSignIn: _ok(newUserSession),
      );
      final provider = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: api);

      expect(await provider.googleSignIn(), isTrue);
      expect(provider.lastGoogleNewAccount, isTrue);

      provider.clearGoogleNewAccount();
      expect(provider.lastGoogleNewAccount, isFalse);
    });
    test(
      'unchecked Google registration never opens the SDK or submits consent',
      () async {
        final api = _FakeAuthApi(googleConfig: _ok({'enabled': true}));
        final client = _FakeGoogleClient();
        final provider = AuthProvider(googleAuthClient: client, http: api);
        await provider.setLanguage('id', syncServer: false);
        expect(await provider.googleSignIn(signup: true), isFalse);
        expect(client.requestCount, 0);
        expect(api.calls, isEmpty);
        expect(provider.errorMessage, contains('Centang persetujuan'));
        expect(provider.isLoading, isFalse);
      },
    );

    test(
      'late Google completion after timeout cannot restore a session',
      () async {
        final api = _FakeAuthApi(
          googleConfig: _ok({'enabled': true}),
          googleSignIn: _ok(_session()),
        );
        final client = _ControllableGoogleClient();
        final provider = AuthProvider(
          googleAuthClient: client,
          http: api,
          googleRequestTimeout: const Duration(milliseconds: 10),
        );
        final first = provider.googleSignIn(signup: false);
        expect(await provider.googleSignIn(signup: false), isFalse);
        expect(await first, isFalse);
        expect(provider.isLoading, isFalse);
        expect(provider.googleSignInProgress, isNull);
        expect(provider.errorMessage, contains('belum selesai'));
        expect(client.requestCount, 1);
        client.finish('late-google-token');
        await Future<void>.delayed(Duration.zero);
        expect(api.called('POST', ApiEndpoints.googleSignIn), isFalse);
        expect(provider.isLoggedIn, isFalse);
      },
    );
  });

  group('PushTokenService', () {
    test('tanpa provider token (Firebase belum dipasang) => no-op senyap', () async {
      final calls = <_Call>[];
      final service = PushTokenService(post: (endpoint, {body}) async {
        calls.add(_Call('POST', endpoint, body));
        return _ok({});
      });

      expect(service.hasTokenProvider, isFalse);
      expect(await service.registerDeviceToken(), isFalse);
      expect(calls, isEmpty);
      expect(await service.unregisterDeviceToken(), isFalse);
      expect(calls, isEmpty);
    });

    test('provider mengembalikan null => tidak mengirim apa pun', () async {
      final calls = <_Call>[];
      final service = PushTokenService(
        tokenProvider: () async => null,
        post: (endpoint, {body}) async {
          calls.add(_Call('POST', endpoint, body));
          return _ok({});
        },
      );

      expect(await service.registerDeviceToken(), isFalse);
      expect(calls, isEmpty);
    });

    test('dengan token => POST notifications/device-token {token, platform, device_name}', () async {
      final calls = <_Call>[];
      final service = PushTokenService(
        tokenProvider: () async => 'fcm-device-token',
        post: (endpoint, {body}) async {
          calls.add(_Call('POST', endpoint, body));
          return _ok({});
        },
      );

      expect(await service.registerDeviceToken(platform: 'android', deviceName: 'Pixel 8'), isTrue);
      expect(calls.single.endpoint, ApiEndpoints.notificationDeviceToken);
      expect(calls.single.body, {
        'token': 'fcm-device-token',
        'platform': 'android',
        'device_name': 'Pixel 8',
      });

      // tanpa argumen: platform & nama device diambil dari dart:io
      final defaults = await service.registerDeviceToken();
      expect(defaults, isTrue);
      expect(calls.last.body!['platform'], isNotEmpty);
      expect(calls.last.body!['device_name'], isNotEmpty);
    });

    test('provider yang melempar exception tidak merobohkan pemanggilnya', () async {
      final service = PushTokenService(
        tokenProvider: () async => throw Exception('FCM belum di-initialize'),
        post: (endpoint, {body}) async => _ok({}),
      );
      expect(await service.registerDeviceToken(), isFalse);
    });
  });

  group('GoogleAuthSection - gerbang visibilitas di layar auth', () {
    // Kenapa section-nya di-pump sendiri, bukan LoginScreen/RegisterScreen
    // utuh: baris "Don't have an account? Register" milik layar lama sudah
    // overflow di lingkungan test (font test jauh lebih lebar dari Roboto,
    // ConstrainedBox maxWidth 400) SEBELUM Google ada, dan error layout itu
    // menjatuhkan test tanpa hubungan dengan kode baru. Yang diuji di bawah
    // justru bagian barunya: gerbang tampil/tidak + state-nya.
    Widget section(AuthProvider provider, {VoidCallback? onPressed}) =>
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            locale: indonesianTestLocale,
            supportedLocales: testSupportedLocales,
            localizationsDelegates: testLocalizationsDelegates,
            home: Scaffold(
              body: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GoogleAuthSection(onPressed: onPressed ?? () {}),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

    testWidgets('backend enabled:false => tidak merender apa pun', (tester) async {
      final api = _FakeAuthApi(googleConfig: _ok({'enabled': false}));
      final provider = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: api);
      await provider.refreshGoogleAuthConfig();

      await tester.pumpWidget(section(provider));
      await tester.pumpAndSettle();

      expect(api.called('GET', ApiEndpoints.googleConfig), isTrue);
      expect(provider.googleSignInEnabled, isFalse);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.text('Lanjutkan dengan Google'), findsNothing);
      expect(find.text('atau lanjutkan dengan'), findsNothing);
    });

    testWidgets('backend aktif tetapi client lokal tidak tersedia => tombol tersembunyi', (tester) async {
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': true, 'client_id': 'cid'}),
      );
      final provider = AuthProvider(
        googleAuthClient: const UnconfiguredGoogleAuthClient(),
        http: api,
      );
      await provider.refreshGoogleAuthConfig();

      await tester.pumpWidget(section(provider));
      await tester.pumpAndSettle();

      expect(provider.googleAuthEnabledOnServer, isTrue);
      expect(provider.googleSignInEnabled, isFalse);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.text('Lanjutkan dengan Google'), findsNothing);
    });

    testWidgets('backend 404 (route belum ada) => tetap tersembunyi, tanpa exception', (tester) async {
      final api = _FakeAuthApi(googleConfig: _err(404, 'Not Found'));
      final provider = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: api);
      await provider.refreshGoogleAuthConfig();

      await tester.pumpWidget(section(provider));
      await tester.pumpAndSettle();

      expect(find.byType(OutlinedButton), findsNothing);
      expect(provider.errorMessage, isNull);
    });

    testWidgets('backend enabled:true => tombol tampil; tap mengisi sesi lewat jalur login', (tester) async {
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': true, 'client_id': 'cid.apps.googleusercontent.com'}),
        googleSignIn: _ok(_session(prefix: 'google')),
      );
      final client = _ControllableGoogleClient();
      final provider = AuthProvider(googleAuthClient: client, http: api);
      // Layar auth memanggil ini di initState; section-nya sendiri tidak.
      await provider.refreshGoogleAuthConfig();

      await tester.pumpWidget(
        section(provider, onPressed: () => provider.googleSignIn()),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(OutlinedButton, 'Lanjutkan dengan Google'), findsOneWidget);

      await tester.tap(find.text('Lanjutkan dengan Google'));
      await tester.pump();

      // Spinner memakai `isLoading` yang sama dengan tombol utama, dan tombol
      // ikut disabled selama proses.
      expect(provider.isLoading, isTrue);
      expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      client.finish('id-token-dari-google');
      await tester.pumpAndSettle();

      expect(api.bodyFor('POST', ApiEndpoints.googleSignIn), {
        'id_token': 'id-token-dari-google',
      });
      expect(provider.isLoggedIn, isTrue);
      expect(await const FlutterSecureStorage().read(key: 'auth_token'), 'google_access');
      expect(await const FlutterSecureStorage().read(key: 'refresh_token'), 'google_refresh');
      expect(api.realtimeConnects, 1);
      // Proses selesai => tombol aktif lagi (tidak ada loading nyasar).
      expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed, isNotNull);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('GOOGLE_AUTH_FORCE_BUTTON=true => tombol tampil walau server disabled', (tester) async {
      // Override HANYA soal tampilan: menekan tombol tetap lewat gerbang
      // backend, jadi tidak mungkin ada sesi palsu.
      dotenv.testLoad(fileInput: 'GOOGLE_AUTH_FORCE_BUTTON=true');
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': false}),
        googleSignIn: _ok(_session()),
      );
      final client = _FakeGoogleClient();
      final provider = AuthProvider(googleAuthClient: client, http: api);
      await provider.refreshGoogleAuthConfig();

      await tester.pumpWidget(
        section(provider, onPressed: () => provider.googleSignIn()),
      );
      await tester.pumpAndSettle();

      expect(googleAuthButtonDebugOverride, isTrue);
      expect(provider.googleAuthEnabledOnServer, isFalse);
      expect(find.widgetWithText(OutlinedButton, 'Lanjutkan dengan Google'), findsOneWidget);

      await tester.tap(find.text('Lanjutkan dengan Google'));
      await tester.pumpAndSettle();

      expect(client.requestCount, 0, reason: 'server masih menolak, token tidak diminta');
      expect(api.called('POST', ApiEndpoints.googleSignIn), isFalse);
      expect(provider.isLoggedIn, isFalse);
      expect(await const FlutterSecureStorage().read(key: 'auth_token'), isNull);
      expect(provider.errorMessage, contains('belum diaktifkan'));
    });

    // â”€â”€â”€ Integrasi layar â”€â”€â”€
    // LoginScreen di-pump utuh dengan textScaler kecil: tanpa scaler, baris
    // "Don't have an account? Register" milik layar lama overflow karena font
    // test (Ahem) jauh lebih lebar dari Roboto - bukan regresi Google.
    testWidgets('LoginScreen menanyakan config saat dibuka & menaruh tombol di bawah Login', (tester) async {
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': true, 'client_id': 'cid'}),
      );
      final provider = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: api);

      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          locale: indonesianTestLocale,
          supportedLocales: testSupportedLocales,
          localizationsDelegates: testLocalizationsDelegates,
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: 0.5,
            maxScaleFactor: 0.5,
            child: const LoginScreen(),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(api.called('GET', ApiEndpoints.googleConfig), isTrue,
          reason: 'layar bertanya sekali waktu dibuka, tanpa dialog error');
      expect(provider.errorMessage, isNull);

      final loginButton = find.text('Masuk');
      final googleButton = find.text('Lanjutkan dengan Google');
      expect(loginButton, findsOneWidget);
      expect(googleButton, findsOneWidget);
      // Urutan visual: Google setelah tombol Login, sebelum link Register.
      expect(tester.getTopLeft(googleButton).dy, greaterThan(tester.getTopLeft(loginButton).dy));
      expect(
        tester.getTopLeft(googleButton).dy,
        lessThan(tester.getTopLeft(find.text('Daftar')).dy),
      );
    });

    testWidgets('RegisterScreen juga menyembunyikan tombol saat server disabled', (tester) async {
      final api = _FakeAuthApi(googleConfig: _ok({'enabled': false}));
      final provider = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: api);

      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          locale: indonesianTestLocale,
          supportedLocales: testSupportedLocales,
          localizationsDelegates: testLocalizationsDelegates,
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: 0.5,
            maxScaleFactor: 0.5,
            child: const RegisterScreen(),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Konfirmasi Kata Sandi'), findsOneWidget);
      expect(find.text('Lanjutkan dengan Google'), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
    });
  });

  group('GoogleAuthFailure & account linking', () {
    test('client tautan Google tidak tersedia => pesan perangkat tanpa POST', () async {
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': true, 'client_id': 'cid'}),
      );
      final provider = AuthProvider(
        googleAuthClient: const UnconfiguredGoogleAuthClient(),
        http: api,
      );

      expect(await provider.linkGoogleAccount(), isFalse);
      expect(provider.errorMessage, contains('perangkat'));
      expect(api.called('POST', ApiEndpoints.googleLink), isFalse);
      expect(provider.googleLinked, isFalse);
      expect(provider.isLoading, isFalse);
    });

    test('GoogleAuthFailure memunculkan errorMessage yang jelas dan menjaga sesi tetap kosong', () async {
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': true, 'client_id': 'cid'}),
      );
      final provider = AuthProvider(
        googleAuthClient: _FailingGoogleClient('Konfigurasi Google Sign-In Android belum lengkap.'),
        http: api,
      );

      expect(await provider.googleSignIn(), isFalse);
      expect(provider.errorMessage, contains('Konfigurasi Google Sign-In'));
      expect(provider.isLoggedIn, isFalse);
      expect(provider.isLoading, isFalse);
      expect(api.called('POST', ApiEndpoints.googleSignIn), isFalse);
    });

    test('payload sukses tanpa access_token ditolak tanpa meninggalkan sesi loggedIn palsu', () async {
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': true, 'client_id': 'cid'}),
        googleSignIn: _ok({'user': {'id': 1}}),
      );
      final provider = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: api);

      expect(await provider.googleSignIn(), isFalse);
      expect(provider.isLoggedIn, isFalse);
      expect(provider.errorMessage, isNotNull);
    });

    test('fetchGoogleLinkStatus dan linkGoogleAccount memperbarui status tautan Google', () async {
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': true, 'client_id': 'cid'}),
        login: _ok(_session(prefix: 'pw')),
        googleStatus: _ok({'linked': false}),
        googleLink: _ok({'linked': true, 'email': 'linked@gmail.com'}),
      );
      final provider = AuthProvider(googleAuthClient: _FakeGoogleClient(token: 'link-tok'), http: api);
      expect(await provider.login(email: 'reader@example.com', password: 'secret'), isTrue);

      await provider.fetchGoogleLinkStatus();
      expect(provider.googleLinked, isFalse);

      expect(await provider.linkGoogleAccount(), isTrue);
      expect(provider.googleLinked, isTrue);
      expect(provider.googleLinkedEmail, 'linked@gmail.com');
      expect(api.bodyFor('POST', ApiEndpoints.googleLink), {'id_token': 'link-tok'});
    });

    test('403 signup_required marks lastGoogleSignupRequired so LoginScreen offers register CTA', () async {
      final api = _FakeAuthApi(
        googleConfig: _ok({'enabled': true, 'client_id': 'cid'}),
        googleSignIn: ApiResponse(
          success: false,
          message: 'Akun Google ini belum terdaftar. Buat akun melalui halaman daftar.',
          data: {
            'success': false,
            'code': 'signup_required',
            'message': 'Akun Google ini belum terdaftar. Buat akun melalui halaman daftar.',
          },
          statusCode: 403,
        ),
      );
      final provider = AuthProvider(googleAuthClient: _FakeGoogleClient(), http: api);

      expect(await provider.googleSignIn(signup: false), isFalse);
      expect(provider.lastGoogleSignupRequired, isTrue);
      expect(provider.errorMessage, isNotNull);
    });
  });
}

class _FailingGoogleClient implements GoogleAuthClient {
  _FailingGoogleClient(this.message);
  final String message;

  @override
  bool get isConfigured => true;

  @override
  Future<String?> requestIdToken() async => throw GoogleAuthFailure(message);
}
