import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/websocket_service.dart';
import '../utils/notification_navigator.dart';

class NotificationPopupData {
  final int id;
  final int? serverId;
  final String type;
  final String category;
  final String title;
  final String body;
  final Map<String, dynamic> data;

  const NotificationPopupData({
    required this.id,
    this.serverId,
    required this.type,
    required this.category,
    required this.title,
    required this.body,
    this.data = const {},
  });
}

class NotificationProvider extends ChangeNotifier with WidgetsBindingObserver {
  int _unreadCount = 0;
  bool _isLoading = false;
  bool _isAuthenticated = false;
  int _currentUserId = 0;

  NotificationPopupData? _activePopup;
  Timer? _popupDismissTimer;
  Timer? _pollTimer;
  Timer? _wsReconnectTimer;
  WebSocketChannel? _wsChannel;
  StreamSubscription<dynamic>? _wsSubscription;
  int _lastSeenNotifId = 0;
  int _sessionGeneration = 0;
  int? _connectingGeneration;
  bool _disposed = false;

  int get unreadCount => _unreadCount;
  bool get isLoading => _isLoading;
  NotificationPopupData? get activePopup => _activePopup;

  NotificationProvider() {
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _disposed = true;
    _sessionGeneration++;
    WidgetsBinding.instance.removeObserver(this);
    _popupDismissTimer?.cancel();
    _pollTimer?.cancel();
    _wsReconnectTimer?.cancel();
    _disconnectWebSocket();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isAuthenticated) {
      // Ketika user kembali membuka aplikasi setelah keluar/close/background,
      // langsung sinkronkan notifikasi terbaru & munculkan pop-up banner bila ada
      // notifikasi penting baru yang masuk saat aplikasi ditutup.
      syncRealtimeAndCatchup();
      _ensureWebSocketConnected();
    }
  }

  /// Dipanggil dari MyApp setiap kali status autentikasi berubah.
  void bindSession({required bool isAuthenticated, int? userId}) {
    final uid = userId ?? 0;
    if (_disposed) return;
    if (_isAuthenticated == isAuthenticated && _currentUserId == uid) {
      return;
    }
    _sessionGeneration++;
    _pollTimer?.cancel();
    _wsReconnectTimer?.cancel();
    _popupDismissTimer?.cancel();
    _disconnectWebSocket();
    _unreadCount = 0;
    _isLoading = false;
    _lastSeenNotifId = 0;
    _activePopup = null;
    _isAuthenticated = isAuthenticated;
    _currentUserId = uid;

    if (!isAuthenticated) {
      notifyListeners();
      return;
    }

    _initAuthenticatedSession(_sessionGeneration, uid);
  }

  Future<void> _initAuthenticatedSession(int generation, int uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (generation != _sessionGeneration) return;
      _lastSeenNotifId = prefs.getInt('last_popup_notif_id_$uid') ?? 0;
    } catch (_) {}

    if (generation != _sessionGeneration) return;
    await syncRealtimeAndCatchup();
    if (generation != _sessionGeneration) return;
    _ensureWebSocketConnected();

    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (_isAuthenticated) {
        syncRealtimeAndCatchup();
      }
    });
  }

  Future<void> _ensureWebSocketConnected() async {
    final generation = _sessionGeneration;
    if (_disposed || !_isAuthenticated || !ApiService().isAuthenticated ||
        _wsChannel != null || _connectingGeneration == generation) {
      return;
    }

    _connectingGeneration = generation;
    try {
      final uri = await const WebSocketService().issueConnectionUri();
      if (generation != _sessionGeneration) return;
      if (uri == null) {
        _scheduleWsReconnect();
        return;
      }
      final channel = WebSocketChannel.connect(uri);
      _wsChannel = channel;
      _wsSubscription = channel.stream.listen(
        (raw) {
          if (generation == _sessionGeneration) _onWebSocketMessage(raw);
        },
        onError: (_) {
          if (generation == _sessionGeneration) _scheduleWsReconnect();
        },
        onDone: () {
          if (generation == _sessionGeneration) _scheduleWsReconnect();
        },
        cancelOnError: true,
      );
    } catch (_) {
      if (generation == _sessionGeneration) _scheduleWsReconnect();
    } finally {
      if (_connectingGeneration == generation) _connectingGeneration = null;
    }
  }

  void _disconnectWebSocket() {
    _wsSubscription?.cancel();
    _wsSubscription = null;
    try {
      _wsChannel?.sink.close();
    } catch (_) {}
    _wsChannel = null;
  }

  void _scheduleWsReconnect() {
    _disconnectWebSocket();
    if (!_isAuthenticated) return;
    _wsReconnectTimer?.cancel();
    _wsReconnectTimer = Timer(const Duration(seconds: 8), () {
      if (_isAuthenticated) {
        _ensureWebSocketConnected();
      }
    });
  }

  @visibleForTesting
  void handleWebSocketMessageForTest(dynamic raw) => _onWebSocketMessage(raw);

  Future<void> markNotificationRead(int notifId) async {
    if (notifId <= 0) return;
    try {
      final res = await ApiService.post('notifications/$notifId/read', body: {});
      if (res.success) {
        decrementUnreadCount();
      }
    } catch (_) {}
  }

  void _onWebSocketMessage(dynamic raw) {
    if (raw is! String || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      if (decoded['type'] != 'notification') return;

      // ws/hub.go wraps the Notification struct in {"type":"notification","data":{...}}.
      // Support both that wrapped envelope and legacy top-level notification frames.
      final hasTopTitle = (decoded['title'] ?? '').toString().trim().isNotEmpty;
      final envelope = (!hasTopTitle && decoded['data'] is Map)
          ? Map<String, dynamic>.from(decoded['data'] as Map)
          : Map<String, dynamic>.from(decoded);

      final title = (envelope['title'] ?? decoded['title'] ?? '').toString().trim();
      final body = (envelope['body'] ?? decoded['body'] ?? '').toString().trim();
      if (title.isEmpty) return;

      final rawType = (envelope['type'] ?? '').toString().trim();
      final notifType = (rawType.isNotEmpty && rawType != 'notification')
          ? rawType
          : (decoded['notification_type'] ?? 'announcement').toString();
      final dataMap = parseNotificationData(envelope['data']);
      final category = (dataMap['category'] ?? notifType).toString();
      final rawId = envelope['id'];
      final serverId = rawId is num ? rawId.toInt() : int.tryParse((rawId ?? '').toString()) ?? 0;
      if (serverId > 0 && serverId <= _lastSeenNotifId) return;
      if (_isAuthenticated) const WebSocketService().publishNotification(envelope);

      if (serverId > _lastSeenNotifId) {
        _lastSeenNotifId = serverId;
        final userId = _currentUserId;
        if (userId > 0) {
          SharedPreferences.getInstance()
              .then((prefs) => prefs.setInt('last_popup_notif_id_$userId', serverId))
              .catchError((_) => false);
        }
      }

      _unreadCount++;
      showPopup(
        NotificationPopupData(
          id: serverId > 0 ? serverId : DateTime.now().millisecondsSinceEpoch,
          serverId: serverId > 0 ? serverId : null,
          type: notifType,
          category: category,
          title: AppStrings.translateServerMessage(
            title,
            ApiService.languageCode,
          ),
          body: AppStrings.translateServerMessage(
            body,
            ApiService.languageCode,
          ),
          data: dataMap,
        ),
      );
      // Sync latest count from server while skipping duplicate catchup popup.
      if (_isAuthenticated) {
        syncRealtimeAndCatchup(suppressPopup: true);
      }
    } catch (_) {}
  }

  /// Sinkronisasi jumlah belum dibaca + tangkap notifikasi terbaru yang masuk
  /// saat aplikasi sedang ditutup / di-background agar tetap muncul sebagai Pop-Up.
  Future<void> syncRealtimeAndCatchup({bool suppressPopup = false}) async {
    final generation = _sessionGeneration;
    final account = _currentUserId;
    await fetchUnreadCount();
    if (generation != _sessionGeneration || !_isAuthenticated || _unreadCount <= 0) return;

    try {
      final res = await ApiService.get('${ApiEndpoints.notifications}?per_page=5');
      if (generation != _sessionGeneration) return;
      if (!res.success || res.payload is! Map) return;
      final list = (res.payload as Map)['data'];
      if (list is! List || list.isEmpty) return;

      final newest = list.first;
      if (newest is! Map) return;

      final newestId = (newest['id'] as num?)?.toInt() ?? 0;
      final isUnread = newest['is_read'] == false || newest['is_read'] == 0;

      if (newestId > _lastSeenNotifId) {
        final prevSeen = _lastSeenNotifId;
        _lastSeenNotifId = newestId;
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt('last_popup_notif_id_$account', newestId);
        } catch (_) {}

        if (generation == _sessionGeneration && !suppressPopup && isUnread && prevSeen >= 0) {
          final type = (newest['type'] ?? 'announcement').toString();
          final dataMap = parseNotificationData(newest['data']);
          final category = (dataMap['category'] ?? type).toString();
          showPopup(
            NotificationPopupData(
              id: newestId,
              serverId: newestId > 0 ? newestId : null,
              type: type,
              category: category,
              title: AppStrings.translateServerMessage(
                (newest['title'] ?? 'Notifikasi Baru').toString(),
                ApiService.languageCode,
              ),
              body: AppStrings.translateServerMessage(
                (newest['body'] ?? '').toString(),
                ApiService.languageCode,
              ),
              data: dataMap,
            ),
          );
        }
      }
    } catch (_) {}
  }

  void showPopup(NotificationPopupData popup) {
    _activePopup = popup;
    notifyListeners();
    try {
      HapticFeedback.mediumImpact();
      SystemSound.play(SystemSoundType.alert);
    } catch (_) {}

    _popupDismissTimer?.cancel();
    _popupDismissTimer = Timer(const Duration(seconds: 6), () {
      if (_activePopup?.id == popup.id) {
        dismissPopup();
      }
    });
  }

  void dismissPopup() {
    _popupDismissTimer?.cancel();
    if (_activePopup != null) {
      _activePopup = null;
      notifyListeners();
    }
  }

  Future<void> fetchUnreadCount() async {
    if (_disposed || _isLoading) return;
    final generation = _sessionGeneration;
    _isLoading = true;
    notifyListeners();

    try {
      final response = await ApiService.get(ApiEndpoints.notificationsUnreadCount);
      if (generation == _sessionGeneration && response.success && response.payload != null) {
        _unreadCount = response.payload['unread_count'] ?? 0;
      }
    } catch (_) {
      // Ignore error
    } finally {
      if (generation == _sessionGeneration) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  void decrementUnreadCount() {
    if (_unreadCount > 0) {
      _unreadCount--;
      notifyListeners();
    }
  }

  void clearUnreadCount() {
    if (_unreadCount > 0) {
      _unreadCount = 0;
      notifyListeners();
    }
  }
}
