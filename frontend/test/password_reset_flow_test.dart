import 'helpers/test_locale.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:au_reader/core/constants/api_endpoints.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/auth/screens/login_screen.dart';
import 'package:au_reader/features/auth/widgets/forgot_password_sheet.dart';

/// ─── Fakes ──────────────────────────────────────────────────────────────────
/// Pola mocking sama persis dengan google_auth_flow_test.dart: AuthProvider
/// diberi AuthApi palsu lewat seam-nya, tidak ada request jaringan sungguhan.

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
    this.forgotPassword,
    this.throwSocketOn = const {},
  });

  /// Respons POST forgot-password; bisa diganti di tengah test untuk
  /// membuktikan alur "Coba lagi" (gagal lalu sukses). GET google/config
  /// selalu menjawab enabled:false supaya tombol Google tidak ikut tampil.
  ApiResponse? forgotPassword;

  /// Endpoint yang melempar SocketException (server tidak terjangkau).
  final Set<String> throwSocketOn;

  /// Kalau diisi, POST forgot-password menunggu completer ini alih-alih
  /// langsung menjawab - dipakai menangkap state loading di sheet.
  Completer<ApiResponse>? forgotPasswordGate;

  final List<_Call> calls = [];
  int realtimeConnects = 0;

  @override
  Future<ApiResponse> get(
    String endpoint, {
    Map<String, dynamic>? queryParams,
  }) async {
    calls.add(_Call('GET', endpoint, null));
    if (endpoint == ApiEndpoints.googleConfig) {
      return _ok({'enabled': false});
    }
    throw StateError('tidak dipakai test ini: GET $endpoint');
  }

  @override
  Future<ApiResponse> post(String endpoint, {Map<String, dynamic>? body}) async {
    calls.add(_Call('POST', endpoint, body));
    if (throwSocketOn.contains(endpoint)) throw SocketException('no server');
    if (endpoint == ApiEndpoints.forgotPassword) {
      final gate = forgotPasswordGate;
      if (gate != null) return gate.future;
      final res = forgotPassword;
      if (res == null) {
        throw StateError('FakeAuthApi tidak punya respons untuk POST $endpoint');
      }
      return res;
    }
    throw StateError('tidak dipakai test ini: POST $endpoint');
  }

  @override
  Future<ApiResponse> put(String endpoint, {Map<String, dynamic>? body}) async {
    throw StateError('tidak dipakai test ini: PUT $endpoint');
  }

  @override
  void connectRealtime() => realtimeConnects++;

  List<_Call> resetCalls() => calls
      .where((c) => c.method == 'POST' && c.endpoint == ApiEndpoints.forgotPassword)
      .toList();
}

/// Pesan seragam kontrak backend untuk 200 (anti-enumeration): sama persis
/// baik email terdaftar maupun tidak.
const _uniformMessage =
    'Jika email ini terdaftar, link reset password sudah dikirim. '
    'Cek inbox atau folder spam kamu.';

const _networkMessage =
    'Tidak dapat terhubung ke server. Periksa koneksi internet kamu, '
    'lalu coba lagi.';

/// Bentuk envelope backend Go: {success, message, data:{...}}.
ApiResponse _ok(Map<String, dynamic> data) => ApiResponse(
  success: true,
  message: 'Success',
  data: {'success': true, 'message': 'Success', 'data': data},
  statusCode: 200,
);

ApiResponse _resetOk() => ApiResponse(
  success: true,
  message: _uniformMessage,
  data: {'success': true, 'message': _uniformMessage},
  statusCode: 200,
);

ApiResponse _err(int status, String message) => ApiResponse(
  success: false,
  message: message,
  data: {'success': false, 'message': message},
  statusCode: status,
);

