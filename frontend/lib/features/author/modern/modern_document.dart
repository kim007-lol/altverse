import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

typedef ModernDocumentIssue = ({
  String message,
  int step,
  String? section,
  String? sceneId,
});

Map<String, dynamic> modernMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.map((k, v) => MapEntry(k.toString(), v));
  if (value is String) {
    try {
      return modernMap(jsonDecode(value));
    } catch (_) {}
  }
  return <String, dynamic>{};
}

List<dynamic> modernList(dynamic value) => value is List ? value : <dynamic>[];
String modernFirstText(Iterable<dynamic> values) {
  for (final value in values) {
    if (value is String && value.trim().isNotEmpty) return value;
  }
  return '';
}

String modernScenePhoto(Map<String, dynamic> scene) =>
    modernFirstText([scene['photo'], scene['image_url']]).trim();

String modernTranscript(dynamic value) => value is String
    ? value
    : modernList(value)
          .map((line) => line is String ? line : modernMap(line)['text'] ?? '')
          .where((line) => '$line'.trim().isNotEmpty)
          .join('\n');

String? modernMediaIssue(dynamic raw) {
  if (raw is! String || raw.trim().isEmpty) return null;
  final value = raw.trim();
  if (value.toLowerCase().startsWith('http:')) {
    return 'Gunakan tautan HTTPS agar media cerita dapat dibuka dengan aman.';
  }
  if (!value.toLowerCase().startsWith('https:')) return null;
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
    return 'Tautan media tidak valid.';
  }
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
  if (host == 'localhost' ||
      host.endsWith('.localhost') ||
      host.endsWith('.local') ||
      RegExp(
        r'^(127\.|10\.|0\.|192\.168\.|169\.254\.|172\.(1[6-9]|2\d|3[01])\.)',
      ).hasMatch(host) ||
      host == '::1' ||
      host == '::' ||
      (host.contains(':') && RegExp(r'^(fc|fd|fe[89ab])').hasMatch(host))) {
    return 'Gunakan tautan media publik, bukan alamat jaringan internal.';
  }
  if ([
        'altverse.web.id',
        'admin.altverse.web.id',
        'api.altverse.web.id',
      ].contains(host) &&
      !(host == 'api.altverse.web.id' &&
          uri.path.startsWith('/api/v1/images/'))) {
    return 'Tautan halaman Altverse bukan media cerita. Unggah media atau gunakan URL media langsung.';
  }
  return null;
}

String modernAppStatusKey(String id, Map<String, dynamic> device) {
  const aliases = {
    'messages': 'imessage',
    'x': 'social',
    'safari': 'browser',
    'kakaotalk': 'kakao',
  };
  final main = modernFirstText([device['chat_app'], 'whatsapp']);
  final normalized = aliases[id] ?? id;
  return normalized == (aliases[main] ?? main) ? 'chat' : normalized;
}

String modernAppStatus(Map<String, dynamic> phone, String id) {
  final statuses = modernMap(phone['app_status']);
  final device = modernMap(phone['device']);
  final key = modernAppStatusKey(id, device);
  final legacyKey = const {
    'chat': 'messages',
    'social': 'x',
    'browser': 'safari',
    'kakao': 'kakaotalk',
  }[key];
  final primaryChat = modernFirstText([device['chat_app'], 'whatsapp']);
  final status = modernFirstText([
    statuses[key],
    statuses[id],
    statuses[legacyKey],
    if (key == 'chat') statuses[primaryChat],
  ]);
  return status == 'hidden' || status == 'locked' ? status : 'active';
}

bool modernAppHidden(Map<String, dynamic> phone, String id) {
  final device = modernMap(phone['device']);
  final key = modernAppStatusKey(id, device);
  return modernAppStatus(phone, id) == 'hidden' ||
      modernList(modernMap(device['home_screen'])['hidden'])
          .whereType<String>()
          .any((other) => modernAppStatusKey(other, device) == key);
}

