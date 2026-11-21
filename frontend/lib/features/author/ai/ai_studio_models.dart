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

String aiFailureMessage(ApiResponse response) {
  final payload = aiMap(response.payload);
  final code = '${payload['code'] ?? aiMap(response.errors)['code'] ?? ''}';
  if (['invalid_output', 'needs_recap', 'context_too_large'].contains(code) &&
      response.message.trim().isNotEmpty) {
    return response.message;
  }
  const messages = {
    'needs_recap':
        'Lengkapi atau konfirmasi ringkasan episode sebelumnya agar AI tidak menebak alurnya.',
    'source_changed':
        'Sumber cerita berubah. Muat ulang konteks dan periksa ringkasannya lagi.',
    'revision_conflict':
        'Draf, blueprint, atau ingatan seri sudah berubah. Muat ulang sebelum melanjutkan.',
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
        'Hasil AI belum memenuhi aturan Studio. Kanvas belum diubah; coba revisi blueprint.',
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
  return messages[code] ??
      (response.message.trim().isEmpty
          ? 'Permintaan belum berhasil. Periksa koneksi lalu coba lagi.'
          : response.message);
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
