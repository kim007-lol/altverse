import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'push_token_service.dart';

/// Notification payloads are displayed by the native FCM SDK while suspended.
/// This isolate must not access authenticated UI, storage, or duplicate alerts.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

class FirebasePushService extends ChangeNotifier
    with WidgetsBindingObserver
    implements AuthPushLifecycle {
  FirebasePushService() {
    _sessions = PushSessionCoordinator(
      tokens: PushTokenService(tokenProvider: _readToken),
      requestPermission: _requestPermission,
      revokeLocalToken: () async {
        await _messaging?.unregister();
        _deliveryId = null;
      },
    );
  }

  late final PushSessionCoordinator _sessions;
  FirebaseMessaging? _messaging;
  StreamSubscription<String>? _tokenRefresh;
  StreamSubscription<String>? _unregistered;
  StreamSubscription<RemoteMessage>? _opened;
  StreamSubscription<RemoteMessage>? _foreground;
  Future<void>? _initialization;
  Map<String, dynamic>? _pendingNotification;
  bool _available = false;
  int _userId = 0;
  String? _deliveryId;
  Completer<String?>? _registration;

  Future<void> Function()? onForegroundMessage;
  bool get available => _available;
  Map<String, dynamic>? get pendingNotification => _pendingNotification;

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    if (kIsWeb ||
        ![
          TargetPlatform.android,
          TargetPlatform.iOS,
        ].contains(defaultTargetPlatform)) {
      return;
    }
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      _messaging = FirebaseMessaging.instance;
      _available = true;
      WidgetsBinding.instance.addObserver(this);
      _tokenRefresh = _messaging!.onRegistered.listen((fid) {
        if (fid.trim().isEmpty) return;
        _deliveryId = 'fid:$fid';
        final registration = _registration;
        _registration = null;
        if (registration != null && !registration.isCompleted) {
          registration.complete(_deliveryId);
        }
        if (_userId > 0) unawaited(_sessions.retryRegistration());
      });
      _unregistered = _messaging!.onUnregistered.listen((fid) {
        if (_deliveryId == 'fid:$fid') _deliveryId = null;
      });
      _opened = FirebaseMessaging.onMessageOpenedApp.listen(_openNotification);
      _foreground = FirebaseMessaging.onMessage.listen((_) async {
        if (_userId <= 0) return;
        try {
          await onForegroundMessage?.call();
        } catch (_) {}
      });
      final initial = await _messaging!.getInitialMessage();
      if (initial != null) _openNotification(initial);
    } catch (_) {
      // Missing platform configuration must not crash login or the reader.
      debugPrint('[push] Notifikasi perangkat belum tersedia pada build ini.');
    }
  }

  Future<bool> _requestPermission() async {
    final messaging = _messaging;
    if (!_available || messaging == null) return false;
    var settings = await messaging.getNotificationSettings();
    if (settings.authorizationStatus == AuthorizationStatus.notDetermined) {
      settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
    }
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  Future<String?> _readToken() async {
    final messaging = _messaging;
    if (!_available || messaging == null) return null;
    if (defaultTargetPlatform == TargetPlatform.iOS &&
        await messaging.getAPNSToken() == null) {
      return null;
    }
    if (_deliveryId != null) return _deliveryId;
    final pending = _registration ??= Completer<String?>();
    try {
      await messaging.register();
      return await pending.future.timeout(const Duration(seconds: 10));
    } finally {
      if (identical(_registration, pending)) _registration = null;
    }
  }

  void _openNotification(RemoteMessage message) {
    Map<String, dynamic> data = {};
    final rawData = message.data['data'];
    try {
      final decoded = rawData is String ? jsonDecode(rawData) : rawData;
      if (decoded is Map) data = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    _pendingNotification = {
      'id': message.data['notification_id'],
      'type': message.data['type'] ?? 'announcement',
      'data': data,
    };
    notifyListeners();
  }

  Map<String, dynamic>? takePendingNotification() {
    final pending = _pendingNotification;
    _pendingNotification = null;
    return pending;
  }

  @override
  void onSessionStarted(int userId) {
    _userId = userId;
    _sessions.onSessionStarted(userId);
  }

  @override
  void onSessionCleared() {
    _userId = 0;
    _pendingNotification = null;
    _sessions.onSessionCleared();
  }

  @override
  Future<void> beforeLogout() {
    _userId = 0;
    _pendingNotification = null;
    return _sessions.beforeLogout();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_sessions.retryRegistration());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tokenRefresh?.cancel();
    _unregistered?.cancel();
    _opened?.cancel();
    _foreground?.cancel();
    super.dispose();
  }
}
