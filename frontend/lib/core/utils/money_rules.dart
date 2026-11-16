import '../constants/api_constants.dart';
import '../services/api_service.dart';

/// Aturan uang platform - kurs coin→IDR, minimum penarikan, dan fee platform.
///
/// Sumber kebenaran adalah settings di backend (sys_settings) yang dikirim lewat
/// GET /wallet. Angka di sini hanya untuk tampilan; server tetap memvalidasi
/// setiap request penarikan/unlock/tip, jadi nilai fallback aman dipakai saat
/// request belum selesai atau gagal.
class MoneyRules {
  const MoneyRules({
    this.exchangeRate = fallbackExchangeRate,
    this.minWithdrawalCoins = fallbackMinWithdrawalCoins,
    this.platformFeePercent = fallbackPlatformFeePercent,
    this.withdrawalFeePercent = fallbackPlatformFeePercent,
    this.isAuthorPro = false,
    this.authorProUntil,
    this.authorProDaysLeft = 0,
  });

  static const int fallbackExchangeRate = 80;
  static const int fallbackMinWithdrawalCoins = 1000;
  static const int fallbackPlatformFeePercent = 20;

  /// 1 coin = sekian Rupiah untuk penarikan author.
  final int exchangeRate;

  /// Minimum penarikan dalam coin (sudah dikonversi dari minimum IDR oleh server).
  final int minWithdrawalCoins;

  /// Persentase potongan platform atas unlock.
  final int platformFeePercent;

  /// Potongan saat penarikan untuk user ini: 0 bila Author Pro, selain itu
  /// sama dengan [platformFeePercent]. Server yang menentukan.
  final int withdrawalFeePercent;

  final bool isAuthorPro;
  final DateTime? authorProUntil;
  final int authorProDaysLeft;

  String get formattedProExpiry {
    if (authorProUntil == null) return '-';
    final d = authorProUntil!.toLocal();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  static MoneyRules _current = const MoneyRules();

  /// Nilai terakhir yang terbaca. Aman dipakai di build() tanpa await.
  static MoneyRules get current => _current;

  /// Mengambil aturan terbaru dari backend. Kegagalan dibaca diam-diam dan
  /// mengembalikan aturan terakhir, sehingga UI tidak pernah kehilangan angka.
  static Future<MoneyRules> refresh() async {
    try {
      final response = await ApiService.get(ApiConstants.wallet);
      final body = response.data;
      final data = body is Map ? body['data'] : null;
      if (data is Map) {
        _current = fromPayload(data, base: _current);
      }
    } catch (_) {
      // Pertahankan aturan terakhir / fallback; validasi tetap di server.
    }
    return _current;
  }

  /// Membentuk aturan dari payload `data` GET /wallet. Nilai yang hilang atau
  /// tidak valid mempertahankan nilai [base] (default: fallback), sehingga
  /// pembacaan parsial tidak pernah menurunkan aturan menjadi nol.
  static MoneyRules fromPayload(dynamic data, {MoneyRules base = const MoneyRules()}) {
    if (data is! Map) return base;
    final platformFee =
        _percent(data['platform_fee_percent'], base.platformFeePercent);
    DateTime? parsedUntil = base.authorProUntil;
    final rawUntil = data['author_pro_until'];
    if (rawUntil is String && rawUntil.isNotEmpty) {
      parsedUntil = DateTime.tryParse(rawUntil);
    }
    int daysLeft = base.authorProDaysLeft;
    if (data['author_pro_days_left'] is num) {
      daysLeft = (data['author_pro_days_left'] as num).toInt();
    } else if (parsedUntil != null && parsedUntil.isAfter(DateTime.now())) {
      daysLeft = parsedUntil.difference(DateTime.now()).inDays + 1;
    }
    return MoneyRules(
      exchangeRate: _positive(data['coin_to_idr_rate'], base.exchangeRate),
      minWithdrawalCoins:
          _positive(data['min_withdrawal_coins'], base.minWithdrawalCoins),
      platformFeePercent: platformFee,
      // Server lama belum mengirim field ini: pakai fee platform biasa.
      withdrawalFeePercent:
          _percent(data['withdrawal_fee_percent'], platformFee),
      isAuthorPro: data['is_author_pro'] == true,
      authorProUntil: parsedUntil,
      authorProDaysLeft: daysLeft,
    );
  }

  static int _positive(dynamic value, int fallback) {
    if (value is num && value.toInt() > 0) return value.toInt();
    return fallback;
  }

  static int _percent(dynamic value, int fallback) {
    if (value is num) {
      final percent = value.toInt();
      if (percent >= 0 && percent <= 100) return percent;
    }
    return fallback;
  }

  /// Konversi coin ke Rupiah memakai aturan terbaru - untuk label tampilan.
  static int toRupiah(num coins) => coins.toInt() * _current.exchangeRate;
}
