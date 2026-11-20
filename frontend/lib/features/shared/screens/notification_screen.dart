import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/notification_preferences.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../shared/providers/notification_provider.dart';
import '../../../core/services/auth_provider.dart';
import '../utils/notification_navigator.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  List<dynamic> _notifications = [];
  bool _isLoading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchNotifications();
    });
  }

  Future<void> _fetchNotifications() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _hasError = false;
    });

    final authProv = Provider.of<AuthProvider>(context, listen: false);
    final role = authProv.role;

    try {
      final response = await ApiService.get('notifications?role=$role');
      if (response.success) {
        final data = response.payload;
        if (mounted) {
          setState(() {
            _notifications = data['data'] ?? [];
            _isLoading = false;
          });
        }
      } else {
        if (mounted) setState(() => _hasError = true);
      }
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _markAllRead() async {
    final authProv = Provider.of<AuthProvider>(context, listen: false);
    final role = authProv.role;

    try {
      final response =
          await ApiService.post(ApiEndpoints.notificationMarkAllRead, body: {
        'role': role,
      });
      if (response.success) {
        if (mounted) {
          context.read<NotificationProvider>().clearUnreadCount();
        }
        _fetchNotifications();
      }
    } catch (_) {}
  }

  Future<void> _markRead(String id, int index) async {
    try {
      final response = await ApiService.post('notifications/$id/read', body: {});
      if (response.success) {
        if (mounted) {
          setState(() {
            _notifications[index]['is_read'] = true; // backend serializes is_read as bool
          });
          context.read<NotificationProvider>().decrementUnreadCount();
        }
      }
    } catch (_) {}
  }

  // Navigate to the relevant in-app screen based on the notification type and payload.
  void _navigateFromNotif(Map<String, dynamic> notif) {
    final role = Provider.of<AuthProvider>(context, listen: false).role;
    navigateFromNotification(context, notif, currentRole: role);
  }

  String _formatTime(String? dateString) {
    if (dateString == null) return '';
    try {
      final date = DateTime.parse(dateString);
      return timeago.format(date);
    } catch (_) {
      return '';
    }
  }

  Future<void> _cleanupNotifications() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bersihkan Notifikasi?'),
        content: const Text('Notifikasi yang sudah dibaca (lebih dari 7 hari) akan dihapus permanen.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      final res = await ApiService.delete(ApiEndpoints.notificationCleanup);
      if (res.success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Notifikasi lama berhasil dibersihkan')));
        _fetchNotifications();
      }
    } catch (_) {}
  }

  Future<void> _showPreferences() async {
    Map<String, bool> prefs = {};
    bool pushEnabled = true;
    try {
      final res = await ApiService.get(ApiEndpoints.notificationPreferences);
      if (!res.success) throw StateError('preferences unavailable');
      if (res.success) {
        final data = res.payload;
        if (data is Map) {
          data.forEach((k, v) {
            if (v is bool) prefs[k.toString()] = v;
          });
        }
      }
      pushEnabled = (await SharedPreferences.getInstance()).getBool(pushNotificationsPreferenceKey) ?? true;
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Gagal memuat pengaturan notifikasi. Coba lagi.')));
      return;
    }

    if (!mounted) return;

    // Key harus sama persis dengan tipe notifikasi di backend, karena peta ini
    // dikirim apa adanya sebagai body dan dipakai untuk membaca balikan GET.
    final labels = {
      'announcement': 'Pengumuman & Info Penting',
      'new_follower': 'Follower baru',
      'new_comment': 'Komentar baru',
      'comment_reply': 'Balasan komentar',
      'comment_like': 'Suka pada komentar',
      'episode_like': 'Suka pada episode',
      'series_like': 'Suka pada serial',
      'series_like_milestone': 'Pencapaian suka serial',
      'new_episode': 'Episode baru dari penulis yang kamu ikuti',
      'episode_unlock': 'Episode kamu di-unlock pembaca',
      'tip_received': 'Tips yang kamu terima',
      'mission_complete': 'Misi selesai',
      'badge_earned': 'Badge baru',
      'level_up': 'Naik level',
      'daily_reward': 'Hadiah harian',
    };

    bool saving = false;
    String? saveError;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Pengaturan Notifikasi'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (saveError != null) Text(saveError!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                ...labels.entries.map((entry) {
                return SwitchListTile(
                  dense: true,
                  title: Text(entry.value, style: const TextStyle(fontSize: 14)),
                  value: prefs[entry.key] ?? true,
                  onChanged: saving ? null : (val) {
                    setDialogState(() => prefs[entry.key] = val);
                  },
                );
                }),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: saving ? null : () async {
                setDialogState(() { saving = true; saveError = null; });
                try {
                  final result = await ApiService.put(ApiEndpoints.notificationPreferences, body: {
                    'preferences': [for (final entry in prefs.entries) {
                      'type': entry.key,
                      'enabled': entry.value,
                      'push_enabled': pushEnabled && entry.value,
                    }],
                  });
                  if (!ctx.mounted) return;
                  if (result.success) {
                    Navigator.pop(ctx);
                  } else {
                    setDialogState(() => saveError = 'Pengaturan belum tersimpan. Coba lagi.');
                  }
                } catch (_) {
                  if (ctx.mounted) setDialogState(() => saveError = 'Pengaturan belum tersimpan. Coba lagi.');
                } finally {
                  if (ctx.mounted) setDialogState(() => saving = false);
                }
              },
              child: Text(saving ? 'Menyimpan...' : 'Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Notifications',),
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (val) {
              if (val == 'read_all') _markAllRead();
              if (val == 'cleanup') _cleanupNotifications();
              if (val == 'prefs') _showPreferences();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'read_all', child: Text('Tandai semua dibaca')),
              const PopupMenuItem(value: 'cleanup', child: Text('Bersihkan notifikasi lama')),
              const PopupMenuItem(value: 'prefs', child: Text('Pengaturan notifikasi')),
            ],
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _hasError
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Gagal memuat notifikasi'),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: _fetchNotifications,
                    child: const Text('Coba Lagi'),
                  ),
                ],
              ),
            )
          : _notifications.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.notifications_off,
                    size: 64,
                    color: Colors.grey[400],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Belum ada notifikasi',
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              itemCount: _notifications.length,
              itemBuilder: (context, i) {
                final notif = _notifications[i];
                final isUnread =
                    notif['is_read'] == 0 || notif['is_read'] == false;
                final rawType = (notif['type'] ?? 'default').toString();
                final dataMap = parseNotificationData(notif['data']);
                final type = (dataMap['category'] ?? rawType).toString();
                final notifMap = Map<String, dynamic>.from(notif as Map);
                final role = Provider.of<AuthProvider>(context, listen: false).role;
                final target = resolveNotificationTarget(notifMap, currentRole: role);
                final accentColor = _notifColor(type, theme);

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: isUnread
                        ? theme.primaryColor.withAlpha(10)
                        : theme.cardColor,
                    borderRadius: BorderRadius.circular(14),
                    border: isUnread
                        ? Border.all(color: theme.primaryColor.withAlpha(30))
                        : null,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        if (isUnread && notif['id'] != null) {
                          _markRead(notif['id'].toString(), i);
                        }
                        _navigateFromNotif(notifMap);
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: accentColor.withAlpha(25),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _notifIcon(type),
                                color: accentColor,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    notif['title'] ?? '',
                                    style: TextStyle(
                                      fontWeight: isUnread
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      fontSize: 13,
                                    ),
                                  ),
                                  if (notif['body'] != null &&
                                      notif['body'].toString().isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      notif['body'].toString(),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey[600],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Text(
                                        _formatTime(notif['created_at']),
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey[400],
                                        ),
                                      ),
                                      if (target != null) ...[
                                        const Spacer(),
                                        NotificationActionBadge(
                                          label: target.actionLabel,
                                          color: accentColor,
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (isUnread) ...[
                              const SizedBox(width: 8),
                              Container(
                                width: 8,
                                height: 8,
                                margin: const EdgeInsets.only(top: 4),
                                decoration: BoxDecoration(
                                  color: theme.primaryColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  IconData _notifIcon(String type) {
    switch (type) {
      case 'announcement':
      case 'season_event':
        return Icons.campaign_rounded;
      case 'maintenance':
        return Icons.build_circle_rounded;
      case 'topup_approved':
      case 'coin_adjusted':
      case 'withdrawal_processed':
        return Icons.account_balance_wallet_rounded;
      case 'topup_rejected':
      case 'moderation_notice':
        return Icons.gpp_maybe_rounded;
      case 'author_pro_activated':
      case 'author_pro_deactivated':
        return Icons.workspace_premium_rounded;
      case 'new_series':
        return Icons.library_books_rounded;
      case 'episode':
      case 'new_episode':
      case 'publish':
        return Icons.auto_stories;
      case 'follower':
      case 'follow':
      case 'new_follower':
        return Icons.person_add;
      case 'comment':
      case 'new_comment':
      case 'comment_reply':
        return Icons.comment;
      case 'like':
      case 'series_like':
      case 'episode_like':
      case 'comment_like':
        return Icons.favorite;
      case 'series_like_milestone':
        return Icons.emoji_events;
      case 'reward':
      case 'daily_reward':
        return Icons.card_giftcard;
      case 'tip_received':
      case 'episode_unlock':
        return Icons.monetization_on;
      case 'welcome':
      case 'gamification':
      case 'level_up':
      case 'mission_complete':
      case 'badge_earned':
      case 'achievement':
        return Icons.emoji_events;
      case 'system':
        return Icons.info;
      default:
        return Icons.notifications;
    }
  }

  Color _notifColor(String type, ThemeData theme) {
    switch (type) {
      case 'announcement':
      case 'season_event':
        return theme.primaryColor;
      case 'maintenance':
      case 'moderation_notice':
        return Colors.deepOrange;
      case 'topup_approved':
      case 'withdrawal_processed':
        return Colors.green;
      case 'topup_rejected':
        return Colors.red;
      case 'author_pro_activated':
      case 'coin_adjusted':
        return Colors.amber.shade700;
      case 'author_pro_deactivated':
        return Colors.deepOrange;
      case 'new_series':
        return Colors.indigo;
      case 'episode':
      case 'new_episode':
      case 'publish':
        return Colors.blue;
      case 'follower':
      case 'follow':
      case 'new_follower':
        return theme.primaryColor;
      case 'comment':
      case 'new_comment':
      case 'comment_reply':
        return Colors.orange;
      case 'like':
      case 'series_like':
      case 'episode_like':
      case 'comment_like':
        return Colors.red;
      case 'reward':
      case 'daily_reward':
      case 'gamification':
      case 'level_up':
      case 'mission_complete':
      case 'badge_earned':
      case 'achievement':
        return Colors.green;
      case 'tip_received':
      case 'episode_unlock':
        return Colors.amber;
      case 'welcome':
        return Colors.pink;
      default:
        return Colors.grey;
    }
  }
}
