import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import 'classic_autosplit.dart';

Color _hexToColor(String hex) {
  final cleaned = hex.replaceFirst('#', '');
  return Color(int.parse('FF$cleaned', radix: 16));
}

class ClassicSlidePickerCategory {
  const ClassicSlidePickerCategory({
    required this.id,
    required this.labelEn,
    required this.labelId,
    required this.icon,
  });

  final String id;
  final String labelEn;
  final String labelId;
  final IconData icon;

  String labelFor(bool isId) => isId ? labelId : labelEn;
}

class ClassicSlidePickerItem {
  const ClassicSlidePickerItem({
    required this.id,
    required this.categoryId,
    required this.mode,
    required this.skin,
    required this.labelId,
    required this.labelEn,
    required this.icon,
    required this.iconBgHex,
    required this.iconColorHex,
    this.keywords = const [],
    this.defaultHeaderStyle,
    this.defaultWallpaperPreset,
    this.extraDoc,
    this.supportsMultiImage = false,
  });

  final String id;
  final String categoryId;
  final String mode;
  final String skin;
  final String labelId;
  final String labelEn;
  final IconData icon;
  final String iconBgHex;
  final String iconColorHex;
  final List<String> keywords;
  final String? defaultHeaderStyle;
  final String? defaultWallpaperPreset;
  final Map<String, dynamic>? extraDoc;
  final bool supportsMultiImage;

  String labelFor(bool isId) => isId ? labelId : labelEn;

  ClassicQuickSlideCard? toQuickCard() {
    for (final card in ClassicAutoSplit.quickSlideCards) {
      if (card.id == id) return card;
    }
    if (defaultHeaderStyle != null || defaultWallpaperPreset != null) {
      return ClassicQuickSlideCard(
        id: id,
        label: labelId,
        mode: mode,
        skin: skin,
        iconBgHex: iconBgHex,
        iconColorHex: iconColorHex,
        defaultHeaderStyle: defaultHeaderStyle,
        defaultWallpaperPreset: defaultWallpaperPreset,
        supportsMultiImage: supportsMultiImage,
      );
    }
    return null;
  }
}

class ClassicSlidePickerCatalog {
  ClassicSlidePickerCatalog._();

  static const List<ClassicSlidePickerCategory> categories = [
    ClassicSlidePickerCategory(
      id: 'quick',
      labelEn: 'Quick Start',
      labelId: 'Mulai Cepat',
      icon: Icons.bolt_rounded,
    ),
    ClassicSlidePickerCategory(
      id: 'whatsapp',
      labelEn: 'WhatsApp',
      labelId: 'WhatsApp',
      icon: Icons.chat_bubble_outline_rounded,
    ),
    ClassicSlidePickerCategory(
      id: 'instagram',
      labelEn: 'Instagram',
      labelId: 'Instagram',
      icon: Icons.photo_camera_outlined,
    ),
    ClassicSlidePickerCategory(
      id: 'x',
      labelEn: 'X',
      labelId: 'X',
      icon: Icons.tag_rounded,
    ),
    ClassicSlidePickerCategory(
      id: 'bumble',
      labelEn: 'Bumble',
      labelId: 'Bumble',
      icon: Icons.hive_outlined,
    ),
    ClassicSlidePickerCategory(
      id: 'other_chat',
      labelEn: 'Other Chat',
      labelId: 'Chat Lainnya',
      icon: Icons.forum_outlined,
    ),
    ClassicSlidePickerCategory(
      id: 'call_work',
      labelEn: 'Call, Email & Work',
      labelId: 'Telepon, Email & Kerja',
      icon: Icons.call_outlined,
    ),
    ClassicSlidePickerCategory(
      id: 'narration_other',
      labelEn: 'Narration, Lockscreen & More',
      labelId: 'Narasi, Layar Kunci & Lainnya',
      icon: Icons.description_rounded,
    ),
  ];

