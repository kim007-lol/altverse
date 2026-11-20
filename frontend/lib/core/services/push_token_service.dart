import 'dart:async';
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
typedef PushHttpPost =
    Future<ApiResponse> Function(String endpoint, {Map<String, dynamic>? body});

typedef PushHttpDelete =
    Future<ApiResponse> Function(String endpoint, {Map<String, dynamic>? body});

abstract class AuthPushLifecycle {
  void onSessionStarted(int userId);
  void onSessionCleared();
  Future<void> beforeLogout();
}

/// Binds asynchronous token/permission work to the current authenticated user.
class PushSessionCoordinator implements AuthPushLifecycle {
  PushSessionCoordinator({
    required PushTokenService tokens,
    Future<bool> Function()? requestPermission,
    Future<void> Function()? revokeLocalToken,
  }) : _tokens = tokens,
       _requestPermission = requestPermission,
       _revokeLocalToken = revokeLocalToken;

  final PushTokenService _tokens;
  final Future<bool> Function()? _requestPermission;
  final Future<void> Function()? _revokeLocalToken;
  int _userId = 0;
  int _epoch = 0;
  int _registrationEpoch = -1;
  Future<void>? _registration;
  Future<void>? _revocation;
  bool _revoked = false;

  @override
  void onSessionStarted(int userId) {
    if (userId <= 0 || userId == _userId) return;
    _userId = userId;
    _epoch++;
    _revoked = false;
    unawaited(retryRegistration());
  }

  Future<void> retryRegistration() {
    if (_userId == 0) return Future.value();
    final epoch = _epoch;
    if (_registrationEpoch == epoch && _registration != null) {
      return _registration!;
    }
    _registrationEpoch = epoch;
    final pending = _register(epoch);
    _registration = pending;
    unawaited(
      pending.whenComplete(() {
        if (_registrationEpoch == epoch) _registration = null;
      }),
    );
    return pending;
  }

  Future<void> _register(int epoch) async {
    try {
      await _revocation;
      if (_userId == 0 || epoch != _epoch) return;
      if (_requestPermission != null && !await _requestPermission()) return;
      if (_userId == 0 || epoch != _epoch) return;
      await _tokens.registerDeviceToken(
        isCurrentSession: () => _userId > 0 && epoch == _epoch,
      );
    } catch (_) {
      // Push delivery must never prevent login or session recovery.
    }
  }

  Future<void> _revoke() {
    if (_revoked || _revokeLocalToken == null) {
      return _revocation ?? Future.value();
    }
    _revoked = true;
    return _revocation = () async {
      try {
        await _revokeLocalToken().timeout(const Duration(seconds: 5));
      } catch (_) {}
    }();
  }

  @override
  void onSessionCleared() {
    _userId = 0;
    _epoch++;
    unawaited(_revoke());
  }

  @override
  Future<void> beforeLogout() async {
    _userId = 0;
    _epoch++;
    try {
      await _tokens.drainRegistrationWrite();
      await _tokens.unregisterDeviceToken(resolveToken: false);
    } finally {
      await _revoke();
    }
  }
}

/// Mendaftarkan device token push ke backend lewat
/// `POST notifications/device-token` (`{token, platform, device_name}`).
///
/// FirebasePushService supplies the real token source in mobile builds.
/// Selama [tokenProvider] null semua method return `false`
/// tanpa request dan tanpa exception - tidak ada yang bisa rusak di UI.
class PushTokenService {
  PushTokenService({
    this.tokenProvider,
    PushHttpPost? post,
    PushHttpDelete? delete,
    String Function()? deviceNameProvider,
  }) : _post = post ?? ApiService.post,
       _delete = delete ?? ApiService.delete,
       _deviceNameProvider = deviceNameProvider ?? _defaultDeviceName;

  /// Provider token (mis. FCM). Null ⇒ fitur push belum ada ⇒ no-op.
  final PushTokenProvider? tokenProvider;

  final PushHttpPost _post;
  final PushHttpDelete _delete;
  String? _registeredToken;
  Future<ApiResponse>? _registrationWrite;

  Future<void> drainRegistrationWrite() async {
    final pending = _registrationWrite;
    if (pending == null) return;
    try {
      await pending;
    } catch (_) {}
  }

  final String Function()? _deviceNameProvider;

  /// Ada sumber token yang bisa dipakai? UI boleh pakai ini untuk
  /// menyembunyikan bagian "push" sampai Firebase benar-benar dipasang.
  bool get hasTokenProvider => tokenProvider != null;

  /// Kirim token device ke backend. Return `true` hanya kalau backend menjawab
  /// sukses. Kegagalan (offline, endpoint belum ada, token null) selalu
  /// dilaporkan sebagai `false` - bukan exception, karena caller-nya best
  /// effort dan tidak boleh mengganggu alur login.
  Future<bool> registerDeviceToken({
    String? platform,
    String? deviceName,
    bool Function()? isCurrentSession,
  }) async {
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
    if (isCurrentSession != null && !isCurrentSession()) return false;

    try {
      _registeredToken = token;
      final write = _post(
        ApiEndpoints.notificationDeviceToken,
        body: {
          'token': token,
          'platform': platform ?? _currentPlatform(),
          'device_name': deviceName ?? _deviceNameProvider?.call() ?? 'device',
        },
      );
      _registrationWrite = write;
      final ApiResponse response;
      try {
        response = await write;
      } finally {
        if (identical(_registrationWrite, write)) _registrationWrite = null;
      }
      if (!response.success) {
        debugPrint(
          '[push] device token ditolak server (${response.statusCode})',
        );
      }
      if (response.success) _registeredToken = token;
      return response.success;
    } catch (e) {
      debugPrint('[push] registrasi device token gagal: $e');
      return false;
    }
  }

  /// Unregister while the old session still authenticates this device.
  Future<bool> unregisterDeviceToken({bool resolveToken = true}) async {
    final provider = tokenProvider;
    if (provider == null) return false;
    try {
      final token =
          _registeredToken ?? (resolveToken ? await provider() : null);
      if (token == null || token.trim().isEmpty) return false;
      final response = await _delete(
        ApiEndpoints.notificationDeviceToken,
        body: {'token': token},
      );
      if (response.success || response.statusCode == 404) {
        _registeredToken = null;
      }
      return response.success || response.statusCode == 404;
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
