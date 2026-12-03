import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../shared/providers/notification_provider.dart';
import '../../shared/utils/notification_navigator.dart';

/// Author Notification Screen: shows author-specific notifications
/// (episode unlocks, tips, new followers, tier ups, badge earned).
class AuthorNotificationScreen extends StatefulWidget {
  const AuthorNotificationScreen({super.key});

  @override
  State<AuthorNotificationScreen> createState() =>
      _AuthorNotificationScreenState();
}

class _AuthorNotificationScreenState extends State<AuthorNotificationScreen> {
  List<dynamic> _notifications = [];
  bool _isLoading = true;
  String? _loadError;
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(
        '${ApiEndpoints.notifications}?role=author',
      );
      if (!mounted) return;
      if (res.success) {
        final json = res.payload ?? {};
        setState(() {
          _notifications = (json['data'] ?? []) as List;
          _unreadCount = json['unread_count'] ?? 0;
          _isLoading = false;
          _loadError = null;
        });
      } else {
        setState(() {
          _isLoading = false;
          _loadError = AppStrings.current.tr(
            'Failed to load notifications. Check your connection and try again.',
            'Notifikasi belum berhasil dimuat. Periksa koneksi dan coba lagi.',
          );
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = AppStrings.current.tr(
            'Failed to load notifications. Check your connection and try again.',
            'Notifikasi belum berhasil dimuat. Periksa koneksi dan coba lagi.',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(s.authorNotificationsTitle),
        centerTitle: false,
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        actions: [
          if (_unreadCount > 0)
            TextButton(
              onPressed: _markAllRead,
              child: Text(
                s.notificationsMarkAllRead,
                style: TextStyle(fontSize: 12, color: theme.primaryColor),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _fetch,
              child: _loadError != null
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(24),
                      children: [
                        Text(_loadError!, textAlign: TextAlign.center),
                        TextButton(onPressed: _fetch, child: Text(s.retry)),
                      ],
                    )
                  : _notifications.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 80),
                        Center(
                          child: Column(
                            children: [
                              Icon(
                                Icons.campaign_outlined,
                                size: 64,
                                color: Colors.grey[300],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                s.notificationsEmptyTitle,
                                style: TextStyle(
                                  color: Colors.grey[500],
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                s.tr(
                                  'When readers unlock episodes,\ntip, or follow you, everything appears here.',
                                  'Saat readers unlock episode,\ntip, atau follow kamu, semuanya muncul di sini.',
                                ),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.grey[400],
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ─── Unread Banner ───
                        if (_unreadCount > 0)
                          Container(
                            margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: theme.primaryColor.withAlpha(15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.mark_email_unread,
                                  size: 18,
                                  color: theme.primaryColor,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    s.tr(
                                      '$_unreadCount new notifications',
                                      '$_unreadCount notifikasi baru',
                                    ),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: theme.primaryColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        // ─── Notification List ───
                        Expanded(
                          child: ListView.builder(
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
                      ],
                    ),
            ),
    );
  }

  Future<void> _handleNotifTap(dynamic rawNotif, int index) async {
    final notif = rawNotif is Map
        ? Map<String, dynamic>.from(rawNotif)
        : <String, dynamic>{};
    if (notif['is_read'] != true && notif['id'] != null) {
      _markRead(notif['id'].toString(), index);
    }
    await navigateFromNotification(context, notif, currentRole: 'author');
  }

  Widget _buildNotifTile(
    dynamic rawNotif,
    int index,
    ThemeData theme,
    AppStrings s,
  ) {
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
    final target = resolveNotificationTarget(notif, currentRole: 'author');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isRead ? theme.cardColor : color.withAlpha(8),
        borderRadius: BorderRadius.circular(14),
        border: isRead ? null : Border.all(color: color.withAlpha(40)),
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
                  decoration: BoxDecoration(
                    color: color.withAlpha(20),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        notif['title'] ?? '',
                        style: TextStyle(
                          fontWeight: isRead ? FontWeight.normal : FontWeight.bold,
                          fontSize: 13,
                        ),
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
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _TypeBadge(type: visualType),
                          Text(
                            _timeAgo(notif['created_at'], s),
                            style: TextStyle(fontSize: 10, color: Colors.grey[400]),
                          ),
                          if (target != null) ...[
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
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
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
      await ApiService.post(ApiEndpoints.notificationMarkAllRead, body: {
        'role': 'author',
      });
      if (mounted) {
        try {
          Provider.of<NotificationProvider>(context, listen: false)
              .clearUnreadCount();
        } catch (_) {}
      }
      _fetch();
    } catch (_) {}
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

  // Author notification types
  IconData _notifIcon(String type) => switch (type) {
    'episode_unlock' => Icons.lock_open_rounded,
    'tip_received' => Icons.monetization_on_rounded,
    'new_follower' => Icons.person_add_rounded,
    'new_comment' || 'comment_reply' => Icons.chat_bubble_rounded,
    'series_like' || 'episode_like' || 'comment_like' => Icons.favorite_rounded,
    'badge_earned' => Icons.emoji_events_rounded,
    'tier_up' => Icons.diamond_rounded,
    'daily_reward' => Icons.card_giftcard_rounded,
    'milestone' || 'series_like_milestone' => Icons.emoji_events_rounded,
    'withdrawal_processed' => Icons.account_balance_wallet_rounded,
    'author_pro_activated' || 'author_pro_deactivated' => Icons.workspace_premium_rounded,
    _ => Icons.campaign_rounded,
  };

  Color _notifColor(String type, ThemeData theme) => switch (type) {
    'episode_unlock' => Colors.orange,
    'tip_received' => Colors.pink,
    'new_follower' => theme.primaryColor,
    'new_comment' || 'comment_reply' => Colors.teal,
    'series_like' || 'episode_like' || 'comment_like' => Colors.redAccent,
    'badge_earned' => Colors.amber.shade700,
    'tier_up' => Colors.blue,
    'daily_reward' => Colors.green,
    'milestone' || 'series_like_milestone' => Colors.deepOrange,
    'withdrawal_processed' => Colors.green,
    'author_pro_activated' => Colors.amber.shade700,
    'author_pro_deactivated' => Colors.deepOrange,
    _ => Colors.grey,
  };

  String _timeAgo(String? dateStr, AppStrings s) {
    if (dateStr == null) return '';
    try {
      final dt = DateTime.parse(dateStr);
      final diff = DateTime.now().difference(dt);
      if (diff.inMinutes < 1) return s.tr('Just now', 'Baru saja');
      if (diff.inMinutes < 60) {
        return s.tr('${diff.inMinutes}m ago', '${diff.inMinutes}m lalu');
      }
      if (diff.inHours < 24) {
        return s.tr('${diff.inHours}h ago', '${diff.inHours}j lalu');
      }
      if (diff.inDays < 7) {
        return s.tr('${diff.inDays}d ago', '${diff.inDays}h lalu');
      }
      return s.formatDate(dt);
    } catch (_) {
      return '';
    }
  }
}

// Small type badge
class _TypeBadge extends StatelessWidget {
  final String type;
  const _TypeBadge({required this.type});

  IconData get icon => switch (type) {
    'episode_unlock' => Icons.lock_open,
    'tip_received' => Icons.monetization_on,
    'new_follower' => Icons.person_add,
    'new_comment' || 'comment_reply' => Icons.chat_bubble,
    'series_like' || 'episode_like' || 'comment_like' => Icons.favorite,
    'badge_earned' => Icons.military_tech,
    'tier_up' => Icons.upgrade,
    'daily_reward' => Icons.card_giftcard,
    'milestone' => Icons.flag,
    'series_like_milestone' => Icons.emoji_events,
    'withdrawal_processed' => Icons.account_balance_wallet,
    'author_pro_activated' || 'author_pro_deactivated' => Icons.workspace_premium,
    _ => Icons.info,
  };

  String _label(AppStrings s) => switch (type) {
    'episode_unlock' => s.tr('Unlock', 'Unlock'),
    'tip_received' => s.tr('Tip', 'Tip'),
    'new_follower' => s.tr('Follower', 'Pengikut'),
    'new_comment' || 'comment_reply' => s.tr('Comment', 'Komentar'),
    'series_like' || 'episode_like' || 'comment_like' => s.tr('Like', 'Suka'),
    'badge_earned' => s.tr('Badge', 'Lencana'),
    'tier_up' => s.tr('Tier', 'Tier'),
    'daily_reward' => s.tr('Reward', 'Hadiah'),
    'milestone' => s.tr('Milestone', 'Milestone'),
    'series_like_milestone' => s.tr('Achievement', 'Pencapaian'),
    'withdrawal_processed' => s.tr('Withdrawal', 'Penarikan'),
    'author_pro_activated' || 'author_pro_deactivated' => 'Author Pro',
    _ => s.tr('Info', 'Info'),
  };

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: Colors.grey[600]),
          const SizedBox(width: 4),
          Text(_label(s), style: TextStyle(fontSize: 9, color: Colors.grey[600])),
        ],
      ),
    );
  }
}
