import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/utils/qris_helper.dart';
import 'package:au_reader/features/author/screens/author_pro_screen.dart';

void main() {
  group('Dynamic QRIS (himstore NMID ID1026562324149) & Support Verification', () {
    test('Original static himstore QRIS CRC16-CCITT matches ECD0', () {
      final rawWithoutCrc = QrisHelper.staticQrisPayload.substring(
        0,
        QrisHelper.staticQrisPayload.length - 4,
      );
      expect(QrisHelper.crc16Ccitt(rawWithoutCrc), equals('ECD0'));
      expect(QrisHelper.staticQrisPayload, contains('5908himstore'));
      expect(QrisHelper.staticQrisPayload, contains('0215ID1026562324149'));
    });

    test('Dynamic QRIS embeds Tag 54 automatic amount for Author Pro & Coin packages', () {
      const amounts = [
        15000, // Coin Starter
        29000, // Author Pro 1 Bulan
        70000, // Coin Basic
        75000, // Author Pro 3 Bulan
        130000, // Coin Standard
        249000, // Author Pro 12 Bulan
        600000, // Coin Premium
        1100000, // Coin Whale
      ];

      for (final amt in amounts) {
        final dyn = QrisHelper.generateDynamicQris(amt);
        final amtStr = amt.toString();
        final expectedTag54 =
            '54${amtStr.length.toString().padLeft(2, '0')}$amtStr';

        // 1. Point of Initiation Method berubah menjadi 12 (Dynamic)
        expect(dyn.startsWith('000201010212'), isTrue);
        // 2. Tag 54 nominal tepat sebelum 5802ID
        expect(dyn, contains('${expectedTag54}5802ID5908himstore'));
        // 3. Checksum CRC16-CCITT di akhir valid
        final bodyWithoutCrc = dyn.substring(0, dyn.length - 4);
        final crc = dyn.substring(dyn.length - 4);
        expect(QrisHelper.crc16Ccitt(bodyWithoutCrc), equals(crc));

        // 4. Matriks QR Version 9-L berukuran 53x53
        final matrix = QrisHelper.encodeQrMatrixV9L(dyn);
        expect(matrix.length, equals(53));
        expect(matrix.first.length, equals(53));
      }
    });

    test('Support email URI uses support@altverse.web.id', () {
      final uri = QrisHelper.buildSupportEmailUri(
        subject: 'Verifikasi QRIS himstore',
        body: 'Nominal Rp 75.000',
      );
      expect(uri.scheme, equals('mailto'));
      expect(uri.path, equals('support@altverse.web.id'));
      expect(uri.queryParameters['subject'], contains('himstore'));
    });

    testWidgets('AuthorProScreen updates QRIS automatic price when switching package', (tester) async {
      tester.view.physicalSize = const Size(1080, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: AuthorProScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Default package is pro_3m (Rp 75.000)
      expect(find.textContaining('himstore'), findsWidgets);
      expect(find.textContaining('ID1026562324149'), findsWidgets);
      expect(
        find.text('HARGA OTOMATIS SAAT DI-SCAN: Rp 75.000'),
        findsOneWidget,
      );
      expect(find.textContaining('Hemat 14%'.toUpperCase()), findsWidgets);

      // Tap Paket Bulanan (1 Bulan) -> Rp 29.000
      await tester.tap(find.text('Paket Bulanan (1 Bulan)'));
      await tester.pumpAndSettle();

      expect(
        find.text('HARGA OTOMATIS SAAT DI-SCAN: Rp 29.000'),
        findsOneWidget,
      );

      // Tap Paket Tahunan (12 Bulan) -> Rp 249.000
      await tester.tap(find.text('Paket Tahunan (12 Bulan)'));
      await tester.pumpAndSettle();

      expect(
        find.text('HARGA OTOMATIS SAAT DI-SCAN: Rp 249.000'),
        findsOneWidget,
      );
    });

    testWidgets('AuthorProPaywall.showGate displays lock modal and navigates to AuthorProScreen', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  AuthorProPaywall.showGate(
                    context,
                    featureTitle: 'Analitik Mendalam 30 & 90 Hari',
                    description: 'Khusus pelanggan Author Pro.',
                  );
                },
                child: const Text('Trigger Gate'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Trigger Gate'));
      await tester.pumpAndSettle();

      expect(find.text('PAYWALL GATE • AUTHOR PRO'), findsOneWidget);
      expect(find.text('Analitik Mendalam 30 & 90 Hari'), findsOneWidget);
      expect(find.text('Lihat Paket Author Pro'), findsOneWidget);
    });

    test('Cloudflare R2 public URL resolver maps relative keys and r2:// refs to online CDN URL', () {
      expect(
        ApiService.getImageUrl('episodes/sample-page.jpg'),
        equals('https://img.altverse.web.id/episodes/sample-page.jpg'),
      );
      expect(
        ApiService.getImageUrl('r2://au-modern/episodes/ep-1.json'),
        equals('https://img.altverse.web.id/au-modern/episodes/ep-1.json'),
      );
      expect(
        ApiService.getImageUrl('http://10.0.2.2:8080/images/covers/cover1.png'),
        equals('https://img.altverse.web.id/covers/cover1.png'),
      );
    });
  });
}

