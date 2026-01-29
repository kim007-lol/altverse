import 'package:flutter/material.dart';

class ClassicAspectRatioSpec {
  const ClassicAspectRatioSpec({
    required this.ratio,
    required this.width,
    required this.height,
    required this.logicalWidth,
    required this.logicalHeight,
    required this.label,
  });

  final String ratio;
  final int width;
  final int height;
  final int logicalWidth;
  final int logicalHeight;
  final String label;
}

class ClassicChatPalette {
  const ClassicChatPalette({
    required this.bg,
    required this.headerBg,
    required this.meBubble,
    required this.meText,
    required this.otherBubble,
    required this.otherText,
    required this.subText,
  });

  final Color bg;
  final Color headerBg;
  final Color meBubble;
  final Color meText;
  final Color otherBubble;
  final Color otherText;
  final Color subText;
}

class ClassicPostPalette {
  const ClassicPostPalette({
    required this.bg,
    required this.cardBg,
    required this.text,
    required this.subText,
    required this.accent,
    required this.border,
  });

  final Color bg;
  final Color cardBg;
  final Color text;
  final Color subText;
  final Color accent;
  final Color border;
}

class ClassicPanelTokens {
  ClassicPanelTokens._();

  static const int formatVersion = 2;
  static const String defaultWatermark = 'Altverse · Cerita Fiksi';
  static const double logicalWidth = 540.0;
  static const double pixelRatio = 2.0;
  static const int outputWidth = 1080;
  static const double safeInset = 30.0;
  static const String fontFamily = 'Inter';
  static const int maxWatermarkLen = 48;
  static const int maxSlideBytes = 2 * 1024 * 1024;
  static const int targetSlideBytes = 350 * 1024;

  static const Map<String, ClassicAspectRatioSpec> aspectRatios = {
    '4:5': ClassicAspectRatioSpec(
      ratio: '4:5',
      width: 1080,
      height: 1350,
      logicalWidth: 540,
      logicalHeight: 675,
      label: '4:5 Portrait (IG Carousel)',
    ),
    '1:1': ClassicAspectRatioSpec(
      ratio: '1:1',
      width: 1080,
      height: 1080,
      logicalWidth: 540,
      logicalHeight: 540,
      label: '1:1 Square',
    ),
    '3:4': ClassicAspectRatioSpec(
      ratio: '3:4',
      width: 1080,
      height: 1440,
      logicalWidth: 540,
      logicalHeight: 720,
      label: '3:4 Tall Portrait',
    ),
    '9:16': ClassicAspectRatioSpec(
      ratio: '9:16',
      width: 1080,
      height: 1920,
      logicalWidth: 540,
      logicalHeight: 960,
      label: '9:16 Story',
    ),
  };

  static const Set<String> bannedSkins = {
    'bank_transfer',
    'bri_transfer',
    'bca_transfer',
    'mandiri_transfer',
    'bni_transfer',
    'bsi_transfer',
    'gopay_transfer',
    'ovo_transfer',
    'dana_transfer',
    'shopeepay_transfer',
    'qris_receipt',
    'payment_receipt',
    'ktp',
    'sim',
    'paspor',
    'surat_resmi',
    'medical_record',
    'police_report',
  };

  static const List<String> _bannedKeywords = [
    'bank',
    'transfer',
    'qris',
    'receipt',
    'struk',
    'ktp',
    'paspor',
    'invoice',
    'rekening',
    'mutasi',
    'npwp',
    'bpjs',
    'medical_record',
    'police_report',
    'surat_resmi',
  ];

  static ClassicAspectRatioSpec ratioSpec(String? ratio) {
    return aspectRatios[ratio] ?? aspectRatios['4:5']!;
  }

  static bool isBannedSkin(String? skin) {
    if (skin == null) return false;
    final norm = skin.trim().toLowerCase();
    if (norm.isEmpty) return false;
    if (bannedSkins.contains(norm) || norm == 'sim') return true;
    return _bannedKeywords.any(norm.contains);
  }

  static final RegExp _unsafeWatermarkChars = RegExp(
    r'[\x00-\x1F\x7F\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]',
  );

  static String clampWatermarkText(String? raw) {
    if (raw == null) return defaultWatermark;
    final cleaned = raw.replaceAll(_unsafeWatermarkChars, '').trim();
    if (cleaned.isEmpty) return defaultWatermark;
    return cleaned.length <= maxWatermarkLen
        ? cleaned
        : cleaned.substring(0, maxWatermarkLen).trim();
  }