Map<String, dynamic> modernUpdateAppStatus(
  Map<String, dynamic> phone,
  String id,
  String status,
) {
  final device = modernMap(phone['device']);
  final key = modernAppStatusKey(id, device);
  final statuses = {...modernMap(phone['app_status']), key: status};
  final home = modernMap(device['home_screen']);
  final hidden = modernList(
    home['hidden'],
  ).where((other) => modernAppStatusKey('$other', device) != key).toList();
  return {
    ...modernCopy(phone),
    'app_status': statuses,
    'device': {
      ...device,
      'home_screen': {...home, 'hidden': hidden},
    },
  };
}

Map<String, dynamic> modernCopy(dynamic value) =>
    modernMap(jsonDecode(jsonEncode(modernMap(value))));
String modernId(String prefix) =>
    '${prefix}_${DateTime.now().microsecondsSinceEpoch}';
String modernClock(dynamic minute) {
  final value = (int.tryParse('${minute ?? 0}') ?? 0).clamp(0, 1439);
  return '${(value ~/ 60).toString().padLeft(2, '0')}:${(value % 60).toString().padLeft(2, '0')}';
}

/// The raw document is the source of truth. Editors patch individual fields,
/// never serialize a typed subset over a richer document.
class ModernDocument {
  ModernDocument(Map<String, dynamic> value) : json = modernCopy(value) {
    final endings = modernMap(flow['endings']);
    for (final scene in scenes) {
      if (scene['transcript'] is List) {
        scene['transcript'] = modernTranscript(scene['transcript']);
      }
      if (['ending', 'blackout'].contains(scene['type']) &&
          endings.containsKey(scene['id'])) {
        final metadata = modernMap(endings.remove(scene['id']));
        for (final entry in metadata.entries) {
          scene.putIfAbsent(entry.key, () => entry.value);
        }
        if (modernFirstText([scene['title']]).isEmpty) {
          scene['title'] = metadata['title'];
        }
        if (modernFirstText([scene['text']]).isEmpty) {
          scene['text'] = metadata['summary'];
        }
      }
    }
  }
  final Map<String, dynamic> json;
  factory ModernDocument.fromLegacy(
    dynamic phoneRaw,
    dynamic scriptRaw, {
    dynamic characters,
    String title = '',
  }) {
    final phone = modernCopy(phoneRaw);
    final script = modernCopy(scriptRaw);
    if (phone['format_version'] != 2) {
      final device = modernMap(phone['device']);
      const fields = {
        'phone_owner': 'owner',
        'story_date': 'start_date',
        'wallpaper_url': 'wallpaper_url',
        'passcode': 'passcode',
        'passcode_clue': 'passcode_clue',
        'appearance': 'appearance',
        'chat_app': 'chat_app',
        'secondary_chat_app': 'secondary_chat_app',
        'allow_reader_name': 'allow_reader_name',
        'city': 'city',
        'weather_temp': 'weather_temp',
        'weather_cond': 'weather_cond',
        'home_screen': 'home_screen',
        'unread': 'unread',
      };
      for (final field in fields.entries) {
        if (phone.containsKey(field.key)) {
          device[field.value] = phone[field.key];
        }
      }
      if (phone['story_clock'] is String) {
        final pieces = (phone['story_clock'] as String).split(':');
        if (pieces.length == 2) {
          device['start_minute'] =
              (int.tryParse(pieces[0]) ?? 0) * 60 +
              (int.tryParse(pieces[1]) ?? 0);
        }
      }
      if (phone['wallpaper_url'] != null) {
        device['wallpapers'] = [phone['wallpaper_url']];
      }
      final apps = modernMap(phone['apps']);
      for (final field in {
        'instagram_posts': 'instagram',
        'x_posts': 'social',
        'notes': 'notes',
        'photos': 'photos',
      }.entries) {
        if (!phone.containsKey(field.key) || apps.containsKey(field.value)) {
          continue;
        }
        apps[field.value] =
            field.value == 'instagram' || field.value == 'social'
            ? {'posts': phone[field.key]}
            : phone[field.key];
      }
      phone['device'] = device;
      phone['apps'] = apps;
      phone['format_version'] = 2;
    }
    if (characters != null) {
      final normalizedCast = canonicalModernCast(characters);
      if (modernCast(normalizedCast).isNotEmpty) {
        phone['characters'] = normalizedCast;
      }
    }
    if (phone['characters'] is List) {
      phone['characters'] = canonicalModernCast(phone['characters']);
    }
    phone.putIfAbsent('meta', () => {'title': title});
    script['format_version'] = 2;
    return ModernDocument({
      'format_version': 2,
      'phone': phone,
      'script': script,
    });
  }
  Map<String, dynamic> get phone => modernMap(json['phone']);
  Map<String, dynamic> get script => modernMap(json['script']);
  Map<String, dynamic> get device => modernMap(phone['device']);
  Map<String, dynamic> get apps => modernMap(phone['apps']);
  Map<String, dynamic> get flow => modernMap(script['flow']);
  List<Map<String, dynamic>> get scenes =>
      modernList(flow['scenes']).map(modernMap).toList();
  List<Map<String, dynamic>> get cast => modernCast(phone['characters']);
  ModernDocument copy() => ModernDocument(json);
  void setPhone(String key, dynamic value) {
    phone[key] = value;
    json['phone'] = phone;
  }

