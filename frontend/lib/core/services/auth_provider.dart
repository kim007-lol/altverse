import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'api_service.dart';
import 'google_auth_client.dart';
import 'push_token_service.dart';
import 'session_storage.dart';
import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../constants/api_endpoints.dart';
import '../utils/user_message.dart';

/// Singleton ApiService instance for token sync
final _api = ApiService();

/// Seam HTTP untuk [AuthProvider].
///
/// Provider ini aslinya memanggil method statik [ApiService] langsung, yang
/// tidak bisa dipalsukan di test. Semuanya sekarang lewat interface kecil ini;
/// default-nya ([ApiServiceAuthApi]) meneruskan 1:1 ke [ApiService] sehingga
/// perilaku produksi tidak berubah sedikit pun, sementara test cukup inject
/// objek palsu tanpa jaringan.
///
/// [connectRealtime] sengaja ikut masuk seam: ia adalah bagian dari "sesi baru
/// terbentuk" (WebSocketService().connect()) dan test tidak boleh membuka
/// socket sungguhan.
abstract class AuthApi {
  Future<ApiResponse> get(String endpoint, {Map<String, dynamic>? queryParams});
  Future<ApiResponse> post(String endpoint, {Map<String, dynamic>? body});
  Future<ApiResponse> put(String endpoint, {Map<String, dynamic>? body});
  void connectRealtime();
}

class ApiServiceAuthApi implements AuthApi {
  const ApiServiceAuthApi();

  @override
  Future<ApiResponse> get(
    String endpoint, {
    Map<String, dynamic>? queryParams,
  }) => ApiService.get(
    endpoint,
    queryParams: queryParams,
    forceRefresh: endpoint == ApiEndpoints.me,
  );

  @override
  Future<ApiResponse> post(String endpoint, {Map<String, dynamic>? body}) =>
      ApiService.post(endpoint, body: body);

  @override
  Future<ApiResponse> put(String endpoint, {Map<String, dynamic>? body}) =>
      ApiService.put(endpoint, body: body);

  @override
  void connectRealtime() {}
}

class AuthProvider extends ChangeNotifier {
  bool _isLoading = false;
  bool _authenticationInFlight = false;
  int _authAttemptVersion = 0;
  String? _googleSignInProgress;
  bool _deletingAccount = false;
  bool _isLoggedIn = false;
  bool _isGuestMode = false;
  int _sessionVersion = 0;
  String? _token;
  Map<String, dynamic>? _user;
  String? _errorMessage;
  ThemeMode _themeMode = ThemeMode.light;
  AppThemePreset _designPreset = AppThemePreset.popPanel;
  Color _primaryColor = AppTheme.signatureAccent(
    AppThemePreset.popPanel,
    Brightness.light,
  );
  Locale _locale = const Locale('en');
  bool _hasLocalLanguageOverride = false;

  /// Transport HTTP (default: ApiService asli).
  final AuthApi _http;

  /// Seam token Google. Defaultnya [UnconfiguredGoogleAuthClient] - lihat
  /// `google_auth_client.dart` untuk cara menggantinya.
  final GoogleAuthClient _googleAuthClient;
  final AuthPushLifecycle? _pushLifecycle;
  final Duration _googleRequestTimeout;
  final Duration _authRequestTimeout;

  bool _googleAuthEnabledOnServer = false;
  bool _googleAuthConfigChecked = false;
  bool _lastGoogleNewAccount = false;
  bool _lastGoogleSignupRequired = false;
  bool _googleLinked = false;
  String? _googleClientId;
  String? _googleLinkedEmail;

  AuthProvider({
    GoogleAuthClient? googleAuthClient,
    AuthApi? http,
    AuthPushLifecycle? pushLifecycle,
    Duration googleRequestTimeout = const Duration(minutes: 2),
    Duration authRequestTimeout = const Duration(seconds: 40),
  }) : _googleAuthClient = googleAuthClient ?? defaultGoogleAuthClient,
       _pushLifecycle = pushLifecycle,
       _googleRequestTimeout = googleRequestTimeout,
       _authRequestTimeout = authRequestTimeout,
       _http = http ?? const ApiServiceAuthApi() {
    timeago.setLocaleMessages('id', timeago.IdMessages());
    timeago.setLocaleMessages('en', timeago.EnMessages());
    timeago.setDefaultLocale(_locale.languageCode);
    ApiService.setLanguageCode(_locale.languageCode);
    _loadLocalTheme();
    // Expired credentials must be cleared locally. Calling logout() here
    // sends another authenticated request and can recursively trigger a 401.
    ApiService.onForceLogout = () {
      if (_token != null || _isLoggedIn) {
        unawaited(_clearSession());
      }
    };
  }

  // Getters
  bool get isLoading => _isLoading;
  String? get googleSignInProgress => _googleSignInProgress;
  bool get isLoggedIn => _isLoggedIn;
  bool get isGuestMode => _isGuestMode && !_isLoggedIn;

  /// Enters read-only guest browsing mode without authentication.
  void enterGuestMode() {
    if (_isLoggedIn) return;
    if (!_isGuestMode) {
      _isGuestMode = true;
      notifyListeners();
    }
  }

  /// Exits guest browsing mode (for example when returning to auth flows).
  void exitGuestMode() {
    if (_isGuestMode) {
      _isGuestMode = false;
      notifyListeners();
    }
  }
  String? get token => _token;
  Map<String, dynamic>? get user => _user;
  String? get errorMessage => _errorMessage;
  String get role => _user?['role'] ?? 'reader';
  String get userName => _user?['name'] ?? 'User';
  String get userEmail => _user?['email'] ?? '';
  Color get primaryColor => _primaryColor;
  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  AppThemePreset get designPreset => _designPreset;
  Locale get locale => _locale;
  String get languageCode => _locale.languageCode;
  AppStrings get strings => AppStrings.forCode(languageCode);

