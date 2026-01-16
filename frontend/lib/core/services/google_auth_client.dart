import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../l10n/app_strings.dart';
import 'api_service.dart';

/// ─── GOOGLE SIGN-IN SEAM ────────────────────────────────────────────────────
///
/// Kontraknya tetap kecil: "berikan satu Google ID token, atau null kalau user
/// membatalkan / fitur belum tersedia". Implementasi asli ada di
/// [GoogleSignInAuthClient] (google_sign_in 7.x, Android); [UnconfiguredGoogleAuthClient]
/// tetap dipakai untuk test, desktop, dan sebagai default aman saat
/// `GOOGLE_CLIENT_ID` belum diisi.
///
/// Kontraknya sengaja kecil dan identik dengan yang ditawarkan Google:
/// "berikan saya satu Google ID token, atau null kalau user membatalkan /
/// plugin-nya belum ada". Selama kontrak ini tidak berubah, TIDAK ADA
/// perubahan kode yang dibutuhkan di `AuthProvider`, `LoginScreen`, maupun
/// `RegisterScreen` - cukup ganti objek defaultnya saja.
///
/// Cara mengganti dengan implementasi asli (urutan persis):
///
/// 1. Tambahkan dependensinya di `pubspec.yaml` (pilih SATU jalur):
///    * `google_sign_in: ^7.0.0` - pakai `GoogleSignIn.authenticate()` /
///      `requestIdToken()` bawaan plugin.
///    * `google_sign_in_android: ^7.0.0` saja (CredentialExtractor, tanpa
///      akun multi-login) - lebih ringan, cocok kalau cukup satu akun.
/// 2. Letakkan file kredensial Android dari Google Cloud Console (project yang
///    sama dengan yang dipakai backend memvalidasi audience) di:
///       `android/app/google-services.json`
///    Untuk iOS: `ios/Runner/GoogleService-Info.plist` + `CFBundleURLTypes`
///    berisi reversed client id di `ios/Runner/Info.plist`.
/// 3. Baru boleh uncomment satu baris plugin Gradle di
///    `android/app/build.gradle.kts` (blok `plugins { ... }`):
///       `id("com.google.gms.google-services")`
///    JEBAKAN: mengaktifkan plugin itu SEBELUM `google-services.json`
///    benar-benar ada membuat build Gradle gagal ("The Google Services Plugin
///    cannot function without a google-services.json file"). Jadi barisnya
///    harus tetap comment sampai file JSON-nya ada. File JSON dan baris Gradle
///    harus masuk commit yang sama.
/// 4. Tulis implementasinya, SAMBUNGKAN dengan kontrak yang sama:
///       class GoogleSignInAuthClient implements GoogleAuthClient {
///         @override
///         bool get isConfigured => clientId != null && clientId!.isNotEmpty;
///
///         @override
///         Future<String?> requestIdToken() async {
///           final account = await _googleSignIn.init().authorize();  // v7 API
///           return account?.idToken;               // null = user batal
///         }
///       }
///    Jangan lempar exception saat user menekan "Cancel": kembalikan null,
///    karena `AuthProvider.googleSignIn()` sudah memetakan null ke pesan
///    "dibatalkan".
/// 5. Samakan `GOOGLE_CLIENT_ID` di `.env` dengan client id yang diizinkan
///    backend (audience). Kalau beda, backend menolak token dan user melihat
///    error tanpa app-nya bisa berbuat apa-apa.
/// 6. Daftarkan provider token push (lihat `push_token_service.dart`) supaya
///    Firebase FCM ikut ter-registrasi begitu `google-services.json` ada.
///
/// Wiring-nya cuma satu baris (default-nya ada di [defaultGoogleAuthClient]):
///   `AuthProvider(googleAuthClient: GoogleSignInAuthClient())`
/// atau cukup ganti [defaultGoogleAuthClient] di `main()` sebelum provider
/// dibuat. Layar auth tidak perlu disentuh sama sekali.
abstract interface class GoogleAuthClient {
  /// True hanya kalau kredensial ada DAN build ini benar-benar bisa meminta
  /// token. `false` berarti [requestIdToken] tidak akan pernah menghasilkan
  /// token dan UI boleh menyembunyikan tombolnya.
  bool get isConfigured;

  /// Google ID token untuk backend, atau `null` saat unavailable/dibatalkan.
  /// Melempar [GoogleAuthFailure] bila terjadi kegagalan konfigurasi atau SDK
  /// yang perlu dilaporkan ke user.
  Future<String?> requestIdToken();
}