  static ClassicChatPalette chatPalette(String skin, {bool dark = false}) {
    switch (skin) {
      case 'whatsapp':
        return dark
            ? const ClassicChatPalette(
                bg: Color(0xFF0B141A),
                headerBg: Color(0xFF1F2C34),
                meBubble: Color(0xFF005C4B),
                meText: Color(0xFFE9EDEF),
                otherBubble: Color(0xFF202C33),
                otherText: Color(0xFFE9EDEF),
                subText: Color(0xFF8696A0),
              )
            : const ClassicChatPalette(
                bg: Color(0xFFEFEAE2),
                headerBg: Color(0xFFF7F8FA),
                meBubble: Color(0xFFD9FDD3),
                meText: Color(0xFF111B21),
                otherBubble: Color(0xFFFFFFFF),
                otherText: Color(0xFF111B21),
                subText: Color(0xFF667781),
              );
      case 'ig_dm':
        return dark
            ? const ClassicChatPalette(
                bg: Color(0xFF000000),
                headerBg: Color(0xFF0A0A0A),
                meBubble: Color(0xFF7C3AED),
                meText: Color(0xFFFFFFFF),
                otherBubble: Color(0xFF262626),
                otherText: Color(0xFFFAFAFA),
                subText: Color(0xFFA3A3A3),
              )
            : const ClassicChatPalette(
                bg: Color(0xFFFFFFFF),
                headerBg: Color(0xFFFFFFFF),
                meBubble: Color(0xFF7C3AED),
                meText: Color(0xFFFFFFFF),
                otherBubble: Color(0xFFEFEFEF),
                otherText: Color(0xFF111827),
                subText: Color(0xFF737373),
              );
      case 'line':
        return dark
            ? const ClassicChatPalette(
                bg: Color(0xFF1A2230),
                headerBg: Color(0xFF111827),
                meBubble: Color(0xFF06C755),
                meText: Color(0xFFFFFFFF),
                otherBubble: Color(0xFF2A3441),
                otherText: Color(0xFFF8FAFC),
                subText: Color(0xFF94A3B8),
              )
            : const ClassicChatPalette(
                bg: Color(0xFF7494C0),
                headerBg: Color(0xFF273142),
                meBubble: Color(0xFF8CE26F),
                meText: Color(0xFF111827),
                otherBubble: Color(0xFFFFFFFF),
                otherText: Color(0xFF111827),
                subText: Color(0xFFE2E8F0),
              );
      case 'telegram':
        return dark
            ? const ClassicChatPalette(
                bg: Color(0xFF0E1621),
                headerBg: Color(0xFF17212B),
                meBubble: Color(0xFF2B5278),
                meText: Color(0xFFF8FAFC),
                otherBubble: Color(0xFF182533),
                otherText: Color(0xFFF8FAFC),
                subText: Color(0xFF708499),
              )
            : const ClassicChatPalette(
                bg: Color(0xFFDCE6F2),
                headerBg: Color(0xFF517DA2),
                meBubble: Color(0xFFEFFDDE),
                meText: Color(0xFF0F172A),
                otherBubble: Color(0xFFFFFFFF),
                otherText: Color(0xFF0F172A),
                subText: Color(0xFFE2E8F0),
              );
      case 'messenger':
        return dark
            ? const ClassicChatPalette(
                bg: Color(0xFF000000),
                headerBg: Color(0xFF121212),
                meBubble: Color(0xFF0084FF),
                meText: Color(0xFFFFFFFF),
                otherBubble: Color(0xFF242526),
                otherText: Color(0xFFE4E6EB),
                subText: Color(0xFFB0B3B8),
              )
            : const ClassicChatPalette(
                bg: Color(0xFFFFFFFF),
                headerBg: Color(0xFFFFFFFF),
                meBubble: Color(0xFF0084FF),
                meText: Color(0xFFFFFFFF),
                otherBubble: Color(0xFFF0F2F5),
                otherText: Color(0xFF050505),
                subText: Color(0xFF65676B),
              );
      case 'kakao':
        return dark
            ? const ClassicChatPalette(
                bg: Color(0xFF1A1D21),
                headerBg: Color(0xFF22262B),
                meBubble: Color(0xFFFEE500),
                meText: Color(0xFF191919),
                otherBubble: Color(0xFF2C3035),
                otherText: Color(0xFFF1F5F9),
                subText: Color(0xFF9CA3AF),
              )
            : const ClassicChatPalette(
                bg: Color(0xFFBACEE0),
                headerBg: Color(0xFFA9BDCE),
                meBubble: Color(0xFFFEE500),
                meText: Color(0xFF191919),
                otherBubble: Color(0xFFFFFFFF),
                otherText: Color(0xFF191919),
                subText: Color(0xFF475569),
              );
      case 'discord':
        return dark
            ? const ClassicChatPalette(
                bg: Color(0xFF1E1F22),
                headerBg: Color(0xFF2B2D31),
                meBubble: Color(0xFF2B2D31),
                meText: Color(0xFFF2F3F5),
                otherBubble: Color(0xFF1E1F22),
                otherText: Color(0xFFF2F3F5),
                subText: Color(0xFF949BA4),
              )
            : const ClassicChatPalette(
                bg: Color(0xFF313338),
                headerBg: Color(0xFF2B2D31),
                meBubble: Color(0xFF383A40),
                meText: Color(0xFFDBDEE1),
                otherBubble: Color(0xFF313338),
                otherText: Color(0xFFDBDEE1),
                subText: Color(0xFF949BA4),
              );
      case 'bumble_chat':
        return dark
            ? const ClassicChatPalette(
                bg: Color(0xFF121212),
                headerBg: Color(0xFF1A1A1A),
                meBubble: Color(0xFFFFC629),
                meText: Color(0xFF1A1A1A),
                otherBubble: Color(0xFF262626),
                otherText: Color(0xFFF3F4F6),
                subText: Color(0xFF9CA3AF),
              )
            : const ClassicChatPalette(
                bg: Color(0xFFFFFFFF),
                headerBg: Color(0xFFFFFFFF),
                meBubble: Color(0xFFFFC629),
                meText: Color(0xFF1A1A1A),
                otherBubble: Color(0xFFF3F4F6),
                otherText: Color(0xFF111827),
                subText: Color(0xFF6B7280),
              );
      case 'x_dm':
        return dark
            ? const ClassicChatPalette(
                bg: Color(0xFF000000),
                headerBg: Color(0xFF000000),
                meBubble: Color(0xFF1D9BF0),
                meText: Color(0xFFFFFFFF),
                otherBubble: Color(0xFF2F3336),
                otherText: Color(0xFFE7E9EA),
                subText: Color(0xFF71767B),
              )
            : const ClassicChatPalette(
                bg: Color(0xFFFFFFFF),
                headerBg: Color(0xFFFFFFFF),
                meBubble: Color(0xFF1D9BF0),
                meText: Color(0xFFFFFFFF),
                otherBubble: Color(0xFFEFF3F4),
                otherText: Color(0xFF0F1419),
                subText: Color(0xFF536471),
              );
      default:
        return dark
            ? const ClassicChatPalette(
                bg: Color(0xFF000000),
                headerBg: Color(0xFF121214),
                meBubble: Color(0xFF0A84FF),
                meText: Color(0xFFFFFFFF),
                otherBubble: Color(0xFF262629),
                otherText: Color(0xFFF8FAFC),
                subText: Color(0xFF94A3B8),
              )
            : const ClassicChatPalette(
                bg: Color(0xFFFFFFFF),
                headerBg: Color(0xFFF8FAFC),
                meBubble: Color(0xFF007AFF),
                meText: Color(0xFFFFFFFF),
                otherBubble: Color(0xFFE9E9EB),
                otherText: Color(0xFF111827),
                subText: Color(0xFF64748B),
              );
    }
  }