  // ─── Google sign-in ───

  /// Client id yang dilaporkan backend (informasi belaka; app tidak memvalidasi
  /// token sendiri, itu tugas server).
  String? get googleClientId => _googleClientId;

  /// Sudah pernah tanya backend? Dipakai untuk tidak mengulang GET config tiap
  /// tombol ditekan.
  bool get googleAuthConfigChecked => _googleAuthConfigChecked;

  /// Apakah backend mengaktifkan Google sign-in (hasil GET terakhir).
  bool get googleAuthEnabledOnServer => _googleAuthEnabledOnServer;

  /// Apakah akun ini sudah ditautkan ke Google.
  bool get googleLinked => _googleLinked;

  /// Email Google yang tertaut (jika tersedia).
  String? get googleLinkedEmail => _googleLinkedEmail;

  /// True jika Google sign-in terakhir baru saja membuat akun baru dan belum
  /// memilih peran di `/role-choice`.
  bool get lastGoogleNewAccount => _lastGoogleNewAccount;

  /// True jika Google sign-in dengan `signup: false` ditolak karena akun belum
  /// terdaftar sehingga layar login dapat menawarkan tombol menuju `/register`.
  bool get lastGoogleSignupRequired => _lastGoogleSignupRequired;

  void clearGoogleNewAccount() {
    if (_lastGoogleNewAccount) {
      _lastGoogleNewAccount = false;
      notifyListeners();
    }
  }

  /// Gerbang tampilan tombol Google di layar auth.
  ///
  /// Backend adalah pemilik kebenaran (`GET auth/google/config -> enabled`).
  /// Override `.env` (`GOOGLE_AUTH_FORCE_BUTTON=true`) hanya memaksa tombolnya
  /// tampil supaya layout bisa digarap sebelum kredensial ada; menekan tombol
  /// itu tetap lewat [googleSignIn] dan tetap kena gerbang backend, jadi tidak
  /// ada login "palsu" yang bisa terjadi.
  bool get googleSignInEnabled =>
      (_googleAuthEnabledOnServer && _googleAuthClient.isConfigured) ||
      googleAuthButtonDebugOverride;

  /// Tanya backend apakah Google sign-in aktif.
  ///
  /// Kegagalan (404 karena route belum ada, server mati, JSON aneh) BUKAN
  /// jawaban: tombol tetap tersembunyi tanpa dialog, tetapi hasilnya tidak
  /// di-cache. Dengan begitu satu kali offline saat layar login dibuka tidak
  /// mematikan tombol Google untuk seluruh sesi - percobaan berikutnya (layar
  /// dibuka lagi, atau [googleSignIn] dipanggil) bertanya ulang ke server.
  Future<bool> refreshGoogleAuthConfig() async {
    // null = server tidak memberi jawaban; jangan menimpa jawaban terakhir.
    bool? enabled;
    String? clientId;
    try {
      final response = await _http
          .get(ApiEndpoints.googleConfig)
          .timeout(_authRequestTimeout);
      if (response.success) {
        final payload = _payload(response.data);
        enabled = _isTruthy(payload['enabled']);
        final rawId = payload['client_id'];
        if (rawId is String && rawId.trim().isNotEmpty) clientId = rawId.trim();
      }
    } catch (_) {
      // Offline / endpoint belum ada: biarkan jawaban terakhir (bila ada) berlaku.
    }
    if (enabled != null) {
      _googleAuthEnabledOnServer = enabled;
      _googleClientId = clientId;
      if (_googleAuthClient is GoogleSignInAuthClient) {
        _googleAuthClient.updateServerClientId(clientId);
      }
      _googleAuthConfigChecked = true;
      notifyListeners();
    }
    return _googleAuthEnabledOnServer;
  }

