import 'dart:convert';

import 'classic_studio_logic.dart';

const int kClassicOutlineMaxItems = 30;
const int kSeriesPenNameMaxLength = 120;
const int kClassicBackupVersion = 1;
const int kClassicBackupMaxBytes = 5 * 1024 * 1024; // 5 MB
const int kClassicBackupMaxPanels = 100;
const int kClassicBackupMaxCharacters = 40;

class ClassicOutlineItem {
  const ClassicOutlineItem({
    required this.id,
    required this.title,
    this.summary = '',
    this.targetSkin = '',
    this.done = false,
  });

  final String id;
  final String title;
  final String summary;
  final String targetSkin;
  final bool done;

  factory ClassicOutlineItem.fromJson(Map<String, dynamic> json, {int index = 0}) {
    final rawId = (json['id'] ?? '').toString().trim();
    final rawTitle = (json['title'] ?? '').toString().trim();
    final rawSummary = (json['summary'] ?? '').toString().trim();
    final rawSkin =
        (json['target_skin'] ?? json['targetSkin'] ?? '').toString().trim();
    return ClassicOutlineItem(
      id: rawId.isNotEmpty ? rawId : 'outline_${index + 1}',
      title: rawTitle,
      summary: rawSummary,
      targetSkin: rawSkin,
      done: json['done'] == true,
    );
  }

  ClassicOutlineItem copyWith({
    String? id,
    String? title,
    String? summary,
    String? targetSkin,
    bool? done,
  }) {
    return ClassicOutlineItem(
      id: id ?? this.id,
      title: title ?? this.title,
      summary: summary ?? this.summary,
      targetSkin: targetSkin ?? this.targetSkin,
      done: done ?? this.done,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'summary': summary,
    'target_skin': targetSkin,
    'done': done,
  };
}

class ClassicOutlineProgress {
  const ClassicOutlineProgress({
    required this.completed,
    required this.total,
    required this.ratio,
  });

  final int completed;
  final int total;
  final double ratio;
}

class PenNameValidationResult {
  const PenNameValidationResult({
    required this.isValid,
    required this.normalized,
    this.errorEn,
    this.errorId,
  });

  final bool isValid;
  final String normalized;
  final String? errorEn;
  final String? errorId;
}

class ClassicBackupPreview {
  const ClassicBackupPreview({
    required this.backupVersion,
    required this.seriesTitle,
    required this.episodeTitle,
    required this.episodeNumber,
    required this.exportedAt,
    required this.aspectRatio,
    required this.panelCount,
    required this.characterCount,
    required this.backupPayload,
  });

  final int backupVersion;
  final String seriesTitle;
  final String episodeTitle;
  final int episodeNumber;
  final String exportedAt;
  final String aspectRatio;
  final int panelCount;
  final int characterCount;
  final Map<String, dynamic> backupPayload;
}

class ClassicBackupValidationResult {
  const ClassicBackupValidationResult({
    required this.isValid,
    this.preview,
    this.errorEn,
    this.errorId,
  });

