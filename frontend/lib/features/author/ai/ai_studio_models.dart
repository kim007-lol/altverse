import 'dart:convert';
import 'dart:math';
import '../../../core/services/api_service.dart';

Map<String, dynamic> aiMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
List<dynamic> aiList(dynamic value) =>
    value is List ? List<dynamic>.from(value) : <dynamic>[];
int aiInt(dynamic value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;
Map<String, dynamic> aiCopy(Map<String, dynamic> value) =>
    aiMap(jsonDecode(jsonEncode(value)));

String aiRequestId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final s = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
}

class AiCanvasTicket {
  const AiCanvasTicket(this.accountId, this.generation);
  final String accountId;
  final int generation;
  bool matches(String account, int currentGeneration) =>
      account == accountId && currentGeneration == generation;
}

class AiStudioState {
  AiStudioState._(this.json);
  factory AiStudioState.fromJson(
    dynamic value, {
    required int seriesId,
    required int episodeId,
  }) {
    final json = aiCopy(aiMap(value));
    if (aiInt(aiMap(json['series'])['id']) != seriesId ||
        aiInt(aiMap(json['episode'])['id']) != episodeId) {
      throw const FormatException(
        'Konteks AI tidak cocok dengan seri atau episode ini. Muat ulang panel.',
      );
    }
    return AiStudioState._(json);
  }
  final Map<String, dynamic> json;
  Map<String, dynamic> get capabilities => aiMap(json['capabilities']);
  Map<String, dynamic> get canvas => aiMap(json['canvas']);
  Map<String, dynamic> get memory => aiMap(json['memory']);
  Map<String, dynamic> get session => aiMap(json['session']);
  Map<String, dynamic> get context => aiMap(json['context']);
  Map<String, dynamic> get currentSource => aiMap(context['current_source']);
  Map<String, String> get characterNames => {
    for (final entry in aiMap(canvas['character_names']).entries)
      if (entry.value is String && '${entry.value}'.trim().isNotEmpty)
        entry.key: '${entry.value}',
  };
  Map<String, dynamic> get blueprint => aiMap(session['blueprint']);
  Map<String, dynamic> get proposal => aiMap(session['proposal']);
  bool get canGenerate =>
      capabilities['enabled'] == true &&
      capabilities['configured'] == true &&
      capabilities['available'] != false &&
      capabilities['can_generate'] == true;
  bool get canDigest =>
      capabilities['enabled'] == true &&
      capabilities['configured'] == true &&
      capabilities['available'] != false &&
      (capabilities['can_digest'] ?? capabilities['can_generate']) == true;
  bool get canApply =>
      capabilities['enabled'] == true &&
      capabilities['can_apply'] == true &&
      fingerprint.isNotEmpty;
  String get fingerprint => '${canvas['fingerprint'] ?? ''}';
  int get memoryRevision => aiInt(memory['revision']);
  int get sessionRevision => aiInt(session['revision']);
  String get previousTail => '${context['previous_tail'] ?? ''}';
  bool get needsRecap => context['needs_recap'] == true;
  int get maxNewUnits => canvas.containsKey('max_new_units')
      ? aiInt(canvas['max_new_units']).clamp(0, 12)
      : 12;
  int get maxPromptChars {
    final configured = aiInt(capabilities['max_prompt_chars']);
    return configured > 0 ? configured : 1500;
  }

  int remaining(String kind) =>
      max(0, aiInt(aiMap(aiMap(json['quota'])[kind])['remaining']));
  Map<String, dynamic> get guards => {
    'expected_session_revision': sessionRevision,
    'expected_memory_revision': memoryRevision,
    'expected_canvas_fingerprint': fingerprint,
  };
}

const aiStoryGoals = ['ideas', 'continue', 'plan', 'polish'];

class AiGoalRequest {
  const AiGoalRequest(this.action, this.body);
  final String action;
  final Map<String, dynamic> body;
}

