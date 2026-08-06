class ClassicExportPreset {
  const ClassicExportPreset({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.aspectRatio,
    required this.width,
    required this.height,
    required this.maxSlidesPerBatch,
    required this.subtitleId,
    required this.subtitleEn,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String aspectRatio;
  final int width;
  final int height;
  final int maxSlidesPerBatch;
  final String subtitleId;
  final String subtitleEn;
}

const List<ClassicExportPreset> classicExportPresets = [
  ClassicExportPreset(
    id: 'instagram',
    label: 'Instagram (4:5)',
    shortLabel: 'Instagram 4:5',
    aspectRatio: '4:5',
    width: 1080,
    height: 1350,
    maxSlidesPerBatch: 20,
    subtitleId: '4:5 · 1080x1350, maks 20 slide per unggahan',
    subtitleEn: '4:5 · 1080x1350, max 20 slides per post',
  ),
  ClassicExportPreset(
    id: 'x',
    label: 'X / Twitter',
    shortLabel: 'X',
    aspectRatio: '4:5',
    width: 1080,
    height: 1350,
    maxSlidesPerBatch: 4,
    subtitleId: 'Per 4 gambar per tweet / hingga 20 utas',
    subtitleEn: '4 images per post / up to 20 thread posts',
  ),
  ClassicExportPreset(
    id: 'tiktok',
    label: 'TikTok (9:16)',
    shortLabel: 'TikTok 9:16',
    aspectRatio: '9:16',
    width: 1080,
    height: 1920,
    maxSlidesPerBatch: 35,
    subtitleId: '9:16 · 1080x1920, cocok untuk Photo Mode',
    subtitleEn: '9:16 · 1080x1920, ideal for Photo Mode',
  ),
];

ClassicExportPreset classicExportPresetById(String id) {
  final norm = id.trim().toLowerCase();
  for (final preset in classicExportPresets) {
    if (preset.id == norm) return preset;
  }
  return classicExportPresets.first;
}

String _formatEpisodeNumber(num? episodeNumber) {
  if (episodeNumber == null) return '';
  if (episodeNumber == episodeNumber.roundToDouble()) {
    return episodeNumber.toInt().toString();
  }
  return episodeNumber.toString();
}

String _cleanPromoText(String raw) {
  return raw
      .replaceAll('\u2014', '-')
      .replaceAll('\u2013', '-')
      .replaceAll(RegExp(r'\r\n?'), '\n')
      .trim();
}

String sanitizeClassicFilenameSegment(
  String raw, {
  String fallback = 'Untitled',
  int maxLen = 48,
}) {
  var cleaned = raw
      .replaceAll('\u2014', '-')
      .replaceAll('\u2013', '-')
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F\x7F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
  if (cleaned.isEmpty) cleaned = fallback;
  if (cleaned.length > maxLen) {
    cleaned = cleaned.substring(0, maxLen).trim().replaceAll(RegExp(r'[.\s]+$'), '');
  }
  return cleaned.isEmpty ? fallback : cleaned;
}

/// Builds a clean, OS-safe export filename:
/// e.g. `01 - Judul Episode - Part 1 - Judul Seri.png`
String buildClassicExportFilename({
  required int slideIndex,
  num? episodeNumber,
  required String episodeTitle,
  required String seriesTitle,
  String ext = 'png',
}) {
  final safeIndex = slideIndex.clamp(1, 9999).toString().padLeft(2, '0');
  final safeEpisode = sanitizeClassicFilenameSegment(
    episodeTitle,
    fallback: 'Episode',
    maxLen: 48,
  );
  final safeSeries = sanitizeClassicFilenameSegment(
    seriesTitle,
    fallback: 'Altverse',
    maxLen: 40,
  );
  final partNum = _formatEpisodeNumber(episodeNumber);
  final cleanExt = ext
      .trim()
      .toLowerCase()
      .replaceFirst(RegExp(r'^\.+'), '')
      .replaceAll(RegExp(r'[^a-z0-9]'), '');
  final safeExt = cleanExt.isEmpty ? 'png' : cleanExt;

  final segments = <String>[
    safeIndex,
    safeEpisode,
    if (partNum.isNotEmpty) 'Part $partNum',
    safeSeries,
  ];
  return '${segments.join(' - ')}.$safeExt';
}

/// Builds 1-click social promo copy containing title, synopsis, and share URL.
String buildEpisodePromoCopy({
  required String seriesTitle,
  num? episodeNumber,
  required String episodeTitle,
  String synopsis = '',
  String url = '',
  bool isIndonesian = true,
}) {
  final cleanSeries = _cleanPromoText(seriesTitle);
  final cleanEpisode = _cleanPromoText(episodeTitle);
  final cleanSynopsis = _cleanPromoText(synopsis);
  final cleanUrl = url.trim();
  final epNumStr = _formatEpisodeNumber(episodeNumber);

  final epLabel = epNumStr.isNotEmpty
      ? (cleanEpisode.isNotEmpty
            ? 'Part $epNumStr: $cleanEpisode'
            : 'Part $epNumStr')
      : (cleanEpisode.isNotEmpty
            ? cleanEpisode
            : (isIndonesian ? 'Episode Baru' : 'New Episode'));

  final header = cleanSeries.isNotEmpty ? '$cleanSeries - $epLabel' : epLabel;
  final cta = isIndonesian
      ? 'Baca selengkapnya di Altverse:'
      : 'Read the full episode on Altverse:';

  final lines = <String>[
    header,
    if (cleanSynopsis.isNotEmpty) ...['', cleanSynopsis],
    if (cleanUrl.isNotEmpty) ...['', cta, cleanUrl],
  ];
  return lines.join('\n');
}
