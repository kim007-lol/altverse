import 'package:flutter_test/flutter_test.dart';

import 'package:au_reader/core/utils/money_rules.dart';

void main() {
  group('MoneyRules.fromPayload', () {
    test('membaca nilai valid dari GET /wallet', () {
      final rules = MoneyRules.fromPayload({
        'coin_to_idr_rate': 100,
        'min_withdrawal_coins': 500,
        'platform_fee_percent': 15,
      });

      expect(rules.exchangeRate, 100);
      expect(rules.minWithdrawalCoins, 500);
      expect(rules.platformFeePercent, 15);
    });

    test('mempertahankan base saat field hilang atau bukan angka', () {
      const base = MoneyRules(
        exchangeRate: 90,
        minWithdrawalCoins: 800,
        platformFeePercent: 10,
      );

      final rules = MoneyRules.fromPayload({
        'coin_to_idr_rate': 'seratus',
        'platform_fee_percent': null,
      }, base: base);

      expect(rules.exchangeRate, 90);
      expect(rules.minWithdrawalCoins, 800);
      expect(rules.platformFeePercent, 10);
    });

    test('menolak nilai non-positif dan persentase di luar 0–100', () {
      final rules = MoneyRules.fromPayload({
        'coin_to_idr_rate': 0,
        'min_withdrawal_coins': -5,
        'platform_fee_percent': 140,
      });

      expect(rules.exchangeRate, MoneyRules.fallbackExchangeRate);
      expect(rules.minWithdrawalCoins, MoneyRules.fallbackMinWithdrawalCoins);
      expect(rules.platformFeePercent, MoneyRules.fallbackPlatformFeePercent);
    });

    test('menerima angka desimal dari JSON', () {
      final rules = MoneyRules.fromPayload({
        'coin_to_idr_rate': 82.5,
        'min_withdrawal_coins': 1000.0,
        'platform_fee_percent': 20.0,
      });

      expect(rules.exchangeRate, 82);
      expect(rules.minWithdrawalCoins, 1000);
      expect(rules.platformFeePercent, 20);
    });

    test('payload bukan Map mengembalikan base apa adanya', () {
      const base = MoneyRules(exchangeRate: 95);
      expect(MoneyRules.fromPayload(null, base: base), same(base));
      expect(MoneyRules.fromPayload('bukan map', base: base), same(base));
    });

    test('Author Pro: fee penarikan 0, fee platform tetap terbaca', () {
      final rules = MoneyRules.fromPayload({
        'platform_fee_percent': 20,
        'withdrawal_fee_percent': 0,
        'is_author_pro': true,
      });

      expect(rules.platformFeePercent, 20);
      expect(rules.withdrawalFeePercent, 0);
      expect(rules.isAuthorPro, true);
    });

    test('server lama tanpa withdrawal_fee_percent memakai fee platform', () {
      final rules = MoneyRules.fromPayload({'platform_fee_percent': 15});

      expect(rules.withdrawalFeePercent, 15);
      expect(rules.isAuthorPro, false);
    });

    test('konversi coin ke Rupiah memakai kurs fallback 80', () {
      // _current hanya berubah lewat refresh(); di test ini belum pernah
      // dipanggil, jadi yang aktif adalah fallback.
      expect(MoneyRules.current.exchangeRate, MoneyRules.fallbackExchangeRate);
      expect(MoneyRules.toRupiah(1000), 80000);
    });
  });
}
