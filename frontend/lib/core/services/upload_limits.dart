import 'package:flutter/foundation.dart';

import '../constants/api_endpoints.dart';
import 'api_service.dart';

/// Batas unggah + kebijakan kompresi yang berlaku di server.
///
/// Angkanya milik admin (sys_settings, diubah lewat dashboard) dan dilaporkan
/// ulang oleh GET /author/uploads/limits, jadi klien tidak pernah menaruh
/// konstanta sendiri — dulu klien hardcode "10MB" dan "400px" sementara server
/// membolehkan hal lain, dan hasil akhirnya halaman jadi burik.
///
/// Nilai default di bawah ini sengaja sama dengan DefaultPolicy() di backend,
/// supaya editor tetap bisa memvalidasi sebelum limits pertama berhasil diambil.
class UploadLimits {
  const UploadLimits({
    this.maxImageBytes = 8 * 1024 * 1024,
    this.maxAudioBytes = 12 * 1024 * 1024,
    this.ingestImageBytes = 32 * 1024 * 1024,
    this.ingestAudioBytes = 48 * 1024 * 1024,
    this.imageMaxEdge = 2048,
    this.jpegQuality = 88,
    this.audioMaxSeconds = 600,
    this.audioBitrateKbps = 128,
    this.compressEnabled = true,
    this.audioTranscodeReady = false,
    this.imageFormats = const ['jpg', 'jpeg', 'png', 'webp', 'gif', 'avif'],
    this.audioFormats = const ['mp3', 'm4a', 'aac', 'ogg', 'wav'],
    this.maxPagesPerEpisode = 100,
    this.maxPagesPerSelection = 20,
    this.loadedFromServer = false,
  });

  /// Plafon hasil akhir di R2, setelah server mengompresi.
  final int maxImageBytes;
  final int maxAudioBytes;

  /// Plafon body request. Lebih besar dari plafon simpan karena penulis boleh
  /// mengunggah PNG 25 MB yang nanti dikecilkan server, bukan ditolak.
  final int ingestImageBytes;
  final int ingestAudioBytes;

  final int imageMaxEdge;
  final int jpegQuality;
  final int audioMaxSeconds;
  final int audioBitrateKbps;

  /// Mati = server menyimpan file apa adanya (tetap dibatasi & disniff).
  final bool compressEnabled;

  /// false bila backend tidak punya ffmpeg: musik tetap diterima, hanya tidak
  /// ditranscode, jadi batas durasi tidak bisa ditegakkan.
  final bool audioTranscodeReady;

  final List<String> imageFormats;
  final List<String> audioFormats;
  final int maxPagesPerEpisode;
  final int maxPagesPerSelection;
  final bool loadedFromServer;

  static UploadLimits? _cached;

  /// Nilai terakhir dari server, atau default backend bila belum pernah sukses.
  static UploadLimits get current => _cached ?? const UploadLimits();

  int ingestFor(bool audio) => audio ? ingestAudioBytes : ingestImageBytes;
  int storedFor(bool audio) => audio ? maxAudioBytes : maxImageBytes;

  /// true bila file masih bisa dikirim ke backend; di atas ini klien wajib
  /// mengecilkan lebih dulu (server akan menolak body-nya).
  bool canSend(bool audio, int bytes) => bytes <= ingestFor(audio);

  /// Ekstensi yang diterima, untuk dipakai FilePicker.allowedExtensions.
  List<String> acceptedExtensions({bool audio = false}) =>
      audio ? audioFormats : imageFormats;

  static UploadLimits fromMap(Map<dynamic, dynamic> map) {
    int readInt(String key, int fallback) {
      final v = map[key];
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? fallback;
      return fallback;
    }

    bool readBool(String key, bool fallback) {
      final v = map[key];
      if (v is bool) return v;
      return fallback;
    }

    List<String> readList(String key, List<String> fallback) {
      final v = map[key];
      if (v is List && v.isNotEmpty) return v.map((e) => e.toString()).toList();
      return fallback;
    }

    const d = UploadLimits();
    final imageMb = readInt('max_image_mb', 0);
    final audioMb = readInt('max_audio_mb', 0);
    return UploadLimits(
      maxImageBytes: readInt('max_image_bytes', imageMb > 0 ? imageMb * 1024 * 1024 : d.maxImageBytes),
      maxAudioBytes: readInt('max_audio_bytes', audioMb > 0 ? audioMb * 1024 * 1024 : d.maxAudioBytes),
      ingestImageBytes: readInt('ingest_image_bytes', d.ingestImageBytes),
      ingestAudioBytes: readInt('ingest_audio_bytes', d.ingestAudioBytes),
      imageMaxEdge: readInt('image_max_edge', d.imageMaxEdge),
      jpegQuality: readInt('image_jpeg_quality', d.jpegQuality),
      audioMaxSeconds: readInt('audio_max_seconds', d.audioMaxSeconds),
      audioBitrateKbps: readInt('audio_bitrate_kbps', d.audioBitrateKbps),
      compressEnabled: readBool('compress_enabled', d.compressEnabled),
      audioTranscodeReady: readBool('audio_transcode_ready', d.audioTranscodeReady),
      imageFormats: readList('image_formats', d.imageFormats),
      audioFormats: readList('audio_formats', d.audioFormats),
      maxPagesPerEpisode: readInt('max_pages_per_episode', d.maxPagesPerEpisode),
      maxPagesPerSelection: readInt('max_pages_per_selection', d.maxPagesPerSelection),
      loadedFromServer: true,
    );
  }

  /// Ambil batas terbaru dari server. Kegagalan jaringan tidak pernah memblokir
  /// editor: nilai cached/default tetap dipakai dan server tetap memvalidasi.
  static Future<UploadLimits> refresh() async {
    try {
      final response = await ApiService.get(ApiEndpoints.authorUploadLimits);
      final payload = response.payload;
      if (response.success && payload is Map) {
        _cached = fromMap(payload);
        return _cached!;
      }
    } catch (e) {
      debugPrint('[limits] gagal mengambil batas upload: $e');
    }
    return current;
  }

  static void clearCache() => _cached = null;
}