/// Kegagalan Google Sign-In yang bukan pembatalan oleh user.
class GoogleAuthFailure implements Exception {
  final String _rawMessage;
  const GoogleAuthFailure(this._rawMessage);

  String get message =>
      AppStrings.translateServerMessage(_rawMessage, ApiService.languageCode);

  @override
  String toString() => message;
}

/// Fallback client id dari bundle sebelum konfigurasi backend tersedia.
const String googleClientIdEnvKey = 'GOOGLE_CLIENT_ID';

/// Override debug-only: paksa tombol Google tetap tampil walau backend masih
/// menjawab `enabled: false`. Berguna untuk menata layout layar auth tanpa
/// kredensial. Tombol yang muncul karena override tetap akan memanggil
/// backend, jadi kalau server bilang disabled user melihat pesan "belum
/// diaktifkan" - tidak ada login palsu yang bisa terjadi.
const String googleAuthForceButtonEnvKey = 'GOOGLE_AUTH_FORCE_BUTTON';

/// Baca satu nilai dari `.env` dengan aman.
///
/// [dotenv] melempar `NotInitializedError` kalau `dotenv.load()` belum jalan
/// (unit test, atau kode yang tersentuh sebelum `main()` selesai). Semua
/// pemanggil di file ini harus tetap hidup tanpa `.env`, jadi kegagalan
/// dianggap "belum dikonfigurasi", bukan exception.
String? googleEnvValue(String key) {
  try {
    if (!dotenv.isInitialized) return null;
    final value = dotenv.env[key];
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  } catch (_) {
    return null;
  }
}

bool _envFlagIsTrue(String key) {
  final value = googleEnvValue(key)?.toLowerCase();
  return value == '1' || value == 'true' || value == 'yes';
}

/// Tombol Google boleh tampil tidak? Backend adalah penjaga utama (lihat
/// `AuthProvider.googleSignInEnabled`); override ini hanya untuk development.
bool get googleAuthButtonDebugOverride =>
    _envFlagIsTrue(googleAuthForceButtonEnvKey);

/// Implementasi asli untuk Android memakai google_sign_in 7.x.
///
/// Client id yang dipakai adalah **web/OAuth client** (`GOOGLE_CLIENT_ID`).
/// Di Android nilainya dikirim sebagai `serverClientId`, sehingga ID token yang
/// diterbitkan memiliki `aud` = client id tersebut - persis yang divalidasi
/// backend. Client id Android di `google-services.json` hanya dipakai Play
/// Services untuk mengizinkan paket + SHA-1, bukan sebagai audience token.
///
/// iOS belum diaktifkan: butuh `GoogleService-Info.plist` dan client id iOS.
class GoogleSignInAuthClient implements GoogleAuthClient {
  GoogleSignInAuthClient({
    this.initializationTimeout = const Duration(seconds: 30),
    this.authenticationTimeout = const Duration(seconds: 90),
  });

  final Duration initializationTimeout;
  final Duration authenticationTimeout;

  bool _initialized = false;
  String? _initializedClientId;
  String? _serverClientIdOverride;
  Future<void>? _initFuture;
  Future<GoogleSignInAccount>? _nativeAuthentication;
  bool _requestInProgress = false;

  void updateServerClientId(String? clientId) {
    final trimmed = clientId?.trim();
    final next = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    if (_serverClientIdOverride == next) return;
    _serverClientIdOverride = next;
    final resolved = _clientId;
    if (_initialized && resolved != null && resolved != _initializedClientId) {
      _initialized = false;
    }
  }

  String? get _clientId =>
      _serverClientIdOverride ?? googleEnvValue(googleClientIdEnvKey);