  /// Login dengan Google.
  ///
  /// Alur: (a) tanya backend `GET auth/google/config` - kalau `enabled` false,
  /// berhenti di sini dengan pesan yang jelas; (b) minta Google ID token lewat
  /// [GoogleAuthClient] (seam); (c) `POST auth/google` bertukar ID token dengan
  /// session; (d) simpan sesi lewat [_persistSession] - jalur yang SAMA persis
  /// dengan [login], termasuk WebSocket.
  Future<bool> googleSignIn({bool? signup, bool acceptedTerms = false}) async {
    if (_authenticationInFlight) return false;
    if (signup == true && !acceptedTerms) {
      _errorMessage = strings.tr(
        'Please confirm your age and accept the Terms of Service before creating an account.',
        'Centang persetujuan usia dan syarat layanan sebelum membuat akun.',
      );
      notifyListeners();
      return false;
    }
    final attempt = ++_authAttemptVersion;
    final sessionVersion = _sessionVersion;
    _authenticationInFlight = true;
    _isLoading = true;
    _googleSignInProgress = strings.tr(
      'Opening Google account chooser...',
      'Membuka pilihan akun Google...',
    );
    _errorMessage = null;
    _lastGoogleNewAccount = false;
    _lastGoogleSignupRequired = false;
    notifyListeners();

    try {
      // (a) Gerbang server. Jangan pakai cache kalau belum pernah tanya.
      final enabled = _googleAuthConfigChecked
          ? _googleAuthEnabledOnServer
          : await refreshGoogleAuthConfig();
      if (attempt != _authAttemptVersion || sessionVersion != _sessionVersion) {
        return false;
      }
      if (!enabled) {
        _errorMessage = _googleAuthConfigChecked
            ? strings.tr(
                'Google Sign-In is not enabled. Please sign in with email and password.',
                'Login Google belum diaktifkan. Gunakan email dan kata sandi.',
              )
            : strings.tr(
                'Unable to load Google Sign-In settings. Check your connection and try again.',
                'Pengaturan login Google belum dapat dimuat. Periksa koneksi lalu coba lagi.',
              );
        notifyListeners();
        return false;
      }

      if (!_googleAuthClient.isConfigured) {
        _errorMessage = strings.tr(
          'Google Sign-In is not available on this device.',
          'Login Google belum tersedia pada perangkat ini.',
        );
        notifyListeners();
        return false;
      }

      // (b) Client siap, jadi token null berarti user membatalkan.
      final idToken = await _googleAuthClient.requestIdToken().timeout(
        _googleRequestTimeout,
      );
      if (attempt != _authAttemptVersion || sessionVersion != _sessionVersion) {
        return false;
      }
      if (idToken == null || idToken.trim().isEmpty) {
        _errorMessage = strings.tr(
          'Google Sign-In was not completed. Please select an account again or use email and password.',
          'Login Google belum diselesaikan. Silakan pilih akun lagi atau gunakan email dan kata sandi.',
        );
        return false;
      }

      // (c) Tukar ID token dengan session (backend yang memverifikasi token).
      _googleSignInProgress = strings.tr(
        'Verifying Google account...',
        'Memverifikasi akun Google...',
      );
      notifyListeners();
      final response = await _http
          .post(
            ApiEndpoints.googleSignIn,
            body: {
              'id_token': idToken,
              'signup': ?signup,
              if (acceptedTerms) 'tos_accepted': true,
              if (acceptedTerms) 'age_confirmed': true,
            },
          )
          .timeout(_authRequestTimeout);
      if (attempt != _authAttemptVersion || sessionVersion != _sessionVersion) {
        return false;
      }
      final data = response.data;

      if (response.success) {
        // (d) Persis jalur login email/password: satu tempat persist sesi.
        final payload = _payload(data);
        _lastGoogleNewAccount = _isTruthy(payload['new_account']);
        _googleSignInProgress = strings.tr(
          'Setting up your account...',
          'Menyiapkan akunmu...',
        );
        notifyListeners();
        await _persistSession(payload, applyServerTheme: true);
        notifyListeners();
        return attempt == _authAttemptVersion && _isLoggedIn;
      } else {
        final errorCode = data is Map ? data['code']?.toString() : null;
        final resolved = data == null
            ? userMessage(response)
            : _extractError(data is Map<String, dynamic> ? data : {});
        _lastGoogleSignupRequired =
            response.statusCode == 403 &&
            signup == false &&
            (errorCode == 'signup_required' ||
                resolved.toLowerCase().contains('belum terdaftar') ||
                resolved.toLowerCase().contains('not registered'));
        _errorMessage = resolved;
        notifyListeners();
        return false;
      }
    } on GoogleAuthFailure catch (e) {
      if (attempt != _authAttemptVersion) return false;
      _errorMessage = AppStrings.translateServerMessage(e.message, languageCode);
      notifyListeners();
      return false;
    } on SocketException {
      if (attempt != _authAttemptVersion) return false;
      _errorMessage = strings.networkOfflineMessage;
      notifyListeners();
      return false;
    } on TimeoutException {
      if (attempt != _authAttemptVersion) return false;
      _errorMessage = strings.tr(
        'Google Sign-In timed out. Check your connection and try again, or use email and password.',
        'Login Google belum selesai. Periksa koneksi lalu coba lagi, atau gunakan email dan kata sandi.',
      );
      notifyListeners();
      return false;
    } on FormatException {
      if (attempt != _authAttemptVersion) return false;
      _errorMessage = strings.tr(
        'Google session could not be saved. Please try signing in again.',
        'Sesi Google belum dapat disimpan. Silakan coba masuk lagi.',
      );
      notifyListeners();
      return false;
    } catch (_) {
      if (attempt != _authAttemptVersion) return false;
      _errorMessage = strings.tr(
        'Google Sign-In failed. Please try again or use email and password.',
        'Login Google belum berhasil. Silakan coba lagi atau gunakan email dan kata sandi.',
      );
      notifyListeners();
      return false;
    } finally {
      if (attempt == _authAttemptVersion) {
        _authenticationInFlight = false;
        _isLoading = false;
        _googleSignInProgress = null;
        notifyListeners();
      }
    }
  }

  /// Ambil status penautan akun Google dari server.
  Future<void> fetchGoogleLinkStatus() async {
    if (!_isLoggedIn) return;
    final sessionVersion = _sessionVersion;
    try {
      final response = await _http.get(ApiEndpoints.googleStatus);
      if (sessionVersion != _sessionVersion || !_isLoggedIn) return;
      if (response.success) {
        final payload = _payload(response.data);
        _googleLinked = _isTruthy(payload['linked']);
        final rawEmail = payload['email']?.toString().trim();
        _googleLinkedEmail = (rawEmail == null || rawEmail.isEmpty)
            ? null
            : rawEmail;
        notifyListeners();
      }
    } catch (_) {
      // Offline / gagal sementara: pertahankan state terakhir.
    }
  }

