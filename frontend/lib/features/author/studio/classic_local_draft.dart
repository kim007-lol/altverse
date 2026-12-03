import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/utils/user_message.dart';
import 'classic_panel_tokens.dart';

typedef ClassicPlaygroundTarget = ({
  String accountId,
  int seriesId,
  int episodeId,
  bool ready,
});

typedef ClassicPlaygroundDestination = ({
  int seriesId,
  int? episodeId,
  int episodeNumber,
});

class ClassicLocalDraft {
  ClassicLocalDraft({
    required this.title,
    this.aspectRatio = '4:5',
    this.watermarkText = ClassicPanelTokens.defaultWatermark,
    this.characters = const [],
    this.panels = const [],
    this.cloudTarget,
    this.importEpisodeNumber,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now().toUtc();

  final String title;
  final int? importEpisodeNumber;
  final String aspectRatio;
  final String watermarkText;
  final List<Map<String, dynamic>> characters;
  final List<Map<String, dynamic>> panels;
  final ClassicPlaygroundTarget? cloudTarget;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
    'version': ClassicPanelTokens.formatVersion,
    'title': title.trim().isEmpty ? 'AU Classic Tanpa Judul' : title.trim(),
    'aspect_ratio': ClassicPanelTokens.aspectRatios.containsKey(aspectRatio)
        ? aspectRatio
        : '4:5',
    'watermark_text': ClassicPanelTokens.clampWatermarkText(watermarkText),
    'characters': characters.take(40).toList(),
    'panels': panels
        .where((p) => !ClassicPanelTokens.isBannedSkin(p['skin']?.toString()))
        .take(100)
        .toList(),
    'updated_at': updatedAt.toIso8601String(),
    if (importEpisodeNumber != null)
      'import_episode_number': importEpisodeNumber,
    if (cloudTarget case final target?)
      'cloud_target': {
        'account_id': target.accountId,
        'series_id': target.seriesId,
        'episode_id': target.episodeId,
        'ready': target.ready,
      },
  };

  static ClassicLocalDraft? fromJson(Map<String, dynamic>? json) {
    if (json == null || json['title'] is! String) return null;
    final rawChars = json['characters'];
    final rawPanels = json['panels'];
    final rawTarget = json['cloud_target'];
    return ClassicLocalDraft(
      title: json['title'] as String,
      importEpisodeNumber: json['import_episode_number'] is int
          ? json['import_episode_number'] as int
          : null,
      aspectRatio:
          ClassicPanelTokens.aspectRatios.containsKey(json['aspect_ratio'])
          ? json['aspect_ratio'] as String
          : '4:5',
      watermarkText: ClassicPanelTokens.clampWatermarkText(
        json['watermark_text']?.toString(),
      ),
      characters: rawChars is List
          ? rawChars.whereType<Map<String, dynamic>>().toList()
          : const [],
      panels: rawPanels is List
          ? rawPanels
                .whereType<Map<String, dynamic>>()
                .where(
                  (p) =>
                      !ClassicPanelTokens.isBannedSkin(p['skin']?.toString()),
                )
                .toList()
          : const [],
      updatedAt:
          DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      cloudTarget:
          rawTarget is Map &&
              rawTarget['account_id'] is String &&
              rawTarget['series_id'] is int &&
              rawTarget['episode_id'] is int
          ? (
              accountId: rawTarget['account_id'] as String,
              seriesId: rawTarget['series_id'] as int,
              episodeId: rawTarget['episode_id'] as int,
              ready: rawTarget['ready'] == true,
            )
          : null,
    );
  }

  Map<String, dynamic> toCloudSyncPayload() {
    final safeRatio = ClassicPanelTokens.aspectRatios.containsKey(aspectRatio)
        ? aspectRatio
        : '4:5';
    return {
      'series': {
        'title': title.trim().isEmpty ? 'AU Classic Tanpa Judul' : title.trim(),
        'au_type': 'classic',
        'aspect_ratio': safeRatio,
        'watermark_text': ClassicPanelTokens.clampWatermarkText(watermarkText),
      },
      'characters': characters,
      'panels': [
        for (var i = 0; i < panels.length; i++)
          if (!ClassicPanelTokens.isBannedSkin(panels[i]['skin']?.toString()))
            {
              'client_uid': panels[i]['local_id'] ?? 'loc_${i + 1}',
              'sort_order': i + 1,
              'mode': panels[i]['mode'] ?? 'chat',
              'skin': panels[i]['skin'] ?? 'imessage_glass',
              'theme': panels[i]['theme'] ?? 'light',
              'aspect_ratio': panels[i]['aspect_ratio'] ?? safeRatio,
              'doc_json': panels[i]['doc_json'] ?? <String, dynamic>{},
            },
      ],
    };
  }

  bool targetsEpisode(String accountId, int seriesId, int episodeId) =>
      cloudTarget ==
      (
        accountId: accountId,
        seriesId: seriesId,
        episodeId: episodeId,
        ready: true,
      );

  List<Map<String, dynamic>> studioPanels() {
    final safePanels =
        toCloudSyncPayload()['panels'] as List<Map<String, dynamic>>;
    return [
      for (final panel in safePanels)
        {
          ...panel,
          'needs_rerender': true,
          'doc_json': {
            ...(panel['doc_json'] as Map),
            'watermarkText': watermarkText,
            'aspectRatio': panel['aspect_ratio'],
            'theme': panel['theme'],
            if ((panel['doc_json'] as Map)['messages'] case final List messages)
              'messages': [
                for (final row in messages.whereType<Map>())
                  {
                    ...row,
                    'senderId':
                        row['senderId'] ??
                        (row['isMe'] == true
                            ? 'me'
                            : (panel['doc_json'] as Map)['contactId'] ??
                                  'c_lead'),
                  },
              ],
          },
        },
    ];
  }
}

Future<ClassicPlaygroundTarget> prepareClassicPlaygroundSync({
  required ClassicLocalDraft draft,
  required ClassicLocalDraftStore store,
  required String accountId,
  required String? Function() currentAccount,
  Future<ApiResponse> Function(String, {Map<String, dynamic>? body}) post =
      ApiService.post,
  Future<ApiResponse> Function(
        String, {
        Map<String, dynamic>? queryParams,
        bool forceRefresh,
      })
      get =
      ApiService.get,
  ClassicPlaygroundDestination? destination,
}) async {
  final stored = draft.cloudTarget;
  if (stored != null && stored.accountId != accountId) {
    throw StateError(
      'Draf ini sedang dipindahkan ke akun lain. Masuk ke akun tersebut untuk melanjutkan.',
    );
  }
  if ((stored?.seriesId ?? 0) <= 0 && destination != null) {
    await validateClassicPlaygroundDestination(destination, get: get);
    draft = _namespaceDraftCast(draft, destination.episodeNumber);
  }
  var target =
      stored ??
      (
        accountId: accountId,
        seriesId: destination?.seriesId ?? 0,
        episodeId: destination?.episodeId ?? 0,
        ready: false,
      );
  if (target.ready && target.seriesId > 0 && target.episodeId > 0) {
    return target;
  }
  final plan = draft.toCloudSyncPayload();
  final series = plan['series'] as Map<String, dynamic>;

  Future<void> checkpoint() => store.save(
    ClassicLocalDraft(
      title: draft.title,
      aspectRatio: draft.aspectRatio,
      watermarkText: draft.watermarkText,
      characters: draft.characters,
      panels: draft.panels,
      cloudTarget: target,
      importEpisodeNumber: draft.importEpisodeNumber,
    ),
  );

  Future<ApiResponse> send(
    String path,
    Map<String, dynamic> body,
    String fallback,
  ) async {
    if (accountId != currentAccount()) {
      throw StateError(
        'Akun berubah. Masuk ke akun yang sama untuk melanjutkan draf.',
      );
    }
    final result = await post(path, body: body);
    if (!result.success) {
      throw StateError(userMessage(result, fallback: fallback));
    }
    return result;
  }

  int requireId(ApiResponse response, String key, String message) {
    final payload = response.payload;
    final data = payload is Map ? payload[key] ?? payload : null;
    final id = data is Map ? data['id'] : null;
    if (id is! int || id <= 0) throw StateError(message);
    return id;
  }

  await checkpoint();
  if (target.seriesId <= 0) {
    const error = 'Serial belum dibuat. Draf tetap tersimpan. Coba lagi.';
    final result = await send(ApiEndpoints.authorSeries, {
      'title': series['title'],
      'au_type': 'classic',
      'age_rating': '13+',
      'description': 'Draf dari Playground Classic',
      'aspect_ratio': series['aspect_ratio'],
      'watermark_text': series['watermark_text'],
    }, error);
    target = (
      accountId: accountId,
      seriesId: requireId(result, 'series', error),
      episodeId: 0,
      ready: false,
    );
    await checkpoint();
  }
  if (target.episodeId <= 0) {
    const error = 'Episode belum dibuat. Draf tetap tersimpan. Coba lagi.';
    final episodeNumber = draft.importEpisodeNumber ?? 1;
    final episodeTitle = "${series['title']} - Episode $episodeNumber";
    final recovered = await _findEmptyDraftEpisode(
      target.seriesId,
      episodeTitle,
      episodeNumber,
      get,
    );
    final episodeId =
        recovered ??
        requireId(
          await send(ApiEndpoints.authorEpisodes(target.seriesId), {
            'title': episodeTitle,
            'episode_number': episodeNumber,
            'coin_price': 0,
          }, error),
          'episode',
          error,
        );
    target = (
      accountId: accountId,
      seriesId: target.seriesId,
      episodeId: episodeId,
      ready: false,
    );
    await checkpoint();
  }
  for (final character in draft.characters) {
    await send(
      ApiEndpoints.authorClassicCharacters(target.seriesId),
      character,
      'Karakter belum dapat disimpan. Draf tetap tersimpan. Coba lagi.',
    );
  }
  target = (
    accountId: accountId,
    seriesId: target.seriesId,
    episodeId: target.episodeId,
    ready: true,
  );
  await checkpoint();
  return target;
}

List<Map<String, dynamic>> classicPlaygroundList(dynamic data, String key) {
  final value = data is Map ? data[key] : data;
  return value is List
      ? value
            .whereType<Map>()
            .map((row) => row.cast<String, dynamic>())
            .toList()
      : [];
}

Future<void> validateClassicPlaygroundDestination(
  ClassicPlaygroundDestination destination, {
  Future<ApiResponse> Function(
        String, {
        Map<String, dynamic>? queryParams,
        bool forceRefresh,
      })
      get =
      ApiService.get,
}) async {
  if (destination.seriesId <= 0 ||
      destination.episodeNumber <= 0 ||
      (destination.episodeId != null && destination.episodeId! <= 0)) {
    throw StateError('Pilih tujuan draf yang valid.');
  }
  final series = await get(ApiEndpoints.authorSeries, forceRefresh: true);
  if (!series.success ||
      !classicPlaygroundList(series.payload, 'series').any(
        (row) =>
            row['id'] == destination.seriesId && row['au_type'] == 'classic',
      )) {
    throw StateError(
      'Karya tujuan tidak tersedia. Pilih karya Classic milik akun ini.',
    );
  }
  if (destination.episodeId == null) return;
  final episodes = await get(
    ApiEndpoints.authorEpisodes(destination.seriesId),
    forceRefresh: true,
  );
  if (!episodes.success ||
      !classicPlaygroundList(episodes.payload, 'episodes').any(
        (row) =>
            row['id'] == destination.episodeId &&
            row['status']?.toString().toLowerCase() == 'draft',
      )) {
    throw StateError('Pilih episode draf yang belum terbit.');
  }
  final session = await get(
    'author/episodes/${destination.episodeId}/classic-studio',
    forceRefresh: true,
  );
  final data = session.payload;
  if (!session.success ||
      data is! Map ||
      data['panels'] is! List ||
      (data['panels'] as List).isNotEmpty) {
    throw StateError(
      'Episode ini sudah berisi slide. Pilih episode kosong atau buat episode baru agar tulisan lama tetap aman.',
    );
  }
}

ClassicLocalDraft _namespaceDraftCast(
  ClassicLocalDraft draft,
  int episodeNumber,
) {
  final prefix =
      'pg_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}_';
  final keys = <String, String>{};
  for (var i = 0; i < draft.characters.length; i++) {
    final source = draft.characters[i]['char_key'].toString();
    final key =
        '$prefix${i.toRadixString(36)}_${source.substring(0, source.length.clamp(0, 40))}';
    keys[source] = key.substring(0, key.length.clamp(0, 64));
  }
  dynamic remap(dynamic value, [String field = '']) {
    if (value is List) return value.map((item) => remap(item, field)).toList();
    if (value is Map) {
      return {
        for (final entry in value.entries)
          (field == 'participantNameOverrides'
              ? keys[entry.key] ?? entry.key
              : entry.key): remap(
            entry.value,
            entry.key.toString(),
          ),
      };
    }
    return value is String &&
            [
              'contactId',
              'senderId',
              'authorId',
              'participantKeys',
            ].contains(field)
        ? keys[value] ?? value
        : value;
  }

  return ClassicLocalDraft(
    title: draft.title,
    aspectRatio: draft.aspectRatio,
    watermarkText: draft.watermarkText,
    characters: draft.characters
        .map(
          (character) => {
            ...character,
            'char_key': keys[character['char_key']],
          },
        )
        .toList(),
    panels: draft.panels
        .map((panel) => {...panel, 'doc_json': remap(panel['doc_json'])})
        .toList(),
    importEpisodeNumber: episodeNumber,
  );
}

Future<int?> _findEmptyDraftEpisode(
  int seriesId,
  String title,
  int episodeNumber,
  Future<ApiResponse> Function(
    String, {
    Map<String, dynamic>? queryParams,
    bool forceRefresh,
  })
  get,
) async {
  final result = await get(
    ApiEndpoints.authorEpisodes(seriesId),
    forceRefresh: true,
  );
  if (!result.success) return null;
  final candidate = classicPlaygroundList(result.payload, 'episodes')
      .where(
        (row) =>
            row['title'] == title &&
            row['episode_number'] == episodeNumber &&
            row['status']?.toString().toLowerCase() == 'draft',
      )
      .firstOrNull;
  final id = candidate?['id'];
  if (id is! int || id <= 0) return null;
  final session = await get(
    'author/episodes/$id/classic-studio',
    forceRefresh: true,
  );
  final data = session.payload;
  if (!session.success ||
      data is! Map ||
      data['panels'] is! List ||
      (data['panels'] as List).isNotEmpty) {
    return null;
  }
  return id;
}

class ClassicLocalDraftStore {
  static const String storageKey = 'altverse_classic_playground_draft_v2';

  Future<void> save(ClassicLocalDraft draft) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(storageKey, jsonEncode(draft.toJson()))) {
      throw StateError(
        'Perangkat tidak bisa menyimpan draf. Kosongkan ruang lalu coba lagi.',
      );
    }
  }

  Future<ClassicLocalDraft?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return ClassicLocalDraft.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(storageKey);
  }

  Future<void> clearIfUnchanged(ClassicLocalDraft imported) async {
    final current = await load();
    if (current?.cloudTarget == imported.cloudTarget &&
        current?.updatedAt == imported.updatedAt) {
      await clear();
    }
  }
}