  final bool isValid;
  final ClassicBackupPreview? preview;
  final String? errorEn;
  final String? errorId;
}

List<ClassicOutlineItem> normalizeOutlineItems(dynamic raw) {
  if (raw is! List) return const [];
  final out = <ClassicOutlineItem>[];
  final seenIds = <String>{};
  for (final item in raw) {
    if (out.length >= kClassicOutlineMaxItems) break;
    if (item is! Map) continue;
    final map = item.map((k, v) => MapEntry(k.toString(), v));
    final parsed = ClassicOutlineItem.fromJson(map, index: out.length);
    final title = parsed.title.length > 140
        ? parsed.title.substring(0, 140).trim()
        : parsed.title;
    final summary = parsed.summary.length > 500
        ? parsed.summary.substring(0, 500).trim()
        : parsed.summary;
    if (title.isEmpty && summary.isEmpty) continue;
    var uid = parsed.id;
    var suffix = 1;
    while (seenIds.contains(uid)) {
      uid = '${parsed.id}_$suffix';
      suffix++;
    }
    seenIds.add(uid);
    out.add(
      parsed.copyWith(
        id: uid,
        title: title.isEmpty ? 'Adegan ${out.length + 1}' : title,
        summary: summary,
      ),
    );
  }
  return out;
}

ClassicOutlineProgress computeOutlineProgress(List<ClassicOutlineItem> items) {
  final total = items.length;
  if (total == 0) {
    return const ClassicOutlineProgress(completed: 0, total: 0, ratio: 0.0);
  }
  final completed = items.where((item) => item.done).length;
  return ClassicOutlineProgress(
    completed: completed,
    total: total,
    ratio: completed / total,
  );
}

String buildScriptSkeletonFromOutline(
  List<ClassicOutlineItem> items,
  List<ClassicCastMember> cast,
) {
  if (items.isEmpty) return '';
  final protag = cast.where((c) => c.isProtagonist).firstOrNull ??
      (cast.isNotEmpty ? cast.first : null);
  final partner = cast
      .where((c) => protag == null || c.charKey != protag.charKey)
      .firstOrNull;
  final povName = protag?.displayName.trim().isNotEmpty == true
      ? protag!.displayName.trim()
      : 'Aku';
  final partnerName = partner?.displayName.trim().isNotEmpty == true
      ? partner!.displayName.trim()
      : 'Lawan Bicara';

  final blocks = <String>[];
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    final skin = item.targetSkin.trim().toLowerCase();
    final isNarration =
        skin == 'narration' || skin == 'novel' || skin == 'note';
    final buf = StringBuffer();
    if (isNarration) {
      buf.writeln('[narasi]');
      buf.writeln(item.title);
      if (item.summary.isNotEmpty) {
        buf.writeln(item.summary);
      }
    } else {
      if (item.summary.isNotEmpty) {
        buf.writeln('[narasi]');
        buf.writeln('${item.title}: ${item.summary}');
        buf.writeln();
      }
      buf.writeln('[chat]');
      buf.writeln('$partnerName: ${item.title}');
      buf.writeln(
        '$povName: ${item.summary.isNotEmpty ? item.summary : '...'}',
      );
    }
    blocks.add(buf.toString().trim());
  }
  return blocks.join('\n\n---\n\n');
}

PenNameValidationResult validatePenName(String raw) {
  final normalized = raw.trim();
  if (normalized.length > kSeriesPenNameMaxLength) {
    return PenNameValidationResult(
      isValid: false,
      normalized: normalized,
      errorEn: 'Pen name must be at most $kSeriesPenNameMaxLength characters.',
      errorId: 'Nama pena maksimal $kSeriesPenNameMaxLength karakter.',
    );
  }
  return PenNameValidationResult(isValid: true, normalized: normalized);
}

