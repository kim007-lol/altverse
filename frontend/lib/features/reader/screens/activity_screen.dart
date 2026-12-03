import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/websocket_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../shared/providers/notification_provider.dart';
import '../../shared/utils/notification_navigator.dart';
import '../widgets/reader_load_error.dart';

/// Reader Activity tab: shows reader-specific notifications.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  List<dynamic> _notifications = [];
  bool _isLoading = true;
  bool _hasError = false;
  int _unreadCount = 0;
  StreamSubscription<Map<String, dynamic>>? _wsSubscription;

  @override
  void initState() {
    super.initState();
    final cached = ApiService.getCached('${ApiEndpoints.notifications}?role=reader');
    if (cached != null && cached.success && cached.payload is Map) {
      final json = cached.payload as Map;
      _notifications = List.from((json['data'] as List?) ?? const []);
      _unreadCount = (json['unread_count'] as num?)?.toInt() ?? 0;
      _isLoading = false;
    }
    _fetch();
    // Listen for real-time notifications via WebSocket
    _wsSubscription = WebSocketService().notifications.listen((notif) {
      if (!mounted) return;
      setState(() {
        _notifications.insert(0, notif);
        _unreadCount++;
      });
    });
  }

  @override
  void dispose() {
    _wsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _fetch() async {
    if (mounted) setState(() => _hasError = false);
    try {
      final res = await ApiService.get('${ApiEndpoints.notifications}?role=reader', forceRefresh: true);
      if (!mounted) return;
      if (res.success && res.payload is Map && res.payload['data'] is List) {
        final json = res.payload ?? {};
        setState(() {
          _notifications = (json['data'] ?? []) as List;
          _unreadCount = json['unread_count'] ?? 0;
          _isLoading = false;
        });
      } else {
        setState(() { _isLoading = false; _hasError = true; });
      }
    } catch (_) {
      if (mounted) setState(() { _isLoading = false; _hasError = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  // Layar ini selalu dibuka lewat Navigator.push dari Home, jadi
                  // sediakan tombol kembali eksplisit di header.
                  if (Navigator.canPop(context)) ...[
                    IconButton(
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                      tooltip: s.back,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                      color: theme.textTheme.bodyLarge?.color,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.activityTitle, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                        if (_unreadCount > 0)
                          Text(
                            s.tr('$_unreadCount unread', '$_unreadCount belum dibaca'),
                            style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                          ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _unreadCount > 0 ? _markAllRead : null,
                    child: Text(
                      s.notificationsMarkAllRead,
                      style: TextStyle(fontSize: 12, color: _unreadCount > 0 ? theme.primaryColor : Colors.grey[400]),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _hasError
                    ? ReaderLoadError(
                        message: s.tr('Unable to load activity.', 'Aktivitas belum dapat dimuat.'),
                        onRetry: _fetch,
                      )
                  : RefreshIndicator(
                      onRefresh: _fetch,
                      child: _notifications.isEmpty
                          ? ListView(
                              children: [
                                const SizedBox(height: 100),
                                Center(
                                  child: Column(
                                    children: [
                                      Icon(Icons.notifications_none, size: 64, color: Colors.grey[300]),
                                      const SizedBox(height: 12),
                                      Text(
                                        s.tr('No activity yet', 'Belum ada aktivitas'),
                                        style: TextStyle(color: Colors.grey[500], fontSize: 14),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        s.tr(
                                          'Notifications such as comment replies,\nnew series, and purchases will appear here.',
                                          'Notifikasi seperti balasan komentar,\nseries baru, dan pembelian akan muncul di sini.',
                                        ),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: Colors.grey[400], fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              itemCount: _notifications.length,
                              itemBuilder: (_, i) => _buildNotifTile(
                                _notifications[i],
                                i,
                                theme,
                                s,
                              ),
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _markRead(String id, int index) async {
    try {
      final res = await ApiService.post(
        ApiEndpoints.notificationMarkRead(id),
        body: {},
      );
      if (res.success && mounted) {
        setState(() {
          _notifications[index]['is_read'] = true;
          final serverUnread = res.payload is Map
              ? (res.payload['unread_count'] as num?)?.toInt()
              : null;
          _unreadCount = serverUnread ?? (_unreadCount > 0 ? _unreadCount - 1 : 0);
        });
        try {
          Provider.of<NotificationProvider>(context, listen: false)
              .decrementUnreadCount();
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<void> _handleNotifTap(dynamic rawNotif, int index) async {
    final notif = rawNotif is Map
        ? Map<String, dynamic>.from(rawNotif)
        : <String, dynamic>{};
    if (notif['is_read'] != true && notif['id'] != null) {
      _markRead(notif['id'].toString(), index);
    }
    await navigateFromNotification(context, notif, currentRole: 'reader');
  }

  Widget _buildNotifTile(dynamic rawNotif, int index, ThemeData theme, AppStrings s) {
    final notif = rawNotif is Map
        ? Map<String, dynamic>.from(rawNotif)
        : <String, dynamic>{};
    final isRead = notif['is_read'] == true;
    final dataMap = parseNotificationData(notif['data']);
    final rawType = (notif['type'] ?? '').toString();
    final visualType = rawType == 'announcement'
        ? (dataMap['category'] ?? rawType).toString()
        : rawType;
    final icon = _notifIcon(visualType);
    final color = _notifColor(visualType, theme);
    final target = resolveNotificationTarget(notif, currentRole: 'reader');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isRead ? Colors.grey.withAlpha(25) : theme.primaryColor.withAlpha(8),
        borderRadius: BorderRadius.circular(14),
        border: isRead ? null : Border.all(color: theme.primaryColor.withAlpha(30)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _handleNotifTap(notif, index),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: color.withAlpha(20), shape: BoxShape.circle),
                  child: Icon(icon, color: color, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        notif['title'] ?? '',
                        style: TextStyle(fontWeight: isRead ? FontWeight.normal : FontWeight.bold, fontSize: 13),
                      ),
                      if (notif['body'] != null &&
                          notif['body'].toString().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          notif['body'].toString(),
                          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text(_timeAgo(notif['created_at'], s), style: TextStyle(fontSize: 10, color: Colors.grey[400])),
                          if (target != null) ...[
                            const Spacer(),
                            NotificationActionBadge(
                              label: target.actionLabel,
                              color: color,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (!isRead) ...[
                  const SizedBox(width: 8),
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(top: 4),
                    decoration: BoxDecoration(color: theme.primaryColor, shape: BoxShape.circle),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _markAllRead() async {
    try {
      await ApiService.post(ApiEndpoints.notificationMarkAllRead, body: {'role': 'reader'});
      if (mounted) {
        try {
          Provider.of<NotificationProvider>(context, listen: false)
              .clearUnreadCount();
        } catch (_) {}
      }
      _fetch();
    } catch (_) {}
  }

  // Reader notification types
  IconData _notifIcon(String type) => switch (type) {
    'comment_reply' || 'new_comment' => Icons.chat_bubble_outline,
    'comment_like' || 'series_like' || 'episode_like' => Icons.favorite_rounded,
    'new_episode' => Icons.auto_stories,
    'new_series' => Icons.library_books,
    'episode_unlock' => Icons.lock_open_rounded,
    'purchase_success' => Icons.check_circle,
    'follow_update' || 'new_follower' => Icons.person_add_alt_1,
    'badge_earned' => Icons.emoji_events_rounded,
    'mission_complete' => Icons.task_alt_rounded,
    'daily_reward' => Icons.card_giftcard_rounded,
    'level_up' => Icons.trending_up_rounded,
    'season_reward' => Icons.military_tech_rounded,
    'topup_approved' || 'coin_adjusted' => Icons.account_balance_wallet_rounded,
    'topup_rejected' || 'moderation_notice' => Icons.gpp_maybe_rounded,
    'system' || 'announcement' => Icons.campaign_rounded,
    _ => Icons.notifications_outlined,
  };

  Color _notifColor(String type, ThemeData theme) => switch (type) {
    'comment_reply' || 'new_comment' => Colors.teal,
    'comment_like' || 'series_like' || 'episode_like' => Colors.redAccent,
    'new_episode' => Colors.blue,
    'new_series' => Colors.indigo,
    'episode_unlock' || 'purchase_success' => Colors.green,
    'follow_update' || 'new_follower' => theme.primaryColor,
    'badge_earned' => Colors.amber.shade700,
    'mission_complete' => Colors.teal,
    'daily_reward' => Colors.green,
    'level_up' => Colors.purple,
    'season_reward' => Colors.deepOrange,
    'topup_approved' => Colors.green,
    'topup_rejected' || 'moderation_notice' => Colors.redAccent,
    'coin_adjusted' => Colors.amber.shade700,
    'system' || 'announcement' => Colors.grey,
    _ => Colors.blueGrey,
  };

  String _timeAgo(String? dateStr, AppStrings s) {
    if (dateStr == null) return '';
    try {
      final dt = DateTime.parse(dateStr);
      final diff = DateTime.now().difference(dt);
      if (diff.inMinutes < 1) return s.tr('Just now', 'Baru saja');
      if (diff.inMinutes < 60) return s.tr('${diff.inMinutes}m ago', '${diff.inMinutes} menit lalu');
      if (diff.inHours < 24) return s.tr('${diff.inHours}h ago', '${diff.inHours} jam lalu');
      if (diff.inDays < 7) return s.tr('${diff.inDays}d ago', '${diff.inDays} hari lalu');
      return s.formatDate(dt);
    } catch (_) {
      return '';
    }
  }
}