/// Goal selection is local. Only an explicit submission creates this request.
AiGoalRequest? aiGoalRequest(String goal, String brief, {String? targetId}) {
  final message = brief.trim();
  if (message.isEmpty || !aiStoryGoals.contains(goal)) return null;
  if (goal == 'polish') {
    if (targetId == null || targetId.trim().isEmpty) return null;
    return AiGoalRequest('inline-assist', {
      'instruction': message,
      'target_id': targetId,
      'insert_mode': 'append',
    });
  }
  return AiGoalRequest('chat', {
    'message': message,
    if (goal == 'continue' || goal == 'plan') 'intent': 'blueprint',
  });
}

String aiGoalStarter(String goal, {bool english = true}) => switch (goal) {
  'continue' =>
    english
        ? 'Plan the next part from the previous episode ending. Keep established facts and character voices. Ask me if an important detail is missing.'
        : 'Susun kelanjutan dari akhir episode sebelumnya. Pertahankan fakta dan gaya bicara tokoh. Tanyakan bila ada detail penting yang belum jelas.',
  'plan' =>
    english
        ? 'Plan an episode where an unexpected message changes the characters’ plans. Give it a clear opening, growing conflict, and an ending that invites readers to continue.'
        : 'Susun rencana episode ketika pesan tak terduga mengubah rencana tokoh. Buat pembuka yang jelas, konflik bertahap, dan akhir yang membuat pembaca ingin lanjut.',
  'polish' =>
    english
        ? 'Make the dialogue in this selected part feel more natural and emotionally clear. Preserve its events, character traits, and connection to the next part.'
        : 'Buat dialog bagian terpilih lebih alami dan emosinya lebih terasa. Pertahankan kejadian, sifat tokoh, dan sambungannya ke bagian berikutnya.',
  _ =>
    english
        ? 'Help me find three conflict ideas for this episode using the existing characters and story rules. Ask if an important detail is missing.'
        : 'Bantu cari tiga ide konflik untuk episode ini memakai tokoh dan aturan cerita yang sudah ada. Tanyakan bila ada detail penting yang belum jelas.',
};

String aiResolveCharacterLabel(
  String rawKey,
  Map<String, String> characterNames, {
  bool english = false,
  String Function(String key)? fallback,
}) {
  final key = rawKey.trim();
  if (key.isEmpty) return '';
  if (characterNames[key] case final String known when known.trim().isNotEmpty) {
    return known.trim();
  }
  final lower = key.toLowerCase();
  for (final entry in characterNames.entries) {
    final value = entry.value.trim();
    if (value.isEmpty) continue;
    if (entry.key.toLowerCase() == lower || value.toLowerCase() == lower) {
      return value;
    }
  }
  if (const {'me', 'owner', 'self'}.contains(lower)) {
    final ownerName =
        (characterNames['me'] ?? characterNames['owner'] ?? '').trim();
    if (ownerName.isNotEmpty) return ownerName;
    return english ? 'Phone owner' : 'Pemilik ponsel';
  }
  if (const {'them', 'other', 'companion'}.contains(lower)) {
    final contactName =
        (characterNames['them'] ?? characterNames['other'] ?? '').trim();
    if (contactName.isNotEmpty) return contactName;
    return english ? 'Contact' : 'Lawan bicara';
  }
  if (fallback != null) return fallback(key);
  return english ? 'Saved character 1' : 'Tokoh tersimpan 1';
}

class AiDraftPreviewSection {
  const AiDraftPreviewSection(this.title, this.kind, this.lines);
  final String title, kind;
  final List<String> lines;
}

