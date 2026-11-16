import 'package:flutter/foundation.dart';
import '../services/api_service.dart';

/// Kalimat umum yang dipakai setiap kali tidak ada pesan yang lebih spesifik.
const String kGenericErrorMessage = 'Terjadi kesalahan. Coba lagi ya.';

/// Pesan yang aman ditampilkan ke pengguna untuk sebuah kegagalan request.
///
/// Aturan produk: tidak ada fallback yang boleh menampilkan kode error atau
/// teks teknis. Pesan dari server hanya diteruskan untuk error 4xx - di rentang
/// itu isinya keterangan yang bisa ditindaklanjuti pengguna (mis. "Minimal
/// penarikan 1000 coin"). Selain itu dipakai kalimat umum, sedangkan detail
/// aslinya tetap dicatat lewat [debugPrint] untuk keperluan pengembangan.
String userMessage(ApiResponse res, {String fallback = kGenericErrorMessage}) {
  final status = res.statusCode ?? 0;
  final message = res.message.trim();
  debugPrint('[api] $status $message');

  if (status >= 400 && status < 500 && message.isNotEmpty && !_looksTechnical(message)) {
    return message;
  }
  return fallback;
}

/// Kata yang menandakan pesan itu ditujukan untuk developer, bukan pengguna.
/// Server idealnya tidak pernah mengirim ini, tapi jaring pengaman di sini
/// memastikan UI tetap tidak pernah menampilkan teks teknis.
const _technicalHints = [
  'invalid',
  'failed',
  'failure',
  'error',
  'not found',
  'unknown',
  'undefined',
  'exception',
  'null',
  'sql',
  'timeout',
  'unauthorized',
  'forbidden',
  'bad request',
];

bool _looksTechnical(String message) {
  final lower = message.toLowerCase();
  return _technicalHints.any(lower.contains);
}

/// Pesan untuk kegagalan tak terduga (timeout, jaringan putus, parsing).
/// Detail teknis sengaja tidak pernah dikembalikan ke UI.
String errorMessage(Object error, {String fallback = kGenericErrorMessage}) {
  debugPrint('[error] $error');
  return fallback;
}