  static const List<ClassicSlidePickerItem> items = [
    // 1. Quick Start
    ClassicSlidePickerItem(
      id: 'quick_narasi',
      categoryId: 'quick',
      mode: 'narration',
      skin: 'paper',
      labelId: 'Narasi Novel',
      labelEn: 'Story Narration',
      icon: Icons.description_rounded,
      iconBgHex: '#FFEDD5',
      iconColorHex: '#C2410C',
      keywords: ['narasi', 'narration', 'novel', 'kertas', 'paper', 'prosa'],
    ),
    ClassicSlidePickerItem(
      id: 'quick_whatsapp',
      categoryId: 'quick',
      mode: 'chat',
      skin: 'whatsapp',
      labelId: 'WhatsApp',
      labelEn: 'WhatsApp',
      icon: Icons.chat_bubble_outline_rounded,
      iconBgHex: '#DCFCE7',
      iconColorHex: '#15803D',
      defaultHeaderStyle: 'glass',
      defaultWallpaperPreset: 'default_wa',
      keywords: ['wa', 'whatsapp', 'chat', 'obrolan', 'pesan'],
    ),
    ClassicSlidePickerItem(
      id: 'quick_imessage',
      categoryId: 'quick',
      mode: 'chat',
      skin: 'imessage_glass',
      labelId: 'iMessage',
      labelEn: 'iMessage',
      icon: Icons.sms_outlined,
      iconBgHex: '#DBEAFE',
      iconColorHex: '#1D4ED8',
      defaultHeaderStyle: 'glass',
      keywords: ['imessage', 'sms', 'iphone', 'apple', 'chat'],
    ),
    ClassicSlidePickerItem(
      id: 'quick_ig_dm',
      categoryId: 'quick',
      mode: 'chat',
      skin: 'ig_dm',
      labelId: 'DM Instagram',
      labelEn: 'Instagram DM',
      icon: Icons.send_outlined,
      iconBgHex: '#E0E7FF',
      iconColorHex: '#4338CA',
      defaultHeaderStyle: 'classic',
      keywords: ['ig', 'instagram', 'dm', 'chat', 'direct message'],
    ),
    ClassicSlidePickerItem(
      id: 'quick_post_x',
      categoryId: 'quick',
      mode: 'post',
      skin: 'twitter',
      labelId: 'Post X',
      labelEn: 'X Post',
      icon: Icons.tag_rounded,
      iconBgHex: '#FEF3C7',
      iconColorHex: '#B45309',
      keywords: ['x', 'twitter', 'tweet', 'utas', 'thread', 'post'],
    ),
    ClassicSlidePickerItem(
      id: 'quick_gambar_sendiri',
      categoryId: 'quick',
      mode: 'image',
      skin: 'upload_image',
      labelId: 'Gambar Sendiri',
      labelEn: 'Custom Image',
      icon: Icons.photo_library_outlined,
      iconBgHex: '#E0F2FE',
      iconColorHex: '#1D4ED8',
      supportsMultiImage: true,
      keywords: ['gambar', 'foto', 'galeri', 'image', 'photo', 'upload', 'custom'],
    ),

    // 2. WhatsApp
    ClassicSlidePickerItem(
      id: 'whatsapp',
      categoryId: 'whatsapp',
      mode: 'chat',
      skin: 'whatsapp',
      labelId: 'Chat WhatsApp',
      labelEn: 'WhatsApp Chat',
      icon: Icons.chat_bubble_outline_rounded,
      iconBgHex: '#DCFCE7',
      iconColorHex: '#15803D',
      defaultHeaderStyle: 'glass',
      defaultWallpaperPreset: 'default_wa',
      keywords: ['wa', 'whatsapp', 'chat', '1on1', 'pribadi', 'bubble'],
    ),
    ClassicSlidePickerItem(
      id: 'whatsapp_group',
      categoryId: 'whatsapp',
      mode: 'chat',
      skin: 'whatsapp',
      labelId: 'Grup WhatsApp',
      labelEn: 'WhatsApp Group',
      icon: Icons.groups_rounded,
      iconBgHex: '#BBF7D0',
      iconColorHex: '#166534',
      defaultHeaderStyle: 'glass',
      defaultWallpaperPreset: 'default_wa',
      extraDoc: {'isGroup': true, 'groupName': 'Grup WhatsApp'},
      keywords: ['wa', 'whatsapp', 'grup', 'group', 'ramai', 'tongkrongan'],
    ),
    ClassicSlidePickerItem(
      id: 'wa_status',
      categoryId: 'whatsapp',
      mode: 'story',
      skin: 'wa_status',
      labelId: 'Status WhatsApp',
      labelEn: 'WhatsApp Status',
      icon: Icons.donut_large_rounded,
      iconBgHex: '#DCFCE7',
      iconColorHex: '#15803D',
      keywords: ['wa', 'whatsapp', 'status', 'story', 'story wa', 'update'],
    ),

    // 3. Instagram
    ClassicSlidePickerItem(
      id: 'ig_dm',
      categoryId: 'instagram',
      mode: 'chat',
      skin: 'ig_dm',
      labelId: 'DM Instagram',
      labelEn: 'Instagram DM',
      icon: Icons.send_outlined,
      iconBgHex: '#E0E7FF',
      iconColorHex: '#4338CA',
      defaultHeaderStyle: 'classic',
      keywords: ['ig', 'instagram', 'dm', 'pesan', 'direct'],
    ),
    ClassicSlidePickerItem(
      id: 'post_ig',
      categoryId: 'instagram',
      mode: 'post',
      skin: 'instagram',
      labelId: 'Post IG',
      labelEn: 'IG Post',
      icon: Icons.photo_outlined,
      iconBgHex: '#FFEDD5',
      iconColorHex: '#B45309',
      keywords: ['ig', 'instagram', 'post', 'feed', 'foto', 'komentar'],
    ),
    ClassicSlidePickerItem(
      id: 'ig_story',
      categoryId: 'instagram',
      mode: 'story',
      skin: 'ig_story',
      labelId: 'IG Story',
      labelEn: 'IG Story',
      icon: Icons.wb_sunny_outlined,
      iconBgHex: '#FCE7F3',
      iconColorHex: '#BE185D',
      keywords: ['ig', 'instagram', 'story', 'close friends', 'musik'],
    ),
    ClassicSlidePickerItem(
      id: 'profil_ig',
      categoryId: 'instagram',
      mode: 'profile',
      skin: 'ig_profile',
      labelId: 'Profil IG',
      labelEn: 'IG Profile',
      icon: Icons.person_outline_rounded,
      iconBgHex: '#F3E8FF',
      iconColorHex: '#7E22CE',
      keywords: ['ig', 'instagram', 'profil', 'profile', 'bio', 'grid'],
    ),
    ClassicSlidePickerItem(
      id: 'notif_ig',
      categoryId: 'instagram',
      mode: 'inbox',
      skin: 'ig_inbox',
      labelId: 'Notif / Inbox IG',
      labelEn: 'IG Inbox & Notifs',
      icon: Icons.inbox_outlined,
      iconBgHex: '#E0F2FE',
      iconColorHex: '#0369A1',
      keywords: ['ig', 'instagram', 'notif', 'inbox', 'kotak masuk', 'dm'],
    ),
    ClassicSlidePickerItem(
      id: 'ig_note',
      categoryId: 'instagram',
      mode: 'story_notes',
      skin: 'ig_note',
      labelId: 'IG Notes Strip',
      labelEn: 'IG Notes Strip',
      icon: Icons.sticky_note_2_outlined,
      iconBgHex: '#FEF3C7',
      iconColorHex: '#B45309',
      keywords: ['ig', 'instagram', 'note', 'notes', 'catatan'],
    ),
    ClassicSlidePickerItem(
      id: 'ig_note_reply',
      categoryId: 'instagram',
      mode: 'story_notes',
      skin: 'ig_note_reply',
      labelId: 'Balas IG Note',
      labelEn: 'IG Note Reply',
      icon: Icons.reply_rounded,
      iconBgHex: '#FDE68A',
      iconColorHex: '#92400E',
      keywords: ['ig', 'instagram', 'note', 'balas', 'reply'],
    ),
    ClassicSlidePickerItem(
      id: 'story_views',
      categoryId: 'instagram',
      mode: 'story',
      skin: 'story_views',
      labelId: 'Penonton Story',
      labelEn: 'Story Views',
      icon: Icons.visibility_outlined,
      iconBgHex: '#FCE7F3',
      iconColorHex: '#9D174D',
      keywords: ['ig', 'instagram', 'story', 'views', 'penonton', 'stalk'],
    ),
    ClassicSlidePickerItem(
      id: 'ig_live',
      categoryId: 'instagram',
      mode: 'live',
      skin: 'ig_live',
      labelId: 'Instagram Live',
      labelEn: 'Instagram Live',
      icon: Icons.videocam_outlined,
      iconBgHex: '#FFE4E6',
      iconColorHex: '#BE123C',
      keywords: ['ig', 'instagram', 'live', 'siaran langsung', 'stream'],
    ),
    ClassicSlidePickerItem(
      id: 'threads_post',
      categoryId: 'instagram',
      mode: 'post',
      skin: 'threads_post',
      labelId: 'Threads',
      labelEn: 'Threads',
      icon: Icons.alternate_email_rounded,
      iconBgHex: '#F1F5F9',
      iconColorHex: '#0F172A',
      keywords: ['threads', 'instagram', 'meta', 'post', 'utas'],
    ),

    // 4. X
    ClassicSlidePickerItem(
      id: 'post_x',
      categoryId: 'x',
      mode: 'post',
      skin: 'twitter',
      labelId: 'Post X / Tweet',
      labelEn: 'X Post / Tweet',
      icon: Icons.tag_rounded,
      iconBgHex: '#FEF3C7',
      iconColorHex: '#B45309',
      keywords: ['x', 'twitter', 'tweet', 'quote', 'reply', 'post'],
    ),
    ClassicSlidePickerItem(
      id: 'x_profile',
      categoryId: 'x',
      mode: 'profile',
      skin: 'x_profile',
      labelId: 'Profil X / Twitter',
      labelEn: 'X / Twitter Profile',
      icon: Icons.account_circle_outlined,
      iconBgHex: '#E2E8F0',
      iconColorHex: '#0F172A',
      keywords: ['x', 'twitter', 'profil', 'profile', 'bio', 'banner'],
    ),
    ClassicSlidePickerItem(
      id: 'x_home',
      categoryId: 'x',
      mode: 'post',
      skin: 'x_home',
      labelId: 'Beranda X',
      labelEn: 'X Home Feed',
      icon: Icons.dynamic_feed_rounded,
      iconBgHex: '#E2E8F0',
      iconColorHex: '#0F172A',
      keywords: ['x', 'twitter', 'home', 'beranda', 'timeline', 'for you', 'following', 'feed'],
    ),
    ClassicSlidePickerItem(
      id: 'x_dm',
      categoryId: 'x',
      mode: 'chat',
      skin: 'x_dm',
      labelId: 'DM X',
      labelEn: 'X DM',
      icon: Icons.mail_outline_rounded,
      iconBgHex: '#DBEAFE',
      iconColorHex: '#1D4ED8',
      defaultHeaderStyle: 'classic',
      keywords: ['x', 'twitter', 'dm', 'x dm', 'chat', 'direct message'],
    ),
    ClassicSlidePickerItem(
      id: 'x_dm_inbox',
      categoryId: 'x',
      mode: 'inbox',
      skin: 'x_dm_inbox',
      labelId: 'Kotak Masuk DM X',
      labelEn: 'X DM Inbox',
      icon: Icons.inbox_rounded,
      iconBgHex: '#E0F2FE',
      iconColorHex: '#0369A1',
      keywords: ['x', 'twitter', 'dm', 'x dm', 'inbox', 'kotak masuk', 'messages'],
    ),

    // 4b. Bumble
    ClassicSlidePickerItem(
      id: 'bumble_swipe',
      categoryId: 'bumble',
      mode: 'dating',
      skin: 'bumble_swipe',
      labelId: 'Kartu Swipe Bumble',
      labelEn: 'Bumble Swipe Card',
      icon: Icons.style_rounded,
      iconBgHex: '#FEF3C7',
      iconColorHex: '#B45309',
      keywords: ['bumble', 'dating', 'kencan', 'swipe', 'tinder', 'profil', 'kartu'],
    ),
    ClassicSlidePickerItem(
      id: 'bumble_match',
      categoryId: 'bumble',
      mode: 'dating',
      skin: 'bumble_match',
      labelId: 'Bumble Match',
      labelEn: 'Bumble Match',
      icon: Icons.favorite_rounded,
      iconBgHex: '#FDE68A',
      iconColorHex: '#92400E',
      keywords: ['bumble', 'dating', 'kencan', 'match', 'cocok', 'like'],
    ),
    ClassicSlidePickerItem(
      id: 'bumble_chat',
      categoryId: 'bumble',
      mode: 'chat',
      skin: 'bumble_chat',
      labelId: 'Chat Bumble',
      labelEn: 'Bumble Chat',
      icon: Icons.chat_bubble_rounded,
      iconBgHex: '#FEF9C3',
      iconColorHex: '#A16207',
      defaultHeaderStyle: 'classic',
      keywords: ['bumble', 'dating', 'kencan', 'chat', 'obrolan', 'dm'],
    ),

    // 5. Other Chat
    ClassicSlidePickerItem(
      id: 'imessage',
      categoryId: 'other_chat',
      mode: 'chat',
      skin: 'imessage_glass',
      labelId: 'iMessage Glass',
      labelEn: 'iMessage Glass',
      icon: Icons.sms_outlined,
      iconBgHex: '#DBEAFE',
      iconColorHex: '#1D4ED8',
      defaultHeaderStyle: 'glass',
      keywords: ['imessage', 'ios', 'iphone', 'apple', 'sms', 'glass'],
    ),
    ClassicSlidePickerItem(
      id: 'imessage_classic',
      categoryId: 'other_chat',
      mode: 'chat',
      skin: 'imessage',
      labelId: 'iMessage Klasik',
      labelEn: 'iMessage Classic',
      icon: Icons.textsms_outlined,
      iconBgHex: '#EFF6FF',
      iconColorHex: '#2563EB',
      keywords: ['imessage', 'classic', 'klasik', 'sms', 'apple'],
    ),
    ClassicSlidePickerItem(
      id: 'imessage_inbox',
      categoryId: 'other_chat',
      mode: 'inbox',
      skin: 'imessage_inbox',
      labelId: 'Kotak Masuk iMessage',
      labelEn: 'iMessage Inbox',
      icon: Icons.mark_chat_unread_outlined,
      iconBgHex: '#DBEAFE',
      iconColorHex: '#1E40AF',
      keywords: ['imessage', 'inbox', 'kotak masuk', 'unread', 'daftar chat'],
    ),
    ClassicSlidePickerItem(
      id: 'line',
      categoryId: 'other_chat',
      mode: 'chat',
      skin: 'line',
      labelId: 'LINE',
      labelEn: 'LINE',
      icon: Icons.chat_rounded,
      iconBgHex: '#DCFCE7',
      iconColorHex: '#16A34A',
      keywords: ['line', 'chat', 'read', 'hijau'],
    ),
    ClassicSlidePickerItem(
      id: 'telegram',
      categoryId: 'other_chat',
      mode: 'chat',
      skin: 'telegram',
      labelId: 'Telegram',
      labelEn: 'Telegram',
      icon: Icons.send_rounded,
      iconBgHex: '#E0F2FE',
      iconColorHex: '#0284C7',
      keywords: ['telegram', 'tele', 'chat', 'channel'],
    ),
    ClassicSlidePickerItem(
      id: 'messenger',
      categoryId: 'other_chat',
      mode: 'chat',
      skin: 'messenger',
      labelId: 'Messenger',
      labelEn: 'Messenger',
      icon: Icons.messenger_outline_rounded,
      iconBgHex: '#DBEAFE',
      iconColorHex: '#2563EB',
      keywords: ['messenger', 'fb', 'facebook', 'chat'],
    ),
    ClassicSlidePickerItem(
      id: 'tiktok_dm',
      categoryId: 'other_chat',
      mode: 'chat',
      skin: 'tiktok_dm',
      labelId: 'TikTok DM',
      labelEn: 'TikTok DM',
      icon: Icons.music_note_rounded,
      iconBgHex: '#FFE4E6',
      iconColorHex: '#E11D48',
      keywords: ['tiktok', 'dm', 'chat', 'pesan'],
    ),
    ClassicSlidePickerItem(
      id: 'discord',
      categoryId: 'other_chat',
      mode: 'chat',
      skin: 'discord',
      labelId: 'Discord Channel',
      labelEn: 'Discord Channel',
      icon: Icons.headset_mic_outlined,
      iconBgHex: '#E0E7FF',
      iconColorHex: '#3730A3',
      keywords: ['discord', 'server', 'channel', 'chat', 'gaming'],
    ),
    ClassicSlidePickerItem(
      id: 'kakao',
      categoryId: 'other_chat',
      mode: 'chat',
      skin: 'kakao',
      labelId: 'KakaoTalk',
      labelEn: 'KakaoTalk',
      icon: Icons.chat_bubble_rounded,
      iconBgHex: '#FEF08A',
      iconColorHex: '#854D0E',
      keywords: ['kakao', 'kakaotalk', 'korea', 'chat'],
    ),
    ClassicSlidePickerItem(
      id: 'photo_collage',
      categoryId: 'other_chat',
      mode: 'image',
      skin: 'photo_collage',
      labelId: 'Kolase Foto Chat',
      labelEn: 'Chat Photo Collage',
      icon: Icons.grid_view_rounded,
      iconBgHex: '#E0F2FE',
      iconColorHex: '#0369A1',
      keywords: ['kolase', 'collage', 'foto', 'photo', 'grid', 'chat'],
    ),

    // 6. Call, Email & Work
    ClassicSlidePickerItem(
      id: 'telepon',
      categoryId: 'call_work',
      mode: 'call',
      skin: 'ios_audio',
      labelId: 'Telepon Audio',
      labelEn: 'Phone Call',
      icon: Icons.call_outlined,
      iconBgHex: '#EDE9FE',
      iconColorHex: '#6D28D9',
      keywords: ['telepon', 'call', 'phone', 'audio', 'suara', 'vc'],
    ),
    ClassicSlidePickerItem(
      id: 'ios_video',
      categoryId: 'call_work',
      mode: 'call',
      skin: 'ios_video',
      labelId: 'FaceTime Video',
      labelEn: 'FaceTime Video',
      icon: Icons.video_call_outlined,
      iconBgHex: '#DCFCE7',
      iconColorHex: '#15803D',
      keywords: ['facetime', 'video', 'call', 'vc', 'telepon'],
    ),
    ClassicSlidePickerItem(
      id: 'group_facetime',
      categoryId: 'call_work',
      mode: 'call',
      skin: 'group_facetime',
      labelId: 'Group FaceTime',
      labelEn: 'Group FaceTime',
      icon: Icons.groups_outlined,
      iconBgHex: '#D1FAE5',
      iconColorHex: '#047857',
      keywords: ['group', 'grup', 'facetime', 'call', 'video'],
    ),
    ClassicSlidePickerItem(
      id: 'discord_call',
      categoryId: 'call_work',
      mode: 'call',
      skin: 'discord_call',
      labelId: 'Discord Voice',
      labelEn: 'Discord Voice',
      icon: Icons.mic_none_rounded,
      iconBgHex: '#E0E7FF',
      iconColorHex: '#3730A3',
      keywords: ['discord', 'voice', 'call', 'vc', 'mabar'],
    ),
    ClassicSlidePickerItem(
      id: 'gmail_thread',
      categoryId: 'call_work',
      mode: 'corpo',
      skin: 'gmail_thread',
      labelId: 'Email Thread (Gmail)',
      labelEn: 'Email Thread (Gmail)',
      icon: Icons.mail_outline_rounded,
      iconBgHex: '#FEE2E2',
      iconColorHex: '#B91C1C',
      keywords: ['email', 'gmail', 'surat', 'kantor', 'kerja', 'work'],
    ),
    ClassicSlidePickerItem(
      id: 'teams_work_chat',
      categoryId: 'call_work',
      mode: 'corpo',
      skin: 'teams_work_chat',
      labelId: 'Work Chat (Teams)',
      labelEn: 'Work Chat (Teams)',
      icon: Icons.business_center_outlined,
      iconBgHex: '#E0E7FF',
      iconColorHex: '#3730A3',
      keywords: ['teams', 'work', 'kerja', 'kantor', 'corpo', 'slack'],
    ),

    // 7. Narration, Lockscreen & More
    ClassicSlidePickerItem(
      id: 'narasi',
      categoryId: 'narration_other',
      mode: 'narration',
      skin: 'paper',
      labelId: 'Kertas Novel',
      labelEn: 'Novel Paper',
      icon: Icons.description_rounded,
      iconBgHex: '#FFEDD5',
      iconColorHex: '#C2410C',
      keywords: ['narasi', 'narration', 'novel', 'paper', 'kertas', 'buku'],
    ),
    ClassicSlidePickerItem(
      id: 'notes_light',
      categoryId: 'narration_other',
      mode: 'narration',
      skin: 'light',
      labelId: 'Apple Notes Putih',
      labelEn: 'Light Apple Notes',
      icon: Icons.note_outlined,
      iconBgHex: '#FEF9C3',
      iconColorHex: '#A16207',
      keywords: ['notes', 'catatan', 'apple', 'putih', 'light', 'narasi'],
    ),
    ClassicSlidePickerItem(
      id: 'notes_dark',
      categoryId: 'narration_other',
      mode: 'narration',
      skin: 'dark',
      labelId: 'Dark Cinematic',
      labelEn: 'Dark Cinematic',
      icon: Icons.dark_mode_outlined,
      iconBgHex: '#E2E8F0',
      iconColorHex: '#1E293B',
      keywords: ['dark', 'gelap', 'cinematic', 'narasi', 'narration'],
    ),
    ClassicSlidePickerItem(
      id: 'sticky_yellow',
      categoryId: 'narration_other',
      mode: 'narration',
      skin: 'sticky_yellow',
      labelId: 'Sticky Note Kuning',
      labelEn: 'Yellow Sticky Note',
      icon: Icons.sticky_note_2_rounded,
      iconBgHex: '#FEF08A',
      iconColorHex: '#854D0E',
      keywords: ['sticky', 'note', 'kuning', 'yellow', 'memo', 'narasi'],
    ),
    ClassicSlidePickerItem(
      id: 'ruled_paper',
      categoryId: 'narration_other',
      mode: 'narration',
      skin: 'ruled_paper',
      labelId: 'Kertas Bergaris',
      labelEn: 'Ruled Paper',
      icon: Icons.subject_rounded,
      iconBgHex: '#DBEAFE',
      iconColorHex: '#1D4ED8',
      keywords: ['kertas', 'bergaris', 'ruled', 'notebook', 'buku tulis', 'narasi'],
    ),
    ClassicSlidePickerItem(
      id: 'kraft_paper',
      categoryId: 'narration_other',
      mode: 'narration',
      skin: 'kraft_paper',
      labelId: 'Kertas Kraft',
      labelEn: 'Kraft Paper',
      icon: Icons.article_outlined,
      iconBgHex: '#FDE68A',
      iconColorHex: '#78350F',
      keywords: ['kraft', 'coklat', 'surat', 'vintage', 'narasi'],
    ),
    ClassicSlidePickerItem(
      id: 'crumpled_paper',
      categoryId: 'narration_other',
      mode: 'narration',
      skin: 'crumpled_paper',
      labelId: 'Kertas Kusut',
      labelEn: 'Crumpled Paper',
      icon: Icons.layers_outlined,
      iconBgHex: '#F1F5F9',
      iconColorHex: '#334155',
      keywords: ['kusut', 'crumpled', 'kertas', 'paper', 'narasi'],
    ),
    ClassicSlidePickerItem(
      id: 'creative_bg',
      categoryId: 'narration_other',
      mode: 'narration',
      skin: 'creative_bg',
      labelId: 'Narasi Latar Foto',
      labelEn: 'Photo BG Narration',
      icon: Icons.wallpaper_rounded,
      iconBgHex: '#E0F2FE',
      iconColorHex: '#0369A1',
      keywords: ['foto', 'background', 'latar', 'creative', 'narasi'],
    ),
    ClassicSlidePickerItem(
      id: 'layar_notif',
      categoryId: 'narration_other',
      mode: 'lockscreen',
      skin: 'ios_lockscreen',
      labelId: 'Layar Kunci & Notif',
      labelEn: 'Lock Screen & Notifs',
      icon: Icons.notifications_none_rounded,
      iconBgHex: '#FFE4E6',
      iconColorHex: '#BE123C',
      keywords: ['lockscreen', 'layar kunci', 'notif', 'notification', 'jam'],
    ),
    ClassicSlidePickerItem(
      id: 'cover_title',
      categoryId: 'narration_other',
      mode: 'image',
      skin: 'cover_title',
      labelId: 'Cover Judul Part',
      labelEn: 'Part Title Cover',
      icon: Icons.title_rounded,
      iconBgHex: '#FEF3C7',
      iconColorHex: '#B45309',
      keywords: ['cover', 'judul', 'part', 'bab', 'title', 'opening'],
    ),
    ClassicSlidePickerItem(
      id: 'gambar_sendiri',
      categoryId: 'narration_other',
      mode: 'image',
      skin: 'upload_image',
      labelId: 'Gambar Sendiri',
      labelEn: 'Custom Image',
      icon: Icons.photo_library_outlined,
      iconBgHex: '#E0F2FE',
      iconColorHex: '#1D4ED8',
      supportsMultiImage: true,
      keywords: ['gambar', 'foto', 'galeri', 'upload', 'image', 'custom'],
    ),
    ClassicSlidePickerItem(
      id: 'facebook',
      categoryId: 'narration_other',
      mode: 'post',
      skin: 'facebook',
      labelId: 'Facebook Wall',
      labelEn: 'Facebook Wall',
      icon: Icons.public_rounded,
      iconBgHex: '#DBEAFE',
      iconColorHex: '#1D4ED8',
      keywords: ['facebook', 'fb', 'wall', 'status', 'post'],
    ),
    ClassicSlidePickerItem(
      id: 'tiktok_post',
      categoryId: 'narration_other',
      mode: 'post',
      skin: 'tiktok_post',
      labelId: 'TikTok Video',
      labelEn: 'TikTok Video',
      icon: Icons.play_circle_outline_rounded,
      iconBgHex: '#FFE4E6',
      iconColorHex: '#BE123C',
      keywords: ['tiktok', 'video', 'fyp', 'post'],
    ),
    ClassicSlidePickerItem(
      id: 'tiktok_profile',
      categoryId: 'narration_other',
      mode: 'profile',
      skin: 'tiktok_profile',
      labelId: 'Profil TikTok',
      labelEn: 'TikTok Profile',
      icon: Icons.person_pin_outlined,
      iconBgHex: '#FFE4E6',
      iconColorHex: '#9F1239',
      keywords: ['tiktok', 'profil', 'profile', 'bio'],
    ),
    ClassicSlidePickerItem(
      id: 'tiktok_live',
      categoryId: 'narration_other',
      mode: 'live',
      skin: 'tiktok_live',
      labelId: 'TikTok Live',
      labelEn: 'TikTok Live',
      icon: Icons.live_tv_rounded,
      iconBgHex: '#FFE4E6',
      iconColorHex: '#E11D48',
      keywords: ['tiktok', 'live', 'stream', 'siaran'],
    ),
    ClassicSlidePickerItem(
      id: 'bereal_dual',
      categoryId: 'narration_other',
      mode: 'story',
      skin: 'bereal_dual',
      labelId: 'BeReal Dual Camera',
      labelEn: 'BeReal Dual Camera',
      icon: Icons.cameraswitch_outlined,
      iconBgHex: '#E2E8F0',
      iconColorHex: '#0F172A',
      keywords: ['bereal', 'dual', 'camera', 'story', 'kamera'],
    ),
    ClassicSlidePickerItem(
      id: 'google_search',
      categoryId: 'narration_other',
      mode: 'search',
      skin: 'google_search',
      labelId: 'Pencarian Google',
      labelEn: 'Google Search',
      icon: Icons.search_rounded,
      iconBgHex: '#DBEAFE',
      iconColorHex: '#1D4ED8',
      keywords: ['google', 'search', 'cari', 'pencarian', 'browser', 'web', 'artikel'],
    ),
  ];

