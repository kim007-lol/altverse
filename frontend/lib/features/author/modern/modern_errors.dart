import '../../../core/services/api_service.dart';
import '../../../core/utils/user_message.dart';

bool isAuthorProRestrictionMessage(String message) => RegExp(
  r'^(Akun gratis dibatasi\b|Akun Free Author hanya\b|Audio panggilan telepon kustom memerlukan akun Author Pro\b|Aplikasi chat kedua memerlukan akun Author Pro\b|Penjadwalan rilis episode otomatis khusus\b|Rentang analitik 30 dan 90 hari khusus\b|Ekspor laporan CSV analitik khusus\b)',
  caseSensitive: false,
).hasMatch(message.trim());

String modernAuthorError(
  ApiResponse response, {
  String action = 'menyimpan cerita',
}) {
  switch (response.statusCode) {
    case 400:
      return 'Data cerita belum bisa dibaca. Periksa isian lalu coba lagi. Perubahanmu tetap tersimpan di perangkat.';
    case 401:
      return 'Sesi masuk sudah berakhir. Masuk kembali dengan akun yang sama; draf di perangkat tetap aman.';
    case 403:
      final message = userMessage(response, fallback: '');
      if (isAuthorProRestrictionMessage(message)) {
        return message;
      }
      return 'Akun ini belum dapat mengubah cerita tersebut. Gunakan akun penulis cerita; drafmu tetap ada.';
    case 404:
      return 'Cerita belum ditemukan. Kembali ke daftar episode lalu buka lagi; draf di perangkat tetap aman.';
    case 409:
      return 'Konflik revisi: draf telah berubah di perangkat lain. Simpan salinan lokal, lalu muat versi server sebelum melanjutkan.';
    case 413:
      return 'Isi cerita atau media terlalu besar. Kurangi ukuran media lalu coba lagi; tulisanmu tetap tersimpan.';
    case 422:
      final message = userMessage(
        response,
        fallback:
            'Masih ada isian yang perlu diperiksa. Periksa adegan dan pengaturan cerita lalu coba lagi.',
      );
      if (RegExp(
        r'format_version|flow\.|choices\[|scenes\[|phone\.|doc_json|schema|scene_id',
        caseSensitive: false,
      ).hasMatch(message)) {
        return 'Ada bagian cerita yang belum lengkap. Periksa tujuan pilihan, isi adegan, dan pengaturan ponsel lalu coba lagi. Drafmu tetap aman.';
      }
      return message;
    case 429:
      return 'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi; draf di perangkat tetap aman.';
    default:
      return 'Belum berhasil $action. Periksa koneksi lalu coba lagi; draf di perangkat tetap aman.';
  }
}
