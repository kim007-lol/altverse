import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import 'modern_player_flow.dart';
import 'modern_canonical_phone_player.dart';
import 'app_icons.dart';

// ═══════════════════════════════════════════════════════════════════════════
// SEALED FINITE STATE MACHINE (FSM) UNTUK SIMULASI HP AU MODERN (iOS 26)
// ═══════════════════════════════════════════════════════════════════════════

sealed class ModernPhoneState {
  const ModernPhoneState();
  String get id;
}

class LockscreenPhoneState extends ModernPhoneState {
  const LockscreenPhoneState();
  @override
  String get id => 'lockscreen';
}

class PasscodePhoneState extends ModernPhoneState {
  const PasscodePhoneState();
  @override
  String get id => 'passcode';
}

class HomescreenPhoneState extends ModernPhoneState {
  const HomescreenPhoneState();
  @override
  String get id => 'homescreen';
}

class MessagesAppPhoneState extends ModernPhoneState {
  const MessagesAppPhoneState();
  @override
  String get id => 'messages';
}

class InstagramAppPhoneState extends ModernPhoneState {
  const InstagramAppPhoneState();
  @override
  String get id => 'instagram';
}

class XAppPhoneState extends ModernPhoneState {
  const XAppPhoneState();
  @override
  String get id => 'x';
}

class NotesAppPhoneState extends ModernPhoneState {
  const NotesAppPhoneState();
  @override
  String get id => 'notes';
}

class PhotosAppPhoneState extends ModernPhoneState {
  const PhotosAppPhoneState();
  @override
  String get id => 'photos';
}

class SafariCheckpointPhoneState extends ModernPhoneState {
  const SafariCheckpointPhoneState();
  @override
  String get id => 'safari';
}

class PhoneDialerAppState extends ModernPhoneState {
  const PhoneDialerAppState();
  @override
  String get id => 'phone';
}

class WeatherAppPhoneState extends ModernPhoneState {
  const WeatherAppPhoneState();
  @override
  String get id => 'weather';
}

class CalendarAppPhoneState extends ModernPhoneState {
  const CalendarAppPhoneState();
  @override
  String get id => 'calendar';
}

class MusicAppPhoneState extends ModernPhoneState {
  const MusicAppPhoneState();
  @override
  String get id => 'music';
}

class SettingsAppPhoneState extends ModernPhoneState {
  const SettingsAppPhoneState();
  @override
  String get id => 'settings';
}

class IncomingCallPhoneState extends ModernPhoneState {
  final Map<String, dynamic> callScene;
  final bool accepted;
  const IncomingCallPhoneState({
    required this.callScene,
    this.accepted = false,
  });
  @override
  String get id => 'call';
}

class EndingBlackoutPhoneState extends ModernPhoneState {
  final String text;
  const EndingBlackoutPhoneState({required this.text});
  @override
  String get id => 'ending';
}

// ═══════════════════════════════════════════════════════════════════════════
// REAL iOS 18 / iOS 26 LIQUID GLASS ICON ASSET HELPER
// ═══════════════════════════════════════════════════════════════════════════

class IosRealAppIcon extends StatelessWidget {
  final String appKey;
  final double size;
  final String? badge;
  final bool liquidGlass;

  /// Nama aplikasi untuk pembaca layar. Ikon dock tidak punya label teks,
  /// jadi tanpa ini aplikasi chat tidak punya nama yang bisa dibaca maupun
  /// ditargetkan pengujian.
  final String? label;

  const IosRealAppIcon({
    super.key,
    required this.appKey,
    this.size = 58,
    this.badge,
    this.liquidGlass = true,
    this.label,
  });

  /// Apakah [key] punya pemetaan ikon eksplisit.
  ///
  /// Dipakai uji paritas kontrak: id aplikasi baru yang belum dipetakan akan
  /// diam-diam jatuh ke ikon default, dan itu yang ingin dicegah.
  static bool isKnownIconKey(String key) {
    final normalized = key.toLowerCase().trim();
    return _iconFileMap('').containsKey(normalized);
  }

  static String assetPathFor(String key, {bool liquidGlass = true}) {
    final prefix = liquidGlass ? 'ios26_lg_' : 'ios18_';
    final normalized = key.toLowerCase().trim();
    final map = _iconFileMap(prefix);
    final file = map[normalized] ?? '${prefix}messages.png';
    return 'assets/icons/ios/$file';
  }

  /// Peta id aplikasi ke nama berkas ikon, tanpa direktori.
  static Map<String, String> _iconFileMap(String prefix) => <String, String>{
    'messages': '${prefix}messages.png',
    'chat': '${prefix}messages.png',
    'imessage': '${prefix}messages.png',
    'whatsapp': '${prefix}whatsapp.png',
    'line': '${prefix}messages.png',
    'kakaotalk': '${prefix}messages.png',
    'kakao': '${prefix}messages.png',
    'instagram': '${prefix}instagram.png',
    'x': '${prefix}twitter.png',
    'twitter': '${prefix}twitter.png',
    // 'social' adalah id di kontrak server (knownapps Go), 'x'/'twitter' id
    // sisi klien. Keduanya harus memetakan ke aset yang sama.
    'social': '${prefix}twitter.png',
    'notes': '${prefix}notes.png',
    'photos': '${prefix}photos.png',
    'gallery': '${prefix}photos.png',
    'safari': '${prefix}safari.png',
    'browser': '${prefix}safari.png',
    'phone': '${prefix}phone.png',
    'camera': '${prefix}camera.png',
    'settings': '${prefix}settings.png',
    'mail': '${prefix}mail.png',
    'weather': '${prefix}weather.png',
    'calendar': '${prefix}calendar.png',
    'clock': '${prefix}clock.png',
    'maps': '${prefix}maps.png',
    'music': '${prefix}music.png',
    'spotify': '${prefix}spotify.png',
    'youtube': '${prefix}youtube.png',
    'tiktok': '${prefix}tiktok.png',
    'wallet': '${prefix}wallet.png',
    'bank': '${prefix}wallet.png',
    // Shopee ada di katalog server; belum punya aset khusus, jadi memakai
    // ikon dompet agar tidak jatuh ke default messages.png.
    'shopee': '${prefix}wallet.png',
    'voice': '${prefix}music.png',
    'journal': '${prefix}files.png',
    'files': '${prefix}files.png',
    'facetime': '${prefix}facetime.png',
  };