  static Map<String, List<ClassicSlidePickerItem>> filterGrouped({
    String query = '',
    String selectedCategoryId = 'all',
  }) {
    final q = query.trim().toLowerCase();
    final tokens = q.isEmpty
        ? const <String>[]
        : q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final catById = {for (final c in categories) c.id: c};

    final grouped = <String, List<ClassicSlidePickerItem>>{};
    final seenModeSkinWhenSearching = <String>{};

    for (final cat in categories) {
      if (selectedCategoryId != 'all' && cat.id != selectedCategoryId) {
        continue;
      }
      // When searching across all categories, skip the quick-start alias copies
      // so matching items appear once under their canonical app category.
      if (tokens.isNotEmpty &&
          selectedCategoryId == 'all' &&
          cat.id == 'quick') {
        continue;
      }
      final catItems = <ClassicSlidePickerItem>[];
      for (final item in items) {
        if (item.categoryId != cat.id) continue;
        if (tokens.isNotEmpty) {
          final catMeta = catById[item.categoryId];
          final haystack = [
            item.labelId,
            item.labelEn,
            item.mode,
            item.skin,
            ...item.keywords,
            if (catMeta != null) catMeta.labelId,
            if (catMeta != null) catMeta.labelEn,
          ].join(' ').toLowerCase();
          final matchesAll = tokens.every(haystack.contains);
          if (!matchesAll) continue;
          final dedupeKey = '${item.mode}:${item.skin}:${item.extraDoc?['isGroup'] == true}';
          if (!seenModeSkinWhenSearching.add(dedupeKey)) continue;
        }
        catItems.add(item);
      }
      if (catItems.isNotEmpty) {
        grouped[cat.id] = catItems;
      }
    }
    return grouped;
  }
}