  void setScript(String key, dynamic value) {
    script[key] = value;
    json['script'] = script;
  }

  List<String> validate({bool forPublish = false}) =>
      issues(forPublish: forPublish).map((issue) => issue.message).toList();

  List<ModernDocumentIssue> issues({bool forPublish = false}) {
    final errors = <ModernDocumentIssue>[];
    void detail(String message, [String section = 'Perangkat']) => errors.add((
      message: message,
      step: 0,
      section: section,
      sceneId: null,
    ));
    void story(String message, [String? sceneId]) => errors.add((
      message: message,
      step: 2,
      section: 'Adegan',
      sceneId: sceneId,
    ));
    const mediaKeys = {
      'url',
      'image',
      'image_url',
      'photo',
      'avatar',
      'avatar_url',
      'audio_url',
      'video_url',
      'playlist_url',
      'wallpaper_url',
      'media_url',
    };
    void scanMedia(dynamic value, [String? sceneId]) {
      if (value is List) {
        for (final row in value) {
          scanMedia(row, sceneId);
        }
      }
      if (value is! Map) return;
      for (final entry in value.entries) {
        final issue = mediaKeys.contains(entry.key)
            ? modernMediaIssue(entry.value)
            : null;
        if (issue != null) {
          story(
            issue,
            sceneId ?? (value['id'] is String ? value['id'] as String : null),
          );
        }
        scanMedia(
          entry.value,
          sceneId ?? (value['id'] is String ? value['id'] as String : null),
        );
      }
    }

    scanMedia(phone);
    scanMedia(script);
    final rawPin = device['passcode'];
    final pin = '${rawPin ?? ''}';
    if (rawPin != null &&
        (rawPin is! String ||
            !(forPublish
                    ? RegExp(r'^(?:[0-9]{4,8})?$')
                    : RegExp(r'^[0-9]{0,8}$'))
                .hasMatch(pin))) {
      detail('Kode buka harus 4 sampai 8 digit angka.');
    }
    final minute = device['start_minute'];
    if (minute != null && (minute is! int || minute < 0 || minute > 1439)) {
      detail('Jam cerita belum benar. Pilih waktu antara 00:00 dan 23:59.');
    }
    final home = modernMap(device['home_screen']);
    if (modernList(home['apps']).length > 12) {
      detail('Layar utama maksimal 12 aplikasi.', 'Layar utama');
    }
    if (modernList(home['dock']).length > 4) {
      detail('Bilah bawah maksimal 4 aplikasi.', 'Layar utama');
    }
    final placed = <String>{};
    for (final zone in ['apps', 'dock', 'hidden']) {
      for (final raw in modernList(home[zone])) {
        final id = '$raw';
        final normalized = id == 'chat'
            ? '${device['chat_app'] ?? 'whatsapp'}'
            : const {
                    'messages': 'imessage',
                    'x': 'social',
                    'safari': 'browser',
                    'kakaotalk': 'kakao',
                  }[id] ??
                  id;
        if (!placed.add(normalized)) {
          detail(
            'Aplikasi $id tercantum di lebih dari satu posisi.',
            'Layar utama',
          );
        }
      }
    }
    final ids = <String>{};
    for (final scene in scenes) {
      final id = '${scene['id'] ?? ''}';
      if (id.trim().isEmpty || !ids.add(id)) {
        story(
          'Ada adegan tanpa identitas atau tersalin dua kali. Buka Tulis cerita lalu buat ulang adegan tersebut.',
        );
      }
    }
    final endingIds = modernMap(
      flow['endings'] ?? script['endings'],
    ).keys.toSet();
    if (forPublish && scenes.isEmpty) {
      story('Tambahkan minimal satu adegan sebelum menerbitkan.');
    }
    final start = modernFirstText([flow['start']]);
    if (start.isNotEmpty && !ids.contains(start)) {
      story('Pilih adegan pembuka yang tersedia.');
    }
    for (final scene in scenes) {
      final id = modernFirstText([scene['id']]);
      void sceneIssue(String message) => story(message, id);
      final name = '${scene['title'] ?? ''}'.trim().isEmpty
          ? 'Adegan ${scenes.indexOf(scene) + 1}'
          : '${scene['title']}';
      final next = '${scene['next'] ?? ''}';
      if (next.isNotEmpty && !ids.contains(next) && !endingIds.contains(next)) {
        sceneIssue(
          '$name: tujuan berikutnya belum tersedia. Pilih kembali Adegan berikutnya.',
        );
      }
      final sceneType = '${scene['type'] ?? 'chat'}';
      final messageText = modernFirstText([
        scene['text'],
        scene['dialogue'],
        scene['content'],
      ]);
      final hasMessages = modernList(scene['messages'])
          .map(modernMap)
          .any(
            (message) => modernFirstText([
              message['text'],
              message['media_url'],
            ]).isNotEmpty,
          );
      if (['call', 'incoming_call', 'facetime'].contains(sceneType) &&
          !hasMessages &&
          modernFirstText([
            messageText,
            scene['transcript'],
            scene['audio_url'],
            scene['video_url'],
          ]).isEmpty) {
        sceneIssue(
          '$name: isi dialog panggilan atau tambahkan media panggilan.',
        );
      }
      if (['photo', 'send_photo', 'image'].contains(sceneType) &&
          modernScenePhoto(scene).isEmpty) {
        sceneIssue('$name: pilih foto terlebih dahulu.');
      }
      if (forPublish &&
          ['chat', 'linear'].contains(sceneType) &&
          !hasMessages &&
          messageText.isEmpty) {
        sceneIssue('$name masih kosong. Tambahkan minimal satu pesan.');
      }
      final choices = modernList(scene['choices']);
      if (['choice', 'reply_choices'].contains(scene['type']) &&
          choices.isEmpty) {
        sceneIssue('$name harus punya minimal satu pilihan.');
      }
      for (var i = 0; i < choices.length; i++) {
        final choice = modernMap(choices[i]);
        final label = 'Pilihan ${i + 1} di $name';
        if (modernFirstText([choice['text']]).isEmpty) {
          sceneIssue(
            '$label belum memiliki teks pilihan. Tulis balasan yang akan dilihat pembaca.',
          );
        }
        if (!ids.contains(choice['to']) && !endingIds.contains(choice['to'])) {
          sceneIssue(
            '$label belum punya tujuan. Pilih adegan atau akhir cerita.',
          );
        }
      }
    }
    return errors;
  }
}

