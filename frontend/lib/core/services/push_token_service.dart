import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

import '../constants/api_endpoints.dart';
import 'api_service.dart';

/// Sumber device token push. `null` artinya tidak ada provider (Firebase belum
/// dikonfigurasi) sehingga registrasi harus jadi no-op senyap.
typedef PushTokenProvider = Future<String?> Function();

/// Bentuk pemanggilan POST yang dipakai service ini - default-nya
/// [ApiService.post], tapi bisa diganti di test supaya tidak menyentuh
/// jaringan.
typedef PushHttpPost = Future<ApiResponse> Function(
  String endpoint, {
  Map<String, dynamic>? body,
});

/// Mendaftarkan device token push ke backend lewat
/// `POST notifications/device-token` (`{token, platform, device_name}`).
///
/// SEAM FIREBASE - di sinilah `firebase_messaging` masuk nanti, dan hanya
/// di sini:
///
/// 1. `flutter pub add firebase_core firebase_messaging` (jangan tambahkan
///    sekarang: tanpa `google-services.json` / `GoogleService-Info.plist`
///    build Android & iOS gagal).
/// 2. `main()` sesudah `dotenv.load()`:
///       `await Firebase.initializeApp();`
///       `final push = PushTokenService(tokenProvider: () async =>`
///       `    await FirebaseMessaging().getToken());`
/// 3. Panggil `push.registerDeviceToken()` setiap kali token berganti
///    (`FirebaseMessaging().onTokenRefresh`) dan setiap kali user berhasil
///    login/register - sesi baru = device harus terikat ke user yang benar.
///    `AuthProvider` sengaja tidak memanggil service ini hari ini, supaya
///    tidak ada jalur yang mengirim token palsu ke backend.
///
/// Selama [tokenProvider] null (kondisi hari ini) semua method return `false`
/// tanpa request dan tanpa exception - tidak ada yang bisa rusak di UI.
class PushTokenService {
  PushTokenService({
    this.tokenProvider,
    PushHttpPost? post,
    String Function()? deviceNameProvider,
  }) : _post = post ?? ApiService.post,
       _deviceNameProvider = deviceNameProvider ?? _defaultDeviceName;

  /// Provider token (mis. FCM). Null ⇒ fitur push belum ada ⇒ no-op.
  final PushTokenProvider? tokenProvider;

  final PushHttpPost _post;
  final String Function()? _deviceNameProvider;

  /// Ada sumber token yang bisa dipakai? UI boleh pakai ini untuk
  /// menyembunyikan bagian "push" sampai Firebase benar-benar dipasang.
  bool get hasTokenProvider => tokenProvider != null;

  /// Kirim token device ke backend. Return `true` hanya kalau backend menjawab
  /// sukses. Kegagalan (offline, endpoint belum ada, token null) selalu
  /// dilaporkan sebagai `false` - bukan exception, karena caller-nya best
  /// effort dan tidak boleh mengganggu alur login.
  Future<bool> registerDeviceToken({String? platform, String? deviceName}) async {
    final provider = tokenProvider;
    if (provider == null) {
      // Firebase belum dikonfigurasi: diam-diam lewati (tidak ada dialog,
      // tidak ada log bertubi-tubi).
      return false;
    }

    String? token;
    try {
      token = await provider();
    } catch (e) {
      debugPrint('[push] token provider gagal: $e');
      return false;
    }
    if (token == null || token.trim().isEmpty) return false;

    try {
      final response = await _post(
        ApiEndpoints.notificationDeviceToken,
        body: {
          'token': token,
          'platform': platform ?? _currentPlatform(),
          'device_name': deviceName ?? _deviceNameProvider?.call() ?? 'device',
        },
      );
      if (!response.success) {
        debugPrint('[push] device token ditolak server (${response.statusCode})');
      }
      return response.success;
    } catch (e) {
      debugPrint('[push] registrasi device token gagal: $e');
      return false;
    }
  }

  /// Hapus binding device token saat logout (`DELETE` tidak dipakai di sini
  /// karena backend menyediakan POST idempotent dengan token kosong).
  /// Belum ada caller-nya hari ini - disiapkan supaya logout nanti tidak
  /// meninggalkan device milik user lain.
  Future<bool> unregisterDeviceToken() async {
    final provider = tokenProvider;
    if (provider == null) return false;
    try {
      final token = await provider();
      if (token == null || token.trim().isEmpty) return false;
      final response = await _post(
        ApiEndpoints.notificationDeviceToken,
        body: {
          'token': '',
          'platform': _currentPlatform(),
          'device_name': _deviceNameProvider?.call() ?? 'device',
        },
      );
      return response.success;
    } catch (_) {
      return false;
    }
  }

  static String _currentPlatform() {
    try {
      return Platform.operatingSystem;
    } catch (_) {
      // web / platform tanpa dart:io
      return 'unknown';
    }
  }

  static String _defaultDeviceName() {
    try {
      return Platform.localHostname;
    } catch (_) {
      return 'mobile';
    }
  }
}