  /// Tautkan akun Google ke user yang sedang login.
  Future<bool> linkGoogleAccount() async {
    final sessionVersion = _sessionVersion;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final enabled = _googleAuthConfigChecked
          ? _googleAuthEnabledOnServer
          : await refreshGoogleAuthConfig();
      if (sessionVersion != _sessionVersion) return false;
      if (!enabled) {
        _errorMessage = strings.tr(
          'Google account linking is not enabled on the server.',
          'Tautan Google belum diaktifkan di server.',
        );
        notifyListeners();
        return false;
      }

      if (!_googleAuthClient.isConfigured) {
        _errorMessage = strings.tr(
          'Google account linking is not available on this device.',
          'Tautan Google belum tersedia pada perangkat ini.',
        );
        notifyListeners();
        return false;
      }

      final idToken = await _googleAuthClient.requestIdToken();
      if (sessionVersion != _sessionVersion) return false;
      if (idToken == null || idToken.trim().isEmpty) {
        return false;
      }

      final response = await _http.post(
        ApiEndpoints.googleLink,
        body: {'id_token': idToken},
      );
      if (sessionVersion != _sessionVersion) return false;
      final data = response.data;
      if (response.success) {
        final payload = _payload(data);
        _googleLinked = true;
        final rawEmail = payload['email']?.toString().trim();
        if (rawEmail != null && rawEmail.isNotEmpty) {
          _googleLinkedEmail = rawEmail;
        }
        notifyListeners();
        return true;
      } else {
        _errorMessage = data == null
            ? userMessage(response)
            : _extractError(data is Map<String, dynamic> ? data : {});
        notifyListeners();
        return false;
      }
    } on GoogleAuthFailure catch (e) {
      if (sessionVersion != _sessionVersion) return false;
      _errorMessage = AppStrings.translateServerMessage(e.message, languageCode);
      notifyListeners();
      return false;
    } on SocketException {
      if (sessionVersion != _sessionVersion) return false;
      _errorMessage = strings.networkOfflineMessage;
      notifyListeners();
      return false;
    } on TimeoutException {
      if (sessionVersion != _sessionVersion) return false;
      _errorMessage = strings.tr(
        'Connection timed out. Please try again.',
        'Koneksi timeout. Silakan coba lagi.',
      );
      notifyListeners();
      return false;
    } catch (e) {
      if (sessionVersion != _sessionVersion) return false;
      _errorMessage = strings.tr(
        'Failed to link Google account: ${e.toString()}',
        'Gagal menautkan Google: ${e.toString()}',
      );
      notifyListeners();
      return false;
    } finally {
      if (sessionVersion == _sessionVersion) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  static bool _isTruthy(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final v = value.trim().toLowerCase();
      return v == '1' || v == 'true' || v == 'yes' || v == 'on';
    }
    return false;
  }

