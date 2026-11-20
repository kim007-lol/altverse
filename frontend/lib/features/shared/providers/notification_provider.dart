import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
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

  int get unreadCount => _unreadCount;
  bool get isLoading => _isLoading;
  NotificationPopupData? get activePopup => _activePopup;

  NotificationProvider() {
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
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
    if (_isAuthenticated == isAuthenticated && _currentUserId == uid) {
      return;
    }
    _isAuthenticated = isAuthenticated;
    _currentUserId = uid;

    if (!isAuthenticated) {
      _pollTimer?.cancel();
      _wsReconnectTimer?.cancel();
      _disconnectWebSocket();
      _unreadCount = 0;
      _activePopup = null;
      notifyListeners();
      return;
    }

    _initAuthenticatedSession();
  }

  Future<void> _initAuthenticatedSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _lastSeenNotifId = prefs.getInt('last_popup_notif_id_$_currentUserId') ?? 0;
    } catch (_) {}

    await syncRealtimeAndCatchup();
    _ensureWebSocketConnected();

    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (_isAuthenticated) {
        syncRealtimeAndCatchup();
      }
    });
  }

  String _buildWsUrl(String token) {
    var base = ApiConstants.baseUrl.trim();
    if (base.endsWith('/api/v1')) {
      base = base.substring(0, base.length - '/api/v1'.length);
    } else if (base.endsWith('/api/v1/')) {
      base = base.substring(0, base.length - '/api/v1/'.length);
    }
    if (base.startsWith('https://')) {
      base = 'wss://${base.substring('https://'.length)}';
    } else if (base.startsWith('http://')) {
      base = 'ws://${base.substring('http://'.length)}';
    }
    return '$base/ws?token=${Uri.encodeQueryComponent(token)}';
  }

  void _ensureWebSocketConnected() {
    if (!_isAuthenticated) return;
    final token = ApiService().token;
    if (token == null || token.isEmpty) return;
    if (_wsChannel != null) return;

    try {
      final wsUri = Uri.parse(_buildWsUrl(token));
      final channel = WebSocketChannel.connect(wsUri);
      _wsChannel = channel;
      _wsSubscription = channel.stream.listen(
        _onWebSocketMessage,
        onError: (_) => _scheduleWsReconnect(),
        onDone: _scheduleWsReconnect,
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleWsReconnect();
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

      if (serverId > _lastSeenNotifId) {
        _lastSeenNotifId = serverId;
        if (_currentUserId > 0) {
          SharedPreferences.getInstance()
              .then((prefs) => prefs.setInt('last_popup_notif_id_$_currentUserId', serverId))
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
          title: title,
          body: body,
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
    await fetchUnreadCount();
    if (!_isAuthenticated || _unreadCount <= 0) return;

    try {
      final res = await ApiService.get('${ApiEndpoints.notifications}?per_page=5');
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
          await prefs.setInt('last_popup_notif_id_$_currentUserId', newestId);
        } catch (_) {}

        if (!suppressPopup && isUnread && prevSeen >= 0) {
          final type = (newest['type'] ?? 'announcement').toString();
          final dataMap = parseNotificationData(newest['data']);
          final category = (dataMap['category'] ?? type).toString();
          showPopup(
            NotificationPopupData(
              id: newestId,
              serverId: newestId > 0 ? newestId : null,
              type: type,
              category: category,
              title: (newest['title'] ?? 'Notifikasi Baru').toString(),
              body: (newest['body'] ?? '').toString(),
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
    if (_isLoading) return;
    _isLoading = true;
    notifyListeners();

    try {
      final response = await ApiService.get(ApiEndpoints.notificationsUnreadCount);
      if (response.success && response.payload != null) {
        _unreadCount = response.payload['unread_count'] ?? 0;
      }
    } catch (_) {
      // Ignore error
    } finally {
      _isLoading = false;
      notifyListeners();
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