Future<void> showClassicSlidePickerSheet(
  BuildContext context, {
  required ValueChanged<ClassicQuickSlideCard> onSelectCard,
  required void Function(String mode, String skin) onSelectAnySkin,
  void Function(String mode, String skin, Map<String, dynamic>? extraDoc)?
  onSelectItemWithDoc,
  required VoidCallback onSelectMultiImages,
  required VoidCallback onOpenQuickScript,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF141720),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (_, scrollCtrl) => ClassicSlidePickerView(
        scrollController: scrollCtrl,
        onSelectCard: (c) {
          Navigator.pop(ctx);
          onSelectCard(c);
        },
        onSelectAnySkin: (m, s) {
          Navigator.pop(ctx);
          onSelectAnySkin(m, s);
        },
        onSelectItemWithDoc: onSelectItemWithDoc == null
            ? null
            : (m, s, extra) {
                Navigator.pop(ctx);
                onSelectItemWithDoc(m, s, extra);
              },
        onSelectMultiImages: () {
          Navigator.pop(ctx);
          onSelectMultiImages();
        },
        onOpenQuickScript: () {
          Navigator.pop(ctx);
          onOpenQuickScript();
        },
      ),
    ),
  );
}

class ClassicSlidePickerView extends StatefulWidget {
  const ClassicSlidePickerView({
    super.key,
    this.scrollController,
    required this.onSelectCard,
    required this.onSelectAnySkin,
    this.onSelectItemWithDoc,
    required this.onSelectMultiImages,
    required this.onOpenQuickScript,
  });