  static ClassicPostPalette postPalette(String skin, {bool dark = false}) {
    switch (skin) {
      case 'threads_post':
        return dark
            ? const ClassicPostPalette(
                bg: Color(0xFF101010),
                cardBg: Color(0xFF181818),
                text: Color(0xFFF5F5F5),
                subText: Color(0xFF777777),
                accent: Color(0xFFFFFFFF),
                border: Color(0xFF2D2D2D),
              )
            : const ClassicPostPalette(
                bg: Color(0xFFFFFFFF),
                cardBg: Color(0xFFFFFFFF),
                text: Color(0xFF101010),
                subText: Color(0xFF777777),
                accent: Color(0xFF101010),
                border: Color(0xFFE5E7EB),
              );
      case 'instagram':
        return dark
            ? const ClassicPostPalette(
                bg: Color(0xFF000000),
                cardBg: Color(0xFF121212),
                text: Color(0xFFFAFAFA),
                subText: Color(0xFFA8A8A8),
                accent: Color(0xFFE1306C),
                border: Color(0xFF262626),
              )
            : const ClassicPostPalette(
                bg: Color(0xFFFFFFFF),
                cardBg: Color(0xFFFFFFFF),
                text: Color(0xFF000000),
                subText: Color(0xFF737373),
                accent: Color(0xFFE1306C),
                border: Color(0xFFDBDBDB),
              );
      case 'facebook':
        return dark
            ? const ClassicPostPalette(
                bg: Color(0xFF18191A),
                cardBg: Color(0xFF242526),
                text: Color(0xFFE4E6EB),
                subText: Color(0xFFB0B3B8),
                accent: Color(0xFF2D88FF),
                border: Color(0xFF3A3B3C),
              )
            : const ClassicPostPalette(
                bg: Color(0xFFF0F2F5),
                cardBg: Color(0xFFFFFFFF),
                text: Color(0xFF050505),
                subText: Color(0xFF65676B),
                accent: Color(0xFF1877F2),
                border: Color(0xFFCED0D4),
              );
      case 'tiktok_post':
        return const ClassicPostPalette(
          bg: Color(0xFF0F0F12),
          cardBg: Color(0xFF16161A),
          text: Color(0xFFFFFFFF),
          subText: Color(0xFFCBD5E1),
          accent: Color(0xFFFE2C55),
          border: Color(0xFF27272A),
        );
      default:
        return dark
            ? const ClassicPostPalette(
                bg: Color(0xFF000000),
                cardBg: Color(0xFF16181C),
                text: Color(0xFFE7E9EA),
                subText: Color(0xFF71767B),
                accent: Color(0xFF1D9BF0),
                border: Color(0xFF2F3336),
              )
            : const ClassicPostPalette(
                bg: Color(0xFFFFFFFF),
                cardBg: Color(0xFFFFFFFF),
                text: Color(0xFF0F1419),
                subText: Color(0xFF536471),
                accent: Color(0xFF1D9BF0),
                border: Color(0xFFEFF3F4),
              );
    }
  }
}