  /// Register a new user
  Future<bool> register({
    required String name,
    required String username,
    required String email,
    required String password,
    required String passwordConfirmation,
    required String role,
    String? penName,
    String? bio,
    bool acceptedTerms = false,
  }) async {
    if (_authenticationInFlight) return false;
    if (!acceptedTerms) {
      _errorMessage = strings.tr(
        'Please confirm your age and accept the Terms of Service before creating an account.',
        'Centang persetujuan usia dan syarat layanan sebelum membuat akun.',
      );
      notifyListeners();
      return false;
    }
    final attempt = ++_authAttemptVersion;
    final sessionVersion = _sessionVersion;
    _authenticationInFlight = true;
    _isLoading = true;
    _errorMessage = null;
    _lastGoogleNewAccount = false;
    notifyListeners();

    try {
      final body = {
        'name': name,
        'username': username,
        'email': email,
        'password': password,
        'password_confirmation': passwordConfirmation,
        'role': role,
        if (acceptedTerms) 'tos_accepted': true,
        if (acceptedTerms) 'age_confirmed': true,
      };
      if (role == 'author') {
        body['pen_name'] = penName ?? '';
        if (bio != null && bio.isNotEmpty) body['bio'] = bio;
      }

      final response = await _http
          .post(ApiEndpoints.register, body: body)
          .timeout(_authRequestTimeout);
      if (attempt != _authAttemptVersion || sessionVersion != _sessionVersion) {
        return false;
      }
      final data = response.data;

      if (response.success) {
        // Jalur persist sesi yang sama dengan login/google (tema lokal tidak
        // boleh tertimpa saat registrasi).
        await _persistSession(_payload(data), applyServerTheme: false);
        return attempt == _authAttemptVersion && _isLoggedIn;
      } else {
        _errorMessage = data == null
            ? userMessage(response)
            : _extractError(data is Map<String, dynamic> ? data : {});
        notifyListeners();
        return false;
      }
    } catch (_) {
      if (attempt != _authAttemptVersion) return false;
      _errorMessage = strings.tr(
        'Registration could not be completed. Check your connection and try again.',
        'Registrasi belum berhasil. Periksa koneksi lalu coba lagi.',
      );
      notifyListeners();
      return false;
    } finally {
      if (attempt == _authAttemptVersion) {
        _authenticationInFlight = false;
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Login with email & password
  Future<bool> login({required String email, required String password}) async {
    if (_authenticationInFlight) return false;
    final attempt = ++_authAttemptVersion;
    final sessionVersion = _sessionVersion;
    _authenticationInFlight = true;
    _isLoading = true;
    _errorMessage = null;
    _lastGoogleNewAccount = false;
    notifyListeners();

    try {
      final response = await _http
          .post(
            ApiEndpoints.login,
            body: {'email': email, 'password': password},
          )
          .timeout(_authRequestTimeout);
      if (attempt != _authAttemptVersion || sessionVersion != _sessionVersion) {
        return false;
      }
      final data = response.data;

      if (response.success) {
        await _persistSession(_payload(data), applyServerTheme: true);
        return attempt == _authAttemptVersion && _isLoggedIn;
      } else {
        _errorMessage = data == null
            ? userMessage(response)
            : _extractError(data is Map<String, dynamic> ? data : {});
        notifyListeners();
        return false;
      }
    } on SocketException {
      if (attempt != _authAttemptVersion) return false;
      _errorMessage = strings.networkOfflineMessage;
      notifyListeners();
      return false;
    } on TimeoutException {
      if (attempt != _authAttemptVersion) return false;
      _errorMessage = strings.tr(
        'Connection timed out. Please try again.',
        'Koneksi timeout. Silakan coba lagi.',
      );
      notifyListeners();
      return false;
    } on FormatException {
      if (attempt != _authAttemptVersion) return false;
      _errorMessage = strings.tr(
        'Invalid response format from server.',
        'Format response tidak valid.',
      );
      notifyListeners();
      return false;
    } catch (_) {
      if (attempt != _authAttemptVersion) return false;
      _errorMessage = strings.tr(
        'Sign-in could not be completed. Check your connection and try again.',
        'Login belum berhasil. Periksa koneksi lalu coba lagi.',
      );
      notifyListeners();
      return false;
    } finally {
      if (attempt == _authAttemptVersion) {
        _authenticationInFlight = false;
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  String get _passwordResetSentMessage => strings.tr(
    'If this email is registered, a password reset link has been sent. Please check your inbox or spam folder.',
    'Jika email ini terdaftar, link reset password sudah dikirim. Cek inbox atau folder spam kamu.',
  );

  String get _passwordResetNetworkMessage => strings.tr(
    'Unable to connect to the server. Check your internet connection and try again.',
    'Tidak dapat terhubung ke server. Periksa koneksi internet kamu, lalu coba lagi.',
  );

  Future<({bool success, String message})> requestPasswordReset(
    String email,
  ) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty) {
      return (
        success: false,
        message: strings.tr('Email is required.', 'Email wajib diisi.'),
      );
    }

    try {
      final response = await _http.post(
        ApiEndpoints.forgotPassword,
        body: {'email': trimmed},
      );
      final data = response.data;

      if (response.success) {
        final serverMessage = data is Map<String, dynamic>
            ? data['message']?.toString().trim()
            : null;
        return (
          success: true,
          message: (serverMessage != null && serverMessage.isNotEmpty)
              ? AppStrings.translateServerMessage(serverMessage, languageCode)
              : _passwordResetSentMessage,
        );
      }

      final message = data is Map<String, dynamic>
          ? _extractError(data)
          : _passwordResetNetworkMessage;
      return (success: false, message: message);
    } on SocketException {
      return (success: false, message: _passwordResetNetworkMessage);
    } on TimeoutException {
      return (
        success: false,
        message: strings.tr(
          'Connection timed out. Please try again.',
          'Koneksi timeout. Silakan coba lagi.',
        ),
      );
    } catch (e) {
      debugPrint('Password reset request error: $e');
      return (success: false, message: _passwordResetNetworkMessage);
    }
  }

  /// Check if user has a saved token (auto-login on app start)
  Future<bool> checkToken() async {
    final sessionVersion = _sessionVersion;
    final String? savedToken;
    final String? savedUser;
    try {
      savedToken = await SessionStorage.read('auth_token');
      savedUser = await SessionStorage.read('auth_user');
    } catch (_) {
      return false;
    }
    if (sessionVersion != _sessionVersion) return false;

    if (savedToken == null || savedUser == null) return false;

    final Map<String, dynamic> user;
    try {
      user = Map<String, dynamic>.from(jsonDecode(savedUser) as Map);
    } catch (_) {
      await _clearSession();
      return false;
    }
    _token = savedToken;
    _user = user;
    // Sync saved tokens to ApiService so /auth/me includes the Bearer header
    // and a 401 can auto-refresh instead of forcing logout.
    await _api.setToken(savedToken);
    if (sessionVersion != _sessionVersion) return false;
    await _api.loadRefreshToken();
    if (sessionVersion != _sessionVersion) return false;

    // Verify token is still valid by calling /auth/me (returns the user at data root)
    try {
      final response = await _http
          .get(ApiEndpoints.me)
          .timeout(const Duration(seconds: 6));
      if (sessionVersion != _sessionVersion) return false;
      if (response.success) {
        final payload = _payload(response.data);
        _token = _api.token;
        _user = payload.isNotEmpty ? payload : _user;
        _isLoggedIn = true;
        _applyServerTheme();
        await _saveLocalTheme();
        await _saveSession(); // refresh user data
        // Connect to Go WebSocket for real-time notifications
        _http.connectRealtime();
        _bindPushSession();
        notifyListeners();
        return true;
      }
      if (response.isUnauthorized || response.statusCode == 403) {
        await _clearSession();
        return false;
      }
      // ApiService returns network failures as ApiResponse, not exceptions.
      // A timeout, rate limit or server outage is not proof of invalid auth.
    } catch (_) {
      if (sessionVersion != _sessionVersion) return false;
    }
    if (sessionVersion != _sessionVersion || _api.token == null) return false;
    _token = _api.token;
    _isLoggedIn = true;
    _bindPushSession();
    notifyListeners();
    return true;
  }

  /// Terapkan preferensi tema dari server tanpa menimpa pilihan lokal saat
  /// server tidak mengirim `theme_color` (mis. backend lama). Aksen lokal yang
  /// sudah dipilih lewat pemilih tema harus tetap dipakai.
  void _applyServerTheme() {
    final hex = _user?['theme_color'];
    if (hex is String && hex.trim().isNotEmpty) {
      _primaryColor = AppTheme.getColorFromHex(hex);
    }
    final pref = _user?['theme_preference'];
    if (pref == 'light') {
      _themeMode = ThemeMode.light;
    } else if (pref == 'dark') {
      _themeMode = ThemeMode.dark;
    }
    final langPref = _user?['language_preference'];
    if (!_hasLocalLanguageOverride && (langPref == 'en' || langPref == 'id')) {
      final code = langPref as String;
      _locale = Locale(code);
      ApiService.setLanguageCode(code);
      timeago.setDefaultLocale(code);
    }
  }

  /// Refresh user profile data from server
  Future<bool> refreshProfile() async {
    final sessionVersion = _sessionVersion;
    try {
      final response = await _http.get(ApiEndpoints.me);
      if (sessionVersion != _sessionVersion || !_isLoggedIn) return false;
      if (response.success) {
        final payload = _payload(response.data);
        if (payload.isNotEmpty) _user = payload;
        _applyServerTheme();
        await _saveLocalTheme();
        if (sessionVersion != _sessionVersion) return false;
        await _saveSession();
        if (sessionVersion != _sessionVersion) return false;
        notifyListeners();
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Logout
  Future<void> logout() async {
    final sessionVersion = _sessionVersion;
    try {
      await _pushLifecycle?.beforeLogout();
    } catch (_) {}
    try {
      await _http.post(ApiEndpoints.logout, body: {});
    } catch (_) {
      // Ignore network errors on logout
    }
    if (sessionVersion == _sessionVersion) await _clearSession();
  }

  Future<String?> deleteAccount({
    required Map<String, dynamic> confirmation,
  }) async {
    if (_deletingAccount) {
      return strings.tr(
        'Account deletion is already in progress. Please wait.',
        'Penghapusan akun sedang diproses. Tunggu sebentar.',
      );
    }
    if (!_isLoggedIn) {
      return strings.tr(
        'Session has expired. Please sign in again.',
        'Sesi sudah berakhir. Silakan masuk kembali.',
      );
    }
    _deletingAccount = true;
    final generation = _sessionVersion;
    try {
      final response = await ApiService.delete(
        ApiEndpoints.deleteAccount,
        body: confirmation,
      ).timeout(_authRequestTimeout);
      if (generation != _sessionVersion) {
        return strings.tr('Session has changed.', 'Sesi sudah berubah.');
      }
      if (!response.success) return userMessage(response);
      await _clearSession();
      return null;
    } catch (_) {
      return strings.tr(
        'Deletion status could not be confirmed. Check your connection and try again.',
        'Status penghapusan belum dapat dikonfirmasi. Periksa koneksi lalu coba lagi.',
      );
    } finally {
      _deletingAccount = false;
    }
  }

  // Profile existence helpers.
  //
  // Sumber kebenaran adalah backend (usr_role_profiles). Sejak akun punya
  // profil per-peran, "punya profil author" berarti punya baris profil author,
  // bukan sekadar sedang berperan sebagai author. Fallback pen_name hanya
  // dipakai bila backend belum mengirim penanda (versi lama).
  bool get hasReaderProfile =>
      (_user?['has_reader_profile'] == true) ||
      (_user?['name'] != null && (_user!['name'] as String).isNotEmpty);
  bool get hasAuthorProfile =>
      (_user?['has_author_profile'] == true) ||
      (_user?['role'] == 'author') ||
      (_user?['pen_name'] != null && (_user!['pen_name'] as String).isNotEmpty);

  /// Switch role (Reader <-> Author)
  Future<bool> switchRole({
    required String role,
    String? penName,
    String? authorBio,
    String? authorAvatarUrl,
    String? name,
  }) async {
    final sessionVersion = _sessionVersion;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final body = <String, dynamic>{'role': role};
      if (role == 'author' && penName != null) {
        body['pen_name'] = penName;
      }
      if (role == 'author' && authorBio != null) {
        body['author_bio'] = authorBio;
      }
      if (role == 'author' && authorAvatarUrl != null) {
        body['author_avatar_url'] = authorAvatarUrl;
      }
      if (role == 'reader' && name != null && name.isNotEmpty) {
        body['name'] = name;
      }

      final response = await _http.post(ApiEndpoints.switchRole, body: body);
      if (sessionVersion != _sessionVersion || !_isLoggedIn) return false;
      final data = response.data;

      if (response.success) {
        final payload = _payload(data);
        // Role ikut di dalam claim JWT, jadi backend menerbitkan token pair
        // baru saat switch-role. Tanpa menyimpannya, endpoint author tetap 403.
        if (payload['user'] is Map) {
          _user = {
            ..._user ?? {},
            ...Map<String, dynamic>.from(payload['user'] as Map),
          };
        }
        if (payload['access_token'] != null) {
          _token = payload['access_token'];
          await _api.setToken(_token!);
          if (sessionVersion != _sessionVersion) return false;
        }
        if (payload['refresh_token'] != null) {
          await _api.setRefreshToken(payload['refresh_token']);
          if (sessionVersion != _sessionVersion) return false;
        }
        _lastGoogleNewAccount = false;
        await _saveSession();
        if (sessionVersion != _sessionVersion) return false;
        return true;
      } else {
        _errorMessage = _extractError(data is Map<String, dynamic> ? data : {});
        return false;
      }
    } on SocketException {
      if (sessionVersion != _sessionVersion) return false;
      _errorMessage = strings.networkOfflineMessage;
      return false;
    } on TimeoutException {
      if (sessionVersion != _sessionVersion) return false;
      _errorMessage = strings.tr(
        'Connection timed out. Please try again.',
        'Koneksi timeout. Silakan coba lagi.',
      );
      return false;
    } catch (e) {
      if (sessionVersion != _sessionVersion) return false;
      _errorMessage = strings.tr(
        'Unable to process role switch request: ${e.toString()}',
        'Tidak dapat memproses permintaan ubah role: ${e.toString()}',
      );
      debugPrint('Switch role error: $e');
      return false;
    } finally {
      if (sessionVersion == _sessionVersion) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// SATU-SATUNYA tempat sesi hasil autentikasi ditulis.
  ///
  /// Dipakai [login], [register], dan [googleSignIn] supaya cara masuk aplikasi
  /// tidak menentukan cara sesinya disimpan: token access + refresh ke
  /// [ApiService] (header Bearer + auto-refresh 401), token & user ke
  /// SharedPreferences, lalu WebSocket realtime dinyalakan. Menambah jalur
  /// login baru = panggil helper ini, jangan menyalin bloknya lagi.
  ///
  /// [applyServerTheme] mempertahankan perilaku lama: hanya login (dan
  /// googleSignIn) yang menyamakan tema dengan preferensi server, registrasi
  /// tidak boleh menimpa tema lokal yang sudah dipilih user.
  Future<void> _persistSession(
    Map<String, dynamic> payload, {
    required bool applyServerTheme,
  }) async {
    final accessToken = payload['access_token']?.toString().trim() ?? '';
    if (accessToken.isEmpty) {
      throw const FormatException('access_token kosong');
    }
    final accountChanged =
        _user?['id'].toString() != (payload['user'] as Map?)?['id'].toString();
    final priorVersion = _sessionVersion;
    if (_isLoggedIn && accountChanged) {
      try {
        await _pushLifecycle?.beforeLogout();
      } catch (_) {}
    }
    if (priorVersion != _sessionVersion) throw StateError('Sesi berubah');
    final sessionVersion = ++_sessionVersion;
    _token = accessToken;
    _user = payload['user'];
    _isLoggedIn = true;
    _isGuestMode = false;
    if (accountChanged) {
      _googleLinked = false;
      _googleLinkedEmail = null;
    }

    if (applyServerTheme) {
      _applyServerTheme();
      await _saveLocalTheme();
    }
    if (sessionVersion != _sessionVersion) return;

    // Sync tokens ke ApiService agar request berikutnya membawa header Bearer
    // dan 401 bisa di-refresh otomatis.
    await Future.wait([
      _api.setToken(accessToken),
      _api.setRefreshToken(payload['refresh_token'] as String?),
    ]);
    if (sessionVersion != _sessionVersion) return;
    await _saveSession();
    if (sessionVersion != _sessionVersion) return;

    // Sesi baru = hubungkan WebSocket notifikasi (Go), lewat seam supaya test
    // tidak membuka socket sungguhan.
    _http.connectRealtime();
    _bindPushSession();
    notifyListeners();
  }

  void _bindPushSession() {
    final rawId = _user?['id'];
    final id = rawId is num ? rawId.toInt() : int.tryParse('$rawId') ?? 0;
    if (!_isLoggedIn || id <= 0) return;
    try {
      _pushLifecycle?.onSessionStarted(id);
    } catch (_) {}
  }

  /// ApiService owns token persistence; profile/theme saves only store the user.
  Future<void> _saveSession() async {
    _token = _api.token;
    if (_user != null) {
      await SessionStorage.write('auth_user', jsonEncode(_user));
    }
  }

  /// Clear saved session
  Future<void> _clearSession() async {
    _sessionVersion++;
    _authAttemptVersion++;
    _authenticationInFlight = false;
    _googleSignInProgress = null;
    try {
      _pushLifecycle?.onSessionCleared();
    } catch (_) {}
    _token = null;
    _user = null;
    _isLoggedIn = false;
    _isGuestMode = false;
    _isLoading = false;
    _lastGoogleNewAccount = false;
    _googleLinked = false;
    _googleLinkedEmail = null;
    _errorMessage = null;
    final clearingTokens = _api.clearToken();
    notifyListeners();
    await clearingTokens;
  }

  /// Load standalone theme & language preference (persists even if logged out)
  Future<void> _loadLocalTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final savedMode = prefs.getString('theme_preference');
    final savedColor = prefs.getString('theme_color');
    final savedPreset = prefs.getString('design_preset');
    final savedLang = prefs.getString('pref_language_code');

    if (savedLang == 'id' || savedLang == 'en') {
      _locale = Locale(savedLang!);
      _hasLocalLanguageOverride = true;
      ApiService.setLanguageCode(savedLang);
      timeago.setDefaultLocale(savedLang);
    } else {
      _locale = const Locale('en');
      ApiService.setLanguageCode('en');
      timeago.setDefaultLocale('en');
    }

    if (savedMode != null) {
      _themeMode = savedMode == 'light' ? ThemeMode.light : ThemeMode.dark;
    }
    if (savedPreset != null) {
      _designPreset = AppThemePreset.fromStorage(savedPreset);
    }
    if (savedColor != null) {
      _primaryColor = AppTheme.getColorFromHex(savedColor);
    } else {
      _primaryColor = AppTheme.signatureAccent(
        _designPreset,
        _themeMode == ThemeMode.dark ? Brightness.dark : Brightness.light,
      );
    }
    notifyListeners();
  }

  Future<void> _saveLocalTheme() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'theme_preference',
      _themeMode == ThemeMode.light ? 'light' : 'dark',
    );
    await prefs.setString('theme_color', AppTheme.colorToHex(_primaryColor));
    await prefs.setString('design_preset', _designPreset.name);
    await prefs.setString('pref_language_code', _locale.languageCode);
  }

  /// Switch display language ('en' or 'id'), persist locally, and sync to server.
  Future<void> setLanguage(String code, {bool syncServer = true}) async {
    final normalized = code.trim().toLowerCase().startsWith('id') ? 'id' : 'en';
    _locale = Locale(normalized);
    _hasLocalLanguageOverride = true;
    ApiService.setLanguageCode(normalized);
    timeago.setDefaultLocale(normalized);
    if (_user != null) {
      _user!['language_preference'] = normalized;
      unawaited(_saveSession());
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('pref_language_code', normalized);
    } catch (_) {}

    if (_isLoggedIn && syncServer) {
      unawaited(
        _http
            .put(
              ApiEndpoints.updateProfile,
              body: {'language_preference': normalized},
            )
            .catchError((_) => ApiResponse(success: false, message: '')),
      );
    }
  }

  /// Terapkan preset tampilan: signature accent + brightness bawaan preset.
  /// Preferensi tetap tersimpan lokal walau user sedang offline; sinkronisasi
  /// ke backend bersifat best-effort dan tidak membatalkan pilihan user.
  Future<void> applyDesignPreset(AppThemePreset preset) async {
    _designPreset = preset;
    _themeMode = preset.nativeBrightness == Brightness.dark
        ? ThemeMode.dark
        : ThemeMode.light;
    _primaryColor = AppTheme.signatureAccent(preset, preset.nativeBrightness);
    await _saveLocalTheme();
    notifyListeners();

    final hex = AppTheme.colorToHex(_primaryColor);
    final pref = _themeMode == ThemeMode.dark ? 'dark' : 'light';
    if (_user != null) {
      _user!['theme_color'] = hex;
      _user!['theme_preference'] = pref;
      await _saveSession();
    }
    unawaited(_syncThemeToServer(themeColorHex: hex, themePreference: pref));
  }

  Future<void> _syncThemeToServer({
    String? themeColorHex,
    String? themePreference,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (themeColorHex != null) body['theme_color'] = themeColorHex;
      if (themePreference != null) body['theme_preference'] = themePreference;
      if (body.isEmpty) return;
      // Rute update profil menerima PUT (JSON) dan POST (multipart). Pakai PUT
      // agar ringan; fallback ke POST untuk binary backend yang lebih lama.
      var res = await _http.put(ApiEndpoints.updateProfile, body: body);
      if (!res.success) {
        res = await _http.post(ApiEndpoints.updateProfile, body: body);
      }
    } catch (_) {
      // Offline / server menolak - pilihan lokal tetap dipakai.
    }
  }

  /// Backend Go membungkus semua respons sebagai {success, message, data:{...}},
  /// sedangkan ApiResponse.data menyimpan envelope utuh - ambil isi `data`.
  Map<String, dynamic> _payload(dynamic body) {
    if (body is Map && body['data'] is Map) {
      return Map<String, dynamic>.from(body['data'] as Map);
    }
    return body is Map<String, dynamic> ? body : <String, dynamic>{};
  }

  /// Extract error message from server JSON response
  String _extractError(Map<String, dynamic> data) {
    // Check for validation errors (422)
    if (data['errors'] != null) {
      final errors = data['errors'] as Map<String, dynamic>;
      final firstField = errors.values.first;
      if (firstField is List && firstField.isNotEmpty) {
        return AppStrings.translateServerMessage(
          firstField.first.toString(),
          languageCode,
        );
      }
      return AppStrings.translateServerMessage(
        firstField.toString(),
        languageCode,
      );
    }
    // Check for simple message (401, 403, etc)
    final msg = data['message']?.toString();
    if (msg != null && msg.isNotEmpty) {
      return AppStrings.translateServerMessage(msg, languageCode);
    }
    return strings.genericErrorMessage;
  }

  /// Update theme color preference
  Future<bool> updateThemeColor(Color color) async {
    final oldColor = _primaryColor;
    _primaryColor = color;
    notifyListeners();

    try {
      final hex = AppTheme.colorToHex(color);
      final response = await _http.post(
        ApiEndpoints.updateProfile,
        body: {'theme_color': hex},
      );
      if (response.success) {
        if (_user != null) _user!['theme_color'] = hex;
        await _saveSession();
        await _saveLocalTheme();
        return true;
      } else {
        // Revert on failure
        _primaryColor = oldColor;
        notifyListeners();
        return false;
      }
    } catch (_) {
      _primaryColor = oldColor;
      notifyListeners();
      return false;
    }
  }

  /// Toggle between light and dark theme mode
  /// Toggle between light and dark theme mode
  Future<bool> toggleThemeMode() async {
    final newMode = _themeMode == ThemeMode.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    return setThemeMode(newMode);
  }

  /// Explicitly set theme mode (light or dark)
  Future<bool> setThemeMode(ThemeMode newMode) async {
    final newBrightness = newMode == ThemeMode.dark
        ? Brightness.dark
        : Brightness.light;
    _themeMode = newMode;

    // Kalau accent masih accent bawaan preset, ikutkan pergantian brightness
    final signatureLight = AppTheme.signatureAccent(
      _designPreset,
      Brightness.light,
    );
    final signatureDark = AppTheme.signatureAccent(
      _designPreset,
      Brightness.dark,
    );
    final usesSignature =
        _primaryColor == signatureLight || _primaryColor == signatureDark;
    if (usesSignature) {
      _primaryColor = AppTheme.signatureAccent(_designPreset, newBrightness);
    }

    // SIMPAN PREFERENSI LOKAL SEGERA & NOTIFIKASI
    await _saveLocalTheme();
    notifyListeners();

    // Sinkronkan ke server secara background bila user sedang login,
    // TANPA membatalkan atau me-revert pilihan user bila jaringan/server gagal!
    if (_isLoggedIn) {
      try {
        final pref = newMode == ThemeMode.light ? 'light' : 'dark';
        final body = <String, dynamic>{'theme_preference': pref};
        if (usesSignature) {
          body['theme_color'] = AppTheme.colorToHex(_primaryColor);
        }
        final response = await _http.post(
          ApiEndpoints.updateProfile,
          body: body,
        );
        if (response.success && _user != null) {
          _user!['theme_preference'] = pref;
          if (usesSignature) _user!['theme_color'] = body['theme_color'];
          await _saveSession();
        }
      } catch (_) {
        // Gagal jaringan tidak boleh membatalkan UI pengguna
      }
    }
    return true;
  }
}