  final ScrollController? scrollController;
  final ValueChanged<ClassicQuickSlideCard> onSelectCard;
  final void Function(String mode, String skin) onSelectAnySkin;
  final void Function(String mode, String skin, Map<String, dynamic>? extraDoc)?
  onSelectItemWithDoc;
  final VoidCallback onSelectMultiImages;
  final VoidCallback onOpenQuickScript;

  @override
  State<ClassicSlidePickerView> createState() => _ClassicSlidePickerViewState();
}

class _ClassicSlidePickerViewState extends State<ClassicSlidePickerView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String _selectedCategory = 'all';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _resetFilters() {
    _searchCtrl.clear();
    setState(() {
      _query = '';
      _selectedCategory = 'all';
    });
  }

  void _handleItemTap(ClassicSlidePickerItem item) {
    if (item.supportsMultiImage) {
      widget.onSelectMultiImages();
      return;
    }
    if (item.extraDoc != null && widget.onSelectItemWithDoc != null) {
      final mergedExtra = <String, dynamic>{
        if (item.defaultHeaderStyle != null)
          'headerStyle': item.defaultHeaderStyle,
        if (item.defaultWallpaperPreset != null)
          'wallpaperPreset': item.defaultWallpaperPreset,
        ...item.extraDoc!,
      };
      widget.onSelectItemWithDoc!(item.mode, item.skin, mergedExtra);
      return;
    }
    final quick = item.toQuickCard();
    if (quick != null && item.extraDoc == null) {
      widget.onSelectCard(quick);
      return;
    }
    widget.onSelectAnySkin(item.mode, item.skin);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final isId = s.code == 'id';
    final grouped = ClassicSlidePickerCatalog.filterGrouped(
      query: _query,
      selectedCategoryId: _selectedCategory,
    );
    final catById = {
      for (final c in ClassicSlidePickerCatalog.categories) c.id: c,
    };

    return SafeArea(
      top: false,
      child: ListView(
        controller: widget.scrollController,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          // Header + Tulis Cepat compact card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1E2A),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.edit_note_rounded,
                      color: Color(0xFFF59E0B),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.tr('Quick Script', 'Tulis Cepat'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  s.tr(
                    'Paste scene dialogue or narration and turn it into ready-to-edit slides automatically.',
                    'Tempel dialog atau narasi adegan untuk langsung diubah menjadi deretan slide yang siap diedit.',
                  ),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: widget.onOpenQuickScript,
                    icon: const Icon(Icons.description_rounded, size: 17),
                    label: Text(
                      s.tr('Open Quick Script', 'Buka Tulis Cepat'),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            s.tr('Add slide', 'Tambah slide'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          // Bilingual instant search bar
          TextField(
            key: const Key('classic_slide_picker_search'),
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _query = v),
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: InputDecoration(
              hintText: s.tr(
                'Search slide type (WhatsApp, IG Story, Email, Notes...)',
                'Cari tipe slide (WhatsApp, IG Story, Email, Narasi...)',
              ),
              hintStyle: const TextStyle(color: Colors.white54, fontSize: 13),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: Color(0xFFF59E0B),
              ),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      tooltip: s.tr('Clear search', 'Hapus pencarian'),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white70,
                      ),
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFF1A1E2A),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: Color(0xFFF59E0B),
                  width: 1.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Quick-jump category filter chips
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: const Key('picker_cat_all'),
                    label: Text(s.tr('All', 'Semua')),
                    selected: _selectedCategory == 'all',
                    selectedColor: const Color(0x33F59E0B),
                    side: BorderSide(
                      color: _selectedCategory == 'all'
                          ? const Color(0xFFF59E0B)
                          : Colors.white.withValues(alpha: 0.14),
                    ),
                    labelStyle: TextStyle(
                      color: _selectedCategory == 'all'
                          ? const Color(0xFFFCD34D)
                          : Colors.white70,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                    onSelected: (_) =>
                        setState(() => _selectedCategory = 'all'),
                  ),
                ),
                for (final cat in ClassicSlidePickerCatalog.categories)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: Key('picker_cat_${cat.id}'),
                      label: Text(cat.labelFor(isId)),
                      selected: _selectedCategory == cat.id,
                      selectedColor: const Color(0x33F59E0B),
                      side: BorderSide(
                        color: _selectedCategory == cat.id
                            ? const Color(0xFFF59E0B)
                            : Colors.white.withValues(alpha: 0.14),
                      ),
                      labelStyle: TextStyle(
                        color: _selectedCategory == cat.id
                            ? const Color(0xFFFCD34D)
                            : Colors.white70,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                      onSelected: (_) =>
                          setState(() => _selectedCategory = cat.id),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (grouped.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1E2A),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.search_off_rounded,
                    color: Colors.white54,
                    size: 34,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.tr(
                      'No matching slide types found',
                      'Tidak ada tipe slide yang cocok',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.tr(
                      'Try another keyword like WhatsApp, Story, Email, or Narration.',
                      'Coba kata kunci lain seperti WhatsApp, Story, Email, atau Narasi.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    key: const Key('classic_slide_picker_reset'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: _resetFilters,
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: Text(
                      s.tr('Reset search', 'Reset pencarian'),
                    ),
                  ),
                ],
              ),
            )
          else
            for (final entry in grouped.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 8),
                child: Row(
                  children: [
                    Icon(
                      catById[entry.key]?.icon ?? Icons.apps_rounded,
                      size: 16,
                      color: const Color(0xFFF59E0B),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        catById[entry.key]?.labelFor(isId) ?? entry.key,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '${entry.value.length}',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: entry.value.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.94,
                ),
                itemBuilder: (_, idx) {
                  final item = entry.value[idx];
                  return InkWell(
                    key: Key('picker_item_${item.id}'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _handleItemTap(item),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A1E2A),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: _hexToColor(item.iconBgHex),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              item.icon,
                              color: _hexToColor(item.iconColorHex),
                              size: 20,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            item.labelFor(isId),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
            ],
          Text(
            s.tr(
              '"Custom Image" lets you pick multiple photos from your gallery at once; each photo becomes one slide in order.',
              '"Gambar Sendiri" memakai foto dari galeri; kamu bisa pilih banyak sekaligus dan tiap gambar otomatis jadi satu slide berurutan.',
            ),
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 11.5,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