  @override
  bool get isConfigured {
    if (_clientId == null || kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android;
  }

  @override
  Future<String?> requestIdToken() async {
    final clientId = _clientId;
    if (clientId == null || !isConfigured) return null;
    if (_requestInProgress || _nativeAuthentication != null) {
      throw const GoogleAuthFailure(
        'Proses Google sebelumnya belum selesai. Tutup pilihan akun jika masih terbuka, atau gunakan email dan kata sandi.',
      );
    }
    _requestInProgress = true;

    try {
      await _ensureInitialized(clientId).timeout(initializationTimeout);
      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        debugPrint('[google_auth] platform tidak mendukung authenticate()');
        throw const GoogleAuthFailure(
          'Login Google tidak didukung pada perangkat ini.',
        );
      }

      final pending = GoogleSignIn.instance.authenticate();
      _nativeAuthentication = pending;
      void clearPending() {
        if (identical(_nativeAuthentication, pending)) {
          _nativeAuthentication = null;
        }
      }

      // A Dart timeout cannot cancel Android's native account picker. Keep its
      // operation guarded until completion; never start a second native call.
      unawaited(
        pending.then<void>(
          (_) => clearPending(),
          onError: (Object _, StackTrace _) => clearPending(),
        ),
      );
      final account = await pending.timeout(authenticationTimeout);
      final token = account.authentication.idToken?.trim();
      if (token == null || token.isEmpty) {
        throw const GoogleAuthFailure(
          'Token Google tidak diterima. Silakan coba lagi.',
        );
      }
      return token;
    } on GoogleSignInException catch (e) {
      final desc = (e.description ?? '').trim();
      final lowerDesc = desc.toLowerCase();
      debugPrint(
        '[google_auth] sign-in ${e.code.name}${desc.isEmpty ? '' : ': $desc'}',
      );
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      if (e.code == GoogleSignInExceptionCode.interrupted) {
        throw const GoogleAuthFailure(
          'Proses login Google terputus. Silakan pilih akun lagi atau gunakan email dan kata sandi.',
        );
      }
      if (e.code == GoogleSignInExceptionCode.clientConfigurationError ||
          e.code == GoogleSignInExceptionCode.providerConfigurationError) {
        throw const GoogleAuthFailure(
          'Konfigurasi Google Sign-In Android belum lengkap (periksa OAuth Client / SHA-1).',
        );
      }
      if (lowerDesc.contains('no credential') ||
          lowerDesc.contains('28444') ||
          lowerDesc.contains('developer console') ||
          lowerDesc.contains('cannot find a matching credential')) {
        throw const GoogleAuthFailure(
          'Akun Google tidak tersedia atau sertifikat SHA-1 / OAuth Android belum cocok. Pastikan akun Google aktif di perangkat, atau gunakan email dan kata sandi.',
        );
      }
      throw GoogleAuthFailure(
        'Gagal masuk dengan Google (${e.code.name}). Silakan coba lagi.',
      );
    } on TimeoutException {
      throw const GoogleAuthFailure(
        'Login Google belum selesai. Periksa koneksi, tutup pilihan akun jika masih terbuka, lalu coba lagi.',
      );
    } on UnsupportedError {
      throw const GoogleAuthFailure(
        'Login Google belum didukung pada perangkat ini.',
      );
    } on GoogleAuthFailure {
      rethrow;
    } catch (_) {
      throw const GoogleAuthFailure(
        'Terjadi kendala saat membuka login Google. Silakan coba lagi.',
      );
    } finally {
      _requestInProgress = false;
    }
  }

  Future<void> _ensureInitialized(String clientId) {
    if (_initialized && _initializedClientId == clientId) {
      return Future<void>.value();
    }
    return _initFuture ??= _initialize(clientId);
  }

  Future<void> _initialize(String clientId) async {
    try {
      await GoogleSignIn.instance.initialize(serverClientId: clientId);
      _initialized = true;
      _initializedClientId = clientId;
    } finally {
      // Kegagalan init boleh dicoba lagi pada tap berikutnya.
      _initFuture = null;
    }
  }
}

/// Implementasi sementara: tidak ada kredensial, tidak ada plugin, tidak ada
/// token. Semua perilaku sengaja "false/null" supaya pemanggilnya otomatis
/// jatuh ke jalur "fitur ini belum aktif".
class UnconfiguredGoogleAuthClient implements GoogleAuthClient {
  const UnconfiguredGoogleAuthClient();

  /// Client id dari `.env` (boleh null). Hanya dipakai untuk mencetak hint;
  /// keberadaannya TIDAK membuat client ini jadi bisa menghasilkan token.
  String? get clientId => googleEnvValue(googleClientIdEnvKey);

  @override
  bool get isConfigured => false;

  @override
  Future<String?> requestIdToken() async {
    if (kDebugMode) {
      debugPrint(googleAuthSeamHint(clientId: clientId));
    }
    return null;
  }
}

/// Satu baris hint yang menunjuk ke seam-nya, bukan ke tempat lain.
String googleAuthSeamHint({String? clientId}) {
  final configured = clientId != null && clientId.isNotEmpty;
  return '[google_auth] Google sign-in belum diimplementasikan di build ini: '
      'isi `requestIdToken()` pada kelas GoogleAuthClient baru di '
      'lib/core/services/google_auth_client.dart '
      '${configured ? '(GOOGLE_CLIENT_ID sudah ada di .env: $clientId)' : '(tambahkan GOOGLE_CLIENT_ID ke .env)'}.';
}

/// Default yang dipakai `AuthProvider` kalau tidak ada yang meng-inject.
const GoogleAuthClient defaultGoogleAuthClient = UnconfiguredGoogleAuthClient();