/// Readable presentation only: no model call, draft mutation, or silent line cap.
List<AiDraftPreviewSection> aiDraftPreviewSections(
  dynamic content, {
  Map<String, String> characterNames = const {},
  Map<String, String> sceneNames = const {},
  bool english = true,
}) {
  String tr(String en, String id) => english ? en : id;
  final root = aiMap(content);
  final panels = aiList(root['panels']);
  final nestedScenes = aiMap(aiMap(root['script'])['flow'])['scenes'];
  final scenes = aiList(root['scenes'] ?? nestedScenes);
  final classic = panels.isNotEmpty;
  final units = classic ? panels : scenes;
  final items = units.isEmpty ? <dynamic>[content] : units;
  final sceneTitles = <String, String>{
    ...sceneNames,
    for (var i = 0; i < scenes.length; i++)
      if ('${aiMap(scenes[i])['id'] ?? ''}'.isNotEmpty)
        '${aiMap(scenes[i])['id']}':
            '${aiMap(scenes[i])['title'] ?? ''}'.trim().isEmpty
            ? '${tr('Scene', 'Adegan')} ${i + 1}'
            : '${aiMap(scenes[i])['title']}',
  };
  final anonymousSpeakers = <String, String>{};
  String name(dynamic raw, {bool explicitLabel = false}) {
    if (raw is Map) {
      final value = aiMap(raw);
      final label =
          value['name'] ?? value['display_name'] ?? value['displayName'];
      return label != null
          ? name(label, explicitLabel: true)
          : name(value['key'] ?? value['id']);
    }
    final key = '${raw ?? ''}'.trim();
    if (key.isEmpty) return '';
    return aiResolveCharacterLabel(
      key,
      characterNames,
      english: english,
      fallback: (unresolved) => explicitLabel
          ? unresolved
          : anonymousSpeakers.putIfAbsent(
              unresolved,
              () => '${tr('Character', 'Tokoh')} ${anonymousSpeakers.length + 1}',
            ),
    );
  }

  String destination(dynamic raw) =>
      sceneTitles['${raw ?? ''}'] ?? tr('another scene', 'adegan lain');
  const ignored = {
    'id',
    'panel_uid',
    'panel_id',
    'schema_version',
    'format_version',
    'skin',
    'theme',
    'revision',
    'type',
    'mode',
    'source_kind',
    'sender',
    'senderId',
    'sender_id',
    'senderName',
    'speaker',
    'character_key',
    'characterKey',
    'character',
    'author_id',
    'from',
    'width',
    'height',
    'position',
    'delay_ms',
    'duration_ms',
    'timestamp_ms',
    'cast_refs',
    'checksum',
    'doc_hash',
    'rendered_doc_hash',
  };
  const mediaLabels = {
    'url': ['Media attached', 'Media terlampir'],
    'src': ['Media attached', 'Media terlampir'],
    'r2_key': ['Media attached', 'Media terlampir'],
    'image_url': ['Image attached', 'Gambar terlampir'],
    'imageUrl': ['Image attached', 'Gambar terlampir'],
    'media_url': ['Media attached', 'Media terlampir'],
    'audio_url': ['Audio attached', 'Audio terlampir'],
    'video_url': ['Video attached', 'Video terlampir'],
    'avatar_url': ['Profile photo', 'Foto profil'],
    'background_url': ['Background image', 'Gambar latar'],
    'attachment_url': ['Attachment', 'Lampiran'],
  };
  final sections = <AiDraftPreviewSection>[];
  for (var i = 0; i < items.length; i++) {
    final unit = aiMap(items[i]);
    final lines = <String>[];
    void visit(dynamic value, {bool heading = false}) {
      if (value is List) {
        for (final child in value) {
          visit(child);
        }
        return;
      }
      if (value is String) {
        if (value.trim().isNotEmpty) lines.add(value);
        return;
      }
      if (value is! Map) return;
      final data = aiMap(value);
      final speakerKey =
          data['senderId'] ??
          data['sender_id'] ??
          data['characterKey'] ??
          data['character_key'] ??
          data['sender'] ??
          data['speaker'] ??
          data['character'] ??
          data['from'];
      final knownSpeaker = characterNames.containsKey('$speakerKey');
      final explicitName =
          data['senderName'] ??
          ((data['senderId'] != null || data['sender_id'] != null)
              ? data['sender']
              : null);
      final hasLabel = explicitName is String && explicitName.trim().isNotEmpty;
      final speaker = name(
        knownSpeaker
            ? speakerKey
            : hasLabel
            ? explicitName
            : speakerKey,
        explicitLabel: !knownSpeaker && hasLabel,
      );
      for (final entry in data.entries) {
        final key = entry.key;
        final child = entry.value;
        if (ignored.contains(key) || (heading && key == 'title')) continue;
        if (mediaLabels[key] case final List<String> labels) {
          if (child != null && '$child'.isNotEmpty) {
            lines.add(tr(labels[0], labels[1]));
          }
        } else if (key == 'choices' && child is List) {
          for (final choice in child) {
            final item = aiMap(choice);
            final label = item['text'] ?? item['label'] ?? item['title'] ?? '';
            final target = item['to'] ?? item['next'] ?? item['target'];
            lines.add(
              '${tr('Choice', 'Pilihan')}: $label'
              '${target == null ? '' : ' → ${destination(target)}'}',
            );
            visit({
              for (final e in item.entries)
                if (![
                  'text',
                  'label',
                  'title',
                  'to',
                  'next',
                  'target',
                ].contains(e.key))
                  e.key: e.value,
            });
          }
        } else if (['next', 'to', 'target'].contains(key)) {
          if (child != null && '$child'.isNotEmpty) {
            lines.add('${tr('Next', 'Berikutnya')}: ${destination(child)}');
          }
        } else if (key == 'app' && child is String) {
          lines.add('${tr('App', 'Aplikasi')}: ${child.replaceAll('_', ' ')}');
        } else if ([
          'contact',
          'contact_key',
          'contactId',
          'contact_id',
        ].contains(key)) {
          lines.add('${tr('Contact', 'Lawan bicara')}: ${name(child)}');
        } else if (['point', 'points'].contains(key) && child is num) {
          lines.add('${tr('Points', 'Poin')}: $child');
        } else if (child is String && child.trim().isNotEmpty) {
          lines.add(
            speaker.isNotEmpty &&
                    [
                      'text',
                      'body',
                      'message',
                      'content',
                      'caption',
                    ].contains(key)
                ? '$speaker: $child'
                : child,
          );
        } else {
          visit(child);
        }
      }
    }

    visit(items[i], heading: true);
    final title = '${unit['title'] ?? ''}'.trim();
    final type = '${unit['type'] ?? unit['mode'] ?? ''}';
    final kind = switch (type) {
      'chat' || 'group_chat' => tr('Conversation', 'Percakapan'),
      'call' || 'incoming_call' => tr('Voice call', 'Panggilan suara'),
      'facetime' || 'video_call' => tr('Video call', 'Panggilan video'),
      'choice' => tr('Branching choice', 'Pilihan bercabang'),
      'send_photo' => tr('Send photo', 'Kirim foto'),
      'post_on_x' => tr('Post on X', 'Tulis post X'),
      'write_note' => tr('Write a note', 'Tulis catatan'),
      'note_unlock' => tr('Unlock locked note', 'Buka catatan terkunci'),
      'open_instagram' => 'Instagram',
      'mail' => 'Email',
      'photo' => tr('Photo', 'Foto'),
      'ending' => tr('Story ending', 'Akhir cerita'),
      'blackout' => tr('Screen blackout', 'Layar padam'),
      'youtube' => 'Video',
      'shopee' => tr('Fictional parcel', 'Paket fiktif'),
      'bank' => tr('Fictional bank log', 'Catatan transaksi fiksi'),
      'narration' || 'narasi' || 'text' => tr('Narration', 'Narasi'),
      'image' => tr('Image', 'Gambar'),
      'tweet' || 'post' => tr('Social post', 'Posting sosial'),
      _ => tr('Story part', 'Bagian cerita'),
    };
    if (lines.isNotEmpty || title.isNotEmpty) {
      sections.add(
        AiDraftPreviewSection(
          title.isEmpty
              ? '${classic ? tr('Slide', 'Slide') : tr('Scene', 'Adegan')} ${i + 1}'
              : title,
          kind,
          lines,
        ),
      );
    }
  }
  return sections;
}

