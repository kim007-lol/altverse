import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'api_service.dart';
import 'upload_limits.dart';

/// Layanan pemilih gambar untuk penulis.
///
/// Perubahan penting: kelas ini berhenti merusak kualitas. Versi lama memaksa
/// setiap halaman ke 400x400 px JPEG quality 75 sebelum dikirim — persis
/// sumber "burik" di reader. Kompresi sekarang menjadi tanggung jawab server
/// (backend pkg/media), yang mengecilkan hanya file di atas batas admin dan
/// tidak pernah memperbesar atau mengompresi ulang file yang sudah cukup kecil.
///
/// Peran klien tinggal dua:
///   1. memilih file apa adanya (tanpa imageQuality picker yang lossy), dan
///   2. mengecilkan file yang melebihi plafon *ingest* server supaya masih
///      bisa diunggah lewat jaringan — itu pun dengan kualitas tinggi.
class ImageService {
  static final _picker = ImagePicker();

  /// Penanda file hasil olahan klien, supaya cleanup tidak pernah menghapus
  /// file asli milik penulis.
  static const _tempPrefix = 'up_';

  /// Pilih satu gambar, tanpa kompresi lossy di tahap picker.
  static Future<File?> pickForUpload() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return null;
    return prepare(File(picked.path));
  }

  /// Pilih satu gambar dari galeri, kompres bila melebihi batas ingest, lalu
  /// langsung unggah ke Cloudflare R2 melalui backend dan kembalikan URL publik R2.
  static Future<String?> pickAndUploadToR2() async {
    final file = await pickForUpload();
    if (file == null) return null;
    try {
      final res = await ApiService.uploadMedia(file);
      if (!res.success) return null;
      final payload = res.payload;
      if (payload is Map) {
        final pub = (payload['public_url'] ?? '').toString().trim();
        if (pub.isNotEmpty) return pub;
        final rel = (payload['path'] ?? '').toString().trim();
        if (rel.isNotEmpty) return ApiService.getImageUrl(rel);
      }
      return null;
    } finally {
      cleanupTemp([file]);
    }
  }

  /// Pilih banyak gambar sekaligus (halaman episode).
  static Future<List<File>> pickMultipleForUpload({int maxImages = 20}) async {
    final picked = await _picker.pickMultiImage(limit: maxImages);
    if (picked.isEmpty) return const [];

    final limits = UploadLimits.current;
    final ready = <File>[];
    for (final xfile in picked) {
      try {
        ready.add(await prepare(File(xfile.path), limits: limits));
      } catch (e) {
        debugPrint('[image] lewati ${xfile.path}: $e');
      }
    }
    return ready;
  }

  /// Nama lama tetap tersedia untuk call site lama, tapi tidak lagi merusak
  /// kualitas: ia identik dengan [pickForUpload].
  static Future<File?> pickAndCompress() => pickForUpload();

  /// true bila file harus dikecilkan di perangkat sebelum bisa diunggah.
  static bool needsResize(File file, {bool audio = false, UploadLimits? limits}) {
    final l = limits ?? UploadLimits.current;
    final size = _sizeOf(file);
    return size > l.ingestFor(audio);
  }

  /// Siapkan satu file untuk diunggah.
  ///
  /// File di dalam plafon ingest dikirim utuh — server yang memutuskan hasil
  /// akhir, jadi hanya ada satu generasi kompresi lossy. File di atas plafon
  /// dikecilkan ke `image_max_edge` dengan kualitas tinggi (bukan 75) supaya
  /// tetap tajam sekaligus muat di request body.
  static Future<File> prepare(File file, {UploadLimits? limits}) async {
    final l = limits ?? UploadLimits.current;
    if (!needsResize(file, limits: l)) return file;

    try {
      final dir = await getTemporaryDirectory();
      final stem = p.basenameWithoutExtension(file.path).replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final target = p.join(dir.path, '$_tempPrefix${DateTime.now().millisecondsSinceEpoch}_$stem.jpg');

      // Kualitas lokal sedikit di atas kualitas server: kalau dua-duanya harus
      // mengompresi, kehilangan_detail-nya tetap jauh di bawah kualitas baca.
      final quality = (l.jpegQuality + 6).clamp(85, 95);
      final edge = l.imageMaxEdge < 512 ? 512 : l.imageMaxEdge;

      final result = await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        target,
        quality: quality,
        minWidth: edge,
        minHeight: edge,
        format: CompressFormat.jpeg,
      );

      final compressed = result == null ? null : File(result.path);
      if (compressed == null || !compressed.existsSync()) return file;

      // Kalau hasil olahan justru lebih besar (mis. sumber sudah sangat
      // termampatkan), kirim yang asli.
      if (_sizeOf(compressed) >= _sizeOf(file)) {
        _deleteQuietly(compressed);
        return file;
      }
      return compressed;
    } catch (e) {
      debugPrint('[image] pre-resize gagal, kirim file asli: $e');
      return file;
    }
  }

  /// Hapus hanya file buatan kelas ini; file asli penulis tidak pernah tersentuh.
  static void cleanupTemp(Iterable<File> files) {
    for (final file in files) {
      if (p.basename(file.path).startsWith(_tempPrefix)) _deleteQuietly(file);
    }
  }

  static int _sizeOf(File file) {
    try {
      return file.lengthSync();
    } catch (_) {
      return 0;
    }
  }

  static void _deleteQuietly(File file) {
    try {
      if (file.existsSync()) file.deleteSync();
    } catch (e) {
      debugPrint('[image] gagal menghapus file sementara: $e');
    }
  }

  /// Format ukuran file untuk display
  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