ClassicBackupValidationResult validateAndParseClassicBackupJson(
  String rawJson,
) {
  final trimmed = rawJson.trim();
  if (trimmed.isEmpty) {
    return const ClassicBackupValidationResult(
      isValid: false,
      errorEn: 'Backup JSON is empty.',
      errorId: 'File atau teks JSON cadangan masih kosong.',
    );
  }
  final byteLen = utf8.encode(trimmed).length;
  if (byteLen > kClassicBackupMaxBytes) {
    return const ClassicBackupValidationResult(
      isValid: false,
      errorEn: 'Backup file exceeds the 5 MB safety limit.',
      errorId: 'Ukuran cadangan melebihi batas aman 5 MB.',
    );
  }

  dynamic decoded;
  try {
    decoded = jsonDecode(trimmed);
  } catch (_) {
    return const ClassicBackupValidationResult(
      isValid: false,
      errorEn: 'Invalid JSON format. Please use an .altverse.json backup file.',
      errorId:
          'Format JSON tidak valid. Gunakan file cadangan .altverse.json yang benar.',
    );
  }

  if (decoded is! Map) {
    return const ClassicBackupValidationResult(
      isValid: false,
      errorEn: 'Backup root must be a JSON object.',
      errorId: 'Isi cadangan harus berupa objek JSON.',
    );
  }

  var map = decoded.map((k, v) => MapEntry(k.toString(), v));
  if (!map.containsKey('backup_version') && map['backup'] is Map) {
    map = (map['backup'] as Map).map((k, v) => MapEntry(k.toString(), v));
  }

  final rawVersion = map['backup_version'];
  final version = rawVersion is num
      ? rawVersion.toInt()
      : int.tryParse('$rawVersion');
  if (version != kClassicBackupVersion) {
    return const ClassicBackupValidationResult(
      isValid: false,
      errorEn: 'Unsupported backup version. Only version 1 is supported.',
      errorId: 'Versi cadangan tidak didukung. Hanya versi 1 yang didukung.',
    );
  }

  final rawPanels = map['panels'];
  if (rawPanels is! List) {
    return const ClassicBackupValidationResult(
      isValid: false,
      errorEn: 'Backup is missing a valid panels list.',
      errorId: 'Cadangan tidak memiliki daftar slide (panels) yang valid.',
    );
  }
  if (rawPanels.length > kClassicBackupMaxPanels) {
    return const ClassicBackupValidationResult(
      isValid: false,
      errorEn: 'Backup exceeds the maximum limit of 100 slides.',
      errorId: 'Cadangan melebihi batas maksimal 100 slide.',
    );
  }

  final rawCharacters = map['characters'];
  if (rawCharacters != null && rawCharacters is! List) {
    return const ClassicBackupValidationResult(
      isValid: false,
      errorEn: 'Backup characters field must be a list.',
      errorId: 'Daftar tokoh (characters) pada cadangan tidak valid.',
    );
  }
  final charactersList = rawCharacters is List ? rawCharacters : const [];
  if (charactersList.length > kClassicBackupMaxCharacters) {
    return const ClassicBackupValidationResult(
      isValid: false,
      errorEn: 'Backup exceeds the maximum limit of 40 characters.',
      errorId: 'Cadangan melebihi batas maksimal 40 tokoh.',
    );
  }

  final aspectRatio = (map['classic_aspect_ratio'] ?? '4:5').toString().trim();
  final seriesTitle = (map['series_title'] ?? '').toString().trim();
  final episodeTitle = (map['episode_title'] ?? '').toString().trim();
  final epNumRaw = map['episode_number'];
  final episodeNumber = epNumRaw is num
      ? epNumRaw.toInt()
      : int.tryParse('$epNumRaw') ?? 1;
  final exportedAt = (map['exported_at'] ?? '').toString().trim();

  return ClassicBackupValidationResult(
    isValid: true,
    preview: ClassicBackupPreview(
      backupVersion: version!,
      seriesTitle: seriesTitle,
      episodeTitle: episodeTitle,
      episodeNumber: episodeNumber,
      exportedAt: exportedAt,
      aspectRatio: aspectRatio.isEmpty ? '4:5' : aspectRatio,
      panelCount: rawPanels.length,
      characterCount: charactersList.length,
      backupPayload: map,
    ),
  );
}

List<Map<String, dynamic>> mergeModernCharactersNonDestructive(
  List<Map<String, dynamic>> existing,
  List<Map<String, dynamic>> incoming,
) {
  final result = <Map<String, dynamic>>[];
  final seenIds = <String>{};

  for (final item in existing) {
    final copy = Map<String, dynamic>.from(item);
    final id = (copy['id'] ?? '').toString().trim();
    if (id.isNotEmpty) seenIds.add(id);
    result.add(copy);
  }

  var fallbackIdx = result.length + 1;
  for (final item in incoming) {
    final copy = Map<String, dynamic>.from(item);
    var id = (copy['id'] ?? copy['char_key'] ?? '').toString().trim();
    if (id.isEmpty) {
      id = 'imported_cast_$fallbackIdx';
      fallbackIdx++;
      copy['id'] = id;
    }
    if (seenIds.contains(id)) continue;
    seenIds.add(id);
    // Preserve existing owner; imported characters default to 'person' if an owner already exists.
    final hasOwner = result.any((c) => c['role'] == 'owner');
    if (hasOwner && copy['role'] == 'owner') {
      copy['role'] = 'person';
    }
    result.add(copy);
  }

  return result;
}
