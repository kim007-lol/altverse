import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../author/screens/author_pro_screen.dart';
import '../../author/screens/withdrawal_screen.dart';
import '../../gamification/screens/badges_screen.dart';
import '../../gamification/screens/daily_reward_screen.dart';
import '../../reader/screens/author_profile_screen.dart';
import '../../reader/screens/following_screen.dart';
import '../../reader/screens/missions_screen.dart';
import '../../reader/screens/reader_profile_screen.dart';
import '../../reader/screens/reading_screen.dart';
import '../../reader/screens/series_detail_screen.dart';
import '../../reader/screens/wallet_screen.dart';

/// Parses notification metadata that may arrive as a Map or serialized JSON string.
Map<String, dynamic> parseNotificationData(dynamic raw) {
  if (raw is Map<String, dynamic>) {
    return Map<String, dynamic>.from(raw);
  }
  if (raw is Map) {
    return raw.map((k, v) => MapEntry(k.toString(), v));
  }
  if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isNotEmpty) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map) {
          return decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      } catch (_) {}
    }
  }
  return <String, dynamic>{};
}

int _parseNotifInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    return int.tryParse(value.trim()) ?? 0;
  }
  return 0;
}

/// Resolved in-app destination for a notification item or push/WS popup.
class NotificationTarget {
  final String routeKey;
  final String actionLabel;
  final WidgetBuilder buildScreen;

  const NotificationTarget({
    required this.routeKey,
    required this.actionLabel,
    required this.buildScreen,
  });
}

NotificationTarget? _resolveFromActionUrl(String rawUrl) {
  final s = AppStrings.current;
  var path = rawUrl.trim();
  if (path.isEmpty) return null;

  final uri = Uri.tryParse(path);
  if (path.startsWith('http://') || path.startsWith('https://')) {
    final host = (uri?.host ?? '').toLowerCase();
    if (host != 'altverse.web.id' && host != 'www.altverse.web.id') {
      return null;
    }
    path = '${uri!.path}${uri.hasQuery ? '?${uri.query}' : ''}';
    if (path.isEmpty) return null;
  }
  if (!path.startsWith('/') || path.startsWith('//')) return null;

  final panelUid = (uri?.queryParameters['panel'] ?? '').trim();

  final readMatch = RegExp(
    r'^/(?:read|series)/(\d+)/(?:episodes/)?(\d+)(?:[/?#].*)?$',
  ).firstMatch(path);
  if (readMatch != null) {
    final seriesId = int.tryParse(readMatch.group(1) ?? '') ?? 0;
    final episodeId = int.tryParse(readMatch.group(2) ?? '') ?? 0;
    if (seriesId > 0 && episodeId > 0) {
      return NotificationTarget(
        routeKey: 'reading:$seriesId:$episodeId',
        actionLabel: s.tr('Read Episode', 'Baca Episode'),
        buildScreen: (_) => ReadingScreen(
          seriesId: seriesId,
          episodeId: episodeId,
          initialPanelUid: panelUid.isNotEmpty ? panelUid : null,
        ),
      );
    }
  }

  final seriesMatch = RegExp(r'^/series/(\d+)(?:[/?#].*)?$').firstMatch(path);
  if (seriesMatch != null) {
    final seriesId = int.tryParse(seriesMatch.group(1) ?? '') ?? 0;
    if (seriesId > 0) {
      return NotificationTarget(
        routeKey: 'series:$seriesId',
        actionLabel: s.tr('View Series', 'Lihat Series'),
        buildScreen: (_) => SeriesDetailScreen(seriesId: seriesId),
      );
    }
  }

  final readerMatch = RegExp(r'^/u/(\d+)(?:[/?#].*)?$').firstMatch(path);
  if (readerMatch != null) {
    final userId = int.tryParse(readerMatch.group(1) ?? '') ?? 0;
    if (userId > 0) {
      return NotificationTarget(
        routeKey: 'reader_profile:$userId',
        actionLabel: s.tr('View Profile', 'Lihat Profil'),
        buildScreen: (_) => ReaderProfileScreen(userId: userId),
      );
    }
  }

  final authorMatch = RegExp(
    r'^/author(?:-profile)?/(\d+)(?:[/?#].*)?$',
  ).firstMatch(path);
  if (authorMatch != null) {
    final authorId = int.tryParse(authorMatch.group(1) ?? '') ?? 0;
    if (authorId > 0) {
      return NotificationTarget(
        routeKey: 'author_profile:$authorId',
        actionLabel: s.tr('View Creator', 'Lihat Author'),
        buildScreen: (_) => AuthorProfileScreen(authorId: authorId),
      );
    }
  }

  if (path.startsWith('/author/withdrawals')) {
    return NotificationTarget(
      routeKey: 'withdrawals',
      actionLabel: s.tr('View Withdrawals', 'Lihat Penarikan'),
      buildScreen: (_) => const WithdrawalScreen(),
    );
  }
  if (path.startsWith('/author/pro')) {
    return NotificationTarget(
      routeKey: 'author_pro',
      actionLabel: s.tr('View Author Pro', 'Lihat Author Pro'),
      buildScreen: (_) => const AuthorProScreen(),
    );
  }
  if (path.startsWith('/wallet')) {
    return NotificationTarget(
      routeKey: 'wallet',
      actionLabel: s.tr('View Wallet', 'Lihat Dompet'),
      buildScreen: (_) => const WalletScreen(),
    );
  }
  if (path.startsWith('/badges')) {
    return NotificationTarget(
      routeKey: 'badges',
      actionLabel: s.tr('View Badges', 'Lihat Lencana'),
      buildScreen: (_) => const BadgesScreen(),
    );
  }
  if (path.startsWith('/missions')) {
    return NotificationTarget(
      routeKey: 'missions',
      actionLabel: s.tr('View Missions', 'Lihat Misi'),
      buildScreen: (_) => const MissionsScreen(),
    );
  }
  return null;
}