  @override
  Widget build(BuildContext context) {
    final icon = AppIcon(
      appKey: appKey,
      size: size,
      badge: badge,
      hasShadow: true,
    );

    if (label == null || label!.isEmpty) return icon;
    return Semantics(label: label, image: true, child: icon);
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// AU KLASIK BLOCK RENDERER (CHAT WA/IMESSAGE, TWEET X, NARASI, IMAGE)
// ═══════════════════════════════════════════════════════════════════════════

class ClassicAuBlockList extends StatelessWidget {
  final List<dynamic> blocks;
  final List<dynamic> characters;
  final AppThemeTokens tokens;
  final Widget? footer;
  final ScrollController? controller;

  const ClassicAuBlockList({
    super.key,
    required this.blocks,
    required this.characters,
    required this.tokens,
    this.footer,
    this.controller,
  });

  Map<String, dynamic>? _findCharacter(String? nameOrHandle) {
    if (nameOrHandle == null || nameOrHandle.isEmpty) return null;
    final key = nameOrHandle.toLowerCase().replaceFirst(RegExp(r'^@'), '');
    for (final raw in characters) {
      if (raw is Map) {
        final id = (raw['id'] ?? '').toString().toLowerCase();
        final n = (raw['name'] ?? '').toString().toLowerCase();
        final h = (raw['handle'] ?? '').toString().toLowerCase().replaceFirst(
          RegExp(r'^@'),
          '',
        );
        if (id == key || n == key || h == key) {
          return Map<String, dynamic>.from(raw);
        }
      }
    }
    return null;
  }

  String _resolveDisplayName(Map<String, dynamic> block, String rawSender) {
    final overrides = block['participantNameOverrides'];
    if (overrides is Map) {
      final ov = overrides[rawSender];
      if (ov != null && ov.toString().trim().isNotEmpty) {
        return ov.toString().trim();
      }
    }
    final charData = _findCharacter(rawSender);
    if (charData != null) {
      final charName = (charData['name'] ?? '').toString().trim();
      if (overrides is Map && overrides[charName] != null) {
        final ov = overrides[charName].toString().trim();
        if (ov.isNotEmpty) return ov;
      }
      if (charName.isNotEmpty) return charName;
    }
    return rawSender;
  }

  Widget _buildTopNotifBanner(Map<String, dynamic> block) {
    final rawBanner = block['notificationBanner'];
    if (rawBanner is! Map || rawBanner['enabled'] != true) {
      return const SizedBox.shrink();
    }
    final sender =
        (rawBanner['senderName'] ?? rawBanner['title'] ?? 'Notifikasi')
            .toString();
    final app = (rawBanner['app'] ?? 'imessage').toString().toUpperCase();
    final body = (rawBanner['body'] ?? '').toString();
    final time = (rawBanner['time'] ?? 'sekarang').toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.notifications_active_rounded,
            size: 16,
            color: Colors.lightBlueAccent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$sender - $app',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white70,
                      ),
                    ),
                    Text(
                      time,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.white54,
                      ),
                    ),
                  ],
                ),
                if (body.isNotEmpty)
                  Text(
                    body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static final RegExp _unsafeTextControlRe = RegExp(
    r'[\u0000-\u001F\u007F\u200E\u200F\u202A-\u202E\u2066-\u2069]',
  );

  static String? _extractAuthorWatermark(Map<String, dynamic> block) {
    final wm = block['watermark'];
    String rawText = '';
    if (wm is Map) {
      if (wm['enabled'] == false) return null;
      rawText = (wm['text'] ?? '').toString();
    } else if (wm is String) {
      rawText = wm;
    }
    final cleaned = rawText.replaceAll(_unsafeTextControlRe, '').trim();
    if (cleaned.isEmpty) return null;
    return cleaned.length > 48 ? cleaned.substring(0, 48) : cleaned;
  }

  @override
  Widget build(BuildContext context) {
    final secondaryColor = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.45);
    return ListView.builder(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(16, 76, 16, 110),
      itemCount: blocks.length + (footer != null ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == blocks.length) {
          return Padding(
            padding: const EdgeInsets.only(top: 20),
            child: footer,
          );
        }
        final raw = blocks[index];
        if (raw is! Map) return const SizedBox.shrink();
        final block = Map<String, dynamic>.from(raw);
        final type = (block['type'] ?? 'chat').toString().toLowerCase();
        final category = (block['category'] ?? '').toString().toLowerCase();

        final Widget panel;
        if (type == 'call' || category == 'call' || category == 'lockscreen') {
          panel = _buildCallOrLockscreenBlock(block);
        } else {
          switch (type) {
            case 'tweet':
              panel = _buildTweetBlock(block);
              break;
            case 'narasi':
            case 'narrative':
              panel = _buildNarasiBlock(block);
              break;
            case 'image':
              panel = _buildImageBlock(block);
              break;
            case 'chat':
            default:
              panel = _buildChatBlock(block);
              break;
          }
        }

        final authorWatermark = _extractAuthorWatermark(block);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            panel,
            Padding(
              padding: const EdgeInsets.only(right: 6, top: 2, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (authorWatermark != null)
                    Text(
                      authorWatermark,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: secondaryColor,
                      ),
                    ),
                  Text(
                    'Altverse · Cerita Fiksi',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.2,
                      color: secondaryColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCallOrLockscreenBlock(Map<String, dynamic> block) {
    final rawSender = (block['sender'] ?? 'Karakter').toString();
    final sender = _resolveDisplayName(block, rawSender);
    final text = (block['text'] ?? '').toString();
    final time = (block['time'] ?? '09:41').toString();
    final skin = (block['skin'] ?? block['callStyle'] ?? 'ios_audio')
        .toString();
    final isLockscreen =
        skin == 'ios_lockscreen' || block['category'] == 'lockscreen';

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PopPanel(
        padding: const EdgeInsets.all(16),
        borderRadius: tokens.cardRadius,
        backgroundColor: tokens.surface,
        child: Column(
          children: [
            _buildTopNotifBanner(block),
            Icon(
              isLockscreen ? Icons.lock_clock_rounded : Icons.call_rounded,
              size: 28,
              color: tokens.accent,
            ),
            const SizedBox(height: 6),
            Text(
              isLockscreen ? time : sender,
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontSize: isLockscreen ? 26 : 16,
                fontWeight: FontWeight.w900,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              isLockscreen ? 'Notifikasi dari $sender' : 'Panggilan - $time',
              style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
            ),
            if (text.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: tokens.textPrimary),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildChatBlock(Map<String, dynamic> block) {
    final rawSender = (block['sender'] ?? 'Karakter').toString();
    final sender = _resolveDisplayName(block, rawSender);
    final charData = _findCharacter(rawSender);
    final isMe =
        block['side'] == 'right' ||
        block['is_me'] == true ||
        block['align'] == 'right';
    final text = (block['text'] ?? '').toString();
    final time = (block['time'] ?? '21:04').toString();
    final isDeleted = block['deleted'] == true;
    final isVoice = block['voice_note'] == true;
    final timeSeparator = (block['timeSeparatorBefore'] ?? '').toString();
    final replyToText = (block['replyToText'] ?? '').toString();
    final replyToSender = (block['replyToSender'] ?? 'Balasan').toString();
    final reaction = (block['reaction'] ?? '').toString();

    final bubbleColor = isMe ? tokens.accent : tokens.surface;
    final textColor = isMe
        ? AppTheme.onColor(tokens.accent)
        : tokens.textPrimary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: isMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          _buildTopNotifBanner(block),
          if (timeSeparator.isNotEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  timeSeparator,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 4, bottom: 3),
            child: Text(
              charData != null &&
                      (charData['handle'] ?? '').toString().isNotEmpty
                  ? '$sender (@${charData['handle']})'
                  : sender,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: tokens.textSecondary,
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(14),
                  topRight: const Radius.circular(14),
                  bottomLeft: Radius.circular(isMe ? 14 : 3),
                  bottomRight: Radius.circular(isMe ? 3 : 14),
                ),
                border: Border.all(color: tokens.border, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: tokens.border.withValues(alpha: 0.25),
                    offset: const Offset(2, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (replyToText.isNotEmpty)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$replyToSender: $replyToText',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: textColor.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                  if (isDeleted)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.block_rounded,
                          size: 14,
                          color: textColor.withValues(alpha: 0.7),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Pesan ini telah dihapus',
                          style: TextStyle(
                            fontSize: 13,
                            fontStyle: FontStyle.italic,
                            color: textColor.withValues(alpha: 0.75),
                          ),
                        ),
                      ],
                    )
                  else if (isVoice)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.play_circle_fill_rounded,
                          size: 24,
                          color: textColor,
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 110,
                          height: 4,
                          decoration: BoxDecoration(
                            color: textColor.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          text.isEmpty ? '0:14' : text,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                      ],
                    )
                  else
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        text,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.4,
                          color: textColor,
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (reaction.isNotEmpty) ...[
                        Text(
                          reaction,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        time,
                        style: TextStyle(
                          fontSize: 9.5,
                          color: textColor.withValues(alpha: 0.7),
                        ),
                      ),
                      if (isMe) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.done_all_rounded,
                          size: 13,
                          color: textColor.withValues(alpha: 0.9),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTweetBlock(Map<String, dynamic> block) {
    final rawSender = (block['sender'] ?? 'Anonim').toString();
    final sender = _resolveDisplayName(block, rawSender);
    final charData = _findCharacter(rawSender);
    final handle =
        (block['handle'] ??
                charData?['handle'] ??
                sender.toLowerCase().replaceAll(' ', '_'))
            .toString();
    final text = (block['text'] ?? '').toString();
    final quotePost = block['quotePost'];
    final qrtText =
        (block['qrt_text'] ??
                (quotePost is Map && quotePost['enabled'] == true
                    ? '${quotePost['authorName'] ?? ''}: ${quotePost['body'] ?? ''}'
                    : ''))
            .toString();
    final threadReplies = block['threadReplies'] is List
        ? block['threadReplies'] as List
        : const [];
    final likes = (block['likes'] ?? '1.2K').toString();
    final retweets = (block['retweets'] ?? '340').toString();

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PopPanel(
        padding: const EdgeInsets.all(14),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(3, 3),
        backgroundColor: tokens.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTopNotifBanner(block),
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: tokens.accent.withValues(alpha: 0.2),
                  child: Text(
                    sender.isNotEmpty ? sender[0].toUpperCase() : 'A',
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w800,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              sender,
                              style: TextStyle(
                                fontFamily: tokens.displayFamily,
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                                color: tokens.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.verified_rounded,
                            size: 14,
                            color: tokens.accent,
                          ),
                        ],
                      ),
                      Text(
                        '@$handle',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const IosRealAppIcon(appKey: 'x', size: 26),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              text,
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: tokens.textPrimary,
              ),
            ),
            if (qrtText.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: tokens.surfaceSecondary,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tokens.border, width: 1.2),
                ),
                child: Text(
                  qrtText,
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.textSecondary,
                    height: 1.35,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  Icons.repeat_rounded,
                  size: 15,
                  color: tokens.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  retweets,
                  style: TextStyle(fontSize: 11, color: tokens.textSecondary),
                ),
                const SizedBox(width: 16),
                Icon(
                  Icons.favorite_border_rounded,
                  size: 15,
                  color: tokens.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  likes,
                  style: TextStyle(fontSize: 11, color: tokens.textSecondary),
                ),
              ],
            ),
            if (threadReplies.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 8),
              for (final rep in threadReplies)
                if (rep is Map)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${rep['authorName'] ?? 'Netizen'} (@${rep['handle'] ?? 'user'}): ${rep['text'] ?? ''}',
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.textPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNarasiBlock(Map<String, dynamic> block) {
    final banner = (block['banner'] ?? '').toString();
    final text = (block['text'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: PopPanel(
        padding: const EdgeInsets.all(16),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(2, 2),
        backgroundColor: tokens.surfaceSecondary,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (banner.isNotEmpty) ...[
              PopTag(
                label: banner.toUpperCase(),
                icon: Icons.place_outlined,
                isAccent: true,
                fontSize: 9.5,
              ),
              const SizedBox(height: 8),
            ],
            Text(
              text,
              style: TextStyle(
                fontSize: 14,
                height: 1.65,
                color: tokens.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageBlock(Map<String, dynamic> block) {
    final rawUrl = (block['image_url'] ?? block['url'] ?? '').toString();
    final url = ApiService.getImageUrl(rawUrl);
    final caption = (block['caption'] ?? block['text'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PopPanel(
        padding: const EdgeInsets.all(8),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(3, 3),
        backgroundColor: tokens.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (url.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(tokens.cardRadius - 2),
                child: CachedNetworkImage(
                  imageUrl: url,
                  memCacheWidth: 800,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  errorWidget: (_, _, _) => Container(
                    height: 160,
                    color: tokens.surfaceSecondary,
                    child: const Center(
                      child: Icon(Icons.broken_image_outlined, size: 36),
                    ),
                  ),
                ),
              ),
            if (caption.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                caption,
                style: TextStyle(fontSize: 12, color: tokens.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// AU MODERN INTERACTIVE PHONE PLAYER (iOS 26 LIQUID GLASS ENGINE)
// ═══════════════════════════════════════════════════════════════════════════

class ModernPhonePlayer extends StatefulWidget {
  final int seriesId;
  final int? episodeId;
  final Map<String, dynamic> phoneConfig;
  final Map<String, dynamic> auScript;
  final List<dynamic> characters;
  final bool isTestRig;
  final bool fullScreen;
  final String? localPasscodeForTestRig;
  final int? initialCheckpointIdx;
  final int? initialSceneIdx;
  final ValueChanged<int>? onCheckpointChanged;
  final VoidCallback? onEpisodeFinished;
  final VoidCallback? onBack;
  final VoidCallback? onReport;
  final bool legacyPasscodeRequired;
  final bool modernPasscodeRequired;
  final String? episodeTitle;
  final ValueChanged<Map<String, dynamic>>? onReaderDocumentLoaded;

  const ModernPhonePlayer({
    super.key,
    required this.seriesId,
    this.episodeId,
    required this.phoneConfig,
    required this.auScript,
    this.characters = const [],
    this.isTestRig = false,
    this.fullScreen = false,
    this.localPasscodeForTestRig,
    this.initialCheckpointIdx,
    this.initialSceneIdx,
    this.onCheckpointChanged,
    this.onEpisodeFinished,
    this.onBack,
    this.onReport,
    this.legacyPasscodeRequired = false,
    this.modernPasscodeRequired = false,
    this.episodeTitle,
    this.onReaderDocumentLoaded,
  });

  @override
  State<ModernPhonePlayer> createState() => _ModernPhonePlayerState();
}

class _ModernPhonePlayerState extends State<ModernPhonePlayer> {
  ModernPhoneState _state = const LockscreenPhoneState();
  String _enteredPin = '';
  String? _pinError;
  bool _verifyingPin = false;
  bool _fastForward = false;
  bool _pinUnlocked = false;
  bool _phoneDark = true;
  double _glassIntensity = 0.65;
  bool _flashlightOn = false;
  bool _showNotificationCenter = false;

  int _activeCheckpointIdx = 0;
  int _revealedMessagesCount = 1;
  final Set<int> _likedInstaPosts = {};
  final Set<int> _likedXPosts = {};
  final Set<String> _unlockedNoteIds = {};
  final Map<String, String> _selectedChoices = {};
  String _dialedDigits = '';
  String _readerName = 'Kamu';
  String get secondaryChatApp =>
      (widget.phoneConfig['secondary_chat_app'] ?? '').toString();
  bool get _allowReaderName =>
      widget.phoneConfig['allow_reader_name'] == true ||
      widget.phoneConfig['allow_reader_name'] == 'true';

  String _interpolate(String raw) {
    if (raw.isEmpty) return raw;
    final name = _readerName.trim().isEmpty ? 'Kamu' : _readerName.trim();
    return raw.replaceAll('{{reader_name}}', name).replaceAll('{{name}}', name);
  }

  void _showReaderNameDialog() {
    final ctrl = TextEditingController(text: _readerName);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E24),
        title: const Text(
          'Nama Karakter Kamu',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Cerita ini mendukung nama kustom pembaca. Pesan dan adegan cerita akan memanggil nama pilihanmu!',
              style: TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFF2A2A34),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                labelText: 'Nama Panggilan Kamu',
                labelStyle: const TextStyle(color: Color(0xFF60A5FA)),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFF3F3F4E)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFF3F3F4E)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: Color(0xFF60A5FA),
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal', style: TextStyle(color: Colors.white60)),
          ),
          FilledButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                setState(() => _readerName = ctrl.text.trim());
              }
              Navigator.pop(ctx);
            },
            child: const Text('Terapkan'),
          ),
        ],
      ),
    );
  }

  String get _storageKey =>
      'au_modern_state_${widget.seriesId}_${widget.episodeId ?? 0}';

  bool get _usesCanonicalPlayer =>
      !widget.legacyPasscodeRequired && (widget.modernPasscodeRequired ||
      widget.phoneConfig['format_version'] == 2 ||
      (widget.phoneConfig['has_passcode'] == true && widget.auScript.isEmpty) ||
      parseJsonMap(widget.auScript['flow'])['scenes'] is List);

  @override
  void didUpdateWidget(covariant ModernPhonePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.legacyPasscodeRequired && oldWidget.auScript != widget.auScript) {
      _initFlowRuntime();
    }
  }

  @override
  void initState() {
    super.initState();
    _initFlowRuntime();
    if (_usesCanonicalPlayer) {
      return;
    }
    _phoneDark =
        (widget.phoneConfig['appearance'] ?? 'dark').toString() != 'light';
    if (widget.initialCheckpointIdx != null) {
      _activeCheckpointIdx = widget.initialCheckpointIdx!;
    }
    if (widget.initialSceneIdx != null) {
      _revealedMessagesCount = widget.initialSceneIdx! + 1;
      _state = const MessagesAppPhoneState();
    }
    if (!widget.isTestRig && !widget.legacyPasscodeRequired) {
      _restoreSavedState();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final auth = context.read<AuthProvider>();
        final defaultName =
            (auth.user?['username'] ?? auth.user?['name'] ?? 'Kamu').toString();
        if (defaultName.isNotEmpty) {
          setState(() => _readerName = defaultName);
        }
      } catch (_) {}
    });
  }

  Future<void> _restoreSavedState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      Map<dynamic, dynamic>? saved;
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) saved = decoded;
      }

      // Perangkat ini belum punya state, jadi coba ambil dari server. Ini yang
      // membuat pembaca bisa mulai di web lalu melanjutkan di aplikasi.
      if (saved == null) {
        final remote = await _fetchServerAuState();
        if (remote != null) {
          saved = {
            'checkpoint_idx': remote['checkpoint_idx'],
            'revealed_messages': remote['revealed_messages'],
            'pin_unlocked': remote['pin_unlocked'],
            'screen': remote['phone_screen'] ?? remote['active_app'],
            'unlocked_notes': remote['unlocked_notes'],
          };
        }
      }

      if (saved == null) return;
      if (!mounted) return;
      setState(() {
        // Nilai dari JSON bisa int atau num tergantung sumbernya (lokal atau
        // server), jadi keduanya diterima.
        final cpRaw = saved!['checkpoint_idx'];
        _activeCheckpointIdx = cpRaw is num
            ? cpRaw.toInt().clamp(0, (_checkpoints.length - 1).clamp(0, 9999))
            : 0;
        final msgRaw = saved['revealed_messages'];
        _revealedMessagesCount = msgRaw is num
            ? msgRaw.toInt().clamp(1, 9999)
            : 1;
        _pinUnlocked = saved['pin_unlocked'] == true;
        if (saved['phone_dark'] is bool) {
          _phoneDark = saved['phone_dark'] as bool;
        }
        if (saved['unlocked_notes'] is List) {
          _unlockedNoteIds
            ..clear()
            ..addAll(
              (saved['unlocked_notes'] as List).map((e) => e.toString()),
            );
        }
        if (saved['liked_insta'] is List) {
          _likedInstaPosts
            ..clear()
            ..addAll((saved['liked_insta'] as List).whereType<int>());
        }
        if (saved['liked_x'] is List) {
          _likedXPosts
            ..clear()
            ..addAll((saved['liked_x'] as List).whereType<int>());
        }
        if (saved['choices'] is Map) {
          _selectedChoices.clear();
          (saved['choices'] as Map).forEach((k, v) {
            _selectedChoices[k.toString()] = v.toString();
          });
        }
        final screenId = (saved['screen'] ?? '').toString();
        _state = _stateFromId(screenId);
      });
    } catch (_) {}
  }

  ModernPhoneState _stateFromId(String id) {
    switch (id) {
      case 'homescreen':
        return const HomescreenPhoneState();
      case 'messages':
        return const MessagesAppPhoneState();
      case 'instagram':
        return const InstagramAppPhoneState();
      case 'x':
        return const XAppPhoneState();
      case 'notes':
        return const NotesAppPhoneState();
      case 'photos':
        return const PhotosAppPhoneState();
      case 'safari':
        return const SafariCheckpointPhoneState();
      case 'phone':
        return const PhoneDialerAppState();
      case 'weather':
        return const WeatherAppPhoneState();
      case 'calendar':
        return const CalendarAppPhoneState();
      case 'music':
        return const MusicAppPhoneState();
      case 'settings':
        return const SettingsAppPhoneState();
      case 'passcode':
        return _pinUnlocked
            ? const HomescreenPhoneState()
            : const PasscodePhoneState();
      default:
        return _pinUnlocked
            ? const HomescreenPhoneState()
            : const LockscreenPhoneState();
    }
  }

  Future<void> _saveState() async {
    if (widget.isTestRig) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = {
        'checkpoint_idx': _activeCheckpointIdx,
        'revealed_messages': _revealedMessagesCount,
        'pin_unlocked': _pinUnlocked,
        'phone_dark': _phoneDark,
        'screen': _state.id,
        'unlocked_notes': _unlockedNoteIds.toList(),
        'liked_insta': _likedInstaPosts.toList(),
        'liked_x': _likedXPosts.toList(),
        'choices': _selectedChoices,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      };
      await prefs.setString(_storageKey, jsonEncode(payload));
    } catch (_) {}
    _pushModernStateToServer();
  }

  /// Mengambil posisi baca AU Modern yang tersimpan di server. Mengembalikan
  /// null bila belum ada, supaya pemanggil memakai state lokalnya.
  Future<Map<String, dynamic>?> _fetchServerAuState() async {
    try {
      if (widget.isTestRig || !mounted) return null;
      if (!context.read<AuthProvider>().isLoggedIn) return null;
      final res = await ApiService.get(
        ApiEndpoints.modernProgressById(widget.seriesId, widget.episodeId ?? 0),
      );
      if (!res.success) return null;
      final data = res.data;
      if (data is! Map) return null;
      final state = data['au_state'];
      return state is Map ? Map<String, dynamic>.from(state) : null;
    } catch (_) {
      return null;
    }
  }

  /// Mengirim posisi baca AU Modern ke server supaya pembaca yang berpindah
  /// perangkat melanjutkan dari titik yang sama.
  ///
  /// Tidak ditunggu dan galatnya ditelan: state lokal sudah tersimpan lebih
  /// dulu, jadi jaringan bermasalah tidak boleh mengganggu pengalaman membaca.
  Future<void> _pushModernStateToServer() async {
    try {
      if (widget.isTestRig) return;
      if (!mounted) return;
      if (!context.read<AuthProvider>().isLoggedIn) return;
      await ApiService.put(
        ApiEndpoints.modernProgressById(widget.seriesId, widget.episodeId ?? 0),
        body: {
          'mode': 'modern',
          'checkpoint_idx': _activeCheckpointIdx,
          'revealed_messages': _revealedMessagesCount,
          'pin_unlocked': _pinUnlocked,
          'active_app': _state.id,
          'phone_screen': _state.id,
          'unlocked_notes': _unlockedNoteIds.toList(),
        },
      );
    } catch (_) {}
  }

  Future<void> _promptRestartStory() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Ulangi dari Awal?',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 17,
          ),
        ),
        content: const Text(
          'Progres bacaanmu di ponsel ini akan direset dan kembali ke layar kunci awal.',
          style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Batal',
              style: TextStyle(color: Color(0xFF0A84FF)),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFF453A),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ulangi'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _activeCheckpointIdx = 0;
      _revealedMessagesCount = 1;
      _pinUnlocked = false;
      _enteredPin = '';
      _pinError = null;
      _unlockedNoteIds.clear();
      _likedInstaPosts.clear();
      _likedXPosts.clear();
      _selectedChoices.clear();
      _state = const LockscreenPhoneState();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Cerita diulang dari awal.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _setPhoneState(ModernPhoneState next) {
    setState(() => _state = next);
    unawaited(_saveState());
  }

  bool _isAppVisible(String key) {
    final raw = widget.phoneConfig['app_status'];
    if (raw is Map && raw[key] != null) {
      return raw[key].toString().toLowerCase() != 'hidden';
    }
    return true;
  }

  String get _chatAppTheme =>
      (widget.phoneConfig['chat_app'] ?? 'imessage').toString().toLowerCase();

  String get _ownerName {
    final device = widget.phoneConfig['device'];
    final candidates = [
      widget.phoneConfig['phone_owner'],
      widget.phoneConfig['owner_name'],
      if (device is Map) device['owner'],
    ];
    for (final raw in candidates) {
      final s = raw?.toString().trim() ?? '';
      if (s.isNotEmpty) return s;
    }
    return 'Minji';
  }

  String _resolveCharacterName(String rawSender) {
    final trimmed = rawSender.trim();
    if (trimmed.isEmpty) return rawSender;
    if (trimmed.toLowerCase() == 'phone_owner') return _ownerName;
    final key = trimmed.toLowerCase().replaceFirst(RegExp(r'^@'), '');
    for (final raw in widget.characters) {
      if (raw is Map) {
        final id = (raw['id'] ?? '').toString().trim().toLowerCase();
        final name = (raw['name'] ?? '').toString().trim();
        final handle = (raw['handle'] ?? '')
            .toString()
            .trim()
            .toLowerCase()
            .replaceFirst(RegExp(r'^@'), '');
        if (key == id ||
            key == name.toLowerCase() ||
            (handle.isNotEmpty && key == handle)) {
          if (name.isNotEmpty) return name;
        }
      }
    }
    return trimmed;
  }

  String get _citySetting =>
      (widget.phoneConfig['city'] ?? 'Yogyakarta').toString();

  BoxDecoration _phoneWallpaperDecoration(List<Color> fallbackColors) {
    final rawUrl = (widget.phoneConfig['wallpaper_url'] ?? '')
        .toString()
        .trim();
    final url = ApiService.getImageUrl(rawUrl);
    if (url.isNotEmpty) {
      return BoxDecoration(
        color: fallbackColors.first,
        image: DecorationImage(
          image: CachedNetworkImageProvider(url),
          fit: BoxFit.cover,
          colorFilter: ColorFilter.mode(
            Colors.black.withValues(alpha: 0.32),
            BlendMode.darken,
          ),
        ),
      );
    }
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: _phoneDark
            ? const [Color(0xFF0F172A), Color(0xFF1E1B4B), Color(0xFF311042)]
            : const [Color(0xFF38BDF8), Color(0xFF818CF8), Color(0xFFC084FC)],
      ),
    );
  }

  List<Map<String, dynamic>> get _checkpoints {
    final raw = widget.auScript['checkpoints'];
    if (raw is List && raw.isNotEmpty) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    final flatScenes = widget.auScript['scenes'];
    if (flatScenes is List) {
      return [
        {'id': 1, 'title': 'Checkpoint 1', 'scenes': flatScenes},
      ];
    }
    return [
      {'id': 1, 'title': 'Checkpoint 1', 'scenes': <dynamic>[]},
    ];
  }

  List<Map<String, dynamic>> get _activeScenes {
    // Mode flow: adegan aktif berasal dari runtime, dan dikembalikan sebagai
    // satu-elemen list supaya jalur render yang sudah ada tetap dipakai tanpa
    // perubahan. Mode checkpoint lama tidak terpengaruh.
    if (_flowRuntime != null && !_flowRuntime!.usesLegacyCheckpoints) {
      final current = _flowRuntime!.current;
      return current.isEmpty ? <Map<String, dynamic>>[] : [current];
    }
    final cps = _checkpoints;
    final idx = _activeCheckpointIdx.clamp(0, cps.length - 1);
    final raw = cps[idx]['scenes'];
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return [];
  }

  /// Runtime alur, null bila naskah tidak memakai flow. Dibuat sekali saat
  /// init supaya poin dan posisi tidak hilang setiap rebuild.
  FlowRuntime? _flowRuntime;

  /// True bila naskah memakai flow bercabang, bukan checkpoint linear.
  bool get _usesFlow =>
      _flowRuntime != null && !_flowRuntime!.usesLegacyCheckpoints;

  /// Inisialisasi runtime alur dari naskah. Dipanggil sekali.
  void _initFlowRuntime() {
    _flowRuntime = FlowRuntime.fromJson(widget.auScript);
  }

  /// Memilih cabang pada adegan flow, lalu menampilkan balasan yang ditulis
  /// penulis untuk pilihan itu.
  void _chooseFlow(int index) {
    final rt = _flowRuntime;
    if (rt == null) return;
    final responses = rt.responsesFor(index);
    rt.choose(index);
    setState(() {
      _flowResponses
        ..clear()
        ..addAll(responses);
      _revealedMessagesCount = 1;
      final next = rt.current;
      final type = (next['type'] ?? '').toString().toLowerCase();
      if (type == 'ending') {
        _state = EndingBlackoutPhoneState(
          text: (next['text'] ?? 'Episode Selesai.').toString(),
        );
      } else if (type == 'call') {
        _state = IncomingCallPhoneState(callScene: next);
      }
    });
    unawaited(_saveState());
  }

  /// Balasan penulis untuk pilihan yang baru diambil. Dikosongkan saat
  /// adegan berpindah supaya tidak menumpuk.
  final List<Map<String, dynamic>> _flowResponses = [];

  bool get _hasPasscode {
    if (widget.legacyPasscodeRequired) return true;
    if (widget.isTestRig && (widget.localPasscodeForTestRig ?? '').isNotEmpty) {
      return true;
    }
    if (widget.phoneConfig['has_passcode'] == true) return true;
    final rawPin = (widget.phoneConfig['passcode'] ?? '').toString().trim();
    return rawPin.isNotEmpty;
  }

  int get _passcodeLength {
    if (widget.isTestRig && (widget.localPasscodeForTestRig ?? '').isNotEmpty) {
      return widget.localPasscodeForTestRig!.trim().length;
    }
    final len = widget.phoneConfig['passcode_length'];
    if (len is int && len > 0) return len;
    final rawPin = (widget.phoneConfig['passcode'] ?? '').toString().trim();
    return rawPin.isNotEmpty ? rawPin.length : 4;
  }

  String get _storyClock =>
      (widget.phoneConfig['story_clock'] ?? '23:15').toString();

  String get _storyDate =>
      (widget.phoneConfig['story_date'] ?? 'Sabtu, 4 November').toString();

  String get _passcodeClue =>
      (widget.phoneConfig['passcode_clue'] ?? 'Cek petunjuk tanggal di cerita')
          .toString();

  Future<void> _onDigitTap(String digit) async {
    if (_verifyingPin) return;
    final targetLen = _passcodeLength.clamp(4, 8);
    if (_enteredPin.length >= targetLen) return;

    setState(() {
      _enteredPin += digit;
      _pinError = null;
    });

    if (_enteredPin.length == targetLen) {
      await _verifyPin(_enteredPin);
    }
  }

  Future<void> _verifyPin(String pin) async {
    final localExpected =
        (widget.localPasscodeForTestRig ?? widget.phoneConfig['passcode'] ?? '')
            .toString()
            .trim();
    if (widget.isTestRig) {
      if (localExpected.isEmpty || pin == localExpected) {
        setState(() {
          _enteredPin = '';
          _pinUnlocked = true;
          _state = const HomescreenPhoneState();
        });
        unawaited(_saveState());
        return;
      } else if (widget.isTestRig) {
        setState(() {
          _enteredPin = '';
          _pinError = 'Kode PIN salah. Petunjuk: $_passcodeClue';
        });
        return;
      }
    }

    setState(() => _verifyingPin = true);
    try {
      final res = await ApiService.post(
        ApiEndpoints.verifyPasscode(widget.seriesId),
        body: {'passcode': pin, 'episode_id': widget.episodeId},
      );
      final valid = res.success &&
          res.payload is Map &&
          res.payload['valid'] == true &&
          (!widget.legacyPasscodeRequired || res.payload.containsKey('au_script'));
      if (valid) {
        if (!mounted) return;
        final document = parseJsonMap(res.payload['reader_document']);
        if (widget.legacyPasscodeRequired && res.payload.containsKey('au_script')) {
          widget.onReaderDocumentLoaded?.call({
            'phone': parseJsonMap(res.payload['phone_config']),
            'script': parseJsonMap(res.payload['au_script']),
            'characters': res.payload['characters'],
          });
        }
        if (document.isNotEmpty) {
          widget.onReaderDocumentLoaded?.call(document);
        }
        setState(() {
          _enteredPin = '';
          _pinUnlocked = true;
          _state = const HomescreenPhoneState();
        });
        unawaited(_saveState());
      } else {
        if (!mounted) return;
        setState(() {
          _enteredPin = '';
          _pinError = res.statusCode == 429
              ? 'Terlalu banyak percobaan. Coba lagi sebentar.'
              : 'PIN tidak cocok. Petunjuk: $_passcodeClue';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _enteredPin = '';
        _pinError = 'Gagal memverifikasi PIN. Coba lagi.';
      });
    } finally {
      if (mounted) setState(() => _verifyingPin = false);
    }
  }

  void _advanceSceneInMessages() {
    // Mode flow: maju lewat runtime, mengikuti field next. Adegan ending
    // menutup cerita. Jalur checkpoint di bawah tidak tersentuh.
    if (_usesFlow) {
      final rt = _flowRuntime!;
      if (rt.isFinished) {
        setState(
          () => _state = const EndingBlackoutPhoneState(
            text: 'Layar ponsel meredup. Episode selesai.',
          ),
        );
        return;
      }
      rt.advance();
      setState(() {
        _flowResponses.clear();
        _revealedMessagesCount = 1;
        final next = rt.current;
        final type = (next['type'] ?? '').toString().toLowerCase();
        if (type == 'ending') {
          _state = EndingBlackoutPhoneState(
            text: (next['text'] ?? 'Episode Selesai.').toString(),
          );
        } else if (type == 'call') {
          _state = IncomingCallPhoneState(callScene: next);
        }
      });
      unawaited(_saveState());
      return;
    }

    final scenes = _activeScenes;
    if (_revealedMessagesCount < scenes.length) {
      final nextScene = scenes[_revealedMessagesCount];
      final type = (nextScene['type'] ?? 'chat').toString().toLowerCase();
      setState(() {
        _revealedMessagesCount++;
        if (type == 'note_unlock') {
          final noteId = (nextScene['note_id'] ?? '1').toString();
          _unlockedNoteIds.add(noteId);
        } else if (type == 'call') {
          _state = IncomingCallPhoneState(callScene: nextScene);
        } else if (type == 'ending') {
          _state = EndingBlackoutPhoneState(
            text: (nextScene['text'] ?? 'Episode Selesai.').toString(),
          );
        }
      });
      unawaited(_saveState());
    } else if (_activeCheckpointIdx + 1 < _checkpoints.length) {
      final nextCp = _activeCheckpointIdx + 1;
      setState(() {
        _activeCheckpointIdx = nextCp;
        _revealedMessagesCount = _fastForward ? _activeScenes.length : 1;
      });
      widget.onCheckpointChanged?.call(nextCp);
      unawaited(_saveState());
    } else {
      setState(() {
        _state = const EndingBlackoutPhoneState(
          text: 'Layar ponsel meredup. Episode selesai.',
        );
      });
      unawaited(_saveState());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_usesCanonicalPlayer) {
      return ModernCanonicalPhonePlayer(
        seriesId: widget.seriesId,
        episodeId: widget.episodeId,
        phone: widget.phoneConfig,
        script: widget.auScript,
        characters: widget.characters,
        isTestRig: widget.isTestRig,
        fullScreen: widget.fullScreen,
        episodeTitle: widget.episodeTitle,
        onBack: widget.onBack,
        onReport: widget.onReport,
        onReaderDocumentLoaded: widget.onReaderDocumentLoaded,
      );
    }

    final tokens = AppTheme.tokensOf(context);
    final screenBody = Stack(
      children: [
        Column(
          children: [
            _buildPhoneStatusBar(),
            Expanded(child: _buildActiveStateScreen(tokens)),
            _buildHomeIndicatorBar(),
          ],
        ),
        if (widget.onReport != null)
          Positioned(
            right: 4,
            bottom: 4,
            child: IconButton.filledTonal(
              tooltip: 'Laporkan episode',
              onPressed: widget.onReport,
              icon: const Icon(Icons.flag_outlined),
            ),
          ),
        if (_showNotificationCenter) _buildNotificationCenterOverlay(tokens),
      ],
    );

    if (widget.fullScreen) {
      return Container(
        color: Colors.black,
        width: double.infinity,
        height: double.infinity,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _buildReaderToolbar(tokens),
              Expanded(child: screenBody),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        if (widget.isTestRig) _buildTestRigBar(tokens),
        _buildReaderToolbar(tokens),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 393, maxHeight: 820),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E1015),
                  borderRadius: BorderRadius.circular(46),
                  border: Border.all(color: const Color(0xFF3A3F4B), width: 5),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black54,
                      blurRadius: 24,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(41),
                  child: screenBody,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTestRigBar(AppThemeTokens tokens) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.surface,
        border: Border(bottom: BorderSide(color: tokens.border, width: 1.5)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          PopTag(
            label: 'LIVE PREVIEW iOS 26',
            icon: Icons.phone_iphone_rounded,
            isAccent: true,
            fontSize: 9.5,
          ),
          GestureDetector(
            onTap: () => _setPhoneState(const HomescreenPhoneState()),
            child: PopTag(
              label: 'Bypass PIN',
              icon: Icons.lock_open_rounded,
              isAccent: false,
              fontSize: 9.5,
            ),
          ),
          GestureDetector(
            onTap: () {
              setState(() {
                _fastForward = !_fastForward;
                if (_fastForward) {
                  _revealedMessagesCount = _activeScenes.length;
                }
              });
            },
            child: PopTag(
              label: _fastForward ? 'Auto-Ketik: Cepat' : 'Percepat Ketik',
              icon: Icons.fast_forward_rounded,
              isAccent: _fastForward,
              fontSize: 9.5,
            ),
          ),
          GestureDetector(
            onTap: _promptRestartStory,
            child: PopTag(
              label: 'Reset State',
              icon: Icons.restart_alt_rounded,
              isAccent: false,
              fontSize: 9.5,
            ),
          ),
        ],
      ),
    );
  }

  // ─── SEPARATE READER TOOLBAR (OUTSIDE PHONE VIEWPORT) ───
  Widget _buildReaderToolbar(AppThemeTokens tokens) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 393),
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF16181F),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 320;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (widget.onBack != null)
                InkWell(
                  borderRadius: BorderRadius.circular(99),
                  onTap: () async {
                    await _saveState();
                    widget.onBack?.call();
                  },
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isNarrow ? 6 : 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.chevron_left_rounded,
                          color: Colors.white70,
                          size: 16,
                        ),
                        SizedBox(width: isNarrow ? 2 : 3),
                        Text(
                          'Keluar',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: isNarrow ? 10 : 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: tokens.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.smartphone_rounded,
                      color: tokens.accent,
                      size: 12,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Simulasi HP',
                      style: TextStyle(
                        color: tokens.accent,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: _promptRestartStory,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.restart_alt_rounded,
                        color: Colors.white70,
                        size: 14,
                      ),
                      if (!isNarrow) ...[
                        const SizedBox(width: 4),
                        const Text(
                          'Reset',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ─── DYNAMIC ISLAND & STATUS BAR (CLEAN iOS 26 NATIVE) ───
  Widget _buildPhoneStatusBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: Colors.black,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Native iOS Clock
          Text(
            _storyClock,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(width: 6),
          // Center: Dynamic Island (Tap to toggle Notification Center)
          Expanded(
            child: Center(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(
                    () => _showNotificationCenter = !_showNotificationCenter,
                  );
                },
                child: Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  constraints: const BoxConstraints(maxWidth: 120),
                  decoration: BoxDecoration(
                    color: const Color(0xFF12141A),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.15),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFF30D158),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'iPhone $_ownerName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          // Right: Signal, 5G, and Native Battery
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.signal_cellular_alt_rounded,
                color: Colors.white,
                size: 13,
              ),
              SizedBox(width: 2),
              Text(
                '5G',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
              SizedBox(width: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '81%',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(width: 2),
                  Icon(
                    CupertinoIcons.battery_75_percent,
                    color: Colors.white,
                    size: 16,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── iOS 26 SLIDE-DOWN NOTIFICATION CENTER OVERLAY ───
  Widget _buildNotificationCenterOverlay(AppThemeTokens tokens) {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.88),
        child: SafeArea(
          child: Column(
            children: [
              // Pull bar / handle
              GestureDetector(
                onTap: () => setState(() => _showNotificationCenter = false),
                child: Container(
                  margin: const EdgeInsets.only(top: 8, bottom: 12),
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.white38,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              // Big Clock & Date
              Text(
                _storyDate,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _storyClock,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 52,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(height: 18),
              // Notification Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Pusat Notifikasi',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    GestureDetector(
                      onTap: () =>
                          setState(() => _showNotificationCenter = false),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Colors.white70,
                        size: 18,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // Notification Card
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  children: [
                    GestureDetector(
                      onTap: () {
                        setState(() => _showNotificationCenter = false);
                        _setPhoneState(const MessagesAppPhoneState());
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E212B).withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Row(
                          children: [
                            const AppIcon(
                              appKey: 'whatsapp',
                              size: 36,
                              hasShadow: false,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        _ownerName.isNotEmpty
                                            ? _ownerName
                                            : 'WhatsApp',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const Text(
                                        'now',
                                        style: TextStyle(
                                          color: Colors.white54,
                                          fontSize: 10,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  const Text(
                                    'Pesan baru masuk. Ketuk untuk membuka percakapan.',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Bottom Quick Action Buttons
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: Color(0xFF2C2F38),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.flashlight_on_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const Text(
                      'Ketuk untuk menutup',
                      style: TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: Color(0xFF2C2F38),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        CupertinoIcons.camera_fill,
                        color: Colors.white,
                        size: 19,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHomeIndicatorBar() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_state is! LockscreenPhoneState && _state is! PasscodePhoneState) {
          _setPhoneState(const HomescreenPhoneState());
        }
      },
      child: Container(
        padding: const EdgeInsets.only(top: 4, bottom: 6),
        width: double.infinity,
        decoration: const BoxDecoration(
          color: Color(0xFF07080B),
          border: Border(top: BorderSide(color: Color(0xFF27272A), width: 1)),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Altverse · Cerita Fiksi',
              style: TextStyle(
                fontSize: 8.5,
                height: 1.0,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.3,
                color: Colors.white.withValues(alpha: 0.38),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: 135,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(99),
                boxShadow: [
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.6),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveStateScreen(AppThemeTokens tokens) {
    return switch (_state) {
      LockscreenPhoneState() => _buildLockscreen(),
      PasscodePhoneState() => _buildPasscodeScreen(),
      HomescreenPhoneState() => _buildHomescreen(tokens),
      MessagesAppPhoneState() => _buildMessagesApp(tokens),
      InstagramAppPhoneState() => _buildInstagramApp(tokens),
      XAppPhoneState() => _buildXApp(tokens),
      NotesAppPhoneState() => _buildNotesApp(tokens),
      PhotosAppPhoneState() => _buildPhotosApp(tokens),
      SafariCheckpointPhoneState() => _buildSafariApp(tokens),
      PhoneDialerAppState() => _buildPhoneDialerApp(tokens),
      WeatherAppPhoneState() => _buildWeatherApp(),
      CalendarAppPhoneState() => _buildCalendarApp(),
      MusicAppPhoneState() => _buildMusicApp(),
      SettingsAppPhoneState() => _buildSettingsApp(),
      IncomingCallPhoneState(callScene: final sc, accepted: final acc) =>
        _buildIncomingCallOverlay(sc, acc),
      EndingBlackoutPhoneState(text: final txt) => _buildEndingBlackout(txt),
    };
  }

  // ─── 1. iOS 26 LIQUID GLASS LOCKSCREEN ───
  Widget _buildLockscreen() {
    final scenes = _activeScenes;
    final firstScene = scenes.isNotEmpty ? scenes.first : <String, dynamic>{};
    final firstSender = _resolveCharacterName(
      (firstScene['sender'] ?? 'Pesan Baru').toString(),
    );
    final firstPreview = scenes.isNotEmpty
        ? _interpolate((firstScene['text'] ?? 'Pesan baru masuk...').toString())
        : 'Ketuk layar untuk membuka ponsel $_ownerName';

    return GestureDetector(
      onTap: () {
        _setPhoneState(
          (_hasPasscode && !_pinUnlocked)
              ? const PasscodePhoneState()
              : const HomescreenPhoneState(),
        );
      },
      child: Container(
        width: double.infinity,
        decoration: _phoneWallpaperDecoration(const [
          Color(0xFF0F172A),
          Color(0xFF1E1B4B),
        ]),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _pinUnlocked
                      ? Icons.lock_open_rounded
                      : Icons.lock_outline_rounded,
                  color: Colors.white70,
                  size: 16,
                ),
                const SizedBox(width: 6),
                // Tanggal cerita diisi penulis, jadi panjangnya bebas. Dibatasi
                // supaya tanggal panjang tidak melewati lebar ponsel.
                Flexible(
                  child: Text(
                    _storyDate,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      shadows: [Shadow(color: Colors.black45, blurRadius: 8)],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              _storyClock,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 74,
                fontWeight: FontWeight.w800,
                letterSpacing: -2.5,
                height: 1.05,
                shadows: [Shadow(color: Colors.black38, blurRadius: 18)],
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: Colors.white12),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.language, color: Colors.white, size: 12),
                  SizedBox(width: 4),
                  Text(
                    'English',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Notification Stack (Liquid Glass)
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Row(
                    children: [
                      IosRealAppIcon(appKey: _chatAppTheme, size: 42),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                // Nama pengirim datang dari data penulis, jadi
                                // panjangnya tidak terbatas. Tanpa Expanded,
                                // nama panjang mendorong baris melewati lebar
                                // kartu dan memicu overflow.
                                Expanded(
                                  child: Text(
                                    firstSender,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'sekarang',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              firstPreview,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Spacer(),
            // Bottom iOS Lockscreen Quick Actions (Flashlight & Camera)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  onTap: () => setState(() => _flashlightOn = !_flashlightOn),
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _flashlightOn
                          ? Colors.white
                          : Colors.black.withValues(alpha: 0.38),
                      border: Border.all(color: Colors.white30),
                    ),
                    child: Icon(
                      Icons.flashlight_on_rounded,
                      color: _flashlightOn ? Colors.black : Colors.white,
                      size: 20,
                    ),
                  ),
                ),
                // Pil petunjuk ada di antara dua tombol 46 piksel. Diberi Expanded
                // dengan jarak tetap supaya teksnya boleh menyusut, bukan
                // mendorong baris keluar dari lebar ponsel.
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.36),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      (_hasPasscode && !_pinUnlocked)
                          ? 'Ketuk untuk buka dengan PIN'
                          : 'Ketuk untuk membuka iPhone',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => _setPhoneState(const PhotosAppPhoneState()),
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black.withValues(alpha: 0.38),
                      border: Border.all(color: Colors.white30),
                    ),
                    child: const Icon(
                      Icons.camera_alt_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ─── 2. iOS 26 PASSCODE KEYPAD ───
  Widget _buildPasscodeScreen() {
    final len = _passcodeLength.clamp(4, 8);
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: _phoneWallpaperDecoration(const [
        Color(0xFF0F172A),
        Color(0xFF1E1B4B),
      ]),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
          color: Colors.black.withValues(alpha: 0.55),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.lock_outline_rounded,
                  color: Colors.white,
                  size: 22,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Masukkan Kode Sandi',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    'Petunjuk: $_passcodeClue',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(len, (i) {
                    final filled = i < _enteredPin.length;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 13,
                      height: 13,
                      margin: const EdgeInsets.symmetric(horizontal: 7),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: filled ? Colors.white : Colors.transparent,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                    );
                  }),
                ),
                if (_pinError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _pinError!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFFF453A),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Wrap(
                  spacing: 20,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final d in [
                      '1',
                      '2',
                      '3',
                      '4',
                      '5',
                      '6',
                      '7',
                      '8',
                      '9',
                    ])
                      _buildPinKey(d),
                    _buildPinKey(
                      'Batal',
                      isAction: true,
                      onTap: () => setState(() {
                        _enteredPin = '';
                        _state = const LockscreenPhoneState();
                      }),
                    ),
                    _buildPinKey('0'),
                    _buildPinKey(
                      'Hapus',
                      isAction: true,
                      onTap: () {
                        if (_enteredPin.isNotEmpty) {
                          setState(
                            () => _enteredPin = _enteredPin.substring(
                              0,
                              _enteredPin.length - 1,
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPinKey(
    String label, {
    bool isAction = false,
    VoidCallback? onTap,
  }) {
    const subLabels = {
      '2': 'ABC',
      '3': 'DEF',
      '4': 'GHI',
      '5': 'JKL',
      '6': 'MNO',
      '7': 'PQRS',
      '8': 'TUV',
      '9': 'WXYZ',
    };
    return GestureDetector(
      onTap: onTap ?? () => _onDigitTap(label),
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isAction
              ? Colors.transparent
              : Colors.white.withValues(alpha: 0.16),
          border: isAction
              ? null
              : Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            // "Batal" dan "Hapus" lebih lebar dari tombol angka. Dibatasi
            // dengan ellipsis supaya tidak melewati lingkaran 64 piksel.
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: isAction ? 12.5 : 24,
                fontWeight: isAction ? FontWeight.w600 : FontWeight.w700,
                height: 1.0,
              ),
            ),
            if (!isAction && subLabels.containsKey(label))
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  subLabels[label]!,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 7.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ─── 3. iOS 26 HOMESCREEN + WIDGETS + REAL APP ICONS + FROSTED DOCK ───
  Widget _buildHomescreen(AppThemeTokens tokens) {
    final unreadChatCount = (_activeScenes.length - _revealedMessagesCount + 1)
        .clamp(0, 99);
    final homeApps =
        <({String key, String label, String? badge, VoidCallback onTap})>[
          (
            key: 'photos',
            label: 'Photos',
            badge: null,
            onTap: () => _setPhoneState(const PhotosAppPhoneState()),
          ),
          (
            key: 'instagram',
            label: 'Instagram',
            badge: null,
            onTap: () => _setPhoneState(const InstagramAppPhoneState()),
          ),
          (
            key: 'x',
            label: 'X',
            badge: null,
            onTap: () => _setPhoneState(const XAppPhoneState()),
          ),
          (
            key: 'notes',
            label: 'Notes',
            badge: _unlockedNoteIds.isNotEmpty
                ? '${_unlockedNoteIds.length}'
                : null,
            onTap: () => _setPhoneState(const NotesAppPhoneState()),
          ),
          (
            key: 'weather',
            label: 'Weather',
            badge: null,
            onTap: () => _setPhoneState(const WeatherAppPhoneState()),
          ),
          (
            key: 'calendar',
            label: 'Calendar',
            badge: null,
            onTap: () => _setPhoneState(const CalendarAppPhoneState()),
          ),
          (
            key: 'settings',
            label: 'Settings',
            badge: null,
            onTap: () => _setPhoneState(const SettingsAppPhoneState()),
          ),
          (
            key: 'journal',
            label: 'Checkpoints',
            badge: '${_checkpoints.length}',
            onTap: () => _setPhoneState(const SafariCheckpointPhoneState()),
          ),
        ].where((a) => _isAppVisible(a.key)).toList();

    final dockApps =
        <({String key, String label, String? badge, VoidCallback onTap})>[
          (
            key: 'phone',
            label: 'Phone',
            badge: null,
            onTap: () => _setPhoneState(const PhoneDialerAppState()),
          ),
          (
            key: 'safari',
            label: 'Safari',
            badge: null,
            onTap: () => _setPhoneState(const SafariCheckpointPhoneState()),
          ),
          (
            key: _chatAppTheme,
            label: _chatAppTheme == 'whatsapp' ? 'WhatsApp' : 'Messages',
            badge: unreadChatCount > 0 ? '$unreadChatCount' : null,
            onTap: () => _setPhoneState(const MessagesAppPhoneState()),
          ),
          (
            key: 'music',
            label: 'Music',
            badge: null,
            onTap: () => _setPhoneState(const MusicAppPhoneState()),
          ),
        ];

    return Container(
      width: double.infinity,
      decoration: _phoneWallpaperDecoration(const [
        Color(0xFF1E293B),
        Color(0xFF0F172A),
      ]),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
      child: Column(
        children: [
          // Top iOS 26 Widgets Row (Calendar + Weather)
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => _setPhoneState(const CalendarAppPhoneState()),
                  child: Container(
                    height: 112,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(
                        alpha: _phoneDark ? 0.14 : 0.85,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _storyDate.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFFF453A),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          (_checkpoints[_activeCheckpointIdx]['title'] ??
                                  'Checkpoint ${_activeCheckpointIdx + 1}')
                              .toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _phoneDark ? Colors.white : Colors.black87,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${_activeScenes.length} adegan aktif',
                          style: TextStyle(
                            color: _phoneDark ? Colors.white70 : Colors.black54,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () => _setPhoneState(const WeatherAppPhoneState()),
                  child: Container(
                    height: 112,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF1D4ED8), Color(0xFF0284C7)],
                      ),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _citySetting,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Text(
                          '24°',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w300,
                            height: 1.05,
                          ),
                        ),
                        const Spacer(),
                        const Row(
                          children: [
                            Icon(
                              Icons.cloud_queue_rounded,
                              color: Colors.white70,
                              size: 13,
                            ),
                            SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'Cerah Berawan',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 4-Column Real iOS Icon Grid
          Expanded(
            child: GridView.builder(
              padding: EdgeInsets.zero,
              itemCount: homeApps.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 16,
                crossAxisSpacing: 12,
                childAspectRatio: 0.78,
              ),
              itemBuilder: (context, i) {
                final app = homeApps[i];
                return GestureDetector(
                  onTap: app.onTap,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IosRealAppIcon(
                        appKey: app.key,
                        size: 56,
                        badge: app.badge,
                        liquidGlass: true,
                        label: app.label,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        app.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          shadows: [
                            Shadow(color: Colors.black54, blurRadius: 4),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          // Spotlight Search Pill
          GestureDetector(
            onTap: () => _setPhoneState(const LockscreenPhoneState()),
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(99),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    color: Colors.white,
                    size: 12,
                  ),
                  SizedBox(width: 4),
                  Text(
                    'Kunci Layar',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Frosted Glass Bottom Dock
          //
          // Grid di atas memakai Expanded sehingga mengambil seluruh sisa
          // tinggi. Tanpa tinggi eksplisit, dock di bawahnya menyusut jadi nol
          // dan ikonnya tidak pernah tampil. Tinggi ditetapkan dari ukuran
          // ikon ditambah padding, jadi dock selalu punya ruang.
          SizedBox(
            height: 92,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.28),
                    ),
                  ),
                  // Dock dibagi rata dengan Expanded supaya tidak meluap di
                  // layar sempit. Ukuran ikon dihitung dari lebar yang tersedia,
                  // jadi 4 ikon selalu muat berapa pun lebar ponselnya.
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final perItem =
                          constraints.maxWidth /
                          (dockApps.isEmpty ? 1 : dockApps.length);
                      final iconSize = perItem.clamp(28.0, 54.0);
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: dockApps.map((app) {
                          return Expanded(
                            child: Center(
                              child: GestureDetector(
                                onTap: app.onTap,
                                child: IosRealAppIcon(
                                  appKey: app.key,
                                  size: iconSize,
                                  badge: app.badge,
                                  liquidGlass: true,
                                  label: app.label,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── 4. MESSAGES / WHATSAPP / LINE / KAKAOTALK APP ───
  Widget _buildMessagesApp(AppThemeTokens tokens) {
    final scenes = _activeScenes;
    final visibleCount = _fastForward
        ? scenes.length
        : _revealedMessagesCount.clamp(0, scenes.length);
    final visibleScenes = scenes.take(visibleCount).toList();

    // Balasan penulis untuk pilihan yang baru diambil, ditampilkan sebagai
    // bubble setelah adegan. Hanya ada di mode flow dan dikosongkan saat
    // adegan berpindah.
    final responseBubbles = _usesFlow
        ? _flowResponses
              .map(
                (r) => <String, dynamic>{
                  'type': 'chat',
                  'sender': (r['sender'] ?? 'them').toString() == 'me'
                      ? (_ownerName)
                      : (r['sender'] ?? 'them').toString(),
                  'side': (r['sender'] ?? 'them').toString() == 'me'
                      ? 'right'
                      : 'left',
                  'text': (r['text'] ?? '').toString(),
                },
              )
              .toList()
        : const <Map<String, dynamic>>[];
    final renderedScenes = <Map<String, dynamic>>[
      ...visibleScenes,
      ...responseBubbles,
    ];
    final currentSceneApp =
        (visibleScenes.isNotEmpty && visibleScenes.last['app'] != null)
        ? visibleScenes.last['app'].toString().toLowerCase().trim()
        : (secondaryChatApp.isNotEmpty ? secondaryChatApp : _chatAppTheme);
    final isWa = currentSceneApp == 'whatsapp';
    final isLine = currentSceneApp == 'line';
    final isKakao =
        currentSceneApp == 'kakaotalk' || currentSceneApp == 'kakao';
    final isX = currentSceneApp == 'x' || currentSceneApp == 'twitter';

    final Color accentBubble = isWa
        ? const Color(0xFF005C4B)
        : isLine
        ? const Color(0xFF06C755)
        : isKakao
        ? const Color(0xFFFEE500)
        : isX
        ? const Color(0xFF1D9BF0)
        : const Color(0xFF0A84FF);

    final String appDisplayName = isWa
        ? 'WhatsApp'
        : isLine
        ? 'LINE'
        : isKakao
        ? 'KakaoTalk'
        : isX
        ? '𝕏 Direct'
        : 'Messages';

    final Color appBgColor = isLine
        ? const Color(0xFF849EB0)
        : isKakao
        ? const Color(0xFFB2C7D9)
        : isX
        ? Colors.black
        : (_phoneDark ? const Color(0xFF0B101B) : const Color(0xFFF2F2F7));

    Widget messageList = renderedScenes.isEmpty
        ? Center(
            child: Text(
              'Belum ada adegan pesan di checkpoint ini.',
              style: TextStyle(
                color: _phoneDark ? Colors.white70 : Colors.black54,
                fontSize: 13,
              ),
            ),
          )
        : ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: renderedScenes.length,
            itemBuilder: (context, i) {
              final sc = renderedScenes[i];
              final sender = _resolveCharacterName(
                (sc['sender'] ?? 'Karakter').toString(),
              );
              final isMe = sc['side'] == 'right' || sc['is_me'] == true;
              final text = _interpolate((sc['text'] ?? '').toString());
              final time = (sc['time'] ?? _storyClock).toString();
              final type = (sc['type'] ?? sc['scene_type'] ?? 'chat')
                  .toString()
                  .toLowerCase();
              final choiceKey = '$_activeCheckpointIdx:$i';
              final chosenReply = _selectedChoices[choiceKey];
              final rawOpts = sc['options'];
              final flowChoices = _usesFlow
                  ? _flowRuntime!.currentChoices
                  : const <Map<String, dynamic>>[];
              final options = flowChoices.isNotEmpty
                  ? flowChoices
                        .map((c) => (c['text'] ?? c['label'] ?? '').toString())
                        .where((e) => e.isNotEmpty)
                        .toList()
                  : rawOpts is List
                  ? rawOpts
                        .map(
                          (e) => e is Map
                              ? (e['text'] ?? e['label'] ?? '').toString()
                              : e.toString(),
                        )
                        .where((e) => e.isNotEmpty)
                        .toList()
                  : const <String>[];

              // Atmosphere header card if specified
              final atmos = sc['atmosphere'] is Map
                  ? sc['atmosphere'] as Map
                  : null;
              final atmosText = atmos != null
                  ? (atmos['transition_text'] ?? '').toString()
                  : '';

              // Drafts / Hesitated typing indicator
              final drafts = sc['drafts'] is List
                  ? (sc['drafts'] as List)
                        .map((d) => d.toString())
                        .where((d) => d.isNotEmpty)
                        .toList()
                  : const <String>[];

              if (type == 'post_on_x') {
                final postText = _interpolate(
                  (sc['post_text'] ?? sc['text'] ?? '').toString(),
                );
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF2F3336)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const AppIcon(
                              appKey: 'x',
                              size: 28,
                              hasShadow: false,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              sender,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            const Spacer(),
                            const Text(
                              'Postingan Baru',
                              style: TextStyle(
                                color: Color(0xFF71767B),
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          postText,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Row(
                          children: [
                            Icon(
                              Icons.favorite_border_rounded,
                              size: 16,
                              color: Color(0xFFF91880),
                            ),
                            SizedBox(width: 4),
                            Text(
                              '342',
                              style: TextStyle(
                                color: Color(0xFF71767B),
                                fontSize: 11,
                              ),
                            ),
                            SizedBox(width: 16),
                            Icon(
                              Icons.repeat_rounded,
                              size: 16,
                              color: Color(0xFF00BA7C),
                            ),
                            SizedBox(width: 4),
                            Text(
                              '89',
                              style: TextStyle(
                                color: Color(0xFF71767B),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }

              if (type == 'bank') {
                final amount = _interpolate(
                  (sc['text'] ?? 'Rp 1.500.000').toString(),
                );
                final contact = (sc['contact'] ?? sender).toString();
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF38BDF8)),
                    ),
                    child: Row(
                      children: [
                        const AppIcon(
                          appKey: 'bank',
                          size: 36,
                          hasShadow: false,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Transfer AltBank Berhasil',
                                style: TextStyle(
                                  color: Color(0xFF38BDF8),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                amount,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                'Kepada: $contact',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.check_circle_rounded,
                          color: Color(0xFF30D158),
                          size: 24,
                        ),
                      ],
                    ),
                  ),
                );
              }

              if (type == 'youtube') {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF18181B),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.redAccent.withValues(alpha: 0.4),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 120,
                          color: Colors.black54,
                          child: const Center(
                            child: Icon(
                              Icons.play_circle_fill_rounded,
                              color: Colors.red,
                              size: 52,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: Text(
                            _interpolate(
                              text.isNotEmpty ? text : 'Video YouTube Terkait',
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              if (type == 'shopee') {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2A1515),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFEE4D2D)),
                    ),
                    child: Row(
                      children: [
                        const AppIcon(
                          appKey: 'shopee',
                          size: 36,
                          hasShadow: false,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Shopee Express Delivery',
                                style: TextStyle(
                                  color: Color(0xFFEE4D2D),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11.5,
                                ),
                              ),
                              Text(
                                _interpolate(
                                  text.isNotEmpty
                                      ? text
                                      : 'Paket sedang diantar kurir',
                                ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              if (type == 'reply_choices') {
                final rawChoices = sc['choices'] is List
                    ? (sc['choices'] as List)
                          .map(
                            (c) => c is Map
                                ? (c['text'] ?? c['label'] ?? '').toString()
                                : c.toString(),
                          )
                          .where((e) => e.isNotEmpty)
                          .toList()
                    : options;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (text.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1C1C1E),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Text(
                            _interpolate(text),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.center,
                        children: rawChoices.map((opt) {
                          return ActionChip(
                            backgroundColor: const Color(
                              0xFF0A84FF,
                            ).withValues(alpha: 0.2),
                            side: const BorderSide(color: Color(0xFF0A84FF)),
                            label: Text(
                              opt,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            onPressed: () {
                              setState(() => _selectedChoices[choiceKey] = opt);
                              _advanceSceneInMessages();
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                );
              }

              if (type == 'note_unlock') {
                final noteId = (sc['note_id'] ?? '1').toString();
                _unlockedNoteIds.add(noteId);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: GestureDetector(
                    onTap: () => _setPhoneState(const NotesAppPhoneState()),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.amberAccent),
                      ),
                      child: Row(
                        children: [
                          const IosRealAppIcon(appKey: 'notes', size: 32),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              text.isNotEmpty
                                  ? '$text (Ketuk untuk buka Notes)'
                                  : 'Catatan Rahasia #$noteId terbuka: Ketuk untuk buka Notes',
                              style: TextStyle(
                                color: _phoneDark
                                    ? Colors.white
                                    : Colors.black87,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              if (type == 'call' || type == 'incoming_call') {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: GestureDetector(
                    onTap: () =>
                        _setPhoneState(IncomingCallPhoneState(callScene: sc)),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF30D158).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFF30D158)),
                      ),
                      child: Row(
                        children: [
                          const IosRealAppIcon(appKey: 'phone', size: 32),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Panggilan Masuk dari $sender • Ketuk untuk mengangkat',
                              style: TextStyle(
                                color: _phoneDark
                                    ? Colors.white
                                    : Colors.black87,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (atmosText.isNotEmpty)
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12, top: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.movie_creation_outlined,
                              color: Colors.amberAccent,
                              size: 14,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              atmosText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (drafts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Align(
                        alignment: isMe
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.amber.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.history_edu_rounded,
                                size: 13,
                                color: Colors.amber,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Draf dihapus: "${_interpolate(drafts.first)}"',
                                style: const TextStyle(
                                  color: Colors.amber,
                                  fontSize: 10.5,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Align(
                    alignment: isMe
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      constraints: const BoxConstraints(maxWidth: 265),
                      decoration: BoxDecoration(
                        color: isMe
                            ? accentBubble
                            : isLine
                            ? Colors.white
                            : isKakao
                            ? Colors.white
                            : (_phoneDark
                                  ? const Color(0xFF1C1C1E)
                                  : Colors.white),
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(18),
                          topRight: const Radius.circular(18),
                          bottomLeft: Radius.circular(isMe ? 18 : 4),
                          bottomRight: Radius.circular(isMe ? 4 : 18),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!isMe)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text(
                                sender,
                                style: TextStyle(
                                  color: isKakao
                                      ? const Color(0xFF3C1E1E)
                                      : const Color(0xFF38BDF8),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          Text(
                            text,
                            style: TextStyle(
                              color: isMe
                                  ? (isKakao
                                        ? const Color(0xFF3C1E1E)
                                        : Colors.white)
                                  : (isKakao || isLine
                                        ? Colors.black87
                                        : (_phoneDark
                                              ? Colors.white
                                              : Colors.black87)),
                              fontSize: 13.5,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Align(
                            alignment: Alignment.bottomRight,
                            child: Text(
                              time,
                              style: TextStyle(
                                color: isMe
                                    ? (isKakao
                                          ? const Color(
                                              0xFF3C1E1E,
                                            ).withValues(alpha: 0.6)
                                          : Colors.white70)
                                    : (_phoneDark
                                          ? Colors.white54
                                          : Colors.black45),
                                fontSize: 9.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (options.isNotEmpty && chosenReply == null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.end,
                        children: options.asMap().entries.map((entry) {
                          final opt = entry.value;
                          return ActionChip(
                            backgroundColor: const Color(
                              0xFF0A84FF,
                            ).withValues(alpha: 0.2),
                            side: const BorderSide(color: Color(0xFF0A84FF)),
                            label: Text(
                              opt,
                              style: TextStyle(
                                color: _phoneDark
                                    ? Colors.white
                                    : Colors.black87,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: () {
                              setState(() {
                                _selectedChoices[choiceKey] = opt;
                              });
                              if (_usesFlow) {
                                _chooseFlow(entry.key);
                                return;
                              }
                              _advanceSceneInMessages();
                            },
                          );
                        }).toList(),
                      ),
                    ),
                  if (chosenReply != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: accentBubble,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          chosenReply,
                          style: TextStyle(
                            color: isKakao
                                ? const Color(0xFF3C1E1E)
                                : Colors.white,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          );

    if (isWa) {
      messageList = WhatsAppBackground(isDark: _phoneDark, child: messageList);
    }

    return Container(
      color: appBgColor,
      child: Column(
        children: [
          _buildSubAppHeader(appDisplayName, currentSceneApp),
          Expanded(child: messageList),
          // Guided QuickType Composer Bar
          GestureDetector(
            onTap: _advanceSceneInMessages,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _phoneDark ? const Color(0xFF1C1C1E) : Colors.white,
                border: const Border(top: BorderSide(color: Colors.white12)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.add_rounded,
                      color: _phoneDark ? Colors.white70 : Colors.black54,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: _phoneDark
                            ? Colors.black38
                            : const Color(0xFFF2F2F7),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Text(
                        visibleCount < scenes.length
                            ? 'Ketuk untuk lanjut baca (${visibleCount + 1}/${scenes.length})...'
                            : (_activeCheckpointIdx + 1 < _checkpoints.length
                                  ? 'Lanjut ke Checkpoint ${_activeCheckpointIdx + 2}'
                                  : 'Selesaikan Episode'),
                        style: TextStyle(
                          color: _phoneDark ? Colors.white : Colors.black87,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: accentBubble,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.arrow_upward_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── 5. INSTAGRAM APP ───
  Widget _buildInstagramApp(AppThemeTokens tokens) {
    final rawPosts =
        widget.phoneConfig['instagram_posts'] ??
        widget.auScript['instagram_posts'];
    final posts = rawPosts is List ? rawPosts : const [];

    return Container(
      color: const Color(0xFF0B101B),
      child: Column(
        children: [
          _buildSubAppHeader('Instagram', 'instagram'),
          Expanded(
            child: posts.isEmpty
                ? const Center(
                    child: Text(
                      'Belum ada postingan Instagram karakter.',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: posts.length,
                    itemBuilder: (context, i) {
                      final p = posts[i] is Map
                          ? Map<String, dynamic>.from(posts[i])
                          : <String, dynamic>{};
                      final handle = (p['handle'] ?? 'karakter_au').toString();
                      final caption = (p['caption'] ?? '').toString();
                      final rawImg = p['image_url'] ?? p['image'];
                      final resolvedImg = rawImg != null
                          ? ApiService.getImageUrl(rawImg.toString())
                          : '';
                      const fallbacks = [
                        'https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=800&q=80',
                        'https://images.unsplash.com/photo-1517841905240-472988babdf9?auto=format&fit=crop&w=800&q=80',
                        'https://images.unsplash.com/photo-1539571696357-5a69c17a67c6?auto=format&fit=crop&w=800&q=80',
                        'https://images.unsplash.com/photo-1524504388940-b1c1722653e1?auto=format&fit=crop&w=800&q=80',
                      ];
                      final effectiveImg = resolvedImg.isNotEmpty
                          ? resolvedImg
                          : fallbacks[i % fallbacks.length];
                      final liked = _likedInstaPosts.contains(i);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1C1C1E),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const CircleAvatar(
                                  radius: 14,
                                  backgroundColor: Color(0xFFE1306C),
                                  child: Icon(
                                    Icons.person,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '@$handle',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: CachedNetworkImage(
                                imageUrl: effectiveImg,
                                memCacheWidth: 800,
                                height: 190,
                                width: double.infinity,
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => Container(
                                  height: 140,
                                  color: Colors.black26,
                                  child: const Center(
                                    child: Icon(
                                      Icons.image_outlined,
                                      color: Colors.white54,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    GestureDetector(
                                      onTap: () {
                                        setState(() {
                                          if (liked) {
                                            _likedInstaPosts.remove(i);
                                          } else {
                                            _likedInstaPosts.add(i);
                                          }
                                        });
                                        unawaited(_saveState());
                                      },
                                      child: Icon(
                                        liked
                                            ? Icons.favorite_rounded
                                            : Icons.favorite_border_rounded,
                                        color: liked
                                            ? Colors.pinkAccent
                                            : Colors.white,
                                        size: 22,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    const Icon(
                                      CupertinoIcons.chat_bubble,
                                      color: Colors.white,
                                      size: 21,
                                    ),
                                    const SizedBox(width: 14),
                                    const Icon(
                                      CupertinoIcons.paperplane,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ],
                                ),
                                const Icon(
                                  CupertinoIcons.bookmark,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              liked
                                  ? 'Disukai oleh kamu'
                                  : 'Disukai oleh 342 lainnya',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (caption.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                caption,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ─── 6. X / TWITTER APP ───
  Widget _buildXApp(AppThemeTokens tokens) {
    final rawTweets =
        widget.phoneConfig['x_posts'] ?? widget.auScript['x_posts'];
    final tweets = rawTweets is List && rawTweets.isNotEmpty
        ? rawTweets
        : [
            {
              'name': _ownerName,
              'handle': _ownerName.toLowerCase().replaceAll(' ', '_'),
              'text':
                  'Masih di $_citySetting. Malam ini rasanya panjang sekali.',
              'time': _storyClock,
            },
          ];

    return Container(
      color: Colors.black,
      child: Column(
        children: [
          _buildSubAppHeader('X', 'x'),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: tweets.length,
              itemBuilder: (context, i) {
                final t = tweets[i] is Map
                    ? Map<String, dynamic>.from(tweets[i])
                    : <String, dynamic>{};
                final name = (t['name'] ?? _ownerName).toString();
                final handle = (t['handle'] ?? 'au_user').toString();
                final text = (t['text'] ?? '').toString();
                final liked = _likedXPosts.contains(i);

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16181C),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: const Color(0xFF1D9BF0),
                            child: Text(
                              name.isNotEmpty ? name[0].toUpperCase() : 'X',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  '@$handle',
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        text,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 10),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            if (liked) {
                              _likedXPosts.remove(i);
                            } else {
                              _likedXPosts.add(i);
                            }
                          });
                          unawaited(_saveState());
                        },
                        child: Row(
                          children: [
                            Icon(
                              liked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              color: liked ? Colors.pinkAccent : Colors.white54,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              liked ? 'Disukai' : 'Suka',
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ─── 7. NOTES APP (SECRET DIARY) ───
  Widget _buildNotesApp(AppThemeTokens tokens) {
    final rawNotes = widget.phoneConfig['notes'] ?? widget.auScript['notes'];
    final notes = rawNotes is List ? rawNotes : const [];

    return Container(
      color: const Color(0xFF0F172A),
      child: Column(
        children: [
          _buildSubAppHeader('Notes', 'notes'),
          Expanded(
            child: notes.isEmpty
                ? const Center(
                    child: Text(
                      'Belum ada catatan rahasia di aplikasi Notes.',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: notes.length,
                    itemBuilder: (context, i) {
                      final n = notes[i] is Map
                          ? Map<String, dynamic>.from(notes[i])
                          : <String, dynamic>{};
                      final id = (n['id'] ?? '${i + 1}').toString();
                      final locked =
                          n['locked'] == true &&
                          !_unlockedNoteIds.contains(id) &&
                          !widget.isTestRig;
                      final title = (n['title'] ?? 'Catatan #${i + 1}')
                          .toString();
                      final body = (n['body'] ?? '').toString();

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1C1C1E),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.amber.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  locked
                                      ? Icons.lock_rounded
                                      : Icons.description_outlined,
                                  color: Colors.amberAccent,
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    title,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              locked
                                  ? 'Catatan ini terkunci. Baca percakapan di Messages untuk membuka kuncinya.'
                                  : body,
                              style: TextStyle(
                                color: locked ? Colors.white54 : Colors.white,
                                fontSize: 12.5,
                                fontStyle: locked
                                    ? FontStyle.italic
                                    : FontStyle.normal,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ─── 8. PHOTOS APP ───
  Widget _buildPhotosApp(AppThemeTokens tokens) {
    final rawPhotos = widget.phoneConfig['photos'] ?? widget.auScript['photos'];
    final photos = rawPhotos is List ? rawPhotos : const [];

    return Container(
      color: const Color(0xFF0F172A),
      child: Column(
        children: [
          _buildSubAppHeader('Photos', 'photos'),
          Expanded(
            child: photos.isEmpty
                ? const Center(
                    child: Text(
                      'Galeri foto masih kosong.',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: photos.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                    itemBuilder: (context, i) {
                      final item = photos[i] is Map
                          ? Map<String, dynamic>.from(photos[i])
                          : <String, dynamic>{'caption': photos[i].toString()};
                      final url = ApiService.getImageUrl(
                        item['image_url']?.toString(),
                      );
                      final cap = (item['caption'] ?? '').toString();
                      return Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1C1C1E),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white12),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: url.isNotEmpty
                                  ? CachedNetworkImage(
                                      imageUrl: url,
                                      memCacheWidth: 600,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                    )
                                  : const Center(
                                      child: Icon(
                                        Icons.photo_outlined,
                                        color: Colors.white54,
                                        size: 32,
                                      ),
                                    ),
                            ),
                            if (cap.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: Text(
                                  cap,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ─── 9. SAFARI / STORY JOURNAL CHECKPOINTS ───
  Widget _buildSafariApp(AppThemeTokens tokens) {
    final cps = _checkpoints;
    return Container(
      color: const Color(0xFF0F172A),
      child: Column(
        children: [
          _buildSubAppHeader('Story Journal & Checkpoints', 'safari'),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: cps.length,
              itemBuilder: (context, i) {
                final cp = cps[i];
                final active = i == _activeCheckpointIdx;
                final title = (cp['title'] ?? 'Checkpoint ${i + 1}').toString();
                final scenesCount = (cp['scenes'] is List)
                    ? (cp['scenes'] as List).length
                    : 0;

                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _activeCheckpointIdx = i;
                      _revealedMessagesCount = 1;
                      _state = const MessagesAppPhoneState();
                    });
                    widget.onCheckpointChanged?.call(i);
                    unawaited(_saveState());
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: active
                          ? const Color(0xFF0A84FF).withValues(alpha: 0.25)
                          : const Color(0xFF1C1C1E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: active
                            ? const Color(0xFF0A84FF)
                            : Colors.white12,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          active
                              ? Icons.radio_button_checked_rounded
                              : Icons.schedule_rounded,
                          color: active
                              ? const Color(0xFF38BDF8)
                              : Colors.white70,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '$scenesCount adegan cerita • Ketuk untuk buka',
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ─── 10. PHONE DIALER APP ───
  Widget _buildPhoneDialerApp(AppThemeTokens tokens) {
    return Container(
      color: const Color(0xFF0B101B),
      child: Column(
        children: [
          _buildSubAppHeader('Phone', 'phone'),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _dialedDigits.isEmpty ? 'Ketik Nomor' : _dialedDigits,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 18,
                    runSpacing: 12,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final d in [
                        '1',
                        '2',
                        '3',
                        '4',
                        '5',
                        '6',
                        '7',
                        '8',
                        '9',
                        '*',
                        '0',
                        '#',
                      ])
                        _buildPinKey(
                          d,
                          onTap: () => setState(() {
                            if (_dialedDigits.length < 16) _dialedDigits += d;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GestureDetector(
                        onTap: () {
                          final callScene = _activeScenes.firstWhere(
                            (s) => (s['type'] ?? '').toString() == 'call',
                            orElse: () => {
                              'caller': _dialedDigits.isEmpty
                                  ? 'Kontak Cerita'
                                  : _dialedDigits,
                              'transcript':
                                  'Nomor yang kamu tuju sedang berada di luar jangkauan.',
                            },
                          );
                          _setPhoneState(
                            IncomingCallPhoneState(
                              callScene: callScene,
                              accepted: true,
                            ),
                          );
                        },
                        child: Container(
                          width: 58,
                          height: 58,
                          decoration: const BoxDecoration(
                            color: Color(0xFF30D158),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.call_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                      if (_dialedDigits.isNotEmpty) ...[
                        const SizedBox(width: 20),
                        IconButton(
                          onPressed: () => setState(() {
                            _dialedDigits = _dialedDigits.substring(
                              0,
                              _dialedDigits.length - 1,
                            );
                          }),
                          icon: const Icon(
                            Icons.backspace_outlined,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── 11. WEATHER APP ───
  Widget _buildWeatherApp() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1E3A8A), Color(0xFF0F172A)],
        ),
      ),
      child: Column(
        children: [
          _buildSubAppHeader('Weather', 'weather'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    _citySetting,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Center(
                  child: Text(
                    '24°',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 64,
                      fontWeight: FontWeight.w200,
                    ),
                  ),
                ),
                const Center(
                  child: Text(
                    'Cerah Berawan • H:29° L:21°',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Text(
                    'Udara malam di lokasi cerita terasa dingin. Periksa pesan dan catatan untuk petunjuk berikutnya.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── 12. CALENDAR APP ───
  Widget _buildCalendarApp() {
    return Container(
      color: const Color(0xFF0B101B),
      child: Column(
        children: [
          _buildSubAppHeader('Calendar', 'calendar'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1C1E),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TANGGAL CERITA AKTIF',
                        style: TextStyle(
                          color: Color(0xFFFF453A),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _storyDate,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Pukul $_storyClock • $_citySetting',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── 13. MUSIC APP ───
  Widget _buildMusicApp() {
    return Container(
      color: const Color(0xFF0B101B),
      child: Column(
        children: [
          _buildSubAppHeader('Music', 'music'),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const IosRealAppIcon(appKey: 'music', size: 84),
                    const SizedBox(height: 18),
                    Text(
                      'Playlist $_ownerName',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Late Night Drive • $_citySetting',
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── 14. SETTINGS APP (iOS 26 LIQUID GLASS & RESTART) ───
  Widget _buildSettingsApp() {
    return Container(
      color: const Color(0xFF0B101B),
      child: Column(
        children: [
          _buildSubAppHeader('Settings', 'settings'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1C1E),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: const Color(0xFF0A84FF),
                        child: Text(
                          _ownerName.isNotEmpty
                              ? _ownerName[0].toUpperCase()
                              : 'M',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _ownerName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Text(
                              'Apple Account, iCloud+, & Story Sync',
                              style: TextStyle(
                                color: Colors.white60,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1C1E),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: const Text(
                          'Mode Gelap (Dark Appearance)',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        value: _phoneDark,
                        onChanged: (v) {
                          setState(() => _phoneDark = v);
                          unawaited(_saveState());
                        },
                      ),
                      const Divider(color: Colors.white12, height: 1),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Liquid Glass Intensity',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${(_glassIntensity * 100).round()}%',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                            Slider(
                              value: _glassIntensity,
                              onChanged: (v) =>
                                  setState(() => _glassIntensity = v),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFF453A),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _promptRestartStory,
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text(
                    'Ulangi Bacaan dari Awal',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── 15. INCOMING CALL OVERLAY ───
  Widget _buildIncomingCallOverlay(
    Map<String, dynamic> callScene,
    bool accepted,
  ) {
    final caller = _resolveCharacterName(
      (callScene['caller'] ?? callScene['sender'] ?? 'Unknown Caller')
          .toString(),
    );
    final transcript = (callScene['transcript'] ?? callScene['text'] ?? '...')
        .toString();

    return Container(
      width: double.infinity,
      color: const Color(0xFF090D16),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Column(
        children: [
          const SizedBox(height: 8),
          const CircleAvatar(
            radius: 30,
            backgroundColor: Color(0xFF1E293B),
            child: Icon(Icons.person_rounded, size: 34, color: Colors.white),
          ),
          const SizedBox(height: 8),
          Text(
            caller,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            accepted ? '00:18 • Panggilan Terhubung' : 'Panggilan Masuk...',
            style: const TextStyle(color: Color(0xFF30D158), fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (accepted)
            Expanded(
              child: SingleChildScrollView(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TRANSKRIP SUARA',
                        style: TextStyle(
                          color: Colors.amberAccent,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        transcript,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              GestureDetector(
                onTap: () {
                  _setPhoneState(const MessagesAppPhoneState());
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFF453A),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.call_end_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      accepted ? 'Tutup' : 'Tolak',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (!accepted)
                GestureDetector(
                  onTap: () => _setPhoneState(
                    IncomingCallPhoneState(
                      callScene: callScene,
                      accepted: true,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: const BoxDecoration(
                          color: Color(0xFF30D158),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.call_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Angkat',
                        style: TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  // ─── 16. BLACK-SCREEN ENDING ───
  Widget _buildEndingBlackout(String text) {
    return Container(
      width: double.infinity,
      color: Colors.black,
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.power_settings_new_rounded,
            color: Colors.white54,
            size: 36,
          ),
          const SizedBox(height: 18),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              height: 1.6,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 28),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () {
                  if (widget.onEpisodeFinished != null) {
                    widget.onEpisodeFinished!();
                  } else {
                    _setPhoneState(const HomescreenPhoneState());
                  }
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white38),
                ),
                icon: const Icon(Icons.home_rounded, size: 16),
                label: const Text('Homescreen'),
              ),
              FilledButton.icon(
                onPressed: _promptRestartStory,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0A84FF),
                ),
                icon: const Icon(Icons.restart_alt_rounded, size: 16),
                label: const Text('Ulangi dari Awal'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSubAppHeader(String title, String appKey) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: const BoxDecoration(
        color: Color(0xFF16181E),
        border: Border(bottom: BorderSide(color: Colors.white12)),
      ),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Kembali ke Homescreen',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _setPhoneState(const HomescreenPhoneState()),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 38, minWidth: 64),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.chevron_left_rounded,
                      color: Color(0xFF0A84FF),
                      size: 22,
                    ),
                    Text(
                      'Home',
                      style: TextStyle(
                        color: Color(0xFF0A84FF),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Spacer(),
          IosRealAppIcon(appKey: appKey, size: 20),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const Spacer(),
          if (_allowReaderName)
            GestureDetector(
              onTap: _showReaderNameDialog,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF0A84FF).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF0A84FF), width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.person_pin_circle_rounded,
                      size: 14,
                      color: Color(0xFF0A84FF),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _readerName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            const SizedBox(width: 56),
        ],
      ),
    );
  }
}

/// Helper untuk mem-parse field JSON dari API baik berupa String maupun Map/List.
Map<String, dynamic> parseJsonMap(dynamic raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) return Map<String, dynamic>.from(raw);
  if (raw is String && raw.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
  }
  return {};
}

List<dynamic> parseJsonList(dynamic raw) {
  if (raw is List) return raw;
  if (raw is String && raw.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded;
    } catch (_) {}
  }
  return [];
}