Map<String, dynamic> canonicalModernCast(dynamic source) {
  if (source is String) {
    try {
      source = jsonDecode(source);
    } catch (_) {
      return <String, dynamic>{};
    }
  }
  if (source is Map) return modernCopy(source);
  final input = modernList(source);
  final people = <Map<String, dynamic>>[
    for (var i = 0; i < input.length; i++)
      {
        ...modernMap(input[i]),
        'id':
            modernMap(input[i])['id'] ??
            modernMap(input[i])['name'] ??
            'person_$i',
      },
  ];
  final owner = people.where((c) => c['role'] == 'owner').firstOrNull;
  final companion = people.where((c) => c['role'] == 'companion').firstOrNull;
  return {
    'owner': ?owner,
    'companion': ?companion,
    'people': [
      for (final person in people)
        if (person['id'] != owner?['id'] && person['id'] != companion?['id'])
          person,
    ],
    'display': {
      for (final person in people)
        '${person['id'] ?? person['name']}': person['name'],
    },
  };
}

List<Map<String, dynamic>> modernCast(dynamic raw) {
  if (raw is String) {
    try {
      raw = jsonDecode(raw);
    } catch (_) {
      return [];
    }
  }
  if (raw is List) {
    return raw.map(modernMap).where((c) => c.isNotEmpty).toList();
  }
  final map = modernMap(raw);
  final result = <Map<String, dynamic>>[];
  for (final role in ['owner', 'companion']) {
    final c = modernMap(map[role]);
    if (c.isNotEmpty) result.add({...c, 'role': role});
  }
  result.addAll(modernList(map['people']).map(modernMap));
  if (result.isEmpty) {
    for (final entry in modernMap(map['display']).entries) {
      result.add({
        'id': entry.key,
        'name': entry.value,
        'avatar': modernMap(map['avatars'])[entry.key] ?? '',
      });
    }
  }
  return result;
}