void main() {
  setUp(setIndonesianTestPreferences);
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  final providers = <AuthProvider>[];

  AuthProvider makeProvider(_FakeAuthApi api) {
    final provider = AuthProvider(http: api);
    providers.add(provider);
    return provider;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{'pref_language_code': 'id', });
    prefs = await SharedPreferences.getInstance();
    // ApiService singleton menyimpan token in-memory + di prefs; reset supaya
    // tiap test mulai bersih (sama seperti app yang baru dibuka).
    await ApiService().clearToken();
    await prefs.clear();
    await prefs.setString('pref_language_code', 'id');
  });

  tearDown(() async {
    for (final provider in providers) {
      provider.dispose();
    }
    providers.clear();
    ApiService.onForceLogout = null;
    await ApiService().clearToken();
  });

  group('ApiEndpoints.forgotPassword', () {
    test('relative, tanpa leading slash, sesuai kontrak', () {
      expect(ApiEndpoints.forgotPassword, 'auth/forgot-password');
      expect(ApiEndpoints.forgotPassword.startsWith('/'), isFalse);
    });
  });

  group('AuthProvider.requestPasswordReset()', () {
    test('200 => success:true + pesan seragam; POST {email} sudah di-trim', () async {
      final api = _FakeAuthApi(forgotPassword: _resetOk());
      final provider = makeProvider(api);

      final result = await provider.requestPasswordReset(
        '  reader@example.com  ',
      );

      expect(result.success, isTrue);
      expect(result.message, _uniformMessage);
      expect(api.resetCalls().single.body, {'email': 'reader@example.com'});
    });

    test('200 tidak mengubah state sesi sama sekali (bukan login)', () async {
      final api = _FakeAuthApi(forgotPassword: _resetOk());
      final provider = makeProvider(api);

      await provider.requestPasswordReset('reader@example.com');

      expect(provider.isLoggedIn, isFalse);
      expect(provider.token, isNull);
      expect(provider.errorMessage, isNull);
      expect(provider.isLoading, isFalse);
      expect(api.realtimeConnects, 0);
      expect(prefs.getString('auth_token'), isNull);
      expect(prefs.getString('auth_user'), isNull);
    });

    test('503 => success:false dengan pesan backend apa adanya', () async {
      final api = _FakeAuthApi(
        forgotPassword: _err(
          503,
          'Fitur reset password belum dikonfigurasi di server.',
        ),
      );
      final provider = makeProvider(api);

      final result = await provider.requestPasswordReset('reader@example.com');

      expect(result.success, isFalse);
      expect(
        result.message,
        'Fitur reset password belum dikonfigurasi di server.',
      );
    });

    test('422 => success:false dengan pesan validasi pertama', () async {
      final api = _FakeAuthApi(
        forgotPassword: ApiResponse(
          success: false,
          message: 'The given data was invalid.',
          data: {
            'success': false,
            'message': 'The given data was invalid.',
            'errors': {
              'email': ['Format email tidak valid.'],
            },
          },
          statusCode: 422,
        ),
      );
      final provider = makeProvider(api);

      final result = await provider.requestPasswordReset('bukan-email');

      expect(result.success, isFalse);
      expect(result.message, 'Format email tidak valid.');
    });

    test('429 => success:false dengan pesan rate limit backend', () async {
      final api = _FakeAuthApi(
        forgotPassword: _err(
          429,
          'Terlalu banyak permintaan. Coba lagi beberapa menit lagi.',
        ),
      );
      final provider = makeProvider(api);

      final result = await provider.requestPasswordReset('reader@example.com');

      expect(result.success, isFalse);
      expect(
        result.message,
        'Terlalu banyak permintaan. Coba lagi beberapa menit lagi.',
      );
    });

    test('SocketException => success:false pesan jaringan, tidak melempar', () async {
      final api = _FakeAuthApi(
        throwSocketOn: {ApiEndpoints.forgotPassword},
      );
      final provider = makeProvider(api);

      final result = await provider.requestPasswordReset('reader@example.com');

      expect(result.success, isFalse);
      expect(result.message, _networkMessage);
      expect(provider.isLoggedIn, isFalse);
    });

    test('kegagalan jaringan ala ApiService (data null) => pesan jaringan', () async {
      final api = _FakeAuthApi(
        forgotPassword: ApiResponse(
          success: false,
          message: 'Tidak bisa terhubung ke server. Periksa koneksimu lalu coba lagi.',
          statusCode: null,
        ),
      );
      final provider = makeProvider(api);

      final result = await provider.requestPasswordReset('reader@example.com');

      expect(result.success, isFalse);
      expect(result.message, _networkMessage);
    });

    test('email kosong/spasi => success:false tanpa POST', () async {
      final api = _FakeAuthApi(forgotPassword: _resetOk());
      final provider = makeProvider(api);

      final result = await provider.requestPasswordReset('   ');

      expect(result.success, isFalse);
      expect(result.message, isNotEmpty);
      expect(api.resetCalls(), isEmpty);
    });
  });

  group('ForgotPasswordSheet di LoginScreen', () {
    // LoginScreen di-pump utuh dengan textScaler kecil, persis pola
    // google_auth_flow_test.dart: font test (Ahem) jauh lebih lebar dari
    // Roboto sehingga tanpa clamp baris footer layar lama overflow.
    Future<void> pumpLogin(WidgetTester tester, AuthProvider provider) async {
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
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
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder sheetEmailField() => find.descendant(
      of: find.byType(ForgotPasswordSheet),
      matching: find.byType(TextFormField),
    );

    Future<void> openSheet(WidgetTester tester) async {
      await tester.tap(find.text('Lupa kata sandi?'));
      await tester.pumpAndSettle();
    }

    testWidgets('tombol Lupa password? ada di layar login, rata kanan', (tester) async {
      final api = _FakeAuthApi();
      await pumpLogin(tester, makeProvider(api));

      final button = find.text('Lupa kata sandi?');
      expect(button, findsOneWidget);
      // Rata kanan: posisi tombol jelas di kanan tengah form.
      final passwordLabel = find.text('Kata Sandi');
      expect(
        tester.getTopLeft(button).dx,
        greaterThan(tester.getCenter(passwordLabel).dx),
      );
      expect(api.resetCalls(), isEmpty);
    });

    testWidgets('tap membuka sheet: judul, penjelasan, field email, tombol kirim', (tester) async {
      final api = _FakeAuthApi();
      await pumpLogin(tester, makeProvider(api));

      await openSheet(tester);

      expect(find.byType(ForgotPasswordSheet), findsOneWidget);
      expect(find.text('Atur Ulang Kata Sandi'), findsOneWidget);
      expect(
        find.text(
          'Masukkan email akun kamu. Kami akan mengirim link untuk membuat '
          'password baru.',
        ),
        findsOneWidget,
      );
      expect(sheetEmailField(), findsOneWidget);
      expect(find.text('Kirim Link Reset'), findsOneWidget);
      // Tidak ada form password baru in-app.
      expect(find.text('Kata Sandi Baru'), findsNothing);
    });

    testWidgets('email dari layar login ter-prefill ke sheet', (tester) async {
      final api = _FakeAuthApi();
      await pumpLogin(tester, makeProvider(api));

      await tester.enterText(
        find.byType(TextFormField).first,
        'reader@example.com',
      );
      await openSheet(tester);

      expect(
        tester.widget<TextFormField>(sheetEmailField()).controller!.text,
        'reader@example.com',
      );
    });

    testWidgets('submit POST auth/forgot-password {email}; sukses menampilkan Cek email kamu + pesan seragam', (tester) async {
      final api = _FakeAuthApi(forgotPassword: _resetOk());
      await pumpLogin(tester, makeProvider(api));

      await openSheet(tester);
      await tester.enterText(sheetEmailField(), 'reader@example.com');
      await tester.tap(find.text('Kirim Link Reset'));
      await tester.pumpAndSettle();

      expect(api.resetCalls().single.body, {'email': 'reader@example.com'});
      expect(find.text('Cek email kamu'), findsOneWidget);
      expect(find.text(_uniformMessage), findsOneWidget);
      expect(find.byIcon(Icons.mark_email_read_outlined), findsOneWidget);
      // Catatan folder spam tetap ada.
      expect(find.textContaining('spam'), findsWidgets);
      // Anti-enumeration: tidak boleh ada teks yang membocorkan keberadaan akun.
      expect(find.textContaining('tidak terdaftar'), findsNothing);

      // Tutup menutup sheet.
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();
      expect(find.byType(ForgotPasswordSheet), findsNothing);
    });

    testWidgets('503 menampilkan pesan backend; Coba lagi kembali ke form dengan email tetap terisi', (tester) async {
      final api = _FakeAuthApi(
        forgotPassword: _err(
          503,
          'Fitur reset password belum dikonfigurasi di server.',
        ),
      );
      await pumpLogin(tester, makeProvider(api));

      await openSheet(tester);
      await tester.enterText(sheetEmailField(), 'reader@example.com');
      await tester.tap(find.text('Kirim Link Reset'));
      await tester.pumpAndSettle();

      expect(
        find.text('Fitur reset password belum dikonfigurasi di server.'),
        findsOneWidget,
      );
      expect(find.text('Coba Lagi'), findsOneWidget);
      expect(find.text('Cek email kamu'), findsNothing);

      // Coba lagi => kembali ke form, email tidak hilang.
      await tester.tap(find.text('Coba Lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Kirim Link Reset'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(sheetEmailField()).controller!.text,
        'reader@example.com',
      );

      // Retry setelah backend pulih => sukses, POST kedua terkirim.
      api.forgotPassword = _resetOk();
      await tester.tap(find.text('Kirim Link Reset'));
      await tester.pumpAndSettle();
      expect(api.resetCalls().length, 2);
      expect(find.text('Cek email kamu'), findsOneWidget);
      expect(find.text(_uniformMessage), findsOneWidget);
    });

    testWidgets('429 menampilkan pesan rate limit backend', (tester) async {
      final api = _FakeAuthApi(
        forgotPassword: _err(
          429,
          'Terlalu banyak permintaan. Coba lagi beberapa menit lagi.',
        ),
      );
      await pumpLogin(tester, makeProvider(api));

      await openSheet(tester);
      await tester.enterText(sheetEmailField(), 'reader@example.com');
      await tester.tap(find.text('Kirim Link Reset'));
      await tester.pumpAndSettle();

      expect(
        find.text('Terlalu banyak permintaan. Coba lagi beberapa menit lagi.'),
        findsOneWidget,
      );
      expect(find.text('Coba Lagi'), findsOneWidget);
    });

    testWidgets('kegagalan jaringan (SocketException) menampilkan pesan jaringan + Coba lagi', (tester) async {
      final api = _FakeAuthApi(
        throwSocketOn: {ApiEndpoints.forgotPassword},
      );
      await pumpLogin(tester, makeProvider(api));

      await openSheet(tester);
      await tester.enterText(sheetEmailField(), 'reader@example.com');
      await tester.tap(find.text('Kirim Link Reset'));
      await tester.pumpAndSettle();

      expect(find.text(_networkMessage), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);
      expect(find.text('Cek email kamu'), findsNothing);

      await tester.tap(find.text('Coba Lagi'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(sheetEmailField()).controller!.text,
        'reader@example.com',
      );
    });

    testWidgets('kegagalan jaringan ala ApiService (ApiResponse tanpa data) menampilkan pesan jaringan', (tester) async {
      final api = _FakeAuthApi(
        forgotPassword: ApiResponse(
          success: false,
          message: 'Tidak bisa terhubung ke server. Periksa koneksimu lalu coba lagi.',
          statusCode: null,
        ),
      );
      await pumpLogin(tester, makeProvider(api));

      await openSheet(tester);
      await tester.enterText(sheetEmailField(), 'reader@example.com');
      await tester.tap(find.text('Kirim Link Reset'));
      await tester.pumpAndSettle();

      expect(find.text(_networkMessage), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);
    });

    testWidgets('loading state: spinner tampil dan tombol disabled selama request berjalan', (tester) async {
      final api = _FakeAuthApi();
      final gate = Completer<ApiResponse>();
      api.forgotPasswordGate = gate;
      await pumpLogin(tester, makeProvider(api));

      await openSheet(tester);
      await tester.enterText(sheetEmailField(), 'reader@example.com');
      await tester.tap(find.text('Kirim Link Reset'));
      await tester.pump();

      final submitButton = find.widgetWithText(ElevatedButton, 'Kirim Link Reset');
      // Saat loading label diganti spinner, jadi cari lewat tipe di dalam sheet.
      final sheetButton = find.descendant(
        of: find.byType(ForgotPasswordSheet),
        matching: find.byType(ElevatedButton),
      );
      expect(submitButton, findsNothing);
      expect(
        tester.widget<ElevatedButton>(sheetButton).onPressed,
        isNull,
      );
      expect(
        find.descendant(
          of: find.byType(ForgotPasswordSheet),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(api.resetCalls().length, 1);

      gate.complete(_resetOk());
      await tester.pumpAndSettle();

      expect(find.text('Cek email kamu'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ForgotPasswordSheet),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing,
      );
    });

    testWidgets('email kosong: validasi client menahan submit, tanpa POST', (tester) async {
      final api = _FakeAuthApi(forgotPassword: _resetOk());
      await pumpLogin(tester, makeProvider(api));

      await openSheet(tester);
      await tester.tap(find.text('Kirim Link Reset'));
      await tester.pumpAndSettle();

      expect(find.text('Email wajib diisi'), findsOneWidget);
      expect(api.resetCalls(), isEmpty);
      expect(find.text('Cek email kamu'), findsNothing);
    });
  });
}