/// Resolves the target screen for any backend or cached notification payload.
NotificationTarget? resolveNotificationTarget(
  Map<String, dynamic> notif, {
  String currentRole = 'reader',
}) {
  final s = AppStrings.current;
  final type = (notif['type'] ?? '').toString().trim().toLowerCase();
  final data = parseNotificationData(notif['data']);
  final seriesId = _parseNotifInt(data['series_id'] ?? notif['series_id']);
  final episodeId = _parseNotifInt(data['episode_id'] ?? notif['episode_id']);
  final authorId = _parseNotifInt(data['author_id'] ?? notif['author_id']);
  final userId = _parseNotifInt(
    data['follower_id'] ??
        data['user_id'] ??
        data['sender_id'] ??
        notif['follower_id'] ??
        notif['user_id'],
  );
  final actionUrl = (data['action_url'] ?? notif['action_url'] ?? '').toString();
  final effectiveType = type == 'announcement'
      ? (data['category'] ?? type).toString().trim().toLowerCase()
      : type;

  switch (effectiveType) {
    case 'new_episode':
    case 'episode':
    case 'publish':
      if (seriesId > 0 && episodeId > 0) {
        return NotificationTarget(
          routeKey: 'reading:$seriesId:$episodeId',
          actionLabel: s.tr('Read Episode', 'Baca Episode'),
          buildScreen: (_) => ReadingScreen(seriesId: seriesId, episodeId: episodeId),
        );
      }
      if (seriesId > 0) {
        return NotificationTarget(
          routeKey: 'series:$seriesId',
          actionLabel: s.tr('View Series', 'Lihat Series'),
          buildScreen: (_) => SeriesDetailScreen(seriesId: seriesId),
        );
      }
      break;

    case 'new_series':
      if (seriesId > 0) {
        return NotificationTarget(
          routeKey: 'series:$seriesId',
          actionLabel: s.tr('Read Series', 'Baca Series'),
          buildScreen: (_) => SeriesDetailScreen(seriesId: seriesId),
        );
      }
      if (authorId > 0) {
        return NotificationTarget(
          routeKey: 'author_profile:$authorId',
          actionLabel: s.tr('View Creator', 'Lihat Author'),
          buildScreen: (_) => AuthorProfileScreen(authorId: authorId),
        );
      }
      break;

    case 'series_like':
    case 'series_like_milestone':
      if (seriesId > 0) {
        return NotificationTarget(
          routeKey: 'series:$seriesId',
          actionLabel: s.tr('View Series', 'Lihat Series'),
          buildScreen: (_) => SeriesDetailScreen(seriesId: seriesId),
        );
      }
      break;

    case 'episode_unlock':
      if (currentRole != 'author' && seriesId > 0 && episodeId > 0) {
        return NotificationTarget(
          routeKey: 'reading:$seriesId:$episodeId',
          actionLabel: s.tr('Read Episode', 'Baca Episode'),
          buildScreen: (_) => ReadingScreen(seriesId: seriesId, episodeId: episodeId),
        );
      }
      if (seriesId > 0) {
        return NotificationTarget(
          routeKey: 'series:$seriesId',
          actionLabel: s.tr('View Series', 'Lihat Series'),
          buildScreen: (_) => SeriesDetailScreen(seriesId: seriesId),
        );
      }
      break;

    case 'episode_like':
    case 'new_comment':
    case 'comment_reply':
    case 'comment_like':
    case 'comment':
      if (seriesId > 0 && episodeId > 0) {
        return NotificationTarget(
          routeKey: 'reading:$seriesId:$episodeId',
          actionLabel: s.tr('Open Episode', 'Buka Episode'),
          buildScreen: (_) => ReadingScreen(seriesId: seriesId, episodeId: episodeId),
        );
      }
      if (seriesId > 0) {
        return NotificationTarget(
          routeKey: 'series:$seriesId',
          actionLabel: s.tr('View Series', 'Lihat Series'),
          buildScreen: (_) => SeriesDetailScreen(seriesId: seriesId),
        );
      }
      break;

    case 'new_follower':
    case 'follower':
    case 'follow':
      if (userId > 0) {
        return NotificationTarget(
          routeKey: 'reader_profile:$userId',
          actionLabel: s.tr('View Profile', 'Lihat Profil'),
          buildScreen: (_) => ReaderProfileScreen(userId: userId),
        );
      }
      return NotificationTarget(
        routeKey: 'followers',
        actionLabel: s.tr('View Followers', 'Lihat Pengikut'),
        buildScreen: (_) => const FollowingScreen(showFollowers: true),
      );

    case 'tip_received':
      if (userId > 0) {
        return NotificationTarget(
          routeKey: 'reader_profile:$userId',
          actionLabel: s.tr('View Sender', 'Lihat Pengirim'),
          buildScreen: (_) => ReaderProfileScreen(userId: userId),
        );
      }
      return NotificationTarget(
        routeKey: 'wallet',
        actionLabel: s.tr('View Wallet', 'Lihat Dompet'),
        buildScreen: (_) => const WalletScreen(),
      );

    case 'badge_earned':
    case 'achievement':
      return NotificationTarget(
        routeKey: 'badges',
        actionLabel: s.tr('View Badges', 'Lihat Lencana'),
        buildScreen: (_) => const BadgesScreen(),
      );

    case 'mission_complete':
    case 'level_up':
    case 'season_reward':
    case 'gamification':
      return NotificationTarget(
        routeKey: 'missions',
        actionLabel: s.tr('View Missions', 'Lihat Misi'),
        buildScreen: (_) => const MissionsScreen(),
      );

    case 'daily_reward':
    case 'reward':
      return NotificationTarget(
        routeKey: 'daily_reward',
        actionLabel: s.tr('Daily Claim', 'Klaim Harian'),
        buildScreen: (_) => const DailyRewardScreen(),
      );

    case 'topup_approved':
    case 'topup_rejected':
    case 'coin_adjusted':
      return NotificationTarget(
        routeKey: 'wallet',
        actionLabel: s.tr('View Wallet', 'Lihat Dompet'),
        buildScreen: (_) => const WalletScreen(),
      );

    case 'withdrawal_processed':
      return NotificationTarget(
        routeKey: 'withdrawals',
        actionLabel: s.tr('View Withdrawals', 'Lihat Penarikan'),
        buildScreen: (_) => const WithdrawalScreen(),
      );

    case 'author_pro_activated':
    case 'author_pro_deactivated':
      return NotificationTarget(
        routeKey: 'author_pro',
        actionLabel: s.tr('View Author Pro', 'Lihat Author Pro'),
        buildScreen: (_) => const AuthorProScreen(),
      );

    case 'moderation_notice':
      if (seriesId > 0) {
        return NotificationTarget(
          routeKey: 'series:$seriesId',
          actionLabel: s.tr('View Series', 'Lihat Series'),
          buildScreen: (_) => SeriesDetailScreen(seriesId: seriesId),
        );
      }
      break;
  }

  return _resolveFromActionUrl(actionUrl);
}

/// Pushes the resolved notification destination onto [context]'s Navigator.
Future<bool> navigateFromNotification(
  BuildContext context,
  Map<String, dynamic> notif, {
  String currentRole = 'reader',
}) async {
  final target = resolveNotificationTarget(notif, currentRole: currentRole);
  if (target == null || !context.mounted) return false;
  await Navigator.of(context).push(MaterialPageRoute(builder: target.buildScreen));
  return true;
}

/// Compact inline action cue showing a notification's backlink target.
class NotificationActionBadge extends StatelessWidget {
  final String label;
  final Color color;

  const NotificationActionBadge({
    super.key,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(18),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 3),
          Icon(
            Icons.arrow_forward_rounded,
            size: 12,
            color: color,
          ),
        ],
      ),
    );
  }
}