/// A read-only compatibility projection; never save this view as the author doc.
Map<String, dynamic> modernReaderPhone(dynamic raw, {dynamic characters}) {
  final phone = modernCopy(raw);
  final d = modernMap(phone['device']);
  final apps = modernMap(phone['apps']);
  final home = modernMap(d['home_screen'] ?? phone['home_screen']);
  final status = {...modernMap(phone['app_status'])};
  for (final id in modernList(home['hidden'])) {
    status['$id'] = 'hidden';
  }
  final cast = modernCast(characters ?? phone['characters']);
  return {
    ...phone,
    if (d.containsKey('start_minute'))
      'story_clock': modernClock(d['start_minute']),
    if (d.containsKey('start_date')) 'story_date': d['start_date'],
    for (final entry in {
      'owner': 'phone_owner',
      'city': 'city',
      'chat_app': 'chat_app',
      'secondary_chat_app': 'secondary_chat_app',
      'allow_reader_name': 'allow_reader_name',
      'passcode': 'passcode',
      'passcode_clue': 'passcode_clue',
      'appearance': 'appearance',
      'weather_temp': 'weather_temp',
      'weather_cond': 'weather_cond',
    }.entries)
      if (d.containsKey(entry.key)) entry.value: d[entry.key],
    if (modernList(d['wallpapers']).isNotEmpty)
      'wallpaper_url': modernList(d['wallpapers']).first,
    'home_screen': home,
    'app_status': status,
    'characters': cast,
    if (apps.containsKey('instagram'))
      'instagram_posts': modernMap(apps['instagram'])['posts'] ?? [],
    if (apps.containsKey('social'))
      'x_posts': modernMap(apps['social'])['posts'] ?? [],
    if (apps.containsKey('notes')) 'notes': apps['notes'],
    if (apps.containsKey('photos'))
      'photos': apps['photos'] is List
          ? apps['photos']
          : modernMap(apps['photos'])['sections'] ?? [],
  };
}

class ModernDraftStore {
  ModernDraftStore(this.accountId, this.episodeId);
  final String accountId;
  final int episodeId;
  String get key =>
      'modern_draft_v2_${Uri.encodeComponent(accountId)}_$episodeId';
  Future<void> save(ModernDocument document, int revision) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      key,
      jsonEncode({
        'document': document.json,
        'revision': revision,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }),
    );
  }

  Future<Map<String, dynamic>?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    return raw == null ? null : modernMap(raw);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  Future<void> keepRecoveryCopy() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw != null) {
      await prefs.setString(
        '${key}_recovery_${DateTime.now().millisecondsSinceEpoch}',
        raw,
      );
    }
  }
}