class AiStudioJob {
  AiStudioJob.fromJson(dynamic value) : json = aiMap(value);
  final Map<String, dynamic> json;
  String get id => '${json['id'] ?? ''}';
  String get status => '${json['status'] ?? ''}';
  bool get terminal => !['queued', 'running'].contains(status);
  bool get succeeded => status == 'succeeded';
  Map<String, dynamic> get result => aiMap(json['result']);
}

Map<String, dynamic> aiUpdateBeat(
  Map<String, dynamic> blueprint,
  int index,
  Map<String, dynamic> patch,
) {
  final next = aiCopy(blueprint);
  final beats = aiList(next['beats']);
  if (index < 0 || index >= beats.length) return next;
  beats[index] = {...aiMap(beats[index]), ...patch};
  return {...next, 'beats': beats, 'approved': false};
}

Map<String, dynamic> aiMoveBeat(
  Map<String, dynamic> blueprint,
  int from,
  int to,
) {
  final next = aiCopy(blueprint);
  final beats = aiList(next['beats']);
  if (from < 0 || from >= beats.length || to < 0 || to >= beats.length) {
    return next;
  }
  final beat = beats.removeAt(from);
  beats.insert(to, beat);
  return {...next, 'beats': beats, 'approved': false};
}

String aiFailureMessage(ApiResponse response, {bool? english}) {
  final payload = aiMap(response.payload);
  final code = '${payload['code'] ?? aiMap(response.errors)['code'] ?? ''}';
  final useEnglish = english ?? !ApiService.languageCode.startsWith('id');
  if (code == 'canvas_limit_reached') {
    return useEnglish
        ? 'More parts cannot be added because of scene or plan limits. Check your scene count and Author Free/Pro features, or polish an existing part.'
        : 'Belum bisa menambah bagian karena batas adegan atau fitur paket akun. Periksa jumlah adegan dan fitur Author Free/Pro, atau poles bagian yang sudah ada.';
  }
  // Preserve a known numeric validation detail, never arbitrary upstream text.
  final recapLimit = RegExp(
    r'^Ringkasan maksimal ([0-9.]{1,8}) karakter\.$',
  ).firstMatch(response.message.trim());
  if (code == 'needs_recap' && recapLimit != null) {
    return useEnglish
        ? 'Recap must be at most ${recapLimit.group(1)!.replaceAll('.', ',')} characters.'
        : 'Ringkasan maksimal ${recapLimit.group(1)} karakter.';
  }
  const messages = {
    'needs_recap':
        'Lengkapi atau konfirmasi ringkasan episode sebelumnya agar AI tidak menebak alurnya.',
    'source_changed':
        'Sumber cerita berubah. Muat ulang konteks dan periksa ringkasannya lagi.',
    'revision_conflict':
        'Draf, rencana episode, atau ingatan seri sudah berubah. Muat ulang sebelum melanjutkan.',
    'quota_exhausted':
        'Kuota AI hari ini sudah habis. Periksa sisa kuota atau paket Author Pro.',
    'provider_unconfigured':
        'Layanan AI belum dikonfigurasi. Ingatan seri dan ringkasan manual tetap dapat digunakan.',
    'provider_unavailable':
        'Layanan AI sedang sibuk atau menunggu batas pemakaian pulih. Coba lagi nanti; draf tetap aman.',
    'not_found':
        'Episode atau proses AI tidak ditemukan. Kembali ke seri milikmu lalu buka ulang Studio.',
    'forbidden': 'Kamu tidak memiliki akses ke bantuan AI untuk episode ini.',
    'unauthorized': 'Sesimu sudah berakhir. Masuk lagi untuk melanjutkan.',
    'provider_timeout':
        'AI belum selesai merespons. Periksa pekerjaan yang berjalan sebelum mencoba lagi.',
    'provider_refused':
        'Permintaan ini belum dapat diproses AI. Ubah instruksi lalu coba kembali.',
    'incomplete_output':
        'Jawaban AI terhenti sebelum selesai. Drafmu belum diubah. Coba minta perubahan yang lebih singkat.',
    'invalid_output':
        'Hasil AI belum memenuhi aturan Studio. Kanvas belum diubah; coba revisi rencana episode.',
    'job_active':
        'Masih ada pekerjaan AI yang berjalan. Tunggu atau batalkan dahulu.',
    'attachment_expired':
        'Lampiran privat sudah kedaluwarsa. Unggah ulang screenshot yang diperlukan.',
    'attachment_limit':
        'Batas screenshot privat tercapai: maksimal 5 aktif per episode dan 20 per akun selama 24 jam. Gunakan gambar yang sudah diunggah atau coba lagi nanti.',
    'context_too_large':
        'Konteks terlalu panjang. Ringkas catatan atau pilih bagian cerita yang relevan.',
    'feature_disabled':
        'AI sedang dinonaktifkan. Ingatan seri dan ringkasan manual tetap tersedia.',
  };
  const englishMessages = {
    'needs_recap':
        'Review and confirm the previous episode recap so AI does not guess its story.',
    'source_changed':
        'The story source changed. Reload the context and review its recap again.',
    'revision_conflict':
        'The draft, episode plan, or series memory changed. Reload before continuing.',
    'quota_exhausted':
        'Today’s AI budget is used up. Check the remaining budget or Author Pro options.',
    'provider_unconfigured':
        'AI is not configured yet. You can still use series memory and manual recaps.',
    'provider_unavailable':
        'AI is busy or waiting for its usage limit to recover. Try later; your draft is safe.',
    'not_found':
        'The episode or AI job was not found. Return to your series and reopen Studio.',
    'forbidden': 'You do not have access to AI help for this episode.',
    'unauthorized': 'Your session ended. Sign in again to continue.',
    'provider_timeout':
        'AI has not finished responding. Check the running job before trying again.',
    'provider_refused':
        'AI could not process this request. Revise your instructions and try again.',
    'incomplete_output':
        'The AI reply stopped before completion. Your draft has not changed. Try requesting a shorter change.',
    'invalid_output':
        'The result does not meet Studio’s story rules. Your draft has not changed; revise the episode plan.',
    'job_active': 'An AI job is still running. Wait for it or cancel it first.',
    'attachment_expired':
        'The private attachment expired. Upload the required screenshots again.',
    'attachment_limit':
        'The private screenshot limit is reached: 5 active per episode and 20 per account in 24 hours. Use existing uploads or try later.',
    'context_too_large':
        'The story context is too long. Shorten notes or select the relevant story part.',
    'feature_disabled':
        'AI is currently turned off. Series memory and manual recaps remain available.',
  };
  final known = useEnglish ? englishMessages[code] : messages[code];
  if (known != null) return known;
  if (response.statusCode == 429) {
    return useEnglish
        ? 'Too many requests. Wait a moment before trying again; your draft is safe.'
        : 'Terlalu banyak permintaan. Tunggu sebentar sebelum mencoba lagi; drafmu tetap aman.';
  }
  return useEnglish
      ? 'The request did not complete. Check the connection and try again; your draft is safe.'
      : 'Permintaan belum berhasil. Periksa koneksi lalu coba lagi; drafmu tetap aman.';
}

List<String> aiPreviewLines(dynamic content, {int limit = 80}) {
  final lines = <String>[];
  void visit(dynamic value) {
    if (lines.length >= limit) return;
    if (value is List) {
      for (final item in value) {
        visit(item);
      }
    }
    if (value is Map) {
      for (final entry in value.entries) {
        if ([
              'title',
              'description',
              'text',
              'body',
              'caption',
              'label',
              'narration',
            ].contains('${entry.key}') &&
            entry.value is String) {
          final text = '${entry.value}'.trim();
          if (text.isNotEmpty) lines.add(text);
        } else if (entry.value is Map || entry.value is List) {
          visit(entry.value);
        }
        if (lines.length >= limit) return;
      }
    }
  }

  visit(content);
  return lines;
}
